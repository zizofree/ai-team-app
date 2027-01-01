# فريق الـAI — Flutter (macOS / Windows / Android / iOS)

كود التطبيق كامل في `lib/main.dart`: دخول/تسجيل، شاتات وجروبات ومنشن،
قائمة الـAI وحالتهم، ظهور ومشاركة لكل AI، Secure Key Vault، Schedule،
Approvals، بحث، إعدادات عنوان السيرفر، عربي RTL، REST + WebSocket.

ملفات المنصات (android/ios/macos/windows) بيولّدها Flutter SDK بأمر واحد
(مش مكتوبة يدويًا عشان ما تبوظش مع إصدارات SDK):

```bash
cd flutter
cp lib/main.dart main.dart.bak
flutter create --platforms=macos,windows,android,ios --project-name ai_team_app .
cp main.dart.bak lib/main.dart
flutter pub get
```

الخطوات الكاملة في `../BUILD-AR.md`.
