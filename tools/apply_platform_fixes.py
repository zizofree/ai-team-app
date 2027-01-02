#!/usr/bin/env python3
"""Apply platform fixes after `flutter create` in CI (platform folders are generated there).

Image assets (do not swap them):
- flutter/assets/icon.png  EXTERNAL app icon: 1024x1024, opaque (no alpha,
  no white border). Source for every platform icon generated below.
- flutter/assets/logo.png  INTERNAL logo: transparent background, trimmed.
  For in-app use only (needs a pubspec assets entry + Image.asset path).
- public/logo.png          Same transparent logo for the web UI.

Fixes, per platform (only folders that exist are touched; CI generates one
platform per workflow):
- macOS: PRODUCT_NAME = "AI Team" in the Runner target's build configs
  (whatever the template wrote: ai_team_app, $(TARGET_NAME), ...), so the
  bundle is "AI Team.app"; CFBundleName/DisplayName (+ ar/en strings);
  network.client + audio-input + files.user-selected.read-write
  entitlements (without the last one the sandboxed app cannot open the
  file the user picked: file_picker fails ENTITLEMENT_NOT_FOUND);
  mic/speech/photo usage descriptions;
  every AppIcon size regenerated from icon.png.
- iOS: same name treatment (PRODUCT_NAME -> "AI Team.app"), mic/speech/
  photo/local network usage descriptions, ATS local networking, icons
  without alpha. File picking needs no entitlement/permission there:
  PHPicker (images) and UIDocumentPicker (files) run out of process and
  hand the app a copy; the photo usage string is belt-and-braces only.
- Android: label "AI Team" / Arabic via strings, INTERNET +
  ACCESS_NETWORK_STATE + RECORD_AUDIO, cleartext http (local server),
  <queries> for speech recognition, legacy + adaptive launcher icons.
  File picking uses the Storage Access Framework (system picker), so no
  READ_EXTERNAL_STORAGE / READ_MEDIA_* permission is needed or wanted.
- Windows: window title, Runner.rc names, BINARY_NAME = AI_Team
  (AI_Team.exe; a space breaks Flutter's target lookup), app_icon.ico.
  File picking uses the native open dialog; no permission/entitlement.

STRICT: if a platform folder exists but a fix cannot be applied or verified
(name still ai_team_app/$(TARGET_NAME), default icon left, missing
permission, ...), the script exits non-zero. No false success.
Idempotent: safe to run more than once. Requires Pillow (pip install pillow).
"""
import json
import os
import plistlib
import re
import struct
import sys

# Windows CI consoles default to cp1252, which cannot encode Arabic text
# printed below. Force UTF-8 (never crash on a print).
for _stream in (sys.stdout, sys.stderr):
    try:
        _stream.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FL = os.path.join(ROOT, "flutter")
NAME_EN = "AI Team"
NAME_AR = "فريق AI"
MIC_DESC = ("AI Team uses the microphone for voice input. "
            "يستخدم فريق AI الميكروفون للإدخال الصوتي.")
SPEECH_DESC = ("AI Team uses speech recognition to turn your voice into text. "
               "يستخدم فريق AI التعرف على الكلام لتحويل صوتك إلى نص.")
PHOTO_DESC = ("AI Team lets you pick a group photo and files to upload. "
              "يتيح فريق AI اختيار صورة للجروب وملفات للرفع.")
# Dark navy matching icon.png corners (adaptive-icon background).
ICON_BG_HEX = "#1A131C"

done = []
errors = []


def note(msg):
    done.append(msg)
    print("[OK]", msg)


def fail(msg):
    errors.append(msg)
    print("[FAIL]", msg)


def check(cond, ok_msg, fail_msg):
    if cond:
        note(ok_msg)
    else:
        fail(fail_msg)
    return cond


def read(p):
    with open(p, encoding="utf-8", errors="ignore") as f:
        return f.read()


def write(p, s):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f:
        f.write(s)


# ---------------------------------------------------------------- images

def load_images():
    """Return (icon RGB 1024, logo RGBA or None). Fail hard if icon is bad."""
    try:
        from PIL import Image
    except ImportError:
        fail("Pillow missing - icons cannot be generated (pip install pillow)")
        return None, None
    src = os.path.join(FL, "assets", "icon.png")
    if not os.path.exists(src):
        fail(f"external icon source missing: {src}")
        return None, None
    icon = Image.open(src)
    if icon.size != (1024, 1024):
        fail(f"icon.png must be 1024x1024, got {icon.size}")
    icon = icon.convert("RGB")  # opaque: iOS rejects alpha icons
    corners = [icon.getpixel(p) for p in ((0, 0), (1023, 0), (0, 1023), (1023, 1023))]
    if any(min(c) > 200 for c in corners):
        fail(f"icon.png has a white/light border (corners {corners}); "
             "the external icon must be full-bleed opaque")
    else:
        note(f"icon.png: 1024x1024 opaque, dark corners {corners[0]}")
    logo = None
    logo_path = os.path.join(FL, "assets", "logo.png")
    if os.path.exists(logo_path):
        logo = Image.open(logo_path).convert("RGBA")
        if logo.getpixel((0, 0))[3] != 0:
            fail("logo.png corner is not transparent; internal logo must "
                 "have no white box")
            logo = None
        else:
            note("logo.png: transparent internal logo present")
    else:
        print("- logo.png missing (adaptive foreground falls back to icon.png)")
    return icon, logo


def is_dark(px):
    return max(px[:3]) < 110


def write_icon_png(img, path, size):
    from PIL import Image
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(path, format="PNG")
    with Image.open(path) as got:
        ok = got.size == (size, size) and got.mode == "RGB" \
            and is_dark(got.convert("RGB").getpixel((0, 0)))
    return ok


# ------------------------------------------------------- Xcode (mac/iOS)

def runner_config_ids(pbx_text):
    """Build-configuration IDs belonging to non-test PBXNativeTargets."""
    ids = set()
    for m in re.finditer(
            r'/\* Build configuration list for PBXNativeTarget "([^"]+)" \*/'
            r'\s*=\s*\{\s*isa = XCConfigurationList;\s*buildConfigurations = '
            r'\((.*?)\);', pbx_text, re.S):
        target, body = m.group(1), m.group(2)
        if "Test" in target:
            continue
        ids.update(re.findall(r'([0-9A-Fa-f]{24}) /\*', body))
    return ids


def set_product_name(pbx_path, label):
    """Force PRODUCT_NAME = "AI Team" for the Runner target, any template."""
    if not os.path.exists(pbx_path):
        fail(f"{label}: project.pbxproj missing: {pbx_path}")
        return
    s = read(pbx_path)
    ids = runner_config_ids(s)
    replaced = 0
    if ids:
        def fix_block(m):
            nonlocal replaced
            head, settings, tail = m.group(1), m.group(2), m.group(3)
            if "PRODUCT_NAME" in settings:
                settings, n = re.subn(r'PRODUCT_NAME = [^;]*;',
                                      f'PRODUCT_NAME = "{NAME_EN}";', settings)
                replaced += n
            else:  # template omitted it: insert explicitly
                settings = settings.rstrip() + \
                    f'\n\t\t\t\tPRODUCT_NAME = "{NAME_EN}";\n\t\t\t'
                replaced += 1
            return head + settings + tail
        for cid in ids:
            s = re.sub(r'(' + cid + r' /\*[^*]*\*/ = \{\s*isa = '
                       r'XCBuildConfiguration;.*?buildSettings = \{)(.*?)'
                       r'(\n[ \t]*\};\s*name = )', fix_block, s, flags=re.S)
    else:
        # Unknown layout: replace every PRODUCT_NAME that is not a test one.
        def repl(m):
            nonlocal replaced
            if "Test" in m.group(0):
                return m.group(0)
            replaced += 1
            return f'PRODUCT_NAME = "{NAME_EN}";'
        s = re.sub(r'PRODUCT_NAME = [^;]*;', repl, s)
    # RunnerTests TEST_HOST must point at the renamed bundle/executable.
    s = re.sub(r'(TEST_HOST = "\$\(BUILT_PRODUCTS_DIR\)/)[^/"]*\.app'
               r'(/\$\(BUNDLE_EXECUTABLE_FOLDER_PATH\)/)[^"]*"',
               rf'\g<1>{NAME_EN}.app\g<2>{NAME_EN}"', s)
    # Runner target's productName (not the *Tests one).
    s = re.sub(r'(isa = PBXNativeTarget;.*?name = Runner;.*?productName = )[^;]*;',
               rf'\g<1>"{NAME_EN}";', s, flags=re.S)
    write(pbx_path, s)
    # Verify by re-reading: Runner configs say AI Team, nothing says the
    # template name as a product name anymore.
    after = read(pbx_path)
    bad = re.findall(r'PRODUCT_NAME = (?!"AI Team")[^;]*;', after)
    bad = [b for b in bad if "Test" not in b]
    # Test configs legitimately keep $(TARGET_NAME); only flag Runner ones.
    if ids:
        runner_bad = []
        for cid in ids:
            m = re.search(cid + r' /\*[^*]*\*/ = \{.*?buildSettings = '
                          r'\{(.*?)\n[ \t]*\};', after, re.S)
            if not m or f'PRODUCT_NAME = "{NAME_EN}";' not in m.group(1):
                runner_bad.append(cid)
        check(replaced > 0 and not runner_bad,
              f'{label}: PRODUCT_NAME = "{NAME_EN}" in {replaced} Runner '
              f'config(s) -> "{NAME_EN}.app"',
              f"{label}: PRODUCT_NAME not applied to Runner configs "
              f"(replaced={replaced}, bad={runner_bad})")
    else:
        check(replaced > 0 and not bad,
              f'{label}: PRODUCT_NAME = "{NAME_EN}" ({replaced} replacements)',
              f"{label}: PRODUCT_NAME leftovers: {bad}")
    if "PRODUCT_NAME = ai_team_app" in after:
        fail(f"{label}: 'PRODUCT_NAME = ai_team_app' still in pbxproj")


MAC_ICONS = [  # (filename, size_pt, scale)
    ("app_icon_16.png", 16, 1), ("app_icon_32.png", 16, 2),
    ("app_icon_32.png", 32, 1), ("app_icon_64.png", 32, 2),
    ("app_icon_128.png", 128, 1), ("app_icon_256.png", 128, 2),
    ("app_icon_256.png", 256, 1), ("app_icon_512.png", 256, 2),
    ("app_icon_512.png", 512, 1), ("app_icon_1024.png", 512, 2),
]
IOS_ICONS = [
    ("Icon-App-20x20@1x.png", 20, 1), ("Icon-App-20x20@2x.png", 20, 2),
    ("Icon-App-20x20@3x.png", 20, 3), ("Icon-App-29x29@1x.png", 29, 1),
    ("Icon-App-29x29@2x.png", 29, 2), ("Icon-App-29x29@3x.png", 29, 3),
    ("Icon-App-40x40@1x.png", 40, 1), ("Icon-App-40x40@2x.png", 40, 2),
    ("Icon-App-40x40@3x.png", 40, 3), ("Icon-App-60x60@2x.png", 60, 2),
    ("Icon-App-60x60@3x.png", 60, 3), ("Icon-App-76x76@1x.png", 76, 1),
    ("Icon-App-76x76@2x.png", 76, 2),
    ("Icon-App-83.5x83.5@2x.png", 83.5, 2),
    ("Icon-App-1024x1024@1x.png", 1024, 1),
]


def appiconset(folder, icon, label, standard, idiom):
    """Regenerate every AppIcon size from icon.png; create the set if absent."""
    if icon is None:
        fail(f"{label}: no icon source, AppIcon not generated")
        return
    os.makedirs(folder, exist_ok=True)
    contents_path = os.path.join(folder, "Contents.json")
    entries = None
    if os.path.exists(contents_path):
        try:
            entries = json.loads(read(contents_path)).get("images")
        except Exception:
            entries = None
    if not entries:
        entries = [{"size": f"{pt}x{pt}", "idiom": idiom,
                    "filename": fn, "scale": f"{sc}x"}
                   for fn, pt, sc in standard]
        write(contents_path, json.dumps(
            {"images": entries, "info": {"version": 1, "author": "xcode"}},
            indent=2))
        note(f"{label}: Contents.json created ({len(entries)} entries)")
    written, bad = {}, []
    for e in entries:
        try:
            pt = float(str(e["size"]).split("x")[0])
            scale = int(str(e.get("scale", "1x")).rstrip("x"))
        except Exception:
            bad.append(f"unparsable entry {e}")
            continue
        px = int(round(pt * scale))
        fn = e.get("filename") or f"app_icon_{px}.png"
        e["filename"] = fn
        if written.get(fn) == px:
            continue
        if write_icon_png(icon, os.path.join(folder, fn), px):
            written[fn] = px
        else:
            bad.append(f"{fn} ({px}px) failed verification")
    write(contents_path, json.dumps(
        {"images": entries, "info": {"version": 1, "author": "xcode"}},
        indent=2))
    check(not bad and len(written) >= 7,
          f"{label}: AppIcon {len(written)} files regenerated from icon.png "
          f"({sorted(written.values())}px, opaque, dark corners)",
          f"{label}: AppIcon problems: {bad or 'too few files'} "
          f"(written={written})")


def edit_plist(path, fn, label):
    if not os.path.exists(path):
        fail(f"{label}: missing {path}")
        return None
    with open(path, "rb") as f:
        data = plistlib.load(f)
    fn(data)
    with open(path, "wb") as f:
        plistlib.dump(data, f)
    with open(path, "rb") as f:
        return plistlib.load(f)


def write_name_strings(base, label):
    for loc, name in (("ar", NAME_AR), ("en", NAME_EN)):
        write(os.path.join(base, f"{loc}.lproj", "InfoPlist.strings"),
              f'CFBundleDisplayName = "{name}";\nCFBundleName = "{name}";\n')
    note(f"{label}: ar/en InfoPlist.strings ({NAME_EN} / {NAME_AR})")


def macos(icon, logo):
    base = os.path.join(FL, "macos", "Runner")
    if not os.path.isdir(base):
        return False
    # files.user-selected.read-write is REQUIRED for file_picker on the
    # sandboxed macOS app: without it picking a file to upload fails with
    # ENTITLEMENT_NOT_FOUND. Both Debug and Release profiles need it.
    mac_entitlements = (
        "com.apple.security.network.client",
        "com.apple.security.device.audio-input",
        "com.apple.security.files.user-selected.read-write",
    )

    def set_entitlements(d):
        for key in mac_entitlements:
            d[key] = True

    for name in ("DebugProfile.entitlements", "Release.entitlements"):
        got = edit_plist(os.path.join(base, name), set_entitlements,
                         f"macOS {name}")
        check(got is not None
              and all(got.get(k) is True for k in mac_entitlements),
              f"macOS {name}: network.client + audio-input + "
              "files.user-selected.read-write entitlements",
              f"macOS {name}: entitlements not applied "
              "(file upload would fail ENTITLEMENT_NOT_FOUND)")
    def names(d):
        d["CFBundleDisplayName"] = NAME_EN
        d["CFBundleName"] = NAME_EN
        d["NSMicrophoneUsageDescription"] = MIC_DESC
        d["NSSpeechRecognitionUsageDescription"] = SPEECH_DESC
        d["NSPhotoLibraryUsageDescription"] = PHOTO_DESC
    got = edit_plist(os.path.join(base, "Info.plist"), names, "macOS Info.plist")
    check(got is not None and got.get("CFBundleName") == NAME_EN
          and got.get("CFBundleDisplayName") == NAME_EN
          and "NSMicrophoneUsageDescription" in got
          and "NSSpeechRecognitionUsageDescription" in got
          and "NSPhotoLibraryUsageDescription" in got,
          "macOS Info.plist: CFBundleName/DisplayName=AI Team + mic/speech/photo",
          "macOS Info.plist: name/mic/speech/photo keys not applied")
    write_name_strings(base, "macOS")
    set_product_name(os.path.join(FL, "macos", "Runner.xcodeproj",
                                  "project.pbxproj"), "macOS")
    appiconset(os.path.join(base, "Assets.xcassets", "AppIcon.appiconset"),
               icon, "macOS", MAC_ICONS, "mac")
    return True


def ios(icon, logo):
    base = os.path.join(FL, "ios", "Runner")
    if not os.path.isdir(base):
        return False
    def fix(d):
        d["CFBundleDisplayName"] = NAME_EN
        d["CFBundleName"] = NAME_EN
        d["NSMicrophoneUsageDescription"] = MIC_DESC
        d["NSSpeechRecognitionUsageDescription"] = SPEECH_DESC
        d["NSPhotoLibraryUsageDescription"] = PHOTO_DESC
        d["NSLocalNetworkUsageDescription"] = (
            "AI Team connects to your team server on the local network. "
            "يتصل فريق AI بسيرفر فريقك على الشبكة المحلية.")
        ats = d.get("NSAppTransportSecurity", {})
        ats["NSAllowsLocalNetworking"] = True
        exc = ats.get("NSExceptionDomains", {})
        for host in ("localhost", "127.0.0.1"):
            exc[host] = {"NSExceptionAllowsInsecureHTTPLoads": True,
                         "NSIncludesSubdomains": True}
        ats["NSExceptionDomains"] = exc
        d["NSAppTransportSecurity"] = ats
    got = edit_plist(os.path.join(base, "Info.plist"), fix, "iOS Info.plist")
    ats = (got or {}).get("NSAppTransportSecurity", {})
    check(got is not None and got.get("CFBundleName") == NAME_EN
          and got.get("CFBundleDisplayName") == NAME_EN
          and "NSMicrophoneUsageDescription" in got
          and "NSSpeechRecognitionUsageDescription" in got
          and "NSPhotoLibraryUsageDescription" in got
          and ats.get("NSAllowsLocalNetworking") is True
          and "localhost" in ats.get("NSExceptionDomains", {}),
          "iOS Info.plist: name + mic/speech/photo/local-network + ATS local",
          "iOS Info.plist: keys not applied")
    write_name_strings(base, "iOS")
    set_product_name(os.path.join(FL, "ios", "Runner.xcodeproj",
                                  "project.pbxproj"), "iOS")
    appiconset(os.path.join(base, "Assets.xcassets", "AppIcon.appiconset"),
               icon, "iOS", IOS_ICONS, "iphone")
    return True


# ---------------------------------------------------------------- Android

def android(icon, logo):
    main = os.path.join(FL, "android", "app", "src", "main")
    manifest = os.path.join(main, "AndroidManifest.xml")
    if not os.path.exists(manifest):
        return False
    s = read(manifest)
    perms = ("android.permission.INTERNET",
             "android.permission.ACCESS_NETWORK_STATE",
             "android.permission.RECORD_AUDIO")
    for perm in perms:
        if perm not in s:
            s = s.replace("<application",
                          f'    <uses-permission android:name="{perm}"/>\n'
                          f'    <application', 1)
    if "android.speech.RecognitionService" not in s:
        s = s.replace("<application",
                      '    <queries>\n'
                      '        <intent>\n'
                      '            <action android:name='
                      '"android.speech.RecognitionService"/>\n'
                      '        </intent>\n'
                      '    </queries>\n'
                      '    <application', 1)
    if "usesCleartextTraffic" not in s:
        s = s.replace("<application",
                      '<application android:usesCleartextTraffic="true"', 1)
    s, n = re.subn(r'android:label="[^"]*"', 'android:label="@string/app_name"',
                   s, count=1)
    write(manifest, s)
    after = read(manifest)
    check(all(p in after for p in perms)
          and "android.speech.RecognitionService" in after
          and 'android:label="@string/app_name"' in after
          and 'usesCleartextTraffic="true"' in after,
          "Android manifest: INTERNET/NETWORK_STATE/RECORD_AUDIO + speech "
          "<queries> + cleartext + label @string/app_name",
          "Android manifest: permissions/queries/label not all applied")
    # SAF system picker: broad storage permissions must NOT creep in.
    check("READ_EXTERNAL_STORAGE" not in after
          and "MANAGE_EXTERNAL_STORAGE" not in after,
          "Android: file picking via SAF, no broad storage permission",
          "Android: broad storage permission present (not needed for SAF)")
    write(os.path.join(main, "res", "values", "strings.xml"),
          '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
          f'    <string name="app_name">{NAME_EN}</string>\n</resources>\n')
    write(os.path.join(main, "res", "values-ar", "strings.xml"),
          '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
          f'    <string name="app_name">{NAME_AR}</string>\n</resources>\n')
    note(f"Android app_name: {NAME_EN} / {NAME_AR} (values-ar)")

    if icon is None:
        fail("Android: no icon source, launcher icons not generated")
        return True
    from PIL import Image
    sizes = {"mipmap-mdpi": 48, "mipmap-hdpi": 72, "mipmap-xhdpi": 96,
             "mipmap-xxhdpi": 144, "mipmap-xxxhdpi": 192}
    bad = [f for f, px in sizes.items()
           if not write_icon_png(icon, os.path.join(
               main, "res", f, "ic_launcher.png"), px)]
    check(not bad, "Android: legacy ic_launcher.png in all 5 densities",
          f"Android: legacy icons failed in {bad}")

    # Adaptive icon (API 26+): transparent logo foreground (falls back to the
    # opaque icon) on the icon's own dark background, so masks crop cleanly
    # with no white/cream box. Create it even if the template omitted it.
    fg_src = logo if logo is not None else icon.convert("RGBA")
    fg_sizes = {"mipmap-mdpi": 108, "mipmap-hdpi": 162,
                "mipmap-xhdpi": 216, "mipmap-xxhdpi": 324,
                "mipmap-xxxhdpi": 432}
    for folder, size in fg_sizes.items():
        inner = int(size * 0.92)
        canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        fg = fg_src.resize((inner, inner), Image.LANCZOS)
        canvas.paste(fg, ((size - inner) // 2, (size - inner) // 2), fg)
        p = os.path.join(main, "res", folder, "ic_launcher_foreground.png")
        os.makedirs(os.path.dirname(p), exist_ok=True)
        canvas.save(p)
    write(os.path.join(main, "res", "values", "ic_launcher_background.xml"),
          '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
          f'    <color name="ic_launcher_background">{ICON_BG_HEX}</color>\n'
          '</resources>\n')
    adaptive_xml = ('<?xml version="1.0" encoding="utf-8"?>\n'
                    '<adaptive-icon '
                    'xmlns:android="http://schemas.android.com/apk/res/android">\n'
                    '    <background android:drawable='
                    '"@color/ic_launcher_background"/>\n'
                    '    <foreground android:drawable='
                    '"@mipmap/ic_launcher_foreground"/>\n'
                    '</adaptive-icon>\n')
    write(os.path.join(main, "res", "mipmap-anydpi-v26", "ic_launcher.xml"),
          adaptive_xml)
    # If the manifest asks for a round icon, give it the same adaptive icon.
    if "ic_launcher_round" in after:
        write(os.path.join(main, "res", "mipmap-anydpi-v26",
                           "ic_launcher_round.xml"), adaptive_xml)
        for folder, px in sizes.items():
            write_icon_png(icon, os.path.join(main, "res", folder,
                                              "ic_launcher_round.png"), px)
    fg_ok = all(os.path.exists(os.path.join(main, "res", f,
                                            "ic_launcher_foreground.png"))
                for f in fg_sizes)
    check(fg_ok and os.path.exists(os.path.join(
        main, "res", "mipmap-anydpi-v26", "ic_launcher.xml")),
        f"Android: adaptive icon (dark {ICON_BG_HEX} bg + "
        f"{'transparent logo' if logo is not None else 'icon'} foreground, "
        "5 densities)",
        "Android: adaptive icon files missing")
    return True


# ---------------------------------------------------------------- Windows

def windows(icon, logo):
    base = os.path.join(FL, "windows")
    if not os.path.isdir(base):
        return False
    cpp = os.path.join(base, "runner", "main.cpp")
    if os.path.exists(cpp):
        s = read(cpp)
        s = s.replace('L"ai_team_app"', f'L"{NAME_EN}"')
        s, _ = re.subn(r'(\.Create\(L")[^"]*"', rf'\g<1>{NAME_EN}"', s, count=1)
        write(cpp, s)
        check(f'L"{NAME_EN}"' in read(cpp) and 'L"ai_team_app"' not in read(cpp),
              "Windows window title: AI Team",
              "Windows main.cpp: window title not applied")
    else:
        fail(f"Windows: main.cpp missing: {cpp}")
    rc = os.path.join(base, "runner", "Runner.rc")
    if os.path.exists(rc):
        s = read(rc)
        for key, val in (("FileDescription", NAME_EN),
                         ("ProductName", NAME_EN),
                         ("InternalName", NAME_EN),
                         ("OriginalFilename", "AI_Team.exe")):
            s = re.sub(r'(VALUE "' + key + r'", ")[^"]*"',
                       rf'\g<1>{val}"', s)
        write(rc, s)
        after = read(rc)
        check(all(f'VALUE "{k}", "{v}"' in after for k, v in
                  (("FileDescription", NAME_EN), ("ProductName", NAME_EN),
                   ("InternalName", NAME_EN),
                   ("OriginalFilename", "AI_Team.exe"))),
              "Windows Runner.rc: FileDescription/ProductName/InternalName="
              "AI Team, OriginalFilename=AI_Team.exe",
              "Windows Runner.rc: version names not applied")
    else:
        fail(f"Windows: Runner.rc missing: {rc}")
    cmake = os.path.join(base, "CMakeLists.txt")
    if os.path.exists(cmake):
        s = read(cmake)
        s, n = re.subn(r'set\(BINARY_NAME\s+"[^"]*"\)',
                       'set(BINARY_NAME "AI_Team")', s)
        if n == 0:
            s = 'set(BINARY_NAME "AI_Team")\n' + s
        write(cmake, s)
        check('set(BINARY_NAME "AI_Team")' in read(cmake),
              "Windows BINARY_NAME = AI_Team (AI_Team.exe, no space)",
              "Windows CMakeLists.txt: BINARY_NAME not applied")
    else:
        fail(f"Windows: CMakeLists.txt missing: {cmake}")
    ico = os.path.join(base, "runner", "resources", "app_icon.ico")
    if icon is None:
        fail("Windows: no icon source, app_icon.ico not generated")
    else:
        os.makedirs(os.path.dirname(ico), exist_ok=True)
        icon.save(ico, format="ICO",
                  sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64),
                         (128, 128), (256, 256)])
        with open(ico, "rb") as f:
            head = f.read(6)
        count = struct.unpack("<H", head[4:6])[0] if len(head) == 6 else 0
        check(head[:4] == b"\x00\x00\x01\x00" and count >= 5,
              f"Windows app_icon.ico regenerated ({count} sizes, 16-256px)",
              "Windows app_icon.ico invalid after generation")
    return True


if __name__ == "__main__":
    icon, logo = load_images()
    present = [name for name, fn in (("macOS", macos), ("iOS", ios),
                                     ("Android", android),
                                     ("Windows", windows))
               if fn(icon, logo)]
    print(f"\nPlatforms present: {present or 'none'}; "
          f"{len(done)} checks passed, {len(errors)} failed.")
    if not present:
        sys.exit("ERROR: no platform folders found - run after flutter create.")
    if errors:
        print("ERROR: platform fixes incomplete:")
        for e in errors:
            print(" -", e)
        sys.exit(1)
    print("All platform fixes applied and verified.")
