//! LAN discovery: broadcast a small beacon once a second so phones on the
//! same network can list this computer. The beacon never contains secrets;
//! the phone still needs the pairing code (or its stored token) to connect.

use std::net::{Ipv4Addr, SocketAddr};
use std::time::Duration;

use serde_json::json;
use tokio::net::UdpSocket;

use crate::protocol::{DISCOVERY_PORT, PROTOCOL_VERSION, host_os};
use crate::state::SharedRef;

pub async fn run(shared: SharedRef) {
    let sock = match UdpSocket::bind(("0.0.0.0", 0)).await {
        Ok(s) => s,
        Err(e) => {
            tracing::warn!("discovery disabled: {e}");
            return;
        }
    };
    if let Err(e) = sock.set_broadcast(true) {
        tracing::warn!("discovery disabled: {e}");
        return;
    }
    let beacon = json!({
        "rabt": PROTOCOL_VERSION,
        "name": shared.name,
        "os": host_os(),
        "port": shared.port,
        // First 16 hex chars: lets the phone match a beacon to a paired
        // computer whose full fingerprint it already pinned.
        "fp": &shared.fingerprint[..16],
    })
    .to_string();

    let mut tick = tokio::time::interval(Duration::from_secs(1));
    loop {
        tick.tick().await;
        if !shared.inner.lock().config.discovery {
            continue;
        }
        for target in broadcast_targets() {
            let _ = sock.send_to(beacon.as_bytes(), target).await;
        }
    }
}

fn broadcast_targets() -> Vec<SocketAddr> {
    let mut out = vec![SocketAddr::from((Ipv4Addr::BROADCAST, DISCOVERY_PORT))];
    for iface in if_addrs::get_if_addrs().unwrap_or_default() {
        if let if_addrs::IfAddr::V4(v4) = iface.addr
            && let Some(b) = v4.broadcast
            && !v4.ip.is_loopback()
        {
            out.push(SocketAddr::from((b, DISCOVERY_PORT)));
        }
    }
    out.dedup();
    out
}
