//! Input on Linux with Wayland. Compositors ignore the X11 route there, so
//! this makes a virtual keyboard and mouse in the kernel (`/dev/uinput`).
//! Every program sees it as real hardware, Android in Waydroid too.
//!
//! The user needs write access to `/dev/uinput`, see `docs/installing.md`.

use std::io;
use std::process::Command;

use evdev::uinput::VirtualDevice;
use evdev::{AttributeSet, EventType, InputEvent, KeyCode, RelativeAxisCode};

use crate::protocol::{Modifier, MouseButton};

pub struct Uinput(VirtualDevice);

/// True in a Wayland session, where the X11 route reaches only some windows.
pub fn wanted() -> bool {
    std::env::var_os("WAYLAND_DISPLAY").is_some_and(|v| !v.is_empty())
}

impl Uinput {
    pub fn new() -> io::Result<Self> {
        let mut keys = AttributeSet::<KeyCode>::new();
        // All ordinary and media keys (KEY_ESC to KEY_MICMUTE) and three buttons.
        for code in 1..=248 {
            keys.insert(KeyCode::new(code));
        }
        for b in [MouseButton::Left, MouseButton::Right, MouseButton::Middle] {
            keys.insert(button(b));
        }
        let mut axes = AttributeSet::<RelativeAxisCode>::new();
        for a in [
            RelativeAxisCode::REL_X,
            RelativeAxisCode::REL_Y,
            RelativeAxisCode::REL_WHEEL,
            RelativeAxisCode::REL_HWHEEL,
        ] {
            axes.insert(a);
        }
        let device = VirtualDevice::builder()?
            .name("Rabt")
            .with_keys(&keys)?
            .with_relative_axes(&axes)?
            .build()?;
        Ok(Uinput(device))
    }

    pub fn press(&mut self, key: KeyCode, down: bool) -> io::Result<()> {
        self.0
            .emit(&[InputEvent::new(EventType::KEY.0, key.0, down.into())])
    }

    pub fn click(&mut self, key: KeyCode) -> io::Result<()> {
        self.press(key, true)?;
        self.press(key, false)
    }

    pub fn move_by(&mut self, dx: i32, dy: i32) -> io::Result<()> {
        self.axes(RelativeAxisCode::REL_X, dx, RelativeAxisCode::REL_Y, dy)
    }

    /// Positive is down and right. The kernel's wheel counts up as positive.
    pub fn scroll(&mut self, dx: i32, dy: i32) -> io::Result<()> {
        self.axes(
            RelativeAxisCode::REL_HWHEEL,
            dx,
            RelativeAxisCode::REL_WHEEL,
            dy.saturating_neg(),
        )
    }

    fn axes(&mut self, a: RelativeAxisCode, x: i32, b: RelativeAxisCode, y: i32) -> io::Result<()> {
        self.0.emit(&[
            InputEvent::new(EventType::RELATIVE.0, a.0, x),
            InputEvent::new(EventType::RELATIVE.0, b.0, y),
        ])
    }

    /// Types one line. A keyboard only has the keys of its layout (US), so
    /// Arabic and other letters go through `wtype`, if it is installed.
    pub fn text(&mut self, line: &str) -> io::Result<()> {
        let Some(keys) = line.chars().map(us_key).collect::<Option<Vec<_>>>() else {
            let status = Command::new("wtype").arg("--").arg(line).status()?;
            return if status.success() {
                Ok(())
            } else {
                Err(io::Error::other("wtype failed"))
            };
        };
        for (key, shift) in keys {
            if shift {
                self.press(KeyCode::KEY_LEFTSHIFT, true)?;
            }
            let typed = self.click(key);
            if shift {
                self.press(KeyCode::KEY_LEFTSHIFT, false)?;
            }
            typed?;
        }
        Ok(())
    }
}

pub fn button(b: MouseButton) -> KeyCode {
    match b {
        MouseButton::Left => KeyCode::BTN_LEFT,
        MouseButton::Right => KeyCode::BTN_RIGHT,
        MouseButton::Middle => KeyCode::BTN_MIDDLE,
    }
}

pub fn modifier(m: Modifier) -> KeyCode {
    match m {
        Modifier::Ctrl => KeyCode::KEY_LEFTCTRL,
        Modifier::Shift => KeyCode::KEY_LEFTSHIFT,
        Modifier::Alt => KeyCode::KEY_LEFTALT,
        Modifier::Meta => KeyCode::KEY_LEFTMETA,
    }
}

/// The key, and whether Shift is needed, for a character on a US keyboard.
fn us_key(c: char) -> Option<(KeyCode, bool)> {
    // Each row in the order of the kernel's key codes, plain and with Shift.
    const ROWS: [(u16, &str, &str); 5] = [
        (2, "1234567890-=", "!@#$%^&*()_+"),
        (16, "qwertyuiop[]", "QWERTYUIOP{}"),
        (30, "asdfghjkl;'`", "ASDFGHJKL:\"~"),
        (43, "\\zxcvbnm,./", "|ZXCVBNM<>?"),
        (57, " ", " "),
    ];
    if c == '\t' {
        return Some((KeyCode::KEY_TAB, false));
    }
    ROWS.iter().find_map(|(first, plain, shifted)| {
        let at = |row: &str| row.chars().position(|k| k == c);
        at(plain)
            .map(|i| (i, false))
            .or_else(|| at(shifted).map(|i| (i, true)))
            .map(|(i, shift)| (KeyCode::new(first + i as u16), shift))
    })
}

/// Maps protocol key names (see `docs/protocol.md`) to kernel keys.
pub fn key(name: &str) -> Option<KeyCode> {
    let mut chars = name.chars();
    if let (Some(c), None) = (chars.next(), chars.next()) {
        return us_key(c.to_ascii_lowercase()).map(|(key, _)| key);
    }
    Some(match name {
        "enter" => KeyCode::KEY_ENTER,
        "tab" => KeyCode::KEY_TAB,
        "escape" => KeyCode::KEY_ESC,
        "backspace" => KeyCode::KEY_BACKSPACE,
        "delete" => KeyCode::KEY_DELETE,
        "space" => KeyCode::KEY_SPACE,
        "up" => KeyCode::KEY_UP,
        "down" => KeyCode::KEY_DOWN,
        "left" => KeyCode::KEY_LEFT,
        "right" => KeyCode::KEY_RIGHT,
        "home" => KeyCode::KEY_HOME,
        "end" => KeyCode::KEY_END,
        "pageup" => KeyCode::KEY_PAGEUP,
        "pagedown" => KeyCode::KEY_PAGEDOWN,
        "capslock" => KeyCode::KEY_CAPSLOCK,
        "ctrl" => KeyCode::KEY_LEFTCTRL,
        "shift" => KeyCode::KEY_LEFTSHIFT,
        "alt" => KeyCode::KEY_LEFTALT,
        "meta" => KeyCode::KEY_LEFTMETA,
        "play_pause" => KeyCode::KEY_PLAYPAUSE,
        "next" => KeyCode::KEY_NEXTSONG,
        "prev" => KeyCode::KEY_PREVIOUSSONG,
        "mute" => KeyCode::KEY_MUTE,
        "vol_up" => KeyCode::KEY_VOLUMEUP,
        "vol_down" => KeyCode::KEY_VOLUMEDOWN,
        "f1" => KeyCode::KEY_F1,
        "f2" => KeyCode::KEY_F2,
        "f3" => KeyCode::KEY_F3,
        "f4" => KeyCode::KEY_F4,
        "f5" => KeyCode::KEY_F5,
        "f6" => KeyCode::KEY_F6,
        "f7" => KeyCode::KEY_F7,
        "f8" => KeyCode::KEY_F8,
        "f9" => KeyCode::KEY_F9,
        "f10" => KeyCode::KEY_F10,
        "f11" => KeyCode::KEY_F11,
        "f12" => KeyCode::KEY_F12,
        "printscreen" => KeyCode::KEY_SYSRQ,
        "insert" => KeyCode::KEY_INSERT,
        _ => return None,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn characters_match_the_us_layout() {
        for (c, code, shift) in [
            ('1', KeyCode::KEY_1, false),
            ('=', KeyCode::KEY_EQUAL, false),
            (']', KeyCode::KEY_RIGHTBRACE, false),
            ('L', KeyCode::KEY_L, true),
            ('`', KeyCode::KEY_GRAVE, false),
            ('"', KeyCode::KEY_APOSTROPHE, true),
            ('\\', KeyCode::KEY_BACKSLASH, false),
            ('?', KeyCode::KEY_SLASH, true),
            ('@', KeyCode::KEY_2, true),
            (' ', KeyCode::KEY_SPACE, false),
        ] {
            assert_eq!(us_key(c), Some((code, shift)), "{c}");
        }
        assert_eq!(us_key('م'), None);
    }

    #[test]
    fn knows_every_key_the_other_systems_know() {
        for name in ["a", "/", "enter", "f12", "play_pause", "meta", "insert"] {
            assert!(key(name).is_some(), "{name}");
        }
        assert_eq!(key("nope"), None);
    }
}
