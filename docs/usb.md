# USB connection

A cable gives the lowest, most stable latency and works without Wi-Fi. It needs
**nothing installed on the computer** and no developer settings on the phone.

## How it works

Phones can share their connection over the cable: **USB tethering** on Android,
**Personal Hotspot** on iPhone. The computer then sees a small private network
that holds only the phone and the computer. Rabt finds the computer on that
network by itself and labels the link **USB** on both devices. Traffic stays
TLS-encrypted and authenticated, exactly as on Wi-Fi.

## Android

1. Connect the cable.
2. On the phone: **Settings → Network & internet → Hotspot & tethering → USB tethering → on**.
   (The name varies a little by brand.)
3. In Rabt Mobile turn on **USB**. If this phone was paired before, it connects at once;
   otherwise enter the code shown on the computer.

## iPhone and iPad

1. Connect the cable and turn on **Settings → Personal Hotspot**
   (tap *Trust* on the computer's prompt the first time).
2. In Rabt Mobile turn on **USB**.

iPads without cellular don't offer Personal Hotspot; use Wi-Fi.

## Good to know

- **Wi-Fi and USB can be on together.** For example: trackpad over Wi-Fi, mic and camera
  over the cable.
- **Internet on the computer.** While tethering, the computer may use the phone's mobile data
  for its internet too. If you don't want that, give the computer's Wi-Fi or Ethernet priority
  (Windows: *Settings → Network → Advanced network settings*), or turn off mobile data on
  the phone. Rabt only uses the local link either way.
- **Firewall.** The first time Rabt Desktop runs, Windows asks whether to allow it. Allow it on
  public networks as well: Windows treats the cable network as public.

## For developers: adb (Android)

If Android platform-tools are installed, Rabt Desktop also runs `adb reverse` so that
`127.0.0.1:47800` on the phone reaches the computer through the cable. Rabt finds adb on `PATH`,
in `ANDROID_HOME`, or in Android Studio's default SDK folder. This needs USB debugging
on the phone. It's optional, and you can turn it off in Rabt Desktop
(*Settings → Android USB debugging (adb)*).
