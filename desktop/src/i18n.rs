//! English and Arabic for the desktop window.
//!
//! The source text is English. The page (`ui/app.js`) translates its own
//! text with [`table`]; Rust translates the messages it produces with
//! `tmsg`, which also fills `{}` placeholders (an error from Windows inside
//! "Setup failed: {}" stays as Windows wrote it). The browser engine does the
//! right-to-left layout.

use std::collections::HashMap;
use std::sync::LazyLock;
use std::sync::atomic::{AtomicBool, Ordering};

static RTL: AtomicBool = AtomicBool::new(false);

/// `system`, `en` or `ar` (the `language` setting) → is it Arabic?
pub fn resolve(setting: &str) -> bool {
    match setting {
        "ar" => true,
        "en" => false,
        _ => sys_locale::get_locales().next().is_some_and(|l| {
            let l = l.to_ascii_lowercase();
            l == "ar" || l.starts_with("ar-") || l.starts_with("ar_")
        }),
    }
}

pub fn set_arabic(on: bool) {
    RTL.store(on, Ordering::Relaxed);
}

/// The window is in Arabic and laid out right to left.
pub fn rtl() -> bool {
    RTL.load(Ordering::Relaxed)
}

static TABLE: LazyLock<HashMap<&'static str, &'static str>> =
    LazyLock::new(|| AR.iter().copied().collect());

/// Every English → Arabic pair, for the page.
pub fn table() -> HashMap<&'static str, &'static str> {
    TABLE.clone()
}

fn fill(template: &str, mut args: impl Iterator<Item = String>) -> String {
    let mut out = String::with_capacity(template.len() + 16);
    let mut parts = template.split("{}");
    out.push_str(parts.next().unwrap_or_default());
    for part in parts {
        out.push_str(&args.next().unwrap_or_default());
        out.push_str(part);
    }
    out
}

/// Translates a finished English message from another module (status lines,
/// setup progress). Unknown text, such as an error from Windows, stays as is.
pub fn tmsg(msg: &str) -> String {
    if !rtl() {
        return msg.to_string();
    }
    if let Some(ar) = TABLE.get(msg) {
        return (*ar).to_string();
    }
    for (en, ar) in AR.iter().filter(|(en, _)| en.contains("{}")) {
        if let Some(caps) = capture(en, msg) {
            return fill(ar, caps.into_iter().map(str::to_string));
        }
    }
    msg.to_string()
}

/// Matches `msg` against a template with `{}` holes and returns the holes.
fn capture<'a>(template: &str, msg: &'a str) -> Option<Vec<&'a str>> {
    let pieces: Vec<&str> = template.split("{}").collect();
    let mut rest = msg.strip_prefix(pieces[0])?;
    let mut caps = Vec::new();
    for (i, piece) in pieces.iter().enumerate().skip(1) {
        let last = i == pieces.len() - 1;
        let at = if piece.is_empty() {
            if last { rest.len() } else { return None }
        } else if last {
            if !rest.ends_with(piece) {
                return None;
            }
            rest.len() - piece.len()
        } else {
            rest.find(piece)?
        };
        caps.push(&rest[..at]);
        rest = &rest[at + piece.len()..];
    }
    rest.is_empty().then_some(caps)
}

// ---------------------------------------------------------------- Arabic

/// English → Arabic. Product names, units and technical names (USB, Wi-Fi,
/// fps, ms, dB, adb, PIN, Zoom…) stay in Latin letters.
static AR: &[(&str, &str)] = &[
    // Sidebar and pages
    ("Devices", "الأجهزة"),
    ("Mic & Camera", "الميكروفون والكاميرا"),
    ("Settings", "الإعدادات"),
    ("Activity", "النشاط"),
    ("{} link(s) active", "الاتصالات النشطة: {}"),
    ("Waiting for a phone", "بانتظار هاتف"),
    // Time and platforms
    ("just now", "الآن"),
    ("{} min ago", "قبل {} دقيقة"),
    ("{} h ago", "قبل {} ساعة"),
    ("{} days ago", "قبل {} يوم"),
    ("Phone", "هاتف"),
    // Approval
    ("Allow this phone?", "هل تسمح لهذا الهاتف؟"),
    (
        "It will be able to use this computer's mouse and keyboard and send microphone and camera. Only allow phones you own.",
        "سيتمكن من استخدام الفأرة ولوحة المفاتيح في هذا الحاسوب وإرسال الميكروفون والكاميرا. اسمح فقط للهواتف التي تملكها.",
    ),
    ("Don't allow", "عدم السماح"),
    ("Allow", "سماح"),
    // Devices
    (
        "Phones connected now, and every phone that has paired with this computer.",
        "الهواتف المتصلة الآن، وكل هاتف سبق إقرانه بهذا الحاسوب.",
    ),
    ("Pair another phone", "إقران هاتف آخر"),
    ("Hide", "إخفاء"),
    ("Show code", "إظهار الرمز"),
    ("Hi, {}", "مرحبًا، {}"),
    ("Searching for devices…", "جارٍ البحث عن الأجهزة…"),
    (
        "Open Rabt on your phone and scan this code. Phones on the same Wi-Fi\nalso see this computer under Nearby, and Android phones can use USB.",
        "افتح Rabt على هاتفك وامسح هذا الرمز. الهواتف المتصلة بشبكة Wi-Fi نفسها\nترى هذا الحاسوب أيضًا ضمن الأجهزة القريبة، ويمكن لهواتف Android استخدام USB.",
    ),
    ("or enter this code", "أو أدخل هذا الرمز"),
    (
        "Too many wrong attempts — wait 30 seconds",
        "محاولات خاطئة كثيرة — انتظر 30 ثانية",
    ),
    ("New code", "رمز جديد"),
    ("{} · port {}", "{} · المنفذ {}"),
    ("no network", "لا توجد شبكة"),
    ("Joining over Wi-Fi…", "جارٍ الاتصال عبر Wi-Fi…"),
    ("+ Connect via Wi-Fi", "+ الاتصال عبر Wi-Fi"),
    (
        "One-time setup: the phone learns this computer's Wi-Fi address and keeps a Wi-Fi link, so the trackpad works without the cable.",
        "إعداد لمرة واحدة: يحفظ الهاتف عنوان هذا الحاسوب على شبكة Wi-Fi ويبقي اتصالًا عبرها، فتعمل لوحة اللمس دون الكابل.",
    ),
    (
        "This computer is not on a network",
        "هذا الحاسوب غير متصل بأي شبكة",
    ),
    ("Disconnect", "قطع الاتصال"),
    ("In use:", "قيد الاستخدام:"),
    ("Trackpad & keyboard", "لوحة اللمس ولوحة المفاتيح"),
    ("Microphone", "الميكروفون"),
    ("Camera", "الكاميرا"),
    ("Paired phones", "الهواتف المقترنة"),
    ("connected now", "متصل الآن"),
    ("last seen {}", "آخر ظهور {}"),
    ("Forget", "إزالة"),
    ("Revoke this phone's access", "إلغاء صلاحية هذا الهاتف"),
    // Mic & Camera
    (
        "Preview and test what your phone sends, and make it available to Zoom, Meet, Teams…",
        "عاين واختبر ما يرسله هاتفك، واجعله متاحًا في Zoom وMeet وTeams…",
    ),
    ("LIVE", "مباشر"),
    ("OFF", "متوقف"),
    (
        "Speak into your phone — the meter should move.",
        "تحدّث إلى هاتفك — يجب أن يتحرك المؤشر.",
    ),
    (
        "Turn on the microphone in the phone app (Mic & Camera).",
        "شغّل الميكروفون من تطبيق الهاتف (الميكروفون والكاميرا).",
    ),
    ("Speak now… {} s", "تحدّث الآن… {} ث"),
    ("Test microphone", "اختبار الميكروفون"),
    (
        "Turn on the microphone in the phone app first",
        "شغّل الميكروفون من تطبيق الهاتف أولًا",
    ),
    (
        "No audio arrived from the phone.",
        "لم يصل أي صوت من الهاتف.",
    ),
    (
        "Very quiet ({} dB). Is the mic muted on the phone?",
        "الصوت منخفض جدًا ({} dB). هل الميكروفون مكتوم في الهاتف؟",
    ),
    (
        "Working: peak {} dB. Playing it back now.",
        "يعمل: الذروة {} dB. جارٍ تشغيل التسجيل الآن.",
    ),
    ("Volume boost", "تضخيم الصوت"),
    ("Reset", "إعادة الضبط"),
    (
        "Makes the phone's voice louder in Zoom, Meet and other apps. Saved for next time.",
        "يرفع صوت الهاتف في Zoom وMeet والتطبيقات الأخرى، ويُحفظ للمرات القادمة.",
    ),
    (
        "In Zoom, Meet or Teams choose the microphone",
        "في Zoom أو Meet أو Teams اختر الميكروفون",
    ),
    (
        "Rename it to \"Rabt Microphone\"",
        "إعادة تسميته إلى \"Rabt Microphone\"",
    ),
    (
        "One Windows administrator prompt",
        "موافقة مسؤول واحدة في Windows",
    ),
    (
        "Apps can't see the phone microphone yet",
        "لا ترى التطبيقات ميكروفون الهاتف بعد",
    ),
    (
        "A virtual audio cable turns Rabt's audio into a microphone that every app can select. One-time setup.",
        "كابل صوت افتراضي يحوّل صوت Rabt إلى ميكروفون تستطيع كل التطبيقات اختياره. إعداد لمرة واحدة.",
    ),
    ("Set up virtual microphone", "إعداد الميكروفون الافتراضي"),
    ("Refresh devices", "تحديث الأجهزة"),
    ("{} fps", "{} fps"),
    ("Waiting for video…", "بانتظار الفيديو…"),
    (
        "Turn on the camera in the phone app",
        "شغّل الكاميرا من تطبيق الهاتف",
    ),
    ("{} × {} · {} frames/s", "{} × {} · {} إطار/ث"),
    ("Receiving video at {} fps", "يصل الفيديو بمعدل {} fps"),
    ("Resolution {} × {}", "الدقة {} × {}"),
    (
        "Apps can use it as \"{}\"",
        "تستطيع التطبيقات استخدامها باسم \"{}\"",
    ),
    (
        "Virtual camera not set up yet (see below)",
        "الكاميرا الافتراضية غير مُعدّة بعد (انظر أدناه)",
    ),
    ("Measuring the stream…", "جارٍ قياس البث…"),
    ("Test camera", "اختبار الكاميرا"),
    (
        "Turn on the camera in the phone app first",
        "شغّل الكاميرا من تطبيق الهاتف أولًا",
    ),
    ("Open Windows Camera app", "فتح تطبيق الكاميرا في Windows"),
    (
        "See the Rabt camera exactly as other apps do",
        "شاهد كاميرا Rabt كما تراها التطبيقات الأخرى",
    ),
    (
        "In Zoom, Meet or Teams choose the camera",
        "في Zoom أو Meet أو Teams اختر الكاميرا",
    ),
    (
        "Apps can't see the phone camera yet",
        "لا ترى التطبيقات كاميرا الهاتف بعد",
    ),
    ("Set up virtual camera", "إعداد الكاميرا الافتراضية"),
    // Settings
    ("General", "عام"),
    ("Start Rabt when I sign in", "تشغيل Rabt عند تسجيل الدخول"),
    ("Start hidden in the tray", "التشغيل مخفيًا في علبة النظام"),
    (
        "Start hidden in the menu bar",
        "التشغيل مخفيًا في شريط القوائم",
    ),
    (
        "Closing the window keeps Rabt running in the tray, so phones stay connected.",
        "إغلاق النافذة يُبقي Rabt يعمل في علبة النظام، فتبقى الهواتف متصلة.",
    ),
    (
        "Closing the window keeps Rabt running in the menu bar, so phones stay connected.",
        "إغلاق النافذة يُبقي Rabt يعمل في شريط القوائم، فتبقى الهواتف متصلة.",
    ),
    // Tray menu
    ("Open Rabt", "فتح Rabt"),
    ("Quit Rabt", "إنهاء Rabt"),
    (
        "Phones reconnect by themselves as soon as Rabt is running.",
        "تعيد الهواتف الاتصال تلقائيًا بمجرد تشغيل Rabt.",
    ),
    ("Sign-in screen", "شاشة تسجيل الدخول"),
    (
        "Use the trackpad and keyboard on the Windows sign-in screen",
        "استخدام لوحة اللمس ولوحة المفاتيح في شاشة تسجيل الدخول إلى Windows",
    ),
    (
        "On. While this PC is locked you can type your PIN from the phone.",
        "مفعّل. أثناء قفل هذا الحاسوب يمكنك كتابة رمز PIN من الهاتف.",
    ),
    (
        "Installed but not running. Turn it off and on again to repair it.",
        "مثبّت لكنه لا يعمل. أوقفه ثم فعّله مجددًا لإصلاحه.",
    ),
    (
        "Installed for a different version of Rabt. Turn it off and on again to update it.",
        "مثبّت لإصدار مختلف من Rabt. أوقفه ثم فعّله مجددًا لتحديثه.",
    ),
    (
        "Windows keeps the PIN / password screen separate from normal apps. This adds a small Rabt service (one administrator prompt) that works only while the PC is locked, and only for Rabt.",
        "يفصل Windows شاشة رمز PIN وكلمة المرور عن التطبيقات العادية. يضيف هذا الخيار خدمة صغيرة من Rabt (بموافقة مسؤول واحدة) تعمل فقط أثناء قفل الحاسوب، ولـ Rabt وحده.",
    ),
    ("Could not change it: {}", "تعذّر التغيير: {}"),
    ("Appearance", "المظهر"),
    ("Theme", "السمة"),
    ("System", "النظام"),
    ("Light", "فاتح"),
    ("Dark", "داكن"),
    ("Language", "اللغة"),
    ("Connection", "الاتصال"),
    (
        "Android USB debugging (adb), for developers",
        "تصحيح USB في Android (adb)، للمطوّرين",
    ),
    (
        "Phones connect over the cable by turning on USB tethering (Android) or Personal Hotspot (iPhone); that needs nothing on this computer.",
        "تتصل الهواتف عبر الكابل بتفعيل مشاركة الإنترنت عبر USB (Android) أو نقطة الاتصال الشخصية (iPhone)، ولا يحتاج ذلك أي شيء على هذا الحاسوب.",
    ),
    ("USB status: {}", "حالة USB: {}"),
    (
        "Let phones on this network find this computer",
        "السماح للهواتف على هذه الشبكة بالعثور على هذا الحاسوب",
    ),
    ("Port {} · Fingerprint {}…", "المنفذ {} · البصمة {}…"),
    ("Permissions", "الأذونات"),
    (
        "Allow Rabt in System Settings → Privacy & Security → Accessibility so the trackpad and keyboard can control this Mac.",
        "اسمح لـ Rabt من إعدادات النظام ← الخصوصية والأمن ← تسهيلات الاستخدام، لتتحكم لوحة اللمس ولوحة المفاتيح بهذا الـ Mac.",
    ),
    ("Reset settings to defaults", "استعادة الإعدادات الافتراضية"),
    (
        "Paired phones stay paired.",
        "تبقى الهواتف المقترنة كما هي.",
    ),
    (
        "Restore all settings on this page and the microphone output?",
        "استعادة كل الإعدادات في هذه الصفحة ومخرج الميكروفون؟",
    ),
    ("Cancel", "إلغاء"),
    ("Reset identity…", "إعادة تعيين الهوية…"),
    (
        "Forgets every phone; all must pair again.",
        "تُنسى كل الهواتف، ويجب إقرانها جميعًا من جديد.",
    ),
    (
        "Forget all phones and create a new identity on next start?",
        "نسيان كل الهواتف وإنشاء هوية جديدة عند التشغيل القادم؟",
    ),
    ("Reset identity", "إعادة تعيين الهوية"),
    ("About", "حول"),
    (
        "Rabt Desktop {} · MIT License",
        "Rabt Desktop {} · رخصة MIT",
    ),
    ("Settings folder: {}", "مجلد الإعدادات: {}"),
    (
        "Local-first: nothing leaves your network.",
        "محلي أولًا: لا شيء يغادر شبكتك.",
    ),
    // Activity
    ("Performance", "الأداء"),
    (
        "Time each step takes on this computer, measured continuously.",
        "الوقت الذي تستغرقه كل خطوة على هذا الحاسوب، ويُقاس باستمرار.",
    ),
    ("Step", "الخطوة"),
    ("Count", "العدد"),
    ("Max", "الأقصى"),
    (
        "Input: wait before injection",
        "الإدخال: الانتظار قبل التنفيذ",
    ),
    ("Input: injection call", "الإدخال: تنفيذ الحركة"),
    ("Camera: decode frame", "الكاميرا: فك ترميز الإطار"),
    (
        "Camera: to virtual camera",
        "الكاميرا: إلى الكاميرا الافتراضية",
    ),
    (
        "Microphone: buffered audio",
        "الميكروفون: الصوت المخزّن مؤقتًا",
    ),
    (
        "Stale pointer moves merged instead of replayed: {}",
        "حركات المؤشر القديمة المدموجة بدل إعادتها: {}",
    ),
    ("Scheduling: {}", "الجدولة: {}"),
    ("Log", "السجل"),
    (
        "Newest first. Times are UTC.",
        "الأحدث أولًا. الأوقات بتوقيت UTC.",
    ),
    ("Nothing yet.", "لا شيء بعد."),
    // Messages from other modules (see `tmsg`)
    (
        "Starting the virtual camera…",
        "جارٍ تشغيل الكاميرا الافتراضية…",
    ),
    (
        "The built-in virtual camera needs Windows 11. The preview above shows the live feed.",
        "تحتاج الكاميرا الافتراضية المدمجة إلى Windows 11. تعرض المعاينة أعلاه البث المباشر.",
    ),
    (
        "One-time setup adds Rabt as a camera in every app. Windows will ask for administrator approval once.",
        "يضيف الإعداد لمرة واحدة Rabt ككاميرا في كل التطبيقات. سيطلب Windows موافقة المسؤول مرة واحدة.",
    ),
    (
        "Could not start the virtual camera: {}",
        "تعذّر تشغيل الكاميرا الافتراضية: {}",
    ),
    (
        "Approve the Windows prompt to finish setup…",
        "وافق على طلب Windows لإكمال الإعداد…",
    ),
    ("Setup failed: {}", "فشل الإعداد: {}"),
    (
        "A built-in macOS camera extension is on the roadmap. The preview above shows the live feed.",
        "امتداد كاميرا مدمج لـ macOS ضمن خطة التطوير. تعرض المعاينة أعلاه البث المباشر.",
    ),
    (
        "Linux: load v4l2loopback (sudo modprobe v4l2loopback card_label=Rabt) — built-in support is on the roadmap.",
        "على Linux حمّل v4l2loopback بالأمر sudo modprobe v4l2loopback card_label=Rabt — الدعم المدمج ضمن خطة التطوير.",
    ),
    ("Approve the Windows prompt…", "وافق على طلب Windows…"),
    (
        "Renamed. Restart Zoom/Meet/Teams to see \"Rabt Microphone\".",
        "تمت إعادة التسمية. أعد تشغيل Zoom/Meet/Teams لترى \"Rabt Microphone\".",
    ),
    ("Rename failed: {}", "فشلت إعادة التسمية: {}"),
    (
        "Setting up the virtual microphone…",
        "جارٍ إعداد الميكروفون الافتراضي…",
    ),
    (
        "Downloading VB-CABLE from vb-audio.com…",
        "جارٍ تنزيل VB-CABLE من vb-audio.com…",
    ),
    (
        "{} — opened vb-audio.com so you can install it manually.",
        "{} — فُتح موقع vb-audio.com لتثبيته يدويًا.",
    ),
    (
        "Installing — approve the Windows prompt…",
        "جارٍ التثبيت — وافق على طلب Windows…",
    ),
    (
        "Virtual microphone ready: choose \"{}\" in your apps.",
        "الميكروفون الافتراضي جاهز: اختر \"{}\" في تطبيقاتك.",
    ),
    (
        "VB-CABLE installed. Restart your computer if it does not appear yet.",
        "تم تثبيت VB-CABLE. أعد تشغيل الحاسوب إن لم يظهر بعد.",
    ),
    ("Off", "متوقف"),
    (
        "adb not installed (optional; USB tethering needs nothing)",
        "adb غير مثبّت (اختياري، ومشاركة الإنترنت عبر USB لا تحتاجه)",
    ),
    (
        "No Android device on USB",
        "لا يوجد جهاز Android متصل عبر USB",
    ),
    ("Ready ({} Android device(s))", "جاهز (أجهزة Android: {})"),
];

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn templates_fill_and_capture() {
        assert_eq!(
            fill("{} · port {}", ["a".into(), "47800".into()].into_iter()),
            "a · port 47800"
        );
        assert_eq!(
            capture("Setup failed: {}", "Setup failed: denied"),
            Some(vec!["denied"])
        );
        assert_eq!(
            capture(
                "Ready ({} Android device(s))",
                "Ready (2 Android device(s))"
            ),
            Some(vec!["2"])
        );
        assert_eq!(
            capture(
                "{} — opened vb-audio.com so you can install it manually.",
                "x — opened vb-audio.com so you can install it manually."
            ),
            Some(vec!["x"])
        );
        assert_eq!(capture("Setup failed: {}", "Rename failed: x"), None);
    }

    #[test]
    fn every_entry_is_unique_and_keeps_its_placeholders() {
        let mut seen = std::collections::HashSet::new();
        for (en, ar) in AR {
            assert!(seen.insert(en), "duplicate entry {en:?}");
            assert_eq!(en.matches("{}").count(), ar.matches("{}").count(), "{en:?}");
            assert!(
                !ar.contains("ربط"),
                "the Arabic brand name is not used: {ar:?}"
            );
        }
    }

    /// Every `t("…")` / `tf("…")` in the page has an Arabic entry.
    #[test]
    fn page_strings_are_translated() {
        let src = include_str!("../ui/app.js");
        let mut missing = Vec::new();
        for call in ["t(\"", "tf(\""] {
            for (i, _) in src.match_indices(call) {
                let prev = src[..i].chars().last().unwrap_or(' ');
                if prev.is_alphanumeric() || prev == '_' || prev == '.' {
                    continue;
                }
                let mut lit = String::new();
                let mut chars = src[i + call.len()..].chars();
                while let Some(c) = chars.next() {
                    match c {
                        '"' => break,
                        '\\' => match chars.next() {
                            Some('n') => lit.push('\n'),
                            Some(other) => lit.push(other),
                            None => {}
                        },
                        _ => lit.push(c),
                    }
                }
                if !TABLE.contains_key(lit.as_str()) {
                    missing.push(lit);
                }
            }
        }
        missing.sort();
        missing.dedup();
        assert!(missing.is_empty(), "no Arabic for: {missing:#?}");
    }
}
