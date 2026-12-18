//! Secure WebSocket server: TLS (pinned self-signed cert) + pairing +
//! message dispatch.

use std::net::SocketAddr;
use std::sync::Arc;
use std::time::{Duration, Instant};

use anyhow::{Result, anyhow, bail};
use futures_util::{SinkExt, StreamExt};
use rustls::pki_types::{CertificateDer, PrivateKeyDer, PrivatePkcs8KeyDer};
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::{Notify, mpsc};
use tokio_rustls::TlsAcceptor;
use tokio_tungstenite::tungstenite::Message;

use crate::config::{self, Identity, TrustedDevice};
use crate::input::InputCmd;
use crate::protocol::{ClientMsg, MediaKind, PROTOCOL_VERSION, ServerMsg, host_os};
use crate::state::{SessionInfo, SharedRef};

const MAX_FAILED_ATTEMPTS: u32 = 5;
const LOCKOUT: Duration = Duration::from_secs(30);
const HELLO_TIMEOUT: Duration = Duration::from_secs(10);
const MAX_PENDING_HANDSHAKES: usize = 16;
const MAX_MESSAGE_BYTES: usize = 4 * 1024 * 1024;
/// A session with no traffic for this long is considered dead.
const IDLE_TIMEOUT: Duration = Duration::from_secs(20);

pub async fn run(shared: SharedRef, identity: Identity) -> Result<()> {
    let tls = rustls::ServerConfig::builder()
        .with_no_client_auth()
        .with_single_cert(
            vec![CertificateDer::from(identity.cert_der)],
            PrivateKeyDer::Pkcs8(PrivatePkcs8KeyDer::from(identity.key_der)),
        )?;
    let acceptor = TlsAcceptor::from(Arc::new(tls));
    let listener = TcpListener::bind(("0.0.0.0", shared.port)).await?;
    shared.log(format!("Listening on port {}", shared.port));

    // Caps connections that have not finished TLS + hello, so a LAN peer
    // cannot pile up half-open handshakes.
    let pending = Arc::new(tokio::sync::Semaphore::new(MAX_PENDING_HANDSHAKES));
    loop {
        // A failed accept (e.g. out of sockets) must not stop the server.
        let (tcp, addr) = match listener.accept().await {
            Ok(v) => v,
            Err(e) => {
                tracing::warn!("accept failed: {e}");
                tokio::time::sleep(Duration::from_millis(200)).await;
                continue;
            }
        };
        let Ok(permit) = pending.clone().try_acquire_owned() else {
            tracing::debug!("too many pending handshakes, dropping {addr}");
            continue;
        };
        let acceptor = acceptor.clone();
        let shared = shared.clone();
        tokio::spawn(async move {
            if let Err(e) = handle(shared.clone(), acceptor, tcp, addr, permit).await {
                tracing::debug!("connection {addr} ended: {e:#}");
            }
        });
    }
}

async fn handle(
    shared: SharedRef,
    acceptor: TlsAcceptor,
    tcp: TcpStream,
    addr: SocketAddr,
    permit: tokio::sync::OwnedSemaphorePermit,
) -> Result<()> {
    tcp.set_nodelay(true)?;
    // Video frames are the largest messages (a 1080p JPEG is ~300 KB).
    let ws_config = tokio_tungstenite::tungstenite::protocol::WebSocketConfig::default()
        .max_message_size(Some(MAX_MESSAGE_BYTES))
        .max_frame_size(Some(MAX_MESSAGE_BYTES));
    let ws = tokio::time::timeout(HELLO_TIMEOUT, async {
        let tls = acceptor.accept(tcp).await?;
        anyhow::Ok(tokio_tungstenite::accept_async_with_config(tls, Some(ws_config)).await?)
    })
    .await
    .map_err(|_| anyhow!("handshake timeout"))??;
    let (mut sink, mut stream) = ws.split();

    // ---- handshake -------------------------------------------------------
    let first = tokio::time::timeout(HELLO_TIMEOUT, stream.next())
        .await
        .map_err(|_| anyhow!("hello timeout"))?
        .ok_or_else(|| anyhow!("closed before hello"))??;
    let Message::Text(text) = first else {
        bail!("expected hello");
    };
    let ClientMsg::Hello {
        v,
        device_id,
        name,
        platform,
        token,
        code,
        via,
    } = serde_json::from_str(text.as_str())?
    else {
        bail!("expected hello");
    };

    let send = |m: &ServerMsg| Message::Text(serde_json::to_string(m).unwrap().into());

    if v != PROTOCOL_VERSION {
        sink.send(send(&error(
            "version",
            "Please update Rabt on both devices.",
        )))
        .await?;
        bail!("protocol version mismatch: {v}");
    }
    let name = sanitize(&name, 64);
    let platform = sanitize(&platform, 16);
    let device_id = sanitize(&device_id, 64);
    // adb reverse arrives on loopback; USB tethering / Personal Hotspot is a
    // network of its own, so there the phone says which link it used.
    let usb = addr.ip().is_loopback() || via.as_deref() == Some("usb");
    if device_id.is_empty() {
        bail!("empty device id");
    }

    let issued = match authenticate(&shared, &device_id, &name, token, code) {
        Ok(Auth::Known) => None,
        Ok(Auth::CodeAccepted) => {
            // A correct code alone does not pair: the person at this computer
            // must allow the phone. This stops relayed or guessed codes.
            if !ask_approval(&shared, &name, &platform, addr, usb).await {
                sink.send(send(&error(
                    "denied",
                    "Pairing was not allowed on the computer.",
                )))
                .await?;
                bail!("pairing denied for {addr}");
            }
            Some(add_trusted(&shared, &device_id, &name, &platform))
        }
        Err(e) => {
            sink.send(send(&e)).await?;
            bail!("auth failed for {addr}");
        }
    };

    sink.send(send(&ServerMsg::Welcome {
        v: PROTOCOL_VERSION,
        name: shared.name.clone(),
        os: host_os().to_string(),
        token: issued,
    }))
    .await?;

    // ---- session ---------------------------------------------------------
    let id = shared.next_session_id();
    let kick = Arc::new(Notify::new());
    let last_input = Arc::new(std::sync::atomic::AtomicU64::new(0));
    // Writer task so replies never block input handling.
    let (out_tx, mut out_rx) = mpsc::channel::<ServerMsg>(32);
    // Authenticated: no longer counts as a pending handshake.
    drop(permit);
    shared.inner.lock().sessions.push(SessionInfo {
        id,
        device_id: device_id.clone(),
        name: name.clone(),
        platform: platform.clone(),
        usb,
        rtt_ms: None,
        audio: false,
        camera: false,
        input_ms: last_input.clone(),
        kick: kick.clone(),
        out: out_tx.clone(),
    });
    // Always tell the phone where to find us on Wi-Fi.
    let _ = out_tx.try_send(hosts_msg(&shared, false));
    let via = if usb { "USB" } else { "Wi-Fi" };
    shared.log(format!("{name} connected via {via} ({addr})"));

    let writer = tokio::spawn(async move {
        while let Some(m) = out_rx.recv().await {
            if sink.send(send(&m)).await.is_err() {
                break;
            }
        }
        let _ = sink.close().await;
    });

    let result = session_loop(&shared, id, &mut stream, &out_tx, &kick, &last_input).await;

    // ---- cleanup ---------------------------------------------------------
    // Give the writer a moment to deliver a queued "revoked" message and
    // close the socket cleanly, so the phone does not reconnect at once.
    drop(out_tx);
    let mut writer = writer;
    if tokio::time::timeout(Duration::from_millis(500), &mut writer)
        .await
        .is_err()
    {
        writer.abort();
    }
    let _ = shared.input.send(InputCmd::ReleaseAll);
    // A phone may use several links at once (e.g. trackpad over Wi-Fi, mic
    // over USB): only stop a stream when no remaining session carries it.
    let stop_audio = {
        let mut inner = shared.inner.lock();
        let s = inner.sessions.iter().find(|s| s.id == id);
        let (had_audio, had_camera) = s.map(|s| (s.audio, s.camera)).unwrap_or_default();
        inner.sessions.retain(|s| s.id != id);
        if had_camera && !inner.sessions.iter().any(|s| s.camera) {
            inner.camera = None;
        }
        had_audio && !inner.sessions.iter().any(|s| s.audio)
    };
    if stop_audio {
        shared.audio.stop();
    }
    shared.log(format!("{name} disconnected"));
    result
}

pub fn hosts_msg(shared: &SharedRef, enable_wifi: bool) -> ServerMsg {
    ServerMsg::Hosts {
        hosts: crate::state::Shared::lan_addrs()
            .iter()
            .map(|a| a.to_string())
            .collect(),
        port: shared.port,
        enable_wifi,
    }
}

fn error(code: &str, message: &str) -> ServerMsg {
    ServerMsg::Error {
        code: code.into(),
        message: message.into(),
    }
}

fn sanitize(s: &str, max: usize) -> String {
    s.chars().filter(|c| !c.is_control()).take(max).collect()
}

enum Auth {
    /// A trusted phone presented its token.
    Known,
    /// The pairing code was right; the computer user must still approve.
    CodeAccepted,
}

const APPROVAL_TIMEOUT: Duration = Duration::from_secs(60);

/// Shows "Allow this phone?" in the window and waits for an answer.
async fn ask_approval(
    shared: &SharedRef,
    name: &str,
    platform: &str,
    addr: SocketAddr,
    usb: bool,
) -> bool {
    let (tx, rx) = tokio::sync::oneshot::channel();
    let id = shared.next_session_id();
    shared
        .inner
        .lock()
        .pending_approvals
        .push(crate::state::PendingApproval {
            id,
            name: name.to_string(),
            platform: platform.to_string(),
            addr: if usb {
                "USB".into()
            } else {
                addr.ip().to_string()
            },
            reply: Some(tx),
        });
    shared.repaint();
    let allowed = matches!(
        tokio::time::timeout(APPROVAL_TIMEOUT, rx).await,
        Ok(Ok(true))
    );
    shared.inner.lock().pending_approvals.retain(|p| p.id != id);
    shared.repaint();
    if !allowed {
        shared.log(format!("Pairing request from {name} was not allowed"));
    }
    allowed
}

/// Trusts a newly approved phone and returns its token.
fn add_trusted(shared: &SharedRef, device_id: &str, name: &str, platform: &str) -> String {
    let token = config::new_token();
    let now = config::now_secs();
    let mut inner = shared.inner.lock();
    inner.trusted.retain(|d| d.device_id != device_id);
    inner.trusted.push(TrustedDevice {
        device_id: device_id.to_string(),
        name: name.to_string(),
        platform: platform.to_string(),
        token_sha256: config::sha256_hex(token.as_bytes()),
        paired_at: now,
        last_seen: now,
    });
    drop(inner);
    shared.save_trusted();
    shared.log(format!("Paired new device: {name}"));
    token
}

/// Checks the token or pairing code. Returns the error to send back.
fn authenticate(
    shared: &SharedRef,
    device_id: &str,
    name: &str,
    token: Option<String>,
    code: Option<String>,
) -> std::result::Result<Auth, ServerMsg> {
    let mut inner = shared.inner.lock();

    // Known device presenting its token.
    if let Some(token) = token {
        let hash = config::sha256_hex(token.as_bytes());
        if let Some(d) = inner
            .trusted
            .iter_mut()
            .find(|d| d.device_id == device_id && config::ct_eq(&d.token_sha256, &hash))
        {
            d.last_seen = config::now_secs();
            d.name = name.to_string();
            drop(inner);
            shared.save_trusted();
            return Ok(Auth::Known);
        }
        if code.is_none() {
            return Err(error(
                "not_trusted",
                "This computer no longer trusts this phone. Pair again.",
            ));
        }
    }

    // New pairing with the one-time code.
    let Some(code) = code else {
        return Err(error(
            "pair_required",
            "Enter the pairing code shown on the computer.",
        ));
    };
    if let Some(until) = inner.locked_until {
        if Instant::now() < until {
            return Err(error(
                "locked",
                "Too many attempts. Wait 30 seconds and try again.",
            ));
        }
        inner.locked_until = None;
    }
    if !config::ct_eq(code.trim(), &inner.pair_code) {
        inner.failed_attempts += 1;
        if inner.failed_attempts >= MAX_FAILED_ATTEMPTS {
            inner.locked_until = Some(Instant::now() + LOCKOUT);
            inner.pair_code = config::new_pair_code();
            inner.failed_attempts = 0;
        }
        return Err(error("bad_code", "Wrong pairing code."));
    }

    // One-time code: rotate as soon as it is used, approved or not.
    inner.pair_code = config::new_pair_code();
    inner.failed_attempts = 0;
    if inner.pending_approvals.len() >= 3 {
        return Err(error("busy", "Another phone is waiting for approval."));
    }
    Ok(Auth::CodeAccepted)
}

async fn session_loop<S>(
    shared: &SharedRef,
    id: u64,
    stream: &mut S,
    out: &mpsc::Sender<ServerMsg>,
    kick: &Notify,
    last_input: &std::sync::atomic::AtomicU64,
) -> Result<()>
where
    S: futures_util::Stream<Item = Result<Message, tokio_tungstenite::tungstenite::Error>> + Unpin,
{
    // Media frames received on this connection, by MediaKind.
    let mut media_received = [0u64; 3];
    loop {
        let msg = tokio::select! {
            _ = kick.notified() => {
                let _ = out.send(error("revoked", "Disconnected from the computer.")).await;
                return Ok(());
            }
            r = tokio::time::timeout(IDLE_TIMEOUT, stream.next()) => match r {
                Err(_) => bail!("idle timeout"),
                Ok(None) => return Ok(()),
                Ok(Some(m)) => m?,
            },
        };
        match msg {
            Message::Text(t) => {
                let parsed: ClientMsg = match serde_json::from_str(t.as_str()) {
                    Ok(m) => m,
                    Err(e) => {
                        tracing::debug!("bad message: {e}");
                        continue;
                    }
                };
                if !dispatch(shared, id, parsed, out, last_input).await {
                    return Ok(());
                }
            }
            Message::Binary(b) => {
                let Some((&tag, payload)) = b.split_first() else {
                    continue;
                };
                let kind = MediaKind::from_byte(tag);
                if let Some(k) = kind {
                    // A running total, so a confirmation lost to a full
                    // queue is made up by the next one.
                    let n = &mut media_received[k as usize];
                    *n += 1;
                    let _ = out.try_send(ServerMsg::MediaAck { k: k as u8, n: *n });
                }
                match kind {
                    Some(MediaKind::AudioPcm16) => shared.audio.push(payload),
                    Some(MediaKind::VideoJpeg) => {
                        // Decoding happens on the video thread so it never
                        // delays input or audio on this connection.
                        shared.inner.lock().count_camera_frame();
                        crate::video::submit(payload.to_vec());
                    }
                    None => {}
                }
            }
            Message::Close(_) => return Ok(()),
            _ => {}
        }
    }
}

/// Handles one control message. Returns `false` to end the session.
async fn dispatch(
    shared: &SharedRef,
    id: u64,
    msg: ClientMsg,
    out: &mpsc::Sender<ServerMsg>,
    last_input: &std::sync::atomic::AtomicU64,
) -> bool {
    let input = |c: InputCmd| {
        let _ = shared.input.send(c);
        last_input.store(
            crate::config::now_secs() * 1000,
            std::sync::atomic::Ordering::Relaxed,
        );
    };
    match msg {
        ClientMsg::Hello { .. } => {}
        ClientMsg::Move { dx, dy } => {
            input(InputCmd::Move(dx.clamp(-2000, 2000), dy.clamp(-2000, 2000)))
        }
        ClientMsg::Button { b, action, mods } => input(InputCmd::Button(b, action, mods)),
        ClientMsg::Scroll { dx, dy } => {
            input(InputCmd::Scroll(dx.clamp(-50, 50), dy.clamp(-50, 50)))
        }
        ClientMsg::Key { k, mods, action } => input(InputCmd::Key(k, mods, action)),
        ClientMsg::Text { s } => {
            if s.len() <= 4096 {
                input(InputCmd::Text(s))
            }
        }
        ClientMsg::Ping { ts, rtt } => {
            let _ = out.send(ServerMsg::Pong { ts }).await;
            if let Some(rtt) = rtt {
                let mut inner = shared.inner.lock();
                if let Some(s) = inner.sessions.iter_mut().find(|s| s.id == id) {
                    s.rtt_ms = Some(rtt);
                }
                drop(inner);
                shared.repaint();
            }
        }
        ClientMsg::AudioStart { rate, ch: _ } => {
            shared.audio.start(rate.clamp(8_000, 96_000));
            set_flag(shared, id, |s| s.audio = true);
            // Give the audio thread a moment to open the device.
            tokio::time::sleep(Duration::from_millis(150)).await;
            let sink = shared.audio.active_sink.lock().clone();
            let _ = out
                .send(ServerMsg::AudioStatus {
                    ok: sink.is_some(),
                    sink,
                })
                .await;
            shared.log("Microphone stream started");
        }
        ClientMsg::AudioStop => {
            set_flag(shared, id, |s| s.audio = false);
            if !shared.inner.lock().sessions.iter().any(|s| s.audio) {
                shared.audio.stop();
            }
            shared.log("Microphone stream stopped");
        }
        ClientMsg::CameraStart => {
            set_flag(shared, id, |s| s.camera = true);
            shared.log("Camera stream started");
        }
        ClientMsg::CameraStop => {
            set_flag(shared, id, |s| s.camera = false);
            let mut inner = shared.inner.lock();
            if !inner.sessions.iter().any(|s| s.camera) {
                inner.camera = None;
            }
            drop(inner);
            shared.log("Camera stream stopped");
        }
        ClientMsg::Bye => return false,
    }
    true
}

fn set_flag(shared: &SharedRef, id: u64, f: impl FnOnce(&mut SessionInfo)) {
    if let Some(s) = shared.inner.lock().sessions.iter_mut().find(|s| s.id == id) {
        f(s);
    }
    shared.repaint();
}

#[cfg(test)]
mod tests {
    use super::*;

    fn shared() -> SharedRef {
        static N: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(0);
        let n = N.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
        let dir = std::env::temp_dir().join(format!("rabt-test-{}-{n}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        let input = crate::input::InputSender::disconnected();
        crate::state::Shared::new(
            dir,
            config::Config::default(),
            "ab".repeat(32),
            input,
            crate::audio::spawn(None),
        )
    }

    #[test]
    fn right_code_needs_approval_and_is_single_use() {
        let s = shared();
        let code = s.inner.lock().pair_code.clone();
        let r = authenticate(&s, "phone-1", "Phone", None, Some(code.clone()));
        assert!(matches!(r, Ok(Auth::CodeAccepted)));
        // Not trusted until the person at the computer allows it.
        assert!(s.inner.lock().trusted.is_empty());
        // The code rotated: replaying it fails.
        assert!(authenticate(&s, "phone-2", "Other", None, Some(code)).is_err());
    }

    #[test]
    fn wrong_codes_lock_pairing() {
        let s = shared();
        for _ in 0..MAX_FAILED_ATTEMPTS {
            assert!(authenticate(&s, "x", "X", None, Some("000000x".into())).is_err());
        }
        let code = s.inner.lock().pair_code.clone();
        let r = authenticate(&s, "x", "X", None, Some(code));
        assert!(matches!(r, Err(ServerMsg::Error { ref code, .. }) if code == "locked"));
    }

    #[test]
    fn token_of_another_device_is_rejected() {
        let s = shared();
        let token = add_trusted(&s, "phone-1", "Phone", "android");
        assert!(matches!(
            authenticate(&s, "phone-1", "Phone", Some(token.clone()), None),
            Ok(Auth::Known)
        ));
        assert!(authenticate(&s, "phone-2", "Thief", Some(token), None).is_err());
    }
}
