//! Wire protocol shared with the mobile app (see `docs/protocol.md`).
//!
//! Control traffic is JSON in WebSocket text frames, tagged by `"t"`.
//! Media traffic uses WebSocket binary frames whose first byte is a
//! [`MediaKind`] tag.

use serde::{Deserialize, Serialize};

/// Protocol version. Bump on breaking changes.
pub const PROTOCOL_VERSION: u32 = 1;

/// Default TCP port for the secure WebSocket session.
pub const DEFAULT_PORT: u16 = 47800;

/// UDP port the desktop broadcasts discovery beacons on.
pub const DISCOVERY_PORT: u16 = 47801;

#[derive(Debug, Clone, Copy, Deserialize, Serialize, PartialEq, Eq, Hash)]
#[serde(rename_all = "snake_case")]
pub enum MouseButton {
    Left,
    Right,
    Middle,
}

#[derive(Debug, Clone, Copy, Deserialize, Serialize, PartialEq, Eq, Default)]
#[serde(rename_all = "snake_case")]
pub enum PressAction {
    /// Press and release.
    #[default]
    Click,
    Down,
    Up,
}

#[derive(Debug, Clone, Copy, Deserialize, Serialize, PartialEq, Eq, Hash)]
#[serde(rename_all = "snake_case")]
pub enum Modifier {
    Ctrl,
    Shift,
    Alt,
    /// Windows key on Windows, Command on macOS, Super on Linux.
    Meta,
}

#[derive(Debug, Deserialize)]
#[serde(tag = "t", rename_all = "snake_case")]
pub enum ClientMsg {
    Hello {
        v: u32,
        device_id: String,
        name: String,
        platform: String,
        #[serde(default)]
        token: Option<String>,
        #[serde(default)]
        code: Option<String>,
        /// The phone's link: "usb" (adb or the cable's tethering network)
        /// or "wifi". Only used for labels.
        #[serde(default)]
        via: Option<String>,
    },
    Move {
        dx: i32,
        dy: i32,
    },
    Button {
        b: MouseButton,
        #[serde(default)]
        action: PressAction,
        #[serde(default)]
        mods: Vec<Modifier>,
    },
    Scroll {
        #[serde(default)]
        dx: i32,
        #[serde(default)]
        dy: i32,
    },
    Key {
        k: String,
        #[serde(default)]
        mods: Vec<Modifier>,
        #[serde(default)]
        action: PressAction,
    },
    Text {
        s: String,
    },
    Ping {
        ts: u64,
        #[serde(default)]
        rtt: Option<u32>,
    },
    AudioStart {
        rate: u32,
        #[serde(default = "one")]
        #[allow(dead_code)]
        ch: u16,
    },
    AudioStop,
    CameraStart,
    CameraStop,
    Bye,
}

fn one() -> u16 {
    1
}

#[derive(Debug, Serialize)]
#[serde(tag = "t", rename_all = "snake_case")]
pub enum ServerMsg {
    Welcome {
        v: u32,
        name: String,
        /// `windows`, `macos` or `linux`: lets the phone adapt its UI.
        os: String,
        /// Only present right after pairing; the phone stores it.
        #[serde(skip_serializing_if = "Option::is_none")]
        token: Option<String>,
    },
    Error {
        code: String,
        message: String,
    },
    Pong {
        ts: u64,
    },
    /// This computer's local network addresses. Sent on every connection so
    /// the phone can reach it over Wi-Fi; `enable_wifi` asks the phone to
    /// turn its Wi-Fi link on (the one-time "Connect via Wi-Fi" button).
    Hosts {
        hosts: Vec<String>,
        port: u16,
        enable_wifi: bool,
    },
    /// Tells the phone whether the desktop has a usable audio sink.
    AudioStatus {
        ok: bool,
        sink: Option<String>,
    },
    /// Media frames of kind `k` received so far on this connection. The
    /// phone keeps only a few frames unconfirmed and skips the rest, so a
    /// slow moment drops frames instead of building up delay.
    #[serde(rename = "mack")]
    MediaAck {
        k: u8,
        n: u64,
    },
}

#[repr(u8)]
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MediaKind {
    /// Signed 16-bit little-endian PCM at the rate given in `audio_start`.
    AudioPcm16 = 1,
    /// One JPEG-encoded video frame.
    VideoJpeg = 2,
}

impl MediaKind {
    pub fn from_byte(b: u8) -> Option<Self> {
        match b {
            1 => Some(Self::AudioPcm16),
            2 => Some(Self::VideoJpeg),
            _ => None,
        }
    }
}

pub fn host_os() -> &'static str {
    if cfg!(target_os = "windows") {
        "windows"
    } else if cfg!(target_os = "macos") {
        "macos"
    } else {
        "linux"
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_key_with_defaults() {
        let m: ClientMsg = serde_json::from_str(r#"{"t":"key","k":"c","mods":["ctrl"]}"#).unwrap();
        match m {
            ClientMsg::Key { k, mods, action } => {
                assert_eq!(k, "c");
                assert_eq!(mods, vec![Modifier::Ctrl]);
                assert_eq!(action, PressAction::Click);
            }
            _ => panic!("wrong variant"),
        }
    }

    #[test]
    fn serializes_welcome_without_token() {
        let s = serde_json::to_string(&ServerMsg::Welcome {
            v: 1,
            name: "pc".into(),
            os: "linux".into(),
            token: None,
        })
        .unwrap();
        assert_eq!(s, r#"{"t":"welcome","v":1,"name":"pc","os":"linux"}"#);
    }
}
