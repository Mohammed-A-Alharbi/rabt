//! Input injection. One dedicated thread owns the platform input handle
//! (it is not `Send` on every OS) and receives commands over a channel.

use std::collections::HashSet;
use std::sync::mpsc;
use std::thread;
use std::time::{Duration, Instant};

use enigo::{Axis, Button, Coordinate, Direction, Enigo, Key, Keyboard, Mouse, Settings};
use serde::{Deserialize, Serialize};
use tracing::{error, warn};

use crate::protocol::{Modifier, MouseButton, PressAction};
#[cfg(target_os = "linux")]
use crate::uinput::{self, Uinput};

#[derive(Debug, Serialize, Deserialize)]
pub enum InputCmd {
    Move(i32, i32),
    Button(MouseButton, PressAction, Vec<Modifier>),
    Scroll(i32, i32),
    Key(String, Vec<Modifier>, PressAction),
    Text(String),
    /// Release anything a session left pressed (sent when it disconnects).
    ReleaseAll,
}

/// Sends input to the injection thread, stamped with its arrival time.
#[derive(Clone)]
pub struct InputSender(mpsc::Sender<(Instant, InputCmd)>);

impl InputSender {
    /// A sender whose commands go nowhere (tests).
    #[cfg(test)]
    pub fn disconnected() -> Self {
        InputSender(mpsc::channel().0)
    }

    pub fn send(&self, cmd: InputCmd) -> Result<(), ()> {
        self.0.send((Instant::now(), cmd)).map_err(|_| ())
    }
}

/// Takes the next command, merging pointer moves (and scrolls) that are
/// already waiting behind it. If injection ever falls behind, the pointer
/// jumps to where the finger is now instead of replaying old positions.
/// Anything else (clicks, keys) ends the merge, so order is kept.
fn next_merged(
    rx: &mpsc::Receiver<(Instant, InputCmd)>,
    pending: &mut Option<(Instant, InputCmd)>,
) -> Option<(Instant, InputCmd)> {
    let (t, mut cmd) = match pending.take() {
        Some(c) => c,
        None => rx.recv().ok()?,
    };
    while let Ok((t2, next)) = rx.try_recv() {
        match (&mut cmd, next) {
            (InputCmd::Move(x, y), InputCmd::Move(dx, dy))
            | (InputCmd::Scroll(x, y), InputCmd::Scroll(dx, dy)) => {
                *x = x.saturating_add(dx);
                *y = y.saturating_add(dy);
                crate::perf::INPUT_MERGED.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
            }
            (_, other) => {
                *pending = Some((t2, other));
                break;
            }
        }
    }
    Some((t, cmd))
}

pub fn spawn() -> InputSender {
    let (tx, rx) = mpsc::channel::<(Instant, InputCmd)>();
    thread::Builder::new()
        .name("rabt-input".into())
        .spawn(move || {
            crate::priority::promote_input_thread();
            let mut injector = match Injector::new() {
                Ok(i) => i,
                Err(e) => {
                    error!("input injection unavailable: {e}");
                    // Drain so senders never block or error noisily.
                    for _ in rx {}
                    return;
                }
            };
            // The Windows sign-in screen needs the optional helper service.
            let mut secure = crate::secure_input::Forwarder::new();
            let mut errors = ErrorLog::default();
            let mut pending = None;
            while let Some((arrived, cmd)) = next_merged(&rx, &mut pending) {
                let start = Instant::now();
                crate::perf::INPUT_QUEUE.record(start - arrived);
                if secure.active() {
                    secure.send(&cmd);
                } else if let Err(e) = injector.apply(cmd) {
                    errors.record(&e);
                }
                crate::perf::INPUT_INJECT.record(start.elapsed());
            }
        })
        .expect("spawn input thread");
    InputSender(tx)
}

/// Logs input errors without flooding: the first one, then a count at most
/// every 10 s (a locked screen can fail every event).
#[derive(Default)]
struct ErrorLog {
    last: Option<Instant>,
    suppressed: u32,
}

impl ErrorLog {
    fn record(&mut self, e: &enigo::InputError) {
        if self
            .last
            .is_some_and(|t| t.elapsed() < Duration::from_secs(10))
        {
            self.suppressed += 1;
            return;
        }
        if self.suppressed > 0 {
            warn!("input error: {e} (and {} more)", self.suppressed);
        } else {
            warn!("input error: {e}");
        }
        self.last = Some(Instant::now());
        self.suppressed = 0;
    }
}

/// The platform input handle plus what is currently held down, so a
/// session that drops can release it.
pub struct Injector {
    enigo: Option<Enigo>,
    /// Used instead of `enigo` in a Wayland session.
    #[cfg(target_os = "linux")]
    uinput: Option<Uinput>,
    #[cfg(target_os = "linux")]
    held_codes: Vec<evdev::KeyCode>,
    held_buttons: HashSet<MouseButton>,
    held_keys: Vec<Key>,
}

impl Injector {
    pub fn new() -> Result<Self, enigo::NewConError> {
        #[cfg(target_os = "linux")]
        let uinput = uinput::wanted().then(Uinput::new).and_then(|r| {
            r.inspect_err(|e| warn!("no virtual keyboard and mouse, using X11: {e}"))
                .ok()
        });
        #[cfg(target_os = "linux")]
        let needs_enigo = uinput.is_none();
        #[cfg(not(target_os = "linux"))]
        let needs_enigo = true;
        Ok(Injector {
            enigo: if needs_enigo {
                Some(Enigo::new(&Settings::default())?)
            } else {
                None
            },
            #[cfg(target_os = "linux")]
            uinput,
            #[cfg(target_os = "linux")]
            held_codes: Vec::new(),
            held_buttons: HashSet::new(),
            held_keys: Vec::new(),
        })
    }

    pub fn apply(&mut self, cmd: InputCmd) -> enigo::InputResult<()> {
        #[cfg(target_os = "linux")]
        if let Some(device) = &mut self.uinput {
            return apply_uinput(device, cmd, &mut self.held_codes).map_err(|e| {
                warn!("virtual keyboard and mouse: {e}");
                enigo::InputError::Simulate("the virtual keyboard and mouse failed")
            });
        }
        match &mut self.enigo {
            Some(enigo) => apply(enigo, cmd, &mut self.held_buttons, &mut self.held_keys),
            None => Ok(()),
        }
    }
}

/// The same commands on the kernel's virtual keyboard and mouse.
#[cfg(target_os = "linux")]
fn apply_uinput(
    device: &mut Uinput,
    cmd: InputCmd,
    held: &mut Vec<evdev::KeyCode>,
) -> std::io::Result<()> {
    let (key, mods, action) = match cmd {
        InputCmd::Move(dx, dy) => return device.move_by(dx, dy),
        InputCmd::Scroll(dx, dy) => return device.scroll(dx, dy),
        InputCmd::Text(s) => {
            for (i, line) in s.split('\n').enumerate() {
                if i > 0 {
                    device.click(evdev::KeyCode::KEY_ENTER)?;
                }
                if !line.is_empty() {
                    device.text(line)?;
                }
            }
            return Ok(());
        }
        InputCmd::ReleaseAll => {
            for key in held.drain(..) {
                let _ = device.press(key, false);
            }
            return Ok(());
        }
        InputCmd::Button(b, action, mods) => (uinput::button(b), mods, action),
        InputCmd::Key(name, mods, action) => {
            let Some(key) = uinput::key(&name) else {
                warn!("unknown key name {name:?}");
                return Ok(());
            };
            (key, mods, action)
        }
    };
    match action {
        PressAction::Click => {
            for m in &mods {
                device.press(uinput::modifier(*m), true)?;
            }
            let result = device.click(key);
            for m in mods.iter().rev() {
                let _ = device.press(uinput::modifier(*m), false);
            }
            result
        }
        PressAction::Down => {
            held.push(key);
            device.press(key, true)
        }
        PressAction::Up => {
            held.retain(|k| *k != key);
            device.press(key, false)
        }
    }
}

fn apply(
    enigo: &mut Enigo,
    cmd: InputCmd,
    held_buttons: &mut HashSet<MouseButton>,
    held_keys: &mut Vec<Key>,
) -> enigo::InputResult<()> {
    match cmd {
        InputCmd::Move(dx, dy) => enigo.move_mouse(dx, dy, Coordinate::Rel),
        InputCmd::Scroll(dx, dy) => {
            if dy != 0 {
                enigo.scroll(dy, Axis::Vertical)?;
            }
            if dx != 0 {
                enigo.scroll(dx, Axis::Horizontal)?;
            }
            Ok(())
        }
        InputCmd::Button(b, action, mods) => {
            let button = map_button(b);
            with_mods(enigo, &mods, |enigo| match action {
                PressAction::Click => enigo.button(button, Direction::Click),
                PressAction::Down => {
                    held_buttons.insert(b);
                    enigo.button(button, Direction::Press)
                }
                PressAction::Up => {
                    held_buttons.remove(&b);
                    enigo.button(button, Direction::Release)
                }
            })
        }
        InputCmd::Key(name, mods, action) => {
            let Some(key) = map_key(&name) else {
                warn!("unknown key name {name:?}");
                return Ok(());
            };
            match action {
                PressAction::Click => with_mods(enigo, &mods, |e| e.key(key, Direction::Click)),
                PressAction::Down => {
                    held_keys.push(key);
                    enigo.key(key, Direction::Press)
                }
                PressAction::Up => {
                    held_keys.retain(|k| *k != key);
                    enigo.key(key, Direction::Release)
                }
            }
        }
        InputCmd::Text(s) => {
            // Send newlines as Return so they work in every app.
            let mut first = true;
            for line in s.split('\n') {
                if !first {
                    enigo.key(Key::Return, Direction::Click)?;
                }
                first = false;
                if !line.is_empty() {
                    enigo.text(line)?;
                }
            }
            Ok(())
        }
        InputCmd::ReleaseAll => {
            for b in held_buttons.drain() {
                let _ = enigo.button(map_button(b), Direction::Release);
            }
            for k in held_keys.drain(..) {
                let _ = enigo.key(k, Direction::Release);
            }
            Ok(())
        }
    }
}

fn with_mods(
    enigo: &mut Enigo,
    mods: &[Modifier],
    f: impl FnOnce(&mut Enigo) -> enigo::InputResult<()>,
) -> enigo::InputResult<()> {
    for m in mods {
        enigo.key(map_mod(*m), Direction::Press)?;
    }
    let r = f(enigo);
    for m in mods.iter().rev() {
        let _ = enigo.key(map_mod(*m), Direction::Release);
    }
    r
}

fn map_button(b: MouseButton) -> Button {
    match b {
        MouseButton::Left => Button::Left,
        MouseButton::Right => Button::Right,
        MouseButton::Middle => Button::Middle,
    }
}

fn map_mod(m: Modifier) -> Key {
    match m {
        Modifier::Ctrl => Key::Control,
        Modifier::Shift => Key::Shift,
        Modifier::Alt => Key::Alt,
        Modifier::Meta => Key::Meta,
    }
}

/// Maps protocol key names (see `docs/protocol.md`) to platform keys.
pub fn map_key(name: &str) -> Option<Key> {
    let mut chars = name.chars();
    if let (Some(c), None) = (chars.next(), chars.next()) {
        return Some(if c == ' ' {
            Key::Space
        } else {
            Key::Unicode(c.to_ascii_lowercase())
        });
    }
    let key = match name {
        "enter" => Key::Return,
        "tab" => Key::Tab,
        "escape" => Key::Escape,
        "backspace" => Key::Backspace,
        "delete" => Key::Delete,
        "space" => Key::Space,
        "up" => Key::UpArrow,
        "down" => Key::DownArrow,
        "left" => Key::LeftArrow,
        "right" => Key::RightArrow,
        "home" => Key::Home,
        "end" => Key::End,
        "pageup" => Key::PageUp,
        "pagedown" => Key::PageDown,
        "capslock" => Key::CapsLock,
        "ctrl" => Key::Control,
        "shift" => Key::Shift,
        "alt" => Key::Alt,
        "meta" => Key::Meta,
        "play_pause" => Key::MediaPlayPause,
        "next" => Key::MediaNextTrack,
        "prev" => Key::MediaPrevTrack,
        "mute" => Key::VolumeMute,
        "vol_up" => Key::VolumeUp,
        "vol_down" => Key::VolumeDown,
        "f1" => Key::F1,
        "f2" => Key::F2,
        "f3" => Key::F3,
        "f4" => Key::F4,
        "f5" => Key::F5,
        "f6" => Key::F6,
        "f7" => Key::F7,
        "f8" => Key::F8,
        "f9" => Key::F9,
        "f10" => Key::F10,
        "f11" => Key::F11,
        "f12" => Key::F12,
        #[cfg(not(target_os = "macos"))]
        "printscreen" => Key::PrintScr,
        #[cfg(not(target_os = "macos"))]
        "insert" => Key::Insert,
        _ => return None,
    };
    Some(key)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn waiting_moves_merge_but_clicks_keep_their_place() {
        let (tx, rx) = mpsc::channel();
        let t = Instant::now();
        for c in [
            InputCmd::Move(1, 2),
            InputCmd::Move(3, 4),
            InputCmd::Button(MouseButton::Left, PressAction::Click, vec![]),
            InputCmd::Move(5, 0),
            InputCmd::Scroll(0, 1),
            InputCmd::Scroll(0, 2),
        ] {
            tx.send((t, c)).unwrap();
        }
        drop(tx);
        let mut pending = None;
        let mut got = vec![];
        while let Some((_, c)) = next_merged(&rx, &mut pending) {
            got.push(format!("{c:?}"));
        }
        assert_eq!(
            got,
            [
                "Move(4, 6)",
                "Button(Left, Click, [])",
                "Move(5, 0)",
                "Scroll(0, 3)"
            ]
        );
    }

    #[test]
    fn maps_common_keys() {
        assert_eq!(map_key("a"), Some(Key::Unicode('a')));
        assert_eq!(map_key("A"), Some(Key::Unicode('a')));
        assert_eq!(map_key("enter"), Some(Key::Return));
        assert_eq!(map_key("f12"), Some(Key::F12));
        assert_eq!(map_key("nope"), None);
    }
}
