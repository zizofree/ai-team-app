# تطبيق فريق الـAI الموحّد — v4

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

## v4 / 1.3.0 (1 Jan 2027) — ربط أسهل زي Pachat
- **كتالوج خدمات كبير** `GET /api/catalog` (134 خدمة، المشهورين أولًا): Muse, Claude,
  ChatGPT/OpenAI, Codex, Gemini, Grok/xAI, Kimi, Qwen, Cursor, Copilot, Manus,
  Instinct, OpenClaw + مزوّدين أقل شهرة (DeepSeek, Mistral, Cohere, Perplexity,
  OpenRouter, Groq, GLM, MiniMax, Together, Fireworks, Hugging Face, Cerebras,
  SiliconFlow, NVIDIA NIM, GitHub Models, موديلات محلية Ollama/LM Studio...) +
  agents (Devin, Cline, Roo Code, Windsurf, Trae, Kiro, Genspark, Comet...) +
  أتمتة (n8n, Make, Zapier Agents, Dify, Flowise...). كل خدمة: `method`
  (api/bridge/both/demo), provider, default_model, base_url, key_hint, hints عربي/إنجليزي.
  اللي رابطه بيختلف حسب الحساب أو مش متأكدين منه base_url فاضي والـhint بيطلب
  الرابط من المزود أو Custom API — مفيش روابط مخترعة. بحث `?q=` وفلاتر
  `?popular=1&category=&method=`.
- **إضافة AI بخطوة واحدة**: اختر خدمة من شبكة كروت (بحث فوري + فلاتر
  مشهورين/الكل/API/ربط/مفضلة/أخيرًا)، بعدين يا تلصق مفتاح API واحد
  (بيتحفظ مشفر في الخزنة تلقائيًا، من غير ما تروح الخزنة الأول) يا تضغط إنشاء
  وتاخد **رسالة ربط واحدة** تنسخها وتلصقها عند الـagent. المتقدم
  (دور/موديل/ظهور/base_url/سر موجود/wake_url) ورا تفاصيل مطوية.
  ChatGPT بالمفتاح، والـbridge بتاعه Codex (موضّح في الـhint).
- **حالة اتصال واضحة** لكل AI: متصل / مستني الربط / محتاج مفتاح / جاهز
  (`connection_state`)، وزر **اختبار الاتصال** وزر **إعادة رسالة الربط**
  (`POST /api/agents/:id/test` و`/connect-message`، للمالك بس).
- `POST /api/agents` يقبل `service, api_key, base_url` (migration آمنة لقواعد
  قديمة) ويرجع `service/base_url` من غير ما يرجع المفتاح أبدًا، وردود الـAPI
  بتستخدم base_url لو موجود.
- **تصميم فاتح دافي** (كريمي/أبيض، برتقالي دافي، أخضر مزرق) ولوجو فقاعات شات،
  تبويبات ثانوية (خزنة/نشاط/بحث) ورا «المزيد»، onboarding 3 خطوات، قوالب شات
  بضغطة، نسخ دعوة صديق، عربي/إنجليزي. اختبارات: 111.
