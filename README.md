# تطبيق فريق الـAI الموحّد — v1

تطبيق واحد يجمع كل الـAI في شات واحد: جروبات وفردي، منشن، قوالب مين يرد،
Schedule، Approvals، Secure Key Vault، وظهور ومشاركة لكل AI.

## التشغيل (خطوة واحدة)

```bash
node server.js
```

افتح http://localhost:8790 — قاعدة البيانات بتتسطب تلقائيًا أول تشغيل
(`data/app.db`) من غير أي إعداد يدوي، ومفيش أي مكتبات خارجية تتثبت.
لتغيير البورت: `PORT=9000 node server.js`

## اللي شغال في v1

- **حسابات** تسجيل/دخول، وجلسات.
- **مزامنة لحظية WebSocket**: رسالة من جهاز تظهر فورًا على الباقي،
  وحالة كل AI (متصل/مشغول) وtyping.
- **موصلات AI**:
  - API Providers: OpenAI / Claude / Gemini بمفتاحك من الخزنة، رد streaming.
  - Agent Bridge: للـagents أصحاب الحسابات (Muse / Instinct...) —
    كود ربط + رسالة توصيل واحدة، `GET /api/bridge/poll` و`POST /api/bridge/reply`
    بهيدر `X-Agent-Code`، وwake-up webhook اختياري.
  - أكتر من نسخة من نفس النموذج بأسماء وأدوار مختلفة.
- **قوالب الرد**: قائد يوزع / منشن بس / منفذ ومراجع / الكل يرد.
- **ظهور ومشاركة لكل AI**: خاص / مشترك مع أشخاص بصلاحية (يشوف/يكلم/يكلّف) / للفريق.
- **Secure Key Vault**: أسرار مشفرة AES-256-GCM، القيمة مخفية بعد الحفظ،
  كل سر محدد مين من الـAI يستخدمه، وسجل استخدام من غير كشف القيمة.
- **Schedule** مهام مجدولة مرة أو متكررة، **Approvals** قبل نشر/حذف/دفع،
  ملفات لحد 100MB، بحث، سجل نشاط، تصدير JSON.

## البنية

```
server.js        Backend كامل (Node، صفر مكتبات)
public/          واجهة الويب (عربي RTL)
data/            قاعدة البيانات والملفات ومفتاح الخزنة (تتولد تلقائيًا)
flutter/         هيكل تطبيق Flutter للمنصات (Windows/Mac/Android/iOS)
tests/test.js    اختبارات آلية: node tests/test.js
```

طبقة البيانات SQLite مدمجة للبداية، والجداول مصممة تتنقل لـPostgreSQL
عند النشر الكبير من غير تغيير في الواجهات.

## اللي لسه

- تطبيق Flutter نفسه: الهيكل جاهز في `flutter/` والـAPI ثابت، لكن بناء
  نسخ Windows/Mac/Mobile محتاج Flutter SDK على جهاز التطوير.
- Push Notifications للموبايل، وDesktop Companion للـwake-up المحلي.

## v1.1 (1 Jan 2027)
- Fixed macOS sandbox network error (`Operation not permitted`, errno=1): CI now applies
  `tools/apply_platform_fixes.py` after `flutter create` — macOS network.client entitlement,
  Android INTERNET + cleartext, iOS ATS local networking, Windows title.
- App name: **AI Team** / **فريق AI** (Arabic where the platform supports it) + orange/black icon on all platforms.
- Arabic/English toggle in the Flutter app (login, app bar, settings; saved, RTL/LTR)
  and in the web UI (login + sidebar; saved in localStorage).

## v3 / 1.2.0 (1 Jan 2027)
- Conversation members: invite by email or rotating invite code, join by code,
  separate accounts see shared conversations with unread counts.
- In-app notifications, conversation knowledge notes (fed to API providers),
  tasks board with atomic claim, file list/download, stop button.
- Templates: sequential and debate added; executor/reviewer now hands the
  executor's actual output to the reviewer.
- Security: vault-log/bridge/file/schedule authorization fixes, no secret_id or
  wake_url leaked to shared users, auth rate limit, 30-day sessions, logout,
  change password, security headers, wake_url SSRF guard, stale presence.
- Web + Flutter: notifications, tasks, members/invite, notes, files, stop,
  unread badges, Arabic/English throughout. Tests: 81 passed.
