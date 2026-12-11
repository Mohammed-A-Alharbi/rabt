//! Trackpad and keyboard on the Windows sign-in screen.
//!
//! When the PC is locked and the PIN / password screen is up, Windows shows
//! it on a separate "secure desktop" that normal apps cannot send input to.
//! Like other remote-control tools, Rabt solves this with a small optional
//! service ("Rabt sign-in input", off by default, one admin prompt):
//!
//! * The service runs as SYSTEM in session 0 and keeps a helper process
//!   (`rabt-desktop --secure-input`) alive in the signed-in user's session.
//! * The helper runs as SYSTEM on that session's secure desktop, so it is
//!   allowed to inject input there.
//! * The normal Rabt app forwards input to the helper over a local named
//!   pipe only while the secure desktop is showing.
//!
//! Safeguards, so the helper cannot be abused by other programs:
//! * It only injects while the session is **locked**. UAC prompts also use
//!   the secure desktop, but only while unlocked, so the helper can never
//!   click "Yes" on one.
//! * It only accepts a pipe client whose executable is byte-for-byte the
//!   rabt-desktop.exe the service runs (the service runs its own copy in
//!   ProgramData, so Rabt itself can still be updated or rebuilt).
//! * The pipe only admits SYSTEM and interactive users (no network access).

/// Service name used with `sc` and the Services console.
#[cfg_attr(not(windows), allow(dead_code))]
pub const SERVICE: &str = "RabtSignInInput";

#[cfg(windows)]
pub use win::{Forwarder, install, run_helper, run_service, status, uninstall};

#[cfg(not(windows))]
pub struct Forwarder;

#[cfg(not(windows))]
impl Forwarder {
    pub fn new() -> Self {
        Forwarder
    }
    /// The secure desktop only exists on Windows.
    pub fn active(&mut self) -> bool {
        false
    }
    pub fn send(&mut self, _cmd: &crate::input::InputCmd) {}
}

/// State of the optional service, for the Settings page.
#[derive(Clone, Debug, PartialEq, Eq)]
#[cfg_attr(not(windows), allow(dead_code))]
pub enum Status {
    NotInstalled,
    Running,
    /// Installed from a different Rabt build; reinstall to match this one.
    Outdated,
    Stopped,
    Busy(String),
    Failed(String),
}

#[cfg(windows)]
mod win {
    use std::ffi::c_void;
    use std::io::{BufRead, BufReader, Write};
    use std::os::windows::io::FromRawHandle;
    use std::path::{Path, PathBuf};
    use std::sync::atomic::{AtomicBool, Ordering};
    use std::time::{Duration, Instant};

    use parking_lot::Mutex;
    use tracing::{info, warn};
    use windows::Win32::Foundation::{
        CloseHandle, ERROR_PIPE_CONNECTED, GENERIC_ALL, HANDLE, HLOCAL, INVALID_HANDLE_VALUE,
        LocalFree, WAIT_OBJECT_0,
    };
    use windows::Win32::Security::Authorization::{
        ConvertStringSecurityDescriptorToSecurityDescriptorW, SDDL_REVISION_1,
    };
    use windows::Win32::Security::{
        DuplicateTokenEx, PSECURITY_DESCRIPTOR, SECURITY_ATTRIBUTES, SecurityIdentification,
        SetTokenInformation, TOKEN_ALL_ACCESS, TokenPrimary, TokenSessionId,
    };
    use windows::Win32::Storage::FileSystem::PIPE_ACCESS_INBOUND;
    use windows::Win32::System::Pipes::{
        ConnectNamedPipe, CreateNamedPipeW, GetNamedPipeClientProcessId, PIPE_READMODE_BYTE,
        PIPE_TYPE_BYTE, PIPE_WAIT,
    };
    use windows::Win32::System::RemoteDesktop::{
        ProcessIdToSessionId, WTS_CURRENT_SERVER_HANDLE, WTSFreeMemory,
        WTSGetActiveConsoleSessionId, WTSINFOEXW, WTSQuerySessionInformationW, WTSSessionInfoEx,
    };
    use windows::Win32::System::Services::{
        CloseServiceHandle, OpenSCManagerW, OpenServiceW, QueryServiceStatus,
        RegisterServiceCtrlHandlerExW, SC_MANAGER_CONNECT, SERVICE_ACCEPT_STOP,
        SERVICE_CONTROL_STOP, SERVICE_QUERY_STATUS, SERVICE_RUNNING, SERVICE_STATUS,
        SERVICE_STATUS_CURRENT_STATE, SERVICE_STATUS_HANDLE, SERVICE_STOPPED, SERVICE_TABLE_ENTRYW,
        SERVICE_WIN32_OWN_PROCESS, SetServiceStatus, StartServiceCtrlDispatcherW,
    };
    use windows::Win32::System::StationsAndDesktops::{
        CloseDesktop, DESKTOP_ACCESS_FLAGS, DESKTOP_CONTROL_FLAGS, OpenInputDesktop,
        SetThreadDesktop,
    };
    use windows::Win32::System::Threading::{
        CREATE_NO_WINDOW, CreateProcessAsUserW, GetCurrentProcess, GetCurrentProcessId,
        OpenProcess, OpenProcessToken, PROCESS_INFORMATION, PROCESS_NAME_WIN32,
        PROCESS_QUERY_LIMITED_INFORMATION, QueryFullProcessImageNameW, STARTUPINFOW,
        TerminateProcess, WaitForSingleObject,
    };
    use windows::core::{PCWSTR, PWSTR};

    use super::{SERVICE, Status};
    use crate::input::{Injector, InputCmd};

    const PIPE: &str = r"\\.\pipe\rabt-signin-input";

    fn w(s: &str) -> Vec<u16> {
        s.encode_utf16().chain(Some(0)).collect()
    }

    // ------------------------------------------------------------------
    // Normal app side
    // ------------------------------------------------------------------

    /// True while the input desktop is one this process may not open, i.e.
    /// the sign-in screen (or a UAC prompt) is showing.
    fn on_secure_desktop() -> bool {
        unsafe {
            match OpenInputDesktop(
                DESKTOP_CONTROL_FLAGS(0),
                false,
                DESKTOP_ACCESS_FLAGS(0x0100),
            ) {
                Ok(h) => {
                    let _ = CloseDesktop(h);
                    false
                }
                Err(_) => true,
            }
        }
    }

    /// Lives on the input thread: decides where each command goes.
    pub struct Forwarder {
        checked: Option<Instant>,
        secure: bool,
        pipe: Option<std::fs::File>,
        warned: bool,
    }

    impl Forwarder {
        pub fn new() -> Self {
            Forwarder {
                checked: None,
                secure: false,
                pipe: None,
                warned: false,
            }
        }

        /// Whether input must go to the sign-in helper. Checked at most
        /// every 100 ms (a cheap system call), so it costs nothing per event.
        pub fn active(&mut self) -> bool {
            if self
                .checked
                .is_none_or(|t| t.elapsed() > Duration::from_millis(100))
            {
                self.checked = Some(Instant::now());
                let secure = on_secure_desktop();
                if secure != self.secure {
                    self.secure = secure;
                    if !secure {
                        self.pipe = None;
                        self.warned = false;
                    }
                }
            }
            self.secure
        }

        pub fn send(&mut self, cmd: &InputCmd) {
            let Ok(mut line) = serde_json::to_vec(cmd) else {
                return;
            };
            line.push(b'\n');
            for _ in 0..2 {
                if self.pipe.is_none() {
                    self.pipe = std::fs::OpenOptions::new().write(true).open(PIPE).ok();
                }
                let Some(p) = self.pipe.as_mut() else { break };
                if p.write_all(&line).is_ok() {
                    return;
                }
                self.pipe = None;
            }
            if !self.warned {
                self.warned = true;
                warn!(
                    "The Windows sign-in screen is showing. To use the trackpad there, open Rabt → \
                     Settings → Sign-in screen and turn it on."
                );
            }
        }
    }

    // ------------------------------------------------------------------
    // Install / status (normal app, elevated helper process)
    // ------------------------------------------------------------------

    static STATUS: Mutex<Option<(Instant, Status)>> = Mutex::new(None);
    static BUSY: AtomicBool = AtomicBool::new(false);

    /// Where the service's own copy of Rabt lives.
    fn service_exe() -> PathBuf {
        PathBuf::from(std::env::var("ProgramData").unwrap_or_else(|_| "C:\\ProgramData".into()))
            .join("Rabt")
            .join("rabt-desktop.exe")
    }

    fn file_hash(path: &Path) -> Option<String> {
        std::fs::read(path)
            .ok()
            .map(|b| crate::config::sha256_hex(&b))
    }

    /// Hash of a file, recomputed only when its size or time changes
    /// (the Settings page asks every few seconds).
    fn cached_hash(path: &Path) -> Option<String> {
        type Entry = (PathBuf, u64, std::time::SystemTime, String);
        static CACHE: Mutex<Vec<Entry>> = Mutex::new(Vec::new());
        let meta = std::fs::metadata(path).ok()?;
        let (len, time) = (meta.len(), meta.modified().ok()?);
        let mut c = CACHE.lock();
        if let Some(e) = c.iter().find(|e| e.0 == path && e.1 == len && e.2 == time) {
            return Some(e.3.clone());
        }
        let h = file_hash(path)?;
        c.retain(|e| e.0 != path);
        c.push((path.to_path_buf(), len, time, h.clone()));
        Some(h)
    }

    fn query() -> Status {
        unsafe {
            let Ok(scm) = OpenSCManagerW(PCWSTR::null(), PCWSTR::null(), SC_MANAGER_CONNECT) else {
                return Status::NotInstalled;
            };
            let name = w(SERVICE);
            let st = match OpenServiceW(scm, PCWSTR(name.as_ptr()), SERVICE_QUERY_STATUS) {
                Ok(svc) => {
                    let mut s = SERVICE_STATUS::default();
                    let r = QueryServiceStatus(svc, &mut s);
                    let _ = CloseServiceHandle(svc);
                    let ours = std::env::current_exe().ok().and_then(|e| cached_hash(&e));
                    if ours.is_none() || ours != cached_hash(&service_exe()) {
                        Status::Outdated
                    } else if r.is_ok() && s.dwCurrentState == SERVICE_RUNNING {
                        Status::Running
                    } else {
                        Status::Stopped
                    }
                }
                Err(_) => Status::NotInstalled,
            };
            let _ = CloseServiceHandle(scm);
            st
        }
    }

    /// Current service state, refreshed at most every 3 s (safe to call
    /// every frame).
    pub fn status() -> Status {
        let mut g = STATUS.lock();
        if let Some((t, s)) = g.as_ref()
            && (matches!(s, Status::Busy(_)) || t.elapsed() < Duration::from_secs(3))
        {
            return s.clone();
        }
        let s = query();
        *g = Some((Instant::now(), s.clone()));
        s
    }

    fn set(s: Status) {
        *STATUS.lock() = Some((Instant::now(), s));
    }

    fn elevate(args: &'static [&'static str], busy: &str, done: impl FnOnce() + Send + 'static) {
        if BUSY.swap(true, Ordering::AcqRel) {
            return;
        }
        set(Status::Busy(busy.into()));
        std::thread::spawn(move || {
            let r = crate::vcam::run_elevated(args);
            BUSY.store(false, Ordering::Release);
            match r {
                Ok(()) => {
                    *STATUS.lock() = None;
                    done();
                }
                Err(e) => set(Status::Failed(format!("{e:#}"))),
            }
        });
    }

    /// Installs and starts the service (one administrator prompt).
    pub fn install(done: impl FnOnce() + Send + 'static) {
        elevate(
            &["--elevated-setup", "signin-input"],
            "Approve the Windows prompt…",
            done,
        );
    }

    /// Stops and removes the service (one administrator prompt).
    pub fn uninstall(done: impl FnOnce() + Send + 'static) {
        elevate(
            &["--elevated-setup", "remove-signin-input"],
            "Approve the Windows prompt…",
            done,
        );
    }

    fn sc(args: &[&str]) -> anyhow::Result<()> {
        use std::os::windows::process::CommandExt;
        let out = std::process::Command::new("sc")
            .args(args)
            .creation_flags(0x0800_0000)
            .output()?;
        anyhow::ensure!(
            out.status.success(),
            "sc {} failed: {}",
            args[0],
            String::from_utf8_lossy(&out.stdout).trim()
        );
        Ok(())
    }

    /// Runs elevated: creates the service and starts it.
    pub fn elevated_install() -> anyhow::Result<()> {
        use anyhow::Context;
        let _ = sc(&["stop", SERVICE]);
        let _ = sc(&["delete", SERVICE]);
        // Stopping ends the helper too; wait until the old copy is unlocked.
        let exe = service_exe();
        std::fs::create_dir_all(exe.parent().unwrap())?;
        let mut copied = Err(std::io::Error::other("not tried"));
        for _ in 0..20 {
            copied = std::fs::copy(std::env::current_exe()?, &exe);
            if copied.is_ok() {
                break;
            }
            std::thread::sleep(Duration::from_millis(250));
        }
        copied.context("copying Rabt for the service")?;
        let bin = format!("\"{}\" --service", exe.display());
        sc(&[
            "create",
            SERVICE,
            "binPath=",
            &bin,
            "start=",
            "auto",
            "DisplayName=",
            "Rabt sign-in input",
        ])?;
        let _ = sc(&[
            "description",
            SERVICE,
            "Lets your paired phone's trackpad and keyboard work on the Windows sign-in \
             screen while this PC is locked. Part of Rabt; remove it from Rabt's Settings.",
        ]);
        // Restart it if it ever crashes.
        let _ = sc(&[
            "failure",
            SERVICE,
            "reset=",
            "60",
            "actions=",
            "restart/2000",
        ]);
        sc(&["start", SERVICE])
    }

    /// Runs elevated: stops and deletes the service.
    pub fn elevated_uninstall() -> anyhow::Result<()> {
        let _ = sc(&["stop", SERVICE]);
        sc(&["delete", SERVICE])?;
        for _ in 0..20 {
            if std::fs::remove_file(service_exe()).is_ok() {
                break;
            }
            std::thread::sleep(Duration::from_millis(250));
        }
        Ok(())
    }

    // ------------------------------------------------------------------
    // The service (SYSTEM, session 0)
    // ------------------------------------------------------------------

    static STOP: AtomicBool = AtomicBool::new(false);
    static HANDLE_SLOT: Mutex<Option<isize>> = Mutex::new(None);

    fn report(state: SERVICE_STATUS_CURRENT_STATE) {
        let Some(h) = *HANDLE_SLOT.lock() else { return };
        let status = SERVICE_STATUS {
            dwServiceType: SERVICE_WIN32_OWN_PROCESS,
            dwCurrentState: state,
            dwControlsAccepted: if state == SERVICE_RUNNING {
                SERVICE_ACCEPT_STOP
            } else {
                0
            },
            ..Default::default()
        };
        unsafe {
            let _ = SetServiceStatus(SERVICE_STATUS_HANDLE(h as *mut c_void), &status);
        }
    }

    unsafe extern "system" fn control(
        ctrl: u32,
        _event: u32,
        _data: *mut c_void,
        _ctx: *mut c_void,
    ) -> u32 {
        if ctrl == SERVICE_CONTROL_STOP {
            STOP.store(true, Ordering::Release);
        }
        0
    }

    unsafe extern "system" fn service_main(_argc: u32, _argv: *mut PWSTR) {
        let name = w(SERVICE);
        let Ok(h) =
            (unsafe { RegisterServiceCtrlHandlerExW(PCWSTR(name.as_ptr()), Some(control), None) })
        else {
            return;
        };
        *HANDLE_SLOT.lock() = Some(h.0 as isize);
        report(SERVICE_RUNNING);
        info!("sign-in input service started");
        supervise();
        report(SERVICE_STOPPED);
    }

    /// `rabt-desktop --service`: hands control to the service manager.
    pub fn run_service() -> anyhow::Result<()> {
        let mut name = w(SERVICE);
        let table = [
            SERVICE_TABLE_ENTRYW {
                lpServiceName: PWSTR(name.as_mut_ptr()),
                lpServiceProc: Some(service_main),
            },
            SERVICE_TABLE_ENTRYW::default(),
        ];
        unsafe { StartServiceCtrlDispatcherW(table.as_ptr())? };
        Ok(())
    }

    /// Keeps one helper running in the active console session.
    fn supervise() {
        let mut helper: Option<(u32, HANDLE)> = None;
        while !STOP.load(Ordering::Acquire) {
            let session = unsafe { WTSGetActiveConsoleSessionId() };
            let alive = helper.as_ref().is_some_and(|(s, h)| {
                *s == session && unsafe { WaitForSingleObject(*h, 0) } != WAIT_OBJECT_0
            });
            if !alive {
                if let Some((_, h)) = helper.take() {
                    unsafe {
                        let _ = TerminateProcess(h, 0);
                        let _ = CloseHandle(h);
                    }
                }
                // 0xFFFFFFFF: no one at the console (switching users).
                if session != u32::MAX {
                    match spawn_helper(session) {
                        Ok(h) => helper = Some((session, h)),
                        Err(e) => warn!("sign-in helper: {e:#}"),
                    }
                }
            }
            std::thread::sleep(Duration::from_secs(1));
        }
        if let Some((_, h)) = helper {
            unsafe {
                let _ = TerminateProcess(h, 0);
                let _ = CloseHandle(h);
            }
        }
    }

    /// Starts `rabt-desktop --secure-input` as SYSTEM in `session`, on the
    /// Winlogon desktop.
    fn spawn_helper(session: u32) -> anyhow::Result<HANDLE> {
        let exe = std::env::current_exe()?;
        unsafe {
            let mut own = HANDLE::default();
            OpenProcessToken(GetCurrentProcess(), TOKEN_ALL_ACCESS, &mut own)?;
            let mut token = HANDLE::default();
            let r = DuplicateTokenEx(
                own,
                TOKEN_ALL_ACCESS,
                None,
                SecurityIdentification,
                TokenPrimary,
                &mut token,
            );
            let _ = CloseHandle(own);
            r?;
            let result = (|| {
                SetTokenInformation(
                    token,
                    TokenSessionId,
                    &session as *const u32 as *const c_void,
                    4,
                )?;
                let app = w(&exe.to_string_lossy());
                let mut cmd = w(&format!("\"{}\" --secure-input", exe.display()));
                let mut desktop = w(r"winsta0\winlogon");
                let si = STARTUPINFOW {
                    cb: size_of::<STARTUPINFOW>() as u32,
                    lpDesktop: PWSTR(desktop.as_mut_ptr()),
                    ..Default::default()
                };
                let mut pi = PROCESS_INFORMATION::default();
                CreateProcessAsUserW(
                    Some(token),
                    PCWSTR(app.as_ptr()),
                    Some(PWSTR(cmd.as_mut_ptr())),
                    None,
                    None,
                    false,
                    CREATE_NO_WINDOW,
                    None,
                    PCWSTR::null(),
                    &si,
                    &mut pi,
                )?;
                let _ = CloseHandle(pi.hThread);
                Ok(pi.hProcess)
            })();
            let _ = CloseHandle(token);
            result
        }
    }

    // ------------------------------------------------------------------
    // The helper (SYSTEM, user's session, secure desktop)
    // ------------------------------------------------------------------

    fn session_locked(session: u32) -> bool {
        unsafe {
            let mut buf = PWSTR::null();
            let mut len = 0u32;
            if WTSQuerySessionInformationW(
                Some(WTS_CURRENT_SERVER_HANDLE),
                session,
                WTSSessionInfoEx,
                &mut buf,
                &mut len,
            )
            .is_err()
            {
                return false;
            }
            let info = &*(buf.0 as *const WTSINFOEXW);
            // WTS_SESSIONSTATE_LOCK = 0 (correct on Windows 8 and later).
            let locked = info.Level == 1 && info.Data.WTSInfoExLevel1.SessionFlags == 0;
            WTSFreeMemory(buf.0 as *mut c_void);
            locked
        }
    }

    /// Moves this thread onto whichever desktop currently gets input.
    fn follow_input_desktop() -> bool {
        unsafe {
            match OpenInputDesktop(
                DESKTOP_CONTROL_FLAGS(0),
                false,
                DESKTOP_ACCESS_FLAGS(GENERIC_ALL.0),
            ) {
                Ok(h) => {
                    // The previous desktop handle stays valid while assigned;
                    // closing the new one after switching is allowed.
                    let ok = SetThreadDesktop(h).is_ok();
                    let _ = CloseDesktop(h);
                    ok
                }
                Err(_) => false,
            }
        }
    }

    fn image_of(pid: u32) -> Option<PathBuf> {
        unsafe {
            let h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid).ok()?;
            let mut buf = [0u16; 1024];
            let mut len = buf.len() as u32;
            let r = QueryFullProcessImageNameW(
                h,
                PROCESS_NAME_WIN32,
                PWSTR(buf.as_mut_ptr()),
                &mut len,
            );
            let _ = CloseHandle(h);
            r.ok()?;
            Some(PathBuf::from(String::from_utf16_lossy(
                &buf[..len as usize],
            )))
        }
    }

    /// `rabt-desktop --secure-input`, started by the service.
    pub fn run_helper() -> anyhow::Result<()> {
        let own_hash = file_hash(&std::env::current_exe()?)
            .ok_or_else(|| anyhow::anyhow!("cannot read own executable"))?;
        let mut session = 0u32;
        unsafe { ProcessIdToSessionId(GetCurrentProcessId(), &mut session)? };
        // SYSTEM full access; interactive users may write; nobody from the network.
        let sddl = w("D:(A;;GA;;;SY)(A;;GRGW;;;IU)(D;;GA;;;NU)");
        let mut sd = PSECURITY_DESCRIPTOR::default();
        unsafe {
            ConvertStringSecurityDescriptorToSecurityDescriptorW(
                PCWSTR(sddl.as_ptr()),
                SDDL_REVISION_1,
                &mut sd,
                None,
            )?;
        }
        let sa = SECURITY_ATTRIBUTES {
            nLength: size_of::<SECURITY_ATTRIBUTES>() as u32,
            lpSecurityDescriptor: sd.0,
            bInheritHandle: false.into(),
        };
        let mut injector = Injector::new()?;
        let name = w(PIPE);
        info!("sign-in helper running in session {session}");
        loop {
            let pipe = unsafe {
                CreateNamedPipeW(
                    PCWSTR(name.as_ptr()),
                    PIPE_ACCESS_INBOUND,
                    PIPE_TYPE_BYTE | PIPE_READMODE_BYTE | PIPE_WAIT,
                    1,
                    0,
                    64 * 1024,
                    0,
                    Some(&sa),
                )
            };
            if pipe == INVALID_HANDLE_VALUE {
                unsafe { LocalFree(Some(HLOCAL(sd.0))) };
                anyhow::bail!("could not create the input pipe");
            }
            let connected = match unsafe { ConnectNamedPipe(pipe, None) } {
                Ok(()) => true,
                Err(e) => e.code() == ERROR_PIPE_CONNECTED.to_hresult(),
            };
            // Owns the handle from here on; closes it when dropped.
            let file = unsafe { std::fs::File::from_raw_handle(pipe.0) };
            if !connected {
                continue;
            }
            let mut pid = 0u32;
            let trusted = unsafe { GetNamedPipeClientProcessId(pipe, &mut pid) }.is_ok()
                && image_of(pid)
                    .and_then(|p| file_hash(&p))
                    .is_some_and(|h| h == own_hash);
            if !trusted {
                warn!("sign-in helper: refused a client that is not Rabt (pid {pid})");
                continue;
            }
            for line in BufReader::new(file).lines() {
                let Ok(line) = line else { break };
                let Ok(cmd) = serde_json::from_str::<InputCmd>(&line) else {
                    continue;
                };
                // Only on the lock / sign-in screen, never on a UAC prompt.
                if !matches!(cmd, InputCmd::ReleaseAll) && !session_locked(session) {
                    continue;
                }
                if !follow_input_desktop() {
                    continue;
                }
                if let Err(e) = injector.apply(cmd) {
                    warn!("sign-in helper input: {e}");
                }
            }
            let _ = injector.apply(InputCmd::ReleaseAll);
        }
    }

    /// Entry for `--elevated-setup signin-input` / `remove-signin-input`.
    pub fn elevated(what: &[String]) -> anyhow::Result<()> {
        if what.iter().any(|w| w == "signin-input") {
            elevated_install()?;
        }
        if what.iter().any(|w| w == "remove-signin-input") {
            elevated_uninstall()?;
        }
        Ok(())
    }
}

#[cfg(windows)]
pub use win::elevated as elevated_setup;
