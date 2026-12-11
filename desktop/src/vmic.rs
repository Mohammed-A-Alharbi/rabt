//! Virtual microphone setup.
//!
//! Operating systems only let drivers create microphones, so Rabt plays the
//! phone's audio into a virtual audio cable whose other end is a microphone
//! every app can select:
//! * Windows: VB-CABLE (free, signed driver by VB-Audio) → "CABLE Output"
//! * macOS: BlackHole → "BlackHole 2ch"
//! * Linux: a PipeWire/PulseAudio null sink → "Rabt-Microphone"

use crate::audio;
use crate::state::SharedRef;

/// Cached result of [`lookup_name`]. Listing audio devices takes long
/// (hundreds of ms with multi-channel cables), so the window never does it
/// itself: it reads this cache, refreshed on a background thread.
static CACHE: parking_lot::Mutex<(Option<Option<String>>, Option<std::time::Instant>, bool)> =
    parking_lot::Mutex::new((None, None, false));

/// The microphone name apps should pick, if a virtual cable is installed.
/// Never blocks: returns the last known answer and refreshes it every few
/// seconds in the background.
pub fn app_facing_name() -> Option<String> {
    let mut c = CACHE.lock();
    let stale = c.1.map(|t| t.elapsed().as_secs() >= 5).unwrap_or(true);
    if stale && !c.2 {
        c.2 = true;
        std::thread::spawn(|| {
            let name = lookup_name();
            let mut c = CACHE.lock();
            *c = (Some(name), Some(std::time::Instant::now()), false);
        });
    }
    c.0.clone().flatten()
}

/// Forces a fresh lookup (after installing or renaming the cable).
pub fn refresh() {
    CACHE.lock().1 = None;
}

/// Keeps the cable's playback side out of the way, on a background thread.
pub fn start_tidy() {
    std::thread::Builder::new()
        .name("rabt-cable-tidy".into())
        .spawn(|| {
            loop {
                tidy_cable_endpoints();
                std::thread::sleep(std::time::Duration::from_secs(10));
            }
        })
        .ok();
}

/// The cable's playback side ("Rabt Audio Link") is only Rabt's way into the
/// virtual microphone; it is not a speaker. Windows can still pick it as the
/// default output after the driver is installed, and then every sound on the
/// computer goes into the microphone and nothing comes out of the speakers.
/// This puts the default output back on a real device, and hides the second,
/// identical input VB-CABLE adds, so only one cable entry is left.
#[cfg(windows)]
fn tidy_cable_endpoints() {
    if let Err(e) = unsafe { tidy_windows() } {
        tracing::warn!("cable tidy: {e}");
    }
}

#[cfg(not(windows))]
fn tidy_cable_endpoints() {}

#[cfg(windows)]
unsafe fn tidy_windows() -> anyhow::Result<()> {
    use windows::Win32::Media::Audio::*;
    use windows::Win32::System::Com::*;
    use windows::core::{GUID, IUnknown, Interface, PCWSTR};

    // PKEY_Device_FriendlyName
    const FRIENDLY: windows::Win32::Foundation::PROPERTYKEY =
        windows::Win32::Foundation::PROPERTYKEY {
            fmtid: GUID::from_u128(0xa45c254e_df1c_4efd_8020_67d146a850e0),
            pid: 14,
        };

    unsafe {
        let _ = CoInitializeEx(None, COINIT_MULTITHREADED);
        let en: IMMDeviceEnumerator = CoCreateInstance(&MMDeviceEnumerator, None, CLSCTX_ALL)?;
        let list = en.EnumAudioEndpoints(eRender, DEVICE_STATE_ACTIVE)?;
        // (id, is_cable)
        let mut outs: Vec<(Vec<u16>, bool)> = Vec::new();
        for i in 0..list.GetCount()? {
            let dev = list.Item(i)?;
            let id_p = dev.GetId()?;
            let id: Vec<u16> = id_p.as_wide().iter().copied().chain(Some(0)).collect();
            CoTaskMemFree(Some(id_p.0 as *const _));
            let name = dev
                .OpenPropertyStore(STGM_READ)?
                .GetValue(&FRIENDLY)?
                .to_string();
            let cable = audio::looks_virtual(&name);
            outs.push((id, cable));
        }
        let Some(real) = outs.iter().find(|o| !o.1) else {
            return Ok(()); // no real speaker to switch to
        };
        let is_cable = |id: &[u16]| outs.iter().any(|o| o.1 && o.0 == id);

        // IPolicyConfig: what the Sound control panel itself uses to change
        // the default device and to disable one. Not in the Windows SDK
        // headers, but stable since Windows 7.
        const CLSID_POLICY: GUID = GUID::from_u128(0x870af99c_171d_4f9e_af0d_e63df40c2bc9);
        const IID_POLICY: GUID = GUID::from_u128(0xf8679f50_850a_41cf_9c72_430f290290c8);
        let unk: IUnknown = CoCreateInstance(&CLSID_POLICY, None, CLSCTX_ALL)?;
        let mut raw = std::ptr::null_mut();
        unk.query(&IID_POLICY, &mut raw).ok()?;
        let policy = IUnknown::from_raw(raw); // released on drop
        let vtbl = *(raw as *const *const usize);
        type SetDefault =
            unsafe extern "system" fn(*mut std::ffi::c_void, PCWSTR, i32) -> windows::core::HRESULT;
        let set_default: SetDefault = std::mem::transmute(*vtbl.add(13));
        let set_visible: SetDefault = std::mem::transmute(*vtbl.add(14));

        for role in [eConsole, eMultimedia, eCommunications] {
            let Ok(cur) = en.GetDefaultAudioEndpoint(eRender, role) else {
                continue;
            };
            let id_p = cur.GetId()?;
            let id: Vec<u16> = id_p.as_wide().iter().copied().chain(Some(0)).collect();
            CoTaskMemFree(Some(id_p.0 as *const _));
            if is_cable(&id) {
                let hr = set_default(raw, PCWSTR(real.0.as_ptr()), role.0);
                tracing::info!("Default speaker was the Rabt cable; moved it back ({hr:?})");
            }
        }
        // VB-CABLE adds two identical inputs into the same cable; hide all
        // but the first so Windows lists one entry, not two.
        for c in outs.iter().filter(|o| o.1).skip(1) {
            let hr = set_visible(raw, PCWSTR(c.0.as_ptr()), 0);
            tracing::info!("Hid the duplicate cable input ({hr:?})");
        }
        drop(policy);
    }
    Ok(())
}

fn lookup_name() -> Option<String> {
    // The playback side must exist too, or Rabt has nowhere to send audio.
    audio::output_device_names()
        .iter()
        .find(|d| audio::looks_virtual(d))?;
    let inputs = audio::input_device_names();
    const PREFERRED: [&str; 5] = [
        "rabt microphone",
        "rabt-microphone",
        "cable output",
        "cable out",
        "blackhole",
    ];
    PREFERRED.iter().find_map(|hint| {
        inputs
            .iter()
            .find(|d| d.to_lowercase().contains(hint))
            .cloned()
    })
}

/// Renames an already-installed cable (one administrator prompt).
pub fn start_rename(shared: SharedRef) {
    std::thread::spawn(move || {
        shared.inner.lock().mic_setup = Some("Approve the Windows prompt…".into());
        shared.repaint();
        #[cfg(windows)]
        let r = crate::vcam::run_elevated(&["--elevated-setup", "audio"]);
        #[cfg(not(windows))]
        let r: anyhow::Result<()> = Ok(());
        let msg = match r {
            Ok(()) => "Renamed. Restart Zoom/Meet/Teams to see \"Rabt Microphone\".".to_string(),
            Err(e) => format!("Rename failed: {e:#}"),
        };
        shared.log(msg.clone());
        refresh();
        shared.inner.lock().mic_setup = Some(msg);
        shared.repaint();
    });
}

/// True when the cable still has its vendor name ("CABLE Output…").
pub fn needs_rename() -> bool {
    cfg!(windows)
        && app_facing_name()
            .map(|n| n.to_lowercase().starts_with("cable"))
            .unwrap_or(false)
}

#[cfg(windows)]
const VB_CABLE_URL: &str = "https://download.vb-audio.com/Download_CABLE/VBCABLE_Driver_Pack45.zip";

/// Starts the one-click setup in the background. Progress is shown in the UI.
pub fn start_setup(shared: SharedRef) {
    std::thread::spawn(move || {
        let set = |msg: Option<String>| {
            shared.inner.lock().mic_setup = msg;
            shared.repaint();
        };
        set(Some("Setting up the virtual microphone…".into()));
        let result = setup(&set);
        match result {
            Ok(msg) => {
                shared.log(msg.clone());
                set(Some(msg));
            }
            Err(e) => {
                let msg = format!("Setup failed: {e}");
                shared.log(msg.clone());
                set(Some(msg));
            }
        }
    });
}

#[cfg(windows)]
fn setup(set: &dyn Fn(Option<String>)) -> anyhow::Result<String> {
    use std::os::windows::process::CommandExt;
    use std::process::Command;
    const CREATE_NO_WINDOW: u32 = 0x0800_0000;

    let dir = std::env::temp_dir().join("rabt-vbcable");
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir)?;
    let zip = dir.join("vbcable.zip");

    set(Some("Downloading VB-CABLE from vb-audio.com…".into()));
    // Official download, then the vendor's own signed installer (asks for
    // administrator approval). Nothing is bundled with Rabt.
    let script = format!(
        "$ErrorActionPreference='Stop'; \
         [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; \
         Invoke-WebRequest -UseBasicParsing -Uri '{VB_CABLE_URL}' -OutFile '{zip}'; \
         Expand-Archive -Force -Path '{zip}' -DestinationPath '{dir}'; \
         $sig = Get-AuthenticodeSignature (Join-Path '{dir}' 'VBCABLE_Setup_x64.exe'); \
         if ($sig.Status -ne 'Valid') {{ throw 'installer signature is not valid' }}",
        zip = zip.display(),
        dir = dir.display(),
    );
    let out = Command::new("powershell")
        .args(["-NoProfile", "-NonInteractive", "-Command", &script])
        .creation_flags(CREATE_NO_WINDOW)
        .output()?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        // Fall back to the vendor page so the user can install by hand.
        let _ = Command::new("cmd")
            .args(["/C", "start", "https://vb-audio.com/Cable/"])
            .creation_flags(CREATE_NO_WINDOW)
            .spawn();
        anyhow::bail!(
            "{} — opened vb-audio.com so you can install it manually.",
            err.lines()
                .find(|l| !l.trim().is_empty())
                .unwrap_or("unknown error")
                .trim()
        );
    }
    set(Some("Installing — approve the Windows prompt…".into()));
    // One administrator prompt: install the signed driver, then name it
    // "Rabt Microphone".
    let installer = dir.join("VBCABLE_Setup_x64.exe");
    crate::vcam::run_elevated(&[
        "--elevated-setup",
        &format!("vbcable={}", installer.display()),
        "audio",
    ])?;
    Ok(match app_facing_name() {
        Some(name) => format!("Virtual microphone ready: choose \"{name}\" in your apps."),
        None => "VB-CABLE installed. Restart your computer if it does not appear yet.".into(),
    })
}

#[cfg(target_os = "macos")]
fn setup(_set: &dyn Fn(Option<String>)) -> anyhow::Result<String> {
    let _ = std::process::Command::new("open")
        .arg("https://existential.audio/blackhole/")
        .spawn();
    Ok("Install BlackHole 2ch (or run: brew install blackhole-2ch), then restart Rabt.".into())
}

#[cfg(all(unix, not(target_os = "macos")))]
fn setup(_set: &dyn Fn(Option<String>)) -> anyhow::Result<String> {
    crate::linux_virtual_mic()?;
    Ok("Virtual microphone created. Restart Rabt, then choose \"Rabt-Microphone\".".into())
}

/// Elevated: gives the cable friendly names, so apps list "Rabt Microphone"
/// instead of "CABLE Output".
#[cfg(windows)]
pub fn rename_endpoints() -> anyhow::Result<()> {
    use windows::Win32::Foundation::PROPERTYKEY;
    use windows::Win32::Media::Audio::*;
    use windows::Win32::System::Com::StructuredStorage::*;
    use windows::Win32::System::Com::*;
    use windows::Win32::System::Variant::VT_LPWSTR;
    use windows::core::{GUID, Interface};

    // PKEY_Device_DeviceDesc: the first part of the endpoint name.
    const DEVICE_DESC: PROPERTYKEY = PROPERTYKEY {
        fmtid: GUID::from_u128(0xa45c254e_df1c_4efd_8020_67d146a850e0),
        pid: 2,
    };

    unsafe {
        let _ = CoInitializeEx(None, COINIT_MULTITHREADED);
        let en: IMMDeviceEnumerator = CoCreateInstance(&MMDeviceEnumerator, None, CLSCTX_ALL)?;
        let list = en.EnumAudioEndpoints(
            eAll,
            DEVICE_STATE(DEVICE_STATE_ACTIVE.0 | DEVICE_STATE_UNPLUGGED.0),
        )?;
        for i in 0..list.GetCount()? {
            let dev = list.Item(i)?;
            let flow = dev.cast::<IMMEndpoint>()?.GetDataFlow()?;
            let store = dev.OpenPropertyStore(STGM_READWRITE)?;
            let desc = store.GetValue(&DEVICE_DESC)?.to_string().to_lowercase();
            let new_name = match flow {
                f if f == eCapture && desc.starts_with("cable out") => "Rabt Microphone",
                f if f == eRender && desc.starts_with("cable in") => "Rabt Audio Link",
                _ => continue,
            };
            // Endpoint names are VT_LPWSTR strings.
            let mut text: Vec<u16> = new_name.encode_utf16().chain(Some(0)).collect();
            let value = std::mem::ManuallyDrop::new(PROPVARIANT {
                Anonymous: PROPVARIANT_0 {
                    Anonymous: std::mem::ManuallyDrop::new(PROPVARIANT_0_0 {
                        vt: VT_LPWSTR,
                        wReserved1: 0,
                        wReserved2: 0,
                        wReserved3: 0,
                        Anonymous: PROPVARIANT_0_0_0 {
                            pwszVal: windows::core::PWSTR(text.as_mut_ptr()),
                        },
                    }),
                },
            });
            store.SetValue(&DEVICE_DESC, &*value)?;
            store.Commit()?;
        }
    }
    Ok(())
}

#[cfg(not(windows))]
pub fn rename_endpoints() -> anyhow::Result<()> {
    Ok(())
}

/// Elevated: run the VB-CABLE installer silently.
#[cfg(windows)]
pub fn install_vbcable(installer: &str) -> anyhow::Result<()> {
    let status = std::process::Command::new(installer)
        .args(["-i", "-h"])
        .status()?;
    anyhow::ensure!(status.success(), "VB-CABLE installer failed");
    Ok(())
}
