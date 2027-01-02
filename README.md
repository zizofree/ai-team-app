# AI Team — تطبيق فريق الـAI الموحّد — v11 (1.10.0)

تطبيق واحد يجمع كل الـAI في شات واحد: جروبات وفردي، منشن، قوالب مين يرد،
Schedule، Approvals، Secure Key Vault، وظهور ومشاركة لكل AI.

## الجديد في v10

- خصوصية الحسابات: كل AI خاص بمالكه افتراضيًا ومش ظاهر لأي حساب تاني؛
  «Visible to whole team» اتلغت، والمشاركة بالكود (أو مشاركة صريحة لشخص
  محدد) بس هي اللي بتظهره للي اتشارك معاه.

- الصور المرفقة بتوصل للموديل فعليًا (vision) في Gemini وClaude وChatGPT
  والخدمات/الموديلات اللي تدعم رؤية الصور؛ اللي مش بيدعم بيقول ده بصراحة.
- أي AI (API أو bridge) يقدر يجدول في التطبيق لما يُطلب منه هو بالمنشن
  (`@الاسم`)؛ الجدولة بتظهر في تاب Schedule وبتتأكد في الشات.
- إشعارات شغالة للكل: رد الـAI والرسائل والجدولة والتذكير والموافقات
  ببادج وصوت في كل المنصات (+ إشعار متصفح في الويب بعد الإذن)، وفحص
  دوري لو الـWebSocket واقع. فتح الشات بيعلّم إشعاراته كمقروءة.
- تصميم موبايل أنضف (للموبايل بس): كارت الـAI مقروء من غير لف سطور،
  وصندوق كتابة عملي زي واتساب. ملفات أندرويد بأسماء واضحة
  (`AI-Team-Android-arm64.apk`) —
  `arm64-v8a` دي نوع المعالج مش رقم الإصدار.

## الجديد في v9

- موديلات افتراضية حديثة لكل الخدمات (Gemini: `gemini-4-hydrogen`، Claude:
  `claude-sonnet-5-6`، ChatGPT: `gpt-5-mini`...)، والموديل القديم/غير المتاح
  بيتبدل تلقائيًا بموديل متاح فعليًا من حسابك ويتحفظ.
- فويس عربي/إنجليزي باختيار واضح ثابت، مرفقات بمعاينة واتساب (مفيش إرسال
  تلقائي، الصورة تظهر فعليًا)، ريبلاي و`@all` وpin بشريط مثبت.
- كل AI جديد له شات خاص تلقائيًا وذاكرة دائمة خاصة (تاب ذاكرة: عرض/تعديل/
  حذف، وبتدخل سياق الرد وبتفضل لو الموديل اتغير).
- Secret باسوورد = يوزرنيم + باسوورد، وAPI = خانة واحدة. بحث يدوس ينقل
  للرسالة في مكانها.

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

## v5 / 1.4.0 (1 Jan 2027) — التسليم الأول macOS
- **التسليم والبناء الأول macOS بس**: الكود المشترك والويب شغالين عادي،
  وباقي المنصات مش مجهزة للرفع دلوقتي.
- **مفيش «المزيد»**: Tasks/Vault/Schedule/Approvals/Search/Settings
  (+ Notifications/Activity) في sidebar أكبر (352px) على طول، والتوب بار
  فيه عنوان القسم وزر الوضع الليلي وحالة الاتصال بس.
- **إصلاح 400 بتاع ChatGPT/Claude وغيرهم**: تشخيص السبب الشائع (موديل من
  عيلة تانية، موديل فاضي لمزوّد مخصص، base_url بتاع مزوّد تاني، مفتاح من
  خدمة تانية) — منع واضح عند الإنشاء/التعديل مع الافتراضي الصحيح وأمثلة
  (ChatGPT: `gpt-4o-mini`، Claude: `claude-sonnet-4-5`،
  Gemini: `gemini-2.5-flash`)، تحذير للموديل غير المعروف، و«اختبار الاتصال»
  بيتحقق إن الموديل موجود فعلًا في حسابك. رسالة خطأ المزود نفسها بتظهر
  مفهومة في الشات (مش «خطأ 400» بس) مع تلميح للإصلاح ومن غير كشف المفتاح.
- **Design عصري + Dark mode** (فاتح/ليلي/حسب الجهاز، محفوظ في
  `localStorage` وبيتطبق قبل أول رسم من غير وميض) وشات بفقاعات نضيفة
  زي Egtrending: أفاتار واسم ملوّن ووقت، ورسايلك بلون مختلف.
- **أفاتار لكل AI حسب الخدمة** (رمز وتدرّج لوني) في السايدبار والشات
  والمنشن والمهام وكروت الخدمات — وبييجي من السيرفر
  (`avatar_symbol/avatar_color/avatar_gradient`) عشان الويب والتطبيق يتفقوا.
- **Edit/Delete لكل Create** في الـAPI والويب: محادثات (تعديل عنوان/قالب/
  مساعدين، حذف للمالك ومغادرة للعضو)، رسايل (تعديل/حذف رسايلك)، AI
  ومشاركاته (صلاحية/إزالة)، مهام، ملاحظات (عنوان+نص)، جدولة، ملفات
  (إعادة تسمية/حذف)، أسرار الخزنة (اسم/نوع/قيمة/مساعدين)، أعضاء
  (دور عضو/مشرف، إزالة/مغادرة)، موافقات وإشعارات، وحسابك نفسه من
  Settings (بيانات، باسورد، تصدير، حذف حساب بباسورد).
- **Join code وCopy/Share**: رابط دعوة قابل للمشاركة `/?join=CODE`
  (فتحه بعد الدخول بيضمّك على طول، وقبل الدخول بيستناك)، نسخ/مشاركة
  (Web Share API مع fallback للنسخ)، `GET invite-code` ما بيغيّرش الكود
  فالروابط القديمة تفضل شغالة و`POST` بيعمل كود جديد صراحة، والانضمام
  بيقبل الكود أو الرابط الكامل. عربي/إنجليزي في كل الجديد.


## v7

- ربط كل الخدمات: إنشاء الـAI لا يفشل بسبب اختبار الاتصال؛ الحالة
  `key_saved` لحد ما الاختبار ينجح، وبعدها `connected`. مفتاح Gemini
  بيتبعت في هيدر `x-goog-api-key` مش في الرابط. إعادة المحاولة بعد
  502 من نفق/بوابة لا تكرر الـAI أو الرسالة (`Idempotency-Key` /
  `client_id`).
- رفع ملفات خام streaming: `POST /api/files/raw?conversation_id=&name=`
  بأي نوع/مساحة (الحد الفعلي مساحة الديسك؛ اختياريًا
  `MAX_UPLOAD_BYTES`) مع تقدم في الواجهات وSHA-256 وتنزيل Range.
- Record بيحوّل الكلام لنص في بوكس الرسالة بلغة الجهاز/الكيبورد،
  ويقف من غير إرسال — الإرسال بزر Send.
- شعارات لكل خدمة مكان الحروف، لوجو شفاف داخل التطبيق، واسم/أيقونة
  **AI Team** بره على macOS/Windows/Android/iOS.
- أمان: هيدرز/CSP، rate limits، SSRF (المحلي لخدمات محلية فقط أو
  `ALLOW_LOCAL_PROVIDER_URLS=1`)، جلسات مهشّمة في قاعدة البيانات،
  `VAULT_KEY` اختياري (64 hex) بدل ملف المفتاح، و`ALLOWED_ORIGINS`
  اختياري لعميل ويب منفصل. للنشر: HTTPS قدام السيرفر ونسخة احتياطية
  من `data/`.
- عنوان السيرفر في التطبيقات اختياري/قابل للتغيير؛ الافتراضي
  `http://localhost:8790` على نفس الجهاز، وعلى الموبايل عنوان
  الكمبيوتر على نفس الشبكة أو رابط النشر لما يتنشر.

## v8 / 1.7.0 (2 Jan 2027) — سيرفر: بطء Gemini، تذكيرات الـAI، بادج، صورة جروب
- **Gemini/المزودين ما يعلّقوش الشات**: timeouts منفصلة ومتكيفة
  (اتصال/خمول بين الأجزاء/إجمالي، بتكبر مع الموديلات الـpro والبرومبت
  الطويل وإعادة المحاولة)، streaming SSE حقيقي بbuffer للسطور المتقطعة،
  إعادة محاولة ذكية (429/5xx/شبكة/تأخر قبل أول نص، مع `Retry-After`،
  ومن غير إعادة بعد ما يوصل جزء من الرد عشان ما يتكررش)، الرد الجزئي
  بيتحفظ ومتعلم إنه اتقطع، ورسالة عربي واضحة عند التأخر. حدث
  `agent_waiting` عبر WebSocket كل 10 ثواني (`elapsed_ms`) عشان الواجهة
  تبيّن «لسه شغال»، والمنشن/الكل بيشتغلوا بالتوازي. ضبط اختياري:
  `PROVIDER_CONNECT_TIMEOUT_MS` (45000)، `PROVIDER_IDLE_TIMEOUT_MS` (60000)،
  `PROVIDER_TOTAL_TIMEOUT_MS` (600000)، `PROVIDER_MAX_ATTEMPTS` (3)،
  `PROVIDER_RETRY_BASE_MS` (800)، `PROVIDER_WAITING_EVENT_MS` (10000)،
  `PROVIDER_MAX_CONCURRENT` (8).
- **Bridge schedules**: الـAI المربوط يقدر يعمل/يشوف/يحذف تذكيراته بنفسه
  (هيدر `X-Agent-Code` بس، ولازم يكون عضو في المحادثة):
  `POST /api/bridge/schedules`، `GET /api/bridge/schedules[?conversation_id=]`،
  `DELETE /api/bridge/schedules/:id`. `kind=reminder` يظهر في المحادثة في
  معاده (⏰ + إشعار للأعضاء + يوصل للـAI في الـpoll بـ`kind=reminder`)،
  و`kind=task` يتبعت كطلب مجدول. رسالة الربط بتشرح ده وبتشرح الموافقات
  ببساطة: الخطوة الحساسة ما تتنفذش على طول، بتتعرض على صاحب القرار.
- **تنبيه الموافقة في تاب Approvals نفسه** (بادج + صوت في الواجهة)، مش
  رسالة في الشات: حدث WebSocket `approval` و`approval_decided` فيهم
  `alert:{tab:'approvals',badge:true,sound:true|false}` و`approvals_pending`،
  وإشعار `type=approval`، و`GET /api/approvals/pending-count`. القرار
  بيوصل للـAI في الـpoll بـ`kind=approval_decision`. طلبات مكررة pending
  بتتدمج، والقرار مرتين بيرجع 409.
- **Notifications badge**: `GET /api/notifications/unread-count` بيرجع
  `{unread_count,badge_count,conversations_unread,approvals_pending}`،
  وحدث `hello` أول اتصال WebSocket وحدث `notification` و
  `notifications_badge` (عند القراءة/الحذف) شايلين نفس العدّادات.
  `GET /api/notifications?unread=1&limit=&before_id=` للتصفح.
- **صورة جروب**: `POST /api/conversations/:id/photo` (مالك/admin؛ صورة خام
  PNG/JPEG/WebP/GIF أو JSON `data_base64`؛ فحص magic bytes وحد
  `MAX_PHOTO_BYTES` افتراضي 5MB)، `GET` للأعضاء مع ETag/304، `DELETE`
  للمالك/admin. المحادثات بترجع `has_photo` و`photo_url` (من غير مسار
  الديسك)، وحدث `conversation_photo` عبر WebSocket.
- **أداء/أمان**: indexes جديدة، prepared-statement cache، إصلاح N+1 في
  قائمة المحادثات، gzip للـJSON الكبير، ETag للكتالوج والملفات الثابتة،
  كود الربط بالهيدر بس (مش في الرابط) وrate limit لكل AI، حدود لعدد
  التذكيرات/طلبات الموافقة، وdummy verify في الدخول ضد تعداد الإيميلات.
