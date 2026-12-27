# Installing Rabt

You need **Rabt Desktop** on the computer and **Rabt Mobile** on the phone or tablet.
Download both from the project's **Releases** page.

## Rabt Desktop

### Windows 10 / 11

1. Download `rabt-desktop-windows-x64.zip` and extract it anywhere.
2. Run `rabt-desktop.exe`.
3. When Windows Firewall asks, allow access on **Private networks**.
4. SmartScreen may warn because the binary is not code-signed: *More info → Run anyway*.
5. The window uses Microsoft Edge WebView2, which comes with Windows 11 and current
   Windows 10. If the window stays blank on an old Windows 10, install the
   [WebView2 Runtime](https://developer.microsoft.com/microsoft-edge/webview2/).

### macOS 12+

1. Download `rabt-desktop-macos-arm64.zip` (Apple silicon) or `-x64.zip` (Intel) and unzip.
2. Move **Rabt.app** to *Applications*.
3. The app is not notarized yet. First launch: right-click → **Open** → **Open**
   (or run `xattr -dr com.apple.quarantine /Applications/Rabt.app`).
4. Grant **System Settings → Privacy & Security → Accessibility → Rabt**. Without it, the
   trackpad and keyboard cannot control the Mac. Restart Rabt after granting it.

### Linux (x86-64, or ARM64 such as a Raspberry Pi: use the `arm64` file)

```bash
tar xzf rabt-desktop-linux-x64.tar.gz
./rabt-desktop                # window
./rabt-desktop --headless     # no window; prints the QR code in the terminal
```

Runtime needs: an X11 or Wayland session, ALSA/PulseAudio/PipeWire and
WebKitGTK 4.1 for the window (`sudo apt install libwebkit2gtk-4.1-0` on Debian/Ubuntu,
`webkit2gtk4.1` on Fedora; most desktops already have it). `--headless` needs none of it.
On **Wayland** Rabt controls the computer through a virtual keyboard and mouse, which your user
must be allowed to create. Without this it only reaches XWayland apps:

```bash
echo 'KERNEL=="uinput", GROUP="input", MODE="0660", OPTIONS+="static_node=uinput"' | sudo tee /etc/udev/rules.d/99-rabt-uinput.rules
echo uinput | sudo tee /etc/modules-load.d/rabt.conf
sudo usermod -aG input "$USER"   # then restart the computer
sudo apt install wtype            # to type Arabic and other letters that are not on a US keyboard
```

Members of the `input` group can read and send all keyboard and mouse input, so only add yourself.

If you use a firewall, open TCP 47800 (session) and UDP 47801 (discovery) on your LAN:

```bash
sudo ufw allow from 192.168.0.0/16 to any port 47800 proto tcp
sudo ufw allow from 192.168.0.0/16 to any port 47801 proto udp
```

### Start at login and the tray icon

Rabt starts when you sign in (Settings → **Start Rabt when I sign in**, on by default). Once
a phone has been paired, Rabt starts hidden as an icon in the system tray, or the menu bar on
macOS, whether it started at sign-in or you launched it yourself; the first run opens the
window so you can pair.
Click the icon, or choose **Open Rabt** from its menu, to show the window. Closing the window
hides it to the tray again, so phones stay connected; **Quit Rabt** in the tray menu ends it.
Starting Rabt a second time just brings the running copy forward. Turn off **Start hidden in
the tray** to always open the window instead.

On Linux the tray icon needs the AppIndicator library (`libayatana-appindicator3-1` on
Debian/Ubuntu, `libayatana-appindicator-gtk3` on Fedora) and, on GNOME, the *AppIndicator and
KStatusNotifierItem Support* extension. Without the library Rabt opens minimized instead, and
closing the window quits it. For a machine with no desktop, run `rabt-desktop --headless` as a
systemd user service.

## Rabt Mobile

### Android 7+

Download `rabt-mobile-android.apk` on the phone and open it (allow *install unknown apps* for your
browser when prompted). Permissions are requested only when needed: camera (QR + webcam) and
microphone.

### iPhone and iPad (iOS / iPadOS 15+)

Apple requires apps to be signed. Until Rabt is on the App Store you have two options:

- **Sideload** `rabt-mobile-ios-unsigned.ipa` with a tool such as AltStore or Sideloadly using
  your own Apple ID (free accounts need to refresh every 7 days).
- **Build it yourself** with Xcode — see [building.md](building.md). Open `mobile/ios/Runner.xcworkspace`,
  select your team under *Signing & Capabilities*, and run on your device.

The first time, iOS asks to allow **Local Network** access — tap *Allow*, otherwise Rabt cannot
reach your computer.

## Pair

1. Open Rabt Desktop: it shows a QR code and a 6-digit code.
2. In Rabt Mobile tap the **QR icon** (top right) and scan it.

Alternatives: the **Nearby** tab lists computers on your Wi-Fi; **Manual** lets you type the
address and code.
