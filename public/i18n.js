'use strict';
/* AI Team web UI language toggle: Arabic (RTL) / English (LTR).
   Translates visible UI text nodes + placeholders via dictionary + MutationObserver,
   without touching app logic. Choice saved in localStorage. Switching back to
   Arabic reloads the page (login token is preserved). */
(function () {
  var KEY = 'ai_team_lang';
  var lang = localStorage.getItem(KEY) || 'ar';
  var EN = {
    'فريق الذكاء الاصطناعي': 'AI Team',
    'مساعدوك في مكان واحد — محادثات جماعية، جدولة، وخزنة أسرار آمنة': 'Your assistants in one place — group chats, scheduling, and a secure vault',
    'تسجيل الدخول': 'Log in', 'حساب جديد': 'New account', 'إنشاء الحساب': 'Create account',
    'الاسم': 'Name', 'اسمك': 'Your name', 'البريد الإلكتروني': 'Email', 'كلمة المرور': 'Password',
    'دخول': 'Log in', 'خروج': 'Log out', 'تم تسجيل الخروج': 'Logged out',
    'المحادثات': 'Conversations', 'محادثة جديدة': 'New conversation',
    'لا توجد محادثات بعد': 'No conversations yet', 'أنشئ أول محادثة جماعية': 'Create your first group conversation',
    'المساعدون': 'Assistants', 'إضافة AI': 'Add AI', 'لا يوجد مساعدون بعد': 'No assistants yet',
    'أضف أول مساعد ذكاء اصطناعي': 'Add your first AI assistant',
    'إغلاق القائمة': 'Close menu', 'فتح القائمة': 'Open menu', 'إغلاق': 'Close',
    'الجدولة': 'Schedule', 'الخزنة': 'Vault', 'خزنة الأسرار': 'Secrets vault',
    'الموافقات': 'Approvals', 'البحث': 'Search', 'بحث': 'Search', 'النشاط': 'Activity',
    'سجل النشاط': 'Activity log', 'أحدث ما حدث في حسابك وفريقك': 'Latest activity in your account and team',
    'إجراءات يطلب المساعدون إذنك قبل تنفيذها': 'Actions assistants ask your permission for',
    'ليه الموافقات مفيدة؟ قبل أي خطوة مهمة أو حساسة — زي النشر أو الحذف أو الدفع أو تغيير حاجة في حساب — المساعد بيوقف ويطلب إذنك هنا الأول بدل ما ينفذ على طول. كده إنت اللي بتقرر: توافق فيكمل، أو ترفض فيقف. والرقم اللي بيظهر على تاب الموافقات هو عدد الطلبات المستنية قرارك.': 'Why approvals help: before any important or sensitive step — like publishing, deleting, paying, or changing something in an account — the assistant pauses and asks for your permission here first instead of acting right away. You decide: approve and it continues, reject and it stops. The number on the Approvals tab is how many requests are waiting for your decision.',
    'رسائل ومهام تُرسل تلقائيًا في وقتها، مع إمكانية التكرار': 'Messages and tasks sent automatically on time, with repeat',
    'مفاتيح وأسرار محفوظة بأمان — لا تُعرض قيمتها أبدًا بعد الحفظ': 'Keys and secrets stored safely — values are never shown after saving',
    'اجمع مساعديك في محادثة واحدة، ووجّه الكلام لأيٍّ منهم بعلامة': 'Gather your assistants in one conversation and address any of them with',
    'اختر محادثة أو أنشئ واحدة جديدة': 'Choose a conversation or create a new one',
    'لا رسائل بعد — ابدأ الكلام مع فريقك': 'No messages yet — start talking to your team',
    'اكتب رسالتك… استخدم': 'Write your message… use', 'لمناداة مساعد بعينه': 'to mention a specific assistant',
    'إرسال': 'Send', 'يكتب الآن…': 'is typing…', 'متصل مباشرة': 'Live connected',
    'متصل': 'Online', 'غير متصل': 'Offline', 'مشغول': 'Busy', 'مباشر': 'Live',
    'إنشاء محادثة': 'Create conversation', 'محادثة جماعية جديدة': 'New group conversation',
    'عنوان المحادثة': 'Conversation title', 'اكتب عنوانًا للمحادثة': 'Write a conversation title',
    'مثال: فريق التسويق': 'e.g. Marketing team', 'المساعدون المشاركون': 'Participating assistants',
    'طريقة عمل الفريق': 'How the team works', 'المنشن': 'Mention only',
    'يرد فقط من تناديه بعلامة': 'Only the one you mention replies',
    'القائد': 'Leader', 'قائد واحد ينسّق ويوزّع العمل على الباقين': 'One leader coordinates and assigns work',
    'منفّذ ومراجع': 'Executor & reviewer', 'الأول ينفّذ والثاني يراجع ويصحّح': 'First executes, second reviews and fixes',
    'الكل يرد': 'Everyone replies', 'كل المساعدين يردّون على كل رسالة': 'All assistants reply to every message',
    'إنشاء المحادثة': 'Create conversation', 'إلغاء': 'Cancel', 'تم إنشاء المحادثة': 'Conversation created',
    'إضافة مساعد ذكاء اصطناعي': 'Add AI assistant', 'إضافة المساعد': 'Add assistant',
    'تعديل المساعد': 'Edit assistant', 'اكتب اسم المساعد': 'Assistant name', 'مثال: نورو': 'e.g. Noroo',
    'الدور': 'Role', 'مثال: كاتب محتوى': 'e.g. Content writer', 'النوع': 'Type',
    'تجريبي': 'Demo', 'جسر': 'Bridge', 'المزوّد': 'Provider', 'الموديل': 'Model',
    'مثال: gpt-4o': 'e.g. gpt-4o', 'سر من الخزنة (مفتاح': 'Vault secret (key',
    'بدون سر': 'No secret', 'أضف المفتاح أولًا في تبويب الخزنة، ثم اختره هنا': 'Add the key in the Vault tab first, then choose it here',
    'رابط الإيقاظ': 'Wake-up URL', 'الظهور': 'Visibility', 'خاص بي': 'Private',
    'مشارك': 'Shared', 'الفريق كله': 'Whole team', 'المساعد مفعّل': 'Assistant enabled',
    'إضافة': 'Add', 'تعديل': 'Edit', 'حذف': 'Delete', 'حذف المساعد': 'Delete assistant',
    'حذف نهائي': 'Delete permanently', 'هل أنت متأكد؟': 'Are you sure?', 'متأكد؟': 'Sure?',
    'تمت إضافة المساعد': 'Assistant added', 'تم حذف المساعد': 'Assistant deleted',
    'تم حفظ التعديلات': 'Changes saved', 'حفظ التعديلات': 'Save changes',
    'مشاركة': 'Share', 'بريد الشخص': "Person's email", 'الصلاحية': 'Permission',
    'عرض فقط': 'View only', 'عرض فقط: يرى المساعد': 'View only: sees the assistant',
    'محادثة: يكلمه': 'Chat: can talk to it', 'تنفيذ مهام': 'Assign tasks',
    'تنفيذ مهام: يكلّفه بمهام': 'Assign tasks: can give it tasks',
    'تمت مشاركة المساعد مع': 'Assistant shared with',
    'كود الربط': 'Link code', 'كود ربط المساعد': 'Assistant link code', 'نسخ الكود': 'Copy code',
    'تم نسخ الكود': 'Code copied', 'انسخ الكود يدويًا من فضلك': 'Please copy the code manually',
    'احتفظ به ولا تشاركه مع أحد': 'Keep it safe and do not share it',
    'استخدم هذا الكود لربط': 'Use this code to connect', 'لربط المساعد الخارجي': 'to connect the external assistant',
    'بعد الإنشاء سيظهر لك كود ربط': 'After creation you will get a link code',
    'إضافة سر إلى الخزنة': 'Add secret to vault', 'إضافة سر': 'Add secret',
    'احفظ مفاتيح': 'Store keys', 'هنا واربطها بمساعديك بأمان': 'here and link them to your assistants safely',
    'مثال: مفتاح': 'e.g. key', 'القيمة السرية': 'Secret value', 'الصق المفتاح هنا': 'Paste the key here',
    'تُحفظ مشفّرة ولا تُعرض مرة أخرى أبدًا': 'Stored encrypted and never shown again',
    'المساعدون المسموح لهم باستخدامه': 'Assistants allowed to use it',
    'حفظ في الخزنة': 'Save to vault', 'الخزنة فارغة': 'Vault is empty',
    'القيمة مخفية': 'Value hidden', 'لا يُعرض السر أبدًا': 'Secret is never shown',
    'غير مربوط بأي مساعد بعد': 'Not linked to any assistant yet',
    'سجل الاستخدام': 'Usage log', 'سجل استخدام': 'Usage log for',
    'لم يُستخدم هذا السر بعد': 'This secret has not been used yet',
    'حذف السر': 'Delete secret', 'سيُحذف هذا السر نهائيًا ولن يستطيع المساعدون المرتبطون به استخدامه': 'This secret will be deleted permanently and linked assistants will not be able to use it',
    'تم حذف السر': 'Secret deleted', 'تم حفظ السر في الخزنة': 'Secret saved in vault',
    'جدولة جديدة': 'New schedule', 'جدول رسالة تُرسل لفريقك في وقت محدد': 'Schedule a message to your team at a set time',
    'العنوان': 'Title', 'مثال: تقرير الصباح': 'e.g. Morning report', 'المحادثة': 'Conversation',
    'نص الرسالة': 'Message text', 'وقت التنفيذ': 'Run time', 'التكرار (بالدقائق)': 'Repeat (minutes)',
    'صفر يعني مرة واحدة فقط': 'Zero means once only', 'حفظ الجدولة': 'Save schedule',
    'لا توجد مهام مجدولة بعد': 'No scheduled tasks yet', 'أنشئ محادثة أولًا لتجدول رسائلها': 'Create a conversation first to schedule its messages',
    'اختر وقت تنفيذ صحيحًا': 'Choose a valid run time', 'تم حفظ الجدولة': 'Schedule saved',
    'حذف الجدولة': 'Delete schedule', 'ستُلغى هذه المهمة المجدولة': 'This scheduled task will be cancelled',
    'تم حذف الجدولة': 'Schedule deleted', 'مهمة مجدولة': 'Scheduled task',
    'يتكرر كل': 'Repeats every', 'دقيقة': 'minutes', 'مرة واحدة': 'Once', 'كل يوم': 'Every day',
    'لا توجد طلبات موافقة': 'No approval requests',
    'عندما يحتاج مساعد إذنك قبل إجراء ما، سيظهر هنا': 'When an assistant needs your permission, it will appear here',
    'بانتظار قرارك': 'Awaiting your decision', 'موافقة': 'Approve', 'رفض': 'Reject',
    'تمت الموافقة': 'Approved', 'تم الرفض': 'Rejected', 'مرفوض': 'Rejected',
    'طلب موافقة': 'Approval request', 'طلب موافقة جديد بانتظارك': 'New approval request awaiting you',
    'ابحث في الرسائل والمحادثات والمساعدين': 'Search messages, conversations and assistants',
    'اكتب كلمة للبحث…': 'Type to search…', 'جارٍ البحث…': 'Searching…',
    'لا نتائج عن': 'No results for', 'نتيجة': 'result',
    'لا نشاط مسجل بعد': 'No activity recorded yet',
    'جارٍ التحميل…': 'Loading…', 'جارٍ تحميل الرسائل…': 'Loading messages…', 'جارٍ التنفيذ…': 'Working…',
    'املأ كل الحقول من فضلك': 'Please fill in all fields',
    'انتهت الجلسة، سجّل الدخول من جديد': 'Session ended, please log in again',
    'حدث خطأ': 'An error occurred', 'تحديث': 'Refresh', 'تأكيد': 'Confirm', 'تم': 'Done',
    'رسالة جديدة من': 'New message from', 'فتح المحادثة': 'Open conversation',
    'مستخدم': 'User', 'مساعد': 'Assistant', 'محادثة': 'Conversation', 'سر': 'Secret',
    'استخدام': 'Use', 'أُضيف': 'Added', 'نشاط': 'Activity', 'معطّل': 'Disabled',
    'الاتصال بالـ': 'Connection to', 'بالتطبيق من جهة المساعد الخارجي': 'to the app from the external assistant',
    'الإشعارات': 'Notifications', 'تنبيهات الرسائل والدعوات والمهام والموافقات': 'Alerts for messages, invites, tasks and approvals',
    'تعليم الكل كمقروء': 'Mark all as read', 'لا إشعارات بعد': 'No notifications yet',
    'ستظهر هنا تنبيهات فريقك أولًا بأول': 'Your team alerts will appear here',
    'إشعار جديد': 'New notification', 'غير مقروء': 'Unread',
    'تم تعليم الإشعارات كمقروءة': 'Notifications marked as read',
    'المهام': 'Tasks', 'لوحة المهام': 'Task board',
    'مهام الفريق: أضف مهمة، تولَّها، ثم علّمها كمنجزة': 'Team tasks: add one, claim it, then mark it done',
    'عنوان المهمة': 'Task title', 'مثال: كتابة تقرير الأسبوع': 'e.g. Write the weekly report',
    'وصف المهمة (اختياري)': 'Task description (optional)', 'تفاصيل سريعة عن المطلوب': 'Quick details about what is needed',
    'إضافة المهمة': 'Add task', 'قيد التنفيذ': 'In progress', 'منجزة': 'Done',
    'تولّي المهمة': 'Claim', 'إنجاز': 'Complete', 'إعادة فتح': 'Reopen',
    'لا مهام هنا': 'No tasks here', 'كل المحادثات': 'All conversations', 'بدون محادثة': 'No conversation',
    'تمت إضافة المهمة': 'Task added', 'تم تحديث المهمة': 'Task updated',
    'تولّاها': 'Claimed by', 'أنشأها': 'Created by',
    'انضمام بكود دعوة': 'Join with invite code', 'كود الدعوة': 'Invite code',
    'الصق كود الدعوة هنا': 'Paste the invite code here', 'انضمام': 'Join',
    'تم الانضمام إلى المحادثة': 'Joined the conversation',
    'أعضاء المحادثة': 'Conversation members', 'الأعضاء': 'Members',
    'دعوة عضو بالإيميل': 'Invite a member by email', 'بريد العضو': "Member's email",
    'دعوة': 'Invite', 'تمت دعوة العضو': 'Member invited', 'لا أعضاء بعد': 'No members yet',
    'نسخ كود الدعوة': 'Copy invite code', 'عرض كود الدعوة': 'Show invite code',
    'تم نسخ كود الدعوة': 'Invite code copied',
    'شارك هذا الكود مع من تريد ضمّه للمحادثة': 'Share this code with whoever you want to add',
    'عضو': 'Member', 'مشرف': 'Admin', 'صاحب المحادثة': 'Owner',
    'ملاحظات المعرفة': 'Knowledge notes', 'الملاحظات': 'Notes',
    'معلومات ثابتة يعرفها الفريق عن هذه المحادثة': 'Fixed knowledge the team knows about this conversation',
    'اكتب ملاحظة مهمة للفريق…': 'Write an important note for the team…',
    'حفظ الملاحظة': 'Save note', 'لا ملاحظات بعد': 'No notes yet',
    'أضف أول ملاحظة معرفة لهذه المحادثة': 'Add the first knowledge note for this conversation',
    'تم حفظ الملاحظة': 'Note saved', 'حذف الملاحظة': 'Delete note',
    'ستُحذف هذه الملاحظة نهائيًا': 'This note will be deleted permanently',
    'تم حذف الملاحظة': 'Note deleted',
    'الملفات': 'Files', 'ملفات المحادثة': 'Conversation files',
    'رفع ملف': 'Upload file', 'إرفاق ملف': 'Attach file', 'تنزيل': 'Download',
    'لا ملفات بعد': 'No files yet', 'ارفع أول ملف لهذه المحادثة': 'Upload the first file to this conversation',
    'تم رفع الملف': 'File uploaded', 'جارٍ رفع الملف…': 'Uploading file…',
    'إيقاف': 'Stop', 'تم إيقاف الرد': 'Reply stopped', 'جارٍ الإيقاف…': 'Stopping…',
    'بالتسلسل': 'Sequential',
    'يرد المساعدون واحدًا بعد الآخر بالترتيب، وكلٌّ يبني على كلام من قبله': 'Assistants reply one after another, each building on the previous',
    'مناظرة': 'Debate',
    'يتناقش المساعدون في الموضوع من زوايا مختلفة ثم يصلون إلى خلاصة': 'Assistants debate the topic from different angles, then reach a conclusion',
    'تغيير كلمة المرور': 'Change password', 'كلمة المرور الحالية': 'Current password',
    'كلمة المرور الجديدة': 'New password', 'تأكيد كلمة المرور الجديدة': 'Confirm new password',
    'كلمتا المرور غير متطابقتين': 'Passwords do not match',
    'تم تغيير كلمة المرور': 'Password changed', 'حفظ كلمة المرور': 'Save password',
    'اختر محادثة أولًا': 'Choose a conversation first',
    'جديدة': 'New', 'ملف': 'File',
    'فريق AI': 'AI Team',
    'كل مساعديك في شات واحد': 'All your assistants in one chat',
    'اختر الخدمة، الصق المفتاح أو رسالة الربط، وخلاص': 'Pick a service, paste the key or connect message, done',
    'مساعديني': 'My assistants',
    'لسه ما ضفتش أي AI': 'You have not added any AI yet',
    'إضافة أول AI': 'Add your first AI',
    'نسخ دعوة صديق': 'Copy friend invite',
    'ابدأ في 3 خطوات': 'Start in 3 steps',
    'ضيف AI': 'Add an AI',
    'اختر خدمة والصق المفتاح أو رسالة الربط': 'Pick a service and paste the key or connect message',
    'اعمل شات': 'Create a chat',
    'اجمع مساعدينك في محادثة واحدة': 'Gather your assistants in one conversation',
    'ابعت': 'Send',
    'ونادي أي مساعد بعلامة': 'and mention any assistant with',
    'أو ابدأ بقالب جاهز بضغطة': 'Or start with a one-tap template',
    'فريق تسويق': 'Marketing team',
    'مراجعة كود': 'Code review',
    'كتابة محتوى': 'Content writing',
    'بحث وتلخيص': 'Research & summary',
    'إضافة AI — اختر الخدمة': 'Add AI — pick a service',
    'ابحث بالاسم… مثال': 'Search by name… e.g.',
    'المشهورين': 'Popular',
    'الكل': 'All',
    'بمفتاح API': 'With API key',
    'برسالة ربط': 'With connect message',
    'مفتاح أو ربط': 'Key or link',
    'المفضلة': 'Favorites',
    'أخيرًا': 'Recent',
    'خدمة': 'services',
    'مفيش خدمة بالاسم ده': 'No service with that name',
    'جرّب كلمة تانية أو اختر': 'Try another word or pick',
    'إضافة': 'Add',
    'هنحفظه مشفر في الخزنة تلقائيًا — مش لازم تروح الخزنة الأول': 'We store it encrypted in the vault automatically — no need to visit the vault first',
    'اضغط إنشاء وهنطلعلك رسالة واحدة تنسخها وتلصقها عند الـagent': 'Tap create and we will give you one message to copy and paste to the agent',
    'الاسم (اختياري)': 'Name (optional)',
    'متقدم (اختياري)': 'Advanced (optional)',
    'رابط الـAPI': 'API URL',
    'أو سر موجود في الخزنة': 'Or an existing vault secret',
    'بدون سر موجود': 'No existing secret',
    'إنشاء رسالة الربط': 'Create connect message',
    'رجوع للخدمات': 'Back to services',
    'جارٍ الإضافة…': 'Adding…',
    'الصق مفتاح API، أو اختر سرًا موجودًا من': 'Paste an API key, or pick an existing secret from',
    'رسالة الربط — انسخ والصق': 'Connect message — copy & paste',
    'انسخ الرسالة دي كلها والصقها عند': 'Copy this whole message and paste it to',
    'هو هيتصل ويفضل يفحص الرسائل ويرد': 'It will connect, keep polling and reply',
    'الحالة هتتغير لـ': 'Status will change to',
    'أول ما يفحص': 'as soon as it polls',
    'نسخ رسالة الربط': 'Copy connect message',
    'تم نسخ رسالة الربط': 'Connect message copied',
    'مستني الربط': 'Waiting to link',
    'محتاج مفتاح': 'Needs a key',
    'جاهز': 'Ready',
    'الحالة': 'Status',
    'اختبار الاتصال': 'Test connection',
    'جارٍ اختبار الاتصال…': 'Testing connection…',
    'رسالة الربط': 'Connect message',
    'مفتاح API جديد (اختياري)': 'New API key (optional)',
    'سيبه فاضي لو مش هتغيره': 'Leave empty to keep the current one',
    'افتح أو اعمل محادثة الأول، وبعدين انسخ دعوتها لصديقك': 'Open or create a conversation first, then copy its invite for your friend',
    'تم نسخ كود الدعوة — ابعته لصديقك': 'Invite code copied — send it to your friend',
    'ضيف AI الأول وبعدين ابدأ بقالب جاهز': 'Add an AI first, then start with a template',
    'تم إنشاء محادثة': 'Conversation created'
    ,
    'الإعدادات': 'Settings', 'حسابك والمظهر واللغة والبيانات': 'Your account, appearance, language and data',
    'بيانات الحساب': 'Account details', 'حفظ البيانات': 'Save details',
    'تم حفظ بيانات الحساب': 'Account details saved',
    'المظهر': 'Appearance', 'الوضع الليلي بيتحفظ على الجهاز ده': 'Dark mode is saved on this device',
    'فاتح': 'Light', 'ليلي': 'Dark', 'حسب الجهاز': 'System',
    'الوضع الليلي': 'Dark mode', 'الوضع الفاتح': 'Light mode', 'تم حفظ المظهر': 'Appearance saved',
    'اللغة': 'Language', 'العربية': 'Arabic',
    'الاختيار بيتحفظ': 'Your choice is saved',
    'بياناتك': 'Your data',
    'نزّل نسخة': 'Download a', 'من محادثاتك ومهامك وملاحظاتك (من غير أي أسرار)': 'copy of your conversations, tasks and notes (no secrets)',
    'تصدير البيانات': 'Export data', 'تم تصدير البيانات': 'Data exported',
    'حذف الحساب': 'Delete account', 'حذف حسابي نهائيًا': 'Delete my account permanently',
    'هيتمسح حسابك ومحادثاتك ومساعدينك وخزنتك نهائيًا': 'Your account, conversations, assistants and vault will be deleted permanently',
    'هنطلب باسوردك للتأكيد': 'We will ask for your password to confirm',
    'اكتب باسوردك للتأكيد': 'Enter your password to confirm',
    'ومهامك نهائيًا ومفيش رجوع': 'and tasks permanently, with no undo',
    'تم حذف الحساب': 'Account deleted',
    'تعديل المحادثة': 'Edit conversation', 'تم حفظ تعديلات المحادثة': 'Conversation changes saved',
    'حذف المحادثة': 'Delete conversation', 'مغادرة المحادثة': 'Leave conversation',
    'تم حذف المحادثة': 'Conversation deleted', 'غادرت المحادثة': 'You left the conversation',
    'مشاركة برابط': 'Share with a link', 'نسخ رابط الدعوة': 'Copy invite link',
    'تم نسخ رابط الدعوة': 'Invite link copied', 'تم نسخ رابط المشاركة': 'Share link copied',
    'ابعته لصديقك': 'send it to your friend', 'ابعته للي تحب': 'send it to whoever you like',
    'كود جديد': 'New code', 'كود دعوة جديد': 'New invite code',
    'الكود والرابط القدام هيبطلوا يشتغلوا': 'The old code and link will stop working',
    'إنشاء كود جديد': 'Create new code', 'تم إنشاء كود دعوة جديد': 'New invite code created',
    'الصق كود الدعوة أو رابطها هنا': 'Paste the invite code or its link here',
    'ينفع الكود نفسه أو رابط الدعوة الكامل': 'Either the code itself or the full invite link works',
    'المشاركون الحاليون': 'Current participants', 'مشاركة جديدة': 'New share',
    'مش مشارك مع حد لسه': 'Not shared with anyone yet',
    'تم تغيير الصلاحية': 'Permission changed', 'إزالة المشاركة': 'Remove share',
    'هيتشال وصول الشخص ده للمساعد': "This person's access to the assistant will be removed",
    'تمت إزالة المشاركة': 'Share removed', 'إزالة': 'Remove', 'مغادرة': 'Leave',
    'هيتشال العضو من المحادثة': 'The member will be removed from the conversation',
    'تمت إزالة العضو': 'Member removed', 'تم تغيير دور العضو': 'Member role changed',
    'دور العضو': 'Member role', 'أنت': 'you',
    'تعديل الرسالة': 'Edit message', 'حفظ التعديل': 'Save edit',
    'تم تعديل الرسالة': 'Message edited', 'حذف الرسالة': 'Delete message',
    'ستُحذف هذه الرسالة نهائيًا': 'This message will be deleted permanently',
    'تم حذف الرسالة': 'Message deleted', 'تم نسخ الرسالة': 'Message copied', 'نسخ': 'Copy',
    'تعديل الجدولة': 'Edit schedule', 'تم تعديل الجدولة': 'Schedule updated',
    'الجدولة مفعّلة': 'Schedule enabled', 'معطّلة': 'Disabled',
    'تعديل السر': 'Edit secret', 'تم تعديل السر': 'Secret updated',
    'قيمة سرية جديدة (اختياري)': 'New secret value (optional)',
    'سيبها فاضية لو مش هتغيرها': 'Leave empty to keep it',
    'تعديل الملاحظة': 'Edit note', 'تم تعديل الملاحظة': 'Note updated',
    'عنوان الملاحظة (اختياري)': 'Note title (optional)',
    'إعادة تسمية الملف': 'Rename file', 'إعادة تسمية': 'Rename',
    'اسم الملف': 'File name', 'حفظ الاسم': 'Save name',
    'تمت إعادة تسمية الملف': 'File renamed', 'حذف الملف': 'Delete file',
    'تم حذف الملف': 'File deleted',
    'تعديل المهمة': 'Edit task', 'تم تعديل المهمة': 'Task updated',
    'حذف المهمة': 'Delete task', 'ستُحذف هذه المهمة نهائيًا': 'This task will be deleted permanently',
    'تم حذف المهمة': 'Task deleted', 'المساعد المسؤول': 'Responsible assistant',
    'بدون مساعد': 'No assistant',
    'حذف طلب الموافقة': 'Delete approval request',
    'سيُحذف هذا الطلب نهائيًا': 'This request will be deleted permanently',
    'تم حذف طلب الموافقة': 'Approval request deleted',
    'حذف الإشعار': 'Delete notification', 'تم حذف الإشعار': 'Notification deleted',
    'مشاركة': 'Share', 'تم نسخ رسالة الربط': 'Connect message copied',
    'عنوان السيرفر (اختياري)': 'Server URL (optional)',
    'سيبه فاضي للاتصال بنفس عنوان الصفحة': 'Leave empty to use this page origin',
    'مش هيمنع الدخول': 'It will not block sign-in',
    'حفظ العنوان وإعادة الاتصال': 'Save URL and reconnect',
    'استخدام نفس العنوان': 'Use this page origin',
    'تسجيل صوتي وتحويله لنص': 'Record voice to text',
    'إيقاف التسجيل': 'Stop recording',
    'جارٍ الإرسال…': 'Sending…',
    'فشل الإرسال': 'Send failed',
    'إعادة المحاولة': 'Retry',
    'المفتاح محفوظ — لم يُختبر بعد': 'Key saved — not tested yet',
    'تم إنشاء الـAI': 'AI created',
    'تم إنشاء الـAI وحفظ المفتاح بنجاح': 'AI created and key saved',
    'جارٍ اختبار الاتصال تلقائيًا…': 'Testing connection automatically…',
    'إعادة اختبار الاتصال': 'Retry connection test',
    'آخر اختبار': 'Last test',
    'إرفاق أي ملف بأي مساحة': 'Attach any file, any size',
    'صورة الجروب': 'Group photo',
    'صورة الجروب — دوس عشان تختار صورة': 'Group photo — tap to choose a photo',
    'اختيار صورة': 'Choose photo',
    'تم حفظ صورة الجروب': 'Group photo saved',
    'جارٍ رفع الصورة…': 'Uploading photo…',
    'أعضاء الجروب': 'Group members',
    'لغة التسجيل الصوتي حسب آخر كتابة — دوس للتبديل': 'Voice language follows your last typing — tap to switch',
    'تفعيل إشعارات المتصفح': 'Enable browser notifications',
    'إشعارات المتصفح شغالة': 'Browser notifications on',
    'صوت التنبيه: شغال': 'Alert sound: on',
    'صوت التنبيه: مقفول': 'Alert sound: off',
    'أنشأها AI': 'Created by AI',
    'أنشأتها أنا': 'Created by me',
    'أنشأها': 'Created by',
    'مفعّلة': 'Enabled', 'معطّلة': 'Disabled',
    'مرة واحدة': 'Once', 'كل ساعة': 'Every hour', 'كل يوم': 'Every day',
    'كل أسبوع': 'Every week', 'آخر تنفيذ': 'Last run', 'أُنشئت': 'Created',
    'مهمة مجدولة': 'Scheduled task', 'جدولة جديدة في AI Team': 'New schedule in AI Team',
    'في الانتظار…': 'Queued…', 'جارٍ الرفع…': 'Uploading…',
    'اكتمل': 'Done', 'اتلغى': 'Cancelled', 'فشل': 'Failed',
    'سواء أنشأتها أنت أو أنشأها أي AI من الشات': 'whether you created it or an AI created it from chat',
    'اطلب من أي AI في الشات يجدولها لك وهتظهر هنا على طول': 'or ask any AI in chat to schedule it and it will appear here',
    'مفيش جدولة في التصنيف ده': 'No schedules in this filter',
    'رسالة أقدم': 'older messages', 'مخفية': 'hidden',
    'تذكير': 'Reminder', 'مهمة': 'Task',
  };
  var keys = Object.keys(EN).sort(function (a, b) { return b.length - a.length; });

  function tr(s) {
    if (!s || lang !== 'en') return s;
    var out = s;
    for (var i = 0; i < keys.length; i++) {
      if (out.indexOf(keys[i]) !== -1) out = out.split(keys[i]).join(EN[keys[i]]);
    }
    return out;
  }
  function translateNode(node) {
    if (node.nodeType === 3) {
      var v = tr(node.nodeValue);
      if (v !== node.nodeValue) node.nodeValue = v;
      return;
    }
    if (node.nodeType !== 1) return;
    ['placeholder', 'title', 'aria-label'].forEach(function (a) {
      if (node.getAttribute && node.getAttribute(a)) {
        node.setAttribute(a, tr(node.getAttribute(a)));
      }
    });
    for (var i = 0; i < node.childNodes.length; i++) translateNode(node.childNodes[i]);
  }
  function apply() {
    document.documentElement.lang = lang === 'en' ? 'en' : 'ar';
    document.documentElement.dir = lang === 'en' ? 'ltr' : 'rtl';
    document.title = 'AI Team';
    if (lang === 'en') translateNode(document.body);
  }
  function addButtons() {
    var label = lang === 'en' ? 'العربية' : 'English';
    function btn() {
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'btn btn-soft btn-sm lang-toggle';
      b.textContent = '🌐 ' + label;
      b.addEventListener('click', function () {
        var next = lang === 'en' ? 'ar' : 'en';
        localStorage.setItem(KEY, next);
        location.reload();
      });
      return b;
    }
    var card = document.querySelector('.auth-card');
    if (card && !card.querySelector('.lang-toggle')) {
      var wrap = document.createElement('div');
      wrap.style.textAlign = 'end';
      wrap.appendChild(btn());
      card.insertBefore(wrap, card.firstChild);
    }
    var head = document.querySelector('.sidebar-head');
    if (head && !head.querySelector('.lang-toggle')) head.appendChild(btn());
  }
  document.addEventListener('DOMContentLoaded', function () {
    addButtons();
    apply();
    if (lang === 'en') {
      new MutationObserver(function (muts) {
        muts.forEach(function (m) {
          m.addedNodes.forEach(translateNode);
          if (m.type === 'characterData') translateNode(m.target);
        });
      }).observe(document.body, { childList: true, subtree: true, characterData: true });
    }
  });
})();
