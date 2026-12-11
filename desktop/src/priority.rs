//! Thread scheduling, per kind of work.
//!
//! The process itself stays at normal priority, so Rabt never competes with
//! games, builds or video editors as a whole. Only two small,
//! latency-critical threads are promoted:
//! * input injection: tiny bursts of work that decide how the pointer feels;
//! * audio playback: must never miss the sound card's deadline.
//!
//! Heavy work (camera decoding) runs at normal or lower priority and drops
//! stale frames instead of taking CPU from other apps.
//!
//! Every change is per thread, needs no extra permissions, and ends with the
//! thread. Nothing global (power plans, timer resolution, affinity) is
//! touched. What was applied is listed on the Activity page.

use parking_lot::Mutex;

static APPLIED: Mutex<Vec<String>> = Mutex::new(Vec::new());

fn note(what: &str, ok: bool) {
    let line = format!("{what}: {}", if ok { "applied" } else { "not permitted" });
    let mut a = APPLIED.lock();
    if !a.contains(&line) {
        a.push(line);
    }
}

/// The scheduling changes in effect, for diagnostics.
pub fn applied() -> Vec<String> {
    APPLIED.lock().clone()
}

/// Input injection thread: highest normal priority (not real-time), and
/// opted out of Windows power throttling so it is never parked on an
/// efficiency core while the pointer moves.
pub fn promote_input_thread() {
    #[cfg(windows)]
    {
        use windows::Win32::System::Threading::{
            GetCurrentThread, SetThreadInformation, SetThreadPriority,
            THREAD_POWER_THROTTLING_STATE, THREAD_PRIORITY_HIGHEST, ThreadPowerThrottling,
        };
        unsafe {
            let ok = SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_HIGHEST).is_ok();
            note("Input thread priority: highest (Windows)", ok);
            // ControlMask = EXECUTION_SPEED, StateMask = 0: never EcoQoS.
            let state = THREAD_POWER_THROTTLING_STATE {
                Version: 1,
                ControlMask: 1,
                StateMask: 0,
            };
            let ok = SetThreadInformation(
                GetCurrentThread(),
                ThreadPowerThrottling,
                &state as *const _ as *const _,
                std::mem::size_of::<THREAD_POWER_THROTTLING_STATE>() as u32,
            )
            .is_ok();
            note("Input thread: no power throttling (EcoQoS off)", ok);
        }
    }
    #[cfg(target_os = "macos")]
    note(
        "Input thread QoS: user-interactive (macOS)",
        macos::set_qos(macos::USER_INTERACTIVE),
    );
    #[cfg(target_os = "linux")]
    note(
        "Input thread nice -5 (Linux; needs CAP_SYS_NICE)",
        linux::set_nice(-5),
    );
}

/// Audio playback thread (the sound card's callback).
pub fn promote_audio_thread() {
    #[cfg(windows)]
    {
        use windows::Win32::System::Threading::{
            AvSetMmThreadCharacteristicsW, GetCurrentThread, SetThreadPriority,
            THREAD_PRIORITY_HIGHEST,
        };
        use windows::core::w;
        unsafe {
            let mut task = 0u32;
            let mmcss = AvSetMmThreadCharacteristicsW(w!("Pro Audio"), &mut task).is_ok();
            note("Audio thread: MMCSS \"Pro Audio\" (Windows)", mmcss);
            if !mmcss {
                let ok = SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_HIGHEST).is_ok();
                note("Audio thread priority: highest (Windows)", ok);
            }
        }
    }
    #[cfg(target_os = "macos")]
    note(
        "Audio thread QoS: user-interactive (macOS)",
        macos::set_qos(macos::USER_INTERACTIVE),
    );
    // Linux: PipeWire/PulseAudio already schedule their own real-time thread.
}

/// Camera decoding: normal priority, and on Linux slightly lower, so a busy
/// computer gives the CPU to the user's own apps first. Frames that cannot
/// be decoded in time are simply skipped.
pub fn configure_media_thread() {
    #[cfg(target_os = "macos")]
    note(
        "Camera thread QoS: user-initiated (macOS)",
        macos::set_qos(macos::USER_INITIATED),
    );
    #[cfg(target_os = "linux")]
    note("Camera thread nice +5 (Linux)", linux::set_nice(5));
    #[cfg(windows)]
    note("Camera thread priority: normal (Windows)", true);
}

#[cfg(target_os = "macos")]
mod macos {
    pub const USER_INTERACTIVE: u32 = 0x21;
    pub const USER_INITIATED: u32 = 0x19;
    unsafe extern "C" {
        fn pthread_set_qos_class_self_np(qos: u32, relative_priority: i32) -> i32;
    }
    pub fn set_qos(qos: u32) -> bool {
        unsafe { pthread_set_qos_class_self_np(qos, 0) == 0 }
    }
}

#[cfg(target_os = "linux")]
mod linux {
    unsafe extern "C" {
        fn setpriority(which: i32, who: u32, prio: i32) -> i32;
        fn gettid() -> i32;
    }
    /// Per-thread nice value (Linux applies PRIO_PROCESS to a thread id).
    pub fn set_nice(nice: i32) -> bool {
        unsafe { setpriority(0, gettid() as u32, nice) == 0 }
    }
}
