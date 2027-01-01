#!/usr/bin/env python3
"""Apply platform fixes after `flutter create` in CI (platform folders are generated there).

Fixes, per platform:
- macOS: com.apple.security.network.client entitlement (DebugProfile + Release)
  -> fixes "SocketConnection failed, Operation not permitted (errno=1)" in the sandbox.
  Display name "AI Team" (+ Arabic InfoPlist.strings), PRODUCT_NAME, app icon.
- iOS: CFBundleDisplayName "AI Team", ATS allows local networking / localhost http,
  local-network usage description, app icon (no alpha).
- Android: INTERNET + ACCESS_NETWORK_STATE permissions, usesCleartextTraffic=true
  (local http server), label "AI Team" / Arabic "فريق AI" via strings, launcher icons.
- Windows: window title + version-resource names "AI Team", app_icon.ico.
Idempotent: safe to run more than once. Requires Pillow for icons (pip install pillow).
"""
import os
import plistlib
import re
import sys

# Windows CI consoles default to cp1252, which cannot encode the checkmark
# or Arabic text printed below. Force UTF-8 (never crash on a print).
for _stream in (sys.stdout, sys.stderr):
    try:
        _stream.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FL = os.path.join(ROOT, "flutter")
NAME_EN = "AI Team"
NAME_AR = "فريق AI"
done = []


def note(msg):
    done.append(msg)
    print("[OK]", msg)


def read(p):
    with open(p, encoding="utf-8", errors="ignore") as f:
        return f.read()


def write(p, s):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f:
        f.write(s)


def edit_plist(path, fn, label):
    if not os.path.exists(path):
        print("- skip (missing):", path)
        return
    with open(path, "rb") as f:
        data = plistlib.load(f)
    fn(data)
    with open(path, "wb") as f:
        plistlib.dump(data, f)
    note(label)


def icon_image():
    try:
        from PIL import Image
    except ImportError:
        print("! Pillow missing, icons skipped (pip install pillow)")
        return None
    src = os.path.join(FL, "assets", "icon.png")
    if not os.path.exists(src):
        print("! icon source missing:", src)
        return None
    return Image.open(src).convert("RGB")


def replace_icons_in(folder, img, label):
    if img is None or not os.path.isdir(folder):
        return
    from PIL import Image
    n = 0
    for fn in sorted(os.listdir(folder)):
        if fn.lower().endswith(".png"):
            p = os.path.join(folder, fn)
            with Image.open(p) as old:
                size = old.size
            img.resize(size, Image.LANCZOS).save(p)
            n += 1
    if n:
        note(f"{label}: {n} icon files replaced")


def macos(img):
    base = os.path.join(FL, "macos", "Runner")
    if not os.path.isdir(base):
        return
    for name in ("DebugProfile.entitlements", "Release.entitlements"):
        edit_plist(
            os.path.join(base, name),
            lambda d: d.__setitem__("com.apple.security.network.client", True),
            f"macOS {name}: network.client entitlement",
        )
    def names(d):
        d["CFBundleDisplayName"] = NAME_EN
        d["CFBundleName"] = NAME_EN
    edit_plist(os.path.join(base, "Info.plist"), names, "macOS Info.plist display name")
    write(os.path.join(base, "ar.lproj", "InfoPlist.strings"),
          f'CFBundleDisplayName = "{NAME_AR}";\nCFBundleName = "{NAME_AR}";\n')
    write(os.path.join(base, "en.lproj", "InfoPlist.strings"),
          f'CFBundleDisplayName = "{NAME_EN}";\nCFBundleName = "{NAME_EN}";\n')
    note("macOS ar/en InfoPlist.strings (Arabic name where supported)")
    pbx = os.path.join(FL, "macos", "Runner.xcodeproj", "project.pbxproj")
    if os.path.exists(pbx):
        s = read(pbx)
        s2 = s.replace("PRODUCT_NAME = ai_team_app;", f'PRODUCT_NAME = "{NAME_EN}";')
        if s2 != s:
            write(pbx, s2)
            note("macOS PRODUCT_NAME = AI Team (AI Team.app)")
    replace_icons_in(os.path.join(base, "Assets.xcassets", "AppIcon.appiconset"), img, "macOS")


def ios(img):
    base = os.path.join(FL, "ios", "Runner")
    if not os.path.isdir(base):
        return
    def fix(d):
        d["CFBundleDisplayName"] = NAME_EN
        d["CFBundleName"] = NAME_EN
        ats = d.get("NSAppTransportSecurity", {})
        ats["NSAllowsLocalNetworking"] = True
        exc = ats.get("NSExceptionDomains", {})
        for host in ("localhost", "127.0.0.1"):
            exc[host] = {
                "NSExceptionAllowsInsecureHTTPLoads": True,
                "NSIncludesSubdomains": True,
            }
        ats["NSExceptionDomains"] = exc
        d["NSAppTransportSecurity"] = ats
        d["NSLocalNetworkUsageDescription"] = (
            "AI Team connects to your team server on the local network. "
            "يتصل فريق AI بسيرفر فريقك على الشبكة المحلية."
        )
    edit_plist(os.path.join(base, "Info.plist"), fix,
               "iOS Info.plist: display name + ATS local networking")
    write(os.path.join(base, "ar.lproj", "InfoPlist.strings"),
          f'CFBundleDisplayName = "{NAME_AR}";\nCFBundleName = "{NAME_AR}";\n')
    write(os.path.join(base, "en.lproj", "InfoPlist.strings"),
          f'CFBundleDisplayName = "{NAME_EN}";\nCFBundleName = "{NAME_EN}";\n')
    note("iOS ar/en InfoPlist.strings (Arabic name where supported)")
    replace_icons_in(os.path.join(base, "Assets.xcassets", "AppIcon.appiconset"), img, "iOS")


def android(img):
    main = os.path.join(FL, "android", "app", "src", "main")
    manifest = os.path.join(main, "AndroidManifest.xml")
    if not os.path.exists(manifest):
        return
    s = read(manifest)
    for perm in ("android.permission.INTERNET",
                 "android.permission.ACCESS_NETWORK_STATE"):
        if perm not in s:
            s = s.replace("<application",
                          f'    <uses-permission android:name="{perm}"/>\n    <application', 1)
    if "usesCleartextTraffic" not in s:
        s = s.replace("<application", '<application android:usesCleartextTraffic="true"', 1)
    s = re.sub(r'android:label="[^"]*"', 'android:label="@string/app_name"', s, count=1)
    write(manifest, s)
    note("Android manifest: INTERNET, cleartext http, label @string/app_name")
    write(os.path.join(main, "res", "values", "strings.xml"),
          '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
          f'    <string name="app_name">{NAME_EN}</string>\n</resources>\n')
    write(os.path.join(main, "res", "values-ar", "strings.xml"),
          '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
          f'    <string name="app_name">{NAME_AR}</string>\n</resources>\n')
    note("Android app_name: AI Team / Arabic name (values-ar)")
    sizes = {"mipmap-mdpi": 48, "mipmap-hdpi": 72, "mipmap-xhdpi": 96,
             "mipmap-xxhdpi": 144, "mipmap-xxxhdpi": 192}
    if img is not None:
        from PIL import Image
        n = 0
        for folder, size in sizes.items():
            p = os.path.join(main, "res", folder, "ic_launcher.png")
            if os.path.exists(p):
                img.resize((size, size), Image.LANCZOS).save(p)
                n += 1
        if n:
            note(f"Android: {n} launcher icons replaced")
        # Adaptive icon (API 26+): if the template generated one, the plain
        # mipmap PNGs are ignored, so point it at a padded foreground on the
        # same cream background as icon.png.
        adaptive = os.path.join(main, "res", "mipmap-anydpi-v26",
                                "ic_launcher.xml")
        if os.path.exists(adaptive):
            fg_sizes = {"mipmap-mdpi": 108, "mipmap-hdpi": 162,
                        "mipmap-xhdpi": 216, "mipmap-xxhdpi": 324,
                        "mipmap-xxxhdpi": 432}
            for folder, size in fg_sizes.items():
                inner = int(size * 0.72)
                canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
                canvas.paste(img.resize((inner, inner), Image.LANCZOS),
                             ((size - inner) // 2, (size - inner) // 2))
                p = os.path.join(main, "res", folder,
                                 "ic_launcher_foreground.png")
                os.makedirs(os.path.dirname(p), exist_ok=True)
                canvas.save(p)
            write(os.path.join(main, "res", "values",
                               "ic_launcher_background.xml"),
                  '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
                  '    <color name="ic_launcher_background">#FFF6EA</color>\n'
                  '</resources>\n')
            write(adaptive,
                  '<?xml version="1.0" encoding="utf-8"?>\n'
                  '<adaptive-icon '
                  'xmlns:android="http://schemas.android.com/apk/res/android">\n'
                  '    <background android:drawable='
                  '"@color/ic_launcher_background"/>\n'
                  '    <foreground android:drawable='
                  '"@mipmap/ic_launcher_foreground"/>\n'
                  '</adaptive-icon>\n')
            note("Android: adaptive icon (cream bg + padded foreground)")


def windows(img):
    base = os.path.join(FL, "windows")
    if not os.path.isdir(base):
        return
    cpp = os.path.join(base, "runner", "main.cpp")
    if os.path.exists(cpp):
        s = read(cpp)
        s2 = s.replace('L"ai_team_app"', f'L"{NAME_EN}"')
        if s2 != s:
            write(cpp, s2)
            note("Windows window title: AI Team")
    rc = os.path.join(base, "runner", "Runner.rc")
    if os.path.exists(rc):
        s = read(rc)
        s = re.sub(r'(VALUE "FileDescription", ")[^"]*"', rf'\g<1>{NAME_EN}"', s)
        s = re.sub(r'(VALUE "ProductName", ")[^"]*"', rf'\g<1>{NAME_EN}"', s)
        s = re.sub(r'(VALUE "InternalName", ")[^"]*"', rf'\g<1>{NAME_EN}"', s)
        write(rc, s)
        note("Windows Runner.rc: FileDescription/ProductName = AI Team")
    cmake = os.path.join(base, "CMakeLists.txt")
    if os.path.exists(cmake):
        s = read(cmake)
        # No space in the exe name: Flutter's Windows target lookup fails with
        # 'Target file "build\windows\x64\runner\Release\AI Team.exe" not found'
        # when BINARY_NAME contains a space. Title/ProductName stay "AI Team".
        s2 = s.replace("set(BINARY_NAME \"ai_team_app\")",
                       'set(BINARY_NAME "AI_Team")')
        s2 = s2.replace('set(BINARY_NAME "AI Team")',
                        'set(BINARY_NAME "AI_Team")')
        if s2 != s:
            write(cmake, s2)
            note("Windows BINARY_NAME = AI_Team (AI_Team.exe, no space)")
    ico = os.path.join(base, "runner", "resources", "app_icon.ico")
    if img is not None and os.path.exists(ico):
        img.save(ico, format="ICO",
                 sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64),
                        (128, 128), (256, 256)])
        note("Windows app_icon.ico replaced")


if __name__ == "__main__":
    img = icon_image()
    macos(img)
    ios(img)
    android(img)
    windows(img)
    print(f"\n{len(done)} platform fixes applied.")
    if not done:
        sys.exit("No platform folders found - run after flutter create.")
