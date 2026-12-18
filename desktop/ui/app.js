// Rabt Desktop window. Plain JS, no build step.
//
// The Rust side (src/bridge.rs) sends a `changed` event when something
// happens; the page then asks for a snapshot and re-renders. Rendering
// builds HTML and patches it into the page (`morph`), so focus, hover,
// a dragged slider and the camera <img> survive every update.
//
// English is the source text: t(text) and tf(template, ...values) translate it with the
// table from i18n.rs. Every literal passed to t/tf must have an Arabic entry
// (a Rust test checks this file).

"use strict";

const { invoke, convertFileSrc } = window.__TAURI__.core;
const { listen } = window.__TAURI__.event;

let S = null; // latest snapshot
let AR = {}; // English → Arabic
let page = "devices";
const ui = {
  pairMore: false,
  confirmDefaults: false,
  confirmReset: false,
  wifiRequested: {}, // device_id → ms
  micTest: { state: "idle" }, // idle | recording | done
  camTest: { state: "idle" }, // idle | running | done
  dragging: false,
};

// ---------------------------------------------------------------- text

function t(en) {
  return (S && S.arabic && AR[en]) || en;
}

function tf(en, ...args) {
  let i = 0;
  return t(en).replace(/\{\}/g, () => String(args[i++] ?? ""));
}

function esc(s) {
  return String(s ?? "").replace(
    /[&<>"']/g,
    (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c],
  );
}

/** Text that may hold names or numbers in the other script. */
function iso(s) {
  return `<bdi>${esc(s)}</bdi>`;
}

function ago(secs) {
  const d = Math.max(0, Math.floor(Date.now() / 1000) - secs);
  if (d < 60) return t("just now");
  if (d < 3600) return tf("{} min ago", Math.floor(d / 60));
  if (d < 86400) return tf("{} h ago", Math.floor(d / 3600));
  return tf("{} days ago", Math.floor(d / 86400));
}

function platformLabel(p) {
  if (p === "ios") return "iPhone / iPad";
  if (p === "android") return "Android";
  return t("Phone");
}

function us(v) {
  return v < 1000 ? `${v} µs` : `${(v / 1000).toFixed(1)} ms`;
}

// ---------------------------------------------------------------- icons

const ICONS = {
  phone:
    '<rect x="6.5" y="3" width="11" height="18" rx="3"/><path d="M10.5 18h3"/>',
  mic: '<rect x="8.5" y="3" width="7" height="11.5" rx="3.5"/><path d="M5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21"/>',
  camera:
    '<rect x="3" y="6.5" width="13" height="11" rx="2"/><path d="M17 11l4.5-3.5v9L17 13z" fill="currentColor"/>',
  gear: '<circle cx="12" cy="12" r="3"/><circle cx="12" cy="12" r="6"/><path d="M12 3.5v3M12 17.5v3M3.5 12h3M17.5 12h3M6 6l2.1 2.1M15.9 15.9 18 18M6 18l2.1-2.1M15.9 8.1 18 6" stroke-width="2.2"/>',
  touch: '<rect x="3.5" y="6" width="17" height="12" rx="3"/><path d="M12 13.5V18"/>',
  list: '<circle cx="5" cy="7" r="1.3" fill="currentColor"/><circle cx="5" cy="12" r="1.3" fill="currentColor"/><circle cx="5" cy="17" r="1.3" fill="currentColor"/><path d="M8.5 7H20M8.5 12H20M8.5 17H20"/>',
};

function icon(name, size = 22) {
  return `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">${ICONS[name]}</svg>`;
}

// ---------------------------------------------------------------- widgets

function check(id, on, label, disabled = false) {
  return `<label class="check${disabled ? " disabled" : ""}"><input type="checkbox" data-check="${id}"${on ? " checked" : ""}${disabled ? " disabled" : ""}><span>${esc(label)}</span></label>`;
}

function btn(action, label, cls = "", extra = "") {
  return `<button class="btn ${cls}" data-action="${action}" ${extra}>${esc(label)}</button>`;
}

function pill(text, cls = "") {
  return `<span class="pill ${cls}">${esc(text)}</span>`;
}

function readyLine(label, name) {
  return `<div class="row wrap"><span class="okmark"></span><span>${esc(label)}</span><span class="strong">${iso(name)}</span></div>`;
}

function serviceChip(name, label, via) {
  const text = via ? `${esc(t(label))} · <bdi>${esc(via)}</bdi>` : esc(t(label));
  return `<span class="chip${via ? " on" : ""}">${icon(name, 18)}<span>${text}</span></span>`;
}

// ---------------------------------------------------------------- sidebar

const PAGES = [
  ["devices", "Devices", "phone"],
  ["media", "Mic & Camera", "mic"],
  ["settings", "Settings", "gear"],
  ["activity", "Activity", "list"],
];

function sidebar() {
  const links = S.devices.reduce((n, d) => n + (d.usb ? 1 : 0) + (d.wifi ? 1 : 0), 0);
  const media = S.mic.active || S.camera.active;
  const nav = PAGES.map(([id, label, ic]) => {
    let badge = "";
    if (id === "devices" && links > 0) badge = '<span class="dot" style="background:var(--accent)"></span>';
    if (id === "media" && media) badge = '<span class="dot" style="background:var(--danger)"></span>';
    return `<button class="nav${page === id ? " on" : ""}" data-page="${id}">${icon(ic)}<span class="label">${esc(t(label))}</span>${badge}</button>`;
  }).join("");
  const status =
    links > 0
      ? `<span class="dot" style="background:var(--accent)"></span>${esc(tf("{} link(s) active", links))}`
      : `<span class="dot" style="background:var(--muted)"></span>${esc(t("Waiting for a phone"))}`;
  return `<div class="brand"><img src="icon.png" alt=""><div class="name">Rabt</div><div class="host">${iso(S.name)}</div></div>${nav}<div class="status">${status}</div>`;
}

// ---------------------------------------------------------------- devices

function devicesPage() {
  if (S.devices.length === 0) {
    return `<div class="hero">
      <img class="logo" src="icon.png" alt="">
      <div class="hi">${esc(tf("Hi, {}", S.name))}</div>
      <div class="title">${esc(t("Searching for devices…"))}</div>
      <p class="lead muted">${esc(t("Open Rabt on your phone and scan this code. Phones on the same Wi-Fi\nalso see this computer under Nearby, and Android phones can use USB."))}</p>
      ${pairing(190)}
    </div><div class="gap"></div>${pairedList()}`;
  }
  return `<h1>${esc(t("Devices"))}</h1>
    <p class="lead muted">${esc(t("Phones connected now, and every phone that has paired with this computer."))}</p>
    ${S.devices.map(deviceCard).join("")}
    ${pairedList()}
    <div class="card">
      <div class="row"><h2>${esc(t("Pair another phone"))}</h2>
        <span class="end">${btn("pair-more", ui.pairMore ? t("Hide") : t("Show code"))}</span></div>
      ${ui.pairMore ? `<div class="gap"></div>${pairing(150)}` : ""}
    </div>`;
}

let qrCache = { key: "", svg: "" };

function pairing(size) {
  const key = `${S.pair_code}|${isDark()}|${S.port}`;
  if (qrCache.key !== key) {
    qrCache.key = key;
    invoke("qr", { dark: isDark() }).then((svg) => {
      qrCache.svg = svg;
      render();
    });
  }
  const code = `${S.pair_code.slice(0, 3)} ${S.pair_code.slice(3)}`;
  const net = S.addrs.length ? S.addrs.join(", ") : t("no network");
  return `<div class="pairing">
    <div class="qr" style="--qr:${size}px" data-keep="${esc(qrCache.key)}">${qrCache.svg}</div>
    <div class="small muted" style="margin-top:10px">${esc(t("or enter this code"))}</div>
    <div class="code mono ltr">${esc(code)}</div>
    ${S.locked ? `<div class="danger">${esc(t("Too many wrong attempts — wait 30 seconds"))}</div>` : ""}
    <button class="link" data-action="new-code">${esc(t("New code"))}</button>
    <div class="tiny muted" style="margin-top:4px">${esc(tf("{} · port {}", net, S.port))}</div>
  </div>`;
}

function deviceCard(d) {
  const links = [];
  if (d.usb) links.push(pill(`USB${d.usb[0] != null ? ` · ${d.usb[0]} ms` : ""}`, "ok ltr"));
  if (d.wifi) {
    links.push(pill(`Wi-Fi${d.wifi[0] != null ? ` · ${d.wifi[0]} ms` : ""}`, "ok ltr"));
  } else {
    const asked = ui.wifiRequested[d.device_id];
    if (asked && Date.now() - asked < 12000) {
      links.push(`<span class="spinner"></span><span class="small muted">${esc(t("Joining over Wi-Fi…"))}</span>`);
    } else if (d.usb) {
      const net = S.addrs.length > 0;
      const tip = net
        ? t("One-time setup: the phone learns this computer's Wi-Fi address and keeps a Wi-Fi link, so the trackpad works without the cable.")
        : t("This computer is not on a network");
      links.push(
        btn("wifi", t("+ Connect via Wi-Fi"), "small", `data-id="${esc(d.device_id)}" title="${esc(tip)}"${net ? "" : " disabled"}`),
      );
    }
  }
  return `<div class="card">
    <div class="row">
      <span class="device-icon">${icon("phone", 24)}</span>
      <div class="grow">
        <div class="row wrap"><span class="device-name">${iso(d.name)}</span><span class="small muted">${esc(platformLabel(d.platform))}</span></div>
        <div class="row wrap" style="margin-top:4px">${links.join("")}</div>
      </div>
      ${btn("disconnect", t("Disconnect"), "", `data-id="${esc(d.device_id)}"`)}
    </div>
    <div class="row wrap" style="margin-top:12px">
      <span class="small muted">${esc(t("In use:"))}</span>
      ${serviceChip("touch", "Trackpad & keyboard", d.input)}
      ${serviceChip("mic", "Microphone", d.mic)}
      ${serviceChip("camera", "Camera", d.camera)}
    </div>
  </div>`;
}

function pairedList() {
  if (S.paired.length === 0) return "";
  const rows = S.paired
    .map((d) => {
      const seen = d.online ? t("connected now") : tf("last seen {}", ago(d.last_seen));
      return `<div class="row paired-row">
        <span class="dot" style="background:${d.online ? "var(--accent)" : "var(--line)"}"></span>
        <div class="grow"><div class="strong">${iso(d.name)}</div>
          <div class="small muted">${esc(platformLabel(d.platform))} · ${esc(seen)}</div></div>
        ${btn("forget", t("Forget"), "", `data-id="${esc(d.device_id)}" title="${esc(t("Revoke this phone's access"))}"`)}
      </div>`;
    })
    .join("");
  return `<h2 style="margin:4px 0 8px">${esc(t("Paired phones"))}</h2><div class="card">${rows}</div>`;
}

// ---------------------------------------------------------------- media

function mediaPage() {
  return `<h1>${esc(t("Mic & Camera"))}</h1>
    <p class="lead muted">${esc(t("Preview and test what your phone sends, and make it available to Zoom, Meet, Teams…"))}</p>
    <div class="columns">${micCard()}${cameraCard()}</div>`;
}

function micCard() {
  const m = S.mic;
  const segs = Array.from({ length: 28 }, (_, i) => {
    const cls = i > 23 ? "high" : i > 18 ? "mid" : "";
    return `<i class="${cls}"></i>`;
  }).join("");
  let test = "";
  const mt = ui.micTest;
  if (mt.state === "recording") {
    const left = Math.max(0, Math.ceil(4 - (Date.now() - mt.started) / 1000));
    test = `<span class="spinner"></span><span>${esc(tf("Speak now… {} s", left))}</span>`;
  } else {
    test = btn("mic-test", t("Test microphone"), "", m.active ? "" : `disabled title="${esc(t("Turn on the microphone in the phone app first"))}"`);
    if (mt.state === "done") {
      if (mt.peak == null) {
        test += `<span class="danger">${esc(t("No audio arrived from the phone."))}</span>`;
      } else {
        const db = Math.round(20 * Math.log10(Math.max(mt.peak, 1e-5)));
        test +=
          mt.peak < 0.01
            ? `<span class="warn">${esc(tf("Very quiet ({} dB). Is the mic muted on the phone?", db))}</span>`
            : `<span class="good">${esc(tf("Working: peak {} dB. Playing it back now.", db))}</span>`;
      }
    }
  }
  const gain = Math.round(S.config.mic_gain * 100);
  let vmic;
  if (m.app_name) {
    vmic =
      readyLine(t("In Zoom, Meet or Teams choose the microphone"), m.app_name) +
      (m.needs_rename
        ? `<div style="margin-top:6px">${btn("vmic-rename", t('Rename it to "Rabt Microphone"'), "", `title="${esc(t("One Windows administrator prompt"))}"`)}</div>`
        : "");
  } else {
    vmic = `<div class="warn strong">${esc(t("Apps can't see the phone microphone yet"))}</div>
      <div class="small muted">${esc(t("A virtual audio cable turns Rabt's audio into a microphone that every app can select. One-time setup."))}</div>
      <div style="margin-top:8px">${btn("vmic-setup", t("Set up virtual microphone"), "primary", m.setup_running ? "disabled" : "")}</div>`;
  }
  if (m.setup) {
    vmic += `<div class="small muted" style="margin-top:6px">${esc(m.setup)}</div>`;
    if (!m.setup_running) vmic += `<button class="link small" data-action="vmic-refresh">${esc(t("Refresh devices"))}</button>`;
  }
  return `<div class="card">
    <div class="row">${icon("mic")}<h2>${esc(t("Microphone"))}</h2>
      <span class="end">${m.active ? pill(t("LIVE"), "live") : pill(t("OFF"))}</span></div>
    <div class="meter" id="meter" data-keep="meter">${segs}</div>
    <div class="small muted">${esc(m.active ? t("Speak into your phone — the meter should move.") : t("Turn on the microphone in the phone app (Mic & Camera)."))}</div>
    <div class="row wrap" style="margin-top:10px">${test}</div>
    <div class="row wrap" style="margin-top:14px">
      <span>${esc(t("Volume boost"))}</span>
      <input type="range" id="gain" min="100" max="400" step="10" value="${gain}">
      <span class="mono ltr" id="gain-label">${gain} %</span>
      ${gain > 100 ? btn("gain-reset", t("Reset"), "small") : ""}
    </div>
    <div class="tiny muted">${esc(t("Makes the phone's voice louder in Zoom, Meet and other apps. Saved for next time."))}</div>
    <div class="sep"></div>
    ${vmic}
  </div>`;
}

function cameraCard() {
  const c = S.camera;
  const hasFrame = c.active && c.width > 0;
  const aspect = hasFrame ? `${c.width} / ${c.height}` : "16 / 9";
  const width = hasFrame && c.height > c.width ? `min(100%, calc(460px * ${c.width} / ${c.height}))` : "100%";
  const placeholder = hasFrame
    ? ""
    : `<span class="placeholder">${esc(c.active ? t("Waiting for video…") : t("Turn on the camera in the phone app"))}</span>`;
  let test = "";
  const ct = ui.camTest;
  if (ct.state === "running") {
    test = `<span class="spinner"></span><span>${esc(t("Measuring the stream…"))}</span>`;
  } else {
    test = btn("cam-test", t("Test camera"), "", c.active ? "" : `disabled title="${esc(t("Turn on the camera in the phone app first"))}"`);
    if (S.os === "windows" && c.vcam === "ready") {
      test += btn("camera-app", t("Open Windows Camera app"), "", `title="${esc(t("See the Rabt camera exactly as other apps do"))}"`);
    }
  }
  const results =
    ct.state === "done"
      ? ct.items
          .map(([ok, text]) => `<div class="result"><span class="dot" style="background:${ok ? "var(--accent)" : "var(--warn)"}"></span><span>${esc(text)}</span></div>`)
          .join("")
      : "";
  let vcam = "";
  if (c.vcam === "ready") vcam = readyLine(t("In Zoom, Meet or Teams choose the camera"), c.vcam_text);
  else if (c.vcam === "busy") vcam = `<div class="row"><span class="spinner"></span><span class="small muted">${esc(c.vcam_text)}</span></div>`;
  else if (c.vcam === "setup")
    vcam = `<div class="warn strong">${esc(t("Apps can't see the phone camera yet"))}</div>
      <div class="small muted">${esc(c.vcam_text)}</div>
      <div style="margin-top:8px">${btn("vcam-setup", t("Set up virtual camera"), "primary")}</div>`;
  else vcam = `<div class="small muted">${esc(c.vcam_text)}</div>`;
  return `<div class="card">
    <div class="row">${icon("camera")}<h2>${esc(t("Camera"))}</h2>
      <span class="end row">${c.active ? pill(t("LIVE"), "live") + pill(tf("{} fps", c.fps), "ok ltr") : pill(t("OFF"))}</span></div>
    <div class="preview" style="aspect-ratio:${aspect};width:${width}">
      <canvas id="cam" data-keep="cam" style="${hasFrame ? "" : "display:none"}"></canvas>${placeholder}</div>
    ${hasFrame ? `<div class="small muted">${esc(tf("{} × {} · {} frames/s", c.width, c.height, c.fps))}</div>` : ""}
    <div class="row wrap" style="margin-top:10px">${test}</div>${results}
    <div class="sep"></div>
    ${vcam}
  </div>`;
}

// ---------------------------------------------------------------- settings

function settingsPage() {
  const c = S.config;
  const choice = (key, value, label) =>
    `<button class="btn choice${c[key] === value ? " on" : ""}" data-set="${key}" data-value="${value}">${esc(label)}</button>`;
  let signin = "";
  if (S.signin) {
    const s = S.signin;
    const on = ["running", "stopped", "outdated"].includes(s.status);
    const notes = {
      running: t("On. While this PC is locked you can type your PIN from the phone."),
      stopped: t("Installed but not running. Turn it off and on again to repair it."),
      outdated: t("Installed for a different version of Rabt. Turn it off and on again to update it."),
      not_installed: t("Windows keeps the PIN / password screen separate from normal apps. This adds a small Rabt service (one administrator prompt) that works only while the PC is locked, and only for Rabt."),
      busy: s.message,
      failed: tf("Could not change it: {}", s.message),
    };
    signin = `<div class="card"><h2>${esc(t("Sign-in screen"))}</h2>
      ${check("signin", on, t("Use the trackpad and keyboard on the Windows sign-in screen"), s.status === "busy")}
      <div class="small muted">${esc(notes[s.status])}</div></div>`;
  }
  const mac =
    S.os === "macos"
      ? `<div class="card"><h2>${esc(t("Permissions"))}</h2><div>${esc(t("Allow Rabt in System Settings → Privacy & Security → Accessibility so the trackpad and keyboard can control this Mac."))}</div></div>`
      : "";
  let reset;
  if (!ui.confirmDefaults) {
    reset = `<div class="row wrap">${btn("defaults", t("Reset settings to defaults"))}<span class="small muted">${esc(t("Paired phones stay paired."))}</span></div>`;
  } else {
    reset = `<div>${esc(t("Restore all settings on this page and the microphone output?"))}</div>
      <div class="row" style="margin-top:8px">${btn("defaults-yes", t("Reset"), "primary")}${btn("defaults-no", t("Cancel"))}</div>`;
  }
  reset += '<div class="sep"></div>';
  if (!ui.confirmReset) {
    reset += `<div class="row wrap">${btn("identity", t("Reset identity…"))}<span class="small muted">${esc(t("Forgets every phone; all must pair again."))}</span></div>`;
  } else {
    reset += `<div class="danger">${esc(t("Forget all phones and create a new identity on next start?"))}</div>
      <div class="row" style="margin-top:8px">${btn("identity-yes", t("Reset identity"), "primary")}${btn("identity-no", t("Cancel"))}</div>`;
  }
  return `<h1 style="margin-bottom:12px">${esc(t("Settings"))}</h1>
    <div class="card"><h2>${esc(t("General"))}</h2>
      ${check("autostart", c.autostart, t("Start Rabt when I sign in"))}
      ${check("start_minimized", c.start_minimized, t(S.os === "macos" ? "Start hidden in the menu bar" : "Start hidden in the tray"))}
      <div class="small muted">${esc(t("Phones reconnect by themselves as soon as Rabt is running."))}</div>
      <div class="small muted">${esc(t(S.os === "macos" ? "Closing the window keeps Rabt running in the menu bar, so phones stay connected." : "Closing the window keeps Rabt running in the tray, so phones stay connected."))}</div></div>
    ${signin}
    <div class="card"><h2>${esc(t("Appearance"))}</h2>
      <div class="small muted label-row">${esc(t("Theme"))}</div>
      <div class="row wrap">${choice("theme", "system", t("System"))}${choice("theme", "light", t("Light"))}${choice("theme", "dark", t("Dark"))}</div>
      <div class="small muted label-row">${esc(t("Language"))}</div>
      <div class="row wrap">${choice("language", "system", t("System"))}${choice("language", "en", "English")}<button class="btn choice${c.language === "ar" ? " on" : ""}" data-set="language" data-value="ar" lang="ar">العربية</button></div>
    </div>
    <div class="card"><h2>${esc(t("Connection"))}</h2>
      ${check("adb_reverse", c.adb_reverse, t("Android USB debugging (adb), for developers"))}
      <div class="small muted">${esc(t("Phones connect over the cable by turning on USB tethering (Android) or Personal Hotspot (iPhone); that needs nothing on this computer."))}</div>
      <div class="small muted">${esc(tf("USB status: {}", S.usb_status))}</div>
      ${check("discovery", c.discovery, t("Let phones on this network find this computer"))}
      <div class="tiny muted" style="margin-top:6px">${esc(tf("Port {} · Fingerprint {}…", S.port, "\u0001")).replace("\u0001", `<bdi class="mono">${esc(S.fingerprint)}</bdi>`)}</div>
    </div>
    ${mac}
    <div class="card"><h2 style="margin-bottom:8px">${esc(t("Reset"))}</h2>${reset}</div>
    <div class="card"><h2>${esc(t("About"))}</h2>
      <div>${esc(tf("Rabt Desktop {} · MIT License", S.version))}</div>
      <div class="small muted">${esc(t("Settings folder: {}").replace("{}", ""))}<bdi class="ltr" style="user-select:text">${esc(S.dir)}</bdi></div>
      <div class="small muted">${esc(t("Local-first: nothing leaves your network."))}</div></div>`;
}

// ---------------------------------------------------------------- activity

function activityPage() {
  const head = [t("Step"), t("Count"), "P50", "P95", "P99", t("Max")].map((h) => `<th>${esc(h)}</th>`).join("");
  const rows = S.perf
    .map((r) => {
      const v = (x) => (r.count === 0 ? "–" : us(x));
      return `<tr><td>${esc(r.name)}</td><td class="mono">${r.count}</td><td class="mono ltr">${v(r.p50)}</td><td class="mono ltr">${v(r.p95)}</td><td class="mono ltr">${v(r.p99)}</td><td class="mono ltr">${v(r.max)}</td></tr>`;
    })
    .join("");
  const sched = S.scheduling.length
    ? `<div class="tiny muted" style="margin-top:6px">${esc(tf("Scheduling: {}", S.scheduling.join(" · ")))}</div>`
    : "";
  const logs = S.logs.length
    ? S.logs.map((l) => `<div>${esc(l)}</div>`).join("")
    : `<div class="muted">${esc(t("Nothing yet."))}</div>`;
  return `<h1 style="margin-bottom:8px">${esc(t("Activity"))}</h1>
    <div class="card">
      <div class="row"><span style="font-size:16px">${esc(t("Performance"))}</span><span class="end">${btn("perf-reset", t("Reset"), "small")}</span></div>
      <div class="small muted">${esc(t("Time each step takes on this computer, measured continuously."))}</div>
      <table class="perf"><thead><tr>${head}</tr></thead><tbody>${rows}</tbody></table>
      <div class="tiny muted" style="margin-top:6px">${esc(tf("Stale pointer moves merged instead of replayed: {}", S.merged))}</div>
      ${sched}
    </div>
    <div style="font-size:15px;margin-top:16px">${esc(t("Log"))}</div>
    <div class="muted" style="margin-bottom:8px">${esc(t("Newest first. Times are UTC."))}</div>
    <div class="card logs mono" dir="ltr">${logs}</div>`;
}

// ---------------------------------------------------------------- approval

function approval() {
  const a = S.approval;
  if (!a) return "";
  return `<div class="overlay"><div class="dialog">
    <span class="device-icon">${icon("phone", 28)}</span>
    <div style="font-size:20px;font-weight:700">${esc(t("Allow this phone?"))}</div>
    <div style="font-size:16px;margin-top:4px">${iso(a.name)}</div>
    <div class="small muted">${esc(platformLabel(a.platform))} · <bdi>${esc(a.addr)}</bdi></div>
    <div class="small muted" style="margin-top:10px">${esc(t("It will be able to use this computer's mouse and keyboard and send microphone and camera. Only allow phones you own."))}</div>
    <div class="row">${btn("deny", t("Don't allow"), "", `data-id="${a.id}"`)}${btn("allow", t("Allow"), "primary", `data-id="${a.id}"`)}</div>
  </div></div>`;
}

// ---------------------------------------------------------------- render

function isDark() {
  const theme = S ? S.config.theme : "system";
  if (theme === "dark") return true;
  if (theme === "light") return false;
  return window.matchMedia("(prefers-color-scheme: dark)").matches;
}

function applyChrome() {
  const root = document.documentElement;
  root.classList.toggle("dark", isDark());
  const lang = S.arabic ? "ar" : "en";
  if (root.lang !== lang) {
    root.lang = lang;
    root.dir = S.arabic ? "rtl" : "ltr";
  }
}

/** Patches `el`'s children to match `html`, keeping unchanged nodes. */
function patch(el, html) {
  const next = document.createElement(el.tagName);
  next.innerHTML = html;
  morphChildren(el, next);
}

function morphChildren(from, to) {
  const a = Array.from(from.childNodes);
  const b = Array.from(to.childNodes);
  b.forEach((nb, i) => {
    const na = a[i];
    if (!na) {
      from.appendChild(nb);
    } else if (na.nodeType !== nb.nodeType || na.nodeName !== nb.nodeName) {
      from.replaceChild(nb, na);
    } else if (na.nodeType === Node.TEXT_NODE) {
      if (na.nodeValue !== nb.nodeValue) na.nodeValue = nb.nodeValue;
    } else if (na.nodeType === Node.ELEMENT_NODE) {
      morphElement(na, nb);
    }
  });
  for (let i = a.length - 1; i >= b.length; i--) a[i].remove();
}

function morphElement(a, b) {
  for (const { name, value } of Array.from(b.attributes)) {
    if (a.getAttribute(name) !== value) a.setAttribute(name, value);
  }
  for (const { name } of Array.from(a.attributes)) {
    // A canvas's size is set by code; removing it would clear the picture.
    if (a.tagName === "CANVAS" && (name === "width" || name === "height")) continue;
    if (!b.hasAttribute(name)) a.removeAttribute(name);
  }
  if (a.tagName === "INPUT") {
    if (a.type === "checkbox") a.checked = b.hasAttribute("checked");
    else if (document.activeElement !== a && !ui.dragging) a.value = b.getAttribute("value");
    return;
  }
  // Kept nodes (camera image, level meter, QR) are only rebuilt when their key changes.
  if (a.hasAttribute("data-keep") && a.dataset.built === a.getAttribute("data-keep")) return;
  morphChildren(a, b);
  if (a.hasAttribute("data-keep")) a.dataset.built = a.getAttribute("data-keep");
}

function render() {
  if (!S) return;
  applyChrome();
  patch(document.getElementById("sidebar"), sidebar());
  const body = { devices: devicesPage, media: mediaPage, settings: settingsPage, activity: activityPage }[page]();
  patch(document.getElementById("main"), body);
  patch(document.getElementById("modal"), approval());
  if (page === "media") startMediaLoops();
}

async function refresh() {
  try {
    S = await invoke("snapshot");
    render();
  } catch (e) {
    console.error(e);
  }
}

// ---------------------------------------------------------------- media loops

let mediaLoop = false;
let camLoading = false;
let lastSeq = -1;

function startMediaLoops() {
  if (mediaLoop) return;
  mediaLoop = true;
  const camUrl = convertFileSrc("camera", "rabt");
  let lastVisible = 0;
  const tick = async () => {
    if (page !== "media" || !S) {
      mediaLoop = false;
      return;
    }
    const now = performance.now();
    // Level meter, about 20 times a second.
    const meter = document.getElementById("meter");
    if (meter) {
      const level = S.mic.active ? await invoke("mic_level") : 0;
      const lit = Math.round(Math.pow(Math.min(1, level), 0.6) * 28);
      meter.querySelectorAll("i").forEach((seg, i) => seg.classList.toggle("on", i < lit));
    }
    // Camera: ask the computer to keep frames, and load the newest one.
    if (S.camera.active) {
      if (now - lastVisible > 300) {
        lastVisible = now;
        invoke("preview_visible");
      }
      const canvas = document.getElementById("cam");
      if (canvas && !camLoading && S.camera.seq !== lastSeq) {
        camLoading = true;
        const seq = S.camera.seq;
        const next = new Image();
        // Drawn only once fully decoded: the previous frame stays on screen
        // until then, so the preview never flashes blank or shows a broken
        // image (an <img> whose src changes goes empty while it reloads).
        next.onload = () => {
          if (canvas.width !== next.naturalWidth || canvas.height !== next.naturalHeight) {
            canvas.width = next.naturalWidth;
            canvas.height = next.naturalHeight;
          }
          canvas.getContext("2d").drawImage(next, 0, 0);
          lastSeq = seq;
          camLoading = false;
        };
        next.onerror = () => {
          camLoading = false;
        };
        next.src = `${camUrl}?s=${seq}`;
      }
    }
    // Mic test countdown.
    if (ui.micTest.state === "recording") {
      if (Date.now() - ui.micTest.started >= 4000) {
        const peak = await invoke("mic_test_finish");
        ui.micTest = { state: "done", peak };
      }
      render();
    }
    setTimeout(tick, 50);
  };
  tick();
}

// ---------------------------------------------------------------- events

const ACTIONS = {
  "new-code": () => invoke("rotate_code"),
  "pair-more": () => {
    ui.pairMore = !ui.pairMore;
  },
  wifi: (el) => {
    ui.wifiRequested[el.dataset.id] = Date.now();
    setTimeout(render, 12100);
    return invoke("connect_wifi", { deviceId: el.dataset.id });
  },
  disconnect: (el) => invoke("disconnect", { deviceId: el.dataset.id }),
  forget: (el) => invoke("forget", { deviceId: el.dataset.id }),
  allow: (el) => invoke("approve", { id: Number(el.dataset.id), allow: true }),
  deny: (el) => invoke("approve", { id: Number(el.dataset.id), allow: false }),
  "mic-test": () => {
    ui.micTest = { state: "recording", started: Date.now() };
    return invoke("mic_test_start");
  },
  "cam-test": () => {
    const start = S.camera.total;
    const t0 = Date.now();
    ui.camTest = { state: "running" };
    setTimeout(async () => {
      await refresh();
      const c = S.camera;
      const fps = ((c.total - start) * 1000) / (Date.now() - t0);
      const items = [[fps >= 20, tf("Receiving video at {} fps", Math.round(fps))]];
      if (c.width) items.push([Math.max(c.width, c.height) >= 640, tf("Resolution {} × {}", c.width, c.height)]);
      items.push(
        c.vcam === "ready"
          ? [true, tf('Apps can use it as "{}"', c.vcam_text)]
          : [false, t("Virtual camera not set up yet (see below)")],
      );
      ui.camTest = { state: "done", items };
      render();
    }, 3000);
  },
  "camera-app": () => invoke("open_camera_app"),
  "gain-reset": () => {
    S.config.mic_gain = 1;
    return invoke("set_mic_gain", { gain: 1, save: true });
  },
  "vmic-setup": () => invoke("vmic_setup"),
  "vmic-rename": () => invoke("vmic_rename"),
  "vmic-refresh": () => invoke("vmic_refresh"),
  "vcam-setup": () => invoke("vcam_setup"),
  defaults: () => {
    ui.confirmDefaults = true;
  },
  "defaults-no": () => {
    ui.confirmDefaults = false;
  },
  "defaults-yes": () => {
    ui.confirmDefaults = false;
    return invoke("reset_defaults");
  },
  identity: () => {
    ui.confirmReset = true;
  },
  "identity-no": () => {
    ui.confirmReset = false;
  },
  "identity-yes": () => {
    ui.confirmReset = false;
    return invoke("reset_identity");
  },
  "perf-reset": () => invoke("perf_reset"),
};

document.addEventListener("click", async (e) => {
  const nav = e.target.closest("[data-page]");
  if (nav) {
    page = nav.dataset.page;
    document.getElementById("main").scrollTop = 0;
    render();
    return;
  }
  const set = e.target.closest("[data-set]");
  if (set) {
    await invoke("set_config", { patch: { [set.dataset.set]: set.dataset.value } });
    await refresh();
    return;
  }
  const el = e.target.closest("[data-action]");
  if (el && !el.disabled) {
    await ACTIONS[el.dataset.action]?.(el);
    render();
    refresh();
  }
});

document.addEventListener("change", async (e) => {
  const box = e.target.closest("[data-check]");
  if (!box) return;
  const key = box.dataset.check;
  if (key === "signin") {
    await invoke("signin_set", { on: box.checked });
  } else {
    await invoke("set_config", { patch: { [key]: box.checked } });
  }
  refresh();
});

document.addEventListener("input", (e) => {
  if (e.target.id !== "gain") return;
  ui.dragging = true;
  const gain = Number(e.target.value) / 100;
  document.getElementById("gain-label").textContent = `${e.target.value} %`;
  invoke("set_mic_gain", { gain, save: false });
});

document.addEventListener("change", (e) => {
  if (e.target.id !== "gain") return;
  ui.dragging = false;
  const gain = Number(e.target.value) / 100;
  S.config.mic_gain = gain;
  invoke("set_mic_gain", { gain, save: true }).then(refresh);
});

window.matchMedia("(prefers-color-scheme: dark)").addEventListener("change", render);

// No browser context menu or page reload keys in an app window.
document.addEventListener("contextmenu", (e) => {
  if (!e.target.closest(".logs")) e.preventDefault();
});

(async () => {
  AR = await invoke("strings");
  await refresh();
  listen("changed", refresh);
  // Slow fallback, and keeps "last seen" times fresh.
  setInterval(refresh, 2000);
})();
