// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get featureInput => 'Trackpad & keyboard';

  @override
  String get featureMicrophone => 'Microphone';

  @override
  String get featureCamera => 'Camera';

  @override
  String get trackpad => 'Trackpad';

  @override
  String get keyboard => 'Keyboard';

  @override
  String get micAndCamera => 'Mic & Camera';

  @override
  String get routeAuto => 'Auto';

  @override
  String get computer => 'Computer';

  @override
  String get computerLower => 'computer';

  @override
  String get cancel => 'Cancel';

  @override
  String get connect => 'Connect';

  @override
  String get connecting => 'Connecting…';

  @override
  String get retrying => 'Retrying…';

  @override
  String get disconnect => 'Disconnect';

  @override
  String get notConnected => 'Not connected';

  @override
  String get connection => 'Connection';

  @override
  String get settings => 'Settings';

  @override
  String get pair => 'Pair';

  @override
  String get pairComputer => 'Pair computer';

  @override
  String get pairAComputer => 'Pair a computer';

  @override
  String get save => 'Save';

  @override
  String get ok => 'OK';

  @override
  String get off => 'Off';

  @override
  String get mute => 'Mute';

  @override
  String get unmute => 'Unmute';

  @override
  String get mirror => 'Mirror';

  @override
  String get landscape => 'Landscape';

  @override
  String get portrait => 'Portrait';

  @override
  String onWithMs(int ms) {
    return 'On · $ms ms';
  }

  @override
  String get on => 'On';

  @override
  String get textSizeSmall => 'Small';

  @override
  String get textSizeMedium => 'Medium';

  @override
  String get textSizeLarge => 'Large';

  @override
  String get textSizeExtraLarge => 'Extra large';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'System';

  @override
  String get errNoToken => 'The computer did not issue a token.';

  @override
  String get errNoHost => 'No address known for this computer.';

  @override
  String get errTls => 'Could not verify the computer\'s identity.';

  @override
  String get errClosed => 'The computer closed the connection.';

  @override
  String get errUnexpectedReply => 'Unexpected reply.';

  @override
  String get errNoUsb =>
      'No USB link. With the cable in, turn on USB tethering (Android) or Personal Hotspot (iPhone), and keep Rabt Desktop running.';

  @override
  String get errUnreachable =>
      'Could not reach the computer. Are both devices on the same network?';

  @override
  String get errIdentityMismatch => 'The computer\'s identity did not match.';

  @override
  String get errVersion => 'Please update Rabt on both devices.';

  @override
  String get errDenied => 'Pairing was not allowed on the computer.';

  @override
  String get errNotTrusted =>
      'This computer no longer trusts this phone. Pair again.';

  @override
  String get errPairRequired => 'Enter the pairing code shown on the computer.';

  @override
  String get errLocked => 'Too many attempts. Wait 30 seconds and try again.';

  @override
  String get errBadCode => 'Wrong pairing code.';

  @override
  String get errBusy => 'Another phone is waiting for approval.';

  @override
  String get errRevoked => 'Disconnected from the computer.';

  @override
  String get errGeneric => 'Error';

  @override
  String get camNotFound => 'No camera found.';

  @override
  String camStartFailed(String error) {
    return 'Could not start the camera: $error';
  }

  @override
  String camRestartFailed(String error) {
    return 'Could not restart the camera: $error';
  }

  @override
  String get micNeedsConnection => 'Connect to a computer first.';

  @override
  String get micPermission => 'Microphone permission is needed.';

  @override
  String micStartFailed(String error) {
    return 'Could not start the microphone: $error';
  }

  @override
  String get usbAndroidOnly => 'Android only for now';

  @override
  String get tapToUseCable => 'Tap to use the cable';

  @override
  String get tapToConnect => 'Tap to connect';

  @override
  String get availableFeatures => 'Available Features';

  @override
  String get useYourPhoneAs => 'Use your phone as:';

  @override
  String get connectionMethod => 'Connection Method';

  @override
  String get connectionMethodHint => 'Use one, or both at the same time';

  @override
  String get yourComputers => 'Your computers';

  @override
  String get yourComputersHint => 'Paired once, reconnects automatically';

  @override
  String get trackpadSubtitle => 'Control your computer with touchpad';

  @override
  String get keyboardSubtitle => 'Type on your computer from your phone';

  @override
  String get start => 'Start';

  @override
  String get micAndCameraSubtitle => 'Use them in Zoom, Meet, Teams…';

  @override
  String get micOff => 'Mic off';

  @override
  String get micMuted => 'Muted';

  @override
  String get micOn => 'Mic on';

  @override
  String get cameraOff => 'Camera off';

  @override
  String get cameraHidden => 'Hidden';

  @override
  String get cameraOn => 'Camera on';

  @override
  String lookingFor(String name) {
    return 'Looking for $name';
  }

  @override
  String get pairing => 'Pairing';

  @override
  String lastUsed(String name) {
    return 'Last used: $name';
  }

  @override
  String get reconnect => 'Reconnect';

  @override
  String get connectYourComputer => 'Connect your computer';

  @override
  String get installDesktopHint =>
      'Install Rabt Desktop, then scan its QR code.';

  @override
  String get connectedLower => 'connected';

  @override
  String forgetTitle(String name) {
    return 'Forget $name?';
  }

  @override
  String get forgetBody => 'You will need to pair again to use it.';

  @override
  String get forget => 'Forget';

  @override
  String get showVideo => 'Show video';

  @override
  String get hideVideo => 'Hide video';

  @override
  String get mutedStillConnected => 'Muted · still connected';

  @override
  String get hiddenSendingBlack => 'Hidden · sending black';

  @override
  String get waitingForConnection => 'Waiting for connection';

  @override
  String onVia(String link) {
    return 'On · via $link';
  }

  @override
  String get cameraFront => 'Front';

  @override
  String get cameraBack => 'Back';

  @override
  String rotateDegrees(int degrees) {
    return 'Rotate $degrees°';
  }

  @override
  String get videoHidden => 'Video hidden';

  @override
  String get computerSeesBlack => 'Your computer sees a black screen';

  @override
  String playingInto(String sink) {
    return 'Playing into \"$sink\".';
  }

  @override
  String get noAudioOutput =>
      'The computer has no audio output for the microphone. Open Rabt Desktop for setup.';

  @override
  String get mediaHint =>
      'Turn on the microphone, the camera, or both.\n\nIn Zoom, Meet or Teams on your computer, choose the camera named \"Rabt – <this phone>\" and the microphone \"Rabt Microphone\".';

  @override
  String get notConnectedTapToConnect => 'Not connected · tap to connect';

  @override
  String get previousTrack => 'Previous track';

  @override
  String get playPause => 'Play / pause';

  @override
  String get nextTrack => 'Next track';

  @override
  String get muteSound => 'Mute';

  @override
  String get volumeDown => 'Volume down';

  @override
  String get volumeUp => 'Volume up';

  @override
  String get releaseModifiers => 'Release all modifiers';

  @override
  String get edit => 'Edit';

  @override
  String get delete => 'Delete';

  @override
  String get restoreDefaults => 'Restore defaults';

  @override
  String get customButtons => 'CUSTOM BUTTONS';

  @override
  String get add => 'Add';

  @override
  String get newButton => 'New button';

  @override
  String get editButton => 'Edit button';

  @override
  String get buttonLabel => 'Label';

  @override
  String modifiersFor(String os) {
    return 'Modifiers ($os)';
  }

  @override
  String get keyField => 'Key';

  @override
  String sends(String combo) {
    return 'Sends: $combo';
  }

  @override
  String get leftClick => 'Left click';

  @override
  String get rightClick => 'Right click';

  @override
  String typeOn(String name) {
    return 'Type on $name';
  }

  @override
  String trackpadHero(String device) {
    return 'Your $device, at your fingertips';
  }

  @override
  String get dragging => 'Dragging…';

  @override
  String get trackpadHelp =>
      'Tap to click · Two fingers to scroll\nTwo-finger tap to right-click · Hold, then move to drag';

  @override
  String get scrollStrip => 'SCROLL';

  @override
  String get tapToTypeOnComputer => 'Tap here to type on the computer';

  @override
  String get typeHere => 'Type here…';

  @override
  String get clearField => 'Clear field (does not delete on the computer)';

  @override
  String get keysHeader => 'KEYS';

  @override
  String get functionKeys => 'FUNCTION KEYS';

  @override
  String shortcutsFor(String os) {
    return 'SHORTCUTS · $os';
  }

  @override
  String get scCopy => 'Copy';

  @override
  String get scPaste => 'Paste';

  @override
  String get scCut => 'Cut';

  @override
  String get scUndo => 'Undo';

  @override
  String get scRedo => 'Redo';

  @override
  String get scSelectAll => 'Select all';

  @override
  String get scSave => 'Save';

  @override
  String get scFind => 'Find';

  @override
  String get scNewTab => 'New tab';

  @override
  String get scCloseTab => 'Close tab';

  @override
  String get scReopenTab => 'Reopen tab';

  @override
  String get scSwitchApp => 'Switch app';

  @override
  String get scShowDesktop => 'Show desktop';

  @override
  String get scTaskView => 'Task view';

  @override
  String get scExplorer => 'Explorer';

  @override
  String get scScreenshot => 'Screenshot';

  @override
  String get scTaskManager => 'Task Manager';

  @override
  String get scCloseWindow => 'Close window';

  @override
  String get scLock => 'Lock';

  @override
  String get scRefresh => 'Refresh';

  @override
  String get scSpotlight => 'Spotlight';

  @override
  String get scMissionControl => 'Mission Control';

  @override
  String get scSwitchWindow => 'Switch window';

  @override
  String get scForceQuit => 'Force Quit';

  @override
  String get scQuitApp => 'Quit app';

  @override
  String get scActivities => 'Activities';

  @override
  String get scTerminal => 'Terminal';

  @override
  String get keyPlayPause => 'Play/Pause';

  @override
  String get keyNextTrack => 'Next track';

  @override
  String get keyPrevTrack => 'Prev track';

  @override
  String get keyMute => 'Mute';

  @override
  String get keyVolUp => 'Vol +';

  @override
  String get keyVolDown => 'Vol −';

  @override
  String get noComputerPaired => 'No computer paired yet';

  @override
  String get openDesktopPairQr =>
      'Open Rabt Desktop on your computer, then pair with its QR code.';

  @override
  String get links => 'Links';

  @override
  String get linksHint => 'Wi-Fi and USB can be on at the same time.';

  @override
  String get useFor => 'Use for';

  @override
  String get disconnectAll => 'Disconnect all';

  @override
  String connectedHost(String host) {
    return 'Connected · $host';
  }

  @override
  String get offNeedsCable => 'Off · needs a USB cable';

  @override
  String get notConnectedLower => 'not connected';

  @override
  String usingLinkFallback(String link) {
    return 'using $link (fallback)';
  }

  @override
  String usingLink(String link) {
    return 'using $link';
  }

  @override
  String get connectingToComputer => 'Connecting to your computer…';

  @override
  String get noComputerPairedDot => 'No computer paired yet.';

  @override
  String get notConnectedDot => 'Not connected.';

  @override
  String get appSettings => 'App settings';

  @override
  String get appearance => 'Appearance';

  @override
  String get general => 'General';

  @override
  String get vibration => 'Vibration feedback';

  @override
  String get vibrationHint => 'Clicks, keys and buttons';

  @override
  String get keepScreenOn => 'Keep screen on';

  @override
  String get keepScreenOnHint =>
      'While the trackpad, keyboard, mic or camera is open';

  @override
  String get diagnostics => 'Connection diagnostics';

  @override
  String get diagnosticsHint => 'Measure the latency of each link';

  @override
  String get resetSettings => 'Reset settings to defaults';

  @override
  String get resetSettingsHint => 'Keeps your paired computers';

  @override
  String get resetTitle => 'Reset all settings?';

  @override
  String get resetBody =>
      'Speeds, theme, text size, language, camera and microphone options go back to their defaults. Paired computers stay paired.';

  @override
  String get reset => 'Reset';

  @override
  String get about => 'About';

  @override
  String get thisPhone => 'This phone';

  @override
  String phoneIdLine(String name, String id) {
    return '$name · ID $id';
  }

  @override
  String get licenses => 'Open-source licenses';

  @override
  String get licensesHint => 'Rabt is free software under the MIT license';

  @override
  String get licenseLegalese => 'MIT License · Rabt contributors';

  @override
  String get textSize => 'Text size';

  @override
  String get textSizeHint => 'Titles, labels and body text scale together.';

  @override
  String get theme => 'Theme';

  @override
  String sectionSettings(String section) {
    return '$section settings';
  }

  @override
  String get linksAndComputers => 'Links and computers';

  @override
  String get allAppSettings => 'All app settings';

  @override
  String get pointerSpeed => 'Pointer speed';

  @override
  String get scrollSpeed => 'Scroll speed';

  @override
  String get naturalScrolling => 'Natural scrolling';

  @override
  String get naturalScrollingHint =>
      'Content follows your fingers, like on a phone';

  @override
  String get tapToClick => 'Tap to click';

  @override
  String get keyboardAutoOpen => 'Open the phone keyboard automatically';

  @override
  String get keyboardAutoOpenHint =>
      'Otherwise it opens when you tap the text box';

  @override
  String get vibrateOnKey => 'Vibrate on key press';

  @override
  String get noiseSuppression => 'Noise suppression';

  @override
  String get echoCancellation => 'Echo cancellation';

  @override
  String get automaticVolume => 'Automatic volume';

  @override
  String get hdHint => 'Sharper; uses more battery and bandwidth';

  @override
  String get mirrorHint => 'Flip left and right on the computer';

  @override
  String connectedTo(String name) {
    return 'Connected to $name';
  }

  @override
  String get tabScan => 'Scan';

  @override
  String get tabNearby => 'Nearby';

  @override
  String get tabManual => 'Manual';

  @override
  String get approveOnComputer =>
      'Click \"Allow\" on your computer to finish pairing.';

  @override
  String get scanHint =>
      'Open Rabt Desktop on your computer and point the camera at the QR code.';

  @override
  String get nearbySearching =>
      'Looking for computers running Rabt on this network…\n\nNot showing up? Make sure both devices are on the same Wi-Fi, or use the QR code.';

  @override
  String get usbManualHint =>
      'USB: connect the cable, then turn on USB tethering (Android: Settings → Network → Hotspot & tethering) or Personal Hotspot (iPhone). Then enter the code shown on the computer.';

  @override
  String get computerAddress => 'Computer address';

  @override
  String get port => 'Port';

  @override
  String get pairingCode => 'Pairing code';

  @override
  String get pairingCodeHint => '6 digits shown in Rabt Desktop';

  @override
  String get tofuNote =>
      'Without the QR code, the computer\'s identity is trusted on first use and remembered from then on. Pair on a network you trust.';

  @override
  String pairWith(String name) {
    return 'Pair with $name';
  }

  @override
  String get codeOnComputer => 'Code shown on the computer';

  @override
  String get diagnosticsIntro =>
      'Sends 200 small messages to the computer, 20 ms apart, and times each round trip. Input reaches the computer in about half this time.';

  @override
  String get test => 'Test';

  @override
  String get tapTest => 'Tap Test (takes about 5 s).';

  @override
  String get median => 'Median (P50)';

  @override
  String get worst => 'Worst';

  @override
  String get lost => 'Lost';

  @override
  String lostOf(int lost, int sent) {
    return '$lost of $sent';
  }
}
