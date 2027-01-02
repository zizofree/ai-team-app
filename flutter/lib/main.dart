// فريق الـAI — تطبيق Flutter واحد لـ macOS وWindows وAndroid وiOS
// بيكلم نفس الـbackend: REST + WebSocket (/ws?token=...)
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:web_socket_channel/web_socket_channel.dart';
import 'logos.dart';

final langNotifier = ValueNotifier<String>('ar');
String t(String ar) => langNotifier.value == 'en' ? (_en[ar] ?? ar) : ar;
Future<void> setLang(String v) async {
  langNotifier.value = v;
  final p = await SharedPreferences.getInstance();
  await p.setString('lang', v);
}

final themeNotifier = ValueNotifier<ThemeMode>(ThemeMode.light);

/// بيزيد لما عنوان السيرفر يتغير عشان الـWebSocket يعيد الاتصال فورًا
final serverEpochNotifier = ValueNotifier<int>(0);

/// عدّاد الإشعارات غير المقروءة: ValueNotifier عشان البادج بس هو اللي
/// يتعاد بناؤه لما العدد يتغير، مش الصفحة كلها.
final notifUnreadNotifier = ValueNotifier<int>(0);

/// عدّاد طلبات الموافقة المستنية قرارك: بادج على تاب الموافقات نفسه
/// (مش رسالة في الشات). بييجي من hello وأحداث approval/decided/deleted
/// في الـWS (approvals_pending) ومن GET /api/approvals/pending-count.
final approvalsPendingNotifier = ValueNotifier<int>(0);

void setApprovalsPending(dynamic v) {
  if (v == null) return;
  final n = v is num ? v.toInt() : int.tryParse('$v');
  if (n == null) return;
  approvalsPendingNotifier.value = n < 0 ? 0 : n;
}

int _lastNotifSoundAt = 0;

/// صوت إشعار داخل التطبيق من غير أي ملف/حزمة إضافية:
/// SystemSound.alert على iOS/macOS، وclick + اهتزاز خفيف على Android،
/// وclick على Windows. أي فشل صوت بيعدي بهدوء (البادج هو الأساس).
void playNotificationSound() {
  // حدث الإشعار وحدث الموافقة بييجوا ورا بعض لنفس الطلب: صوت واحد بس
  final now = DateTime.now().millisecondsSinceEpoch;
  if (now - _lastNotifSoundAt < 1500) return;
  _lastNotifSoundAt = now;
  try {
    SystemSound.play(SystemSoundType.alert);
  } catch (_) {}
  try {
    HapticFeedback.mediumImpact();
  } catch (_) {}
}

Future<void> setDark(bool dark) async {
  themeNotifier.value = dark ? ThemeMode.dark : ThemeMode.light;
  final p = await SharedPreferences.getInstance();
  await p.setBool('darkMode', dark);
}

Widget themeButton() => ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (_, mode, __) => IconButton(
        tooltip:
            mode == ThemeMode.dark ? t('الوضع النهاري') : t('الوضع الليلي'),
        icon: Icon(mode == ThemeMode.dark
            ? Icons.light_mode_outlined
            : Icons.dark_mode_outlined),
        onPressed: () => setDark(mode != ThemeMode.dark),
      ),
    );

Widget langButton() => ValueListenableBuilder<String>(
      valueListenable: langNotifier,
      builder: (_, v, __) => TextButton.icon(
        onPressed: () => setLang(v == 'ar' ? 'en' : 'ar'),
        icon: const Icon(Icons.language),
        label: Text(v == 'ar' ? 'English' : 'العربية'),
      ),
    );
const _en = <String, String>{
  'Agent صاحب حساب (Muse/Instinct)': 'Account agent (Muse/Instinct)',
  'إرسال': 'Send',
  'إضافة': 'Add',
  'إضافة AI': 'Add AI',
  'إلغاء': 'Cancel',
  'إنشاء': 'Create',
  'إنشاء حساب': 'Create account',
  'إيميل الشخص': 'Person\'s email',
  'ابحث في كل الرسائل…': 'Search all messages…',
  'اتحفظ، اقفل التطبيق وافتحه عشان يتصل بالجديد':
      'Saved. Close and reopen the app to connect to the new server',
  'اختار الـAI اللي في المحادثة': 'Choose the AIs in this conversation',
  'اسم السر (مفتاح OpenAI، باسورد الموقع…)':
      'Secret name (OpenAI key, website password…)',
  'اسم المحادثة': 'Conversation name',
  'اسم النموذج (اختياري)': 'Model name (optional)',
  'اعمل محادثة الأول': 'Create a conversation first',
  'اكتب رسالة… استخدم @ لمنشن AI': 'Write a message… use @ to mention an AI',
  'الإعدادات': 'Settings',
  'الإيميل': 'Email',
  'الاسم': 'Name',
  'الباسورد': 'Password',
  'الجدولة': 'Schedule',
  'الخزنة': 'Vault',
  'الخزنة فاضية، ضيف باسورد أو مفتاح API':
      'Vault is empty. Add a password or API key',
  'الدور (قائد، منفذ، مراجع…)': 'Role (leader, executor, reviewer…)',
  'الرسالة اللي هتتبعت للفريق': 'Message to send to the team',
  'الشاتات': 'Chats',
  'الصلاحية': 'Permission',
  'الظهور والإعدادات': 'Visibility & settings',
  'الـAI': 'AI',
  'القيمة (هتتخفى بعد الحفظ)': 'Value (hidden after saving)',
  'الكل يرد': 'Everyone replies',
  'اللي يتعمله منشن بس': 'Mentioned only',
  'المحادثة': 'Conversation',
  'المزود': 'Provider',
  'الموافقات': 'Approvals',
  'النوع': 'Type',
  'باسورد': 'Password',
  'بحث': 'Search',
  'بيرد دلوقتي…': 'Replying now…',
  'بيشتغل': 'Working',
  'تجريبي': 'Demo',
  'تسجيل خروج': 'Log out',
  'تكرار كل كام دقيقة؟ (فاضي = مرة واحدة)':
      'Repeat every how many minutes? (empty = once)',
  'تمام': 'OK',
  'تمت المشاركة': 'Shared',
  'توكن': 'Token',
  'جدولة': 'Schedule',
  'حذف': 'Delete',
  'حفظ': 'Save',
  'حفظ عنوان السيرفر': 'Save server address',
  'حفظ مشفر': 'Save encrypted',
  'خاص بيا بس': 'Private, only me',
  'دخول': 'Log in',
  'رسالة التوصيل': 'Connection message',
  'رفض': 'Reject',
  'سجل الاستخدام': 'Usage log',
  'سجل النشاط': 'Activity log',
  'سر': 'Secret',
  'سر جديد في الخزنة': 'New vault secret',
  'ظاهر للفريق كله': 'Visible to whole team',
  'على نفس الجهاز: http://localhost:8790 — على الموبايل حط IP الكمبيوتر':
      'Same device: http://localhost:8790 — on mobile use the computer IP',
  'عندي حساب، دخول': 'I have an account, log in',
  'عنوان السيرفر': 'Server address',
  'عنوان المهمة': 'Task title',
  'غير متصل': 'Offline',
  'فريق الـAI': 'AI Team',
  'قائد يوزع الشغل': 'Leader assigns work',
  'كل مساعدينك في شات واحد': 'All your assistants in one chat',
  'لسه ما استخدمش': 'Not used yet',
  'متصل': 'Online',
  'مفيش رصيد': 'No credit',
  'موديل مش متاح': 'Model unavailable',
  'مفتاح مرفوض': 'Key rejected',
  'حد الطلبات': 'Rate limited',
  'خطأ مزود': 'Provider error',
  'اكتب رسالة… @ لمنشن AI — Enter للإرسال، Shift+Enter لسطر جديد':
      'Write a message… @ to mention an AI — Enter to send, Shift+Enter for a new line',
  'محادثة': 'Chat',
  'محادثة جديدة': 'New conversation',
  'مشاركة': 'Share',
  'مشاركة مع شخص': 'Share with a person',
  'مشترك مع ناس معينة': 'Shared with specific people',
  'معنديش حساب، إنشاء حساب': 'I don\'t have an account, sign up',
  'مفتاح API': 'API key',
  'مفتاح API من الخزنة': 'API key from vault',
  'مفعّل': 'Enabled',
  'مفيش AI لسه، ضيف أول واحد': 'No AI yet. Add the first one',
  'مفيش طلبات موافقة': 'No approval requests',
  'مفيش محادثات لسه، اعمل أول محادثة':
      'No conversations yet. Create the first one',
  'مفيش مهام مجدولة': 'No scheduled tasks',
  'مفيش نتائج': 'No results',
  'من غير مفتاح': 'No key',
  'منفذ ومراجع': 'Executor & reviewer',
  'مهمة': 'Task',
  'مهمة مجدولة': 'Scheduled task',
  'موافقة': 'Approve',
  'مين من الـAI يقدر يستخدمه؟': 'Which AIs can use it?',
  'مين يرد؟': 'Who replies?',
  'مين يشوفه؟': 'Who can see it?',
  'نفس الجهاز http://localhost:8790 — موبايل على نفس الشبكة حط IP الكمبيوتر، ومحاكي أندرويد 10.0.2.2':
      'Same device http://localhost:8790 — phone on same network: use computer IP; Android emulator: 10.0.2.2',
  'نموذج API (رد فوري)': 'API model (instant reply)',
  'يشوف بس': 'View only',
  'يشوف ويكلم': 'View & chat',
  'يشوف ويكلم ويكلّف بمهام': 'View, chat & assign tasks',
  'اللغة': 'Language',
  'العربية': 'العربية',
  'English': 'English',
  'خطأ': 'Error',
  'بيكتب…': 'is typing…',
  'إعدادات': 'Settings',
  'سجل استخدام': 'Usage log for',
  'الحساب': 'Account',
  'الوقت': 'Time',
  'الحالة': 'Status',
  'القيمة مخفية • بيستخدمه:': 'Value hidden • Used by:',
  'ولا حد': 'nobody',
  'كل': 'every',
  'دقيقة': 'minutes',
  'شغالة': 'Active',
  'خلصت': 'Done',
  'الإشعارات': 'Notifications',
  'المهام': 'Tasks',
  'مفيش إشعارات': 'No notifications',
  'تعليم الكل كمقروء': 'Mark all as read',
  'غير مقروء': 'Unread',
  'اتنسخ': 'Copied',
  'نسخ': 'Copy',
  'انضمام بكود': 'Join with a code',
  'كود الدعوة': 'Invite code',
  'انضمام': 'Join',
  'تم الانضمام للمحادثة': 'Joined the conversation',
  'أعضاء المحادثة': 'Conversation members',
  'مفيش أعضاء لسه': 'No members yet',
  'دعوة عضو': 'Invite a member',
  'إنشاء كود دعوة': 'Create invite code',
  'ابعت الكود ده للشخص عشان ينضم':
      'Send this code to the person so they can join',
  'رابط الدعوة': 'Invite link',
  'عضو': 'Member',
  'ملاحظات المحادثة': 'Conversation notes',
  'مفيش ملاحظات لسه': 'No notes yet',
  'اكتب ملاحظة…': 'Write a note…',
  'إضافة ملاحظة': 'Add note',
  'ملفات المحادثة': 'Conversation files',
  'مفيش ملفات لسه': 'No files yet',
  'تنزيل': 'Download',
  'رابط التنزيل': 'Download link',
  'تم التنزيل': 'Downloaded',
  'حجم الملف': 'File size',
  'معاينة': 'Preview',
  'إيقاف': 'Stop',
  'إيقاف الرد': 'Stop reply',
  'اتوقف الرد': 'Reply stopped',
  'بالتسلسل واحد ورا التاني': 'Sequential, one after another',
  'مناظرة بين الـAI': 'AI debate',
  'مفيش مهام لسه': 'No tasks yet',
  'مهمة جديدة': 'New task',
  'وصف المهمة': 'Task description',
  'لسه ما بدأتش': 'Not started',
  'قيد التنفيذ': 'In progress',
  'المسؤول عنها': 'Assignee',
  'من غير مسؤول': 'Unassigned',
  'بدون محادثة': 'No conversation',
  'تغيير الباسورد': 'Change password',
  'الباسورد الحالي': 'Current password',
  'الباسورد الجديد': 'New password',
  'تأكيد الباسورد الجديد': 'Confirm new password',
  'الباسورد الجديد مش زي التأكيد':
      'New password does not match the confirmation',
  'اكتب الباسورد الحالي والجديد': 'Enter your current and new password',
  'اتغير الباسورد': 'Password changed',
  'متأكد إنك عايز تسجل خروج؟': 'Are you sure you want to log out?',
  'أيوه، خروج': 'Yes, log out',
  'المزيد': 'More',
  'ابحث عن AI… مثال: DeepSeek': 'Search for an AI… e.g. DeepSeek',
  'المشهورين': 'Popular',
  'نماذج ومزودين API': 'API models & providers',
  'وكلاء برمجة': 'Coding agents',
  'صوت وصورة وفيديو': 'Voice, image & video',
  'منصات وأتمتة': 'Platforms & automation',
  'محلي ومخصص': 'Local & custom',
  'مفتاح أو رسالة ربط': 'API key or connect message',
  'رسالة ربط': 'Connect message',
  'API مخصص': 'Custom API',
  'AI صاحب حساب': 'Account AI',
  'اختار الـAI اللي عايز تضيفه': 'Choose the AI you want to add',
  'هنربطه بخطوة واحدة بس': 'We will connect it in just one step',
  'رجوع': 'Back',
  'الاسم (اختياري)': 'Name (optional)',
  'سيبه فاضي وهنسميه باسم الخدمة': 'Leave empty to use the service name',
  'حط مفتاح API بتاعك هنا': 'Paste your API key here',
  'المفتاح بيتحفظ مشفر في الخزنة تلقائيًا':
      'The key is saved encrypted in the vault automatically',
  'إضافة الـAI': 'Add the AI',
  'إنشاء وتجهيز رسالة الربط': 'Create & prepare connect message',
  'هنعمل الـAI ونجهزلك رسالة واحدة. انسخها وابعتها له في الشات بتاعه، وهو هيتصل بالفريق لوحده.':
      'We will create the AI and prepare one message. Copy it and send it in its chat, and it will connect to the team by itself.',
  'ازاي تحب تربطه؟': 'How do you want to connect it?',
  'بمفتاح API': 'With an API key',
  'برسالة ربط': 'With a connect message',
  'رد فوري من النموذج مباشرة': 'Instant replies straight from the model',
  'ابعت رسالة واحدة لحسابك وهو يتصل':
      'Send one message to your account and it connects',
  'الربط بحساب ChatGPT بيكون عن طريق Codex. لو عايز تربط حسابك ارجع واختار Codex، وهنا الربط بمفتاح API.':
      'Connecting a ChatGPT account is done through Codex. To connect your account, go back and choose Codex; here the connection uses an API key.',
  'متقدم': 'Advanced',
  'عنوان API الأساسي (اختياري)': 'API base URL (optional)',
  'رابط الإيقاظ (اختياري)': 'Wake URL (optional)',
  'أو اختر مفتاح محفوظ في الخزنة': 'Or pick a key saved in the vault',
  'حط مفتاح API الأول، أو اختر مفتاح من الخزنة في المتقدم':
      'Enter an API key first, or pick one from the vault under Advanced',
  'اتضاف': 'Added',
  'انسخ الرسالة دي وابعتها للـAI في الشات بتاعه':
      'Copy this message and send it to the AI in its chat',
  'نسخ رسالة الربط': 'Copy connect message',
  'مفيش AI بالاسم ده': 'No AI with that name',
  'جرّب اسم تاني، أو استخدم API مخصص': 'Try another name, or use a custom API',
  'استخدم API مخصص': 'Use a custom API',
  'عنوان السيرفر (متقدم)': 'Server address (advanced)',
  'سجل دخولك عشان تكمل': 'Log in to continue',
  'اعمل حسابك في ثواني': 'Create your account in seconds',
  'المهام والخزنة والجدولة وكل حاجة تانية':
      'Tasks, vault, schedule and everything else',
  'تابع شغل الفريق': "Track the team's work",
  'مفاتيح وباسوردات مشفرة': 'Encrypted keys & passwords',
  'رسائل ومهام في وقتها': 'Messages & tasks on time',
  'طلبات مستنية موافقتك': 'Requests waiting for your approval',
  'ليه الموافقات مفيدة؟ قبل أي خطوة مهمة أو حساسة — زي النشر أو الحذف أو الدفع أو تغيير حاجة في حساب — المساعد بيوقف ويطلب إذنك هنا الأول بدل ما ينفذ على طول. كده إنت اللي بتقرر: توافق فيكمل، أو ترفض فيقف. والرقم اللي بيظهر على تاب الموافقات هو عدد الطلبات المستنية قرارك.':
      'Why approvals help: before any important or sensitive step — like publishing, deleting, paying, or changing something in an account — the assistant pauses and asks for your permission here first instead of acting right away. You decide: approve and it continues, reject and it stops. The number on the Approvals tab is how many requests are waiting for your decision.',
  'دور في كل الرسائل': 'Search all messages',
  'الحساب والسيرفر واللغة': 'Account, server & language',
  'ابدأ في 3 خطوات': 'Get started in 3 steps',
  'ضيف AI من القائمة': 'Add an AI from the list',
  'اربطه بمفتاح API أو رسالة ربط واحدة':
      'Connect it with an API key or one connect message',
  'ابدأ شات وكلم فريقك كله في مكان واحد':
      'Start a chat and talk to your whole team in one place',
  'مستني الربط': 'Waiting to connect',
  'محتاج مفتاح': 'Needs a key',
  'ابحث في الشاتات…': 'Search chats…',
  'اجتماع فريق': 'Team meeting',
  'مراجعة وتنفيذ': 'Review & execute',
  'عصف ذهني': 'Brainstorm',
  'سؤال سريع': 'Quick question',
  'قوالب جاهزة': 'Ready templates',
  'هيرد عليك مباشرة بمفتاح API بتاعك.':
      'It will reply directly using your API key.',
  'اختار الطريقة الأسهل ليك.': 'Pick whichever way is easier for you.',
  'تجريبي للتجربة من غير أي ربط.':
      'A demo for trying things out, no connection needed.',
  'المظهر': 'Appearance',
  'الوضع الليلي': 'Dark mode',
  'الوضع النهاري': 'Light mode',
  'تعديل': 'Edit',
  'متأكد إنك عايز تحذف؟': 'Are you sure you want to delete this?',
  'أيوه، احذف': 'Yes, delete',
  'اتحذف': 'Deleted',
  'اتحفظ': 'Saved',
  'تعديل المحادثة': 'Edit conversation',
  'تعديل المهمة': 'Edit task',
  'تعديل الملاحظة': 'Edit note',
  'تعديل الجدولة': 'Edit schedule',
  'تعديل السر': 'Edit secret',
  'تعديل الـAI': 'Edit AI',
  'إعادة تسمية الملف': 'Rename file',
  'اسم الملف': 'File name',
  'القيمة الجديدة (سيبها فاضية لو مش هتغيرها)':
      'New value (leave empty to keep it)',
  'مفعّلة': 'Enabled',
  'مالك': 'Owner',
  'أدمن': 'Admin',
  'إزالة العضو': 'Remove member',
  'تغيير الدور': 'Change role',
  'إضافة عضو بالإيميل': 'Add member by email',
  'نسخ الكود': 'Copy code',
  'نسخ الرابط': 'Copy link',
  'مشاركة الدعوة': 'Share invite',
  'اتنسخ نص الدعوة، الصقه في أي مكان عشان تشاركه':
      'Invite text copied — paste it anywhere to share',
  'انضم لمحادثة فريق الـAI': 'Join my AI Team conversation',
  'الصق الكود أو رابط الدعوة': 'Paste the code or invite link',
  'النموذج': 'Model',
  'النموذج الافتراضي الصحيح': 'Correct default model',
  'سيبه زي ما هو إلا لو متأكد من اسم نموذج تاني عند المزود':
      'Leave it as is unless you are sure of another model name at the provider',
  'تحذير: النموذج ده مش الافتراضي للخدمة دي، والمزود ممكن يرفضه ويرجع خطأ. اتأكد من الاسم من حسابك عند المزود.':
      'Warning: this is not the default model for this service, and the provider may reject it. Check the name in your provider account.',
  'الخدمة دي ملهاش نموذج افتراضي، لازم تكتب اسم النموذج من حسابك عند المزود':
      'This service has no default model — enter the model name from your provider account',
  'اسم النموذج شكله غلط (فيه مسافات)، انسخه زي ما هو من عند المزود':
      'The model name looks wrong (it has spaces) — copy it exactly from the provider',
  'اختبار الاتصال': 'Test connection',
  'مفتاح API جديد (اختياري، سيبه فاضي لو مش هتغيره)':
      'New API key (optional, leave empty to keep it)',
  'مش قادر أوصل للسيرفر، اتأكد إنه شغال وإن عنوانه صح في الإعدادات':
      'Cannot reach the server — make sure it is running and its address is correct in Settings',
  'بيانات الدخول أو المفتاح غلط، راجعهم وحاول تاني':
      'Wrong credentials or key — check them and try again',
  'المزود رفض النموذج ده، راجع اسم النموذج أو ارجع للنموذج الافتراضي':
      'The provider rejected this model — check the model name or go back to the default',
  'طلبات كتير بسرعة، استنى شوية وحاول تاني':
      'Too many requests — wait a bit and try again',
  'مالكش صلاحية تعمل كده': 'You do not have permission to do that',
  'الحاجة دي مش موجودة أو اتحذفت': 'This item does not exist or was deleted',
  'حصل خطأ، حاول تاني': 'Something went wrong, please try again',
  'اسم الـAI': 'AI name',
  'مشاركة المحادثة': 'Share conversation',
  'دعوة': 'Invite',
  '، ': ', ',
  'عنوان السيرفر (IP الكمبيوتر)': 'Server address (computer IP)',
  'حط IP الكمبيوتر اللي شغال عليه السيرفر، ولازم الموبايل والكمبيوتر يكونوا على نفس شبكة الواي فاي':
      'Enter the IP of the computer running the server — phone and computer must be on the same Wi-Fi network',
  'فحص الاتصال': 'Check connection',
  'بيفحص الاتصال…': 'Checking connection…',
  'الاتصال تمام، السيرفر واصل': 'Connected — the server is reachable',
  'العنوان بيرد بس مش متأكد إنه سيرفر فريق الـAI، راجع الـIP والبورت':
      'That address responds but may not be the AI Team server — check the IP and port',
  'اكتب عنوان السيرفر الأول، مثال: http://192.168.1.10:8790':
      'Enter the server address first, e.g. http://192.168.1.10:8790',
  'اكتب عنوان السيرفر الأول، مثال: http://localhost:8790':
      'Enter the server address first, e.g. http://localhost:8790',
  'localhost مش هيشتغل على الموبايل، حط IP الكمبيوتر على نفس الواي فاي، مثال: http://192.168.1.10:8790':
      'localhost will not work on the phone — use the computer IP on the same Wi-Fi, e.g. http://192.168.1.10:8790',
  'عنوان السيرفر شكله غلط، اكتبه زي المثال: http://192.168.1.10:8790':
      'The server address looks wrong — write it like this example: http://192.168.1.10:8790',
  'مش قادر أوصل للسيرفر. راجع: عنوان الـIP صح؟ السيرفر شغال على الكمبيوتر؟ الموبايل والكمبيوتر على نفس شبكة الواي فاي؟':
      'Cannot reach the server. Check: is the IP address correct? Is the server running on the computer? Are the phone and computer on the same Wi-Fi network?',
  'سجل بنفس الحساب على نفس السيرفر وهتلاقي نفس بياناتك على كل أجهزتك':
      'Log in with the same account on the same server and you will see the same data on all your devices',
  'النفق/البوابة رجّع خطأ والسيرفر نفسه مش واصل دلوقتي. جرّب تاني بعد شوية، أو استخدم عنوان localhost على نفس الجهاز أو العنوان المنشور الصحيح من الإعدادات':
      'The tunnel/gateway returned an error and the server itself is not reachable right now. Try again in a bit, or use the localhost address on the same device or the correct published address in Settings',
  'عنوان السيرفر اختياري: سيبه فاضي وهنستخدم الافتراضي اللي ظاهر، أو حط IP الكمبيوتر أو العنوان المنشور (النفق). على الموبايل localhost معناه الموبايل نفسه':
      'Server address is optional: leave it empty to use the default shown, or enter the computer IP or the published (tunnel) address. On a phone, localhost means the phone itself',
  'بيتبعت…': 'Sending…',
  'ما اتبعتش': 'Not sent',
  'إعادة المحاولة': 'Retry',
  'رفع ملف': 'Upload file',
  'ارفع أي ملف بأي حجم': 'Upload any file, any size',
  'بيترفع…': 'Uploading…',
  'اترفع الملف': 'File uploaded',
  'إلغاء الرفع': 'Cancel upload',
  'اتلغى الرفع': 'Upload cancelled',
  'تسجيل صوتي': 'Voice dictation',
  'وقف التسجيل': 'Stop recording',
  'بيسمع… اتكلم، وبعدين وقّف ودوس إرسال بنفسك':
      'Listening… speak, then stop and press Send yourself',
  'المايك/التعرف على الكلام مش متاح أو الإذن مرفوض. فعّل إذن المايك والتعرف على الكلام من إعدادات الجهاز وحاول تاني':
      'Microphone/speech recognition is unavailable or permission was denied. Enable microphone and speech recognition permission in device settings and try again',
  'حصل خطأ في التعرف على الكلام، حاول تاني':
      'Speech recognition hit an error, please try again',
  'المفتاح محفوظ — لسه ما اتختبرش': 'Key saved — not tested yet',
  'آخر اختبار': 'Last test',
  'اتضاف بنجاح، وبيختبر الاتصال دلوقتي…':
      'Added successfully, testing the connection now…',
  'نتيجة اختبار الاتصال': 'Connection test result',
  'الإنشاء نجح ومش هيتكرر، ودي نتيجة الاختبار:':
      'Creation succeeded and will not be duplicated. Test result:',
  'متصل — الاختبار نجح': 'Connected — test passed',
  'بيختبر الاتصال…': 'Testing connection…',
  'الاختبار ما نجحش': 'The test did not pass',
  'تمام، كمّل': 'OK, continue',
  'لو النفق وقع وقت الإنشاء، دوس إضافة تاني بنفس البيانات — هنستخدم نفس مفتاح منع التكرار فمش هيتعمل مرتين':
      'If the tunnel dropped during creation, press Add again with the same data — we reuse the same idempotency key so it will not be created twice',
  'من غير اتصال — بنعرض آخر نسخة محفوظة وبنحاول نتصل تاني':
      'Offline — showing the last saved copy and reconnecting',
  'اتحفظ وبيتصل بالعنوان الجديد دلوقتي':
      'Saved — connecting to the new address now',
  'صورة الجروب': 'Group photo',
  'تغيير صورة الجروب': 'Change group photo',
  'اتغيرت صورة الجروب': 'Group photo updated',
  'اختار صورة': 'Choose a photo',
  'آخر تشغيل': 'Last run',
  'الكل': 'All',
  'جداول الـAI والفريق': 'AI & team schedules',
  'بيترفع الصورة…': 'Uploading photo…',
  'رد': 'Reply',
  'الرد على': 'Replying to',
  'إلغاء الرد': 'Cancel reply',
  'تثبيت الرسالة': 'Pin message',
  'إلغاء التثبيت': 'Unpin',
  'رسالة مثبتة': 'Pinned message',
  'اتثبتت الرسالة': 'Message pinned',
  'اتلغى تثبيت الرسالة': 'Message unpinned',
  'الرسالة الأصلية مش موجودة في الشات ده':
      'The original message is not in this chat',
  'مرفق': 'Attachment',
  'صورة': 'Photo',
  'ملف': 'File',
  'اختار ملف': 'Choose a file',
  'هيتبعت لما تدوس إرسال': 'Will be sent when you press Send',
  'شيل المرفق': 'Remove attachment',
  'الكل يرد (@all)': 'Everyone replies (@all)',
  'لغة التسجيل الصوتي': 'Voice dictation language',
  'عربي': 'Arabic',
  'اسم المستخدم': 'Username',
  'اكتب اسم المستخدم والباسورد': 'Enter a username and password',
  'اكتب اسم السر وقيمته': 'Enter a secret name and value',
  'اكتب اسم السر': 'Enter a secret name',
  'ذاكرة الـAI': 'AI memory',
  'الذاكرة': 'Memory',
  'مفيش ذاكرة لسه، ضيف أول معلومة يفتكرها الـAI ده':
      'No memory yet — add the first thing this AI should remember',
  'معلومة جديدة يفتكرها…': 'Something new to remember…',
  'إضافة للذاكرة': 'Add to memory',
  'تعديل الذاكرة': 'Edit memory',
  'اتضافت للذاكرة': 'Added to memory',
  'افتح الشات': 'Open chat',
  'نسخ النص': 'Copy text',
};
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final p = await SharedPreferences.getInstance();
  langNotifier.value = p.getString('lang') ?? 'ar';
  themeNotifier.value =
      (p.getBool('darkMode') ?? false) ? ThemeMode.dark : ThemeMode.light;
  runApp(const AiTeamApp());
}

// ألوان الهوية: كريمي دافي، برتقالي أساسي، أخضر مزرق ثانوي
const kCream = Color(0xFFFFF6EA);
const kCreamDeep = Color(0xFFFFEEDD);
const kOrange = Color(0xFFE86A17);
const kTeal = Color(0xFF0E7C86);
const kInk = Color(0xFF2E2118);
const kLine = Color(0xFFF0DFC9);

/// ثيم عصري: أبيض دافي نهارًا، أسود دافي ليلًا، برتقالي Egtrending أساسي
ThemeData appTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: kOrange,
    brightness: brightness,
  ).copyWith(
    primary: kOrange,
    onPrimary: Colors.white,
    secondary: kTeal,
    onSecondary: Colors.white,
    surface: dark ? const Color(0xFF1B1713) : const Color(0xFFFFFBF5),
    onSurface: dark ? const Color(0xFFF5EDE3) : kInk,
    surfaceContainerHighest:
        dark ? const Color(0xFF2A231C) : const Color(0xFFFFEEDD),
    outlineVariant: dark ? const Color(0xFF3A3128) : kLine,
  );
  final radius = BorderRadius.circular(16);
  final border = scheme.outlineVariant;
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor:
        dark ? const Color(0xFF12100D) : const Color(0xFFFFF8EF),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF171310) : const Color(0xFFFFF8EF),
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
          color: scheme.onSurface, fontSize: 18, fontWeight: FontWeight.bold),
    ),
    cardTheme: CardThemeData(
      color: dark ? const Color(0xFF1E1914) : Colors.white,
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: border),
      ),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF211B15) : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
          borderRadius: radius, borderSide: BorderSide(color: border)),
      enabledBorder: OutlineInputBorder(
          borderRadius: radius, borderSide: BorderSide(color: border)),
      focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: const BorderSide(color: kOrange, width: 1.6)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: radius),
        side: BorderSide(color: border),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF171310) : const Color(0xFFFFEEDD),
      indicatorColor: dark ? const Color(0xFF4A2E14) : const Color(0xFFFFD9B3),
      height: 66,
      labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
      labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: kOrange,
      foregroundColor: Colors.white,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF33291E) : const Color(0xFF3A2A1C),
      contentTextStyle: const TextStyle(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: DividerThemeData(color: border),
    expansionTileTheme: const ExpansionTileThemeData(
      shape: Border(),
      collapsedShape: Border(),
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.only(bottom: 8),
    ),
    popupMenuTheme: PopupMenuThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: BorderSide(color: border),
    ),
  );
}

/// لوجو التطبيق الداخلي: assets/logo.png شفاف، من غير الحتة البيضاء
/// أو إطار أو قصّ أبيض حوالينه، في الليلي والنهاري.
class AiTeamLogo extends StatelessWidget {
  final double size;
  const AiTeamLogo({super.key, this.size = 64});
  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/logo.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, __, ___) =>
            Icon(Icons.forum_outlined, size: size * 0.8, color: kOrange),
      );
}

class AiTeamApp extends StatelessWidget {
  const AiTeamApp({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
        valueListenable: themeNotifier,
        builder: (_, mode, __) => MaterialApp(
          title: 'AI Team',
          debugShowCheckedModeBanner: false,
          theme: appTheme(Brightness.light),
          darkTheme: appTheme(Brightness.dark),
          themeMode: mode,
          builder: (context, child) => ValueListenableBuilder<String>(
            valueListenable: langNotifier,
            child: child,
            builder: (_, lang, child) => Directionality(
              textDirection:
                  lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
          home: const BootPage(),
        ),
      );
}

// ---------- عنوان السيرفر: موبايل غير ديسكتوب ----------
// على الموبايل localhost معناه الموبايل نفسه، فالسيرفر لازم يكون IP
// الكمبيوتر على نفس الواي فاي. على الديسكتوب localhost هو الصح.
// البيانات كلها على السيرفر (نفس الحساب + نفس السيرفر = نفس البيانات
// على أي جهاز)؛ اللي بيتحفظ على الجهاز بس: التوكن وعنوان السيرفر
// واللغة والثيم.
bool get isMobilePlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

const kDefaultServerPort = 8790;
const kMobileServerExample = 'http://192.168.1.10:8790';
const kDesktopServerDefault = 'http://localhost:8790';

/// الافتراضي الواضح القابل للتعديل لما العنوان فاضي: الديسكتوب على نفس
/// الجهاز localhost، والموبايل مثال IP على نفس الشبكة (يغيّره المستخدم
/// لـIP كمبيوتره أو للعنوان المنشور/النفق). العنوان اختياري ومش بيمنع
/// الاتصال أبدًا، وأي عنوان منشور (https/نفق) مقبول زي ما هو.
String get defaultServerUrl =>
    isMobilePlatform ? kMobileServerExample : kDesktopServerDefault;

String effectiveServerUrl(String input) {
  final normalized = normalizeServerUrl(input);
  return normalized.isEmpty ? defaultServerUrl : normalized;
}

/// عناوين النفق loca.lt محتاجة الهيدر ده عشان ما ترجعش صفحة تذكير/502
bool isTunnelUrl(String url) {
  final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
  return host == 'loca.lt' || host.endsWith('.loca.lt');
}

Map<String, String> tunnelHeadersFor(String url) =>
    isTunnelUrl(url) ? const {'bypass-tunnel-reminder': 'true'} : const {};

int lastGatewayStatus = 502;

bool isGatewayStatus(int status) =>
    status == 502 || status == 503 || status == 504;

/// رسالة واضحة لخطأ النفق/البوابة بدل رسالة عامة
String gatewayMessage(int status) =>
    '${t('النفق/البوابة رجّع خطأ والسيرفر نفسه مش واصل دلوقتي. جرّب تاني بعد شوية، أو استخدم عنوان localhost على نفس الجهاز أو العنوان المنشور الصحيح من الإعدادات')} ($status)';

/// معرّف فريد للعميل: client_id للرسائل وIdempotency-Key للإنشاء،
/// عشان إعادة المحاولة بعد 502 ما تكررش الرسالة/الـAI.
String newClientId() {
  final r = Random.secure();
  final hex = List.generate(
          4, (_) => r.nextInt(0x100000000).toRadixString(16).padLeft(8, '0'))
      .join();
  return '${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}-$hex';
}

String formatBytes(num bytes) {
  if (bytes < 1024) return '${bytes.round()} B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

bool _isLocalOrPrivateHost(String host) {
  final h = host.toLowerCase();
  if (h == 'localhost' || h.endsWith('.local') || !h.contains('.')) {
    return true;
  }
  final parts = h.split('.').map(int.tryParse).toList();
  if (parts.length != 4 || parts.any((v) => v == null)) return false;
  final a = parts[0]!, b = parts[1]!;
  return a == 10 ||
      a == 127 ||
      (a == 192 && b == 168) ||
      (a == 172 && b >= 16 && b <= 31) ||
      (a == 169 && b == 254);
}

bool isLocalhostUrl(String url) {
  final host = Uri.tryParse(normalizeServerUrl(url))?.host.toLowerCase();
  return host == 'localhost' ||
      host == '127.0.0.1' ||
      host == '::1' ||
      host == '0.0.0.0';
}

/// تطبيع عنوان السيرفر: يزود http:// لو ناقصة، يشيل الـslash اللي في
/// الآخر، ويزود البورت الافتراضي 8790 لو العنوان محلي/خاص ومن غير بورت.
/// أمثلة: "192.168.1.10" و"192.168.1.10:8790/" و"http://192.168.1.10"
/// كلهم يبقوا "http://192.168.1.10:8790".
String normalizeServerUrl(String input) {
  var v = input.trim().replaceAll(RegExp(r'\s+'), '');
  if (v.isEmpty) return '';
  if (v.startsWith('//')) {
    v = 'http:$v';
  } else if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(v)) {
    v = 'http://$v';
  }
  v = v.replaceAll(RegExp(r'/+$'), '');
  final uri = Uri.tryParse(v);
  if (uri == null || uri.host.isEmpty) return v;
  final path = uri.path.replaceAll(RegExp(r'/+$'), '');
  final port = uri.hasPort
      ? uri.port
      : (_isLocalOrPrivateHost(uri.host) ? kDefaultServerPort : null);
  return Uri(
    scheme: uri.scheme.toLowerCase(),
    host: uri.host.toLowerCase(),
    port: port,
    path: path.isEmpty ? null : path,
  ).toString().replaceAll(RegExp(r'/+$'), '');
}

bool isValidServerUrl(String url) {
  final uri = Uri.tryParse(normalizeServerUrl(url));
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty &&
      (!uri.hasPort || (uri.port > 0 && uri.port <= 65535));
}

/// رسالة واحدة مفهومة لما السيرفر ما يوصلش، بدل ClientException خام
String serverUnreachableMessage() => t(
    'مش قادر أوصل للسيرفر. راجع: عنوان الـIP صح؟ السيرفر شغال على الكمبيوتر؟ الموبايل والكمبيوتر على نفس شبكة الواي فاي؟');

enum ServerCheck {
  ok,
  unreachable,
  unconfirmed,
  invalid,
  localhostOnMobile,
  gateway
}

/// فحص اتصال قبل الدخول عن طريق /api/health من غير ما نحتاج تسجيل دخول.
/// العنوان الفاضي بيستخدم الافتراضي الواضح، وأي عنوان منشور/نفق مقبول
/// (مع bypass-tunnel-reminder لعناوين loca.lt) وإعادة محاولة عند 502.
/// unconfirmed معناها العنوان رد بس مش متأكد إنه سيرفرنا، وgateway معناها
/// النفق/البوابة رد 502/503/504 والسيرفر نفسه مش واصل.
Future<ServerCheck> checkServer(String rawAddress) async {
  final url = effectiveServerUrl(rawAddress);
  if (!isValidServerUrl(url)) return ServerCheck.invalid;
  for (var attempt = 0; attempt < 2; attempt++) {
    try {
      final r = await http
          .get(Uri.parse('$url/api/health'), headers: tunnelHeadersFor(url))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode == 200) return ServerCheck.ok;
      if (isGatewayStatus(r.statusCode)) {
        lastGatewayStatus = r.statusCode;
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 700));
          continue;
        }
        return ServerCheck.gateway;
      }
      return ServerCheck.unconfirmed;
    } catch (_) {
      if (attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        continue;
      }
      return ServerCheck.unreachable;
    }
  }
  return ServerCheck.unreachable;
}

/// خطأ API برسالة مفهومة وكود حالة (لو السيرفر رد) عشان نفرّق بين
/// "بيانات دخول غلط" و"السيرفر مش واصل" و"النفق رجّع 502"
class ApiException implements Exception {
  final String message;
  final int? status;
  const ApiException(this.message, [this.status]);
  @override
  String toString() => message;
}

/// عميل الـAPI: عنوان السيرفر والتوكن محفوظين على الجهاز.
/// إعادة محاولة آمنة عند 502/503/504 لطلبات GET وللإنشاء اللي معاه
/// Idempotency-Key/client_id، فالتكرار ما يعملش نسخة تانية.
class Api {
  String baseUrl = defaultServerUrl;
  String? token;
  Map<String, dynamic>? user;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    // فاضي = الافتراضي الواضح القابل للتعديل، وأي عنوان محفوظ (IP أو
    // منشور/نفق أو حتى localhost على موبايل باختيار المستخدم) يفضل زي ما هو.
    baseUrl = effectiveServerUrl(p.getString('baseUrl') ?? '');
    token = p.getString('token');
  }

  /// حفظ عنوان السيرفر بس، من غير ما نلمس التوكن
  Future<void> saveBaseUrl() async {
    final before = baseUrl;
    baseUrl = effectiveServerUrl(baseUrl);
    final p = await SharedPreferences.getInstance();
    await p.setString('baseUrl', baseUrl);
    if (before != baseUrl) serverEpochNotifier.value++;
  }

  Future<void> save() async {
    await saveBaseUrl();
    final p = await SharedPreferences.getInstance();
    if (token == null) {
      await p.remove('token');
    } else {
      await p.setString('token', token!);
    }
  }

  Map<String, String> _headers({bool json = true, String? idempotencyKey}) => {
        if (json) 'content-type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
        if (idempotencyKey != null) 'Idempotency-Key': idempotencyKey,
        ...tunnelHeadersFor(baseUrl),
      };

  Future<dynamic> _call(
    Future<http.Response> Function() send, {
    bool retryable = false,
    int attempts = 3,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    baseUrl = effectiveServerUrl(baseUrl);
    if (!isValidServerUrl(baseUrl)) {
      throw ApiException(serverUnreachableMessage());
    }
    final maxAttempts = retryable ? attempts : 1;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      http.Response r;
      try {
        r = await send().timeout(timeout);
      } catch (_) {
        // فشل شبكة: إعادة واحدة بس للطلبات الآمنة، وبعدين رسالة مفهومة
        if (retryable && attempt == 1 && maxAttempts > 1) {
          await Future<void>.delayed(const Duration(milliseconds: 600));
          continue;
        }
        throw ApiException(serverUnreachableMessage());
      }
      dynamic data;
      try {
        data = r.body.isEmpty ? null : jsonDecode(r.body);
      } catch (_) {
        data = null;
      }
      if (r.statusCode >= 400) {
        if (isGatewayStatus(r.statusCode) && attempt < maxAttempts) {
          await Future<void>.delayed(Duration(milliseconds: 700 * attempt));
          continue;
        }
        throw ApiException(friendlyApiError(r.statusCode, data), r.statusCode);
      }
      return data;
    }
    throw ApiException(serverUnreachableMessage());
  }

  Future<dynamic> get(String path, {bool retryable = true}) =>
      _call(() => http.get(Uri.parse('$baseUrl$path'), headers: _headers()),
          retryable: retryable);
  Future<dynamic> post(String path, Map<String, dynamic> body,
          {bool retryable = false,
          String? idempotencyKey,
          Duration timeout = const Duration(seconds: 30)}) =>
      _call(
          () => http.post(Uri.parse('$baseUrl$path'),
              headers: _headers(idempotencyKey: idempotencyKey),
              body: jsonEncode(body)),
          retryable: retryable,
          timeout: timeout);
  Future<dynamic> patch(String path, Map<String, dynamic> body,
          {bool retryable = false}) =>
      _call(
          () => http.patch(Uri.parse('$baseUrl$path'),
              headers: _headers(), body: jsonEncode(body)),
          retryable: retryable);
  Future<dynamic> put(String path, Map<String, dynamic> body,
          {bool retryable = false}) =>
      _call(
          () => http.put(Uri.parse('$baseUrl$path'),
              headers: _headers(), body: jsonEncode(body)),
          retryable: retryable);
  Future<dynamic> delete(String path, {bool retryable = false}) =>
      _call(() => http.delete(Uri.parse('$baseUrl$path'), headers: _headers()),
          retryable: retryable);

  /// تنزيل خام (ملفات) بنفس التوكن وهيدر النفق
  Future<http.Response> rawGetUrl(String url) => http.get(Uri.parse(url),
      headers: {..._headers(json: false), ...tunnelHeadersFor(url)});

  /// رفع ملف خام بأي حجم: POST /api/files/raw?conversation_id=&name=
  /// جسم octet-stream بيتبعت stream من الملف نفسه (مش بيتحمل في الذاكرة)
  /// مع تقدم حقيقي بالبايتات اللي اتبعتت فعلًا.
  Future<dynamic> uploadRaw({
    required int conversationId,
    required PlatformFile file,
    void Function(int sent, int? total)? onProgress,
    http.Client? client,
  }) async {
    baseUrl = effectiveServerUrl(baseUrl);
    final total = file.lengthSync() ?? await file.length();
    final uri = Uri.parse('$baseUrl/api/files/raw'
        '?conversation_id=$conversationId'
        '&name=${Uri.encodeQueryComponent(file.name)}');
    final req = http.StreamedRequest('POST', uri)
      ..headers.addAll({
        'content-type': 'application/octet-stream',
        if (token != null) 'Authorization': 'Bearer $token',
        ...tunnelHeadersFor(baseUrl),
      });
    if (total != null) req.contentLength = total;
    Stream<List<int>> counted() async* {
      var sent = 0;
      await for (final chunk in file.readAsByteStream()) {
        sent += chunk.length;
        onProgress?.call(sent, total);
        yield chunk;
      }
    }

    unawaited(() async {
      try {
        await req.sink.addStream(counted());
        await req.sink.close();
      } catch (e) {
        req.sink.addError(e);
      }
    }());
    final ownClient = client == null;
    final c = client ?? http.Client();
    try {
      final streamed = await c.send(req);
      final r = await http.Response.fromStream(streamed)
          .timeout(const Duration(minutes: 3));
      dynamic data;
      try {
        data = r.body.isEmpty ? null : jsonDecode(r.body);
      } catch (_) {
        data = null;
      }
      if (r.statusCode >= 400) {
        throw ApiException(friendlyApiError(r.statusCode, data), r.statusCode);
      }
      onProgress?.call(total ?? 0, total);
      return data;
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(serverUnreachableMessage());
    } finally {
      if (ownClient) c.close();
    }
  }

  /// رفع صورة الجروب خام: POST /api/conversations/:id/photo?name=
  /// جسم الصورة نفسه (octet-stream) stream من الملف، ويرجع رابط الصورة
  /// من رد السيرفر بأي اسم حقل معروف (photo_url/photo/image_url/...).
  Future<String?> uploadConversationPhoto({
    required int conversationId,
    required PlatformFile file,
  }) async {
    baseUrl = effectiveServerUrl(baseUrl);
    final total = file.lengthSync() ?? await file.length();
    final uri = Uri.parse('$baseUrl/api/conversations/$conversationId/photo'
        '?name=${Uri.encodeQueryComponent(file.name)}');
    final ext = file.name.split('.').last.toLowerCase();
    final mime = switch (ext) {
      'png' => 'image/png',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      'heif' => 'image/heif',
      _ => 'image/jpeg',
    };
    final req = http.StreamedRequest('POST', uri)
      ..headers.addAll({
        'content-type': mime,
        if (token != null) 'Authorization': 'Bearer $token',
        ...tunnelHeadersFor(baseUrl),
      });
    if (total != null) req.contentLength = total;
    unawaited(() async {
      try {
        await req.sink.addStream(file.readAsByteStream());
        await req.sink.close();
      } catch (e) {
        req.sink.addError(e);
      }
    }());
    final client = http.Client();
    try {
      final streamed = await client.send(req);
      final r = await http.Response.fromStream(streamed)
          .timeout(const Duration(minutes: 2));
      dynamic data;
      try {
        data = r.body.isEmpty ? null : jsonDecode(r.body);
      } catch (_) {
        data = null;
      }
      if (r.statusCode >= 400) {
        throw ApiException(friendlyApiError(r.statusCode, data), r.statusCode);
      }
      return photoUrlFrom(data);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(serverUnreachableMessage());
    } finally {
      client.close();
    }
  }

  String absoluteUrl(String pathOrUrl) => pathOrUrl.startsWith('http')
      ? pathOrUrl
      : '$baseUrl${pathOrUrl.startsWith('/') ? '' : '/'}$pathOrUrl';

  String get wsUrl =>
      '${effectiveServerUrl(baseUrl).replaceFirst('http', 'ws')}/ws?token=${Uri.encodeQueryComponent(token ?? '')}';
}

final api = Api();

/// كاش الشات على الجهاز (SharedPreferences) عشان الشات يفضل موجود بعد
/// الخروج/قفل التطبيق ويرجع يتصل لوحده. من غير أي أسرار: قوائم بيضاء
/// بس (لا مفاتيح ولا توكنات ولا أكواد دعوة ولا secret_id).
class ChatCache {
  static const _prefix = 'v7_cache_';
  static const _draftPrefix = 'v7_draft_';

  static Map<String, dynamic> _pick(
          Map<dynamic, dynamic> m, List<String> keys) =>
      {
        for (final k in keys)
          if (m.containsKey(k)) k: m[k]
      };

  static List<Map<String, dynamic>> _pickList(
          List<dynamic> items, List<String> keys, int cap) =>
      [
        for (final it in items.take(cap))
          if (it is Map) _pick(it, keys),
      ];

  static Future<void> saveHome({
    required List<dynamic> conversations,
    required List<dynamic> agents,
    Map<String, dynamic>? user,
  }) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
          '${_prefix}conversations',
          jsonEncode(_pickList(
              conversations,
              [
                'id',
                'title',
                'template',
                'agent_ids',
                'unread_count',
                'photo_url',
                'photo',
                'image_url',
                'avatar_url'
              ],
              100)));
      await p.setString(
          '${_prefix}agents',
          jsonEncode(_pickList(
              agents,
              [
                'id',
                'name',
                'role',
                'service',
                'provider',
                'type',
                'model',
                'visibility',
                'enabled',
                'status',
                'health',
                'connection_state',
                'last_test_at',
                'permission',
              ],
              200)));
      if (user != null) {
        await p.setString(
            '${_prefix}user', jsonEncode(_pick(user, ['id', 'name', 'email'])));
      }
    } catch (_) {}
  }

  static Future<(List<dynamic>, List<dynamic>, Map<String, dynamic>?)>
      loadHome() async {
    try {
      final p = await SharedPreferences.getInstance();
      List<dynamic> decodeList(String key) {
        final raw = p.getString(key);
        if (raw == null || raw.isEmpty) return [];
        final v = jsonDecode(raw);
        return v is List ? v : [];
      }

      Map<String, dynamic>? user;
      final rawUser = p.getString('${_prefix}user');
      if (rawUser != null && rawUser.isNotEmpty) {
        final v = jsonDecode(rawUser);
        if (v is Map) user = Map<String, dynamic>.from(v);
      }
      return (
        decodeList('${_prefix}conversations'),
        decodeList('${_prefix}agents'),
        user
      );
    } catch (_) {
      return (<dynamic>[], <dynamic>[], null);
    }
  }

  static Future<void> saveMessages(int convId, List<dynamic> messages) async {
    try {
      final p = await SharedPreferences.getInstance();
      final tail = messages.length > 200
          ? messages.sublist(messages.length - 200)
          : messages;
      // نشيل بايتات المعاينة المحلية (_bytes) قبل الحفظ: كبيرة ومش JSON
      final cleanTail = [
        for (final m in tail)
          if (m is Map)
            {
              ...m,
              if (m['attachments'] is List)
                'attachments': [
                  for (final a in m['attachments'] as List)
                    if (a is Map)
                      {for (final e in a.entries) if (e.key != '_bytes') e.key: e.value},
                ],
            }
          else
            m,
      ];
      await p.setString(
          '${_prefix}messages_$convId',
          jsonEncode(_pickList(
              cleanTail,
              [
                'id',
                'conversation_id',
                'sender_type',
                'sender_name',
                'agent_id',
                'sender_id',
                'text',
                'created_at',
                'client_id',
                '_pending',
                '_failed',
                'file_id',
                'file_name',
                'reply_to_id',
                'reply_to',
                'pinned_at',
                'attachments',
                'attachment_ids',
              ],
              200)));
    } catch (_) {}
  }

  static Future<List<dynamic>> loadMessages(int convId) async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString('${_prefix}messages_$convId');
      if (raw == null || raw.isEmpty) return [];
      final v = jsonDecode(raw);
      return v is List ? v : [];
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveUser(Map<String, dynamic>? user) async {
    if (user == null) return;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
          '${_prefix}user', jsonEncode(_pick(user, ['id', 'name', 'email'])));
    } catch (_) {}
  }

  static Future<void> saveDraft(int convId, String text) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (text.trim().isEmpty) {
        await p.remove('$_draftPrefix$convId');
      } else {
        await p.setString('$_draftPrefix$convId', text);
      }
    } catch (_) {}
  }

  static Future<String> loadDraft(int convId) async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getString('$_draftPrefix$convId') ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<void> clear() async {
    try {
      final p = await SharedPreferences.getInstance();
      for (final key in p.getKeys().toList()) {
        if (key.startsWith(_prefix) || key.startsWith(_draftPrefix)) {
          await p.remove(key);
        }
      }
    } catch (_) {}
  }
}

void snack(BuildContext c, String msg) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(msg)));

String statusAr(String? s) => switch (s) {
      'online' => t('متصل'),
      'busy' => t('بيشتغل'),
      _ => t('غير متصل'),
    };
Color statusColor(String? s) => switch (s) {
      'online' => Colors.green,
      'busy' => Colors.orange,
      _ => Colors.grey,
    };
String visibilityAr(String? v) => switch (v) {
      'shared' => t('مشترك مع ناس معينة'),
      _ => t('خاص بيا بس'),
    };
String templateAr(String? template) => switch (template) {
      'leader' => t('قائد يوزع الشغل'),
      'executor_reviewer' => t('منفذ ومراجع'),
      'all' => t('الكل يرد'),
      'sequential' => t('بالتسلسل واحد ورا التاني'),
      'debate' => t('مناظرة بين الـAI'),
      _ => t('اللي يتعمله منشن بس'),
    };

// ---------- مساعدات قراءة ردود السيرفر بشكل مرن ----------
List<dynamic> asList(dynamic data, [List<String> keys = const []]) {
  if (data is List) return data;
  if (data is Map) {
    for (final k in [...keys, 'items', 'data', 'results']) {
      if (data[k] is List) return data[k] as List<dynamic>;
    }
  }
  return [];
}

int asInt(dynamic v) => v is int ? v : int.tryParse('${v ?? ''}') ?? 0;

bool truthy(dynamic v) => v == true || v == 1 || v == '1' || v == 'true';

String firstText(Map<dynamic, dynamic> m, List<String> keys) {
  for (final k in keys) {
    final v = m[k];
    if (v != null && '$v'.trim().isNotEmpty) return '$v';
  }
  return '';
}

/// رابط صورة الجروب من أي شكل رد/صف محادثة (أسماء حقول مرنة)
String? photoUrlFrom(dynamic data) {
  if (data is String && data.trim().isNotEmpty) return data.trim();
  if (data is Map) {
    final direct = firstText(data, [
      'photo_url',
      'photo',
      'image_url',
      'avatar_url',
      'group_photo_url',
      'picture_url',
      'url',
    ]);
    if (direct.isNotEmpty) return direct;
    for (final k in ['conversation', 'data', 'result']) {
      final nested = photoUrlFrom(data[k]);
      if (nested != null && nested.isNotEmpty) return nested;
    }
  }
  return null;
}

String? conversationPhotoUrl(Map<dynamic, dynamic> cv) => photoUrlFrom(cv);

/// أفاتار الجروب: صورة المستخدم لو موجودة، وإلا أيقونات الـAI المتداخلة،
/// وإلا أيقونة منتدى. الصورة بتتحمل بهيدر التوكن وcacheWidth صغير.
Widget groupAvatar(
  Map<dynamic, dynamic> cv,
  List<dynamic> convAgents, {
  double radius = 22,
}) {
  final photo = conversationPhotoUrl(cv);
  if (photo != null && photo.isNotEmpty) {
    final url = api.absoluteUrl(photo);
    return ClipOval(
      child: Image.network(
        url,
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        cacheWidth: (radius * 4).round(),
        headers: {
          if (api.token != null) 'Authorization': 'Bearer ${api.token}',
          ...tunnelHeadersFor(url),
        },
        errorBuilder: (_, __, ___) => CircleAvatar(
          radius: radius,
          backgroundColor: kTeal.withValues(alpha: 0.13),
          child: Icon(Icons.forum_outlined, color: kTeal, size: radius),
        ),
      ),
    );
  }
  if (convAgents.isEmpty) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: kTeal.withValues(alpha: 0.13),
      child: Icon(Icons.forum_outlined, color: kTeal, size: radius),
    );
  }
  final shown = convAgents.take(3).toList();
  return SizedBox(
    width: radius * 2 + (shown.length - 1) * radius * 0.75,
    height: radius * 2,
    child: Stack(clipBehavior: Clip.none, children: [
      for (var j = 0; j < shown.length; j++)
        PositionedDirectional(
          start: j * radius * 0.75,
          child: agentAvatar(shown[j] as Map, radius: radius * 0.82),
        ),
    ]),
  );
}

/// أيقونات الأعضاء/الـAI صغيرة تحت صورة الجروب (متداخلة، أقصاها 4 + عدّاد)
Widget miniMemberIcons(List<dynamic> members, {double radius = 9}) {
  if (members.isEmpty) return const SizedBox.shrink();
  final shown = members.take(4).toList();
  final extra = members.length - shown.length;
  // قطر الأيقونة بالحد الأبيض حوالينها: الحد بيكبّرها، فلازم يتحسب في
  // مقاس الـStack وإلا آخر أيقونة والحتة اللي تحت يتقصّوا (سكرين شوت زياد)
  const borderW = 1.4;
  final d = radius * 2 + borderW * 2;
  final step = radius * 1.3;
  final count = shown.length + (extra > 0 ? 1 : 0);
  return SizedBox(
    height: d,
    width: d + (count - 1) * step,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        for (var j = 0; j < shown.length; j++)
          PositionedDirectional(
            start: j * step,
            top: 0,
            child: Container(
              width: d,
              height: d,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: borderW),
              ),
              child: agentAvatar(shown[j] as Map, radius: radius),
            ),
          ),
        if (extra > 0)
          PositionedDirectional(
            start: shown.length * step,
            top: 0,
            child: Container(
              width: d,
              height: d,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: borderW),
              ),
              child: CircleAvatar(
                radius: radius,
                backgroundColor: kOrange.withValues(alpha: 0.18),
                child: Text('+$extra',
                    style: TextStyle(
                        fontSize: radius * 0.95,
                        color: kOrange,
                        fontWeight: FontWeight.bold)),
              ),
            ),
          ),
      ],
    ),
  );
}

/// اختيار صورة جروب من الجهاز ورفعها خام للسيرفر.
/// بيرجع رابط الصورة الجديد أو null لو المستخدم لغى/فشل (مع رسالة).
Future<String?> pickAndUploadGroupPhoto(
    BuildContext context, int conversationId) async {
  PlatformFile? file;
  try {
    file = await FilePicker.pickFile(type: FileType.image);
  } catch (e) {
    if (context.mounted) snack(context, errText(e));
    return null;
  }
  if (file == null) return null; // المستخدم لغى الاختيار
  if (context.mounted) snack(context, t('بيترفع الصورة…'));
  try {
    final url = await api.uploadConversationPhoto(
        conversationId: conversationId, file: file);
    if (context.mounted) snack(context, t('اتغيرت صورة الجروب'));
    return url ?? '';
  } catch (e) {
    if (context.mounted) snack(context, errText(e));
    return null;
  }
}

bool notifIsRead(Map<dynamic, dynamic> n) =>
    truthy(n['is_read']) || truthy(n['read']) || n['read_at'] != null;

int notifUnreadOf(dynamic data, List<dynamic> items) {
  if (data is Map && data['unread_count'] != null) {
    return asInt(data['unread_count']);
  }
  return items.where((n) => n is Map && !notifIsRead(n)).length;
}

Future<void> copyText(BuildContext c, String value) async {
  await Clipboard.setData(ClipboardData(text: value));
  if (c.mounted) snack(c, t('اتنسخ'));
}

/// رسالة خطأ مفهومة: بنفضل رسالة السيرفر الواضحة، وبنترجم الحالات المعروفة
String friendlyApiError(int status, dynamic data) {
  if (isGatewayStatus(status)) return gatewayMessage(status);
  final raw = data is Map
      ? '${data['error'] ?? data['message'] ?? data['detail'] ?? ''}'.trim()
      : '';
  final low = raw.toLowerCase();
  if (low.contains('model') &&
      (low.contains('not found') ||
          low.contains('invalid') ||
          low.contains('does not exist') ||
          low.contains('unknown'))) {
    return '${t('المزود رفض النموذج ده، راجع اسم النموذج أو ارجع للنموذج الافتراضي')}${raw.isEmpty ? '' : ' ($raw)'}';
  }
  if (status == 401) {
    return raw.isNotEmpty
        ? raw
        : t('بيانات الدخول أو المفتاح غلط، راجعهم وحاول تاني');
  }
  if (status == 403) {
    return raw.isNotEmpty ? raw : t('مالكش صلاحية تعمل كده');
  }
  if (status == 404) {
    return raw.isNotEmpty ? raw : t('الحاجة دي مش موجودة أو اتحذفت');
  }
  if (status == 429) {
    return t('طلبات كتير بسرعة، استنى شوية وحاول تاني');
  }
  if (raw.isNotEmpty) return raw;
  return '${t('حصل خطأ، حاول تاني')} ($status)';
}

String errText(Object e) {
  if (e is ApiException) return e.message;
  final s = e.toString().replaceFirst('Exception: ', '');
  final low = s.toLowerCase();
  const networkMarkers = [
    'clientexception',
    'socketexception',
    'handshakeexception',
    'timeoutexception',
    'connection refused',
    'connection timed out',
    'connection reset',
    'connection closed',
    'failed host lookup',
    'network is unreachable',
    'no route to host',
  ];
  if (networkMarkers.any(low.contains)) return serverUnreachableMessage();
  return s;
}

/// تأكيد قبل أي حذف
Future<bool> confirmDelete(BuildContext context, [String? name]) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(t('حذف')),
      content: Text(name == null || name.isEmpty
          ? t('متأكد إنك عايز تحذف؟')
          : '${t('متأكد إنك عايز تحذف؟')} "$name"'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c, false), child: Text(t('إلغاء'))),
        FilledButton(
          style:
              FilledButton.styleFrom(backgroundColor: const Color(0xFFC75146)),
          onPressed: () => Navigator.pop(c, true),
          child: Text(t('أيوه، احذف')),
        ),
      ],
    ),
  );
  return ok == true;
}

/// مشاركة من غير مكتبات: نسخ نص جاهز يتلصق في أي مكان
Future<void> shareText(BuildContext c, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (c.mounted) {
    snack(c, t('اتنسخ نص الدعوة، الصقه في أي مكان عشان تشاركه'));
  }
}

/// رابط دعوة من الكود لو السيرفر ما رجعش رابط
String inviteLinkFor(String code) =>
    '${api.baseUrl}/?join=${Uri.encodeQueryComponent(code)}';

/// استخراج الكود من كود خام أو رابط دعوة ملصوق
String extractJoinCode(String input) {
  final v = input.trim();
  final uri = Uri.tryParse(v);
  if (uri != null && uri.hasQuery) {
    for (final k in ['join', 'code', 'invite_code', 'invite']) {
      final q = uri.queryParameters[k];
      if (q != null && q.trim().isNotEmpty) return q.trim();
    }
  }
  return v.split(RegExp(r'\s+')).last;
}

/// قائمة تعديل/حذف موحدة
Widget editDeleteMenu({
  required VoidCallback onEdit,
  required VoidCallback onDelete,
  List<PopupMenuEntry<String>> extra = const [],
  void Function(String)? onExtra,
}) =>
    PopupMenuButton<String>(
      onSelected: (v) {
        if (v == 'edit') onEdit();
        if (v == 'delete') onDelete();
        if (v != 'edit' && v != 'delete') onExtra?.call(v);
      },
      itemBuilder: (_) => [
        PopupMenuItem(
            value: 'edit',
            child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.edit_outlined),
                title: Text(t('تعديل')))),
        ...extra,
        PopupMenuItem(
            value: 'delete',
            child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading:
                    const Icon(Icons.delete_outline, color: Color(0xFFC75146)),
                title: Text(t('حذف'),
                    style: const TextStyle(color: Color(0xFFC75146))))),
      ],
    );

class BootPage extends StatefulWidget {
  const BootPage({super.key});
  @override
  State<BootPage> createState() => _BootPageState();
}

class _BootPageState extends State<BootPage> {
  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    await api.load();
    if (!mounted) return;
    if (api.token != null) {
      try {
        final me = await api.get('/api/me');
        api.user = me['user'];
        await ChatCache.saveHome(
          conversations: me['conversations'] ?? [],
          agents: me['agents'] ?? [],
          user: api.user,
        );
        if (!mounted) return;
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (_) => const HomePage()));
        return;
      } catch (e) {
        if (e is ApiException && (e.status == 401 || e.status == 403)) {
          api.token = null;
          api.user = null;
          await api.save();
          await ChatCache.clear();
        } else {
          // السيرفر/النفق مش واصل دلوقتي: لو فيه شات محفوظ على الجهاز
          // ندخل عليه زي ما هو ونعيد الاتصال في الخلفية، بدل ما نرمي
          // المستخدم لصفحة الدخول ونضيّع الشات.
          final (conversations, agents, user) = await ChatCache.loadHome();
          if (user != null || conversations.isNotEmpty || agents.isNotEmpty) {
            api.user = user;
            if (!mounted) return;
            Navigator.pushReplacement(
                context, MaterialPageRoute(builder: (_) => const HomePage()));
            return;
          }
        }
      }
    }
    if (!mounted) return;
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => const LoginPage()));
  }

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AiTeamLogo(size: 84),
            SizedBox(height: 20),
            CircularProgressIndicator(),
          ]),
        ),
      );
}

/// خانة عنوان السيرفر: على الموبايل واضحة بمثال IP وتنبيه نفس الواي فاي،
/// وعلى الديسكتوب localhost هو الافتراضي.
Widget serverAddressField({
  required TextEditingController controller,
  VoidCallback? onChanged,
}) {
  return TextField(
    controller: controller,
    keyboardType: TextInputType.url,
    autocorrect: false,
    enableSuggestions: false,
    textDirection: TextDirection.ltr,
    onChanged: (_) => onChanged?.call(),
    decoration: InputDecoration(
      labelText: t('عنوان السيرفر'),
      hintText: defaultServerUrl,
      helperText: t(
          'عنوان السيرفر اختياري: سيبه فاضي وهنستخدم الافتراضي اللي ظاهر، أو حط IP الكمبيوتر أو العنوان المنشور (النفق). على الموبايل localhost معناه الموبايل نفسه'),
      helperMaxLines: 3,
      prefixIcon: const Icon(Icons.dns_outlined),
    ),
  );
}

Widget serverCheckButton({
  required bool checking,
  required bool enabled,
  required VoidCallback onPressed,
}) =>
    OutlinedButton.icon(
      onPressed: enabled && !checking ? onPressed : null,
      icon: checking
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.wifi_tethering_outlined, size: 18),
      label: Text(checking ? t('بيفحص الاتصال…') : t('فحص الاتصال')),
    );

/// نتيجة فحص الاتصال (النجاح أو التحذير؛ الفشل بيظهر كرسالة خطأ كاملة)
Widget serverCheckStatus(ServerCheck? result) {
  if (result == ServerCheck.ok) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.check_circle_outline, size: 18, color: Colors.green),
      const SizedBox(width: 6),
      Flexible(
          child: Text(t('الاتصال تمام، السيرفر واصل'),
              style: const TextStyle(color: Colors.green, fontSize: 13))),
    ]);
  }
  if (result == ServerCheck.gateway) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.cloud_off_outlined, size: 18, color: Color(0xFFC75146)),
      const SizedBox(width: 6),
      Flexible(
          child: Text(gatewayMessage(lastGatewayStatus),
              style: const TextStyle(color: Color(0xFFC75146), fontSize: 13))),
    ]);
  }
  if (result == ServerCheck.unconfirmed) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.warning_amber_outlined,
          size: 18, color: Color(0xFFB26A00)),
      const SizedBox(width: 6),
      Flexible(
          child: Text(
              t('العنوان بيرد بس مش متأكد إنه سيرفر فريق الـAI، راجع الـIP والبورت'),
              style: const TextStyle(color: Color(0xFFB26A00), fontSize: 13))),
    ]);
  }
  return const SizedBox.shrink();
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  late final server = TextEditingController(text: api.baseUrl);
  bool register = false;
  bool busy = false;
  bool checking = false;
  ServerCheck? checkResult;
  String? error;
  void _langChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    langNotifier.addListener(_langChanged);
  }

  @override
  void dispose() {
    langNotifier.removeListener(_langChanged);
    super.dispose();
  }

  /// العنوان اختياري: الفاضي بيبقى الافتراضي الواضح، وأي عنوان منشور/
  /// نفق/IP مقبول. بنرفض الشكل الغلط بس.
  String? _validateServer() {
    final normalized = effectiveServerUrl(server.text);
    if (!isValidServerUrl(normalized)) {
      return t(
          'عنوان السيرفر شكله غلط، اكتبه زي المثال: http://192.168.1.10:8790');
    }
    server.text = normalized;
    api.baseUrl = normalized;
    return null;
  }

  Future<void> checkConnection() async {
    final problem = _validateServer();
    if (problem != null) {
      setState(() {
        error = problem;
        checkResult = null;
      });
      return;
    }
    setState(() {
      checking = true;
      error = null;
      checkResult = null;
    });
    await api.saveBaseUrl();
    final result = await checkServer(api.baseUrl);
    if (!mounted) return;
    setState(() {
      checking = false;
      checkResult = result;
      if (result == ServerCheck.unreachable) {
        error = serverUnreachableMessage();
      } else if (result == ServerCheck.gateway) {
        error = gatewayMessage(lastGatewayStatus);
      }
    });
  }

  Future<void> submit() async {
    final problem = _validateServer();
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    setState(() {
      busy = true;
      error = null;
      checkResult = null;
    });
    try {
      await api.saveBaseUrl();
      // فحص اتصال قبل الدخول: لو السيرفر مش واصل نقول السبب بوضوح
      // بدل خطأ شبكة خام أو "بيانات دخول غلط" المضللة.
      final check = await checkServer(api.baseUrl);
      if (!mounted) return;
      setState(() => checkResult = check);
      if (check == ServerCheck.unreachable) {
        setState(() => error = serverUnreachableMessage());
        return;
      }
      if (check == ServerCheck.gateway) {
        setState(() => error = gatewayMessage(lastGatewayStatus));
        return;
      }
      final data =
          await api.post(register ? '/api/auth/register' : '/api/auth/login', {
        if (register) 'name': name.text.trim(),
        'email': email.text.trim(),
        'password': password.text,
      });
      api.token = data['token'];
      api.user = data['user'];
      await api.save();
      await ChatCache.saveUser(api.user);
      if (!mounted) return;
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => const HomePage()));
    } catch (e) {
      if (mounted) setState(() => error = errText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [themeButton(), langButton()]),
                  const AiTeamLogo(size: 92),
                  const SizedBox(height: 12),
                  Text(t('فريق الـAI'),
                      style: Theme.of(context)
                          .textTheme
                          .headlineMedium
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(t('كل مساعدينك في شات واحد'),
                      style: const TextStyle(color: Color(0xFF9A8A7A))),
                  const SizedBox(height: 24),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                                register
                                    ? t('اعمل حسابك في ثواني')
                                    : t('سجل دخولك عشان تكمل'),
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.bold)),
                          ),
                          const SizedBox(height: 16),
                          if (isMobilePlatform) ...[
                            serverAddressField(
                              controller: server,
                              onChanged: () =>
                                  setState(() => checkResult = null),
                            ),
                            const SizedBox(height: 8),
                            Row(children: [
                              serverCheckButton(
                                checking: checking,
                                enabled: !busy,
                                onPressed: checkConnection,
                              ),
                              const SizedBox(width: 10),
                              Expanded(child: serverCheckStatus(checkResult)),
                            ]),
                            const SizedBox(height: 8),
                            Text(t('سجل بنفس الحساب على نفس السيرفر وهتلاقي نفس بياناتك على كل أجهزتك'),
                                style: const TextStyle(
                                    fontSize: 12, color: Color(0xFF9A8A7A))),
                            const SizedBox(height: 16),
                          ],
                          if (register) ...[
                            TextField(
                                controller: name,
                                decoration: InputDecoration(
                                    labelText: t('الاسم'),
                                    prefixIcon:
                                        const Icon(Icons.badge_outlined))),
                            const SizedBox(height: 12),
                          ],
                          TextField(
                              controller: email,
                              keyboardType: TextInputType.emailAddress,
                              autocorrect: false,
                              decoration: InputDecoration(
                                  labelText: t('الإيميل'),
                                  prefixIcon: const Icon(Icons.mail_outline))),
                          const SizedBox(height: 12),
                          TextField(
                              controller: password,
                              obscureText: true,
                              onSubmitted: (_) => submit(),
                              decoration: InputDecoration(
                                  labelText: t('الباسورد'),
                                  prefixIcon: const Icon(Icons.lock_outline))),
                          if (!isMobilePlatform) ...[
                            const SizedBox(height: 4),
                            ExpansionTile(
                              title: Text(t('عنوان السيرفر (متقدم)'),
                                  style: const TextStyle(fontSize: 14)),
                              subtitle: Text(
                                  server.text.trim().isEmpty
                                      ? defaultServerUrl
                                      : server.text.trim(),
                                  style: const TextStyle(fontSize: 12)),
                              children: [
                                serverAddressField(
                                  controller: server,
                                  onChanged: () =>
                                      setState(() => checkResult = null),
                                ),
                                const SizedBox(height: 8),
                                Row(children: [
                                  serverCheckButton(
                                    checking: checking,
                                    enabled: !busy,
                                    onPressed: checkConnection,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                      child: serverCheckStatus(checkResult)),
                                ]),
                                const SizedBox(height: 4),
                              ],
                            ),
                          ],
                          if (error != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFC75146)
                                    .withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: const Color(0xFFC75146)
                                        .withValues(alpha: 0.45)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(Icons.error_outline,
                                      size: 18, color: Color(0xFFC75146)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(error!,
                                        style: const TextStyle(
                                            color: Color(0xFFC75146),
                                            height: 1.45)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                                onPressed: busy || checking ? null : submit,
                                child: busy
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2))
                                    : Text(register
                                        ? t('إنشاء حساب')
                                        : t('دخول'))),
                          ),
                          TextButton(
                              onPressed: () =>
                                  setState(() => register = !register),
                              child: Text(register
                                  ? t('عندي حساب، دخول')
                                  : t('معنديش حساب، إنشاء حساب'))),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;
  List<dynamic> conversations = [];
  List<dynamic> agents = [];
  bool offline = false;
  bool _notifSeenOnce = false;
  String _homeSignature = '';
  WebSocketChannel? channel;
  StreamSubscription? _wsSub;
  Timer? _wsTimer;
  Timer? _loadTimer;
  Timer? _notifPollTimer;
  Completer<void>? _loadCompleter;
  int _wsBackoffSeconds = 1;
  final _events = StreamController<Map<String, dynamic>>.broadcast();

  void _langChanged() {
    if (mounted) setState(() {});
  }

  void _serverChanged() {
    _wsBackoffSeconds = 1;
    _connectWs();
    load(immediate: true);
  }

  @override
  void initState() {
    super.initState();
    langNotifier.addListener(_langChanged);
    serverEpochNotifier.addListener(_serverChanged);
    _loadCacheThenNetwork();
    _connectWs();
    // fallback لو الـWS واقع (نفق): فحص إشعارات كل 30 ثانية
    _notifPollTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && api.token != null) load();
    });
  }

  Future<void> _loadCacheThenNetwork() async {
    final (cachedConversations, cachedAgents, cachedUser) =
        await ChatCache.loadHome();
    if (!mounted) return;
    if (cachedConversations.isNotEmpty ||
        cachedAgents.isNotEmpty ||
        cachedUser != null) {
      setState(() {
        if (conversations.isEmpty) conversations = cachedConversations;
        if (agents.isEmpty) agents = cachedAgents;
        api.user ??= cachedUser;
      });
    }
    await load(immediate: true);
  }

  void _connectWs() {
    _wsTimer?.cancel();
    _wsSub?.cancel();
    channel?.sink.close();
    if (api.token == null) return;
    try {
      channel = WebSocketChannel.connect(Uri.parse(api.wsUrl));
      channel!.ready.then((_) {
        _wsBackoffSeconds = 1;
        if (mounted && offline) load(immediate: true);
      }).catchError((_) {});
      _wsSub = channel!.stream.listen((raw) {
        try {
          final e = jsonDecode(raw as String) as Map<String, dynamic>;
          _events.add(e);
          // عدّاد الموافقات مع hello وكل أحداث الموافقات: بادج على التاب
          if (e['approvals_pending'] != null) {
            setApprovalsPending(e['approvals_pending']);
          }
          if (e['unread_count'] != null && e['type'] != 'notification') {
            notifUnreadNotifier.value = asInt(e['unread_count']);
          }
          if (e['type'] == 'approval') {
            // صوت تنبيه لما السيرفر يقول alert.sound (طلب من مساعد،
            // مش طلب عملته بنفسك) — والبادج اتحدّث فوق
            final alert = e['alert'];
            final wantSound = !(alert is Map && alert['sound'] == false);
            if (wantSound) playNotificationSound();
          }
          // approval_decided / approval_deleted: عدّاد بس، من غير صوت
          if (e['type'] == 'notification') {
            // بادج فورًا + صوت داخل التطبيق، وبعدين load بيظبط العدد
            // الحقيقي من السيرفر (من غير صوت تاني لو العدد هو هو).
            notifUnreadNotifier.value = e['unread_count'] != null
                ? asInt(e['unread_count'])
                : notifUnreadNotifier.value + 1;
            playNotificationSound();
            final n = e['notification'];
            final title = n is Map ? '${n['title'] ?? ''}'.trim() : '';
            if (title.isNotEmpty && mounted) snack(context, title);
          }
          if (e['type'] == 'presence' ||
              e['type'] == 'message' ||
              e['type'] == 'notification' ||
              e['type'] == 'conversation_updated' ||
              e['type'] == 'conversation_deleted') {
            load(); // مجمّعة/throttled، مش طلب لكل حدث
          }
        } catch (_) {}
      }, onDone: _scheduleWsReconnect, onError: (_) => _scheduleWsReconnect());
    } catch (_) {
      _scheduleWsReconnect();
    }
  }

  void _scheduleWsReconnect() {
    if (!mounted || api.token == null) return;
    _wsTimer?.cancel();
    final delay = _wsBackoffSeconds;
    _wsBackoffSeconds = (_wsBackoffSeconds * 2).clamp(1, 30);
    _wsTimer = Timer(Duration(seconds: delay), () {
      if (mounted && api.token != null) _connectWs();
    });
  }

  /// تحميل مجمّع: طلبات كتير ورا بعض (WS/أحداث) بتتلخص في طلب واحد
  Future<void> load({bool immediate = false}) {
    if (immediate) {
      _loadTimer?.cancel();
      _loadTimer = null;
      final completer = _loadCompleter;
      _loadCompleter = null;
      return _loadNow().whenComplete(() => completer?.complete());
    }
    _loadCompleter ??= Completer<void>();
    _loadTimer ??= Timer(const Duration(milliseconds: 450), () {
      _loadTimer = null;
      final completer = _loadCompleter;
      _loadCompleter = null;
      _loadNow().whenComplete(() => completer?.complete());
    });
    return _loadCompleter!.future;
  }

  Future<void> _loadNow() async {
    try {
      final me = await api.get('/api/me');
      if (!mounted) return;
      // أداء: لو البيانات هي هي، ما نعملش setState ولا نعيد بناء الصفحة
      final signature =
          jsonEncode([me['user'], me['conversations'], me['agents']]);
      if (signature != _homeSignature || offline) {
        _homeSignature = signature;
        setState(() {
          api.user = me['user'];
          conversations = me['conversations'] ?? [];
          agents = me['agents'] ?? [];
          offline = false;
        });
        await ChatCache.saveHome(
            conversations: conversations, agents: agents, user: api.user);
      }
    } catch (_) {
      if (mounted && !offline) setState(() => offline = true);
      return;
    }
    try {
      final data = await api.get('/api/notifications');
      if (!mounted) return;
      final unread = notifUnreadOf(data, asList(data, ['notifications']));
      if (unread != notifUnreadNotifier.value) {
        // زيادة اكتشفناها بالتحميل (الـWS فاتنا): صوت مرة واحدة.
        // أول تحميل بعد الدخول من غير صوت.
        if (_notifSeenOnce && unread > notifUnreadNotifier.value) {
          playNotificationSound();
        }
        notifUnreadNotifier.value = unread;
      }
      _notifSeenOnce = true;
    } catch (_) {}
    try {
      // مزامنة عدّاد الموافقات لو الـWS فاتنا (hello بيظبطه عادةً)
      final data = await api.get('/api/approvals/pending-count');
      if (data is Map) {
        setApprovalsPending(data['approvals_pending'] ?? data['pending_count']);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    langNotifier.removeListener(_langChanged);
    serverEpochNotifier.removeListener(_serverChanged);
    _wsTimer?.cancel();
    _loadTimer?.cancel();
    _notifPollTimer?.cancel();
    _wsSub?.cancel();
    channel?.sink.close();
    _events.close();
    super.dispose();
  }

  Future<void> _logout() async {
    final navigator = Navigator.of(context);
    try {
      await api.post('/api/auth/logout', {});
    } catch (_) {}
    api.token = null;
    api.user = null;
    approvalsPendingNotifier.value = 0;
    notifUnreadNotifier.value = 0;
    await api.save();
    await ChatCache.clear();
    if (!mounted) return;
    navigator
        .pushReplacement(MaterialPageRoute(builder: (_) => const LoginPage()));
  }

  /// أيقونة التاب، وبادج عدّاد على تاب الموافقات نفسه (رقم 5)
  /// لما فيه طلبات مستنية قرارك.
  Widget _tabIcon(int index, IconData icon, {Color? color}) {
    final child = Icon(icon, color: color);
    if (index != 5) return child;
    return ValueListenableBuilder<int>(
      valueListenable: approvalsPendingNotifier,
      builder: (_, pending, __) => Badge(
        isLabelVisible: pending > 0,
        label: Text(pending > 99 ? '99+' : '$pending'),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // تنقل مباشر لكل الأقسام — مفيش More
    final sections = <(IconData, IconData, String, Widget)>[
      (
        Icons.chat_bubble_outline,
        Icons.chat_bubble,
        t('الشاتات'),
        ChatsPage(
            conversations: conversations,
            agents: agents,
            reload: load,
            events: _events.stream)
      ),
      (
        Icons.smart_toy_outlined,
        Icons.smart_toy,
        t('الـAI'),
        AgentsPage(agents: agents, reload: load, events: _events.stream)
      ),
      (
        Icons.task_alt_outlined,
        Icons.task_alt,
        t('المهام'),
        TasksPage(conversations: conversations, agents: agents)
      ),
      (Icons.lock_outline, Icons.lock, t('الخزنة'), VaultPage(agents: agents)),
      (
        Icons.schedule_outlined,
        Icons.schedule,
        t('الجدولة'),
        SchedulesPage(
            conversations: conversations,
            agents: agents,
            events: _events.stream)
      ),
      (
        Icons.verified_outlined,
        Icons.verified,
        t('الموافقات'),
        ApprovalsPage(events: _events.stream)
      ),
      (Icons.search_outlined, Icons.search, t('بحث'),
        SearchPage(
            conversations: conversations,
            agents: agents,
            events: _events.stream)),
      (
        Icons.settings_outlined,
        Icons.settings,
        t('الإعدادات'),
        SettingsPage(onLogout: _logout)
      ),
    ];
    if (tab >= sections.length) tab = 0;
    final wide = MediaQuery.of(context).size.width >= 860;
    final userName = '${api.user?['name'] ?? ''}';
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;

    final notificationsButton = IconButton(
      tooltip: t('الإشعارات'),
      // البادج بس اللي بيتبني من جديد لما العدد يتغير
      icon: ValueListenableBuilder<int>(
        valueListenable: notifUnreadNotifier,
        builder: (_, unread, __) => Badge(
          isLabelVisible: unread > 0,
          label: Text(unread > 99 ? '99+' : '$unread'),
          child: const Icon(Icons.notifications_outlined),
        ),
      ),
      onPressed: () async {
        await Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => NotificationsPage(onChanged: load)));
        load();
      },
    );

    if (!wide) {
      // موبايل: كل الأقسام مباشرة تحت، والاسم بيظهر للمختار بس عشان ما يزحمش
      return Scaffold(
        appBar: AppBar(
          title: Row(mainAxisSize: MainAxisSize.min, children: [
            const AiTeamLogo(size: 34),
            const SizedBox(width: 10),
            Text(sections[tab].$3),
          ]),
          actions: [
            IconButton(
                tooltip: t('بحث'),
                icon: const Icon(Icons.search),
                onPressed: () => setState(() => tab = 6)),
            notificationsButton,
            themeButton(),
            langButton()
          ],
        ),
        body: Column(children: [
          if (offline)
            MaterialBanner(
              content: Text(
                  t('من غير اتصال — بنعرض آخر نسخة محفوظة وبنحاول نتصل تاني')),
              actions: [
                TextButton(
                    onPressed: () => load(immediate: true),
                    child: Text(t('إعادة المحاولة'))),
              ],
            ),
          Expanded(child: sections[tab].$4),
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: [
            for (var i = 0; i < sections.length; i++)
              NavigationDestination(
                  icon: _tabIcon(i, sections[i].$1),
                  selectedIcon: _tabIcon(i, sections[i].$2),
                  label: sections[i].$3),
          ],
        ),
      );
    }

    // ديسكتوب (macOS أولًا): sidebar أوسع شوية بس مش أوي، بأسماء واضحة
    return Scaffold(
      body: Row(children: [
        Container(
          width: 248,
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF171310) : const Color(0xFFFFEEDD),
            border:
                BorderDirectional(end: BorderSide(color: cs.outlineVariant)),
          ),
          child: SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                child: Row(children: [
                  const AiTeamLogo(size: 42),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t('فريق الـAI'),
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.bold)),
                        Text(t('كل مساعدينك في شات واحد'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12, color: cs.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ]),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (var i = 0; i < sections.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Material(
                          color: tab == i
                              ? kOrange.withValues(alpha: dark ? 0.22 : 0.14)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          child: ListTile(
                            dense: true,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                            leading: _tabIcon(
                                i,
                                tab == i ? sections[i].$2 : sections[i].$1,
                                color: tab == i ? kOrange : null),
                            trailing: i == 5
                                ? ValueListenableBuilder<int>(
                                    valueListenable: approvalsPendingNotifier,
                                    builder: (_, pending, __) => pending > 0
                                        ? Badge(
                                            label: Text(pending > 99
                                                ? '99+'
                                                : '$pending'))
                                        : const SizedBox.shrink(),
                                  )
                                : null,
                            title: Text(sections[i].$3,
                                style: TextStyle(
                                    fontWeight: tab == i
                                        ? FontWeight.bold
                                        : FontWeight.w600,
                                    color: tab == i ? kOrange : null)),
                            onTap: () => setState(() => tab = i),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: kOrange.withValues(alpha: 0.16),
                    child: Text(
                        userName.isEmpty ? '?' : userName[0].toUpperCase(),
                        style: const TextStyle(
                            color: kOrange, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text(userName,
                          maxLines: 1, overflow: TextOverflow.ellipsis)),
                  notificationsButton,
                  themeButton(),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      langButton(),
                      IconButton(
                          tooltip: t('بحث'),
                          icon: const Icon(Icons.refresh),
                          onPressed: load),
                    ]),
              ),
            ]),
          ),
        ),
        Expanded(
          child: Column(children: [
            AppBar(
              automaticallyImplyLeading: false,
              title: Text(sections[tab].$3),
              actions: [
                IconButton(
                    tooltip: t('بحث'),
                    icon: const Icon(Icons.search),
                    onPressed: () => setState(() => tab = 6)),
                IconButton(
                    tooltip: t('المهام'),
                    icon: const Icon(Icons.task_alt_outlined),
                    onPressed: () => setState(() => tab = 2)),
                IconButton(
                    tooltip: t('الجدولة'),
                    icon: const Icon(Icons.schedule_outlined),
                    onPressed: () => setState(() => tab = 4)),
                IconButton(
                    tooltip: t('الـAI'),
                    icon: const Icon(Icons.smart_toy_outlined),
                    onPressed: () => setState(() => tab = 1)),
                IconButton(
                    tooltip: t('بحث'),
                    icon: const Icon(Icons.refresh),
                    onPressed: load),
                notificationsButton,
                themeButton(),
                langButton(),
              ],
            ),
            if (offline)
              MaterialBanner(
                content: Text(t(
                    'من غير اتصال — بنعرض آخر نسخة محفوظة وبنحاول نتصل تاني')),
                actions: [
                  TextButton(
                      onPressed: () => load(immediate: true),
                      child: Text(t('إعادة المحاولة'))),
                ],
              ),
            Expanded(child: sections[tab].$4),
          ]),
        ),
      ]),
    );
  }
}

// ---------- الشاتات ----------
class ChatsPage extends StatefulWidget {
  final List<dynamic> conversations;
  final List<dynamic> agents;
  final Future<void> Function() reload;
  final Stream<Map<String, dynamic>> events;
  const ChatsPage(
      {super.key,
      required this.conversations,
      required this.agents,
      required this.reload,
      required this.events});
  @override
  State<ChatsPage> createState() => _ChatsPageState();
}

class _ChatsPageState extends State<ChatsPage> {
  final _search = TextEditingController();
  String _query = '';
  Timer? _searchTimer;
  @override
  void dispose() {
    _searchTimer?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _newChat(BuildContext context) async {
    final title = TextEditingController();
    String template = 'mention';
    String? preset;
    final selected = <int>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text(t('محادثة جديدة')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: title,
                  decoration: InputDecoration(labelText: t('اسم المحادثة'))),
              const SizedBox(height: 14),
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(t('قوالب جاهزة'),
                      style: const TextStyle(fontWeight: FontWeight.bold))),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final p in [
                  ('اجتماع فريق', 'leader'),
                  ('مراجعة وتنفيذ', 'executor_reviewer'),
                  ('عصف ذهني', 'debate'),
                  ('الكل يرد', 'all'),
                  ('سؤال سريع', 'mention'),
                ])
                  ChoiceChip(
                    label: Text(t(p.$1)),
                    selected: preset == p.$1,
                    onSelected: (_) => setS(() {
                      preset = p.$1;
                      template = p.$2;
                      title.text = t(p.$1);
                    }),
                  ),
              ]),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: template,
                decoration: InputDecoration(labelText: t('مين يرد؟')),
                items: [
                  for (final tmpl in [
                    'mention',
                    'leader',
                    'executor_reviewer',
                    'all',
                    'sequential',
                    'debate'
                  ])
                    DropdownMenuItem(
                        value: tmpl, child: Text(templateAr(tmpl))),
                ],
                onChanged: (v) => setS(() => template = v ?? 'mention'),
              ),
              const SizedBox(height: 12),
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(t('اختار الـAI اللي في المحادثة'))),
              for (final a in widget.agents)
                CheckboxListTile(
                  dense: true,
                  secondary: agentAvatar(a as Map, radius: 16),
                  title: Text('${a['name']} — ${a['role'] ?? ''}'),
                  value: selected.contains(a['id']),
                  onChanged: (v) => setS(() => v == true
                      ? selected.add(a['id'])
                      : selected.remove(a['id'])),
                ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(t('إلغاء'))),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(t('إنشاء'))),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await api.post('/api/conversations', {
        'title': title.text.trim().isEmpty ? t('محادثة') : title.text.trim(),
        'template': template,
        'agent_ids': selected.toList(),
      });
      await widget.reload();
    } catch (e) {
      if (context.mounted) snack(context, errText(e));
    }
  }

  Future<void> _joinByCode(BuildContext context) async {
    final code = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('انضمام بكود')),
        content: TextField(
          controller: code,
          decoration: InputDecoration(
              labelText: t('كود الدعوة'),
              hintText: t('الصق الكود أو رابط الدعوة'),
              border: const OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(t('إلغاء'))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(t('انضمام'))),
        ],
      ),
    );
    if (ok != true || !context.mounted || extractJoinCode(code.text).isEmpty) {
      return;
    }
    try {
      final joinCode = extractJoinCode(code.text);
      await api.post('/api/conversations/join',
          {'code': joinCode, 'invite_code': joinCode});
      await widget.reload();
      if (context.mounted) snack(context, t('تم الانضمام للمحادثة'));
    } catch (e) {
      if (context.mounted) snack(context, errText(e));
    }
  }

  Future<void> _editChat(BuildContext context, Map<dynamic, dynamic> cv) async {
    final title = TextEditingController(text: '${cv['title'] ?? ''}');
    String template = '${cv['template'] ?? 'mention'}';
    final selected = <int>{
      for (final id in (cv['agent_ids'] as List? ?? [])) asInt(id)
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text(t('تعديل المحادثة')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                groupAvatar(
                    cv,
                    [
                      for (final a in widget.agents)
                        if (a is Map && selected.contains(asInt(a['id']))) a,
                    ],
                    radius: 26),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final url =
                        await pickAndUploadGroupPhoto(c, asInt(cv['id']));
                    if (url != null && url.isNotEmpty) {
                      cv['photo_url'] = url;
                      setS(() {});
                      await widget.reload();
                    }
                  },
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(t('تغيير صورة الجروب')),
                ),
              ]),
              const SizedBox(height: 14),
              TextField(
                  controller: title,
                  decoration: InputDecoration(labelText: t('اسم المحادثة'))),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: template,
                decoration: InputDecoration(labelText: t('مين يرد؟')),
                items: [
                  for (final tmpl in [
                    'mention',
                    'leader',
                    'executor_reviewer',
                    'all',
                    'sequential',
                    'debate'
                  ])
                    DropdownMenuItem(
                        value: tmpl, child: Text(templateAr(tmpl))),
                ],
                onChanged: (v) => setS(() => template = v ?? 'mention'),
              ),
              const SizedBox(height: 12),
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(t('اختار الـAI اللي في المحادثة'))),
              for (final a in widget.agents)
                CheckboxListTile(
                  dense: true,
                  secondary: agentAvatar(a as Map, radius: 16),
                  title: Text('${a['name']}'),
                  value: selected.contains(a['id']),
                  onChanged: (v) => setS(() => v == true
                      ? selected.add(a['id'])
                      : selected.remove(a['id'])),
                ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(t('إلغاء'))),
            FilledButton(
                onPressed: () => Navigator.pop(c, true), child: Text(t('حفظ'))),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await api.patch('/api/conversations/${cv['id']}', {
        'title': title.text.trim(),
        'template': template,
        'agent_ids': selected.toList(),
      });
      await widget.reload();
      if (context.mounted) snack(context, t('اتحفظ'));
    } catch (e) {
      if (context.mounted) snack(context, errText(e));
    }
  }

  Future<void> _deleteChat(
      BuildContext context, Map<dynamic, dynamic> cv) async {
    if (!await confirmDelete(context, '${cv['title'] ?? ''}')) return;
    try {
      await api.delete('/api/conversations/${cv['id']}');
      await widget.reload();
      if (context.mounted) snack(context, t('اتحذف'));
    } catch (e) {
      if (context.mounted) snack(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    // خريطة AI بالـid مرة واحدة، بدل بحث خطي جوه كل عنصر في القائمة
    final agentsById = <int, Map<dynamic, dynamic>>{
      for (final a in widget.agents)
        if (a is Map) asInt(a['id']): a,
    };
    final shown = q.isEmpty
        ? widget.conversations
        : widget.conversations
            .where((cv) => '${cv['title'] ?? ''}'.toLowerCase().contains(q))
            .toList();
    return Scaffold(
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _search,
                onChanged: (v) {
                  // debounce: مش إعادة بناء للقائمة مع كل حرف
                  _searchTimer?.cancel();
                  _searchTimer = Timer(const Duration(milliseconds: 200), () {
                    if (mounted) setState(() => _query = v);
                  });
                },
                decoration: InputDecoration(
                  hintText: t('ابحث في الشاتات…'),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: q.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() {
                                _search.clear();
                                _query = '';
                              })),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => _joinByCode(context),
              icon: const Icon(Icons.group_add),
              label: Text(t('انضمام بكود')),
            ),
          ]),
        ),
        Expanded(
          child: widget.conversations.isEmpty
              ? ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    const SizedBox(height: 16),
                    const Center(child: AiTeamLogo(size: 88)),
                    const SizedBox(height: 16),
                    Center(
                      child: Text(t('مفيش محادثات لسه، اعمل أول محادثة'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(height: 20),
                    if (widget.agents.isEmpty) ...[
                      const OnboardingSteps(),
                      const SizedBox(height: 20),
                    ],
                    FilledButton.icon(
                      onPressed: () => _newChat(context),
                      icon: const Icon(Icons.add),
                      label: Text(t('محادثة جديدة')),
                    ),
                  ],
                )
              : shown.isEmpty
                  ? Center(child: Text(t('مفيش نتائج')))
                  : RefreshIndicator(
                      onRefresh: widget.reload,
                      child: ListView.builder(
                        padding: const EdgeInsets.only(top: 6, bottom: 88),
                        itemCount: shown.length,
                        itemBuilder: (_, i) {
                          final cv = shown[i];
                          final unread = asInt(cv['unread_count']);
                          final convAgents = [
                            for (final id in (cv['agent_ids'] as List? ?? []))
                              if (agentsById[asInt(id)] != null)
                                agentsById[asInt(id)]!,
                          ];
                          // Row مخصص مش ListTile: الـListTile بيقيّد
                          // ارتفاع الـleading فبيقص أيقونات الأعضاء اللي
                          // تحت صورة الجروب (سكرين شوت زياد)
                          return Card(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () async {
                                await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (_) => ChatPage(
                                            conversation: cv,
                                            agents: widget.agents,
                                            events: widget.events)));
                                widget.reload();
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 10),
                                child: Row(children: [
                                  SizedBox(
                                    width: 72,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        groupAvatar(cv, convAgents, radius: 20),
                                        if (convAgents.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          miniMemberIcons(convAgents, radius: 8),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(cv['title'] ?? t('محادثة'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: unread > 0
                                                    ? FontWeight.bold
                                                    : FontWeight.w600)),
                                        const SizedBox(height: 3),
                                        Text(
                                            [
                                              templateAr(cv['template']),
                                              if (convAgents.isNotEmpty)
                                                convAgents
                                                    .take(3)
                                                    .map((a) =>
                                                        '${a['name'] ?? ''}')
                                                    .join(t('، ')),
                                            ].join(' • '),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant)),
                                      ],
                                    ),
                                  ),
                                  if (unread > 0)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: kOrange,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                          unread > 99 ? '99+' : '$unread',
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold)),
                                    ),
                                  editDeleteMenu(
                                    onEdit: () => _editChat(context, cv),
                                    onDelete: () => _deleteChat(context, cv),
                                  ),
                                ]),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _newChat(context),
        icon: const Icon(Icons.add),
        label: Text(t('محادثة')),
      ),
    );
  }
}

class _UploadTask {
  final String name;
  int sent = 0;
  int? total;
  bool done = false;
  bool cancelled = false;
  String? error;
  final http.Client client = http.Client();
  _UploadTask(this.name, this.total);
  double? get fraction =>
      total == null || total == 0 ? null : (sent / total!).clamp(0, 1);
}

bool isImageName(String name) {
  final ext = name.split('.').last.toLowerCase();
  return const {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'heic', 'heif'}
      .contains(ext);
}

String guessMime(String name) {
  final ext = name.split('.').last.toLowerCase();
  return switch (ext) {
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'gif' => 'image/gif',
    'webp' => 'image/webp',
    'bmp' => 'image/bmp',
    'heic' => 'image/heic',
    'heif' => 'image/heif',
    'pdf' => 'application/pdf',
    'txt' => 'text/plain',
    'mp3' => 'audio/mpeg',
    'mp4' => 'video/mp4',
    _ => 'application/octet-stream',
  };
}

bool attachmentIsImage(Map<dynamic, dynamic> a) {
  final mime = '${a['mime'] ?? a['mime_type'] ?? ''}';
  if (mime.startsWith('image/')) return true;
  return isImageName('${a['name'] ?? a['file_name'] ?? ''}');
}

/// مرفق مختار لسه ما اتبعتش: معاينة فوق البوكس، والإرسال يدوي بس
class _PendingAttachment {
  final PlatformFile file;
  Uint8List? previewBytes;
  _PendingAttachment(this.file);
  String get name => file.name;
  int? get size => file.lengthSync();
  bool get isImage => isImageName(name);
}

class ChatPage extends StatefulWidget {
  final Map<String, dynamic> conversation;
  final List<dynamic> agents;
  final Stream<Map<String, dynamic>> events;

  /// رسالة نفتح الشات عندها ونبرزها (من البحث مثلًا)
  final int? highlightMessageId;
  const ChatPage(
      {super.key,
      required this.conversation,
      required this.agents,
      required this.events,
      this.highlightMessageId});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  List<dynamic> messages = [];
  final input = TextEditingController();
  final scroll = ScrollController();
  // أداء: الحالات سريعة التغير في ValueNotifiers معزولة، فالـtyping
  // والـstreaming delta والـmention والرفع ما يعيدوش بناء قائمة الرسائل
  final _typing = ValueNotifier<String>('');
  final _streaming = ValueNotifier<(String, String)>(('', ''));
  String _streamingBuffer = '';
  String _streamingNameBuffer = '';
  StreamSubscription? sub;
  Timer? _deltaTimer;
  Timer? _typingTimer;
  Timer? _draftTimer;
  Timer? _loadTimer;
  Timer? _uploadUiTimer;
  Completer<void>? _loadCompleter;
  final _mentionQuery = ValueNotifier<String?>(null);
  bool _nearBottom = true;
  bool _firstLoad = true;
  final List<_UploadTask> _uploads = [];
  final _uploadsVersion = ValueNotifier<int>(0);
  void _bumpUploads() => _uploadsVersion.value++;

  // تسجيل صوتي -> نص في البوكس، والإرسال يدوي دايمًا
  final _speech = stt.SpeechToText();
  bool _listening = false;
  bool _speechBusy = false;
  String _speechBase = '';
  String _speechLocaleLabel = '';
  bool _ignoreSpeechResults = false;

  // لغة الفويس: اختيار المستخدم الصريح (بيثبت) يغلب، وبعده لغة النص
  // المكتوب، وبعده لغة الواجهة. لغة نظام الجهاز الإنجليزية ما تغلبش أبدًا.
  String? _speechLangPref;
  String _speechLang = langNotifier.value == 'ar' ? 'ar' : 'en';

  // ريبلاي + مرفقات مستنية الإرسال + إبراز رسالة (بحث/اقتباس/مثبتة)
  final _inputFocus = FocusNode();
  Map<dynamic, dynamic>? _replyTo;
  final List<_PendingAttachment> _pendingAttachments = [];
  final Map<String, List<PlatformFile>> _pendingFilesByClient = {};
  final Map<String, List<int>> _uploadedIdsByClient = {};
  final Map<String, GlobalKey> _messageKeys = {};
  int? _highlightId;
  Timer? _highlightTimer;
  int _pinnedCycle = 0;

  int get convId => asInt(widget.conversation['id']);

  void _langChanged() {
    if (_speechLangPref == null) {
      _speechLang = langNotifier.value == 'ar' ? 'ar' : 'en';
    }
    if (mounted) setState(() {});
  }

  Future<void> _loadSpeechLangPref() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString('speechLang');
    if (!mounted || (v != 'ar' && v != 'en')) return;
    setState(() {
      _speechLangPref = v;
      _speechLang = v!;
    });
  }

  Future<void> _setSpeechLang(String v) async {
    if (_listening && v != _speechLang) await _stopSpeech();
    if (!mounted) return;
    setState(() {
      _speechLangPref = v;
      _speechLang = v;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('speechLang', v);
  }

  @override
  void initState() {
    super.initState();
    _highlightId = widget.highlightMessageId;
    _loadSpeechLangPref();
    langNotifier.addListener(_langChanged);
    input.addListener(_onInputChanged);
    scroll.addListener(() {
      if (!scroll.hasClients) return;
      _nearBottom =
          scroll.position.maxScrollExtent - scroll.position.pixels < 160;
    });
    _restore();
    sub = widget.events.listen(_onEvent);
  }

  /// الشات يرجع زي ما كان: مسودة + رسائل محفوظة فورًا، وبعدين تحديث
  /// من السيرفر وإعادة إرسال اللي ما وصلش (بنفس client_id فمش هيتكرر)
  Future<void> _restore() async {
    final draft = await ChatCache.loadDraft(convId);
    final cached = await ChatCache.loadMessages(convId);
    if (!mounted) return;
    setState(() {
      if (draft.isNotEmpty && input.text.isEmpty) input.text = draft;
      if (messages.isEmpty) messages = cached;
    });
    if (_highlightId == null) _toBottom();
    await load(immediate: true);
    _markRead();
    if (!mounted) return;
    for (final m in messages.toList()) {
      if (m is Map && (m['_pending'] == true || m['_failed'] == true)) {
        unawaited(_deliver(Map<dynamic, dynamic>.from(m), fromRestore: true));
      }
    }
  }

  void _onInputChanged() {
    if (_speechLangPref == null) {
      final script = _scriptLanguage(input.text);
      if (script != null && script != _speechLang && mounted) {
        setState(() => _speechLang = script);
      }
    }
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 350),
        () => ChatCache.saveDraft(convId, input.text));
    final q = _computeMentionQuery();
    if (q != _mentionQuery.value) _mentionQuery.value = q;
  }

  String? _computeMentionQuery() {
    final text = input.text;
    final i = text.lastIndexOf('@');
    if (i < 0 || text.substring(i).contains(' ')) return null;
    return text.substring(i + 1);
  }

  void _onEvent(Map<String, dynamic> e) {
    if (asInt(e['conversation_id']) != convId) return;
    switch (e['type']) {
      case 'message':
        _markRead();
        final payload = e['message'];
        if (payload is Map &&
            ('${payload['text'] ?? ''}'.isNotEmpty ||
                (payload['attachments'] is List &&
                    (payload['attachments'] as List).isNotEmpty))) {
          // الرسالة جت مع الحدث: نضيفها فورًا من غير طلب كامل
          _insertMessage(Map<dynamic, dynamic>.from(payload));
          _clearTypingStreaming();
        } else {
          _clearTypingStreaming();
          load();
        }
        break;
      case 'message_pinned':
      case 'message_unpinned':
      case 'message_updated':
      case 'message_deleted':
        load();
        break;
      case 'typing':
        final label = '${e['agent_name'] ?? ''} ${t('بيكتب…')}';
        if (label != _typing.value) _typing.value = label;
        _typingTimer?.cancel();
        _typingTimer = Timer(const Duration(seconds: 7), () {
          _typing.value = '';
        });
        break;
      case 'delta':
        _streamingBuffer += '${e['text'] ?? ''}';
        final name = '${e['agent_name'] ?? e['sender_name'] ?? ''}';
        if (name.isNotEmpty) _streamingNameBuffer = name;
        // throttle: تحديث فقاعة الـstreaming بس، مش الصفحة كلها
        _deltaTimer ??= Timer(const Duration(milliseconds: 80), () {
          _deltaTimer = null;
          _streaming.value = (_streamingBuffer, _streamingNameBuffer);
          if (_nearBottom) _toBottom();
        });
        break;
      default:
        if ('${e['type']}'.contains('pin')) load();
    }
  }

  void _clearTypingStreaming() {
    _typing.value = '';
    _streamingBuffer = '';
    _streamingNameBuffer = '';
    _streaming.value = ('', '');
  }

  String _messageKey(Map<dynamic, dynamic> m) {
    if (m['id'] != null) return 'id:${m['id']}';
    if (m['client_id'] != null) return 'client:${m['client_id']}';
    return 'text:${m['sender_name']}|${m['text']}|${m['created_at']}';
  }

  void _insertMessage(Map<dynamic, dynamic> incoming) {
    final key = _messageKey(incoming);
    final clientKey = incoming['client_id'] != null
        ? 'client:${incoming['client_id']}'
        : null;
    var replaced = false;
    final next = <dynamic>[];
    for (final m in messages) {
      if (m is Map &&
          (_messageKey(m) == key ||
              (clientKey != null && _messageKey(m) == clientKey) ||
              (incoming['id'] != null && m['id'] == incoming['id']))) {
        if (!replaced) {
          next.add({...m, ...incoming, '_pending': false, '_failed': false});
          replaced = true;
        }
        continue; // dedupe
      }
      next.add(m);
    }
    if (!replaced) next.add(incoming);
    if (!mounted) return;
    setState(() => messages = next);
    ChatCache.saveMessages(convId, messages);
    if (_nearBottom) _toBottom();
  }

  Future<void> load({bool immediate = false}) {
    if (immediate) {
      _loadTimer?.cancel();
      _loadTimer = null;
      final completer = _loadCompleter;
      _loadCompleter = null;
      return _loadNow().whenComplete(() => completer?.complete());
    }
    _loadCompleter ??= Completer<void>();
    _loadTimer ??= Timer(const Duration(milliseconds: 400), () {
      _loadTimer = null;
      final completer = _loadCompleter;
      _loadCompleter = null;
      _loadNow().whenComplete(() => completer?.complete());
    });
    return _loadCompleter!.future;
  }

  Future<void> _loadNow() async {
    try {
      final data = await api.get('/api/conversations/$convId/messages');
      if (!mounted) return;
      final server = asList(data, ['messages']);
      final seen = <String>{};
      final merged = <dynamic>[];
      for (final m in server) {
        if (m is! Map) continue;
        final key = _messageKey(m);
        final clientKey =
            m['client_id'] != null ? 'client:${m['client_id']}' : null;
        if (seen.contains(key) ||
            (clientKey != null && seen.contains(clientKey))) {
          continue;
        }
        seen.add(key);
        if (clientKey != null) seen.add(clientKey);
        merged.add(m);
      }
      // اللي لسه بيتبعت/ما اتبعتش يفضل ظاهر لحد ما يوصل فعلًا
      for (final m in messages) {
        if (m is Map && (m['_pending'] == true || m['_failed'] == true)) {
          final key = _messageKey(m);
          if (!seen.contains(key)) merged.add(m);
        }
      }
      setState(() => messages = merged);
      await ChatCache.saveMessages(convId, messages);
      if (_firstLoad && _highlightId != null) {
        _firstLoad = false;
        final id = _highlightId!;
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _scrollToMessage(id));
      } else {
        if (_firstLoad || _nearBottom) _toBottom();
        _firstLoad = false;
      }
    } catch (_) {
      // من غير اتصال: الشات المحفوظ يفضل ظاهر زي ما هو
      if (_firstLoad && _highlightId != null) {
        _firstLoad = false;
        final id = _highlightId!;
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _scrollToMessage(id));
      }
    }
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) {
          scroll.jumpTo(scroll.position.maxScrollExtent);
        }
      });

  void _setHighlight(int id) {
    _highlightTimer?.cancel();
    if (mounted) setState(() => _highlightId = id);
    _highlightTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _highlightId == id) {
        setState(() => _highlightId = null);
      }
    });
  }

  /// نقل لرسالة بالـid وإبرازها (اقتباس ريبلاي / شريط مثبتة / نتيجة بحث)
  Future<void> _scrollToMessage(int id) async {
    if (id == 0) return;
    _setHighlight(id);
    for (var attempt = 0; attempt < 24; attempt++) {
      final idx = messages
          .indexWhere((m) => m is Map && asInt(m['id']) == id);
      if (idx < 0) {
        if (attempt == 0) {
          await load(immediate: true);
          continue;
        }
        break;
      }
      final key = _messageKeys[_messageKey(messages[idx] as Map)];
      final ctx = key?.currentContext;
      if (ctx != null && ctx.mounted) {
        await Scrollable.ensureVisible(ctx,
            alignment: 0.35,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOut);
        return;
      }
      if (!scroll.hasClients) return;
      final pos = scroll.position;
      if (attempt == 0) {
        // تقدير متناسب مع مكان الرسالة، وبعدين نمشي بالشاشة
        final estimate =
            pos.maxScrollExtent * idx / (messages.isEmpty ? 1 : messages.length);
        scroll.jumpTo(estimate.clamp(0, pos.maxScrollExtent));
      } else {
        // الرسالة فوق ولا تحت الجزء المرسوم دلوقتي؟
        var firstBuilt = messages.length;
        var lastBuilt = -1;
        for (var i = 0; i < messages.length; i++) {
          final m = messages[i];
          if (m is Map &&
              _messageKeys[_messageKey(m)]?.currentContext != null) {
            if (i < firstBuilt) firstBuilt = i;
            if (i > lastBuilt) lastBuilt = i;
          }
        }
        final step = pos.viewportDimension * 0.9;
        final target = idx > lastBuilt
            ? pos.pixels + step
            : idx < firstBuilt
                ? pos.pixels - step
                : pos.pixels;
        scroll.jumpTo(target.clamp(0, pos.maxScrollExtent));
      }
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    if (mounted) snack(context, t('الرسالة الأصلية مش موجودة في الشات ده'));
  }

  String _messageSnippet(Map<dynamic, dynamic> m) {
    final text = '${m['text'] ?? ''}'.trim();
    if (text.isNotEmpty) return text;
    final atts = m['attachments'];
    if (atts is List && atts.isNotEmpty && atts.first is Map) {
      return '${(atts.first as Map)['name'] ?? t('مرفق')}';
    }
    final fileName = firstText(m, ['file_name', 'attachment_name']);
    return fileName.isNotEmpty ? fileName : t('مرفق');
  }

  void _setReply(Map<dynamic, dynamic> m) {
    setState(() => _replyTo = m);
    _inputFocus.requestFocus();
  }

  List<Map<dynamic, dynamic>> get _pinnedMessages {
    final pinned = <Map<dynamic, dynamic>>[
      for (final m in messages)
        if (m is Map && m['pinned_at'] != null) m,
    ];
    pinned.sort((a, b) => '${a['pinned_at']}'.compareTo('${b['pinned_at']}'));
    return pinned;
  }

  Future<void> _togglePin(Map<dynamic, dynamic> m) async {
    final id = asInt(m['id']);
    if (id == 0) return;
    final wasPinned = m['pinned_at'] != null;
    final old = m['pinned_at'];
    setState(() =>
        m['pinned_at'] = wasPinned ? null : DateTime.now().toIso8601String());
    try {
      if (wasPinned) {
        await api.delete('/api/messages/$id/pin');
      } else {
        await api.post('/api/messages/$id/pin', {});
      }
      if (mounted) {
        snack(context,
            t(wasPinned ? 'اتلغى تثبيت الرسالة' : 'اتثبتت الرسالة'));
      }
      load();
    } catch (e) {
      if (mounted) {
        setState(() => m['pinned_at'] = old);
        snack(context, errText(e));
      }
    }
  }

  void _messageMenu(Map<dynamic, dynamic> m) {
    final pinned = m['pinned_at'] != null;
    final text = '${m['text'] ?? ''}'.trim();
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (asInt(m['id']) != 0)
            ListTile(
              leading: const Icon(Icons.reply),
            title: Text(t('رد')),
              onTap: () {
                Navigator.pop(c);
                _setReply(m);
              },
            ),
          if (asInt(m['id']) != 0)
            ListTile(
              leading: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined),
              title: Text(t(pinned ? 'إلغاء التثبيت' : 'تثبيت الرسالة')),
              onTap: () {
                Navigator.pop(c);
                _togglePin(m);
              },
            ),
          if (text.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.copy),
              title: Text(t('نسخ النص')),
              onTap: () {
                Navigator.pop(c);
                copyText(context, text);
              },
            ),
        ]),
      ),
    );
  }

  /// إرسال متفائل: الرسالة تظهر فورًا، وبعدين توصل في الخلفية.
  /// لو فشلت بتفضل ظاهرة بعلامة "ما اتبعتش" وزر إعادة محاولة.
  Future<void> send() async {
    if (_listening) {
      _ignoreSpeechResults = true;
      try {
        await _speech.cancel();
      } catch (_) {}
      if (mounted) setState(() => _listening = false);
    }
    final text = input.text.trim();
    final attachments = List<_PendingAttachment>.of(_pendingAttachments);
    // من غير نص ومن غير مرفقات مفيش حاجة تتبعت؛ مرفق لوحده يتبعت عادي
    if (text.isEmpty && attachments.isEmpty) return;
    final reply = _replyTo;
    final clientId = newClientId();
    final msg = <dynamic, dynamic>{
      'client_id': clientId,
      'conversation_id': convId,
      'sender_type': 'user',
      'sender_name': '${api.user?['name'] ?? ''}',
      'text': text,
      'created_at': DateTime.now().toIso8601String(),
      '_pending': true,
      if (reply != null && asInt(reply['id']) != 0) ...{
        'reply_to_id': asInt(reply['id']),
        'reply_to': {
          'id': asInt(reply['id']),
          'sender_name': '${reply['sender_name'] ?? ''}',
          'text': _messageSnippet(reply),
        },
      },
      if (attachments.isNotEmpty)
        'attachments': [
          for (final a in attachments)
            <dynamic, dynamic>{
              'name': a.name,
              'size': a.size,
              'mime': guessMime(a.name),
              'url': '',
              if (a.previewBytes != null) '_bytes': a.previewBytes,
            },
        ],
    };
    if (attachments.isNotEmpty) {
      _pendingFilesByClient[clientId] = [for (final a in attachments) a.file];
    }
    input.clear();
    ChatCache.saveDraft(convId, '');
    setState(() {
      messages = [...messages, msg];
      _pendingAttachments.clear();
      _replyTo = null;
    });
    ChatCache.saveMessages(convId, messages);
    _nearBottom = true;
    _toBottom();
    unawaited(_deliver(msg));
  }

  Future<void> _deliver(Map<dynamic, dynamic> msg,
      {bool fromRestore = false}) async {
    // نشتغل على نفس النسخة اللي في القائمة
    Map<dynamic, dynamic>? target;
    for (final m in messages) {
      if (m is Map && m['client_id'] == msg['client_id']) target = m;
    }
    target ??= msg;
    target['_pending'] = true;
    target['_failed'] = false;
    if (mounted) setState(() {});
    final clientId = '${target['client_id']}';
    try {
      // المرفقات بتترفع الأول (raw يرجع file من غير رسالة)، وبعدين
      // الرسالة نفسها بـattachment_ids. اللي اترفع ما بيترفعش تاني
      // في إعادة المحاولة.
      final files = _pendingFilesByClient[clientId] ?? const <PlatformFile>[];
      final ids = List<int>.of(_uploadedIdsByClient[clientId] ??
          [for (final id in (target['attachment_ids'] as List? ?? [])) asInt(id)]);
      for (var i = ids.length; i < files.length; i++) {
        final uploaded = await _uploadAttachmentFile(files[i]);
        final fileId = asInt(uploaded['id']);
        if (fileId == 0) {
          throw ApiException(t('حصل خطأ، حاول تاني'));
        }
        ids.add(fileId);
        _uploadedIdsByClient[clientId] = List<int>.of(ids);
        target['attachment_ids'] = List<int>.of(ids);
        final atts = target['attachments'];
        if (atts is List && i < atts.length && atts[i] is Map) {
          (atts[i] as Map).addAll(uploaded);
        }
        if (mounted) setState(() {});
        await ChatCache.saveMessages(convId, messages);
      }
      final data = await api.post(
        '/api/conversations/$convId/messages',
        {
          'text': '${target['text']}',
          'client_id': target['client_id'],
          'tz_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
          if (target['reply_to_id'] != null)
            'reply_to_id': target['reply_to_id'],
          if (ids.isNotEmpty) 'attachment_ids': ids,
        },
        retryable: true, // نفس client_id، فإعادة 502 مش هتكرر الرسالة
        timeout: const Duration(seconds: 20),
      );
      target['_pending'] = false;
      target['_failed'] = false;
      final returned = data is Map
          ? (data['message'] is Map ? data['message'] as Map : data)
          : null;
      if (returned != null) {
        for (final k in [
          'id',
          'created_at',
          'reply_to_id',
          'reply_to',
          'pinned_at',
          'attachments',
        ]) {
          if (returned[k] != null) target[k] = returned[k];
        }
      }
      _pendingFilesByClient.remove(clientId);
      _uploadedIdsByClient.remove(clientId);
      if (mounted) setState(() {});
      await ChatCache.saveMessages(convId, messages);
      load(); // رد الـAI لو الـWS واقع
    } catch (e) {
      target['_pending'] = false;
      target['_failed'] = true;
      if (mounted) {
        setState(() {});
        if (!fromRestore) snack(context, errText(e));
      }
      await ChatCache.saveMessages(convId, messages);
    }
  }

  /// رفع مرفق واحد خام مع شريط تقدم، ويرجع بيانات الـfile من السيرفر
  Future<Map<dynamic, dynamic>> _uploadAttachmentFile(PlatformFile file) async {
    final task = _UploadTask(file.name, file.lengthSync());
    _uploads.add(task);
    _bumpUploads();
    try {
      final data = await api.uploadRaw(
        conversationId: convId,
        file: file,
        client: task.client,
        onProgress: (sent, total) {
          task.sent = sent;
          task.total = total;
          _uploadUiTimer ??= Timer(const Duration(milliseconds: 120), () {
            _uploadUiTimer = null;
            _bumpUploads(); // شريط الرفع بس
          });
        },
      );
      task.done = true;
      task.sent = task.total ?? task.sent;
      if (data is Map) {
        final f = data['file'];
        if (f is Map) return Map<dynamic, dynamic>.from(f);
        return Map<dynamic, dynamic>.from(data);
      }
      return {};
    } catch (e) {
      task.error = task.cancelled ? t('اتلغى الرفع') : errText(e);
      rethrow;
    } finally {
      task.client.close();
      _bumpUploads();
      Future<void>.delayed(const Duration(seconds: 4), () {
        _uploads.remove(task);
        _bumpUploads();
      });
    }
  }

  void _deleteLocalMessage(Map<dynamic, dynamic> msg) {
    setState(() => messages = [
          for (final m in messages)
            if (!(m is Map && m['client_id'] == msg['client_id'])) m,
        ]);
    ChatCache.saveMessages(convId, messages);
  }

  Future<void> _markRead() async {
    try {
      await api.post('/api/conversations/$convId/read', {});
    } catch (_) {}
  }

  Future<void> _stop() async {
    try {
      await api.post('/api/conversations/$convId/stop', {});
      if (!mounted) return;
      _clearTypingStreaming();
      snack(context, t('اتوقف الرد'));
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  // ---------- مرفقات واتساب: اختيار = معاينة بس، الإرسال يدوي ----------
  Future<void> _pickAttachments() async {
    final imageOnly = await showModalBottomSheet<bool>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_outlined, color: kTeal),
            title: Text(t('اختار صورة')),
            onTap: () => Navigator.pop(c, true),
          ),
          ListTile(
            leading: const Icon(Icons.insert_drive_file_outlined, color: kOrange),
            title: Text(t('اختار ملف')),
            onTap: () => Navigator.pop(c, false),
          ),
        ]),
      ),
    );
    if (imageOnly == null) return;
    List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
          type: imageOnly ? FileType.image : FileType.any);
    } catch (e) {
      if (mounted) snack(context, errText(e));
      return;
    }
    if (files.isEmpty || !mounted) return;
    final added = [for (final f in files) _PendingAttachment(f)];
    setState(() => _pendingAttachments.addAll(added));
    _inputFocus.requestFocus();
    // معاينة الصورة المحلية فورًا (لحد 20MB، الأكبر أيقونة بس)
    for (final a in added) {
      if (!a.isImage) continue;
      final size = a.size;
      if (size != null && size > 20 * 1024 * 1024) continue;
      try {
        final bytes = await a.file.readAsBytes();
        if (!mounted) return;
        if (_pendingAttachments.contains(a)) {
          setState(() => a.previewBytes = bytes);
        }
      } catch (_) {}
    }
  }

  // ---------- تسجيل صوتي: كلام -> نص في البوكس، وقف ثم Send يدوي ----------
  // لغة الكيبورد الحالية مش مكشوفة لأي تطبيق، فالاختيار بالترتيب:
  //  1) تبديل عربي/English اللي المستخدم اختاره (بيثبت في التفضيلات).
  //  2) لغة الحروف المكتوبة فعلًا في البوكس.
  //  3) لغة الواجهة (عربي -> ar_EG).
  // لغة نظام الجهاز الإنجليزية ما تغلبش العربي أبدًا، والـfallback
  // لو ar_EG مش متاح بيكون عربي تاني، مش إنجليزي.
  bool _speechGotResult = false;
  bool _speechRetried = false;
  String? _speechFallbackLocale;

  String? _scriptLanguage(String text) {
    var arabic = 0;
    var latin = 0;
    for (final rune in text.runes) {
      if (rune >= 0x0600 && rune <= 0x06FF) {
        arabic++;
      } else if ((rune >= 0x41 && rune <= 0x5A) ||
          (rune >= 0x61 && rune <= 0x7A)) {
        latin++;
      }
    }
    if (arabic == 0 && latin == 0) return null;
    return arabic >= latin ? 'ar' : 'en';
  }

  /// بيرجع (اللغة الأساسية، لغة fallback أو null).
  /// اللغة المطلوبة: اختيار المستخدم المثبت، وإلا لغة النص المكتوب،
  /// وإلا لغة الواجهة. عربي يعني ar_EG الأول وبعده أي عربي متاح —
  /// لغة نظام الجهاز (إنجليزي غالبًا) ما تدخلش في الاختيار خالص.
  Future<(String, String?)> _pickSpeechLocale() async {
    final desired = _speechLangPref ??
        _scriptLanguage(input.text) ??
        (langNotifier.value == 'ar' ? 'ar' : 'en');
    _speechLang = desired;
    final preferredId = desired == 'ar' ? 'ar_EG' : 'en_US';
    final preferredCountry = desired == 'ar' ? 'eg' : 'us';
    List<stt.LocaleName> locales = [];
    try {
      locales = await _speech.locales();
    } catch (_) {}
    String norm(String id) => id.toLowerCase().replaceAll('-', '_');
    // كل لغات نفس اللغة المطلوبة بس، المفضلة الأول
    final sameLang = [
      for (final l in locales)
        if (norm(l.localeId) == desired ||
            norm(l.localeId).startsWith('${desired}_'))
          l,
    ]..sort((a, b) {
        int rank(stt.LocaleName l) =>
            norm(l.localeId) == '${desired}_$preferredCountry' ? 0 : 1;
        return rank(a).compareTo(rank(b));
      });
    if (sameLang.isEmpty) {
      // المحرك ما أعلنش اللغة: نجرب ar_EG صراحة، والـfallback عربي برضه
      _speechLocaleLabel =
          desired == 'ar' ? 'العربية (مصر)' : 'English (US)';
      return (preferredId, desired == 'ar' ? 'ar' : 'en_GB');
    }
    final first = sameLang.first;
    _speechLocaleLabel = norm(first.localeId) == norm(preferredId)
        ? (desired == 'ar' ? 'العربية (مصر)' : 'English (US)')
        : first.name;
    return (
      first.localeId,
      sameLang.length > 1
          ? sameLang[1].localeId
          : (norm(first.localeId) == norm(preferredId)
              ? (desired == 'ar' ? 'ar' : 'en_GB')
              : preferredId),
    );
  }

  Future<void> _startListening(String localeId) async {
    await _speech.listen(
      onResult: (result) {
        if (_ignoreSpeechResults) return;
        final words = result.recognizedWords.trim();
        if (words.isEmpty || !mounted) return;
        _speechGotResult = true;
        final text = '$_speechBase$words';
        // من غير setState: الكنترولر بيحدث البوكس لوحده
        input.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      },
      listenOptions: stt.SpeechListenOptions(
        partialResults: true, // interim بيظهر في البوكس على طول
        localeId: localeId,
        listenMode: stt.ListenMode.dictation,
        cancelOnError: true,
        pauseFor: const Duration(seconds: 6),
        listenFor: const Duration(minutes: 3),
      ),
    );
    if (mounted) setState(() => _listening = true);
  }

  Future<void> _toggleSpeech() async {
    if (_listening) {
      await _stopSpeech();
      return;
    }
    if (_speechBusy) return;
    setState(() => _speechBusy = true);
    try {
      final available = await _speech.initialize(
        onError: (error) async {
          if (!mounted) return;
          // fallback: اللغة اترفضت قبل أي نتيجة -> جرّب اللغة التانية مرة
          final fallback = _speechFallbackLocale;
          if (error.permanent &&
              !_speechGotResult &&
              !_speechRetried &&
              fallback != null) {
            _speechRetried = true;
            _speechLocaleLabel = fallback.toLowerCase().startsWith('ar')
                ? 'العربية'
                : 'English';
            try {
              await _startListening(fallback);
              return;
            } catch (_) {}
          }
          if (!mounted) return;
          setState(() => _listening = false);
          if (error.permanent) {
            snack(context, t('حصل خطأ في التعرف على الكلام، حاول تاني'));
          }
        },
        onStatus: (status) {
          if ((status == 'done' || status == 'notListening') && mounted) {
            setState(() => _listening = false);
          }
        },
      );
      if (!available) {
        if (mounted) {
          snack(context,
              t('المايك/التعرف على الكلام مش متاح أو الإذن مرفوض. فعّل إذن المايك والتعرف على الكلام من إعدادات الجهاز وحاول تاني'));
        }
        return;
      }
      final (localeId, fallbackLocale) = await _pickSpeechLocale();
      _speechFallbackLocale = fallbackLocale;
      _speechGotResult = false;
      _speechRetried = false;
      _ignoreSpeechResults = false;
      final existing = input.text.trim();
      _speechBase = existing.isEmpty ? '' : '$existing ';
      await _startListening(localeId);
    } catch (_) {
      if (mounted) {
        setState(() => _listening = false);
        snack(context,
            t('المايك/التعرف على الكلام مش متاح أو الإذن مرفوض. فعّل إذن المايك والتعرف على الكلام من إعدادات الجهاز وحاول تاني'));
      }
    } finally {
      if (mounted) setState(() => _speechBusy = false);
    }
  }

  Future<void> _stopSpeech() async {
    try {
      await _speech.stop(); // النتيجة النهائية بتتكتب في البوكس، من غير إرسال
    } catch (_) {}
    if (mounted) setState(() => _listening = false);
  }

  String roleLabel(String? r) => switch (r) {
        'owner' => t('مالك'),
        'admin' => t('أدمن'),
        _ => t('عضو'),
      };

  Future<void> _changeGroupPhoto() async {
    final url = await pickAndUploadGroupPhoto(context, convId);
    if (url != null && url.isNotEmpty && mounted) {
      setState(() => widget.conversation['photo_url'] = url);
    }
  }

  Future<void> _members() async {
    List<dynamic> members = [];
    try {
      final data = await api.get('/api/conversations/$convId/members');
      members = asList(data, ['members']);
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
    if (!mounted) return;
    String inviteCode = firstText(widget.conversation, ['invite_code', 'code']);
    String inviteLink =
        firstText(widget.conversation, ['invite_link', 'link', 'url']);
    final emailInput = TextEditingController();
    String newRole = 'member';
    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) {
          Future<void> refresh() async {
            final data = await api.get('/api/conversations/$convId/members');
            setS(() => members = asList(data, ['members']));
          }

          Future<void> changeRole(Map<dynamic, dynamic> member) async {
            String role = '${member['role'] ?? 'member'}';
            if (role == 'owner') role = 'admin';
            final ok = await showDialog<bool>(
              context: c,
              builder: (d) => StatefulBuilder(
                builder: (d, setD) => AlertDialog(
                  title: Text(t('تغيير الدور')),
                  content: DropdownButtonFormField<String>(
                    initialValue: role,
                    decoration: InputDecoration(
                        labelText: t('الدور (قائد، منفذ، مراجع…)')),
                    items: [
                      DropdownMenuItem(value: 'member', child: Text(t('عضو'))),
                      DropdownMenuItem(value: 'admin', child: Text(t('أدمن'))),
                    ],
                    onChanged: (v) => setD(() => role = v ?? 'member'),
                  ),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(d, false),
                        child: Text(t('إلغاء'))),
                    FilledButton(
                        onPressed: () => Navigator.pop(d, true),
                        child: Text(t('حفظ'))),
                  ],
                ),
              ),
            );
            if (ok != true) return;
            try {
              final email = firstText(member, ['email']);
              final uid = member['user_id'] ?? member['id'];
              if (email.isNotEmpty) {
                // نفس endpoint الإضافة بيحدّث الدور لو العضو موجود
                await api.post('/api/conversations/$convId/members',
                    {'email': email, 'role': role});
              } else {
                await api.patch(
                    '/api/conversations/$convId/members/$uid', {'role': role});
              }
              await refresh();
              if (c.mounted) snack(c, t('اتحفظ'));
            } catch (e) {
              if (c.mounted) snack(c, errText(e));
            }
          }

          Future<void> removeMember(Map<dynamic, dynamic> member) async {
            final name = firstText(member, ['name', 'user_name', 'email']);
            if (!await confirmDelete(c, name)) return;
            try {
              final uid = member['user_id'] ?? member['id'];
              await api.delete('/api/conversations/$convId/members/$uid');
              await refresh();
              if (c.mounted) snack(c, t('اتحذف'));
            } catch (e) {
              if (c.mounted) snack(c, errText(e));
            }
          }

          final link =
              inviteLink.isNotEmpty ? inviteLink : inviteLinkFor(inviteCode);
          return AlertDialog(
            title: Text(t('أعضاء المحادثة')),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  // صورة الجروب + أيقونات الأعضاء صغيرة تحتها
                  groupAvatar(
                      widget.conversation,
                      [
                        for (final a in widget.agents)
                          if (a is Map &&
                              (widget.conversation['agent_ids'] as List? ?? [])
                                  .map(asInt)
                                  .contains(asInt(a['id'])))
                            a,
                      ],
                      radius: 34),
                  const SizedBox(height: 6),
                  miniMemberIcons([
                    for (final a in widget.agents)
                      if (a is Map &&
                          (widget.conversation['agent_ids'] as List? ?? [])
                              .map(asInt)
                              .contains(asInt(a['id'])))
                        a,
                  ], radius: 10),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final url = await pickAndUploadGroupPhoto(c, convId);
                      if (url != null && url.isNotEmpty) {
                        widget.conversation['photo_url'] = url;
                        setS(() {});
                        if (mounted) setState(() {});
                      }
                    },
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: Text(t('تغيير صورة الجروب')),
                  ),
                  const Divider(),
                  if (members.isEmpty)
                    Text(t('مفيش أعضاء لسه'))
                  else
                    for (final member in members)
                      if (member is Map)
                        ListTile(
                          dense: true,
                          leading: CircleAvatar(
                            backgroundColor: kTeal.withValues(alpha: 0.14),
                            child: Text(
                                (firstText(member, ['name', 'email']).isEmpty
                                    ? '?'
                                    : firstText(member, ['name', 'email'])[0]
                                        .toUpperCase()),
                                style: const TextStyle(
                                    color: kTeal, fontWeight: FontWeight.bold)),
                          ),
                          title: Text(firstText(member,
                              ['name', 'user_name', 'member_name', 'email'])),
                          subtitle: Text([
                            firstText(member, ['email']),
                            roleLabel(member['role']?.toString()),
                          ].where((x) => x.isNotEmpty).join(' • ')),
                          trailing: member['role'] == 'owner'
                              ? Chip(label: Text(t('مالك')))
                              : editDeleteMenu(
                                  onEdit: () => changeRole(member),
                                  onDelete: () => removeMember(member),
                                ),
                        ),
                  const Divider(),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(t('إضافة عضو بالإيميل'),
                        style: Theme.of(c).textTheme.titleSmall),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: emailInput,
                        keyboardType: TextInputType.emailAddress,
                        decoration:
                            InputDecoration(labelText: t('إيميل الشخص')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: newRole,
                      items: [
                        DropdownMenuItem(
                            value: 'member', child: Text(t('عضو'))),
                        DropdownMenuItem(
                            value: 'admin', child: Text(t('أدمن'))),
                      ],
                      onChanged: (v) => setS(() => newRole = v ?? 'member'),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      if (emailInput.text.trim().isEmpty) return;
                      try {
                        await api.post('/api/conversations/$convId/members', {
                          'email': emailInput.text.trim(),
                          'role': newRole,
                        });
                        emailInput.clear();
                        await refresh();
                        if (c.mounted) snack(c, t('اتحفظ'));
                      } catch (e) {
                        if (c.mounted) snack(c, errText(e));
                      }
                    },
                    icon: const Icon(Icons.person_add_outlined),
                    label: Text(t('إضافة')),
                  ),
                  const Divider(),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(t('دعوة عضو'),
                        style: Theme.of(c).textTheme.titleSmall),
                  ),
                  const SizedBox(height: 4),
                  Text(t('ابعت الكود ده للشخص عشان ينضم')),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: () async {
                      try {
                        final data = await api
                            .post('/api/conversations/$convId/invite-code', {});
                        if (data is Map) {
                          inviteCode = firstText(
                              data, ['invite_code', 'code', 'inviteCode']);
                          inviteLink =
                              firstText(data, ['invite_link', 'link', 'url']);
                          final nested = data['invite'];
                          if (inviteCode.isEmpty && nested is Map) {
                            inviteCode =
                                firstText(nested, ['invite_code', 'code']);
                            inviteLink = firstText(nested, ['link', 'url']);
                          }
                        }
                        setS(() {});
                      } catch (e) {
                        if (c.mounted) snack(c, errText(e));
                      }
                    },
                    icon: const Icon(Icons.link),
                    label: Text(t('إنشاء كود دعوة')),
                  ),
                  if (inviteCode.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: kOrange.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(16),
                        border:
                            Border.all(color: kOrange.withValues(alpha: 0.35)),
                      ),
                      child: Column(children: [
                        SelectableText(inviteCode,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 20,
                                letterSpacing: 1.2)),
                        const SizedBox(height: 6),
                        SelectableText(link,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12)),
                      ]),
                    ),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      FilledButton.tonalIcon(
                        onPressed: () => copyText(c, inviteCode),
                        icon: const Icon(Icons.copy),
                        label: Text(t('نسخ الكود')),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => copyText(c, link),
                        icon: const Icon(Icons.link),
                        label: Text(t('نسخ الرابط')),
                      ),
                      FilledButton.icon(
                        onPressed: () => shareText(
                            c,
                            '${t('انضم لمحادثة فريق الـAI')}: '
                            '${widget.conversation['title'] ?? ''}\n'
                            '${t('كود الدعوة')}: $inviteCode\n$link'),
                        icon: const Icon(Icons.share_outlined),
                        label: Text(t('مشاركة الدعوة')),
                      ),
                    ]),
                  ],
                ]),
              ),
            ),
            actions: [
              FilledButton(
                  onPressed: () => Navigator.pop(c), child: Text(t('تمام'))),
            ],
          );
        },
      ),
    );
  }

  Future<void> _notes() async {
    List<dynamic> notes = [];
    try {
      final data = await api.get('/api/conversations/$convId/notes');
      notes = asList(data, ['notes']);
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
    if (!mounted) return;
    final noteInput = TextEditingController();
    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text(t('ملاحظات المحادثة')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (notes.isEmpty)
                  Text(t('مفيش ملاحظات لسه'))
                else
                  for (final note in notes)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.sticky_note_2),
                      title: Text(note is Map
                          ? firstText(note, ['text', 'body', 'content'])
                          : '$note'),
                      subtitle: Text(note is Map
                          ? firstText(note, [
                              'author_name',
                              'sender_name',
                              'user_name',
                              'created_at'
                            ])
                          : ''),
                      trailing: note is Map && note['id'] != null
                          ? editDeleteMenu(
                              onEdit: () async {
                                final ctrl = TextEditingController(
                                    text: firstText(
                                        note, ['text', 'body', 'content']));
                                final ok = await showDialog<bool>(
                                  context: c,
                                  builder: (d) => AlertDialog(
                                    title: Text(t('تعديل الملاحظة')),
                                    content: TextField(
                                        controller: ctrl,
                                        maxLines: 4,
                                        autofocus: true),
                                    actions: [
                                      TextButton(
                                          onPressed: () =>
                                              Navigator.pop(d, false),
                                          child: Text(t('إلغاء'))),
                                      FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(d, true),
                                          child: Text(t('حفظ'))),
                                    ],
                                  ),
                                );
                                if (ok != true || ctrl.text.trim().isEmpty) {
                                  return;
                                }
                                try {
                                  await api.patch(
                                      '/api/conversations/$convId/notes/${note['id']}',
                                      {
                                        'text': ctrl.text.trim(),
                                        'body': ctrl.text.trim(),
                                        'content': ctrl.text.trim(),
                                      });
                                  final data = await api
                                      .get('/api/conversations/$convId/notes');
                                  setS(() => notes = asList(data, ['notes']));
                                  if (c.mounted) snack(c, t('اتحفظ'));
                                } catch (e) {
                                  if (c.mounted) snack(c, errText(e));
                                }
                              },
                              onDelete: () async {
                                if (!await confirmDelete(c)) return;
                                try {
                                  await api.delete(
                                      '/api/conversations/$convId/notes/${note['id']}');
                                  final data = await api
                                      .get('/api/conversations/$convId/notes');
                                  setS(() => notes = asList(data, ['notes']));
                                  if (c.mounted) snack(c, t('اتحذف'));
                                } catch (e) {
                                  if (c.mounted) snack(c, errText(e));
                                }
                              },
                            )
                          : null,
                    ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteInput,
                  maxLines: 3,
                  decoration: InputDecoration(
                      hintText: t('اكتب ملاحظة…'),
                      border: const OutlineInputBorder()),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c), child: Text(t('إلغاء'))),
            FilledButton(
              onPressed: () async {
                final value = noteInput.text.trim();
                if (value.isEmpty) return;
                try {
                  await api.post('/api/conversations/$convId/notes',
                      {'text': value, 'body': value, 'content': value});
                  noteInput.clear();
                  final data =
                      await api.get('/api/conversations/$convId/notes');
                  setS(() => notes = asList(data, ['notes']));
                } catch (e) {
                  if (c.mounted) snack(c, errText(e));
                }
              },
              child: Text(t('إضافة ملاحظة')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _files() async {
    List<dynamic> files = [];
    Future<void> fetch() async {
      dynamic data;
      try {
        data = await api.get('/api/conversations/$convId/files');
      } catch (_) {
        data = await api.get('/api/files?conversation_id=$convId');
      }
      files = asList(data, ['files']);
    }

    try {
      await fetch();
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text(t('ملفات المحادثة')),
          content: SizedBox(
            width: 460,
            child: files.isEmpty
                ? Text(t('مفيش ملفات لسه'))
                : SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      for (final file in files)
                        if (file is Map)
                          ListTile(
                            dense: true,
                            leading: const Icon(Icons.insert_drive_file),
                            title: Text(firstText(
                                file, ['name', 'filename', 'original_name'])),
                            subtitle: Text(firstText(
                                file, ['size', 'created_at', 'mime_type'])),
                            trailing: editDeleteMenu(
                              onEdit: () async {
                                final ctrl = TextEditingController(
                                    text: firstText(file,
                                        ['name', 'filename', 'original_name']));
                                final ok = await showDialog<bool>(
                                  context: c,
                                  builder: (d) => AlertDialog(
                                    title: Text(t('إعادة تسمية الملف')),
                                    content: TextField(
                                        controller: ctrl,
                                        autofocus: true,
                                        decoration: InputDecoration(
                                            labelText: t('اسم الملف'))),
                                    actions: [
                                      TextButton(
                                          onPressed: () =>
                                              Navigator.pop(d, false),
                                          child: Text(t('إلغاء'))),
                                      FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(d, true),
                                          child: Text(t('حفظ'))),
                                    ],
                                  ),
                                );
                                if (ok != true || ctrl.text.trim().isEmpty) {
                                  return;
                                }
                                try {
                                  await api.patch('/api/files/${file['id']}',
                                      {'name': ctrl.text.trim()});
                                  await fetch();
                                  setS(() {});
                                  if (c.mounted) snack(c, t('اتحفظ'));
                                } catch (e) {
                                  if (c.mounted) snack(c, errText(e));
                                }
                              },
                              onDelete: () async {
                                if (!await confirmDelete(
                                    c, firstText(file, ['name', 'filename']))) {
                                  return;
                                }
                                try {
                                  await api.delete('/api/files/${file['id']}');
                                  await fetch();
                                  setS(() {});
                                  if (c.mounted) snack(c, t('اتحذف'));
                                } catch (e) {
                                  if (c.mounted) snack(c, errText(e));
                                }
                              },
                              extra: [
                                PopupMenuItem(
                                    value: 'download',
                                    child: ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        leading: const Icon(Icons.download),
                                        title: Text(t('تنزيل')))),
                                PopupMenuItem(
                                    value: 'copy',
                                    child: ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        leading: const Icon(Icons.copy),
                                        title: Text(t('نسخ الرابط')))),
                              ],
                              onExtra: (v) {
                                final rawUrl = firstText(
                                    file, ['download_url', 'url', 'path']);
                                final url = api.absoluteUrl(rawUrl.isNotEmpty
                                    ? rawUrl
                                    : '/api/files/${file['id']}/download');
                                if (v == 'copy') copyText(c, url);
                                if (v == 'download') {
                                  _downloadFile(
                                      Map<dynamic, dynamic>.from(file));
                                }
                              },
                            ),
                            onTap: () =>
                                _downloadFile(Map<dynamic, dynamic>.from(file)),
                          ),
                    ]),
                  ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () {
                Navigator.pop(c);
                _pickAttachments();
              },
              icon: const Icon(Icons.upload_file_outlined),
              label: Text(t('رفع ملف')),
            ),
            FilledButton(
                onPressed: () => Navigator.pop(c), child: Text(t('تمام'))),
          ],
        ),
      ),
    );
  }

  Future<void> _downloadFile(Map<dynamic, dynamic> file) async {
    final rawUrl = firstText(file, ['download_url', 'url', 'path']);
    final url = api.absoluteUrl(
        rawUrl.isNotEmpty ? rawUrl : '/api/files/${file['id']}/download');
    final fileName = firstText(file, ['name', 'filename', 'original_name']);
    String info = '';
    String preview = '';
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text(fileName.isEmpty ? t('تنزيل') : fileName),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('رابط التنزيل')),
                    SelectableText(url),
                    if (info.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(info),
                    ],
                    if (preview.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(t('معاينة')),
                      SelectableText(preview),
                    ],
                  ]),
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () => copyText(c, url),
              icon: const Icon(Icons.copy),
              label: Text(t('نسخ')),
            ),
            FilledButton.icon(
              onPressed: () async {
                try {
                  final res = await api.rawGetUrl(url);
                  if (res.statusCode >= 400) {
                    throw Exception('${t('خطأ')} ${res.statusCode}');
                  }
                  info =
                      '${t('حجم الملف')}: ${(res.bodyBytes.length / 1024).toStringAsFixed(1)} KB';
                  if (res.bodyBytes.length < 30000) {
                    try {
                      preview = utf8.decode(res.bodyBytes);
                    } catch (_) {
                      preview = '';
                    }
                  }
                  setS(() {});
                  if (c.mounted) snack(c, t('تم التنزيل'));
                } catch (e) {
                  if (c.mounted) snack(c, errText(e));
                }
              },
              icon: const Icon(Icons.download),
              label: Text(t('تنزيل')),
            ),
            TextButton(
                onPressed: () => Navigator.pop(c), child: Text(t('إلغاء'))),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    langNotifier.removeListener(_langChanged);
    sub?.cancel();
    _deltaTimer?.cancel();
    _typingTimer?.cancel();
    _draftTimer?.cancel();
    _loadTimer?.cancel();
    _uploadUiTimer?.cancel();
    ChatCache.saveDraft(convId, input.text);
    _typing.dispose();
    _streaming.dispose();
    _mentionQuery.dispose();
    _uploadsVersion.dispose();
    _highlightTimer?.cancel();
    if (_listening) _speech.cancel();
    _inputFocus.dispose();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Map<dynamic, dynamic>? _agentForMessage(Map<dynamic, dynamic> m) {
    for (final a in widget.agents) {
      if (a is Map &&
          (a['id'] == m['agent_id'] ||
              a['id'] == m['sender_id'] ||
              a['name'] == m['sender_name'])) {
        return a;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final agentIds = {
      for (final id in (widget.conversation['agent_ids'] as List? ?? []))
        asInt(id)
    };
    final convAgents = [
      for (final a in widget.agents)
        if (a is Map && agentIds.contains(asInt(a['id']))) a,
    ];
    final narrowChat = MediaQuery.of(context).size.width < 600;
    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          // صورة الجروب (دوس عليها لتغييرها) + أعضاء صغيرين تحت العنوان
          Tooltip(
            message: t('تغيير صورة الجروب'),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _changeGroupPhoto,
              child: groupAvatar(widget.conversation, convAgents, radius: 19),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.conversation['title'] ?? t('محادثة'),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                if (convAgents.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  miniMemberIcons(convAgents, radius: 8),
                ],
              ],
            ),
          ),
        ]),
        actions: [
          IconButton(
              tooltip: t('مشاركة المحادثة'),
              icon: const Icon(Icons.share_outlined),
              onPressed: _members),
          IconButton(
              tooltip: t('أعضاء المحادثة'),
              icon: const Icon(Icons.people),
              onPressed: _members),
          IconButton(
              tooltip: t('ملاحظات المحادثة'),
              icon: const Icon(Icons.sticky_note_2),
              onPressed: _notes),
          IconButton(
              tooltip: t('ملفات المحادثة'),
              icon: const Icon(Icons.folder),
              onPressed: _files),
          IconButton(
              tooltip: t('إيقاف الرد'),
              icon: const Icon(Icons.stop_circle),
              onPressed: _stop),
        ],
      ),
      body: Column(children: [
        // شريط الرسالة المثبتة زي واتساب: دوس ينقلك ليها (وبيلف على
        // المثبتات لو أكتر من واحدة)، و× يلغي تثبيت اللي ظاهرة
        Builder(builder: (context) {
          final pinned = _pinnedMessages;
          if (pinned.isEmpty) return const SizedBox.shrink();
          final shown =
              pinned[pinned.length - 1 - (_pinnedCycle % pinned.length)];
          final cs = Theme.of(context).colorScheme;
          return Material(
            color: kOrange.withValues(alpha: 0.10),
            child: InkWell(
              onTap: () {
                _scrollToMessage(asInt(shown['id']));
                setState(() => _pinnedCycle++);
              },
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 7, 4, 7),
                child: Row(children: [
                  const Icon(Icons.push_pin, size: 18, color: kOrange),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                            pinned.length > 1
                                ? '${t('رسالة مثبتة')} (${pinned.length})'
                                : t('رسالة مثبتة'),
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: kOrange)),
                        Text(
                            '${shown['sender_name'] ?? ''}: ${_messageSnippet(shown)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13, color: cs.onSurface)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: t('إلغاء التثبيت'),
                    icon: const Icon(Icons.close, size: 18),
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      setState(() => _pinnedCycle = 0);
                      _togglePin(shown);
                    },
                  ),
                ]),
              ),
            ),
          );
        }),
        Expanded(
          child: RepaintBoundary(
            child: ListView.builder(
              controller: scroll,
              padding: const EdgeInsets.all(12),
              // عنصر أخير ثابت للـstreaming: بيتبني لوحده مع كل delta
              itemCount: messages.length + 1,
              itemBuilder: (_, i) {
                if (i == messages.length) {
                  return ValueListenableBuilder<(String, String)>(
                    valueListenable: _streaming,
                    builder: (_, value, __) {
                      final (text, name) = value;
                      if (text.isEmpty) return const SizedBox.shrink();
                      return _bubble(
                        context,
                        name.isEmpty ? t('بيرد دلوقتي…') : name,
                        text,
                        false,
                        agent: name.isEmpty
                            ? null
                            : _agentForMessage({'sender_name': name}),
                      );
                    },
                  );
                }
                final m = messages[i] as Map<dynamic, dynamic>;
                final mine = m['sender_type'] == 'user';
                final highlighted =
                    _highlightId != null && asInt(m['id']) == _highlightId;
                return KeyedSubtree(
                  key: _messageKeys.putIfAbsent(
                      _messageKey(m), () => GlobalKey()),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    decoration: BoxDecoration(
                      color: highlighted
                          ? kOrange.withValues(alpha: 0.20)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: _bubble(
                      context,
                      '${m['sender_name'] ?? ''}',
                      '${m['text'] ?? ''}',
                      mine,
                      system: m['sender_type'] == 'system',
                      agent: mine ? null : _agentForMessage(m),
                      time: firstText(m, ['created_at', 'time']),
                      pending: m['_pending'] == true,
                      failed: m['_failed'] == true,
                      message: m,
                      onRetry: () => _deliver(m),
                      onDeleteLocal: () => _deleteLocalMessage(m),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        ValueListenableBuilder<String>(
          valueListenable: _typing,
          builder: (_, typing, __) => typing.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(typing,
                          style:
                              const TextStyle(fontStyle: FontStyle.italic)))),
        ),
        ValueListenableBuilder<String>(
          valueListenable: _typing,
          builder: (_, typing, __) => ValueListenableBuilder<(String, String)>(
            valueListenable: _streaming,
            builder: (_, streaming, __) => typing.isEmpty &&
                    streaming.$1.isEmpty
                ? const SizedBox.shrink()
                : Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FilledButton.tonalIcon(
                        onPressed: _stop,
                        icon: const Icon(Icons.stop),
                        label: Text(t('إيقاف الرد')),
                      ),
                    ),
                  ),
          ),
        ),
        ValueListenableBuilder<int>(
          valueListenable: _uploadsVersion,
          builder: (_, __, ___) => _uploads.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                  child: Column(children: [
                    for (final task in _uploads)
                      Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                          child: Row(children: [
                            Icon(
                                task.done
                                    ? Icons.check_circle_outline
                                    : task.error != null
                                        ? Icons.error_outline
                                        : Icons.upload_file_outlined,
                                color: task.done
                                    ? Colors.green
                                    : task.error != null
                                        ? const Color(0xFFC75146)
                                        : kOrange),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(task.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                  const SizedBox(height: 4),
                                  LinearProgressIndicator(
                                      value: task.done ? 1 : task.fraction),
                                  const SizedBox(height: 3),
                                  Text(
                                    task.error ??
                                        (task.done
                                            ? t('اترفع الملف')
                                            : '${t('بيترفع…')} ${formatBytes(task.sent)}'
                                                '${task.total != null ? ' / ${formatBytes(task.total!)}' : ''}'
                                                '${task.fraction != null ? ' • ${(task.fraction! * 100).round()}%' : ''}'),
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: task.error != null
                                            ? const Color(0xFFC75146)
                                            : null),
                                  ),
                                ],
                              ),
                            ),
                            if (!task.done && task.error == null)
                              IconButton(
                                tooltip: t('إلغاء الرفع'),
                                icon: const Icon(Icons.close),
                                onPressed: () {
                                  task.cancelled = true;
                                  task.client.close();
                                },
                              )
                            else
                              IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: () {
                                  _uploads.remove(task);
                                  _bumpUploads();
                                },
                              ),
                          ]),
                        ),
                      ),
                  ]),
                ),
        ),
        if (_listening)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFC75146).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: const Color(0xFFC75146).withValues(alpha: 0.4)),
              ),
              child: Row(children: [
                const Icon(Icons.mic, color: Color(0xFFC75146), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                      '${t('بيسمع… اتكلم، وبعدين وقّف ودوس إرسال بنفسك')}'
                      '${_speechLocaleLabel.isEmpty ? '' : ' • $_speechLocaleLabel'}',
                      style: const TextStyle(fontSize: 13)),
                ),
                TextButton.icon(
                  onPressed: _stopSpeech,
                  icon: const Icon(Icons.stop, size: 16),
                  label: Text(t('وقف التسجيل')),
                ),
              ]),
            ),
          ),
        if (_replyTo != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Container(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 8),
              decoration: BoxDecoration(
                color: kTeal.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
                border: const BorderDirectional(
                    start: BorderSide(color: kTeal, width: 4)),
              ),
              child: Row(children: [
                const Icon(Icons.reply, size: 18, color: kTeal),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                          '${t('الرد على')} ${_replyTo!['sender_name'] ?? ''}',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: kTeal)),
                      Text(_messageSnippet(_replyTo!),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: t('إلغاء الرد'),
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() => _replyTo = null),
                ),
              ]),
            ),
          ),
        if (_pendingAttachments.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 84,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _pendingAttachments.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final a = _pendingAttachments[i];
                      return Stack(children: [
                        Container(
                          width: 84,
                          height: 84,
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                                color: Theme.of(context)
                                    .colorScheme
                                    .outlineVariant),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: a.previewBytes != null
                              ? Image.memory(a.previewBytes!,
                                  fit: BoxFit.cover,
                                  cacheWidth: 336,
                                  errorBuilder: (_, __, ___) => const Icon(
                                      Icons.image_outlined,
                                      size: 32,
                                      color: kTeal))
                              : Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                          a.isImage
                                              ? Icons.image_outlined
                                              : Icons.insert_drive_file_outlined,
                                          size: 28,
                                          color: kTeal),
                                      const SizedBox(height: 4),
                                      Text(a.name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(fontSize: 10.5)),
                                      if (a.size != null)
                                        Text(formatBytes(a.size!),
                                            style:
                                                const TextStyle(fontSize: 10)),
                                    ],
                                  ),
                                ),
                        ),
                        PositionedDirectional(
                          top: 2,
                          end: 2,
                          child: Material(
                            color: Colors.black.withValues(alpha: 0.55),
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => setState(
                                  () => _pendingAttachments.remove(a)),
                              child: Tooltip(
                                message: t('شيل المرفق'),
                                child: const Padding(
                                  padding: EdgeInsets.all(3),
                                  child: Icon(Icons.close,
                                      size: 15, color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ]);
                    },
                  ),
                ),
                const SizedBox(height: 3),
                Text(t('هيتبعت لما تدوس إرسال'),
                    style: TextStyle(
                        fontSize: 11.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
        // تبديل لغة الفويس واضح وبيثبت: عربي / English
        Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
              narrowChat ? 10 : 12, narrowChat ? 2 : 6, 12, 0),
          child: Row(children: [
            const Icon(Icons.mic_none, size: 16, color: kTeal),
            const SizedBox(width: 5),
            if (!narrowChat) ...[
              Text(t('لغة التسجيل الصوتي'),
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600)),
              const SizedBox(width: 10),
            ],
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'ar', label: Text('عربي')),
                ButtonSegment(value: 'en', label: Text('English')),
              ],
              selected: {_speechLang},
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.bold),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onSelectionChanged: (v) => _setSpeechLang(v.first),
            ),
          ]),
        ),
        ValueListenableBuilder<String?>(
          valueListenable: _mentionQuery,
          builder: (_, mentionQuery, __) {
            if (mentionQuery == null) return const SizedBox.shrink();
            final q = mentionQuery.toLowerCase();
            final source =
                convAgents.isNotEmpty ? convAgents : widget.agents;
            final suggestions = source
                .where((a) =>
                    '${a['name']}'.toLowerCase().contains(q))
                .toList();
            final showAll =
                q.isEmpty || 'all'.startsWith(q) || 'الكل'.contains(mentionQuery);
            if (suggestions.isEmpty && !showAll) {
              return const SizedBox.shrink();
            }
            void insertMention(String name) {
              final text = input.text;
              input.text =
                  '${text.substring(0, text.lastIndexOf('@'))}@$name ';
              input.selection = TextSelection.fromPosition(
                  TextPosition(offset: input.text.length));
              _inputFocus.requestFocus();
            }

            return SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                children: [
                  if (showAll)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ActionChip(
                        avatar: const Icon(Icons.groups, size: 17, color: kOrange),
                        label: Text('@all • ${t('الكل')}'),
                        onPressed: () => insertMention('all'),
                      ),
                    ),
                  for (final a in suggestions)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ActionChip(
                        avatar: agentAvatar(a as Map, radius: 11),
                        label: Text('@${a['name']}'),
                        onPressed: () => insertMention('${a['name']}'),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                narrowChat ? 4 : 8, 4, narrowChat ? 8 : 12, narrowChat ? 8 : 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              IconButton(
                tooltip: '${t('رفع ملف')} — ${t('ارفع أي ملف بأي حجم')}',
                icon: const Icon(Icons.attach_file),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.all(narrowChat ? 6 : 8),
                constraints: BoxConstraints(
                    minWidth: narrowChat ? 38 : 48,
                    minHeight: narrowChat ? 42 : 48),
                onPressed: _pickAttachments,
              ),
              IconButton(
                tooltip: _listening ? t('وقف التسجيل') : t('تسجيل صوتي'),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.all(narrowChat ? 6 : 8),
                constraints: BoxConstraints(
                    minWidth: narrowChat ? 38 : 48,
                    minHeight: narrowChat ? 42 : 48),
                icon: _speechBusy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(_listening ? Icons.stop_circle : Icons.mic_none,
                        color: _listening ? const Color(0xFFC75146) : null),
                onPressed: _speechBusy ? null : _toggleSpeech,
              ),
              Expanded(
                child: Focus(
                  onKeyEvent: (node, event) {
                    if (event is KeyDownEvent &&
                        (event.logicalKey == LogicalKeyboardKey.enter ||
                            event.logicalKey ==
                                LogicalKeyboardKey.numpadEnter)) {
                      if (HardwareKeyboard.instance.isShiftPressed) {
                        final sel = input.selection;
                        final text = input.text;
                        final start = sel.start < 0 ? text.length : sel.start;
                        final end = sel.end < 0 ? text.length : sel.end;
                        input.value = TextEditingValue(
                          text: text.replaceRange(start, end, '\n'),
                          selection: TextSelection.collapsed(offset: start + 1),
                        );
                      } else {
                        send();
                      }
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: TextField(
                    controller: input,
                    focusNode: _inputFocus,
                    minLines: 1,
                    maxLines: narrowChat ? 4 : 5,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      isDense: narrowChat,
                      hintText: narrowChat
                          ? t('اكتب رسالة… استخدم @ لمنشن AI')
                          : t('اكتب رسالة… @ لمنشن AI — Enter للإرسال، Shift+Enter لسطر جديد'),
                      hintMaxLines: 1,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24)),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(
                              color: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant)),
                      focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide:
                              const BorderSide(color: kOrange, width: 1.6)),
                      contentPadding: EdgeInsets.symmetric(
                          horizontal: narrowChat ? 14 : 18,
                          vertical: narrowChat ? 10 : 14),
                    ),
                  ),
                ),
              ),
              SizedBox(width: narrowChat ? 6 : 8),
              Container(
                decoration:
                    const BoxDecoration(color: kOrange, shape: BoxShape.circle),
                child: IconButton(
                  tooltip: t('إرسال'),
                  icon: const Icon(Icons.send, color: Colors.white),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.all(narrowChat ? 9 : 12),
                  constraints: BoxConstraints(
                      minWidth: narrowChat ? 42 : 48,
                      minHeight: narrowChat ? 42 : 48),
                  onPressed: send,
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _quoteWidget(Map<dynamic, dynamic> reply, bool mine) {
    final cs = Theme.of(context).colorScheme;
    final replyId = asInt(reply['id']);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: replyId == 0 ? null : () => _scrollToMessage(replyId),
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 10, 6),
        decoration: BoxDecoration(
          color: mine
              ? Colors.white.withValues(alpha: 0.20)
              : kTeal.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
          border: BorderDirectional(
              start: BorderSide(color: mine ? Colors.white : kTeal, width: 4)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${reply['sender_name'] ?? ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: mine ? Colors.white : kTeal)),
          Text('${reply['text'] ?? ''}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 12.5,
                  color: mine
                      ? Colors.white.withValues(alpha: 0.92)
                      : cs.onSurfaceVariant)),
        ]),
      ),
    );
  }

  void _showImagePreview(Map<dynamic, dynamic> att) {
    final bytes = att['_bytes'];
    final url = '${att['url'] ?? ''}';
    showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppBar(
            automaticallyImplyLeading: false,
            title: Text('${att['name'] ?? t('صورة')}',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(c)),
            ],
          ),
          Flexible(
            child: InteractiveViewer(
              child: bytes is Uint8List
                  ? Image.memory(bytes, fit: BoxFit.contain)
                  : Image.network(
                      api.absoluteUrl(url),
                      fit: BoxFit.contain,
                      headers: {
                        if (api.token != null)
                          'Authorization': 'Bearer ${api.token}',
                        ...tunnelHeadersFor(api.absoluteUrl(url)),
                      },
                      errorBuilder: (_, __, ___) => Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(t('حصل خطأ، حاول تاني')),
                      ),
                    ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _attachmentWidget(Map<dynamic, dynamic> att, bool mine) {
    final cs = Theme.of(context).colorScheme;
    final name = '${att['name'] ?? att['file_name'] ?? t('مرفق')}';
    final url = '${att['url'] ?? ''}';
    final bytes = att['_bytes'];
    final size = asInt(att['size']);
    if (attachmentIsImage(att) && (bytes is Uint8List || url.isNotEmpty)) {
      final screenW = MediaQuery.of(context).size.width;
      final imgW = screenW > 860 ? 248.0 : (screenW * 0.78 - 28).clamp(160.0, 248.0);
      final imgH = imgW * 0.75;
      final image = bytes is Uint8List
          ? Image.memory(bytes,
              width: imgW,
              height: imgH,
              fit: BoxFit.cover,
              cacheWidth: 744,
              errorBuilder: (_, __, ___) => SizedBox(
                  width: imgW,
                  height: 120,
                  child: const Icon(Icons.broken_image_outlined, size: 40)))
          : Image.network(
              api.absoluteUrl(url),
              width: imgW,
              height: imgH,
              fit: BoxFit.cover,
              cacheWidth: 744,
              headers: {
                if (api.token != null) 'Authorization': 'Bearer ${api.token}',
                ...tunnelHeadersFor(api.absoluteUrl(url)),
              },
              loadingBuilder: (_, child, progress) => progress == null
                  ? child
                  : SizedBox(
                      width: imgW,
                      height: imgH,
                      child: const Center(child: CircularProgressIndicator())),
              errorBuilder: (_, __, ___) => SizedBox(
                  width: imgW,
                  height: 120,
                  child: const Icon(Icons.broken_image_outlined, size: 40)),
            );
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _showImagePreview(att),
        child: ClipRRect(borderRadius: BorderRadius.circular(14), child: image),
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: url.isEmpty && att['id'] == null
          ? null
          : () => _downloadFile(Map<dynamic, dynamic>.from(att)),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 260),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: mine
              ? Colors.white.withValues(alpha: 0.18)
              : cs.surfaceContainerHighest.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(
              attachmentIsImage(att)
                  ? Icons.image_outlined
                  : Icons.insert_drive_file_outlined,
              size: 22,
              color: mine ? Colors.white : kTeal),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: mine ? Colors.white : cs.onSurface)),
                if (size > 0)
                  Text(formatBytes(size),
                      style: TextStyle(
                          fontSize: 11,
                          color: mine
                              ? Colors.white.withValues(alpha: 0.8)
                              : cs.onSurfaceVariant)),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _bubble(BuildContext context, String name, String text, bool mine,
      {bool system = false,
      Map<dynamic, dynamic>? agent,
      String time = '',
      bool pending = false,
      bool failed = false,
      Map<dynamic, dynamic>? message,
      VoidCallback? onRetry,
      VoidCallback? onDeleteLocal}) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final width = MediaQuery.of(context).size.width;
    if (system) {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(text,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        ),
      );
    }
    final timeLabel =
        time.length > 16 && (time.contains('T') || time.contains(' '))
            ? time.substring(11, 16)
            : time;
    // اقتباس الريبلاي: من reply_to، وإلا ندور على الأصلية بالـid
    Map<dynamic, dynamic>? reply;
    if (message != null) {
      if (message['reply_to'] is Map) {
        reply = message['reply_to'] as Map;
      } else if (message['reply_to_id'] != null) {
        for (final m in messages) {
          if (m is Map && asInt(m['id']) == asInt(message['reply_to_id'])) {
            reply = {
              'id': m['id'],
              'sender_name': m['sender_name'],
              'text': _messageSnippet(m),
            };
            break;
          }
        }
      }
    }
    final attachments = <Map<dynamic, dynamic>>[
      if (message?['attachments'] is List)
        for (final a in message!['attachments'] as List)
          if (a is Map) a,
    ];
    final legacyFile = message == null || attachments.isNotEmpty
        ? ''
        : firstText(message, ['file_name', 'attachment_name']);
    final pinned = message?['pinned_at'] != null;
    final bubble = Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      constraints:
          BoxConstraints(maxWidth: width * (width > 860 ? 0.62 : 0.78)),
      decoration: BoxDecoration(
        color: mine ? kOrange : (dark ? const Color(0xFF211B15) : Colors.white),
        border: failed
            ? Border.all(color: const Color(0xFFC75146), width: 1.4)
            : mine
                ? null
                : Border.all(color: cs.outlineVariant),
        borderRadius: BorderRadiusDirectional.only(
          topStart: const Radius.circular(20),
          topEnd: const Radius.circular(20),
          bottomStart: Radius.circular(mine ? 20 : 6),
          bottomEnd: Radius.circular(mine ? 6 : 20),
        ),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.25 : 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (!mine && name.isNotEmpty) ...[
          Text(name,
              style: const TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 12.5, color: kTeal)),
          const SizedBox(height: 3),
        ],
        if (reply != null) ...[
          _quoteWidget(reply, mine),
          const SizedBox(height: 6),
        ],
        for (final att in attachments) ...[
          _attachmentWidget(att, mine),
          const SizedBox(height: 6),
        ],
        if (legacyFile.isNotEmpty) ...[
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.insert_drive_file_outlined,
                size: 16, color: mine ? Colors.white : kTeal),
            const SizedBox(width: 6),
            Flexible(
                child: Text(legacyFile,
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: mine ? Colors.white : cs.onSurface))),
          ]),
          if (text.isNotEmpty) const SizedBox(height: 4),
        ],
        if (text.isNotEmpty)
          Text(text,
              style: TextStyle(
                  fontSize: 15,
                  height: 1.45,
                  color: mine ? Colors.white : cs.onSurface)),
        const SizedBox(height: 4),
        Row(mainAxisSize: MainAxisSize.min, children: [
          if (pinned) ...[
            Icon(Icons.push_pin,
                size: 12,
                color: mine
                    ? Colors.white.withValues(alpha: 0.85)
                    : kOrange),
            const SizedBox(width: 4),
          ],
          if (timeLabel.isNotEmpty)
            Text(timeLabel,
                style: TextStyle(
                    fontSize: 10.5,
                    color: mine
                        ? Colors.white.withValues(alpha: 0.75)
                        : cs.onSurfaceVariant)),
          if (pending) ...[
            const SizedBox(width: 6),
            Icon(Icons.schedule,
                size: 12,
                color: mine
                    ? Colors.white.withValues(alpha: 0.85)
                    : cs.onSurfaceVariant),
            const SizedBox(width: 3),
            Text(t('بيتبعت…'),
                style: TextStyle(
                    fontSize: 10.5,
                    color: mine
                        ? Colors.white.withValues(alpha: 0.85)
                        : cs.onSurfaceVariant)),
          ],
          if (failed) ...[
            const SizedBox(width: 6),
            const Icon(Icons.error_outline, size: 13, color: Color(0xFFC75146)),
            const SizedBox(width: 3),
            Text(t('ما اتبعتش'),
                style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFC75146))),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 14),
              label: Text(t('إعادة المحاولة')),
              style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor:
                      mine ? Colors.white : const Color(0xFFC75146)),
            ),
            IconButton(
              tooltip: t('حذف'),
              icon: Icon(Icons.delete_outline,
                  size: 16, color: mine ? Colors.white : null),
              visualDensity: VisualDensity.compact,
              onPressed: onDeleteLocal,
            ),
          ],
        ]),
      ]),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment:
            mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine) ...[
            agent != null
                ? agentAvatar(agent, radius: 16)
                : agentAvatar({'name': name}, radius: 16),
            const SizedBox(width: 8),
          ],
          Flexible(
            // ضغط مطول (أو كليك يمين) = قائمة رد/تثبيت/نسخ
            child: message == null
                ? bubble
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onLongPress: () => _messageMenu(message),
                    onSecondaryTap: () => _messageMenu(message),
                    child: bubble,
                  ),
          ),
        ],
      ),
    );
  }
}

// ---------- الـAI ----------
// ---------- كتالوج خدمات الـAI (قائمة محلية، المشهورين الأول) ----------
// كل عنصر: [id, الاسم, الطريقة api|bridge|both|demo, الفئة, أسماء بحث بديلة]
const _catalogRaw = <List<String>>[
  // المشهورين
  ['muse', 'Muse', 'bridge', 'popular'],
  ['claude', 'Claude', 'both', 'popular', 'anthropic'],
  ['chatgpt', 'ChatGPT', 'api', 'popular', 'openai gpt'],
  ['codex', 'Codex', 'bridge', 'popular', 'openai'],
  ['gemini', 'Gemini', 'both', 'popular', 'google'],
  ['instinct', 'Instinct', 'bridge', 'popular'],
  ['grok', 'Grok', 'both', 'popular', 'xai x'],
  ['manus', 'Manus', 'bridge', 'popular'],
  ['kimi', 'Kimi', 'both', 'popular', 'moonshot'],
  ['qwen', 'Qwen', 'both', 'popular', 'alibaba'],
  ['cursor', 'Cursor', 'bridge', 'popular'],
  ['copilot', 'Copilot', 'bridge', 'popular', 'microsoft github'],
  ['openclaw', 'OpenClaw', 'bridge', 'popular'],
  ['perplexity', 'Perplexity', 'both', 'popular'],
  ['deepseek', 'DeepSeek', 'both', 'popular'],
  ['custom_api', 'API مخصص', 'api', 'popular', 'custom openai compatible'],
  ['bridge', 'AI صاحب حساب', 'bridge', 'popular', 'account agent'],
  ['demo', 'تجريبي', 'demo', 'popular', 'demo test'],
  // نماذج ومزودين API
  ['mistral', 'Mistral', 'api', 'api'],
  ['cohere', 'Cohere', 'api', 'api'],
  ['together', 'Together AI', 'api', 'api'],
  ['fireworks', 'Fireworks AI', 'api', 'api'],
  ['openrouter', 'OpenRouter', 'api', 'api'],
  ['huggingface', 'Hugging Face', 'api', 'api', 'hf huggingface'],
  ['replicate', 'Replicate', 'api', 'api'],
  ['groq', 'Groq', 'api', 'api'],
  ['cerebras', 'Cerebras', 'api', 'api'],
  ['sambanova', 'SambaNova', 'api', 'api'],
  ['siliconflow', 'SiliconFlow', 'api', 'api'],
  ['novita', 'Novita AI', 'api', 'api'],
  ['hyperbolic', 'Hyperbolic', 'api', 'api'],
  ['ai21', 'AI21', 'api', 'api'],
  ['reka', 'Reka', 'api', 'api'],
  ['writer', 'Writer', 'api', 'api'],
  ['meta_llama', 'Meta Llama', 'api', 'api', 'llama meta'],
  [
    'azure_openai',
    'Microsoft Azure AI',
    'api',
    'api',
    'azure openai microsoft'
  ],
  ['bedrock', 'Amazon Bedrock', 'api', 'api', 'aws amazon'],
  ['watsonx', 'IBM watsonx', 'api', 'api', 'ibm'],
  [
    'cloudflare_workers_ai',
    'Cloudflare Workers AI',
    'api',
    'api',
    'cloudflare'
  ],
  ['nvidia_nim', 'NVIDIA NIM', 'api', 'api', 'nvidia'],
  ['glm', 'GLM (Zhipu)', 'both', 'api', 'zhipu chatglm'],
  ['minimax', 'MiniMax', 'api', 'api'],
  ['yi', 'Yi (01.AI)', 'api', 'api'],
  ['doubao', 'Doubao', 'api', 'api', 'bytedance'],
  ['hunyuan', 'Hunyuan', 'api', 'api', 'tencent'],
  ['ernie', 'ERNIE', 'api', 'api', 'baidu'],
  ['spark', 'iFlytek Spark', 'api', 'api', 'iflytek'],
  ['stepfun', 'StepFun', 'api', 'api'],
  ['baichuan', 'Baichuan', 'api', 'api'],
  ['sensenova', 'SenseNova', 'api', 'api'],
  ['internlm', 'InternLM', 'api', 'api'],
  ['skywork', 'Skywork', 'api', 'api'],
  ['aleph_alpha', 'Aleph Alpha', 'api', 'api'],
  ['voyage', 'Voyage AI', 'api', 'api'],
  ['jina', 'Jina AI', 'api', 'api'],
  ['baseten', 'Baseten', 'api', 'api'],
  ['modal', 'Modal', 'api', 'api'],
  ['fal', 'fal.ai', 'api', 'api'],
  ['poe', 'Poe', 'both', 'api', 'quora'],
  ['character_ai', 'Character.AI', 'bridge', 'api'],
  ['pi', 'Pi', 'bridge', 'api', 'inflection'],
  // وكلاء برمجة
  ['openhands', 'OpenHands', 'bridge', 'coding'],
  ['devin', 'Devin', 'bridge', 'coding'],
  ['replit_agent', 'Replit Agent', 'bridge', 'coding', 'replit'],
  ['windsurf', 'Windsurf', 'bridge', 'coding', 'codeium'],
  ['continue', 'Continue', 'bridge', 'coding'],
  ['aider', 'Aider', 'bridge', 'coding'],
  ['cline', 'Cline', 'bridge', 'coding'],
  ['roo_code', 'Roo Code', 'bridge', 'coding'],
  ['trae', 'Trae', 'bridge', 'coding'],
  ['kiro', 'Kiro', 'bridge', 'coding', 'aws'],
  ['antigravity', 'Antigravity', 'bridge', 'coding', 'google'],
  ['hermes', 'Hermes', 'bridge', 'coding'],
  ['opencode', 'OpenCode', 'bridge', 'coding'],
  ['lovable', 'Lovable', 'bridge', 'coding'],
  ['bolt', 'Bolt', 'bridge', 'coding', 'stackblitz'],
  ['v0', 'v0', 'bridge', 'coding', 'vercel'],
  ['jules', 'Jules', 'bridge', 'coding', 'google'],
  ['cody', 'Cody', 'bridge', 'coding', 'sourcegraph'],
  ['tabnine', 'Tabnine', 'both', 'coding'],
  ['amazon_q', 'Amazon Q', 'bridge', 'coding', 'aws'],
  ['browser_use', 'Browser Use', 'bridge', 'coding'],
  ['crewai', 'CrewAI', 'bridge', 'coding'],
  ['autogen', 'AutoGen', 'bridge', 'coding', 'microsoft'],
  ['langgraph', 'LangGraph', 'bridge', 'coding', 'langchain'],
  ['letta', 'Letta', 'bridge', 'coding'],
  // صوت وصورة وفيديو
  ['stability', 'Stability AI', 'api', 'media', 'stable diffusion'],
  ['runway', 'Runway', 'api', 'media'],
  ['elevenlabs', 'ElevenLabs', 'api', 'media', 'voice'],
  ['deepgram', 'Deepgram', 'api', 'media', 'voice'],
  ['assemblyai', 'AssemblyAI', 'api', 'media', 'voice'],
  ['midjourney', 'Midjourney', 'bridge', 'media'],
  ['ideogram', 'Ideogram', 'api', 'media'],
  ['leonardo', 'Leonardo AI', 'api', 'media'],
  ['black_forest', 'Black Forest Labs', 'api', 'media', 'flux'],
  ['luma', 'Luma AI', 'api', 'media'],
  ['pika', 'Pika', 'both', 'media'],
  ['kling', 'Kling AI', 'api', 'media'],
  ['hailuo', 'Hailuo AI', 'api', 'media', 'minimax'],
  ['heygen', 'HeyGen', 'api', 'media'],
  ['synthesia', 'Synthesia', 'bridge', 'media'],
  ['suno', 'Suno', 'bridge', 'media', 'music'],
  ['udio', 'Udio', 'bridge', 'media', 'music'],
  ['cartesia', 'Cartesia', 'api', 'media', 'voice'],
  ['playht', 'PlayHT', 'api', 'media', 'voice'],
  ['murf', 'Murf AI', 'api', 'media', 'voice'],
  ['descript', 'Descript', 'bridge', 'media'],
  // منصات وأتمتة
  ['genspark', 'Genspark', 'bridge', 'platform'],
  ['lindy', 'Lindy', 'bridge', 'platform'],
  ['dify', 'Dify', 'both', 'platform'],
  ['flowise', 'Flowise', 'both', 'platform'],
  ['n8n', 'n8n', 'both', 'platform'],
  ['botpress', 'Botpress', 'both', 'platform'],
  ['make', 'Make', 'both', 'platform', 'integromat'],
  ['zapier_agents', 'Zapier', 'both', 'platform'],
  ['voiceflow', 'Voiceflow', 'both', 'platform'],
  ['landbot', 'Landbot', 'both', 'platform'],
  ['manychat', 'ManyChat', 'both', 'platform'],
  ['fin', 'Fin (Intercom)', 'bridge', 'platform', 'intercom'],
  ['ada', 'Ada', 'bridge', 'platform'],
  ['sierra', 'Sierra', 'bridge', 'platform'],
  ['decagon', 'Decagon', 'bridge', 'platform'],
  ['relevance_ai', 'Relevance AI', 'both', 'platform'],
  ['stack_ai', 'Stack AI', 'both', 'platform'],
  ['wordware', 'Wordware', 'both', 'platform'],
  ['agentgpt', 'AgentGPT', 'bridge', 'platform'],
  // محلي ومخصص
  ['ollama', 'Ollama', 'api', 'local'],
  ['lm_studio', 'LM Studio', 'api', 'local'],
  ['jan', 'Jan', 'api', 'local'],
  ['llama_cpp', 'llama.cpp', 'api', 'local'],
  ['vllm', 'vLLM', 'api', 'local'],
  ['localai', 'LocalAI', 'api', 'local'],
  ['gpt4all', 'GPT4All', 'api', 'local'],
];

const _palette = <Color>[
  Color(0xFFE86A17),
  Color(0xFF0E7C86),
  Color(0xFF7C5CBF),
  Color(0xFF2E9E5B),
  Color(0xFFD64570),
  Color(0xFF3E7CB1),
  Color(0xFFB7791F),
  Color(0xFF5B8C5A),
  Color(0xFF9C6644),
  Color(0xFF4361EE),
  Color(0xFFC75146),
  Color(0xFF2A9D8F),
];

class AiService {
  final String id;
  final String name;
  final String mode; // api | bridge | both | demo
  final String category;
  final String aliases;
  final Color color;
  const AiService(
      this.id, this.name, this.mode, this.category, this.aliases, this.color);
  String get displayName => t(name);
  String get provider => id == 'chatgpt' ? 'openai' : id;
  String get modeLabel => switch (mode) {
        'api' => t('مفتاح API'),
        'bridge' => t('رسالة ربط'),
        'both' => t('مفتاح أو رسالة ربط'),
        _ => t('تجريبي'),
      };
}

final aiCatalog = <AiService>[
  for (var i = 0; i < _catalogRaw.length; i++)
    AiService(
      _catalogRaw[i][0],
      _catalogRaw[i][1],
      _catalogRaw[i][2],
      _catalogRaw[i][3],
      _catalogRaw[i].length > 4 ? _catalogRaw[i][4] : '',
      _palette[i % _palette.length],
    ),
];

const _categoryOrder = [
  'popular',
  'api',
  'coding',
  'media',
  'platform',
  'local'
];
String categoryLabel(String c) => switch (c) {
      'popular' => t('المشهورين'),
      'api' => t('نماذج ومزودين API'),
      'coding' => t('وكلاء برمجة'),
      'media' => t('صوت وصورة وفيديو'),
      'platform' => t('منصات وأتمتة'),
      _ => t('محلي ومخصص'),
    };

AiService? serviceById(String? id) {
  for (final s in aiCatalog) {
    if (s.id == id) return s;
  }
  return null;
}

/// النموذج الافتراضي الصحيح لكل خدمة API (نفس كتالوج السيرفر)
const defaultModels = <String, String>{
  'claude': 'claude-sonnet-5-6',
  'chatgpt': 'gpt-5-mini',
  'gemini': 'gemini-4-hydrogen',
  'grok': 'grok-4',
  'kimi': 'kimi-latest',
  'qwen': 'qwen-plus',
  'deepseek': 'deepseek-chat',
  'mistral': 'mistral-large-latest',
  'perplexity': 'sonar',
  'openrouter': 'openai/gpt-5-mini',
  'groq': 'llama-3.3-70b-versatile',
  'together': 'meta-llama/Llama-3.3-70B-Instruct-Turbo',
  'fireworks': 'accounts/fireworks/models/llama-v3p3-70b-instruct',
  'cohere': 'command-a',
  'ai21': 'jamba-large-1.7',
  'glm': 'glm-4.5',
  'yi': 'yi-large',
  'siliconflow': 'deepseek-ai/DeepSeek-V3.1',
  'cerebras': 'llama-3.3-70b',
  'sambanova': 'Meta-Llama-3.3-70B-Instruct',
  'novita': 'meta-llama/llama-3.3-70b-instruct',
  'nvidia_nim': 'meta/llama-3.3-70b-instruct',
  'meta_llama': 'Llama-3.3-70B-Instruct',
};

String defaultModelFor(AiService? s) =>
    s == null ? '' : (defaultModels[s.id] ?? '');

/// تحذير لو النموذج مش الافتراضي (ممكن يكون صح، بس لازم يتأكد)
String? modelWarning(AiService? s, String model) {
  final m = model.trim();
  final def = defaultModelFor(s);
  if (m.isEmpty || def.isEmpty || m == def) return null;
  return t(
      'تحذير: النموذج ده مش الافتراضي للخدمة دي، والمزود ممكن يرفضه ويرجع خطأ. اتأكد من الاسم من حسابك عند المزود.');
}

/// خطأ مانع: نموذج فاضي من غير افتراضي، أو فيه مسافات
String? modelError(AiService? s, String model) {
  final m = model.trim();
  if (m.contains(' ')) {
    return t('اسم النموذج شكله غلط (فيه مسافات)، انسخه زي ما هو من عند المزود');
  }
  if (m.isEmpty && defaultModelFor(s).isEmpty) {
    return t(
        'الخدمة دي ملهاش نموذج افتراضي، لازم تكتب اسم النموذج من حسابك عند المزود');
  }
  return null;
}

/// ألوان قريبة من هوية كل خدمة عشان الأفاتار يتعرف من نظرة
const _brandColors = <String, Color>{
  'muse': Color(0xFF7C5CBF),
  'claude': Color(0xFFD97757),
  'chatgpt': Color(0xFF10A37F),
  'codex': Color(0xFF10A37F),
  'gemini': Color(0xFF4285F4),
  'grok': Color(0xFF1A1A1A),
  'deepseek': Color(0xFF4D6BFE),
  'kimi': Color(0xFF1F1F1F),
  'qwen': Color(0xFF6C3CE9),
  'perplexity': Color(0xFF20808D),
  'copilot': Color(0xFF3E7CB1),
  'cursor': Color(0xFF111111),
  'mistral': Color(0xFFFF7000),
  'groq': Color(0xFFF55036),
  'openrouter': Color(0xFF6467F2),
  'huggingface': Color(0xFFFFB000),
  'ollama': Color(0xFF333333),
  'demo': Color(0xFF0E7C86),
  'custom_api': Color(0xFFE86A17),
  'bridge': Color(0xFF2E9E5B),
  'instinct': Color(0xFF111827),
  'manus': Color(0xFF1F2937),
  'openclaw': Color(0xFFE5484D),
  'cohere': Color(0xFFFF7759),
  'together': Color(0xFF0F6FFF),
  'fireworks': Color(0xFF5019C5),
  'replicate': Color(0xFF111111),
  'cerebras': Color(0xFFF15A29),
  'sambanova': Color(0xFFEE7623),
  'siliconflow': Color(0xFF6C5CE7),
  'novita': Color(0xFF7C3AED),
  'hyperbolic': Color(0xFF0EA5A4),
  'ai21': Color(0xFFE63E6D),
  'reka': Color(0xFF2563EB),
  'writer': Color(0xFF111111),
  'azure_openai': Color(0xFF0078D4),
  'bedrock': Color(0xFFFF9900),
  'watsonx': Color(0xFF0F62FE),
  'cloudflare_workers_ai': Color(0xFFF6821F),
  'nvidia_nim': Color(0xFF76B900),
  'glm': Color(0xFF3859FF),
  'minimax': Color(0xFFE73562),
  'yi': Color(0xFF003425),
  'doubao': Color(0xFF4E6EF2),
  'hunyuan': Color(0xFF0052D9),
  'ernie': Color(0xFF2932E1),
  'spark': Color(0xFF1D6FEB),
  'stepfun': Color(0xFF111111),
  'baichuan': Color(0xFFFF6A00),
  'sensenova': Color(0xFF00A3FF),
  'internlm': Color(0xFF2F54EB),
  'skywork': Color(0xFF6D28D9),
  'aleph_alpha': Color(0xFF111111),
  'voyage': Color(0xFF0F766E),
  'jina': Color(0xFF009999),
  'baseten': Color(0xFF22C55E),
  'modal': Color(0xFF7FEE64),
  'fal': Color(0xFF111111),
  'poe': Color(0xFF5D5CDE),
  'character_ai': Color(0xFF111111),
  'pi': Color(0xFF111111),
  'openhands': Color(0xFFF59E0B),
  'devin': Color(0xFF111111),
  'windsurf': Color(0xFF09B6A2),
  'continue': Color(0xFF111111),
  'aider': Color(0xFF14B8A6),
  'cline': Color(0xFF111111),
  'roo_code': Color(0xFF7C3AED),
  'trae': Color(0xFF00B578),
  'kiro': Color(0xFF9046FF),
  'antigravity': Color(0xFF4285F4),
  'hermes': Color(0xFFB7791F),
  'opencode': Color(0xFF111111),
  'lovable': Color(0xFFFF5C8A),
  'bolt': Color(0xFFF59E0B),
  'v0': Color(0xFF111111),
  'jules': Color(0xFF4285F4),
  'cody': Color(0xFFFF5543),
  'tabnine': Color(0xFF111111),
  'amazon_q': Color(0xFFFF9900),
  'browser_use': Color(0xFF111111),
  'crewai': Color(0xFFFF5A50),
  'autogen': Color(0xFF0078D4),
  'langgraph': Color(0xFF1C3C3C),
  'letta': Color(0xFF111111),
  'stability': Color(0xFFA855F7),
  'runway': Color(0xFF111111),
  'elevenlabs': Color(0xFF111111),
  'deepgram': Color(0xFF00B37E),
  'assemblyai': Color(0xFF2545D3),
  'midjourney': Color(0xFF111111),
  'ideogram': Color(0xFF111111),
  'leonardo': Color(0xFFB24BF3),
  'black_forest': Color(0xFF1F5130),
  'luma': Color(0xFF111111),
  'pika': Color(0xFFFF5C8A),
  'kling': Color(0xFF111111),
  'hailuo': Color(0xFFE73562),
  'heygen': Color(0xFF7559FF),
  'synthesia': Color(0xFF4B32C3),
  'suno': Color(0xFF111111),
  'udio': Color(0xFFFF6B35),
  'cartesia': Color(0xFF111111),
  'playht': Color(0xFF6D28D9),
  'murf': Color(0xFF2563EB),
  'descript': Color(0xFF2B6CB0),
  'genspark': Color(0xFF111111),
  'lindy': Color(0xFF6C47FF),
  'dify': Color(0xFF0033FF),
  'flowise': Color(0xFFE5484D),
  'botpress': Color(0xFF1E1E1E),
  'voiceflow': Color(0xFF5D5FEF),
  'landbot': Color(0xFF00A3FF),
  'manychat': Color(0xFF0084FF),
  'fin': Color(0xFF111111),
  'ada': Color(0xFFFF6B9D),
  'sierra': Color(0xFF111111),
  'decagon': Color(0xFFFF4D00),
  'relevance_ai': Color(0xFF6D28D9),
  'stack_ai': Color(0xFF111111),
  'wordware': Color(0xFF111111),
  'agentgpt': Color(0xFF111111),
  'lm_studio': Color(0xFF4A90D9),
  'jan': Color(0xFF111111),
  'llama_cpp': Color(0xFF333333),
  'vllm': Color(0xFF30A2FF),
  'localai': Color(0xFF0E7C86),
  'gpt4all': Color(0xFF111111),
};

IconData serviceIcon(AiService s) => switch (s.id) {
      'claude' => Icons.auto_awesome,
      'chatgpt' || 'codex' => Icons.bolt,
      'gemini' => Icons.diamond_outlined,
      'grok' => Icons.close,
      'deepseek' => Icons.waves,
      'perplexity' => Icons.travel_explore,
      'copilot' || 'cursor' || 'cline' || 'aider' => Icons.code,
      'ollama' || 'lm_studio' || 'llama_cpp' || 'vllm' => Icons.computer,
      'demo' => Icons.science_outlined,
      'custom_api' => Icons.key,
      'bridge' => Icons.link,
      _ => switch (s.category) {
          'coding' => Icons.code,
          'media' => Icons.palette_outlined,
          'platform' => Icons.hub_outlined,
          'local' => Icons.computer,
          _ => Icons.smart_toy_outlined,
        },
    };

const Map<String, String> kServiceLogoPaths = {
  'chatgpt':
      'M22.2819 9.8211a5.9847 5.9847 0 0 0-.5157-4.9108 6.0462 6.0462 0 0 0-6.5098-2.9A6.0651 6.0651 0 0 0 4.9807 4.1818a5.9847 5.9847 0 0 0-3.9977 2.9 6.0462 6.0462 0 0 0 .7427 7.0966 5.98 5.98 0 0 0 .511 4.9107 6.051 6.051 0 0 0 6.5146 2.9001A5.9847 5.9847 0 0 0 13.2599 24a6.0557 6.0557 0 0 0 5.7718-4.2058 5.9894 5.9894 0 0 0 3.9977-2.9001 6.0557 6.0557 0 0 0-.7475-7.0729zm-9.022 12.6081a4.4755 4.4755 0 0 1-2.8764-1.0408l.1419-.0804 4.7783-2.7582a.7948.7948 0 0 0 .3927-.6813v-6.7369l2.02 1.1686a.071.071 0 0 1 .038.052v5.5826a4.504 4.504 0 0 1-4.4945 4.4944zm-9.6607-4.1254a4.4708 4.4708 0 0 1-.5346-3.0137l.142.0852 4.783 2.7582a.7712.7712 0 0 0 .7806 0l5.8428-3.3685v2.3324a.0804.0804 0 0 1-.0332.0615L9.74 19.9502a4.4992 4.4992 0 0 1-6.1408-1.6464zM2.3408 7.8956a4.485 4.485 0 0 1 2.3655-1.9728V11.6a.7664.7664 0 0 0 .3879.6765l5.8144 3.3543-2.0201 1.1685a.0757.0757 0 0 1-.071 0l-4.8303-2.7865A4.504 4.504 0 0 1 2.3408 7.872zm16.5963 3.8558L13.1038 8.364 15.1192 7.2a.0757.0757 0 0 1 .071 0l4.8303 2.7913a4.4944 4.4944 0 0 1-.6765 8.1042v-5.6772a.79.79 0 0 0-.407-.667zm2.0107-3.0231l-.142-.0852-4.7735-2.7818a.7759.7759 0 0 0-.7854 0L9.409 9.2297V6.8974a.0662.0662 0 0 1 .0284-.0615l4.8303-2.7866a4.4992 4.4992 0 0 1 6.6802 4.66zM8.3065 12.863l-2.02-1.1638a.0804.0804 0 0 1-.038-.0567V6.0742a4.4992 4.4992 0 0 1 7.3757-3.4537l-.142.0805L8.704 5.459a.7948.7948 0 0 0-.3927.6813zm1.0976-2.3654l2.602-1.4998 2.6069 1.4998v2.9994l-2.5974 1.4997-2.6067-1.4997Z',
  'codex':
      'M22.2819 9.8211a5.9847 5.9847 0 0 0-.5157-4.9108 6.0462 6.0462 0 0 0-6.5098-2.9A6.0651 6.0651 0 0 0 4.9807 4.1818a5.9847 5.9847 0 0 0-3.9977 2.9 6.0462 6.0462 0 0 0 .7427 7.0966 5.98 5.98 0 0 0 .511 4.9107 6.051 6.051 0 0 0 6.5146 2.9001A5.9847 5.9847 0 0 0 13.2599 24a6.0557 6.0557 0 0 0 5.7718-4.2058 5.9894 5.9894 0 0 0 3.9977-2.9001 6.0557 6.0557 0 0 0-.7475-7.0729zm-9.022 12.6081a4.4755 4.4755 0 0 1-2.8764-1.0408l.1419-.0804 4.7783-2.7582a.7948.7948 0 0 0 .3927-.6813v-6.7369l2.02 1.1686a.071.071 0 0 1 .038.052v5.5826a4.504 4.504 0 0 1-4.4945 4.4944zm-9.6607-4.1254a4.4708 4.4708 0 0 1-.5346-3.0137l.142.0852 4.783 2.7582a.7712.7712 0 0 0 .7806 0l5.8428-3.3685v2.3324a.0804.0804 0 0 1-.0332.0615L9.74 19.9502a4.4992 4.4992 0 0 1-6.1408-1.6464zM2.3408 7.8956a4.485 4.485 0 0 1 2.3655-1.9728V11.6a.7664.7664 0 0 0 .3879.6765l5.8144 3.3543-2.0201 1.1685a.0757.0757 0 0 1-.071 0l-4.8303-2.7865A4.504 4.504 0 0 1 2.3408 7.872zm16.5963 3.8558L13.1038 8.364 15.1192 7.2a.0757.0757 0 0 1 .071 0l4.8303 2.7913a4.4944 4.4944 0 0 1-.6765 8.1042v-5.6772a.79.79 0 0 0-.407-.667zm2.0107-3.0231l-.142-.0852-4.7735-2.7818a.7759.7759 0 0 0-.7854 0L9.409 9.2297V6.8974a.0662.0662 0 0 1 .0284-.0615l4.8303-2.7866a4.4992 4.4992 0 0 1 6.6802 4.66zM8.3065 12.863l-2.02-1.1638a.0804.0804 0 0 1-.038-.0567V6.0742a4.4992 4.4992 0 0 1 7.3757-3.4537l-.142.0805L8.704 5.459a.7948.7948 0 0 0-.3927.6813zm1.0976-2.3654l2.602-1.4998 2.6069 1.4998v2.9994l-2.5974 1.4997-2.6067-1.4997Z',
  'claude':
      'm4.7144 15.9555 4.7174-2.6471.079-.2307-.079-.1275h-.2307l-.7893-.0486-2.6956-.0729-2.3375-.0971-2.2646-.1214-.5707-.1215-.5343-.7042.0546-.3522.4797-.3218.686.0608 1.5179.1032 2.2767.1578 1.6514.0972 2.4468.255h.3886l.0546-.1579-.1336-.0971-.1032-.0972L6.973 9.8356l-2.55-1.6879-1.3356-.9714-.7225-.4918-.3643-.4614-.1578-1.0078.6557-.7225.8803.0607.2246.0607.8925.686 1.9064 1.4754 2.4893 1.8336.3643.3035.1457-.1032.0182-.0728-.164-.2733-1.3539-2.4467-1.445-2.4893-.6435-1.032-.17-.6194c-.0607-.255-.1032-.4674-.1032-.7285L6.287.1335 6.6997 0l.9957.1336.419.3642.6192 1.4147 1.0018 2.2282 1.5543 3.0296.4553.8985.2429.8318.091.255h.1579v-.1457l.1275-1.706.2368-2.0947.2307-2.6957.0789-.7589.3764-.9107.7468-.4918.5828.2793.4797.686-.0668.4433-.2853 1.8517-.5586 2.9021-.3643 1.9429h.2125l.2429-.2429.9835-1.3053 1.6514-2.0643.7286-.8196.85-.9046.5464-.4311h1.0321l.759 1.1293-.34 1.1657-1.0625 1.3478-.8804 1.1414-1.2628 1.7-.7893 1.36.0729.1093.1882-.0183 2.8535-.607 1.5421-.2794 1.8396-.3157.8318.3886.091.3946-.3278.8075-1.967.4857-2.3072.4614-3.4364.8136-.0425.0304.0486.0607 1.5482.1457.6618.0364h1.621l3.0175.2247.7892.522.4736.6376-.079.4857-1.2142.6193-1.6393-.3886-3.825-.9107-1.3113-.3279h-.1822v.1093l1.0929 1.0686 2.0035 1.8092 2.5075 2.3314.1275.5768-.3218.4554-.34-.0486-2.2039-1.6575-.85-.7468-1.9246-1.621h-.1275v.17l.4432.6496 2.3436 3.5214.1214 1.0807-.17.3521-.6071.2125-.6679-.1214-1.3721-1.9246L14.38 17.959l-1.1414-1.9428-.1397.079-.674 7.2552-.3156.3703-.7286.2793-.6071-.4614-.3218-.7468.3218-1.4753.3886-1.9246.3157-1.53.2853-1.9004.17-.6314-.0121-.0425-.1397.0182-1.4328 1.9672-2.1796 2.9446-1.7243 1.8456-.4128.164-.7164-.3704.0667-.6618.4008-.5889 2.386-3.0357 1.4389-1.882.929-1.0868-.0062-.1579h-.0546l-6.3385 4.1164-1.1293.1457-.4857-.4554.0608-.7467.2307-.2429 1.9064-1.3114Z',
  'claude_code':
      'm4.7144 15.9555 4.7174-2.6471.079-.2307-.079-.1275h-.2307l-.7893-.0486-2.6956-.0729-2.3375-.0971-2.2646-.1214-.5707-.1215-.5343-.7042.0546-.3522.4797-.3218.686.0608 1.5179.1032 2.2767.1578 1.6514.0972 2.4468.255h.3886l.0546-.1579-.1336-.0971-.1032-.0972L6.973 9.8356l-2.55-1.6879-1.3356-.9714-.7225-.4918-.3643-.4614-.1578-1.0078.6557-.7225.8803.0607.2246.0607.8925.686 1.9064 1.4754 2.4893 1.8336.3643.3035.1457-.1032.0182-.0728-.164-.2733-1.3539-2.4467-1.445-2.4893-.6435-1.032-.17-.6194c-.0607-.255-.1032-.4674-.1032-.7285L6.287.1335 6.6997 0l.9957.1336.419.3642.6192 1.4147 1.0018 2.2282 1.5543 3.0296.4553.8985.2429.8318.091.255h.1579v-.1457l.1275-1.706.2368-2.0947.2307-2.6957.0789-.7589.3764-.9107.7468-.4918.5828.2793.4797.686-.0668.4433-.2853 1.8517-.5586 2.9021-.3643 1.9429h.2125l.2429-.2429.9835-1.3053 1.6514-2.0643.7286-.8196.85-.9046.5464-.4311h1.0321l.759 1.1293-.34 1.1657-1.0625 1.3478-.8804 1.1414-1.2628 1.7-.7893 1.36.0729.1093.1882-.0183 2.8535-.607 1.5421-.2794 1.8396-.3157.8318.3886.091.3946-.3278.8075-1.967.4857-2.3072.4614-3.4364.8136-.0425.0304.0486.0607 1.5482.1457.6618.0364h1.621l3.0175.2247.7892.522.4736.6376-.079.4857-1.2142.6193-1.6393-.3886-3.825-.9107-1.3113-.3279h-.1822v.1093l1.0929 1.0686 2.0035 1.8092 2.5075 2.3314.1275.5768-.3218.4554-.34-.0486-2.2039-1.6575-.85-.7468-1.9246-1.621h-.1275v.17l.4432.6496 2.3436 3.5214.1214 1.0807-.17.3521-.6071.2125-.6679-.1214-1.3721-1.9246L14.38 17.959l-1.1414-1.9428-.1397.079-.674 7.2552-.3156.3703-.7286.2793-.6071-.4614-.3218-.7468.3218-1.4753.3886-1.9246.3157-1.53.2853-1.9004.17-.6314-.0121-.0425-.1397.0182-1.4328 1.9672-2.1796 2.9446-1.7243 1.8456-.4128.164-.7164-.3704.0667-.6618.4008-.5889 2.386-3.0357 1.4389-1.882.929-1.0868-.0062-.1579h-.0546l-6.3385 4.1164-1.1293.1457-.4857-.4554.0608-.7467.2307-.2429 1.9064-1.3114Z',
  'gemini':
      'M11.04 19.32Q12 21.51 12 24q0-2.49.93-4.68.96-2.19 2.58-3.81t3.81-2.55Q21.51 12 24 12q-2.49 0-4.68-.93a12.3 12.3 0 0 1-3.81-2.58 12.3 12.3 0 0 1-2.58-3.81Q12 2.49 12 0q0 2.49-.96 4.68-.93 2.19-2.55 3.81a12.3 12.3 0 0 1-3.81 2.58Q2.49 12 0 12q2.49 0 4.68.96 2.19.93 3.81 2.55t2.55 3.81',
  'gemini_cli':
      'M11.04 19.32Q12 21.51 12 24q0-2.49.93-4.68.96-2.19 2.58-3.81t3.81-2.55Q21.51 12 24 12q-2.49 0-4.68-.93a12.3 12.3 0 0 1-3.81-2.58 12.3 12.3 0 0 1-2.58-3.81Q12 2.49 12 0q0 2.49-.96 4.68-.93 2.19-2.55 3.81a12.3 12.3 0 0 1-3.81 2.58Q2.49 12 0 12q2.49 0 4.68.96 2.19.93 3.81 2.55t2.55 3.81',
  'grok':
      'M14.234 10.162 22.977 0h-2.072l-7.591 8.824L7.251 0H.258l9.168 13.343L.258 24H2.33l8.016-9.318L16.749 24h6.993zm-2.837 3.299-.929-1.329L3.076 1.56h3.182l5.965 8.532.929 1.329 7.754 11.09h-3.182z',
  'deepseek':
      'M23.748 4.651c-.254-.124-.364.113-.512.233-.051.04-.094.09-.137.137-.372.397-.806.657-1.373.626-.829-.046-1.537.214-2.163.848-.133-.782-.575-1.248-1.247-1.548-.352-.155-.708-.311-.955-.65-.172-.24-.219-.509-.305-.774-.055-.16-.11-.323-.293-.35-.2-.031-.278.136-.356.276-.313.572-.434 1.202-.422 1.84.027 1.436.633 2.58 1.838 3.393.137.094.172.187.129.323-.082.28-.18.553-.266.833-.055.179-.137.218-.328.14a5.5 5.5 0 0 1-1.737-1.179c-.857-.828-1.631-1.743-2.597-2.46a12 12 0 0 0-.689-.47c-.985-.957.13-1.743.387-1.836.27-.098.094-.433-.778-.428-.872.003-1.67.295-2.687.685a3 3 0 0 1-.465.136 9.6 9.6 0 0 0-2.883-.101c-1.885.21-3.39 1.1-4.497 2.622C.082 8.776-.231 10.854.152 13.02c.403 2.284 1.568 4.175 3.36 5.653 1.857 1.533 3.997 2.284 6.438 2.14 1.482-.085 3.132-.284 4.994-1.86.47.234.962.328 1.78.398.629.058 1.235-.031 1.705-.129.735-.155.684-.836.418-.961-2.155-1.004-1.682-.595-2.112-.926 1.095-1.295 2.768-3.598 3.284-6.733.05-.346.115-.834.108-1.114-.004-.171.035-.238.23-.257a4.2 4.2 0 0 0 1.545-.475c1.397-.763 1.96-2.016 2.093-3.517.02-.23-.004-.467-.247-.588M11.58 18.168c-2.088-1.642-3.101-2.183-3.52-2.16-.39.024-.32.472-.234.763.09.288.207.487.371.74.114.167.192.416-.113.603-.673.416-1.842-.14-1.897-.168-1.361-.801-2.5-1.86-3.301-3.306-.775-1.393-1.225-2.888-1.299-4.482-.02-.385.094-.522.477-.592a4.7 4.7 0 0 1 1.53-.038c2.131.311 3.946 1.264 5.467 2.774.868.86 1.525 1.887 2.202 2.89.72 1.066 1.494 2.082 2.48 2.915.348.291.626.513.892.677-.802.09-2.14.109-3.055-.615zm1.001-6.44a.306.306 0 0 1 .415-.287.3.3 0 0 1 .113.074.3.3 0 0 1 .086.214c0 .17-.136.307-.308.307a.303.303 0 0 1-.306-.307m3.11 1.596c-.2.081-.4.151-.591.16a1.25 1.25 0 0 1-.798-.254c-.274-.23-.47-.358-.551-.758a1.7 1.7 0 0 1 .015-.588c.07-.327-.007-.537-.238-.727-.188-.156-.426-.199-.689-.199a.6.6 0 0 1-.254-.078.253.253 0 0 1-.114-.358 1 1 0 0 1 .192-.21c.356-.202.767-.136 1.146.016.352.144.618.408 1.001.782.392.451.462.576.685.915.176.264.336.536.446.848.066.194-.02.353-.25.45',
  'mistral':
      'M17.143 3.429v3.428h-3.429v3.429h-3.428V6.857H6.857V3.43H3.43v13.714H0v3.428h10.286v-3.428H6.857v-3.429h3.429v3.429h3.429v-3.429h3.428v3.429h-3.428v3.428H24v-3.428h-3.43V3.429z',
  'perplexity':
      'M22.3977 7.0896h-2.3106V.0676l-7.5094 6.3542V.1577h-1.1554v6.1966L4.4904 0v7.0896H1.6023v10.3976h2.8882V24l6.932-6.3591v6.2005h1.1554v-6.0469l6.9318 6.1807v-6.4879h2.8882V7.0896zm-3.4657-4.531v4.531h-5.355l5.355-4.531zm-13.2862.0676 4.8691 4.4634H5.6458V2.6262zM2.7576 16.332V8.245h7.8476l-6.1149 6.1147v1.9723H2.7576zm2.8882 5.0404v-3.8852h.0001v-2.6488l5.7763-5.7764v7.0111l-5.7764 5.2993zm12.7086.0248-5.7766-5.1509V9.0618l5.7766 5.7766v6.5588zm2.8882-5.0652h-1.733v-1.9723L13.3948 8.245h7.8478v8.087z',
  'cursor':
      'M11.503.131 1.891 5.678a.84.84 0 0 0-.42.726v11.188c0 .3.162.575.42.724l9.609 5.55a1 1 0 0 0 .998 0l9.61-5.55a.84.84 0 0 0 .42-.724V6.404a.84.84 0 0 0-.42-.726L12.497.131a1.01 1.01 0 0 0-.996 0M2.657 6.338h18.55c.263 0 .43.287.297.515L12.23 22.918c-.062.107-.229.064-.229-.06V12.335a.59.59 0 0 0-.295-.51l-9.11-5.257c-.109-.063-.064-.23.061-.23',
  'kimi':
      'M21.765.351C22.998.351 24 1.353 24 2.586S22.998 4.82 21.765 4.82h-1.974c-.15 0-.26-.12-.26-.26V2.586A2.237 2.237 0 0 1 21.765.35M9.41 13.388l8.447-8.377c.16-.16.07-.471-.14-.471h-4.55s-.1.02-.14.06l-9.099 9.029c-.14.14-.35.02-.35-.21V4.81c0-.15-.1-.27-.221-.27H.22c-.12 0-.22.12-.22.27v18.57c0 .15.1.27.22.27h3.137c.12 0 .22-.12.22-.27v-3.79c0-.08.03-.16.08-.21l2.826-2.796c.07-.07.16-.08.241-.03l7.546 5.551a8.9 8.9 0 0 0 4.018 1.493c.12.01.23-.11.23-.27V19.76c0-.14-.08-.25-.19-.26a5.8 5.8 0 0 1-2.355-.942l-6.533-4.73c-.14-.09-.15-.32-.03-.441',
  'qwen':
      'M19.92 2.826h-5.906c0-.251-.065-.503-.195-.727l-.791-1.37A1.454 1.454 0 0 0 11.768 0h-1.58a1.454 1.454 0 0 0-1.26.727L6.506 4.92a1.454 1.454 0 0 0 0 1.455l.791 1.37a1.454 1.454 0 0 0 1.26.727h11.361a1.454 1.454 0 0 0 1.26-.727l.791-1.37a1.454 1.454 0 0 0 0-1.455l-.791-1.37a1.454 1.454 0 0 0-1.26-.727ZM.398 9.906l2.952 5.115a1.454 1.454 0 0 0-.533.533l-.791 1.37a1.454 1.454 0 0 0 0 1.455l.791 1.37a1.454 1.454 0 0 0 1.26.727h4.84a1.454 1.454 0 0 0 1.26-.727l.791-1.37a1.454 1.454 0 0 0 0-1.455L5.287 7.085a1.454 1.454 0 0 0-1.26-.727h-1.58a1.454 1.454 0 0 0-1.26.727l-.791 1.37a1.454 1.454 0 0 0 0 1.455Zm15.894 13.368 2.952-5.115c.218.126.467.195.727.195h1.58a1.454 1.454 0 0 0 1.26-.727l.791-1.37a1.454 1.454 0 0 0 0-1.455L21.18 10.61a1.454 1.454 0 0 0-1.26-.727h-1.58a1.454 1.454 0 0 0-1.26.727l-5.681 9.839a1.454 1.454 0 0 0 0 1.455l.791 1.37a1.454 1.454 0 0 0 1.26.726h1.58a1.454 1.454 0 0 0 1.26-.726Z',
  'huggingface':
      'M12.025 1.13c-5.77 0-10.449 4.647-10.449 10.378 0 1.112.178 2.181.503 3.185.064-.222.203-.444.416-.577a.96.96 0 0 1 .524-.15c.293 0 .584.124.84.284.278.173.48.408.71.694.226.282.458.611.684.951v-.014c.017-.324.106-.622.264-.874s.403-.487.762-.543c.3-.047.596.06.787.203s.31.313.4.467c.15.257.212.468.233.542.01.026.653 1.552 1.657 2.54.616.605 1.01 1.223 1.082 1.912.055.537-.096 1.059-.38 1.572.637.121 1.294.187 1.967.187.657 0 1.298-.063 1.921-.178-.287-.517-.44-1.041-.384-1.581.07-.69.465-1.307 1.081-1.913 1.004-.987 1.647-2.513 1.657-2.539.021-.074.083-.285.233-.542.09-.154.208-.323.4-.467a1.08 1.08 0 0 1 .787-.203c.359.056.604.29.762.543s.247.55.265.874v.015c.225-.34.457-.67.683-.952.23-.286.432-.52.71-.694.257-.16.547-.284.84-.285a.97.97 0 0 1 .524.151c.228.143.373.388.43.625l.006.04a10.3 10.3 0 0 0 .534-3.273c0-5.731-4.678-10.378-10.449-10.378M8.327 6.583a1.5 1.5 0 0 1 .713.174 1.487 1.487 0 0 1 .617 2.013c-.183.343-.762-.214-1.102-.094-.38.134-.532.914-.917.71a1.487 1.487 0 0 1 .69-2.803m7.486 0a1.487 1.487 0 0 1 .689 2.803c-.385.204-.536-.576-.916-.71-.34-.12-.92.437-1.103.094a1.487 1.487 0 0 1 .617-2.013 1.5 1.5 0 0 1 .713-.174m-10.68 1.55a.96.96 0 1 1 0 1.921.96.96 0 0 1 0-1.92m13.838 0a.96.96 0 1 1 0 1.92.96.96 0 0 1 0-1.92M8.489 11.458c.588.01 1.965 1.157 3.572 1.164 1.607-.007 2.984-1.155 3.572-1.164.196-.003.305.12.305.454 0 .886-.424 2.328-1.563 3.202-.22-.756-1.396-1.366-1.63-1.32q-.011.001-.02.006l-.044.026-.01.008-.03.024q-.018.017-.035.036l-.032.04a1 1 0 0 0-.058.09l-.014.025q-.049.088-.11.19a1 1 0 0 1-.083.116 1.2 1.2 0 0 1-.173.18q-.035.029-.075.058a1.3 1.3 0 0 1-.251-.243 1 1 0 0 1-.076-.107c-.124-.193-.177-.363-.337-.444-.034-.016-.104-.008-.2.022q-.094.03-.216.087-.06.028-.125.063l-.13.074q-.067.04-.136.086a3 3 0 0 0-.135.096 3 3 0 0 0-.26.219 2 2 0 0 0-.12.121 2 2 0 0 0-.106.128l-.002.002a2 2 0 0 0-.09.132l-.001.001a1.2 1.2 0 0 0-.105.212q-.013.036-.024.073c-1.139-.875-1.563-2.317-1.563-3.203 0-.334.109-.457.305-.454m.836 10.354c.824-1.19.766-2.082-.365-3.194-1.13-1.112-1.789-2.738-1.789-2.738s-.246-.945-.806-.858-.97 1.499.202 2.362c1.173.864-.233 1.45-.685.64-.45-.812-1.683-2.896-2.322-3.295s-1.089-.175-.938.647 2.822 2.813 2.562 3.244-1.176-.506-1.176-.506-2.866-2.567-3.49-1.898.473 1.23 2.037 2.16c1.564.932 1.686 1.178 1.464 1.53s-3.675-2.511-4-1.297c-.323 1.214 3.524 1.567 3.287 2.405-.238.839-2.71-1.587-3.216-.642-.506.946 3.49 2.056 3.522 2.064 1.29.33 4.568 1.028 5.713-.624m5.349 0c-.824-1.19-.766-2.082.365-3.194 1.13-1.112 1.789-2.738 1.789-2.738s.246-.945.806-.858.97 1.499-.202 2.362c-1.173.864.233 1.45.685.64.451-.812 1.683-2.896 2.322-3.295s1.089-.175.938.647-2.822 2.813-2.562 3.244 1.176-.506 1.176-.506 2.866-2.567 3.49-1.898-.473 1.23-2.037 2.16c-1.564.932-1.686 1.178-1.464 1.53s3.675-2.511 4-1.297c.323 1.214-3.524 1.567-3.287 2.405.238.839 2.71-1.587 3.216-.642.506.946-3.49 2.056-3.522 2.064-1.29.33-4.568 1.028-5.713-.624',
  'ollama':
      'M16.361 10.26a.894.894 0 0 0-.558.47l-.072.148.001.207c0 .193.004.217.059.353.076.193.152.312.291.448.24.238.51.3.872.205a.86.86 0 0 0 .517-.436.752.752 0 0 0 .08-.498c-.064-.453-.33-.782-.724-.897a1.06 1.06 0 0 0-.466 0zm-9.203.005c-.305.096-.533.32-.65.639a1.187 1.187 0 0 0-.06.52c.057.309.31.59.598.667.362.095.632.033.872-.205.14-.136.215-.255.291-.448.055-.136.059-.16.059-.353l.001-.207-.072-.148a.894.894 0 0 0-.565-.472 1.02 1.02 0 0 0-.474.007Zm4.184 2c-.131.071-.223.25-.195.383.031.143.157.288.353.407.105.063.112.072.117.136.004.038-.01.146-.029.243-.02.094-.036.194-.036.222.002.074.07.195.143.253.064.052.076.054.255.059.164.005.198.001.264-.03.169-.082.212-.234.15-.525-.052-.243-.042-.28.087-.355.137-.08.281-.219.324-.314a.365.365 0 0 0-.175-.48.394.394 0 0 0-.181-.033c-.126 0-.207.03-.355.124l-.085.053-.053-.032c-.219-.13-.259-.145-.391-.143a.396.396 0 0 0-.193.032zm.39-2.195c-.373.036-.475.05-.654.086-.291.06-.68.195-.951.328-.94.46-1.589 1.226-1.787 2.114-.04.176-.045.234-.045.53 0 .294.005.357.043.524.264 1.16 1.332 2.017 2.714 2.173.3.033 1.596.033 1.896 0 1.11-.125 2.064-.727 2.493-1.571.114-.226.169-.372.22-.602.039-.167.044-.23.044-.523 0-.297-.005-.355-.045-.531-.288-1.29-1.539-2.304-3.072-2.497a6.873 6.873 0 0 0-.855-.031zm.645.937a3.283 3.283 0 0 1 1.44.514c.223.148.537.458.671.662.166.251.26.508.303.82.02.143.01.251-.043.482-.08.345-.332.705-.672.957a3.115 3.115 0 0 1-.689.348c-.382.122-.632.144-1.525.138-.582-.006-.686-.01-.853-.042-.57-.107-1.022-.334-1.35-.68-.264-.28-.385-.535-.45-.946-.03-.192.025-.509.137-.776.136-.326.488-.73.836-.963.403-.269.934-.46 1.422-.512.187-.02.586-.02.773-.002zm-5.503-11a1.653 1.653 0 0 0-.683.298C5.617.74 5.173 1.666 4.985 2.819c-.07.436-.119 1.04-.119 1.503 0 .544.064 1.24.155 1.721.02.107.031.202.023.208a8.12 8.12 0 0 1-.187.152 5.324 5.324 0 0 0-.949 1.02 5.49 5.49 0 0 0-.94 2.339 6.625 6.625 0 0 0-.023 1.357c.091.78.325 1.438.727 2.04l.13.195-.037.064c-.269.452-.498 1.105-.605 1.732-.084.496-.095.629-.095 1.294 0 .67.009.803.088 1.266.095.555.288 1.143.503 1.534.071.128.243.393.264.407.007.003-.014.067-.046.141a7.405 7.405 0 0 0-.548 1.873c-.062.417-.071.552-.071.991 0 .56.031.832.148 1.279L3.42 24h1.478l-.05-.091c-.297-.552-.325-1.575-.068-2.597.117-.472.25-.819.498-1.296l.148-.29v-.177c0-.165-.003-.184-.057-.293a.915.915 0 0 0-.194-.25 1.74 1.74 0 0 1-.385-.543c-.424-.92-.506-2.286-.208-3.451.124-.486.329-.918.544-1.154a.787.787 0 0 0 .223-.531c0-.195-.07-.355-.224-.522a3.136 3.136 0 0 1-.817-1.729c-.14-.96.114-2.005.69-2.834.563-.814 1.353-1.336 2.237-1.475.199-.033.57-.028.776.01.226.04.367.028.512-.041.179-.085.268-.19.374-.431.093-.215.165-.333.36-.576.234-.29.46-.489.822-.729.413-.27.884-.467 1.352-.561.17-.035.25-.04.569-.04.319 0 .398.005.569.04a4.07 4.07 0 0 1 1.914.997c.117.109.398.457.488.602.034.057.095.177.132.267.105.241.195.346.374.43.14.068.286.082.503.045.343-.058.607-.053.943.016 1.144.23 2.14 1.173 2.581 2.437.385 1.108.276 2.267-.296 3.153-.097.15-.193.27-.333.419-.301.322-.301.722-.001 1.053.493.539.801 1.866.708 3.036-.062.772-.26 1.463-.533 1.854a2.096 2.096 0 0 1-.224.258.916.916 0 0 0-.194.25c-.054.109-.057.128-.057.293v.178l.148.29c.248.476.38.823.498 1.295.253 1.008.231 2.01-.059 2.581a.845.845 0 0 0-.044.098c0 .006.329.009.732.009h.73l.02-.074.036-.134c.019-.076.057-.3.088-.516.029-.217.029-1.016 0-1.258-.11-.875-.295-1.57-.597-2.226-.032-.074-.053-.138-.046-.141.008-.005.057-.074.108-.152.376-.569.607-1.284.724-2.228.031-.26.031-1.378 0-1.628-.083-.645-.182-1.082-.348-1.525a6.083 6.083 0 0 0-.329-.7l-.038-.064.131-.194c.402-.604.636-1.262.727-2.04a6.625 6.625 0 0 0-.024-1.358 5.512 5.512 0 0 0-.939-2.339 5.325 5.325 0 0 0-.95-1.02 8.097 8.097 0 0 1-.186-.152.692.692 0 0 1 .023-.208c.208-1.087.201-2.443-.017-3.503-.19-.924-.535-1.658-.98-2.082-.354-.338-.716-.482-1.15-.455-.996.059-1.8 1.205-2.116 3.01a6.805 6.805 0 0 0-.097.726c0 .036-.007.066-.015.066a.96.96 0 0 1-.149-.078A4.857 4.857 0 0 0 12 3.03c-.832 0-1.687.243-2.456.698a.958.958 0 0 1-.148.078c-.008 0-.015-.03-.015-.066a6.71 6.71 0 0 0-.097-.725C8.997 1.392 8.337.319 7.46.048a2.096 2.096 0 0 0-.585-.041Zm.293 1.402c.248.197.523.759.682 1.388.03.113.06.244.069.292.007.047.026.152.041.233.067.365.098.76.102 1.24l.002.475-.12.175-.118.178h-.278c-.324 0-.646.041-.954.124l-.238.06c-.033.007-.038-.003-.057-.144a8.438 8.438 0 0 1 .016-2.323c.124-.788.413-1.501.696-1.711.067-.05.079-.049.157.013zm9.825-.012c.17.126.358.46.498.888.28.854.36 2.028.212 3.145-.019.14-.024.151-.057.144l-.238-.06a3.693 3.693 0 0 0-.954-.124h-.278l-.119-.178-.119-.175.002-.474c.004-.669.066-1.19.214-1.772.157-.623.434-1.185.68-1.382.078-.062.09-.063.159-.012z',
  'n8n':
      'M4.8 16.8c.45 0 .6-.15.6-.6V15c0-1.8.6-2.4 2.4-2.4H9c1.8 0 2.4.6 2.4 2.4v1.2c0 .45.15.6.6.6s.6-.15.6-.6V15c0-1.8.6-2.4 2.4-2.4h1.2c1.8 0 2.4.6 2.4 2.4v1.2c0 .45.15.6.6.6s.6-.15.6-.6V15c0-1.8.6-2.4 2.4-2.4h1.2c.45 0 .6-.15.6-.6s-.15-.6-.6-.6h-1.2c-1.8 0-2.4-.6-2.4-2.4V7.8c0-.45-.15-.6-.6-.6s-.6.15-.6.6V9c0 1.8-.6 2.4-2.4 2.4H15c-1.8 0-2.4-.6-2.4-2.4V7.8c0-.45-.15-.6-.6-.6s-.6.15-.6.6V9c0 1.8-.6 2.4-2.4 2.4H7.8c-1.8 0-2.4-.6-2.4-2.4V7.8c0-.45-.15-.6-.6-.6s-.6.15-.6.6V9c0 1.8-.6 2.4-2.4 2.4H.6c-.45 0-.6.15-.6.6s.15.6.6.6h1.2c1.8 0 2.4.6 2.4 2.4v1.2c0 .45.15.6.6.6',
  'notion_ai':
      'M4.459 4.208c.746.606 1.026.56 2.428.466l13.215-.793c.28 0 .047-.28-.046-.326L17.86 1.968c-.42-.326-.981-.7-2.055-.607L3.01 2.295c-.466.046-.56.28-.374.466zm.793 3.08v13.904c0 .747.373 1.027 1.214.98l14.523-.84c.841-.046.935-.56.935-1.167V6.354c0-.606-.233-.933-.748-.887l-15.177.887c-.56.047-.747.327-.747.933zm14.337.745c.093.42 0 .84-.42.888l-.7.14v10.264c-.608.327-1.168.514-1.635.514-.748 0-.935-.234-1.495-.933l-4.577-7.186v6.952L12.21 19s0 .84-1.168.84l-3.222.186c-.093-.186 0-.653.327-.746l.84-.233V9.854L7.822 9.76c-.094-.42.14-1.026.793-1.073l3.456-.233 4.764 7.279v-6.44l-1.215-.139c-.093-.514.28-.887.747-.933zM1.936 1.035l13.31-.98c1.634-.14 2.055-.047 3.082.7l4.249 2.986c.7.513.934.653.934 1.213v16.378c0 1.026-.373 1.634-1.68 1.726l-15.458.934c-.98.047-1.448-.093-1.962-.747l-3.129-4.06c-.56-.747-.793-1.306-.793-1.96V2.667c0-.839.374-1.54 1.447-1.632z',
  'poe':
      'M24 12.513V8.36c0-.888-.717-1.608-1.603-1.615h-.013c-.498-.009-1.194-.123-1.688-.619-.44-.439-.584-1.172-.622-1.783l-.001.003c-.002-.014-.002-.03-.003-.044l-.001-.03a1.616 1.616 0 0 0-1.607-1.45H5.54a1.59 1.59 0 0 0-.164.008l-.055.009c-.034.004-.068.008-.102.015l-.069.017c-.028.008-.056.013-.083.022-.024.007-.045.015-.07.024-.026.01-.053.018-.08.03-.021.008-.042.02-.063.029-.027.013-.054.024-.08.038l-.059.034c-.025.015-.052.03-.077.047a.967.967 0 0 0-.061.045c-.021.015-.044.03-.065.05a1.21 1.21 0 0 0-.099.09c-.006.005-.013.01-.018.016l-.014.016a1.59 1.59 0 0 0-.094.102c-.017.02-.03.042-.046.062-.016.021-.033.042-.047.063l-.045.074-.037.062-.036.076a.682.682 0 0 0-.058.143l-.027.075-.02.074a.773.773 0 0 0-.018.078c-.006.03-.009.058-.013.088-.003.022-.008.045-.01.069-.003.022-.003.045-.004.068l-.002-.002c-.036.61-.182 1.345-.62 1.784-.496.495-1.191.61-1.69.618h-.012c-.05 0-.1.003-.147.007a1.27 1.27 0 0 0-.072.012c-.029.004-.057.007-.084.012l-.082.02-.072.018c-.026.009-.052.019-.079.027-.024.009-.048.016-.07.026-.024.01-.048.022-.072.034a.767.767 0 0 0-.072.033l-.068.04-.068.041a1.228 1.228 0 0 0-.072.054c-.018.014-.037.026-.053.04a1.627 1.627 0 0 0-.226.227c-.015.016-.027.036-.041.053a1.398 1.398 0 0 0-.054.074c-.016.022-.028.045-.041.067L.19 7.6c-.012.023-.022.047-.033.07l-.034.073c-.01.024-.017.046-.026.07-.01.027-.02.053-.027.08-.007.023-.012.047-.018.071l-.02.082-.012.084c-.003.024-.009.048-.01.072-.007.052-.01.106-.01.16v4.152c0 .888.717 1.609 1.603 1.616h.01c.5.008 1.196.123 1.69.618.43.43.577 1.143.618 1.746v4.13c0 .524.66.754.986.346l2.333-2.92h11.22c.861 0 1.563-.675 1.611-1.524l.001.003c.037-.61.183-1.344.622-1.783.495-.496 1.19-.61 1.689-.619h.012c.044 0 .088-.003.132-.007l.022-.001A1.613 1.613 0 0 0 24 12.513zm-3.85 1.69c-.502.503-1.215.613-1.717.619H5.566c-.501-.006-1.215-.114-1.717-.618-.408-.409-.565-1.117-.618-1.744V8.415c.052-.627.209-1.337.618-1.745.503-.503 1.216-.613 1.717-.619h12.867c.502.006 1.216.115 1.718.619.409.41.564 1.117.618 1.744v4.041c-.052.63-.209 1.339-.618 1.749zM8.424 7.99c-.892 0-1.615.723-1.615 1.615v1.616a1.615 1.615 0 1 0 3.23 0V9.604c0-.892-.723-1.615-1.615-1.615Zm7.154 0c-.893 0-1.616.723-1.616 1.615v1.616a1.615 1.615 0 1 0 3.231 0V9.604c0-.892-.723-1.615-1.615-1.615z',
  'replit_agent':
      'M2 1.5A1.5 1.5 0 0 1 3.5 0h7A1.5 1.5 0 0 1 12 1.5V8H3.5A1.5 1.5 0 0 1 2 6.5ZM12 8h8.5A1.5 1.5 0 0 1 22 9.5v5a1.5 1.5 0 0 1-1.5 1.5H12ZM2 17.5A1.5 1.5 0 0 1 3.5 16H12v6.5a1.5 1.5 0 0 1-1.5 1.5h-7A1.5 1.5 0 0 1 2 22.5Z',
  'github_models':
      'M12 .297c-6.63 0-12 5.373-12 12 0 5.303 3.438 9.8 8.205 11.385.6.113.82-.258.82-.577 0-.285-.01-1.04-.015-2.04-3.338.724-4.042-1.61-4.042-1.61C4.422 18.07 3.633 17.7 3.633 17.7c-1.087-.744.084-.729.084-.729 1.205.084 1.838 1.236 1.838 1.236 1.07 1.835 2.809 1.305 3.495.998.108-.776.417-1.305.76-1.605-2.665-.3-5.466-1.332-5.466-5.93 0-1.31.465-2.38 1.235-3.22-.135-.303-.54-1.523.105-3.176 0 0 1.005-.322 3.3 1.23.96-.267 1.98-.399 3-.405 1.02.006 2.04.138 3 .405 2.28-1.552 3.285-1.23 3.285-1.23.645 1.653.24 2.873.12 3.176.765.84 1.23 1.91 1.23 3.22 0 4.61-2.805 5.625-5.475 5.92.42.36.81 1.096.81 2.22 0 1.606-.015 2.896-.015 3.286 0 .315.21.69.825.57C20.565 22.092 24 17.592 24 12.297c0-6.627-5.373-12-12-12',
  'vertex_ai':
      'M12.19 2.38a9.344 9.344 0 0 0-9.234 6.893c.053-.02-.055.013 0 0-3.875 2.551-3.922 8.11-.247 10.941l.006-.007-.007.03a6.717 6.717 0 0 0 4.077 1.356h5.173l.03.03h5.192c6.687.053 9.376-8.605 3.835-12.35a9.365 9.365 0 0 0-2.821-4.552l-.043.043.006-.05A9.344 9.344 0 0 0 12.19 2.38zm-.358 4.146c1.244-.04 2.518.368 3.486 1.15a5.186 5.186 0 0 1 1.862 4.078v.518c3.53-.07 3.53 5.262 0 5.193h-5.193l-.008.009v-.04H6.785a2.59 2.59 0 0 1-1.067-.23h.001a2.597 2.597 0 1 1 3.437-3.437l3.013-3.012A6.747 6.747 0 0 0 8.11 8.24c.018-.01.04-.026.054-.023a5.186 5.186 0 0 1 3.67-1.69z',
  'zapier_agents':
      'M4.157 0A4.151 4.151 0 0 0 0 4.161v15.678A4.151 4.151 0 0 0 4.157 24h15.682A4.152 4.152 0 0 0 24 19.839V4.161A4.152 4.152 0 0 0 19.839 0H4.157Zm10.61 8.761h.03a.577.577 0 0 1 .23.038.585.585 0 0 1 .201.124.63.63 0 0 1 .162.431.612.612 0 0 1-.162.435.58.58 0 0 1-.201.128.58.58 0 0 1-.23.042.529.529 0 0 1-.235-.042.585.585 0 0 1-.332-.328.559.559 0 0 1-.038-.235.613.613 0 0 1 .17-.431.59.59 0 0 1 .405-.162Zm2.853 1.572c.03.004.061.004.095.004.325-.011.646.064.937.219.238.144.431.355.552.609.128.279.189.582.185.888v.193a2 2 0 0 1 0 .219h-2.498c.003.227.075.45.204.642a.78.78 0 0 0 .646.265.714.714 0 0 0 .484-.136.642.642 0 0 0 .23-.318l.915.257a1.398 1.398 0 0 1-.28.537c-.14.159-.321.284-.521.355a2.234 2.234 0 0 1-.836.136 1.923 1.923 0 0 1-1.001-.245 1.618 1.618 0 0 1-.665-.703 2.221 2.221 0 0 1-.227-1.036 1.95 1.95 0 0 1 .48-1.398 1.9 1.9 0 0 1 1.3-.488Zm-9.607.023c.162.004.325.026.48.079.207.065.4.174.563.314.26.302.393.692.366 1.088v2.276H8.53l-.109-.711h-.065c-.064.163-.155.31-.272.439a1.122 1.122 0 0 1-.374.264 1.023 1.023 0 0 1-.453.083 1.334 1.334 0 0 1-.866-.264.965.965 0 0 1-.329-.801.993.993 0 0 1 .076-.431 1.02 1.02 0 0 1 .242-.363 1.478 1.478 0 0 1 1.043-.303h.952v-.181a.696.696 0 0 0-.136-.454.553.553 0 0 0-.438-.154.695.695 0 0 0-.378.086.48.48 0 0 0-.193.254l-.99-.144a1.26 1.26 0 0 1 .257-.563c.14-.174.321-.302.533-.378.261-.091.54-.136.82-.129.053-.003.106-.007.163-.007Zm4.384.007c.174 0 .347.038.506.114.182.083.34.211.458.374.257.423.377.911.351 1.406a2.53 2.53 0 0 1-.355 1.448 1.148 1.148 0 0 1-1.009.517c-.204 0-.401-.045-.582-.136a1.052 1.052 0 0 1-.48-.457 1.298 1.298 0 0 1-.114-.234h-.045l.004 1.784h-1.059v-4.713h.904l.117.805h.057c.068-.208.177-.401.328-.56a1.129 1.129 0 0 1 .843-.344h.076v-.004Zm7.559.084h.903l.113.805h.053a1.37 1.37 0 0 1 .235-.484.813.813 0 0 1 .313-.242.82.82 0 0 1 .39-.076h.234v1.051h-.401a.662.662 0 0 0-.313.008.623.623 0 0 0-.272.155.663.663 0 0 0-.174.26.683.683 0 0 0-.027.314v1.875h-1.054v-3.666Zm-17.515.003h3.262v.896L3.73 13.104l.034.113h1.973l.042.9H2.4v-.9l1.931-1.754-.045-.117H2.441v-.896Zm11.815 0h1.055v3.659h-1.055V10.45Zm3.443.684.019.016a.69.69 0 0 0-.351.045.756.756 0 0 0-.287.204c-.11.155-.174.336-.189.522h1.545c-.034-.526-.257-.787-.74-.787h.003Zm-5.718.163c-.026 0-.057 0-.083.004a.78.78 0 0 0-.31.053.746.746 0 0 0-.257.189 1.016 1.016 0 0 0-.204.695v.064c-.015.257.057.507.204.711a.634.634 0 0 0 .253.196.638.638 0 0 0 .314.061.644.644 0 0 0 .578-.265c.14-.223.204-.48.189-.74a1.216 1.216 0 0 0-.181-.711.677.677 0 0 0-.503-.257Zm-4.509 1.266a.464.464 0 0 0-.268.102.373.373 0 0 0-.114.276c0 .053.008.106.027.155a.375.375 0 0 0 .087.132.576.576 0 0 0 .397.11v.004a.863.863 0 0 0 .563-.182.573.573 0 0 0 .211-.457v-.14h-.903Z',
  'make':
      'M13.38 3.498c-.27 0-.511.19-.566.465L9.85 18.986a.578.578 0 0 0 .453.678l4.095.826a.58.58 0 0 0 .682-.455l2.963-15.021a.578.578 0 0 0-.453-.678l-4.096-.826a.589.589 0 0 0-.113-.012zm-5.876.098a.576.576 0 0 0-.516.318L.062 17.697a.575.575 0 0 0 .256.774l3.733 1.877a.578.578 0 0 0 .775-.258l6.926-13.781a.577.577 0 0 0-.256-.776L7.762 3.658a.571.571 0 0 0-.258-.062zm11.74.115a.576.576 0 0 0-.576.576v15.426c0 .318.258.578.576.578h4.178a.58.58 0 0 0 .578-.578V4.287a.578.578 0 0 0-.578-.576Z',
  'langchain':
      'M13.796 0a6.93 6.93 0 0 0-4.91 2.019L5.451 5.455l3.273 3.27 3.432-3.432a2.284 2.284 0 0 1 3.277 0 2.28 2.28 0 0 1 0 3.275L12 12.001l3.273 3.273 3.433-3.435c2.692-2.692 2.692-7.127 0-9.82A6.92 6.92 0 0 0 13.796 0m-5.07 8.728-3.433 3.434c-2.692 2.693-2.692 7.126 0 9.819A6.92 6.92 0 0 0 10.203 24a6.93 6.93 0 0 0 4.911-2.02l3.432-3.432-3.271-3.272-3.433 3.433a2.284 2.284 0 0 1-3.277 0 2.28 2.28 0 0 1 0-3.276L12 12z',
  'muse': 'M12 2l2.2 7.8L22 12l-7.8 2.2L12 22l-2.2-7.8L2 12l7.8-2.2z',
  'instinct': 'M13 2L4.5 13.5H11L9.5 22 19 10h-6.5z',
  'copilot': 'M12 3a9 9 0 1 0 9 9h-4.2a4.8 4.8 0 1 1-4.8-4.8z',
  'openclaw':
      'M6.5 2.5C5.4 8.6 6.2 14.8 9.5 21 5.2 16.8 3.4 9.6 6.5 2.5zM12.5 1.8c-1.1 6.8-.2 13.8 3.2 20.4-4.5-4.6-6.4-12.6-3.2-20.4zM18.5 2.5C17.4 8.6 18.2 14.8 21.5 21c-4.3-4.2-6.1-11.4-3-18.5z',
  'custom_api':
      'M15.5 3a6.5 6.5 0 1 0 3.4 11.7L21.5 17v-4h-4v-4h-3.2A6.5 6.5 0 0 0 15.5 3z',
  'bridge':
      'M10.6 13.4a4 4 0 0 0 5.7 0l3-3a4 4 0 1 0-5.7-5.7l-1.5 1.5 1.4 1.4 1.5-1.5a2 2 0 1 1 2.9 2.9l-3 3a2 2 0 0 1-2.9 0zM13.4 10.6a4 4 0 0 0-5.7 0l-3 3a4 4 0 1 0 5.7 5.7l1.5-1.5-1.4-1.4-1.5 1.5a2 2 0 1 1-2.9-2.9l3-3a2 2 0 0 1 2.9 0z',
  'demo':
      'M10 2.5h4V5h-1v4.6l5.2 9.2A2.2 2.2 0 0 1 16.3 22H7.7a2.2 2.2 0 0 1-1.9-3.2L11 9.6V5h-1z',
  'cohere': 'M12.5 3a9 9 0 1 0 8.5 12h-4.6a4.4 4.4 0 1 1-3.9-7.4z',
  'replicate':
      'M12 2.8l9.2 5L12 12.8 2.8 7.8zM3.6 12.4l8.4 4.6 8.4-4.6 1.8 1.8L12 19.8 1.8 14.2zM3.6 17.2l8.4 4.6 8.4-4.6 1.8 1.8L12 24.6 1.8 19z',
  'azure_openai':
      'M13.8 2.8L22 21h-4.8l-2.1-4.4H9.4L7.4 21H2.8l7.7-18.2zM12.3 8.4l-1.7 5h3.3z',
  'bedrock':
      'M3.2 14.6c4.9 4.2 12.8 4.2 17.6-.6l-1.9-1.1 4.1-1.2-1.1 4.2-1.2-2c-5 5.1-13 5.2-17.5.7zM15.8 3.5l1.2 3.4 3.4 1.2-3.4 1.2-1.2 3.4-1.2-3.4-3.4-1.2 3.4-1.2z',
  'watsonx':
      'M4 3.5h16v2.4H4zM4 7.8h16v2.4H4zM4 12.1h16v2.4H4zM4 16.4h16v2.4H4zM4 20.7h10v1.8H4z',
  'cloudflare_workers_ai':
      'M7.2 19a4.8 4.8 0 0 1-.7-9.5A6.4 6.4 0 0 1 18.9 11 4 4 0 0 1 18 19z',
  'pi': 'M3.5 4.5h17v3.2h-3.2v11.8h-3.6V7.7h-3.4v11.8H6.7V7.7H3.5z',
  'windsurf':
      'M2.2 15.8C6 7.6 10.2 7.4 12.4 12.2c1.7 3.8 5.2 4.6 9.4-2.4-1.8 8.2-6.8 11.4-11.2 8.4-3.4-2.3-6.2-.6-8.4-2.4z',
  'kiro':
      'M12 2.8a7.2 7.2 0 0 1 7.2 7.2v9.2l-3.6-2.6-3.6 2.6-3.6-2.6L4.8 19.2V10A7.2 7.2 0 0 1 12 2.8z',
  'lovable':
      'M12 21.2S3.6 15.6 3.6 9.6A4.6 4.6 0 0 1 12 6.4a4.6 4.6 0 0 1 8.4 3.2c0 6-8.4 11.6-8.4 11.6z',
  'bolt': 'M13.2 1.8L4.2 14h5.9l-1.1 8.2L18.4 10h-6z',
  'stability': 'M12 2.5a9.5 9.5 0 1 0 9.5 9.5h-4.2a5.3 5.3 0 1 1-5.3-5.3z',
  'elevenlabs': 'M7 3h3.2v18H7zM13.8 3H17v18h-3.2z',
  'deepgram':
      'M3.5 10h2.4v4H3.5zM7.8 7h2.4v10H7.8zM12.1 4h2.4v16h-2.4zM16.4 8h2.4v8h-2.4zM20.7 10.8h1.8v2.4h-1.8z',
  'assemblyai':
      'M4 9h2.6v6H4zM8.4 6h2.6v12H8.4zM12.8 3.5h2.6v17h-2.6zM17.2 7.5h2.6v9h-2.6z',
  'midjourney':
      'M13.2 2.8L19.6 15h-6.4zM10.8 5.6L5.2 15h5.6zM3.5 17.8h17l-2.2 3.4H5.7z',
  'black_forest':
      'M12 1.8l5.2 7h-3.1l4.3 6.2H5.6l4.3-6.2H6.8zM10.9 15h2.2v7.2h-2.2z',
  'cartesia':
      'M4.5 11h2.2v2H4.5zM8.2 8h2.2v8H8.2zM11.9 5h2.2v14h-2.2zM15.6 8.8h2.2v6.4h-2.2zM19.3 11h2.2v2h-2.2z',
  'playht': 'M6 4.5v15l13-7.5zM3 8h2v8H3z',
  'genspark': 'M12 1.8l2.4 8 8 2.2-8 2.2-2.4 8-2.4-8-8-2.2 8-2.2z',
  'botpress':
      'M10.8 1.8h2.4v3h-2.4zM6 6.5h12A3.5 3.5 0 0 1 21.5 10v6A3.5 3.5 0 0 1 18 19.5H6A3.5 3.5 0 0 1 2.5 16v-6A3.5 3.5 0 0 1 6 6.5zM8 21h8v1.8H8z',
  'manychat':
      'M5.5 3h13A3.5 3.5 0 0 1 22 6.5v7A3.5 3.5 0 0 1 18.5 17H11l-6.2 4.6V17A3.5 3.5 0 0 1 2 13.5v-7A3.5 3.5 0 0 1 5.5 3z',
  'landbot':
      'M5.5 3h13A3.5 3.5 0 0 1 22 6.5v7A3.5 3.5 0 0 1 18.5 17H11l-6.2 4.6V17A3.5 3.5 0 0 1 2 13.5v-7A3.5 3.5 0 0 1 5.5 3z',
  'voiceflow':
      'M4 10.5h2.4v3H4zM8 7h2.4v10H8zM12 4h2.4v16H12zM16 8.5h2.4v7H16zM20 11h1.8v2H20z',
  'hermes':
      'M2.8 19.2c6.2-.8 12.6-5.6 18.4-15.4-.8 8.6-5.8 14.8-14.2 16.8l3.8-5.2c-2.8 2-5.6 3.2-8 3.8z',
  'langgraph':
      'M13.796 0a6.93 6.93 0 0 0-4.91 2.019L5.451 5.455l3.273 3.27 3.432-3.432a2.284 2.284 0 0 1 3.277 0 2.28 2.28 0 0 1 0 3.275L12 12.001l3.273 3.273 3.433-3.435c2.692-2.692 2.692-7.127 0-9.82A6.92 6.92 0 0 0 13.796 0m-5.07 8.728-3.433 3.434c-2.692 2.693-2.692 7.126 0 9.819A6.92 6.92 0 0 0 10.203 24a6.93 6.93 0 0 0 4.911-2.02l3.432-3.432-3.271-3.272-3.433 3.433a2.284 2.284 0 0 1-3.277 0 2.28 2.28 0 0 1 0-3.276L12 12z',
  'meta_llama':
      'M6.915 4.03c-1.968 0-3.683 1.28-4.871 3.113C.704 9.208 0 11.883 0 14.449c0 .706.07 1.369.21 1.973a6.624 6.624 0 0 0 .265.86 5.297 5.297 0 0 0 .371.761c.696 1.159 1.818 1.927 3.593 1.927 1.497 0 2.633-.671 3.965-2.444.76-1.012 1.144-1.626 2.663-4.32l.756-1.339.186-.325c.061.1.121.196.183.3l2.152 3.595c.724 1.21 1.665 2.556 2.47 3.314 1.046.987 1.992 1.22 3.06 1.22 1.075 0 1.876-.355 2.455-.843a3.743 3.743 0 0 0 .81-.973c.542-.939.861-2.127.861-3.745 0-2.72-.681-5.357-2.084-7.45-1.282-1.912-2.957-2.93-4.716-2.93-1.047 0-2.088.467-3.053 1.308-.652.57-1.257 1.29-1.82 2.05-.69-.875-1.335-1.547-1.958-2.056-1.182-.966-2.315-1.303-3.454-1.303zm10.16 2.053c1.147 0 2.188.758 2.992 1.999 1.132 1.748 1.647 4.195 1.647 6.4 0 1.548-.368 2.9-1.839 2.9-.58 0-1.027-.23-1.664-1.004-.496-.601-1.343-1.878-2.832-4.358l-.617-1.028a44.908 44.908 0 0 0-1.255-1.98c.07-.109.141-.224.211-.327 1.12-1.667 2.118-2.602 3.358-2.602zm-10.201.553c1.265 0 2.058.791 2.675 1.446.307.327.737.871 1.234 1.579l-1.02 1.566c-.757 1.163-1.882 3.017-2.837 4.338-1.191 1.649-1.81 1.817-2.486 1.817-.524 0-1.038-.237-1.383-.794-.263-.426-.464-1.13-.464-2.046 0-2.221.63-4.535 1.66-6.088.454-.687.964-1.226 1.533-1.533a2.264 2.264 0 0 1 1.088-.285z',
  'ai21': 'M5 20 11 4h3l6 16h-3.6l-1.2-3.5H9.8L8.6 20zm6-6.5h3L12.5 9z',
  'anthropic':
      'M13.7 3h3.1l4.4 18h-3.5l-1-4.4H8.5L7.5 21H4L9.2 3h3l-2.7 10.4h5.9z',
  'azure':
      'M13.5 3 5 20h4.2l1.6-3.4h5L17.4 20H22L15.2 5.2zM12.2 13.6l1.5-3.2 1.2 3.2z',
  'baseten': 'M4 20 12 4l8 16h-4.5L12 12.5 8.5 20z',
  'cline': 'M17.5 5.5A8 8 0 1 0 17.5 18.5l-2.8-2.8a4.2 4.2 0 1 1 0-7.4z',
  'continue_dev': 'M7 4v16l13-8z',
  'dify': 'M5 3h8a9 9 0 0 1 0 18H5zm4 4v10h4a5 5 0 0 0 0-10z',
  'exa': 'M5 4h14v4H9v3h8v4H9v5h10v4H5z',
  'firebase': 'M7 20 9.5 5l3 6 2.5-4L19 18c-3.5 2.5-8.5 3-12 2z',
  'flux':
      'M4 6c5-3 11-3 16 0-5 3-11 3-16 0zM4 12c5-3 11-3 16 0-5 3-11 3-16 0zM4 18c5-3 11-3 16 0-5 3-11 3-16 0z',
  'glm': 'M12 2a10 10 0 1 0 10 10h-8.5v-3.5H22A10 10 0 0 0 12 2z',
  'groq': 'M13.2 1.5 4.5 13.4h5.4L8.6 22.5l8.7-11.9h-5.4z',
  'hailuo': 'M4 18c3-6 6-9 8-13 2 4 5 7 8 13-3-1.5-5.5-2-8-2s-5 .5-8 2z',
  'kling': 'M6 3v18h4v-7l7 7h5l-8.5-8L21 4h-5l-6 6V3z',
  'manus': 'M3 20V5l6 8 3-5 3 5 6-8v15h-4v-8l-5 6-5-6v8z',
  'microsoft':
      'M3 3h8.5v8.5H3zM12.5 3H21v8.5h-8.5zM3 12.5h8.5V21H3zM12.5 12.5H21V21h-8.5z',
  'minimax': 'M3 18V7l5 6 4-6 4 6 5-6v11h-4v-5l-5 5-5-5v5z',
  'minimax_hailuo':
      'M4 18c3-6 6-9 8-13 2 4 5 7 8 13-3-1.5-5.5-2-8-2s-5 .5-8 2z',
  'novita': 'm12 2 2.5 7.5L22 12l-7.5 2.5L12 22l-2.5-7.5L2 12l7.5-2.5z',
  'phind': 'M6 21V4h7a6 6 0 0 1 0 12H9.5v5zM9.5 7v6H13a3 3 0 0 0 0-6z',
  'pika': 'm12 2 2.4 7.6L22 12l-7.6 2.4L12 22l-2.4-7.6L2 12l7.6-2.4z',
  'runway': 'M4 20 10 4h4L8 20zM14 20l6-16h-4l-6 16z',
  'salesforce':
      'M7 18a4.5 4.5 0 0 1-.6-9A6 6 0 0 1 18 8.2 4.8 4.8 0 0 1 17.5 18z',
  'siliconflow': 'M5 3h14v5H10v3h7v5h-7v5H5z',
  'slack':
      'M9 3a2 2 0 0 1 2 2v6H9a2 2 0 0 1 0-4h2V5a2 2 0 0 1-2-2zM21 9a2 2 0 0 1-2 2h-6V9a2 2 0 0 1 4 0v2h2a2 2 0 0 1 2-2zM15 21a2 2 0 0 1-2-2v-6h2a2 2 0 0 1 0 4h-2v2a2 2 0 0 1 2 2zM3 15a2 2 0 0 1 2-2h6v2a2 2 0 0 1-4 0v-2H5a2 2 0 0 1-2-2z',
  'supabase': 'M13.2 1.5 4.5 13.4h5.4L8.6 22.5l8.7-11.9h-5.4z',
  'tabnine': 'M4 5h16v4h-6v11h-4V9H4z',
  'v0': 'm3 4 6 16h3L6 4zM13 4l6 16h-3L10 4z',
  'vercel': 'M12 4 22 20H2z',
  'vllm': 'm3 4 6 16h3L6 4zM12 4l6 16h3L15 4z',
  'whatsapp':
      'M12 2a10 10 0 0 0-8.6 15.1L2 22l5-1.3A10 10 0 1 0 12 2zm5.2 14.2c-.2.6-1.3 1.2-1.8 1.2-.5.1-1 .2-3.4-.7-2.9-1.2-4.7-4.1-4.9-4.3-.1-.2-1.1-1.5-1.1-2.9s.7-2 1-2.3c.2-.3.5-.3.7-.3h.5c.2 0 .4 0 .6.5l.9 2.1c.1.2.1.4 0 .6l-.4.6-.4.5c-.1.1-.3.3-.1.6.2.3.8 1.4 1.8 2.2 1.2 1.1 2.3 1.5 2.6 1.6.3.1.5.1.7-.1l1-1.2c.2-.3.4-.2.7-.1l2.1 1c.3.2.5.3.6.4 0 .1 0 .7-.2 1.3z',
};

/// لوجو حقيقي للخدمة (مسار SVG مرسوم، من غير حرف أول)
class BrandLogo extends StatelessWidget {
  final String serviceId;
  final double size;
  final Color color;
  const BrandLogo(this.serviceId,
      {super.key, this.size = 28, this.color = Colors.white});
  @override
  Widget build(BuildContext context) {
    final d = kRealServiceLogoPaths[serviceId] ?? kServiceLogoPaths[serviceId];
    if (d == null) return const SizedBox.shrink();
    return SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _SvgPathPainter(d, color)));
  }
}

class _SvgPathPainter extends CustomPainter {
  final String d;
  final Color color;
  _SvgPathPainter(this.d, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final path = parseSvgPath(d);
    final scale = size.width / 24;
    canvas.scale(scale, scale);
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SvgPathPainter old) => old.d != d || old.color != color;
}

Path parseSvgPath(String d) {
  final path = Path();
  final tokens = RegExp(
          r'[MmLlHhVvCcSsQqTtAaZz]|[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?')
      .allMatches(d)
      .map((m) => m.group(0)!)
      .toList();
  var i = 0;
  var cmd = '';
  var x = 0.0, y = 0.0, sx = 0.0, sy = 0.0;
  var cx = 0.0, cy = 0.0;
  bool isCmd(String t) => RegExp(r'^[A-Za-z]$').hasMatch(t);
  double num() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (isCmd(tokens[i])) {
      cmd = tokens[i++];
      if (cmd == 'Z' || cmd == 'z') {
        path.close();
        x = sx;
        y = sy;
        continue;
      }
    }
    final rel = cmd == cmd.toLowerCase();
    switch (cmd.toUpperCase()) {
      case 'M':
        final nx = num() + (rel ? x : 0), ny = num() + (rel ? y : 0);
        path.moveTo(nx, ny);
        x = sx = nx;
        y = sy = ny;
        cmd = rel ? 'l' : 'L';
        break;
      case 'L':
        final nx = num() + (rel ? x : 0), ny = num() + (rel ? y : 0);
        path.lineTo(nx, ny);
        x = nx;
        y = ny;
        break;
      case 'H':
        x = num() + (rel ? x : 0);
        path.lineTo(x, y);
        break;
      case 'V':
        y = num() + (rel ? y : 0);
        path.lineTo(x, y);
        break;
      case 'C':
        final x1 = num() + (rel ? x : 0), y1 = num() + (rel ? y : 0);
        final x2 = num() + (rel ? x : 0), y2 = num() + (rel ? y : 0);
        final nx = num() + (rel ? x : 0), ny = num() + (rel ? y : 0);
        path.cubicTo(x1, y1, x2, y2, nx, ny);
        cx = x2;
        cy = y2;
        x = nx;
        y = ny;
        break;
      case 'S':
        final x1 = 2 * x - cx, y1 = 2 * y - cy;
        final x2 = num() + (rel ? x : 0), y2 = num() + (rel ? y : 0);
        final nx = num() + (rel ? x : 0), ny = num() + (rel ? y : 0);
        path.cubicTo(x1, y1, x2, y2, nx, ny);
        cx = x2;
        cy = y2;
        x = nx;
        y = ny;
        break;
      case 'Q':
        final x1 = num() + (rel ? x : 0), y1 = num() + (rel ? y : 0);
        final nx = num() + (rel ? x : 0), ny = num() + (rel ? y : 0);
        path.quadraticBezierTo(x1, y1, nx, ny);
        cx = x1;
        cy = y1;
        x = nx;
        y = ny;
        break;
      case 'T':
        final x1 = 2 * x - cx, y1 = 2 * y - cy;
        final nx = num() + (rel ? x : 0), ny = num() + (rel ? y : 0);
        path.quadraticBezierTo(x1, y1, nx, ny);
        cx = x1;
        cy = y1;
        x = nx;
        y = ny;
        break;
      case 'A':
        final rx = num(), ry = num();
        num(); // rotation
        final large = num() != 0, sweep = num() != 0;
        final nx = num() + (rel ? x : 0), ny = num() + (rel ? y : 0);
        path.arcToPoint(Offset(nx, ny),
            radius: Radius.elliptical(rx, ry),
            largeArc: large,
            clockwise: sweep);
        x = nx;
        y = ny;
        break;
      default:
        i++;
    }
    if (!'CSQTcsqt'.contains(cmd)) {
      cx = x;
      cy = y;
    }
  }
  return path;
}

/// أفاتار لكل AI: لوجو الخدمة الحقيقي الشكل لو موجود، وغير كده رمز
/// واضح مميز لكل خدمة (مش حرف أول أبدًا) بلون هويتها.
Widget serviceAvatar(AiService s, {double radius = 24}) {
  final color = _brandColors[s.id] ?? s.color;
  return Container(
    width: radius * 2,
    height: radius * 2,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: [color, color.withValues(alpha: 0.72)],
      ),
      border: Border.all(color: color.withValues(alpha: 0.55)),
    ),
    alignment: Alignment.center,
    child: (kRealServiceLogoPaths.containsKey(s.id) ||
            kServiceLogoPaths.containsKey(s.id))
        ? BrandLogo(s.id, size: radius * 1.12)
        : SizedBox(
            width: radius * 1.25,
            height: radius * 1.25,
            child: CustomPaint(painter: _ServiceSymbolPainter(s)),
          ),
  );
}

/// رمز مميز لكل خدمة من غير لوجو SVG: شكل حسب فئتها + تنويعة ثابتة
/// من اسمها، فكل خدمة ليها علامة مختلفة تتعرف بيها.
class _ServiceSymbolPainter extends CustomPainter {
  final AiService service;
  _ServiceSymbolPainter(this.service);

  int get _hash =>
      service.id.codeUnits.fold(7, (a, c) => (a * 31 + c) & 0x7fffffff);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24;
    canvas.scale(scale, scale);
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = Colors.white;
    final variant = _hash % 4;
    switch (service.category) {
      case 'coding':
        // قوسين كود + شرطة/نقطة حسب التنويعة
        canvas.drawPath(
            Path()
              ..moveTo(8.5, 6)
              ..lineTo(4, 12)
              ..lineTo(8.5, 18),
            stroke);
        canvas.drawPath(
            Path()
              ..moveTo(15.5, 6)
              ..lineTo(20, 12)
              ..lineTo(15.5, 18),
            stroke);
        if (variant == 0) {
          canvas.drawLine(
              const Offset(13.5, 5.5), const Offset(10.5, 18.5), stroke);
        } else if (variant == 1) {
          canvas.drawCircle(const Offset(12, 12), 1.7, fill);
        } else if (variant == 2) {
          canvas.drawLine(const Offset(10, 12), const Offset(14, 12), stroke);
        } else {
          canvas.drawCircle(const Offset(12, 8.5), 1.4, fill);
          canvas.drawCircle(const Offset(12, 15.5), 1.4, fill);
        }
        break;
      case 'media':
        if (variant.isEven) {
          // زر تشغيل في إطار
          canvas.drawRRect(
              RRect.fromRectAndRadius(const Rect.fromLTWH(3.5, 5.5, 17, 13),
                  const Radius.circular(3.5)),
              stroke);
          canvas.drawPath(
              Path()
                ..moveTo(10.2, 9.2)
                ..lineTo(15.8, 12)
                ..lineTo(10.2, 14.8)
                ..close(),
              fill);
        } else {
          // موجة صوت
          const heights = [5.0, 10.0, 15.0, 8.0, 12.0];
          for (var i = 0; i < heights.length; i++) {
            final x = 4.5 + i * 3.8;
            final h = heights[(i + variant) % heights.length];
            canvas.drawLine(
                Offset(x, 12 - h / 2), Offset(x, 12 + h / 2), stroke);
          }
        }
        break;
      case 'platform':
        // عقد متصلة
        const nodes = [
          Offset(6, 6),
          Offset(18, 8),
          Offset(9, 18),
          Offset(18.5, 17.5)
        ];
        canvas.drawLine(nodes[0], nodes[1], stroke);
        canvas.drawLine(nodes[0], nodes[2], stroke);
        canvas.drawLine(nodes[1], nodes[3], stroke);
        canvas.drawLine(nodes[2], nodes[3], stroke);
        if (variant.isOdd) canvas.drawLine(nodes[0], nodes[3], stroke);
        for (var i = 0; i < nodes.length; i++) {
          canvas.drawCircle(nodes[i], i == variant ? 3 : 2.2, fill);
        }
        break;
      case 'local':
        // شريحة محلية
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                const Rect.fromLTWH(7, 7, 10, 10), const Radius.circular(2)),
            stroke);
        canvas.drawCircle(
            const Offset(12, 12), variant.isEven ? 2.4 : 1.6, fill);
        for (final x in [9.5, 12.0, 14.5]) {
          canvas.drawLine(Offset(x, 3.5), Offset(x, 7), stroke);
          canvas.drawLine(Offset(x, 17), Offset(x, 20.5), stroke);
        }
        for (final y in [9.5, 14.5]) {
          canvas.drawLine(Offset(3.5, y), Offset(7, y), stroke);
          canvas.drawLine(Offset(17, y), Offset(20.5, y), stroke);
        }
        break;
      default:
        // نماذج/API/مشهورين: مدار/سداسي/موجات/انفجار نجمي
        switch (variant) {
          case 0:
            canvas.drawCircle(const Offset(12, 12), 3.2, fill);
            canvas.save();
            canvas.translate(12, 12);
            canvas.rotate(-0.5);
            canvas.drawOval(
                Rect.fromCenter(center: Offset.zero, width: 19, height: 8.5),
                stroke);
            canvas.restore();
            canvas.drawCircle(const Offset(19.5, 6.5), 1.8, fill);
            break;
          case 1:
            final hex = Path();
            for (var i = 0; i < 6; i++) {
              final angle = i * 3.14159265 / 3 - 3.14159265 / 2;
              final point =
                  Offset(12 + 8.5 * cos(angle), 12 + 8.5 * sin(angle));
              i == 0
                  ? hex.moveTo(point.dx, point.dy)
                  : hex.lineTo(point.dx, point.dy);
            }
            hex.close();
            canvas.drawPath(hex, stroke);
            canvas.drawCircle(const Offset(12, 12), 2.6, fill);
            break;
          case 2:
            for (var row = 0; row < 3; row++) {
              final y = 7.5 + row * 4.5;
              final wave = Path()..moveTo(3.5, y);
              wave.quadraticBezierTo(7.5, y - 3.4, 12, y);
              wave.quadraticBezierTo(16.5, y + 3.4, 20.5, y);
              canvas.drawPath(wave, stroke);
            }
            break;
          default:
            for (var i = 0; i < 8; i++) {
              final angle = i * 3.14159265 / 4;
              final inner = i.isEven ? 3.4 : 5.2;
              canvas.drawLine(
                Offset(12 + inner * cos(angle), 12 + inner * sin(angle)),
                Offset(12 + 9 * cos(angle), 12 + 9 * sin(angle)),
                stroke,
              );
            }
            canvas.drawCircle(const Offset(12, 12), 2.2, fill);
        }
    }
  }

  @override
  bool shouldRepaint(_ServiceSymbolPainter old) => old.service.id != service.id;
}

/// أفاتار AI محفوظ: بنعرف خدمته من service أو provider أو الاسم
Widget agentAvatar(Map<dynamic, dynamic> a, {double radius = 24}) {
  var svc = serviceById(a['service']?.toString());
  svc ??= serviceById(a['provider']?.toString() == 'openai'
      ? 'chatgpt'
      : a['provider']?.toString());
  if (svc == null) {
    final name = '${a['name'] ?? ''}'.toLowerCase();
    for (final c in aiCatalog) {
      if (name.contains(c.name.toLowerCase()) || name.contains(c.id)) {
        svc = c;
        break;
      }
    }
  }
  if (svc != null) return serviceAvatar(svc, radius: radius);
  return Container(
    width: radius * 2,
    height: radius * 2,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(colors: [kOrange, kTeal]),
    ),
    alignment: Alignment.center,
    child: Icon(Icons.smart_toy_outlined,
        color: Colors.white, size: radius * 1.05),
  );
}

/// حالة اتصال واضحة للـAI. السيرفر v7 بيرجع connection_state=
/// 'key_saved' بعد حفظ المفتاح وقبل أي اختبار ناجح، فدي مش "متصل".
(String, Color) agentStatus(Map<dynamic, dynamic> a) {
  final state = (a['connection_state'] ?? a['health'])?.toString();
  switch (state) {
    case 'key_saved':
      return (t('المفتاح محفوظ — لسه ما اتختبرش'), const Color(0xFFB7791F));
    case 'connected':
    case 'online':
      return (t('متصل'), const Color(0xFF2E9E5B));
    case 'testing':
      return (t('بيختبر الاتصال…'), kOrange);
    case 'no_credit':
      return (t('مفيش رصيد'), const Color(0xFFC75146));
    case 'model_error':
      return (t('موديل مش متاح'), const Color(0xFFC75146));
    case 'key_error':
      return (t('مفتاح مرفوض'), const Color(0xFFC75146));
    case 'rate_limit':
      return (t('حد الطلبات'), const Color(0xFFB7791F));
    case 'provider_error':
      return (t('خطأ مزود'), const Color(0xFFC75146));
  }
  final status = a['status']?.toString();
  if (status == 'online') return (t('متصل'), const Color(0xFF2E9E5B));
  if (status == 'busy') return (t('بيشتغل'), kOrange);
  final type = a['type']?.toString();
  if (type == 'demo') return (t('تجريبي'), kTeal);
  if (type == 'bridge') return (t('مستني الربط'), const Color(0xFFB7791F));
  if (type == 'api') {
    final knowsKey = a.containsKey('secret_id') ||
        a.containsKey('has_key') ||
        a.containsKey('has_api_key');
    final hasKey = a['secret_id'] != null ||
        truthy(a['has_key']) ||
        truthy(a['has_api_key']);
    if (knowsKey && !hasKey) return (t('محتاج مفتاح'), const Color(0xFFC75146));
    if (hasKey) {
      return (t('المفتاح محفوظ — لسه ما اتختبرش'), const Color(0xFFB7791F));
    }
  }
  return (t('غير متصل'), Colors.grey);
}

/// وصف نتيجة اختبار الاتصال بوضوح: متصل/مفيش رصيد/مفتاح مرفوض/
/// موديل/نفق 502، مع تفصيلة السيرفر لو موجودة.
(String, Color, String) describeTestResult(
    dynamic data, Map<dynamic, dynamic> agent) {
  if (data is Map) {
    final merged = <dynamic, dynamic>{...agent, ...data};
    if (data['agent'] is Map) merged.addAll(data['agent'] as Map);
    final detail = firstText(data, ['detail', 'message', 'error', 'reason']);
    final state = (merged['connection_state'] ?? merged['health'])?.toString();
    final ok = data['ok'] == true ||
        data['success'] == true ||
        state == 'connected' ||
        state == 'online' ||
        merged['status'] == 'online';
    if (ok) return (t('متصل — الاختبار نجح'), const Color(0xFF2E9E5B), detail);
    final (label, color) = agentStatus(merged);
    if (state == 'key_saved') {
      return ('${t('الاختبار ما نجحش')} — $label', color, detail);
    }
    if (label == t('غير متصل') && detail.isEmpty) {
      return (t('الاختبار ما نجحش'), const Color(0xFFC75146), detail);
    }
    return (label, color, detail);
  }
  return (t('الاختبار ما نجحش'), const Color(0xFFC75146), '');
}

String formatLastTest(dynamic value) {
  final raw = '${value ?? ''}'.trim();
  if (raw.isEmpty) return '';
  final clean = raw.replaceFirst('T', ' ');
  return clean.length > 16 ? clean.substring(0, 16) : clean;
}

/// خطوات البداية الثلاث
class OnboardingSteps extends StatelessWidget {
  const OnboardingSteps({super.key});
  @override
  Widget build(BuildContext context) {
    final steps = [
      t('ضيف AI من القائمة'),
      t('اربطه بمفتاح API أو رسالة ربط واحدة'),
      t('ابدأ شات وكلم فريقك كله في مكان واحد'),
    ];
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('ابدأ في 3 خطوات'),
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            for (var i = 0; i < steps.length; i++)
              Padding(
                padding:
                    EdgeInsets.only(bottom: i == steps.length - 1 ? 0 : 12),
                child: Row(children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: i == 1 ? kTeal : kOrange,
                    child: Text('${i + 1}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                      child:
                          Text(steps[i], style: const TextStyle(fontSize: 15))),
                ]),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------- إضافة AI: اختار خدمة، خطوة واحدة، خلاص ----------
class AddAiPage extends StatefulWidget {
  final Future<void> Function() reload;
  final Stream<Map<String, dynamic>>? events;
  const AddAiPage({super.key, required this.reload, this.events});
  @override
  State<AddAiPage> createState() => _AddAiPageState();
}

class _AddAiPageState extends State<AddAiPage> {
  final search = TextEditingController();
  final name = TextEditingController();
  final apiKey = TextEditingController();
  final role = TextEditingController();
  final model = TextEditingController();
  final baseUrl = TextEditingController();
  final wakeUrl = TextEditingController();
  AiService? selected;
  String method = 'bridge'; // لما الخدمة تدعم الطريقتين
  String visibility = 'private';
  int? secretId;
  List<dynamic> secrets = [];
  bool busy = false;
  String? error;
  String? connectMessage;
  String createdName = '';
  int _createdConversationId = 0;
  Map<dynamic, dynamic> _createdAgent = {};
  String? _idempotencyKey;
  String _createStatus = '';

  void _langChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    langNotifier.addListener(_langChanged);
    _loadSecrets();
  }

  Future<void> _loadSecrets() async {
    try {
      final data = await api.get('/api/vault');
      if (mounted) setState(() => secrets = asList(data, ['secrets']));
    } catch (_) {}
  }

  @override
  void dispose() {
    langNotifier.removeListener(_langChanged);
    for (final c in [search, name, apiKey, role, model, baseUrl, wakeUrl]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _useApi =>
      selected != null &&
      (selected!.mode == 'api' ||
          (selected!.mode == 'both' && method == 'api'));

  void _pick(AiService s) => setState(() {
        selected = s;
        method = 'bridge';
        error = null;
        _idempotencyKey = null;
        _createStatus = '';
        // النموذج الافتراضي الصحيح جاهز من الأول
        model.text = defaultModelFor(s);
      });

  Future<void> _create() async {
    final s = selected!;
    final type = s.mode == 'demo' ? 'demo' : (_useApi ? 'api' : 'bridge');
    if (type == 'api') {
      final mErr = modelError(s, model.text);
      if (mErr != null) {
        setState(() => error = mErr);
        return;
      }
    }
    if (type == 'api' &&
        apiKey.text.trim().isEmpty &&
        secretId == null &&
        baseUrl.text.trim().isEmpty) {
      setState(() =>
          error = t('حط مفتاح API الأول، أو اختر مفتاح من الخزنة في المتقدم'));
      return;
    }
    setState(() {
      busy = true;
      error = null;
      _createStatus = '';
      _createdConversationId = 0;
      _createdAgent = {};
    });
    final displayName =
        name.text.trim().isEmpty ? s.displayName : name.text.trim();
    // نفس المفتاح لو إعادة المحاولة بعد 502، فالإنشاء ما يتكررش
    _idempotencyKey ??= 'ai-team-${newClientId()}';
    try {
      final a = await api.post(
        '/api/agents',
        {
          'service': s.id,
          'name': displayName,
          'type': type,
          if (type == 'api') 'provider': s.provider,
          if (role.text.trim().isNotEmpty) 'role': role.text.trim(),
          if (type == 'api')
            'model': model.text.trim().isEmpty
                ? defaultModelFor(s)
                : model.text.trim(),
          if (type == 'api' && baseUrl.text.trim().isNotEmpty)
            'base_url': baseUrl.text.trim(),
          if (type == 'api' && apiKey.text.trim().isNotEmpty)
            'api_key': apiKey.text.trim(),
          if (type == 'api' && secretId != null && apiKey.text.trim().isEmpty)
            'secret_id': secretId,
          if (type == 'bridge' && wakeUrl.text.trim().isNotEmpty)
            'wake_url': wakeUrl.text.trim(),
          'visibility': visibility,
        },
        retryable: true,
        idempotencyKey: _idempotencyKey,
      );
      // الإنشاء نجح من هنا ورايح، حتى لو الاختبار فشل أو النفق وقع:
      // ما بنحذفش ولا بنعيد الإنشاء.
      _idempotencyKey = null;
      await widget.reload();
      if (!mounted) return;
      String msg = '';
      Map<dynamic, dynamic> agent = {'name': displayName, 'service': s.id};
      if (a is Map) {
        msg = firstText(a, ['connect_message', 'connectMessage']);
        if (a['agent'] is Map) {
          agent = {...agent, ...(a['agent'] as Map)};
          if (msg.isEmpty) {
            msg = firstText(
                a['agent'] as Map, ['connect_message', 'connectMessage']);
          }
        } else if (a['id'] != null) {
          agent = {...agent, ...a};
        }
        agent['id'] ??= a['agent_id'];
        _createdConversationId = asInt(a['conversation_id'] ??
            (a['agent'] is Map ? (a['agent'] as Map)['conversation_id'] : null) ??
            (a['conversation'] is Map
                ? (a['conversation'] as Map)['id']
                : null) ??
            agent['conversation_id']);
      }
      _createdAgent = agent;
      if (type == 'bridge' && msg.isNotEmpty) {
        setState(() {
          connectMessage = msg;
          createdName = displayName;
        });
        return;
      }
      if (type == 'api' && agent['id'] != null) {
        await _autoTest(agent, displayName);
        return;
      }
      snack(context, '${t('اتضاف')} $displayName');
      await _openCreatedChat();
    } catch (e) {
      if (mounted) {
        setState(() => error = e is ApiException &&
                e.status != null &&
                isGatewayStatus(e.status!)
            ? '${errText(e)}\n${t('لو النفق وقع وقت الإنشاء، دوس إضافة تاني بنفس البيانات — هنستخدم نفس مفتاح منع التكرار فمش هيتعمل مرتين')}'
            : errText(e));
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          _createStatus = '';
        });
      }
    }
  }

  /// اختبار تلقائي بعد إنشاء AI بمفتاح API، ونتيجته بتتعرض بوضوح
  /// من غير ما نمس الإنشاء اللي نجح.
  Future<void> _autoTest(
      Map<dynamic, dynamic> agent, String displayName) async {
    setState(() => _createStatus = t('اتضاف بنجاح، وبيختبر الاتصال دلوقتي…'));
    String label;
    Color color;
    String detail = '';
    String lastTest = formatLastTest(agent['last_test_at']);
    try {
      final data = await api.post('/api/agents/${agent['id']}/test', {});
      final result = describeTestResult(data, agent);
      label = result.$1;
      color = result.$2;
      detail = result.$3;
      if (data is Map) {
        lastTest = formatLastTest(data['last_test_at'] ??
            (data['agent'] is Map
                ? (data['agent'] as Map)['last_test_at']
                : null) ??
            agent['last_test_at']);
      }
    } catch (e) {
      // 502 هنا معناها النفق/البوابة، مش إن الـAI ما اتعملش
      label = errText(e);
      color = const Color(0xFFC75146);
    }
    await widget.reload();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('نتيجة اختبار الاتصال')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            agentAvatar(agent, radius: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(displayName,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 14),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(t('الإنشاء نجح ومش هيتكرر، ودي نتيجة الاختبار:')),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: color.withValues(alpha: 0.45)),
            ),
            child: Text(label,
                style: TextStyle(color: color, fontWeight: FontWeight.bold)),
          ),
          if (detail.isNotEmpty) ...[
            const SizedBox(height: 10),
            Align(
                alignment: AlignmentDirectional.centerStart,
                child: SelectableText(detail,
                    style: const TextStyle(fontSize: 13))),
          ],
          if (lastTest.isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text('${t('آخر اختبار')}: $lastTest',
                    style: const TextStyle(fontSize: 12))),
          ],
        ]),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(c), child: Text(t('تمام، كمّل'))),
        ],
      ),
    );
    await _openCreatedChat();
  }

  /// بعد إنشاء الـAI نفتح شاته الخاص على طول (conversation_id من الرد)
  Future<void> _openCreatedChat() async {
    if (!mounted) return;
    if (_createdConversationId == 0) {
      Navigator.pop(context, true);
      return;
    }
    Map<String, dynamic> conversation = {
      'id': _createdConversationId,
      'title': createdName.isNotEmpty
          ? createdName
          : '${_createdAgent['name'] ?? t('محادثة')}',
      'agent_ids': [if (_createdAgent['id'] != null) _createdAgent['id']],
    };
    List<dynamic> agents = [_createdAgent];
    try {
      final me = await api.get('/api/me');
      if (me is Map) {
        if (me['agents'] is List && (me['agents'] as List).isNotEmpty) {
          agents = me['agents'] as List;
        }
        for (final cv in (me['conversations'] as List? ?? [])) {
          if (cv is Map && asInt(cv['id']) == _createdConversationId) {
            conversation = Map<String, dynamic>.from(cv);
            break;
          }
        }
      }
    } catch (_) {}
    if (!mounted) return;
    await Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => ChatPage(
          conversation: conversation,
          agents: agents,
          events: widget.events ?? const Stream<Map<String, dynamic>>.empty(),
        ),
      ),
    );
  }

  Widget _card(AiService s) => Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => _pick(s),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                serviceAvatar(s, radius: 26),
                const SizedBox(height: 10),
                Text(s.displayName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 4),
                Text(s.modeLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12,
                        color: s.color,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      );

  Widget _grid(List<AiService> items) => LayoutBuilder(
        builder: (context, box) {
          final cols = box.maxWidth > 720 ? 4 : (box.maxWidth > 460 ? 3 : 2);
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.02,
            ),
            itemCount: items.length,
            itemBuilder: (_, i) => _card(items[i]),
          );
        },
      );

  Widget _picker() {
    final q = search.text.trim().toLowerCase();
    final results = q.isEmpty
        ? <AiService>[]
        : aiCatalog.where((s) {
            final hay =
                '${s.name} ${s.displayName} ${s.id} ${s.aliases} ${categoryLabel(s.category)}'
                    .toLowerCase();
            return hay.contains(q);
          }).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(t('اختار الـAI اللي عايز تضيفه'),
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(t('هنربطه بخطوة واحدة بس'),
            style: const TextStyle(color: Color(0xFF9A8A7A))),
        const SizedBox(height: 16),
        TextField(
          controller: search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: t('ابحث عن AI… مثال: DeepSeek'),
            prefixIcon: const Icon(Icons.search),
            suffixIcon: q.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => search.clear())),
          ),
        ),
        const SizedBox(height: 20),
        if (q.isNotEmpty) ...[
          if (results.isEmpty) ...[
            const SizedBox(height: 24),
            const Center(child: AiTeamLogo(size: 72)),
            const SizedBox(height: 16),
            Center(
                child: Text(t('مفيش AI بالاسم ده'),
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold))),
            const SizedBox(height: 6),
            Center(child: Text(t('جرّب اسم تاني، أو استخدم API مخصص'))),
            const SizedBox(height: 18),
            Center(
              child: FilledButton.icon(
                onPressed: () => _pick(serviceById('custom_api')!),
                icon: const Icon(Icons.key),
                label: Text(t('استخدم API مخصص')),
              ),
            ),
          ] else
            _grid(results),
        ] else
          for (final cat in _categoryOrder) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10, top: 6),
              child: Text(categoryLabel(cat),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            _grid(aiCatalog.where((s) => s.category == cat).toList()),
            const SizedBox(height: 18),
          ],
      ],
    );
  }

  Widget _connectDone() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 12),
          const Center(child: AiTeamLogo(size: 84)),
          const SizedBox(height: 16),
          Center(
            child: Text('${t('اتضاف')} $createdName',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 8),
          Center(
              child: Text(t('انسخ الرسالة دي وابعتها للـAI في الشات بتاعه'),
                  textAlign: TextAlign.center)),
          const SizedBox(height: 20),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText(connectMessage!,
                  style: const TextStyle(fontSize: 14, height: 1.5)),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => copyText(context, connectMessage!),
            icon: const Icon(Icons.copy),
            label: Text(t('نسخ رسالة الربط')),
          ),
          const SizedBox(height: 10),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => shareText(context, connectMessage!),
            icon: const Icon(Icons.share_outlined),
            label: Text(t('مشاركة')),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _openCreatedChat,
            icon: const Icon(Icons.chat_bubble_outline),
            label: Text(t(_createdConversationId != 0 ? 'افتح الشات' : 'خلصت')),
          ),
        ],
      );

  Widget _step(AiService s) {
    final isDemo = s.mode == 'demo';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(children: [
              serviceAvatar(s, radius: 30),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.displayName,
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text(
                      isDemo
                          ? t('تجريبي للتجربة من غير أي ربط.')
                          : s.mode == 'both'
                              ? t('اختار الطريقة الأسهل ليك.')
                              : _useApi
                                  ? t('هيرد عليك مباشرة بمفتاح API بتاعك.')
                                  : t('هنعمل الـAI ونجهزلك رسالة واحدة. انسخها وابعتها له في الشات بتاعه، وهو هيتصل بالفريق لوحده.'),
                      style: const TextStyle(color: Color(0xFF9A8A7A)),
                    ),
                  ],
                ),
              ),
            ]),
          ),
        ),
        if (s.id == 'chatgpt') ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: kTeal.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(children: [
              const Icon(Icons.info_outline, color: kTeal),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(t(
                      'الربط بحساب ChatGPT بيكون عن طريق Codex. لو عايز تربط حسابك ارجع واختار Codex، وهنا الربط بمفتاح API.'))),
            ]),
          ),
        ],
        const SizedBox(height: 20),
        if (s.mode == 'both') ...[
          Text(t('ازاي تحب تربطه؟'),
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(
                  value: 'bridge',
                  icon: const Icon(Icons.link),
                  label: Text(t('برسالة ربط'))),
              ButtonSegment(
                  value: 'api',
                  icon: const Icon(Icons.key),
                  label: Text(t('بمفتاح API'))),
            ],
            selected: {method},
            onSelectionChanged: (v) => setState(() => method = v.first),
          ),
          const SizedBox(height: 8),
          Text(
            method == 'api'
                ? t('رد فوري من النموذج مباشرة')
                : t('ابعت رسالة واحدة لحسابك وهو يتصل'),
            style: const TextStyle(color: Color(0xFF9A8A7A)),
          ),
          const SizedBox(height: 20),
        ],
        if (_useApi) ...[
          TextField(
            controller: apiKey,
            obscureText: true,
            onChanged: (_) => _idempotencyKey = null,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: t('مفتاح API'),
              hintText: t('حط مفتاح API بتاعك هنا'),
              helperText: t('المفتاح بيتحفظ مشفر في الخزنة تلقائيًا'),
              prefixIcon: const Icon(Icons.key),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: model,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => setState(() => _idempotencyKey = null),
            decoration: InputDecoration(
              labelText: t('النموذج'),
              prefixIcon: const Icon(Icons.psychology_outlined),
              helperText: defaultModelFor(s).isNotEmpty
                  ? '${t('النموذج الافتراضي الصحيح')}: ${defaultModelFor(s)} — ${t('سيبه زي ما هو إلا لو متأكد من اسم نموذج تاني عند المزود')}'
                  : t('الخدمة دي ملهاش نموذج افتراضي، لازم تكتب اسم النموذج من حسابك عند المزود'),
              helperMaxLines: 3,
            ),
          ),
          if (modelWarning(s, model.text) != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFB7791F).withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: const Color(0xFFB7791F).withValues(alpha: 0.45)),
              ),
              child: Row(children: [
                const Icon(Icons.warning_amber, color: Color(0xFFB7791F)),
                const SizedBox(width: 10),
                Expanded(child: Text(modelWarning(s, model.text)!)),
              ]),
            ),
          ],
          const SizedBox(height: 14),
        ],
        TextField(
          controller: name,
          onChanged: (_) => _idempotencyKey = null,
          decoration: InputDecoration(
            labelText: t('الاسم (اختياري)'),
            helperText: t('سيبه فاضي وهنسميه باسم الخدمة'),
            prefixIcon: const Icon(Icons.badge_outlined),
          ),
        ),
        const SizedBox(height: 8),
        ExpansionTile(
          title: Text(t('متقدم'),
              style: const TextStyle(fontWeight: FontWeight.w600)),
          children: [
            TextField(
              controller: role,
              decoration:
                  InputDecoration(labelText: t('الدور (قائد، منفذ، مراجع…)')),
            ),
            const SizedBox(height: 12),
            if (_useApi) ...[
              TextField(
                controller: baseUrl,
                keyboardType: TextInputType.url,
                onChanged: (_) => _idempotencyKey = null,
                decoration: InputDecoration(
                    labelText: t('عنوان API الأساسي (اختياري)')),
              ),
              const SizedBox(height: 12),
              if (secrets.isNotEmpty) ...[
                DropdownButtonFormField<int?>(
                  initialValue: secretId,
                  decoration: InputDecoration(
                      labelText: t('أو اختر مفتاح محفوظ في الخزنة')),
                  items: [
                    DropdownMenuItem(
                        value: null, child: Text(t('من غير مفتاح'))),
                    for (final sec in secrets)
                      if (sec is Map)
                        DropdownMenuItem(
                            value: asInt(sec['id']),
                            child: Text('${sec['name'] ?? ''}')),
                  ],
                  onChanged: (v) => setState(() => secretId = v),
                ),
                const SizedBox(height: 12),
              ],
            ],
            if (!_useApi && !isDemo) ...[
              TextField(
                controller: wakeUrl,
                keyboardType: TextInputType.url,
                decoration:
                    InputDecoration(labelText: t('رابط الإيقاظ (اختياري)')),
              ),
              const SizedBox(height: 12),
            ],
            DropdownButtonFormField<String>(
              initialValue: visibility,
              decoration: InputDecoration(labelText: t('مين يشوفه؟')),
              items: [
                for (final v in ['private', 'shared'])
                  DropdownMenuItem(value: v, child: Text(visibilityAr(v))),
              ],
              onChanged: (v) => setState(() => visibility = v ?? 'private'),
            ),
          ],
        ),
        if (error != null) ...[
          const SizedBox(height: 10),
          Text(error!, style: const TextStyle(color: Color(0xFFC75146))),
        ],
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: busy ? null : _create,
          icon: busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(_useApi || isDemo ? Icons.add : Icons.link),
          label: Text(_createStatus.isNotEmpty
              ? _createStatus
              : _useApi || isDemo
                  ? t('إضافة الـAI')
                  : t('إنشاء وتجهيز رسالة الربط')),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          leading: selected != null && connectMessage == null
              ? IconButton(
                  tooltip: t('رجوع'),
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => setState(() {
                    selected = null;
                    error = null;
                  }),
                )
              : null,
          title: Text(t('إضافة AI')),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: connectMessage != null
                ? _connectDone()
                : selected == null
                    ? _picker()
                    : _step(selected!),
          ),
        ),
      );
}

class AgentsPage extends StatelessWidget {
  final List<dynamic> agents;
  final Future<void> Function() reload;
  final Stream<Map<String, dynamic>>? events;
  const AgentsPage(
      {super.key, required this.agents, required this.reload, this.events});

  Future<void> _add(BuildContext context) async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => AddAiPage(reload: reload, events: events)));
    await reload();
  }

  void _memory(BuildContext context, Map<dynamic, dynamic> a) {
    Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => AgentMemoryPage(agent: a)));
  }

  Future<void> _test(BuildContext context, Map<String, dynamic> a) async {
    try {
      final data = await api.post('/api/agents/${a['id']}/test', {});
      final (label, _, detail) = describeTestResult(data, a);
      if (context.mounted) {
        snack(context, detail.isEmpty ? label : '$label — $detail');
      }
      await reload();
    } catch (e) {
      if (context.mounted) snack(context, errText(e));
    }
  }

  Future<void> _edit(BuildContext context, Map<String, dynamic> a) async {
    final svc = serviceById(a['service']?.toString());
    final name = TextEditingController(text: '${a['name'] ?? ''}');
    final role = TextEditingController(text: '${a['role'] ?? ''}');
    final model =
        TextEditingController(text: '${a['model'] ?? defaultModelFor(svc)}');
    final baseUrl = TextEditingController(text: '${a['base_url'] ?? ''}');
    final wakeUrl = TextEditingController(text: '${a['wake_url'] ?? ''}');
    final apiKey = TextEditingController();
    String visibility =
        a['visibility'] == 'shared' ? 'shared' : 'private';
    bool enabled = truthy(a['enabled']) || a['enabled'] == null;
    final isApi = a['type'] == 'api';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Row(children: [
            agentAvatar(a, radius: 18),
            const SizedBox(width: 10),
            Expanded(child: Text('${t('تعديل الـAI')} — ${a['name']}')),
          ]),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: name,
                    decoration: InputDecoration(labelText: t('اسم الـAI'))),
                const SizedBox(height: 12),
                TextField(
                    controller: role,
                    decoration: InputDecoration(
                        labelText: t('الدور (قائد، منفذ، مراجع…)'))),
                if (isApi) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: model,
                    autocorrect: false,
                    onChanged: (_) => setS(() {}),
                    decoration: InputDecoration(
                      labelText: t('النموذج'),
                      helperText: defaultModelFor(svc).isEmpty
                          ? null
                          : '${t('النموذج الافتراضي الصحيح')}: ${defaultModelFor(svc)}',
                      helperMaxLines: 2,
                    ),
                  ),
                  if (modelWarning(svc, model.text) != null) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      const Icon(Icons.warning_amber,
                          color: Color(0xFFB7791F), size: 20),
                      const SizedBox(width: 8),
                      Expanded(child: Text(modelWarning(svc, model.text)!)),
                    ]),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                      controller: baseUrl,
                      keyboardType: TextInputType.url,
                      decoration: InputDecoration(
                          labelText: t('عنوان API الأساسي (اختياري)'))),
                  const SizedBox(height: 12),
                  TextField(
                      controller: apiKey,
                      obscureText: true,
                      autocorrect: false,
                      decoration: InputDecoration(
                          labelText: t(
                              'مفتاح API جديد (اختياري، سيبه فاضي لو مش هتغيره)'))),
                ],
                if (a['type'] == 'bridge') ...[
                  const SizedBox(height: 12),
                  TextField(
                      controller: wakeUrl,
                      keyboardType: TextInputType.url,
                      decoration: InputDecoration(
                          labelText: t('رابط الإيقاظ (اختياري)'))),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: visibility,
                  decoration: InputDecoration(labelText: t('مين يشوفه؟')),
                  items: [
                    for (final v in ['private', 'shared'])
                      DropdownMenuItem(value: v, child: Text(visibilityAr(v))),
                  ],
                  onChanged: (v) => setS(() => visibility = v ?? 'private'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t('مفعّل')),
                  value: enabled,
                  onChanged: (v) => setS(() => enabled = v),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(t('إلغاء'))),
            FilledButton(
                onPressed: () => Navigator.pop(c, true), child: Text(t('حفظ'))),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    if (isApi) {
      final mErr = modelError(svc, model.text);
      if (mErr != null) {
        snack(context, mErr);
        return;
      }
    }
    try {
      await api.patch('/api/agents/${a['id']}', {
        'name': name.text.trim(),
        'role': role.text.trim(),
        'visibility': visibility,
        'enabled': enabled ? 1 : 0,
        if (isApi)
          'model': model.text.trim().isEmpty
              ? defaultModelFor(svc)
              : model.text.trim(),
        if (isApi) 'base_url': baseUrl.text.trim(),
        if (isApi && apiKey.text.trim().isNotEmpty)
          'api_key': apiKey.text.trim(),
        if (a['type'] == 'bridge') 'wake_url': wakeUrl.text.trim(),
      });
      await reload();
      if (context.mounted) snack(context, t('اتحفظ'));
    } catch (e) {
      if (context.mounted) snack(context, errText(e));
    }
  }

  Future<void> _share(BuildContext context, Map<String, dynamic> a) async {
    final email = TextEditingController();
    String permission = 'chat';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text('${t('مشاركة')} ${a['name']}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: email,
                decoration: InputDecoration(labelText: t('إيميل الشخص'))),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: permission,
              decoration: InputDecoration(labelText: t('الصلاحية')),
              items: [
                DropdownMenuItem(value: 'view', child: Text(t('يشوف بس'))),
                DropdownMenuItem(value: 'chat', child: Text(t('يشوف ويكلم'))),
                DropdownMenuItem(
                    value: 'task', child: Text(t('يشوف ويكلم ويكلّف بمهام'))),
              ],
              onChanged: (v) => setS(() => permission = v ?? 'chat'),
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(t('إلغاء'))),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(t('مشاركة'))),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await api.post('/api/agents/${a['id']}/share',
          {'email': email.text.trim(), 'permission': permission});
      await reload();
      if (context.mounted) snack(context, t('تمت المشاركة'));
    } catch (e) {
      if (context.mounted) snack(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: agents.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const SizedBox(height: 16),
                  const Center(child: AiTeamLogo(size: 88)),
                  const SizedBox(height: 16),
                  Center(
                    child: Text(t('مفيش AI لسه، ضيف أول واحد'),
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 20),
                  const OnboardingSteps(),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => _add(context),
                    icon: const Icon(Icons.add),
                    label: Text(t('إضافة AI')),
                  ),
                ],
              )
            : RefreshIndicator(
                onRefresh: reload,
                child: ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 88),
                  itemCount: agents.length,
                  itemBuilder: (_, i) {
                    final a = agents[i] as Map<dynamic, dynamic>;
                    final mine = a['permission'] == 'owner';
                    final svc = serviceById(a['service']?.toString());
                    final (statusLabel, statusClr) = agentStatus(a);
                    final name = '${a['name'] ?? ''}';
                    final narrow = MediaQuery.of(context).size.width < 600;
                    return Card(
                      margin: EdgeInsets.symmetric(
                          horizontal: narrow ? 10 : 16, vertical: 5),
                      child: ListTile(
                        onTap: () => _memory(context, a),
                        contentPadding: EdgeInsets.symmetric(
                            horizontal: narrow ? 12 : 16,
                            vertical: narrow ? 6 : 8),
                        leading: agentAvatar(a, radius: narrow ? 22 : 24),
                        title: Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          narrow
                              ? [
                                  if ('${a['role'] ?? ''}'.isNotEmpty)
                                    '${a['role']}',
                                  if ('${a['model'] ?? ''}'.isNotEmpty)
                                    '${a['model']}'
                                  else if (svc != null)
                                    svc.displayName,
                                ].join(' • ')
                              : [
                                  if ('${a['role'] ?? ''}'.isNotEmpty)
                                    '${a['role']}',
                                  if (svc != null) svc.displayName,
                                  if ('${a['model'] ?? ''}'.isNotEmpty)
                                    '${a['model']}',
                                  visibilityAr(a['visibility']?.toString()),
                                  if (formatLastTest(a['last_test_at'])
                                      .isNotEmpty)
                                    '${t('آخر اختبار')}: ${formatLastTest(a['last_test_at'])}',
                                ].join(' • '),
                          maxLines: narrow ? 1 : 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing:
                            Row(mainAxisSize: MainAxisSize.min, children: [
                          if (!narrow)
                            IconButton(
                              tooltip: t('ذاكرة الـAI'),
                              icon: const Icon(Icons.psychology_outlined),
                              onPressed: () => _memory(context, a),
                            ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusClr.withValues(alpha: 0.13),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                    color: statusClr, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 6),
                              Text(statusLabel,
                                  style: TextStyle(
                                      color: statusClr,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold)),
                            ]),
                          ),
                          if (mine)
                            PopupMenuButton<String>(
                              onSelected: (v) async {
                                if (v == 'edit') {
                                  _edit(context, a.cast<String, dynamic>());
                                }
                                if (v == 'share') {
                                  _share(context, a.cast<String, dynamic>());
                                }
                                if (v == 'memory') _memory(context, a);
                                if (v == 'test') {
                                  _test(context, a.cast<String, dynamic>());
                                }
                                if (v == 'delete') {
                                  if (!await confirmDelete(context, name)) {
                                    return;
                                  }
                                  try {
                                    await api.delete('/api/agents/${a['id']}');
                                    await reload();
                                    if (context.mounted) {
                                      snack(context, t('اتحذف'));
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      snack(context, errText(e));
                                    }
                                  }
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                    value: 'edit', child: Text(t('تعديل'))),
                                PopupMenuItem(
                                    value: 'test',
                                    child: Text(t('اختبار الاتصال'))),
                                PopupMenuItem(
                                    value: 'share',
                                    child: Text(t('مشاركة مع شخص'))),
                                PopupMenuItem(
                                    value: 'memory',
                                    child: Text(t('ذاكرة الـAI'))),
                                PopupMenuItem(
                                    value: 'delete', child: Text(t('حذف'))),
                              ],
                            ),
                        ]),
                      ),
                    );
                  },
                ),
              ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _add(context),
          icon: const Icon(Icons.add),
          label: Text(t('إضافة AI')),
        ),
      );
}

// ---------- ذاكرة كل AI ----------
class AgentMemoryPage extends StatefulWidget {
  final Map<dynamic, dynamic> agent;
  const AgentMemoryPage({super.key, required this.agent});
  @override
  State<AgentMemoryPage> createState() => _AgentMemoryPageState();
}

class _AgentMemoryPageState extends State<AgentMemoryPage> {
  List<dynamic> items = [];
  bool loading = true;
  final input = TextEditingController();

  int get agentId => asInt(widget.agent['id']);

  void _langChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    langNotifier.addListener(_langChanged);
    load();
  }

  @override
  void dispose() {
    langNotifier.removeListener(_langChanged);
    input.dispose();
    super.dispose();
  }

  String _textOf(Map<dynamic, dynamic> m) =>
      firstText(m, ['text', 'content', 'value', 'memory', 'body']);

  Future<void> load() async {
    try {
      final data = await api.get('/api/agents/$agentId/memory');
      if (mounted) {
        setState(() {
          items = asList(data, ['memory', 'memories']);
          loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => loading = false);
        snack(context, errText(e));
      }
    }
  }

  Future<void> _add() async {
    final v = input.text.trim();
    if (v.isEmpty) return;
    try {
      await api.post('/api/agents/$agentId/memory', {'text': v, 'content': v});
      input.clear();
      await load();
      if (mounted) snack(context, t('اتضافت للذاكرة'));
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  Future<void> _edit(Map<dynamic, dynamic> item) async {
    final ctrl = TextEditingController(text: _textOf(item));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('تعديل الذاكرة')),
        content: TextField(controller: ctrl, maxLines: 4, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(t('إلغاء'))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(t('حفظ'))),
        ],
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty || !mounted) return;
    try {
      await api.patch('/api/agents/$agentId/memory/${item['id']}',
          {'text': ctrl.text.trim(), 'content': ctrl.text.trim()});
      await load();
      if (mounted) snack(context, t('اتحفظ'));
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  Future<void> _delete(Map<dynamic, dynamic> item) async {
    if (!await confirmDelete(context, _textOf(item))) return;
    try {
      await api.delete('/api/agents/$agentId/memory/${item['id']}');
      await load();
      if (mounted) snack(context, t('اتحذف'));
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Row(children: [
            agentAvatar(widget.agent, radius: 17),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                  '${t('ذاكرة الـAI')} — ${widget.agent['name'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
          ]),
        ),
        body: Column(children: [
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                              t('مفيش ذاكرة لسه، ضيف أول معلومة يفتكرها الـAI ده'),
                              textAlign: TextAlign.center),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: load,
                        child: ListView.builder(
                          padding: const EdgeInsets.only(top: 8, bottom: 16),
                          itemCount: items.length,
                          itemBuilder: (_, i) {
                            final item = items[i];
                            if (item is! Map) return const SizedBox.shrink();
                            final created =
                                firstText(item, ['created_at', 'updated_at']);
                            return Card(
                              child: ListTile(
                                leading: const Icon(Icons.psychology_outlined,
                                    color: kTeal),
                                title: Text(_textOf(item)),
                                subtitle: created.isEmpty
                                    ? null
                                    : Text(created.length > 16
                                        ? created
                                            .substring(0, 16)
                                            .replaceAll('T', ' ')
                                        : created),
                                trailing: editDeleteMenu(
                                  onEdit: () => _edit(item),
                                  onDelete: () => _delete(item),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: TextField(
                    controller: input,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText: t('معلومة جديدة يفتكرها…'),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(26)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _add,
                  icon: const Icon(Icons.add),
                  label: Text(t('إضافة للذاكرة')),
                ),
              ]),
            ),
          ),
        ]),
      );
}

// ---------- الخزنة ----------
class VaultPage extends StatefulWidget {
  final List<dynamic> agents;
  const VaultPage({super.key, required this.agents});
  @override
  State<VaultPage> createState() => _VaultPageState();
}

class _VaultPageState extends State<VaultPage> {
  List<dynamic> secrets = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final data = await api.get('/api/vault');
      if (mounted) setState(() => secrets = asList(data, ['secrets']));
    } catch (_) {}
  }

  String _kindLabel(String kind) => switch (kind) {
        'api_key' => t('مفتاح API'),
        'token' => t('توكن'),
        _ => t('باسورد'),
      };

  Widget _kindDropdown(String kind, void Function(String) onChanged) =>
      DropdownButtonFormField<String>(
        initialValue: kind,
        decoration: InputDecoration(labelText: t('النوع')),
        items: [
          DropdownMenuItem(value: 'password', child: Text(t('باسورد'))),
          DropdownMenuItem(value: 'api_key', child: Text(t('مفتاح API'))),
          DropdownMenuItem(value: 'token', child: Text(t('توكن'))),
        ],
        onChanged: (v) => onChanged(v ?? 'password'),
      );

  Future<void> _add() async {
    final name = TextEditingController();
    final username = TextEditingController();
    final value = TextEditingController();
    String kind = 'password';
    final selected = <int>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text(t('سر جديد في الخزنة')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: name,
                  decoration: InputDecoration(
                      labelText: t('اسم السر (مفتاح OpenAI، باسورد الموقع…)'))),
              const SizedBox(height: 12),
              _kindDropdown(kind, (v) => setS(() => kind = v)),
              const SizedBox(height: 12),
              // باسورد = يوزرنيم + باسورد، ومفتاح API = خانة واحدة بس
              if (kind == 'password') ...[
                TextField(
                    controller: username,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                        labelText: t('اسم المستخدم'),
                        prefixIcon: const Icon(Icons.person_outline))),
                const SizedBox(height: 12),
              ],
              TextField(
                  controller: value,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                      labelText: kind == 'password'
                          ? t('الباسورد')
                          : _kindLabel(kind),
                      helperText: t('القيمة (هتتخفى بعد الحفظ)'),
                      prefixIcon: const Icon(Icons.key))),
              const SizedBox(height: 12),
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(t('مين من الـAI يقدر يستخدمه؟'))),
              for (final a in widget.agents)
                CheckboxListTile(
                  dense: true,
                  secondary: agentAvatar(a as Map, radius: 15),
                  title: Text('${a['name']}'),
                  value: selected.contains(a['id']),
                  onChanged: (v) => setS(() => v == true
                      ? selected.add(a['id'])
                      : selected.remove(a['id'])),
                ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(t('إلغاء'))),
            FilledButton(
                onPressed: () {
                  if (name.text.trim().isEmpty) {
                    snack(c, t('اكتب اسم السر'));
                    return;
                  }
                  if (kind == 'password' &&
                      (username.text.trim().isEmpty || value.text.isEmpty)) {
                    snack(c, t('اكتب اسم المستخدم والباسورد'));
                    return;
                  }
                  if (kind != 'password' && value.text.isEmpty) {
                    snack(c, t('اكتب اسم السر وقيمته'));
                    return;
                  }
                  Navigator.pop(c, true);
                },
                child: Text(t('حفظ مشفر'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await api.post('/api/vault', {
        'name': name.text.trim(),
        'value': value.text,
        'kind': kind,
        'username': kind == 'password' ? username.text.trim() : '',
        'agent_ids': selected.toList(),
      });
      load();
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  Future<void> _edit(Map<dynamic, dynamic> secret) async {
    final name = TextEditingController(text: '${secret['name'] ?? ''}');
    final username =
        TextEditingController(text: '${secret['username'] ?? ''}');
    final value = TextEditingController();
    String kind = '${secret['kind'] ?? 'password'}';
    if (!const {'password', 'api_key', 'token'}.contains(kind)) {
      kind = 'password';
    }
    final selected = <int>{
      for (final id in (secret['agent_ids'] as List? ?? [])) asInt(id)
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text(t('تعديل السر')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: name,
                  decoration: InputDecoration(
                      labelText: t('اسم السر (مفتاح OpenAI، باسورد الموقع…)'))),
              const SizedBox(height: 12),
              _kindDropdown(kind, (v) => setS(() => kind = v)),
              const SizedBox(height: 12),
              if (kind == 'password') ...[
                TextField(
                    controller: username,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                        labelText: t('اسم المستخدم'),
                        prefixIcon: const Icon(Icons.person_outline))),
                const SizedBox(height: 12),
              ],
              TextField(
                  controller: value,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                      labelText: t('القيمة الجديدة (سيبها فاضية لو مش هتغيرها)'),
                      prefixIcon: const Icon(Icons.key))),
              const SizedBox(height: 12),
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(t('مين من الـAI يقدر يستخدمه؟'))),
              for (final a in widget.agents)
                CheckboxListTile(
                  dense: true,
                  secondary: agentAvatar(a as Map, radius: 15),
                  title: Text('${a['name']}'),
                  value: selected.contains(a['id']),
                  onChanged: (v) => setS(() => v == true
                      ? selected.add(a['id'])
                      : selected.remove(a['id'])),
                ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(t('إلغاء'))),
            FilledButton(
                onPressed: () {
                  if (name.text.trim().isEmpty) {
                    snack(c, t('اكتب اسم السر'));
                    return;
                  }
                  if (kind == 'password' && username.text.trim().isEmpty) {
                    snack(c, t('اكتب اسم المستخدم والباسورد'));
                    return;
                  }
                  Navigator.pop(c, true);
                },
                child: Text(t('حفظ'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await api.patch('/api/vault/${secret['id']}', {
        'name': name.text.trim(),
        'kind': kind,
        'username': kind == 'password' ? username.text.trim() : '',
        if (value.text.isNotEmpty) 'value': value.text,
        'agent_ids': selected.toList(),
      });
      load();
      if (mounted) snack(context, t('اتحفظ'));
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  Future<void> _log(Map<String, dynamic> s) async {
    try {
      final data = await api.get('/api/vault/${s['id']}/log');
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('${t('سجل استخدام')} ${s['name']}'),
          content: SizedBox(
            width: 400,
            child: (data as List).isEmpty
                ? Text(t('لسه ما استخدمش'))
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final l in data)
                        ListTile(
                          dense: true,
                          title:
                              Text('${l['agent_name'] ?? ''} — ${l['action']}'),
                          subtitle: Text(l['created_at'] ?? ''),
                        ),
                    ],
                  ),
          ),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(c), child: Text(t('تمام'))),
          ],
        ),
      );
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: secrets.isEmpty
            ? Center(child: Text(t('الخزنة فاضية، ضيف باسورد أو مفتاح API')))
            : RefreshIndicator(
                onRefresh: load,
                child: ListView.builder(
                  itemCount: secrets.length,
                  itemBuilder: (_, i) {
                    final s = secrets[i];
                    final names = widget.agents
                        .where((a) =>
                            (s['agent_ids'] as List? ?? []).contains(a['id']))
                        .map((a) => a['name'])
                        .join(langNotifier.value == 'ar' ? t('، ') : ', ');
                    return Card(
                        child: ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.key)),
                      title: Text(s['name']),
                      subtitle: Text([
                        _kindLabel('${s['kind'] ?? 'password'}'),
                        if ('${s['username'] ?? ''}'.isNotEmpty)
                          '${s['username']}',
                        '${t('القيمة مخفية • بيستخدمه:')} ${names.isEmpty ? t('ولا حد') : names}',
                      ].join(' • ')),
                      trailing: editDeleteMenu(
                        onEdit: () => _edit(s),
                        onDelete: () async {
                          if (!await confirmDelete(
                              context, '${s['name'] ?? ''}')) {
                            return;
                          }
                          try {
                            await api.delete('/api/vault/${s['id']}');
                            load();
                            if (context.mounted) snack(context, t('اتحذف'));
                          } catch (e) {
                            if (context.mounted) snack(context, errText(e));
                          }
                        },
                        extra: [
                          PopupMenuItem(
                              value: 'log', child: Text(t('سجل الاستخدام'))),
                        ],
                        onExtra: (v) {
                          if (v == 'log') _log(s);
                        },
                      ),
                    ));
                  },
                ),
              ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _add,
          icon: const Icon(Icons.add),
          label: Text(t('سر')),
        ),
      );
}

// ---------- الجدولة ----------
class SchedulesPage extends StatefulWidget {
  final List<dynamic> conversations;
  final List<dynamic> agents;
  final Stream<Map<String, dynamic>>? events;
  const SchedulesPage(
      {super.key,
      required this.conversations,
      this.agents = const [],
      this.events});
  @override
  State<SchedulesPage> createState() => _SchedulesPageState();
}

class _SchedulesPageState extends State<SchedulesPage> {
  List<dynamic> schedules = [];
  String _filter = 'all'; // all | active | done
  StreamSubscription? _sub;
  Timer? _reloadTimer;

  @override
  void initState() {
    super.initState();
    load();
    // جداول الـAI/الفريق بتتحدث لوحدها لما ييجي حدث من السيرفر
    _sub = widget.events?.listen((e) {
      if (e['type'] == 'notification' ||
          e['type'] == 'message' ||
          e['type'] == 'schedule' ||
          e['type'] == 'conversation_updated') {
        _reloadTimer?.cancel();
        _reloadTimer = Timer(const Duration(milliseconds: 500), () {
          if (mounted) load();
        });
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _reloadTimer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final data = await api.get('/api/schedules');
      final items = asList(data, ['schedules'])
        ..sort((a, b) => '${a is Map ? a['run_at'] ?? '' : ''}'
            .compareTo('${b is Map ? b['run_at'] ?? '' : ''}'));
      if (mounted) setState(() => schedules = items);
    } catch (_) {}
  }

  Map<dynamic, dynamic>? _conversationOf(Map<dynamic, dynamic> sched) {
    final convId = asInt(sched['conv_id'] ?? sched['conversation_id']);
    for (final cv in widget.conversations) {
      if (cv is Map && asInt(cv['id']) == convId) return cv;
    }
    return null;
  }

  /// الـAI المرتبطين بالجدولة: صاحبها لو السيرفر بيبعت agent_id،
  /// وإلا AI المحادثة اللي هتتبعت لها الرسالة.
  List<dynamic> _agentsOf(Map<dynamic, dynamic> sched) {
    final agentId = sched['agent_id'] ?? sched['created_by_agent_id'];
    if (agentId != null) {
      for (final a in widget.agents) {
        if (a is Map && asInt(a['id']) == asInt(agentId)) return [a];
      }
    }
    final cv = _conversationOf(sched);
    if (cv == null) return const [];
    final ids = {for (final id in (cv['agent_ids'] as List? ?? [])) asInt(id)};
    return [
      for (final a in widget.agents)
        if (a is Map && ids.contains(asInt(a['id']))) a,
    ];
  }

  String _whenLabel(dynamic runAt) {
    final dt = DateTime.tryParse('${runAt ?? ''}')?.toLocal();
    if (dt == null) return '${runAt ?? ''}';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} '
        '${two(dt.hour)}:${two(dt.minute)}';
  }

  Future<void> _toggleEnabled(Map<dynamic, dynamic> sched, bool enabled) async {
    try {
      await api
          .patch('/api/schedules/${sched['id']}', {'enabled': enabled ? 1 : 0});
      await load();
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  Future<void> _add() async {
    if (widget.conversations.isEmpty) {
      snack(context, t('اعمل محادثة الأول'));
      return;
    }
    final title = TextEditingController();
    final text = TextEditingController();
    final repeat = TextEditingController();
    int convId = widget.conversations.first['id'];
    DateTime when = DateTime.now().add(const Duration(hours: 1));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text(t('مهمة مجدولة')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: title,
                  decoration: InputDecoration(labelText: t('عنوان المهمة'))),
              TextField(
                  controller: text,
                  maxLines: 3,
                  decoration: InputDecoration(
                      labelText: t('الرسالة اللي هتتبعت للفريق'))),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: convId,
                decoration: InputDecoration(labelText: t('المحادثة')),
                items: [
                  for (final cv in widget.conversations)
                    DropdownMenuItem(
                        value: cv['id'] as int, child: Text(cv['title'] ?? '')),
                ],
                onChanged: (v) => setS(() => convId = v ?? convId),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${t('الوقت')}: ${when.toLocal()}'),
                trailing: const Icon(Icons.calendar_month),
                onTap: () async {
                  final d = await showDatePicker(
                      context: c,
                      initialDate: when,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)));
                  if (d == null || !c.mounted) return;
                  final time = await showTimePicker(
                      context: c, initialTime: TimeOfDay.fromDateTime(when));
                  if (time == null) return;
                  setS(() => when =
                      DateTime(d.year, d.month, d.day, time.hour, time.minute));
                },
              ),
              TextField(
                  controller: repeat,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                      labelText: t('تكرار كل كام دقيقة؟ (فاضي = مرة واحدة)'))),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(t('إلغاء'))),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(t('جدولة'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await api.post('/api/schedules', {
        'title': title.text.trim().isEmpty ? t('مهمة') : title.text.trim(),
        'conversation_id': convId,
        'text': text.text.trim(),
        'run_at': when.toUtc().toIso8601String(),
        if (int.tryParse(repeat.text.trim()) != null)
          'repeat_minutes': int.parse(repeat.text.trim()),
      });
      load();
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  Future<void> _edit(Map<dynamic, dynamic> sched) async {
    final title = TextEditingController(text: '${sched['title'] ?? ''}');
    final text = TextEditingController(text: '${sched['text'] ?? ''}');
    final repeat =
        TextEditingController(text: sched['repeat_minutes']?.toString() ?? '');
    int convId = asInt(sched['conv_id'] ?? sched['conversation_id']);
    if (!widget.conversations.any((cv) => cv['id'] == convId) &&
        widget.conversations.isNotEmpty) {
      convId = widget.conversations.first['id'];
    }
    DateTime when = DateTime.tryParse('${sched['run_at'] ?? ''}')?.toLocal() ??
        DateTime.now().add(const Duration(hours: 1));
    bool enabled = sched['enabled'] == null || truthy(sched['enabled']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text(t('تعديل الجدولة')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: title,
                  decoration: InputDecoration(labelText: t('عنوان المهمة'))),
              TextField(
                  controller: text,
                  maxLines: 3,
                  decoration: InputDecoration(
                      labelText: t('الرسالة اللي هتتبعت للفريق'))),
              const SizedBox(height: 12),
              if (widget.conversations.isNotEmpty)
                DropdownButtonFormField<int>(
                  initialValue: convId,
                  decoration: InputDecoration(labelText: t('المحادثة')),
                  items: [
                    for (final cv in widget.conversations)
                      DropdownMenuItem(
                          value: cv['id'] as int,
                          child: Text(cv['title'] ?? '')),
                  ],
                  onChanged: (v) => setS(() => convId = v ?? convId),
                ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${t('الوقت')}: ${when.toLocal()}'),
                trailing: const Icon(Icons.calendar_month),
                onTap: () async {
                  final d = await showDatePicker(
                      context: c,
                      initialDate:
                          when.isBefore(DateTime.now()) ? DateTime.now() : when,
                      firstDate:
                          DateTime.now().subtract(const Duration(days: 1)),
                      lastDate: DateTime.now().add(const Duration(days: 365)));
                  if (d == null || !c.mounted) return;
                  final time = await showTimePicker(
                      context: c, initialTime: TimeOfDay.fromDateTime(when));
                  if (time == null) return;
                  setS(() => when =
                      DateTime(d.year, d.month, d.day, time.hour, time.minute));
                },
              ),
              TextField(
                  controller: repeat,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                      labelText: t('تكرار كل كام دقيقة؟ (فاضي = مرة واحدة)'))),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t('مفعّلة')),
                value: enabled,
                onChanged: (v) => setS(() => enabled = v),
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(t('إلغاء'))),
            FilledButton(
                onPressed: () => Navigator.pop(c, true), child: Text(t('حفظ'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await api.patch('/api/schedules/${sched['id']}', {
        'title': title.text.trim(),
        'conversation_id': convId,
        'conv_id': convId,
        'text': text.text.trim(),
        'run_at': when.toUtc().toIso8601String(),
        'repeat_minutes': int.tryParse(repeat.text.trim()),
        'enabled': enabled ? 1 : 0,
      });
      load();
      if (mounted) snack(context, t('اتحفظ'));
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final item in schedules)
        if (item is Map &&
            (_filter == 'all' ||
                (_filter == 'active' && truthy(item['enabled'])) ||
                (_filter == 'done' && !truthy(item['enabled']))))
          item,
    ];
    return Scaffold(
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Row(children: [
            Expanded(
              child: Text(t('جداول الـAI والفريق'),
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold)),
            ),
            for (final (value, label) in [
              ('all', t('الكل')),
              ('active', t('شغالة')),
              ('done', t('خلصت')),
            ])
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 6),
                child: ChoiceChip(
                  label: Text(label),
                  selected: _filter == value,
                  onSelected: (_) => setState(() => _filter = value),
                ),
              ),
          ]),
        ),
        Expanded(
          child: shown.isEmpty
              ? Center(child: Text(t('مفيش مهام مجدولة')))
              : RefreshIndicator(
                  onRefresh: load,
                  child: ListView.builder(
                    padding: const EdgeInsets.only(top: 6, bottom: 88),
                    itemCount: shown.length,
                    itemBuilder: (_, i) {
                      final sched = shown[i];
                      final cv = _conversationOf(sched);
                      final schedAgents = _agentsOf(sched);
                      final enabled = truthy(sched['enabled']);
                      return Card(
                        child: ListTile(
                          leading: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (cv != null)
                                groupAvatar(cv, schedAgents, radius: 20)
                              else
                                const CircleAvatar(child: Icon(Icons.schedule)),
                              if (schedAgents.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                miniMemberIcons(schedAgents, radius: 8),
                              ],
                            ],
                          ),
                          title: Text('${sched['title'] ?? ''}',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: enabled ? null : Colors.grey)),
                          subtitle: Text([
                            '${sched['text'] ?? ''}',
                            if (cv != null)
                              '${t('المحادثة')}: ${cv['title'] ?? ''}'
                                  '${schedAgents.isNotEmpty ? ' • ${schedAgents.map((a) => '${a['name'] ?? ''}').join(t('، '))}' : ''}',
                            '${t('الوقت')}: ${_whenLabel(sched['run_at'])}'
                                '${sched['repeat_minutes'] != null ? ' • ${t('كل')} ${sched['repeat_minutes']} ${t('دقيقة')}' : ''}'
                                ' • ${enabled ? t('شغالة') : t('خلصت')}',
                            if (sched['last_run'] != null)
                              '${t('آخر تشغيل')}: ${_whenLabel(sched['last_run'])}',
                          ].where((x) => x.trim().isNotEmpty).join('\n')),
                          isThreeLine: true,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Switch(
                                value: enabled,
                                onChanged: (v) => _toggleEnabled(sched, v),
                              ),
                              editDeleteMenu(
                                onEdit: () => _edit(sched),
                                onDelete: () async {
                                  if (!await confirmDelete(
                                      context, '${sched['title'] ?? ''}')) {
                                    return;
                                  }
                                  try {
                                    await api.delete(
                                        '/api/schedules/${sched['id']}');
                                    load();
                                    if (context.mounted) {
                                      snack(context, t('اتحذف'));
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      snack(context, errText(e));
                                    }
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(t('مهمة')),
      ),
    );
  }
}

// ---------- الموافقات ----------
class ApprovalsPage extends StatefulWidget {
  final Stream<Map<String, dynamic>>? events;
  const ApprovalsPage({super.key, this.events});
  @override
  State<ApprovalsPage> createState() => _ApprovalsPageState();
}

class _ApprovalsPageState extends State<ApprovalsPage> {
  List<dynamic> approvals = [];
  StreamSubscription? _sub;
  Timer? _reloadTimer;

  @override
  void initState() {
    super.initState();
    load();
    // طلب/قرار/حذف جديد وانت فاتح التاب: القائمة تتحدث لوحدها
    _sub = widget.events?.listen((e) {
      final type = '${e['type'] ?? ''}';
      if (type == 'approval' ||
          type == 'approval_decided' ||
          type == 'approval_deleted') {
        _reloadTimer?.cancel();
        _reloadTimer = Timer(const Duration(milliseconds: 400), () {
          if (mounted) load();
        });
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _reloadTimer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final data = await api.get('/api/approvals');
      final items = asList(data, ['approvals']);
      // العدّاد من القائمة نفسها كمان، عشان البادج يفضل مظبوط
      setApprovalsPending(
          items.where((a) => a is Map && a['status'] == 'pending').length);
      if (mounted) setState(() => approvals = items);
    } catch (_) {}
  }

  Future<void> decide(int id, String decision) async {
    try {
      final res =
          await api.post('/api/approvals/$id/decide', {'decision': decision});
      if (res is Map) setApprovalsPending(res['approvals_pending']);
      load();
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          Card(
            margin: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                const Icon(Icons.verified_outlined, color: kOrange),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(t(
                        'ليه الموافقات مفيدة؟ قبل أي خطوة مهمة أو حساسة — زي النشر أو الحذف أو الدفع أو تغيير حاجة في حساب — المساعد بيوقف ويطلب إذنك هنا الأول بدل ما ينفذ على طول. كده إنت اللي بتقرر: توافق فيكمل، أو ترفض فيقف. والرقم اللي بيظهر على تاب الموافقات هو عدد الطلبات المستنية قرارك.'))),
              ]),
            ),
          ),
          Expanded(
            child: approvals.isEmpty
                ? Center(child: Text(t('مفيش طلبات موافقة')))
                : RefreshIndicator(
                    onRefresh: load,
                    child: ListView.builder(
                      itemCount: approvals.length,
                  itemBuilder: (_, i) {
                    final a = approvals[i];
                    final pending = a['status'] == 'pending';
                    return Card(
                      margin: const EdgeInsets.all(8),
                      child: ListTile(
                        leading: Icon(
                            pending ? Icons.pending : Icons.check_circle,
                            color: pending ? Colors.orange : Colors.green),
                        title: Text(a['title'] ?? ''),
                        subtitle: Text(
                            '${a['detail'] ?? ''}\n${t('الحالة')}: ${a['status']}'),
                        isThreeLine: true,
                        trailing: pending
                            ? Row(mainAxisSize: MainAxisSize.min, children: [
                                FilledButton(
                                    onPressed: () =>
                                        decide(a['id'], 'approved'),
                                    child: Text(t('موافقة'))),
                                const SizedBox(width: 8),
                                OutlinedButton(
                                    onPressed: () =>
                                        decide(a['id'], 'rejected'),
                                    child: Text(t('رفض'))),
                              ])
                            : null,
                      ),
                      );
                    },
                    ),
                  ),
          ),
        ]),
      );
}

// ---------- بحث ----------
class SearchPage extends StatefulWidget {
  final List<dynamic> conversations;
  final List<dynamic> agents;
  final Stream<Map<String, dynamic>>? events;
  const SearchPage(
      {super.key,
      this.conversations = const [],
      this.agents = const [],
      this.events});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final q = TextEditingController();
  List<dynamic> results = [];
  bool _searched = false;
  bool _busy = false;

  @override
  void dispose() {
    q.dispose();
    super.dispose();
  }

  Future<void> search() async {
    if (q.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final data = await api
          .get('/api/search?q=${Uri.encodeQueryComponent(q.text.trim())}');
      if (mounted) {
        setState(() {
          results = asList(data, ['results', 'messages']);
          _searched = true;
        });
      }
    } catch (e) {
      if (mounted) snack(context, errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openResult(Map<dynamic, dynamic> m) {
    final convId = asInt(m['conversation_id'] ?? m['conv_id']);
    if (convId == 0) {
      snack(context, t('الرسالة الأصلية مش موجودة في الشات ده'));
      return;
    }
    Map<String, dynamic> conversation = {
      'id': convId,
      'title': firstText(m, ['conversation_title', 'title']).isNotEmpty
          ? firstText(m, ['conversation_title', 'title'])
          : '${m['sender_name'] ?? t('محادثة')}',
      'agent_ids': const [],
    };
    for (final cv in widget.conversations) {
      if (cv is Map && asInt(cv['id']) == convId) {
        conversation = Map<String, dynamic>.from(cv);
        break;
      }
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatPage(
          conversation: conversation,
          agents: widget.agents,
          events:
              widget.events ?? const Stream<Map<String, dynamic>>.empty(),
          highlightMessageId: asInt(m['id']),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: q,
                  onSubmitted: (_) => search(),
                  decoration: InputDecoration(
                      hintText: t('ابحث في كل الرسائل…'),
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder()),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                  onPressed: _busy ? null : search, child: Text(t('بحث'))),
            ]),
          ),
          Expanded(
            child: _busy
                ? const Center(child: CircularProgressIndicator())
                : results.isEmpty
                    ? Center(
                        child: Text(
                            t(_searched ? 'مفيش نتائج' : 'دور في كل الرسائل')))
                    : ListView.builder(
                        itemCount: results.length,
                        itemBuilder: (_, i) {
                          final m = results[i];
                          if (m is! Map) return const SizedBox.shrink();
                          final convTitle =
                              firstText(m, ['conversation_title', 'title']);
                          return Card(
                              child: ListTile(
                            leading: m['sender_type'] == 'user'
                                ? CircleAvatar(
                                    backgroundColor:
                                        kTeal.withValues(alpha: 0.13),
                                    child: const Icon(Icons.person_outline,
                                        color: kTeal),
                                  )
                                : agentAvatar(
                                    {'name': m['sender_name'] ?? ''},
                                    radius: 20),
                            title: Text('${m['sender_name'] ?? ''}'),
                            subtitle: Text(
                              [
                                if (convTitle.isNotEmpty) convTitle,
                                '${m['text'] ?? ''}',
                              ].join('\n'),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _openResult(m),
                          ));
                        },
                      ),
          ),
        ]),
      );
}

// ---------- المهام ----------
class TasksPage extends StatefulWidget {
  final List<dynamic> conversations;
  final List<dynamic> agents;
  const TasksPage(
      {super.key, required this.conversations, required this.agents});
  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  List<dynamic> tasks = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final data = await api.get('/api/tasks');
      if (mounted) setState(() => tasks = asList(data, ['tasks']));
    } catch (_) {}
  }

  String statusLabel(String? status) => switch (status) {
        'done' || 'completed' => t('خلصت'),
        'claimed' || 'in_progress' || 'doing' => t('قيد التنفيذ'),
        _ => t('لسه ما بدأتش'),
      };

  String normStatus(String? status) => switch (status) {
        'done' || 'completed' => 'done',
        'claimed' || 'in_progress' || 'doing' => 'claimed',
        _ => 'open',
      };

  Future<void> _setStatus(Map<dynamic, dynamic> task, String status) async {
    try {
      await api.patch('/api/tasks/${task['id']}', {'status': status});
      load();
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  Future<void> _add() async {
    final title = TextEditingController();
    final description = TextEditingController();
    int? convId;
    int? agentId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text(t('مهمة جديدة')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: title,
                  decoration: InputDecoration(labelText: t('عنوان المهمة'))),
              TextField(
                  controller: description,
                  maxLines: 3,
                  decoration: InputDecoration(labelText: t('وصف المهمة'))),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: convId,
                decoration: InputDecoration(labelText: t('المحادثة')),
                items: [
                  DropdownMenuItem(value: null, child: Text(t('بدون محادثة'))),
                  for (final cv in widget.conversations)
                    DropdownMenuItem(
                        value: cv['id'] as int, child: Text(cv['title'] ?? '')),
                ],
                onChanged: (v) => setS(() => convId = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: agentId,
                decoration: InputDecoration(labelText: t('المسؤول عنها')),
                items: [
                  DropdownMenuItem(value: null, child: Text(t('من غير مسؤول'))),
                  for (final a in widget.agents)
                    DropdownMenuItem(
                        value: a['id'] as int,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          agentAvatar(a as Map, radius: 12),
                          const SizedBox(width: 8),
                          Text(a['name'] ?? ''),
                        ])),
                ],
                onChanged: (v) => setS(() => agentId = v),
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(t('إلغاء'))),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(t('إضافة'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted || title.text.trim().isEmpty) return;
    try {
      await api.post('/api/tasks', {
        'title': title.text.trim(),
        'description': description.text.trim(),
        'details': description.text.trim(),
        'status': 'open',
        if (convId != null) 'conversation_id': convId,
        if (agentId != null) 'assignee_agent_id': agentId,
        if (agentId != null) 'agent_id': agentId,
      });
      load();
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  Future<void> _edit(Map<dynamic, dynamic> task) async {
    final title =
        TextEditingController(text: firstText(task, ['title', 'name']));
    final description = TextEditingController(
        text: firstText(task, ['description', 'details', 'text']));
    String status = normStatus(task['status']?.toString());
    int? convId = task['conv_id'] == null && task['conversation_id'] == null
        ? null
        : asInt(task['conv_id'] ?? task['conversation_id']);
    if (convId != null &&
        !widget.conversations.any((cv) => cv['id'] == convId)) {
      convId = null;
    }
    int? agentId = task['assignee_agent_id'] == null
        ? null
        : asInt(task['assignee_agent_id']);
    if (agentId != null && !widget.agents.any((a) => a['id'] == agentId)) {
      agentId = null;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text(t('تعديل المهمة')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: title,
                  decoration: InputDecoration(labelText: t('عنوان المهمة'))),
              TextField(
                  controller: description,
                  maxLines: 3,
                  decoration: InputDecoration(labelText: t('وصف المهمة'))),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: status,
                decoration: InputDecoration(labelText: t('الحالة')),
                items: [
                  DropdownMenuItem(
                      value: 'open', child: Text(t('لسه ما بدأتش'))),
                  DropdownMenuItem(
                      value: 'claimed', child: Text(t('قيد التنفيذ'))),
                  DropdownMenuItem(value: 'done', child: Text(t('خلصت'))),
                ],
                onChanged: (v) => setS(() => status = v ?? 'open'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: convId,
                decoration: InputDecoration(labelText: t('المحادثة')),
                items: [
                  DropdownMenuItem(value: null, child: Text(t('بدون محادثة'))),
                  for (final cv in widget.conversations)
                    DropdownMenuItem(
                        value: cv['id'] as int, child: Text(cv['title'] ?? '')),
                ],
                onChanged: (v) => setS(() => convId = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: agentId,
                decoration: InputDecoration(labelText: t('المسؤول عنها')),
                items: [
                  DropdownMenuItem(value: null, child: Text(t('من غير مسؤول'))),
                  for (final a in widget.agents)
                    DropdownMenuItem(
                        value: a['id'] as int,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          agentAvatar(a as Map, radius: 12),
                          const SizedBox(width: 8),
                          Text(a['name'] ?? ''),
                        ])),
                ],
                onChanged: (v) => setS(() => agentId = v),
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(t('إلغاء'))),
            FilledButton(
                onPressed: () => Navigator.pop(c, true), child: Text(t('حفظ'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted || title.text.trim().isEmpty) return;
    try {
      await api.patch('/api/tasks/${task['id']}', {
        'title': title.text.trim(),
        'description': description.text.trim(),
        'status': status,
        'conversation_id': convId,
        'conv_id': convId,
        'assignee_agent_id': agentId,
      });
      load();
      if (mounted) snack(context, t('اتحفظ'));
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  Future<void> _delete(Map<dynamic, dynamic> task) async {
    if (!await confirmDelete(context, firstText(task, ['title', 'name']))) {
      return;
    }
    try {
      await api.delete('/api/tasks/${task['id']}');
      load();
      if (mounted) snack(context, t('اتحذف'));
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: tasks.isEmpty
            ? Center(child: Text(t('مفيش مهام لسه')))
            : RefreshIndicator(
                onRefresh: load,
                child: ListView.builder(
                  itemCount: tasks.length,
                  itemBuilder: (_, i) {
                    final task = tasks[i] as Map<dynamic, dynamic>;
                    final status = '${task['status'] ?? 'todo'}';
                    final done = status == 'done' ||
                        status == 'completed' ||
                        truthy(task['done']);
                    final assignee = firstText(
                        task, ['assignee_name', 'agent_name', 'assignee']);
                    final desc =
                        firstText(task, ['description', 'details', 'text']);
                    return Card(
                        child: ListTile(
                      leading: Checkbox(
                        value: done,
                        onChanged: (v) =>
                            _setStatus(task, v == true ? 'done' : 'open'),
                      ),
                      title: Text(firstText(task, ['title', 'name']),
                          style: done
                              ? const TextStyle(
                                  decoration: TextDecoration.lineThrough)
                              : null),
                      subtitle: Text([
                        if (desc.isNotEmpty) desc,
                        '${t('الحالة')}: ${statusLabel(status)}',
                        if (assignee.isNotEmpty)
                          '${t('المسؤول عنها')}: $assignee',
                      ].join('\n')),
                      isThreeLine: desc.isNotEmpty,
                      trailing: editDeleteMenu(
                        onEdit: () => _edit(task),
                        onDelete: () => _delete(task),
                        extra: [
                          PopupMenuItem(
                              value: 'status:open',
                              child: Text(t('لسه ما بدأتش'))),
                          PopupMenuItem(
                              value: 'status:claimed',
                              child: Text(t('قيد التنفيذ'))),
                          PopupMenuItem(
                              value: 'status:done', child: Text(t('خلصت'))),
                        ],
                        onExtra: (v) {
                          if (v.startsWith('status:')) {
                            _setStatus(task, v.substring(7));
                          }
                        },
                      ),
                    ));
                  },
                ),
              ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _add,
          icon: const Icon(Icons.add),
          label: Text(t('مهمة')),
        ),
      );
}

// ---------- الإشعارات ----------
class NotificationsPage extends StatefulWidget {
  final Future<void> Function()? onChanged;
  const NotificationsPage({super.key, this.onChanged});
  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  List<dynamic> notifications = [];
  int unread = 0;

  void _langChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    langNotifier.addListener(_langChanged);
    load();
  }

  @override
  void dispose() {
    langNotifier.removeListener(_langChanged);
    super.dispose();
  }

  Future<void> load() async {
    try {
      final data = await api.get('/api/notifications');
      if (!mounted) return;
      final items = asList(data, ['notifications']);
      setState(() {
        notifications = items;
        unread = notifUnreadOf(data, items);
      });
      notifUnreadNotifier.value = unread; // البادج يقل فورًا بعد القراءة
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  Future<void> _markRead(Map<dynamic, dynamic> n) async {
    if (notifIsRead(n) || n['id'] == null) return;
    try {
      await api.post('/api/notifications/${n['id']}/read', {});
      await load();
      await widget.onChanged?.call();
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  Future<void> _readAll() async {
    try {
      try {
        await api.post('/api/notifications/read-all', {});
      } catch (_) {
        await api.post('/api/notifications/read_all', {});
      }
      await load();
      await widget.onChanged?.call();
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(unread > 0
              ? '${t('الإشعارات')} ($unread ${t('غير مقروء')})'
              : t('الإشعارات')),
          actions: [
            IconButton(
                tooltip: t('تعليم الكل كمقروء'),
                icon: const Icon(Icons.done_all),
                onPressed: unread > 0 ? _readAll : null),
            IconButton(icon: const Icon(Icons.refresh), onPressed: load),
          ],
        ),
        body: notifications.isEmpty
            ? Center(child: Text(t('مفيش إشعارات')))
            : RefreshIndicator(
                onRefresh: load,
                child: ListView.builder(
                  itemCount: notifications.length,
                  itemBuilder: (_, i) {
                    final n = notifications[i] as Map<dynamic, dynamic>;
                    final isRead = notifIsRead(n);
                    final title = firstText(n, ['title', 'subject']);
                    final body = firstText(n, ['body', 'text', 'message']);
                    return ListTile(
                      leading: Badge(
                        isLabelVisible: !isRead,
                        child: CircleAvatar(
                            child: Icon(isRead
                                ? Icons.notifications_none
                                : Icons.notifications)),
                      ),
                      title: Text(title.isEmpty ? body : title,
                          style: isRead
                              ? null
                              : const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text([
                        if (title.isNotEmpty && body.isNotEmpty) body,
                        firstText(n, ['created_at', 'time']),
                        if (!isRead) t('غير مقروء'),
                      ].where((x) => x.isNotEmpty).join('\n')),
                      isThreeLine: !isRead,
                      onTap: () => _markRead(n),
                    );
                  },
                ),
              ),
      );
}

// ---------- الإعدادات ----------
class SettingsPage extends StatefulWidget {
  final Future<void> Function() onLogout;
  const SettingsPage({super.key, required this.onLogout});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final server = TextEditingController(text: api.baseUrl);
  final currentPassword = TextEditingController();
  final newPassword = TextEditingController();
  final confirmPassword = TextEditingController();
  List<dynamic> activity = [];
  bool changingPassword = false;
  bool checkingServer = false;
  ServerCheck? serverCheckResult;

  /// تطبيع + تحقق من عنوان السيرفر في الإعدادات؛ رسالة الخطأ أو null
  String? _validateServer() {
    final normalized = effectiveServerUrl(server.text);
    if (!isValidServerUrl(normalized)) {
      return t(
          'عنوان السيرفر شكله غلط، اكتبه زي المثال: http://192.168.1.10:8790');
    }
    server.text = normalized;
    return null;
  }

  Future<void> _checkServer() async {
    final problem = _validateServer();
    if (problem != null) {
      snack(context, problem);
      return;
    }
    setState(() {
      checkingServer = true;
      serverCheckResult = null;
    });
    final result = await checkServer(server.text);
    if (!mounted) return;
    setState(() {
      checkingServer = false;
      serverCheckResult = result;
    });
    if (result == ServerCheck.unreachable) {
      snack(context, serverUnreachableMessage());
    } else if (result == ServerCheck.gateway) {
      snack(context, gatewayMessage(lastGatewayStatus));
    }
  }

  void _langChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    langNotifier.addListener(_langChanged);
    _loadActivity();
  }

  @override
  void dispose() {
    langNotifier.removeListener(_langChanged);
    super.dispose();
  }

  Future<void> _changePassword() async {
    if (currentPassword.text.isEmpty || newPassword.text.isEmpty) {
      snack(context, t('اكتب الباسورد الحالي والجديد'));
      return;
    }
    if (newPassword.text != confirmPassword.text) {
      snack(context, t('الباسورد الجديد مش زي التأكيد'));
      return;
    }
    setState(() => changingPassword = true);
    try {
      await api.post('/api/auth/change-password', {
        'current_password': currentPassword.text,
        'old_password': currentPassword.text,
        'new_password': newPassword.text,
        'password': newPassword.text,
      });
      currentPassword.clear();
      newPassword.clear();
      confirmPassword.clear();
      if (mounted) snack(context, t('اتغير الباسورد'));
    } catch (e) {
      if (mounted) snack(context, errText(e));
    } finally {
      if (mounted) setState(() => changingPassword = false);
    }
  }

  Future<void> _confirmLogout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('تسجيل خروج')),
        content: Text(t('متأكد إنك عايز تسجل خروج؟')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(t('إلغاء'))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(t('أيوه، خروج'))),
        ],
      ),
    );
    if (ok == true) await widget.onLogout();
  }

  Future<void> _loadActivity() async {
    try {
      final data = await api.get('/api/activity');
      if (mounted) setState(() => activity = data);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              margin: EdgeInsets.zero,
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.account_circle_outlined),
                  title: Text('${api.user?['name'] ?? ''}'),
                  subtitle: Text('${api.user?['email'] ?? ''}'),
                ),
                const Divider(height: 1),
                ValueListenableBuilder<ThemeMode>(
                  valueListenable: themeNotifier,
                  builder: (_, mode, __) => SwitchListTile(
                    secondary: Icon(mode == ThemeMode.dark
                        ? Icons.dark_mode
                        : Icons.light_mode_outlined),
                    title: Text(t('الوضع الليلي')),
                    subtitle: Text(t('المظهر')),
                    value: mode == ThemeMode.dark,
                    onChanged: setDark,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.language),
                  title: Text(t('اللغة')),
                  trailing: langButton(),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            serverAddressField(
              controller: server,
              onChanged: () => setState(() => serverCheckResult = null),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: FilledButton(
                  onPressed: () async {
                    final problem = _validateServer();
                    if (problem != null) {
                      snack(context, problem);
                      return;
                    }
                    api.baseUrl = server.text;
                    await api.saveBaseUrl(); // بيعيد الاتصال فورًا
                    if (context.mounted) {
                      snack(context, t('اتحفظ وبيتصل بالعنوان الجديد دلوقتي'));
                    }
                  },
                  child: Text(t('حفظ عنوان السيرفر')),
                ),
              ),
              const SizedBox(width: 10),
              serverCheckButton(
                checking: checkingServer,
                enabled: true,
                onPressed: _checkServer,
              ),
            ]),
            if (serverCheckResult == ServerCheck.ok ||
                serverCheckResult == ServerCheck.unconfirmed) ...[
              const SizedBox(height: 8),
              serverCheckStatus(serverCheckResult),
            ],
            const SizedBox(height: 24),
            Text(t('تغيير الباسورد'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            TextField(
              controller: currentPassword,
              obscureText: true,
              decoration: InputDecoration(
                  labelText: t('الباسورد الحالي'),
                  border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: newPassword,
              obscureText: true,
              decoration: InputDecoration(
                  labelText: t('الباسورد الجديد'),
                  border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirmPassword,
              obscureText: true,
              onSubmitted: (_) => _changePassword(),
              decoration: InputDecoration(
                  labelText: t('تأكيد الباسورد الجديد'),
                  border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: changingPassword ? null : _changePassword,
              child: Text(t('تغيير الباسورد')),
            ),
            const SizedBox(height: 24),
            OutlinedButton(
                onPressed: _confirmLogout, child: Text(t('تسجيل خروج'))),
            const SizedBox(height: 24),
            Text(t('سجل النشاط'),
                style: Theme.of(context).textTheme.titleMedium),
            for (final a in activity)
              ListTile(
                dense: true,
                leading: const Icon(Icons.history),
                title: Text(a['text'] ?? ''),
                subtitle: Text(a['created_at'] ?? ''),
              ),
          ],
        ),
      );
}
