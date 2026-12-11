# Using the phone as a system microphone and webcam

Rabt Desktop *receives* the phone's audio and video. To make other apps (Zoom, Meet, Teams,
Discord, OBS…) see them as a **microphone** or **camera**, the operating system needs a virtual
device. Rabt does not ship drivers (they require signing and kernel/system extensions), so this
is a one-time setup with well-known free tools.

## Microphone

Rabt plays the phone's microphone into an **output** device. A virtual cable turns that output
into an **input** that apps can select. Rabt Desktop automatically picks a device whose name
contains *CABLE Input*, *BlackHole*, *rabt* or *virtual*; you can also choose one manually under
**Microphone → Output**.

### Windows — VB-CABLE, named "Rabt Microphone"

1. In Rabt Desktop open **Mic & Camera** and click **Set up virtual microphone**. Rabt downloads
   the free, signed [VB-CABLE](https://vb-audio.com/Cable/) driver from vb-audio.com, checks its
   signature, installs it and renames it — one Windows administrator prompt.
2. In your meeting app choose **Rabt Microphone** as the microphone.

Already have VB-CABLE? Rabt uses it and offers **Rename it to "Rabt Microphone"** so apps stop
showing "CABLE Output". (Windows only lets drivers create microphones, so this name is fixed;
the camera, below, also shows the phone's name and link.)

### macOS — BlackHole

1. Install [BlackHole 2ch](https://existential.audio/blackhole/) (free, `brew install blackhole-2ch`).
2. Rabt Desktop selects **BlackHole 2ch** automatically.
3. In your meeting app choose **BlackHole 2ch** as the microphone.

### Linux — PipeWire / PulseAudio

Click **Settings → Create virtual microphone** in Rabt Desktop, then restart Rabt. It runs:

```bash
pactl load-module module-null-sink sink_name=rabt_mic sink_properties=device.description=Rabt-Mic-Sink
pactl load-module module-remap-source master=rabt_mic.monitor source_name=rabt_mic_source \
      source_properties=device.description=Rabt-Microphone
```

Rabt then plays into `rabt_mic`, and apps can pick **Rabt-Microphone**. The modules last until
logout; add the two lines to `~/.config/pipewire/pipewire-pulse.conf.d/` or your session startup
to make them permanent.

### Without a virtual cable

Rabt plays into the default speakers. That is useful to test the stream, but apps won't see it as
a microphone.

## Camera

The **Mic & Camera** page of Rabt Desktop shows a live preview with the frame rate, so you can
check the stream before joining a call.

### Windows 11 — built in

1. Open **Mic & Camera** and click **Set up virtual camera** (one administrator prompt, once).
2. In Zoom, Meet, Teams or the Camera app choose **Rabt – *phone name* (USB / Wi-Fi)**, for
   example *Rabt – Google Pixel 7 (USB)*. With no phone connected it is called **Rabt Camera**
   and shows a dark placeholder.

How it works: Rabt ships `rabt_vcam.dll`, a Media Foundation camera source (`desktop/vcam-win`).
Setup copies it to `%ProgramData%\Rabt` and registers it; Rabt then calls
`MFCreateVirtualCamera` each time it starts. The Windows Frame Server loads the DLL and reads
1280×720 NV12 frames from shared memory at 30 fps. The camera exists only while Rabt Desktop is
running, and Rabt renames it when the phone or link changes (never while an app is using it).
To remove it: `regsvr32 /u "%ProgramData%\Rabt\rabt_vcam.dll"` from an administrator prompt.

Windows 10 has no virtual camera API; there the preview window is the only output.

### macOS and Linux

A built-in camera is on the [roadmap](roadmap.md) (Camera Extension on macOS, v4l2loopback on
Linux). On Linux you can already load `v4l2loopback` and capture the Rabt window into it.
