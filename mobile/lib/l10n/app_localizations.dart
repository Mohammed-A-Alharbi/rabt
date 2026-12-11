import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @featureInput.
  ///
  /// In en, this message translates to:
  /// **'Trackpad & keyboard'**
  String get featureInput;

  /// No description provided for @featureMicrophone.
  ///
  /// In en, this message translates to:
  /// **'Microphone'**
  String get featureMicrophone;

  /// No description provided for @featureCamera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get featureCamera;

  /// No description provided for @trackpad.
  ///
  /// In en, this message translates to:
  /// **'Trackpad'**
  String get trackpad;

  /// No description provided for @keyboard.
  ///
  /// In en, this message translates to:
  /// **'Keyboard'**
  String get keyboard;

  /// No description provided for @micAndCamera.
  ///
  /// In en, this message translates to:
  /// **'Mic & Camera'**
  String get micAndCamera;

  /// No description provided for @routeAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get routeAuto;

  /// No description provided for @computer.
  ///
  /// In en, this message translates to:
  /// **'Computer'**
  String get computer;

  /// No description provided for @computerLower.
  ///
  /// In en, this message translates to:
  /// **'computer'**
  String get computerLower;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @connect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// No description provided for @connecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get connecting;

  /// No description provided for @retrying.
  ///
  /// In en, this message translates to:
  /// **'Retrying…'**
  String get retrying;

  /// No description provided for @disconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// No description provided for @notConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get notConnected;

  /// No description provided for @connection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get connection;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @pair.
  ///
  /// In en, this message translates to:
  /// **'Pair'**
  String get pair;

  /// No description provided for @pairComputer.
  ///
  /// In en, this message translates to:
  /// **'Pair computer'**
  String get pairComputer;

  /// No description provided for @pairAComputer.
  ///
  /// In en, this message translates to:
  /// **'Pair a computer'**
  String get pairAComputer;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get off;

  /// No description provided for @mute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get mute;

  /// No description provided for @unmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get unmute;

  /// No description provided for @mirror.
  ///
  /// In en, this message translates to:
  /// **'Mirror'**
  String get mirror;

  /// No description provided for @landscape.
  ///
  /// In en, this message translates to:
  /// **'Landscape'**
  String get landscape;

  /// No description provided for @portrait.
  ///
  /// In en, this message translates to:
  /// **'Portrait'**
  String get portrait;

  /// No description provided for @onWithMs.
  ///
  /// In en, this message translates to:
  /// **'On · {ms} ms'**
  String onWithMs(int ms);

  /// No description provided for @on.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get on;

  /// No description provided for @textSizeSmall.
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get textSizeSmall;

  /// No description provided for @textSizeMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get textSizeMedium;

  /// No description provided for @textSizeLarge.
  ///
  /// In en, this message translates to:
  /// **'Large'**
  String get textSizeLarge;

  /// No description provided for @textSizeExtraLarge.
  ///
  /// In en, this message translates to:
  /// **'Extra large'**
  String get textSizeExtraLarge;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// No description provided for @errNoToken.
  ///
  /// In en, this message translates to:
  /// **'The computer did not issue a token.'**
  String get errNoToken;

  /// No description provided for @errNoHost.
  ///
  /// In en, this message translates to:
  /// **'No address known for this computer.'**
  String get errNoHost;

  /// No description provided for @errTls.
  ///
  /// In en, this message translates to:
  /// **'Could not verify the computer\'s identity.'**
  String get errTls;

  /// No description provided for @errClosed.
  ///
  /// In en, this message translates to:
  /// **'The computer closed the connection.'**
  String get errClosed;

  /// No description provided for @errUnexpectedReply.
  ///
  /// In en, this message translates to:
  /// **'Unexpected reply.'**
  String get errUnexpectedReply;

  /// No description provided for @errNoUsb.
  ///
  /// In en, this message translates to:
  /// **'No USB link. With the cable in, turn on USB tethering (Android) or Personal Hotspot (iPhone), and keep Rabt Desktop running.'**
  String get errNoUsb;

  /// No description provided for @errUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the computer. Are both devices on the same network?'**
  String get errUnreachable;

  /// No description provided for @errIdentityMismatch.
  ///
  /// In en, this message translates to:
  /// **'The computer\'s identity did not match.'**
  String get errIdentityMismatch;

  /// No description provided for @errVersion.
  ///
  /// In en, this message translates to:
  /// **'Please update Rabt on both devices.'**
  String get errVersion;

  /// No description provided for @errDenied.
  ///
  /// In en, this message translates to:
  /// **'Pairing was not allowed on the computer.'**
  String get errDenied;

  /// No description provided for @errNotTrusted.
  ///
  /// In en, this message translates to:
  /// **'This computer no longer trusts this phone. Pair again.'**
  String get errNotTrusted;

  /// No description provided for @errPairRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the pairing code shown on the computer.'**
  String get errPairRequired;

  /// No description provided for @errLocked.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait 30 seconds and try again.'**
  String get errLocked;

  /// No description provided for @errBadCode.
  ///
  /// In en, this message translates to:
  /// **'Wrong pairing code.'**
  String get errBadCode;

  /// No description provided for @errBusy.
  ///
  /// In en, this message translates to:
  /// **'Another phone is waiting for approval.'**
  String get errBusy;

  /// No description provided for @errRevoked.
  ///
  /// In en, this message translates to:
  /// **'Disconnected from the computer.'**
  String get errRevoked;

  /// No description provided for @errGeneric.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get errGeneric;

  /// No description provided for @camNotFound.
  ///
  /// In en, this message translates to:
  /// **'No camera found.'**
  String get camNotFound;

  /// No description provided for @camStartFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not start the camera: {error}'**
  String camStartFailed(String error);

  /// No description provided for @camRestartFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not restart the camera: {error}'**
  String camRestartFailed(String error);

  /// No description provided for @micNeedsConnection.
  ///
  /// In en, this message translates to:
  /// **'Connect to a computer first.'**
  String get micNeedsConnection;

  /// No description provided for @micPermission.
  ///
  /// In en, this message translates to:
  /// **'Microphone permission is needed.'**
  String get micPermission;

  /// No description provided for @micStartFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not start the microphone: {error}'**
  String micStartFailed(String error);

  /// No description provided for @usbAndroidOnly.
  ///
  /// In en, this message translates to:
  /// **'Android only for now'**
  String get usbAndroidOnly;

  /// No description provided for @tapToUseCable.
  ///
  /// In en, this message translates to:
  /// **'Tap to use the cable'**
  String get tapToUseCable;

  /// No description provided for @tapToConnect.
  ///
  /// In en, this message translates to:
  /// **'Tap to connect'**
  String get tapToConnect;

  /// No description provided for @availableFeatures.
  ///
  /// In en, this message translates to:
  /// **'Available Features'**
  String get availableFeatures;

  /// No description provided for @useYourPhoneAs.
  ///
  /// In en, this message translates to:
  /// **'Use your phone as:'**
  String get useYourPhoneAs;

  /// No description provided for @connectionMethod.
  ///
  /// In en, this message translates to:
  /// **'Connection Method'**
  String get connectionMethod;

  /// No description provided for @connectionMethodHint.
  ///
  /// In en, this message translates to:
  /// **'Use one, or both at the same time'**
  String get connectionMethodHint;

  /// No description provided for @yourComputers.
  ///
  /// In en, this message translates to:
  /// **'Your computers'**
  String get yourComputers;

  /// No description provided for @yourComputersHint.
  ///
  /// In en, this message translates to:
  /// **'Paired once, reconnects automatically'**
  String get yourComputersHint;

  /// No description provided for @trackpadSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Control your computer with touchpad'**
  String get trackpadSubtitle;

  /// No description provided for @keyboardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Type on your computer from your phone'**
  String get keyboardSubtitle;

  /// No description provided for @start.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get start;

  /// No description provided for @micAndCameraSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Use them in Zoom, Meet, Teams…'**
  String get micAndCameraSubtitle;

  /// No description provided for @micOff.
  ///
  /// In en, this message translates to:
  /// **'Mic off'**
  String get micOff;

  /// No description provided for @micMuted.
  ///
  /// In en, this message translates to:
  /// **'Muted'**
  String get micMuted;

  /// No description provided for @micOn.
  ///
  /// In en, this message translates to:
  /// **'Mic on'**
  String get micOn;

  /// No description provided for @cameraOff.
  ///
  /// In en, this message translates to:
  /// **'Camera off'**
  String get cameraOff;

  /// No description provided for @cameraHidden.
  ///
  /// In en, this message translates to:
  /// **'Hidden'**
  String get cameraHidden;

  /// No description provided for @cameraOn.
  ///
  /// In en, this message translates to:
  /// **'Camera on'**
  String get cameraOn;

  /// No description provided for @lookingFor.
  ///
  /// In en, this message translates to:
  /// **'Looking for {name}'**
  String lookingFor(String name);

  /// No description provided for @pairing.
  ///
  /// In en, this message translates to:
  /// **'Pairing'**
  String get pairing;

  /// No description provided for @lastUsed.
  ///
  /// In en, this message translates to:
  /// **'Last used: {name}'**
  String lastUsed(String name);

  /// No description provided for @reconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get reconnect;

  /// No description provided for @connectYourComputer.
  ///
  /// In en, this message translates to:
  /// **'Connect your computer'**
  String get connectYourComputer;

  /// No description provided for @installDesktopHint.
  ///
  /// In en, this message translates to:
  /// **'Install Rabt Desktop, then scan its QR code.'**
  String get installDesktopHint;

  /// No description provided for @connectedLower.
  ///
  /// In en, this message translates to:
  /// **'connected'**
  String get connectedLower;

  /// No description provided for @forgetTitle.
  ///
  /// In en, this message translates to:
  /// **'Forget {name}?'**
  String forgetTitle(String name);

  /// No description provided for @forgetBody.
  ///
  /// In en, this message translates to:
  /// **'You will need to pair again to use it.'**
  String get forgetBody;

  /// No description provided for @forget.
  ///
  /// In en, this message translates to:
  /// **'Forget'**
  String get forget;

  /// No description provided for @showVideo.
  ///
  /// In en, this message translates to:
  /// **'Show video'**
  String get showVideo;

  /// No description provided for @hideVideo.
  ///
  /// In en, this message translates to:
  /// **'Hide video'**
  String get hideVideo;

  /// No description provided for @mutedStillConnected.
  ///
  /// In en, this message translates to:
  /// **'Muted · still connected'**
  String get mutedStillConnected;

  /// No description provided for @hiddenSendingBlack.
  ///
  /// In en, this message translates to:
  /// **'Hidden · sending black'**
  String get hiddenSendingBlack;

  /// No description provided for @waitingForConnection.
  ///
  /// In en, this message translates to:
  /// **'Waiting for connection'**
  String get waitingForConnection;

  /// No description provided for @onVia.
  ///
  /// In en, this message translates to:
  /// **'On · via {link}'**
  String onVia(String link);

  /// No description provided for @cameraFront.
  ///
  /// In en, this message translates to:
  /// **'Front'**
  String get cameraFront;

  /// No description provided for @cameraBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get cameraBack;

  /// No description provided for @rotateDegrees.
  ///
  /// In en, this message translates to:
  /// **'Rotate {degrees}°'**
  String rotateDegrees(int degrees);

  /// No description provided for @videoHidden.
  ///
  /// In en, this message translates to:
  /// **'Video hidden'**
  String get videoHidden;

  /// No description provided for @computerSeesBlack.
  ///
  /// In en, this message translates to:
  /// **'Your computer sees a black screen'**
  String get computerSeesBlack;

  /// No description provided for @playingInto.
  ///
  /// In en, this message translates to:
  /// **'Playing into \"{sink}\".'**
  String playingInto(String sink);

  /// No description provided for @noAudioOutput.
  ///
  /// In en, this message translates to:
  /// **'The computer has no audio output for the microphone. Open Rabt Desktop for setup.'**
  String get noAudioOutput;

  /// No description provided for @mediaHint.
  ///
  /// In en, this message translates to:
  /// **'Turn on the microphone, the camera, or both.\n\nIn Zoom, Meet or Teams on your computer, choose the camera named \"Rabt – <this phone>\" and the microphone \"Rabt Microphone\".'**
  String get mediaHint;

  /// No description provided for @notConnectedTapToConnect.
  ///
  /// In en, this message translates to:
  /// **'Not connected · tap to connect'**
  String get notConnectedTapToConnect;

  /// No description provided for @previousTrack.
  ///
  /// In en, this message translates to:
  /// **'Previous track'**
  String get previousTrack;

  /// No description provided for @playPause.
  ///
  /// In en, this message translates to:
  /// **'Play / pause'**
  String get playPause;

  /// No description provided for @nextTrack.
  ///
  /// In en, this message translates to:
  /// **'Next track'**
  String get nextTrack;

  /// No description provided for @muteSound.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get muteSound;

  /// No description provided for @volumeDown.
  ///
  /// In en, this message translates to:
  /// **'Volume down'**
  String get volumeDown;

  /// No description provided for @volumeUp.
  ///
  /// In en, this message translates to:
  /// **'Volume up'**
  String get volumeUp;

  /// No description provided for @releaseModifiers.
  ///
  /// In en, this message translates to:
  /// **'Release all modifiers'**
  String get releaseModifiers;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @restoreDefaults.
  ///
  /// In en, this message translates to:
  /// **'Restore defaults'**
  String get restoreDefaults;

  /// No description provided for @customButtons.
  ///
  /// In en, this message translates to:
  /// **'CUSTOM BUTTONS'**
  String get customButtons;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @newButton.
  ///
  /// In en, this message translates to:
  /// **'New button'**
  String get newButton;

  /// No description provided for @editButton.
  ///
  /// In en, this message translates to:
  /// **'Edit button'**
  String get editButton;

  /// No description provided for @buttonLabel.
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get buttonLabel;

  /// No description provided for @modifiersFor.
  ///
  /// In en, this message translates to:
  /// **'Modifiers ({os})'**
  String modifiersFor(String os);

  /// No description provided for @keyField.
  ///
  /// In en, this message translates to:
  /// **'Key'**
  String get keyField;

  /// No description provided for @sends.
  ///
  /// In en, this message translates to:
  /// **'Sends: {combo}'**
  String sends(String combo);

  /// No description provided for @leftClick.
  ///
  /// In en, this message translates to:
  /// **'Left click'**
  String get leftClick;

  /// No description provided for @rightClick.
  ///
  /// In en, this message translates to:
  /// **'Right click'**
  String get rightClick;

  /// No description provided for @typeOn.
  ///
  /// In en, this message translates to:
  /// **'Type on {name}'**
  String typeOn(String name);

  /// No description provided for @trackpadHero.
  ///
  /// In en, this message translates to:
  /// **'Your {device}, at your fingertips'**
  String trackpadHero(String device);

  /// No description provided for @dragging.
  ///
  /// In en, this message translates to:
  /// **'Dragging…'**
  String get dragging;

  /// No description provided for @trackpadHelp.
  ///
  /// In en, this message translates to:
  /// **'Tap to click · Two fingers to scroll\nTwo-finger tap to right-click · Hold, then move to drag'**
  String get trackpadHelp;

  /// No description provided for @scrollStrip.
  ///
  /// In en, this message translates to:
  /// **'SCROLL'**
  String get scrollStrip;

  /// No description provided for @tapToTypeOnComputer.
  ///
  /// In en, this message translates to:
  /// **'Tap here to type on the computer'**
  String get tapToTypeOnComputer;

  /// No description provided for @typeHere.
  ///
  /// In en, this message translates to:
  /// **'Type here…'**
  String get typeHere;

  /// No description provided for @clearField.
  ///
  /// In en, this message translates to:
  /// **'Clear field (does not delete on the computer)'**
  String get clearField;

  /// No description provided for @keysHeader.
  ///
  /// In en, this message translates to:
  /// **'KEYS'**
  String get keysHeader;

  /// No description provided for @functionKeys.
  ///
  /// In en, this message translates to:
  /// **'FUNCTION KEYS'**
  String get functionKeys;

  /// No description provided for @shortcutsFor.
  ///
  /// In en, this message translates to:
  /// **'SHORTCUTS · {os}'**
  String shortcutsFor(String os);

  /// No description provided for @scCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get scCopy;

  /// No description provided for @scPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get scPaste;

  /// No description provided for @scCut.
  ///
  /// In en, this message translates to:
  /// **'Cut'**
  String get scCut;

  /// No description provided for @scUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get scUndo;

  /// No description provided for @scRedo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get scRedo;

  /// No description provided for @scSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get scSelectAll;

  /// No description provided for @scSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get scSave;

  /// No description provided for @scFind.
  ///
  /// In en, this message translates to:
  /// **'Find'**
  String get scFind;

  /// No description provided for @scNewTab.
  ///
  /// In en, this message translates to:
  /// **'New tab'**
  String get scNewTab;

  /// No description provided for @scCloseTab.
  ///
  /// In en, this message translates to:
  /// **'Close tab'**
  String get scCloseTab;

  /// No description provided for @scReopenTab.
  ///
  /// In en, this message translates to:
  /// **'Reopen tab'**
  String get scReopenTab;

  /// No description provided for @scSwitchApp.
  ///
  /// In en, this message translates to:
  /// **'Switch app'**
  String get scSwitchApp;

  /// No description provided for @scShowDesktop.
  ///
  /// In en, this message translates to:
  /// **'Show desktop'**
  String get scShowDesktop;

  /// No description provided for @scTaskView.
  ///
  /// In en, this message translates to:
  /// **'Task view'**
  String get scTaskView;

  /// No description provided for @scExplorer.
  ///
  /// In en, this message translates to:
  /// **'Explorer'**
  String get scExplorer;

  /// No description provided for @scScreenshot.
  ///
  /// In en, this message translates to:
  /// **'Screenshot'**
  String get scScreenshot;

  /// No description provided for @scTaskManager.
  ///
  /// In en, this message translates to:
  /// **'Task Manager'**
  String get scTaskManager;

  /// No description provided for @scCloseWindow.
  ///
  /// In en, this message translates to:
  /// **'Close window'**
  String get scCloseWindow;

  /// No description provided for @scLock.
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get scLock;

  /// No description provided for @scRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get scRefresh;

  /// No description provided for @scSpotlight.
  ///
  /// In en, this message translates to:
  /// **'Spotlight'**
  String get scSpotlight;

  /// No description provided for @scMissionControl.
  ///
  /// In en, this message translates to:
  /// **'Mission Control'**
  String get scMissionControl;

  /// No description provided for @scSwitchWindow.
  ///
  /// In en, this message translates to:
  /// **'Switch window'**
  String get scSwitchWindow;

  /// No description provided for @scForceQuit.
  ///
  /// In en, this message translates to:
  /// **'Force Quit'**
  String get scForceQuit;

  /// No description provided for @scQuitApp.
  ///
  /// In en, this message translates to:
  /// **'Quit app'**
  String get scQuitApp;

  /// No description provided for @scActivities.
  ///
  /// In en, this message translates to:
  /// **'Activities'**
  String get scActivities;

  /// No description provided for @scTerminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get scTerminal;

  /// No description provided for @keyPlayPause.
  ///
  /// In en, this message translates to:
  /// **'Play/Pause'**
  String get keyPlayPause;

  /// No description provided for @keyNextTrack.
  ///
  /// In en, this message translates to:
  /// **'Next track'**
  String get keyNextTrack;

  /// No description provided for @keyPrevTrack.
  ///
  /// In en, this message translates to:
  /// **'Prev track'**
  String get keyPrevTrack;

  /// No description provided for @keyMute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get keyMute;

  /// No description provided for @keyVolUp.
  ///
  /// In en, this message translates to:
  /// **'Vol +'**
  String get keyVolUp;

  /// No description provided for @keyVolDown.
  ///
  /// In en, this message translates to:
  /// **'Vol −'**
  String get keyVolDown;

  /// No description provided for @noComputerPaired.
  ///
  /// In en, this message translates to:
  /// **'No computer paired yet'**
  String get noComputerPaired;

  /// No description provided for @openDesktopPairQr.
  ///
  /// In en, this message translates to:
  /// **'Open Rabt Desktop on your computer, then pair with its QR code.'**
  String get openDesktopPairQr;

  /// No description provided for @links.
  ///
  /// In en, this message translates to:
  /// **'Links'**
  String get links;

  /// No description provided for @linksHint.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi and USB can be on at the same time.'**
  String get linksHint;

  /// No description provided for @useFor.
  ///
  /// In en, this message translates to:
  /// **'Use for'**
  String get useFor;

  /// No description provided for @disconnectAll.
  ///
  /// In en, this message translates to:
  /// **'Disconnect all'**
  String get disconnectAll;

  /// No description provided for @connectedHost.
  ///
  /// In en, this message translates to:
  /// **'Connected · {host}'**
  String connectedHost(String host);

  /// No description provided for @offNeedsCable.
  ///
  /// In en, this message translates to:
  /// **'Off · needs a USB cable'**
  String get offNeedsCable;

  /// No description provided for @notConnectedLower.
  ///
  /// In en, this message translates to:
  /// **'not connected'**
  String get notConnectedLower;

  /// No description provided for @usingLinkFallback.
  ///
  /// In en, this message translates to:
  /// **'using {link} (fallback)'**
  String usingLinkFallback(String link);

  /// No description provided for @usingLink.
  ///
  /// In en, this message translates to:
  /// **'using {link}'**
  String usingLink(String link);

  /// No description provided for @connectingToComputer.
  ///
  /// In en, this message translates to:
  /// **'Connecting to your computer…'**
  String get connectingToComputer;

  /// No description provided for @noComputerPairedDot.
  ///
  /// In en, this message translates to:
  /// **'No computer paired yet.'**
  String get noComputerPairedDot;

  /// No description provided for @notConnectedDot.
  ///
  /// In en, this message translates to:
  /// **'Not connected.'**
  String get notConnectedDot;

  /// No description provided for @appSettings.
  ///
  /// In en, this message translates to:
  /// **'App settings'**
  String get appSettings;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @general.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get general;

  /// No description provided for @vibration.
  ///
  /// In en, this message translates to:
  /// **'Vibration feedback'**
  String get vibration;

  /// No description provided for @vibrationHint.
  ///
  /// In en, this message translates to:
  /// **'Clicks, keys and buttons'**
  String get vibrationHint;

  /// No description provided for @keepScreenOn.
  ///
  /// In en, this message translates to:
  /// **'Keep screen on'**
  String get keepScreenOn;

  /// No description provided for @keepScreenOnHint.
  ///
  /// In en, this message translates to:
  /// **'While the trackpad, keyboard, mic or camera is open'**
  String get keepScreenOnHint;

  /// No description provided for @diagnostics.
  ///
  /// In en, this message translates to:
  /// **'Connection diagnostics'**
  String get diagnostics;

  /// No description provided for @diagnosticsHint.
  ///
  /// In en, this message translates to:
  /// **'Measure the latency of each link'**
  String get diagnosticsHint;

  /// No description provided for @resetSettings.
  ///
  /// In en, this message translates to:
  /// **'Reset settings to defaults'**
  String get resetSettings;

  /// No description provided for @resetSettingsHint.
  ///
  /// In en, this message translates to:
  /// **'Keeps your paired computers'**
  String get resetSettingsHint;

  /// No description provided for @resetTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset all settings?'**
  String get resetTitle;

  /// No description provided for @resetBody.
  ///
  /// In en, this message translates to:
  /// **'Speeds, theme, text size, language, camera and microphone options go back to their defaults. Paired computers stay paired.'**
  String get resetBody;

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @thisPhone.
  ///
  /// In en, this message translates to:
  /// **'This phone'**
  String get thisPhone;

  /// No description provided for @phoneIdLine.
  ///
  /// In en, this message translates to:
  /// **'{name} · ID {id}'**
  String phoneIdLine(String name, String id);

  /// No description provided for @licenses.
  ///
  /// In en, this message translates to:
  /// **'Open-source licenses'**
  String get licenses;

  /// No description provided for @licensesHint.
  ///
  /// In en, this message translates to:
  /// **'Rabt is free software under the MIT license'**
  String get licensesHint;

  /// No description provided for @licenseLegalese.
  ///
  /// In en, this message translates to:
  /// **'MIT License · Rabt contributors'**
  String get licenseLegalese;

  /// No description provided for @textSize.
  ///
  /// In en, this message translates to:
  /// **'Text size'**
  String get textSize;

  /// No description provided for @textSizeHint.
  ///
  /// In en, this message translates to:
  /// **'Titles, labels and body text scale together.'**
  String get textSizeHint;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @sectionSettings.
  ///
  /// In en, this message translates to:
  /// **'{section} settings'**
  String sectionSettings(String section);

  /// No description provided for @linksAndComputers.
  ///
  /// In en, this message translates to:
  /// **'Links and computers'**
  String get linksAndComputers;

  /// No description provided for @allAppSettings.
  ///
  /// In en, this message translates to:
  /// **'All app settings'**
  String get allAppSettings;

  /// No description provided for @pointerSpeed.
  ///
  /// In en, this message translates to:
  /// **'Pointer speed'**
  String get pointerSpeed;

  /// No description provided for @scrollSpeed.
  ///
  /// In en, this message translates to:
  /// **'Scroll speed'**
  String get scrollSpeed;

  /// No description provided for @naturalScrolling.
  ///
  /// In en, this message translates to:
  /// **'Natural scrolling'**
  String get naturalScrolling;

  /// No description provided for @naturalScrollingHint.
  ///
  /// In en, this message translates to:
  /// **'Content follows your fingers, like on a phone'**
  String get naturalScrollingHint;

  /// No description provided for @tapToClick.
  ///
  /// In en, this message translates to:
  /// **'Tap to click'**
  String get tapToClick;

  /// No description provided for @keyboardAutoOpen.
  ///
  /// In en, this message translates to:
  /// **'Open the phone keyboard automatically'**
  String get keyboardAutoOpen;

  /// No description provided for @keyboardAutoOpenHint.
  ///
  /// In en, this message translates to:
  /// **'Otherwise it opens when you tap the text box'**
  String get keyboardAutoOpenHint;

  /// No description provided for @vibrateOnKey.
  ///
  /// In en, this message translates to:
  /// **'Vibrate on key press'**
  String get vibrateOnKey;

  /// No description provided for @noiseSuppression.
  ///
  /// In en, this message translates to:
  /// **'Noise suppression'**
  String get noiseSuppression;

  /// No description provided for @echoCancellation.
  ///
  /// In en, this message translates to:
  /// **'Echo cancellation'**
  String get echoCancellation;

  /// No description provided for @automaticVolume.
  ///
  /// In en, this message translates to:
  /// **'Automatic volume'**
  String get automaticVolume;

  /// No description provided for @hdHint.
  ///
  /// In en, this message translates to:
  /// **'Sharper; uses more battery and bandwidth'**
  String get hdHint;

  /// No description provided for @mirrorHint.
  ///
  /// In en, this message translates to:
  /// **'Flip left and right on the computer'**
  String get mirrorHint;

  /// No description provided for @connectedTo.
  ///
  /// In en, this message translates to:
  /// **'Connected to {name}'**
  String connectedTo(String name);

  /// No description provided for @tabScan.
  ///
  /// In en, this message translates to:
  /// **'Scan'**
  String get tabScan;

  /// No description provided for @tabNearby.
  ///
  /// In en, this message translates to:
  /// **'Nearby'**
  String get tabNearby;

  /// No description provided for @tabManual.
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get tabManual;

  /// No description provided for @approveOnComputer.
  ///
  /// In en, this message translates to:
  /// **'Click \"Allow\" on your computer to finish pairing.'**
  String get approveOnComputer;

  /// No description provided for @scanHint.
  ///
  /// In en, this message translates to:
  /// **'Open Rabt Desktop on your computer and point the camera at the QR code.'**
  String get scanHint;

  /// No description provided for @nearbySearching.
  ///
  /// In en, this message translates to:
  /// **'Looking for computers running Rabt on this network…\n\nNot showing up? Make sure both devices are on the same Wi-Fi, or use the QR code.'**
  String get nearbySearching;

  /// No description provided for @usbManualHint.
  ///
  /// In en, this message translates to:
  /// **'USB: connect the cable, then turn on USB tethering (Android: Settings → Network → Hotspot & tethering) or Personal Hotspot (iPhone). Then enter the code shown on the computer.'**
  String get usbManualHint;

  /// No description provided for @computerAddress.
  ///
  /// In en, this message translates to:
  /// **'Computer address'**
  String get computerAddress;

  /// No description provided for @port.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get port;

  /// No description provided for @pairingCode.
  ///
  /// In en, this message translates to:
  /// **'Pairing code'**
  String get pairingCode;

  /// No description provided for @pairingCodeHint.
  ///
  /// In en, this message translates to:
  /// **'6 digits shown in Rabt Desktop'**
  String get pairingCodeHint;

  /// No description provided for @tofuNote.
  ///
  /// In en, this message translates to:
  /// **'Without the QR code, the computer\'s identity is trusted on first use and remembered from then on. Pair on a network you trust.'**
  String get tofuNote;

  /// No description provided for @pairWith.
  ///
  /// In en, this message translates to:
  /// **'Pair with {name}'**
  String pairWith(String name);

  /// No description provided for @codeOnComputer.
  ///
  /// In en, this message translates to:
  /// **'Code shown on the computer'**
  String get codeOnComputer;

  /// No description provided for @diagnosticsIntro.
  ///
  /// In en, this message translates to:
  /// **'Sends 200 small messages to the computer, 20 ms apart, and times each round trip. Input reaches the computer in about half this time.'**
  String get diagnosticsIntro;

  /// No description provided for @test.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get test;

  /// No description provided for @tapTest.
  ///
  /// In en, this message translates to:
  /// **'Tap Test (takes about 5 s).'**
  String get tapTest;

  /// No description provided for @median.
  ///
  /// In en, this message translates to:
  /// **'Median (P50)'**
  String get median;

  /// No description provided for @worst.
  ///
  /// In en, this message translates to:
  /// **'Worst'**
  String get worst;

  /// No description provided for @lost.
  ///
  /// In en, this message translates to:
  /// **'Lost'**
  String get lost;

  /// No description provided for @lostOf.
  ///
  /// In en, this message translates to:
  /// **'{lost} of {sent}'**
  String lostOf(int lost, int sent);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
