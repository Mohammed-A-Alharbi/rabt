// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get featureInput => 'لوحة اللمس ولوحة المفاتيح';

  @override
  String get featureMicrophone => 'الميكروفون';

  @override
  String get featureCamera => 'الكاميرا';

  @override
  String get trackpad => 'لوحة اللمس';

  @override
  String get keyboard => 'لوحة المفاتيح';

  @override
  String get micAndCamera => 'الميكروفون والكاميرا';

  @override
  String get routeAuto => 'تلقائي';

  @override
  String get computer => 'الكمبيوتر';

  @override
  String get computerLower => 'الكمبيوتر';

  @override
  String get cancel => 'إلغاء';

  @override
  String get connect => 'اتصال';

  @override
  String get connecting => 'جارٍ الاتصال…';

  @override
  String get retrying => 'جارٍ إعادة المحاولة…';

  @override
  String get disconnect => 'قطع الاتصال';

  @override
  String get notConnected => 'غير متصل';

  @override
  String get connection => 'الاتصال';

  @override
  String get settings => 'الإعدادات';

  @override
  String get pair => 'إقران';

  @override
  String get pairComputer => 'إقران كمبيوتر';

  @override
  String get pairAComputer => 'إقران كمبيوتر';

  @override
  String get save => 'حفظ';

  @override
  String get ok => 'حسنًا';

  @override
  String get off => 'متوقف';

  @override
  String get mute => 'كتم';

  @override
  String get unmute => 'إلغاء الكتم';

  @override
  String get mirror => 'عكس';

  @override
  String get landscape => 'أفقي';

  @override
  String get portrait => 'عمودي';

  @override
  String onWithMs(int ms) {
    return 'يعمل · $ms ms';
  }

  @override
  String get on => 'يعمل';

  @override
  String get textSizeSmall => 'صغير';

  @override
  String get textSizeMedium => 'متوسط';

  @override
  String get textSizeLarge => 'كبير';

  @override
  String get textSizeExtraLarge => 'كبير جدًا';

  @override
  String get themeSystem => 'النظام';

  @override
  String get themeLight => 'فاتح';

  @override
  String get themeDark => 'داكن';

  @override
  String get language => 'اللغة';

  @override
  String get languageSystem => 'النظام';

  @override
  String get errNoToken => 'لم يُصدر الكمبيوتر رمز وصول.';

  @override
  String get errNoHost => 'لا يوجد عنوان معروف لهذا الكمبيوتر.';

  @override
  String get errTls => 'تعذّر التحقق من هوية الكمبيوتر.';

  @override
  String get errClosed => 'أغلق الكمبيوتر الاتصال.';

  @override
  String get errUnexpectedReply => 'رد غير متوقع.';

  @override
  String get errNoUsb =>
      'لا يوجد اتصال USB. مع توصيل الكابل، فعّل مشاركة الإنترنت عبر USB (Android) أو نقطة الاتصال الشخصية (iPhone)، وأبقِ Rabt Desktop قيد التشغيل.';

  @override
  String get errUnreachable =>
      'تعذّر الوصول إلى الكمبيوتر. هل الجهازان على الشبكة نفسها؟';

  @override
  String get errIdentityMismatch => 'هوية الكمبيوتر غير مطابقة.';

  @override
  String get errVersion => 'يُرجى تحديث Rabt على الجهازين.';

  @override
  String get errDenied => 'رُفض الإقران على الكمبيوتر.';

  @override
  String get errNotTrusted =>
      'لم يعد هذا الكمبيوتر يثق بهذا الهاتف. أعد الإقران.';

  @override
  String get errPairRequired => 'أدخل رمز الإقران الظاهر على الكمبيوتر.';

  @override
  String get errLocked => 'محاولات كثيرة جدًا. انتظر 30 ثانية ثم حاول مجددًا.';

  @override
  String get errBadCode => 'رمز الإقران غير صحيح.';

  @override
  String get errBusy => 'هاتف آخر بانتظار الموافقة.';

  @override
  String get errRevoked => 'قطع الكمبيوتر الاتصال.';

  @override
  String get errGeneric => 'خطأ';

  @override
  String get camNotFound => 'لم يتم العثور على كاميرا.';

  @override
  String camStartFailed(String error) {
    return 'تعذّر تشغيل الكاميرا: $error';
  }

  @override
  String camRestartFailed(String error) {
    return 'تعذّرت إعادة تشغيل الكاميرا: $error';
  }

  @override
  String get micNeedsConnection => 'اتصل بكمبيوتر أولًا.';

  @override
  String get micPermission => 'يلزم إذن استخدام الميكروفون.';

  @override
  String micStartFailed(String error) {
    return 'تعذّر تشغيل الميكروفون: $error';
  }

  @override
  String get usbAndroidOnly => 'على Android فقط حاليًا';

  @override
  String get tapToUseCable => 'اضغط لاستخدام الكابل';

  @override
  String get tapToConnect => 'اضغط للاتصال';

  @override
  String get availableFeatures => 'الميزات المتاحة';

  @override
  String get useYourPhoneAs => 'استخدم هاتفك كـ:';

  @override
  String get connectionMethod => 'طريقة الاتصال';

  @override
  String get connectionMethodHint => 'استخدم واحدة أو الاثنتين معًا';

  @override
  String get yourComputers => 'أجهزة الكمبيوتر';

  @override
  String get yourComputersHint => 'إقران مرة واحدة، ثم اتصال تلقائي';

  @override
  String get trackpadSubtitle => 'تحكّم بالكمبيوتر باللمس';

  @override
  String get keyboardSubtitle => 'اكتب على الكمبيوتر من هاتفك';

  @override
  String get start => 'ابدأ';

  @override
  String get micAndCameraSubtitle => 'استخدمهما في Zoom وMeet وTeams…';

  @override
  String get micOff => 'الميكروفون متوقف';

  @override
  String get micMuted => 'مكتوم';

  @override
  String get micOn => 'الميكروفون يعمل';

  @override
  String get cameraOff => 'الكاميرا متوقفة';

  @override
  String get cameraHidden => 'مخفية';

  @override
  String get cameraOn => 'الكاميرا تعمل';

  @override
  String lookingFor(String name) {
    return 'جارٍ البحث عن $name';
  }

  @override
  String get pairing => 'جارٍ الإقران';

  @override
  String lastUsed(String name) {
    return 'آخر استخدام: $name';
  }

  @override
  String get reconnect => 'إعادة الاتصال';

  @override
  String get connectYourComputer => 'وصّل جهاز الكمبيوتر';

  @override
  String get installDesktopHint =>
      'ثبّت Rabt Desktop، ثم امسح رمز QR الظاهر فيه.';

  @override
  String get connectedLower => 'متصل';

  @override
  String forgetTitle(String name) {
    return 'نسيان $name؟';
  }

  @override
  String get forgetBody => 'ستحتاج إلى الإقران مجددًا لاستخدامه.';

  @override
  String get forget => 'نسيان';

  @override
  String get showVideo => 'إظهار الفيديو';

  @override
  String get hideVideo => 'إخفاء الفيديو';

  @override
  String get mutedStillConnected => 'مكتوم · ما زال متصلًا';

  @override
  String get hiddenSendingBlack => 'مخفي · يُرسل شاشة سوداء';

  @override
  String get waitingForConnection => 'بانتظار الاتصال';

  @override
  String onVia(String link) {
    return 'يعمل · عبر $link';
  }

  @override
  String get cameraFront => 'الأمامية';

  @override
  String get cameraBack => 'الخلفية';

  @override
  String rotateDegrees(int degrees) {
    return 'تدوير $degrees°';
  }

  @override
  String get videoHidden => 'الفيديو مخفي';

  @override
  String get computerSeesBlack => 'يرى الكمبيوتر شاشة سوداء';

  @override
  String playingInto(String sink) {
    return 'يُشغَّل الصوت في \"$sink\".';
  }

  @override
  String get noAudioOutput =>
      'لا يوجد على الكمبيوتر مخرج صوت للميكروفون. افتح Rabt Desktop لإعداده.';

  @override
  String get mediaHint =>
      'شغّل الميكروفون أو الكاميرا أو كليهما.\n\nفي Zoom أو Meet أو Teams على الكمبيوتر، اختر الكاميرا المسماة \"Rabt – <هذا الهاتف>\" والميكروفون \"Rabt Microphone\".';

  @override
  String get notConnectedTapToConnect => 'غير متصل · اضغط للاتصال';

  @override
  String get previousTrack => 'المقطع السابق';

  @override
  String get playPause => 'تشغيل / إيقاف مؤقت';

  @override
  String get nextTrack => 'المقطع التالي';

  @override
  String get muteSound => 'كتم الصوت';

  @override
  String get volumeDown => 'خفض الصوت';

  @override
  String get volumeUp => 'رفع الصوت';

  @override
  String get releaseModifiers => 'تحرير كل مفاتيح التعديل';

  @override
  String get edit => 'تعديل';

  @override
  String get delete => 'حذف';

  @override
  String get restoreDefaults => 'استعادة الأزرار الافتراضية';

  @override
  String get customButtons => 'أزرار مخصصة';

  @override
  String get add => 'إضافة';

  @override
  String get newButton => 'زر جديد';

  @override
  String get editButton => 'تعديل الزر';

  @override
  String get buttonLabel => 'الاسم';

  @override
  String modifiersFor(String os) {
    return 'مفاتيح التعديل ($os)';
  }

  @override
  String get keyField => 'المفتاح';

  @override
  String sends(String combo) {
    return 'يُرسل: $combo';
  }

  @override
  String get leftClick => 'نقرة يسرى';

  @override
  String get rightClick => 'نقرة يمنى';

  @override
  String typeOn(String name) {
    return 'اكتب على $name';
  }

  @override
  String trackpadHero(String device) {
    return '$device بين أطراف أصابعك';
  }

  @override
  String get dragging => 'جارٍ السحب…';

  @override
  String get trackpadHelp =>
      'اضغط للنقر · إصبعان للتمرير\nضغطة بإصبعين للنقر الأيمن · اضغط مطولًا ثم حرّك للسحب';

  @override
  String get scrollStrip => 'تمرير';

  @override
  String get tapToTypeOnComputer => 'اضغط هنا للكتابة على الكمبيوتر';

  @override
  String get typeHere => 'اكتب هنا…';

  @override
  String get clearField => 'مسح الحقل (لا يحذف شيئًا من الكمبيوتر)';

  @override
  String get keysHeader => 'المفاتيح';

  @override
  String get functionKeys => 'مفاتيح الوظائف';

  @override
  String shortcutsFor(String os) {
    return 'الاختصارات · $os';
  }

  @override
  String get scCopy => 'نسخ';

  @override
  String get scPaste => 'لصق';

  @override
  String get scCut => 'قص';

  @override
  String get scUndo => 'تراجع';

  @override
  String get scRedo => 'إعادة';

  @override
  String get scSelectAll => 'تحديد الكل';

  @override
  String get scSave => 'حفظ';

  @override
  String get scFind => 'بحث';

  @override
  String get scNewTab => 'علامة تبويب جديدة';

  @override
  String get scCloseTab => 'إغلاق علامة التبويب';

  @override
  String get scReopenTab => 'إعادة فتح علامة التبويب';

  @override
  String get scSwitchApp => 'تبديل التطبيق';

  @override
  String get scShowDesktop => 'إظهار سطح المكتب';

  @override
  String get scTaskView => 'عرض المهام';

  @override
  String get scExplorer => 'مستكشف الملفات';

  @override
  String get scScreenshot => 'لقطة شاشة';

  @override
  String get scTaskManager => 'إدارة المهام';

  @override
  String get scCloseWindow => 'إغلاق النافذة';

  @override
  String get scLock => 'قفل الشاشة';

  @override
  String get scRefresh => 'تحديث';

  @override
  String get scSpotlight => 'Spotlight';

  @override
  String get scMissionControl => 'Mission Control';

  @override
  String get scSwitchWindow => 'تبديل النافذة';

  @override
  String get scForceQuit => 'فرض الإنهاء';

  @override
  String get scQuitApp => 'إنهاء التطبيق';

  @override
  String get scActivities => 'الأنشطة';

  @override
  String get scTerminal => 'الطرفية';

  @override
  String get keyPlayPause => 'تشغيل/إيقاف مؤقت';

  @override
  String get keyNextTrack => 'المقطع التالي';

  @override
  String get keyPrevTrack => 'المقطع السابق';

  @override
  String get keyMute => 'كتم الصوت';

  @override
  String get keyVolUp => 'الصوت +';

  @override
  String get keyVolDown => 'الصوت −';

  @override
  String get noComputerPaired => 'لا يوجد كمبيوتر مقترن بعد';

  @override
  String get openDesktopPairQr =>
      'افتح Rabt Desktop على الكمبيوتر، ثم أقرِن الهاتف برمز QR الظاهر فيه.';

  @override
  String get links => 'الاتصالات';

  @override
  String get linksHint => 'يمكن تشغيل Wi-Fi وUSB في الوقت نفسه.';

  @override
  String get useFor => 'الاستخدام';

  @override
  String get disconnectAll => 'قطع كل الاتصالات';

  @override
  String connectedHost(String host) {
    return 'متصل · $host';
  }

  @override
  String get offNeedsCable => 'متوقف · يحتاج إلى كابل USB';

  @override
  String get notConnectedLower => 'غير متصل';

  @override
  String usingLinkFallback(String link) {
    return 'يستخدم $link (بديل)';
  }

  @override
  String usingLink(String link) {
    return 'يستخدم $link';
  }

  @override
  String get connectingToComputer => 'جارٍ الاتصال بالكمبيوتر…';

  @override
  String get noComputerPairedDot => 'لا يوجد كمبيوتر مقترن بعد.';

  @override
  String get notConnectedDot => 'غير متصل.';

  @override
  String get appSettings => 'إعدادات التطبيق';

  @override
  String get appearance => 'المظهر';

  @override
  String get general => 'عام';

  @override
  String get vibration => 'الاهتزاز عند اللمس';

  @override
  String get vibrationHint => 'النقرات والمفاتيح والأزرار';

  @override
  String get keepScreenOn => 'إبقاء الشاشة مضاءة';

  @override
  String get keepScreenOnHint =>
      'أثناء فتح لوحة اللمس أو لوحة المفاتيح أو الميكروفون أو الكاميرا';

  @override
  String get diagnostics => 'تشخيص الاتصال';

  @override
  String get diagnosticsHint => 'قياس زمن الاستجابة لكل اتصال';

  @override
  String get resetSettings => 'إعادة الإعدادات إلى الوضع الافتراضي';

  @override
  String get resetSettingsHint => 'تبقى أجهزة الكمبيوتر المقترنة كما هي';

  @override
  String get resetTitle => 'إعادة ضبط كل الإعدادات؟';

  @override
  String get resetBody =>
      'تعود السرعات والسمة وحجم النص واللغة وخيارات الكاميرا والميكروفون إلى قيمها الافتراضية. تبقى أجهزة الكمبيوتر مقترنة.';

  @override
  String get reset => 'إعادة الضبط';

  @override
  String get about => 'حول';

  @override
  String get thisPhone => 'هذا الهاتف';

  @override
  String phoneIdLine(String name, String id) {
    return '$name · المعرّف $id';
  }

  @override
  String get licenses => 'تراخيص البرمجيات مفتوحة المصدر';

  @override
  String get licensesHint => 'Rabt برنامج حر بموجب ترخيص MIT';

  @override
  String get licenseLegalese => 'ترخيص MIT · المساهمون في Rabt';

  @override
  String get textSize => 'حجم النص';

  @override
  String get textSizeHint => 'تتغير العناوين والتسميات والنصوص بالنسبة نفسها.';

  @override
  String get theme => 'السمة';

  @override
  String sectionSettings(String section) {
    return 'إعدادات $section';
  }

  @override
  String get linksAndComputers => 'الاتصالات وأجهزة الكمبيوتر';

  @override
  String get allAppSettings => 'كل إعدادات التطبيق';

  @override
  String get pointerSpeed => 'سرعة المؤشر';

  @override
  String get scrollSpeed => 'سرعة التمرير';

  @override
  String get naturalScrolling => 'التمرير الطبيعي';

  @override
  String get naturalScrollingHint => 'يتبع المحتوى أصابعك كما في الهاتف';

  @override
  String get tapToClick => 'اضغط للنقر';

  @override
  String get keyboardAutoOpen => 'فتح لوحة مفاتيح الهاتف تلقائيًا';

  @override
  String get keyboardAutoOpenHint => 'وإلا فستُفتح عند الضغط على مربع النص';

  @override
  String get vibrateOnKey => 'الاهتزاز عند الضغط على المفاتيح';

  @override
  String get noiseSuppression => 'إلغاء الضوضاء';

  @override
  String get echoCancellation => 'إلغاء الصدى';

  @override
  String get automaticVolume => 'ضبط الصوت تلقائيًا';

  @override
  String get hdHint => 'صورة أوضح، لكنها تستهلك بطارية وبيانات أكثر';

  @override
  String get mirrorHint => 'قلب الصورة أفقيًا على الكمبيوتر';

  @override
  String connectedTo(String name) {
    return 'تم الاتصال بـ $name';
  }

  @override
  String get tabScan => 'مسح';

  @override
  String get tabNearby => 'قريب';

  @override
  String get tabManual => 'يدوي';

  @override
  String get approveOnComputer =>
      'وافق على الطلب على الكمبيوتر لإكمال الإقران.';

  @override
  String get scanHint =>
      'افتح Rabt Desktop على الكمبيوتر ووجّه الكاميرا نحو رمز QR.';

  @override
  String get nearbySearching =>
      'جارٍ البحث عن أجهزة كمبيوتر تشغّل Rabt على هذه الشبكة…\n\nلا يظهر جهازك؟ تأكد أن الجهازين على شبكة Wi-Fi نفسها، أو استخدم رمز QR.';

  @override
  String get usbManualHint =>
      'USB: وصّل الكابل، ثم فعّل مشاركة الإنترنت عبر USB (في Android: الإعدادات ← الشبكة ← نقطة الاتصال) أو نقطة الاتصال الشخصية (iPhone). ثم أدخل الرمز الظاهر على الكمبيوتر.';

  @override
  String get computerAddress => 'عنوان الكمبيوتر';

  @override
  String get port => 'المنفذ';

  @override
  String get pairingCode => 'رمز الإقران';

  @override
  String get pairingCodeHint => '6 أرقام تظهر في Rabt Desktop';

  @override
  String get tofuNote =>
      'دون رمز QR، يُوثق بهوية الكمبيوتر عند أول استخدام وتُحفظ بعد ذلك. أقرِن الأجهزة على شبكة تثق بها.';

  @override
  String pairWith(String name) {
    return 'الإقران مع $name';
  }

  @override
  String get codeOnComputer => 'الرمز الظاهر على الكمبيوتر';

  @override
  String get diagnosticsIntro =>
      'يرسل 200 رسالة صغيرة إلى الكمبيوتر بفاصل 20 ms، ويقيس زمن ذهاب كل منها وعودتها. يصل الإدخال إلى الكمبيوتر في نحو نصف هذا الزمن.';

  @override
  String get test => 'اختبار';

  @override
  String get tapTest => 'اضغط «اختبار» (يستغرق نحو 5 ثوانٍ).';

  @override
  String get median => 'الوسيط (P50)';

  @override
  String get worst => 'الأسوأ';

  @override
  String get lost => 'المفقود';

  @override
  String lostOf(int lost, int sent) {
    return '$lost من $sent';
  }
}
