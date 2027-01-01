# بناء فريق الـAI على macOS وWindows وAndroid وiOS

التطبيق كود Flutter واحد في مجلد `flutter/`، والـbackend في جذر المشروع.
أي تحديث في الكود يتعمل مرة واحدة ويتبني للمنصات الأربع.

## 0) شغّل السيرفر الأول

```bash
cd ai-team-app
node server.js
```

هيفتح على `http://localhost:8790` وقاعدة البيانات بتتسطب تلقائيًا.
سيبه شغال وافتح Terminal تاني لخطوات البناء.

## 1) تثبيت Flutter على MacBook Air M4 (من غير Homebrew)

1. نزّل Flutter SDK لمعالجات Apple Silicon من:
   https://docs.flutter.dev/get-started/install/macos
   (اختار نسخة **arm64**).
2. فك الضغط في مجلدك الرئيسي، مثلًا `~/development/flutter`.
3. ضيفه للـPATH: افتح Terminal واكتب:
   ```bash
   echo 'export PATH="$HOME/development/flutter/bin:$PATH"' >> ~/.zshrc
   source ~/.zshrc
   ```
4. اتأكد:
   ```bash
   flutter --version
   flutter doctor
   ```
   `flutter doctor` هيقولك إيه الناقص لكل منصة. للـmacOS وiOS محتاج
   **Xcode** من App Store (مجاني)، وبعد تثبيته:
   ```bash
   sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
   sudo xcodebuild -runFirstLaunch
   ```
   وللـAndroid محتاج **Android Studio** من https://developer.android.com/studio
   وبعده وافق على التراخيص:
   ```bash
   flutter doctor --android-licenses
   ```

## 2) توليد ملفات المنصات الأربع (مرة واحدة)

```bash
cd ai-team-app/flutter
cp lib/main.dart main.dart.bak
flutter create --platforms=macos,windows,android,ios --project-name ai_team_app .
cp main.dart.bak lib/main.dart
flutter pub get
```

الأمر بيولّد مجلدات `macos/` و`windows/` و`android/` و`ios/`،
وخطوة النسخ بتحافظ على كود التطبيق بتاعنا.

## 3) تشغيل وبناء macOS

```bash
flutter run -d macos
```

ولنسخة نهائية:

```bash
flutter build macos --release
```

الناتج في `build/macos/Build/Products/Release/`.
على نفس الجهاز عنوان السيرفر في التطبيق: `http://localhost:8790`.

## 4) بناء Android APK

وصّل موبايلك USB وفعّل USB debugging، أو شغّل محاكي من Android Studio:

```bash
flutter devices
flutter run -d <اسم-الجهاز>
```

ولملف APK يتركب على أي موبايل:

```bash
flutter build apk --release
```

الناتج: `build/app/outputs/flutter-apk/app-release.apk`.
على الموبايل عنوان السيرفر مش localhost: حط IP الكمبيوتر على نفس
الشبكة، مثلًا `http://192.168.1.10:8790` (هتلاقي الـIP في
System Settings ← Wi-Fi ← Details). محاكي أندرويد بيستخدم
`http://10.0.2.2:8790`.

ملحوظة: أندرويد بيمنع HTTP العادي افتراضيًا في نسخ release.
للتجربة على شبكتك المحلية ضيف في
`android/app/src/main/AndroidManifest.xml` جوه وسم `<application>`:
`android:usesCleartextTraffic="true"`، وللنشر الحقيقي استخدم HTTPS.

## 5) بناء iOS (محتاج Xcode وحساب Apple)

```bash
open ios/Runner.xcworkspace
```

في Xcode: اختار مشروع Runner ← Signing & Capabilities ←
اختار فريقك (Apple ID بتاعك) وغيّر Bundle Identifier لاسم فريد
مثلًا `com.egtrending.aiteam`. بعدين:

```bash
flutter run -d <اسم-الآيفون-أو-المحاكي>
```

- على المحاكي بيشتغل من غير حساب مدفوع، وعنوان السيرفر
  `http://localhost:8790` بيشتغل.
- على آيفون حقيقي: حساب Apple مجاني بيكفي للتجربة على جهازك
  (التطبيق بيقف بعد 7 أيام وتركبه تاني)، والنشر على App Store
  محتاج حساب Apple Developer مدفوع.
- نسخة نهائية: `flutter build ios --release` (من غير توقيع للنشر
  هتحتاج خطوات Archive من Xcode).

## 6) بناء Windows

Flutter ما بيبنيش Windows من على Mac. عندك طريقتين:

**أ) جهاز Windows:** ثبّت Flutter وVisual Studio (عبء
"Desktop development with C++")، وبعدين نفس خطوة 2 ثم:

```powershell
flutter build windows --release
```

الناتج في `build\windows\x64\runner\Release\`.

**ب) GitHub Actions (من غير جهاز Windows):** ملف جاهز في
`.github/workflows/build-windows.yml` بيبني Windows وAndroid
تلقائيًا. ارفع المشروع على GitHub، وروح تبويب **Actions** ←
**Build Windows and Android** ← **Run workflow**، وبعد ما يخلص
نزّل النواتج من قسم **Artifacts** في نفس الصفحة.

## عنوان السيرفر لكل منصة

| المنصة | العنوان |
|---|---|
| macOS / Windows على نفس جهاز السيرفر | `http://localhost:8790` |
| Android / iOS على نفس الشبكة | `http://<IP-الكمبيوتر>:8790` |
| محاكي Android | `http://10.0.2.2:8790` |
| محاكي iOS | `http://localhost:8790` |
| سيرفر منشور على الإنترنت | `https://دومينك` |

العنوان بيتغير من شاشة الدخول أو الإعدادات جوه التطبيق وبيتحفظ.
