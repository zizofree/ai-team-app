// فريق الـAI — تطبيق Flutter واحد لـ macOS وWindows وAndroid وiOS
// بيكلم نفس الـbackend: REST + WebSocket (/ws?token=...)
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

final langNotifier = ValueNotifier<String>('ar');
String t(String ar) => langNotifier.value == 'en' ? (_en[ar] ?? ar) : ar;
Future<void> setLang(String v) async {
  langNotifier.value = v;
  final p = await SharedPreferences.getInstance();
  await p.setString('lang', v);
}

final themeNotifier = ValueNotifier<ThemeMode>(ThemeMode.light);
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

/// لوجو مرسوم بالكود: فقاعتين شات (برتقالي + أخضر مزرق) ونقط
class AiTeamLogo extends StatelessWidget {
  final double size;
  const AiTeamLogo({super.key, this.size = 64});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _LogoPainter()),
      );
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final orange = Paint()..color = kOrange;
    final teal = Paint()..color = kTeal;
    final white = Paint()..color = Colors.white;
    // فقاعة برتقالية كبيرة
    final big = RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.04, h * 0.08, w * 0.72, h * 0.56),
        Radius.circular(w * 0.20));
    canvas.drawRRect(big, orange);
    final tail1 = Path()
      ..moveTo(w * 0.22, h * 0.62)
      ..lineTo(w * 0.18, h * 0.82)
      ..lineTo(w * 0.42, h * 0.64)
      ..close();
    canvas.drawPath(tail1, orange);
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(
          Offset(w * (0.24 + i * 0.16), h * 0.36), w * 0.055, white);
    }
    // فقاعة خضراء مزرقة أصغر فوقها من تحت
    final small = RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.44, h * 0.46, w * 0.52, h * 0.40),
        Radius.circular(w * 0.16));
    canvas.drawRRect(small, teal);
    final tail2 = Path()
      ..moveTo(w * 0.78, h * 0.84)
      ..lineTo(w * 0.84, h * 0.98)
      ..lineTo(w * 0.62, h * 0.86)
      ..close();
    canvas.drawPath(tail2, teal);
    for (var i = 0; i < 2; i++) {
      canvas.drawCircle(
          Offset(w * (0.62 + i * 0.17), h * 0.66), w * 0.045, white);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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

enum ServerCheck { ok, unreachable, unconfirmed, invalid, localhostOnMobile }

/// فحص اتصال قبل الدخول عن طريق /api/health من غير ما نحتاج تسجيل دخول.
/// unconfirmed معناها العنوان رد بس مش متأكد إنه سيرفرنا (بنكمّل الدخول
/// وساعتها الخطأ الحقيقي هيظهر)، وunreachable معناها مفيش وصول خالص.
Future<ServerCheck> checkServer(String rawAddress) async {
  final url = normalizeServerUrl(rawAddress);
  if (url.isEmpty || !isValidServerUrl(url)) return ServerCheck.invalid;
  if (isMobilePlatform && isLocalhostUrl(url)) {
    return ServerCheck.localhostOnMobile;
  }
  try {
    final r = await http
        .get(Uri.parse('$url/api/health'))
        .timeout(const Duration(seconds: 8));
    return r.statusCode == 200 ? ServerCheck.ok : ServerCheck.unconfirmed;
  } catch (_) {
    return ServerCheck.unreachable;
  }
}

/// خطأ API برسالة مفهومة وكود حالة (لو السيرفر رد) عشان نفرّق بين
/// "بيانات دخول غلط" و"السيرفر مش واصل"
class ApiException implements Exception {
  final String message;
  final int? status;
  const ApiException(this.message, [this.status]);
  @override
  String toString() => message;
}

/// عميل الـAPI: عنوان السيرفر والتوكن محفوظين على الجهاز
class Api {
  // الديسكتوب: السيرفر على نفس الجهاز. الموبايل: فاضي لحد ما المستخدم
  // يكتب IP الكمبيوتر، عشان localhost على الموبايل غلط ومضلّل.
  String baseUrl = isMobilePlatform ? '' : kDesktopServerDefault;
  String? token;
  Map<String, dynamic>? user;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final saved = p.getString('baseUrl');
    if (saved != null && saved.trim().isNotEmpty) {
      final normalized = normalizeServerUrl(saved);
      // عنوان localhost قديم محفوظ على موبايل = الافتراضي الغلط، نفضّيه
      // عشان خانة العنوان تطلب IP الكمبيوتر بوضوح بدل ما تفشل بصمت.
      baseUrl =
          (isMobilePlatform && isLocalhostUrl(normalized)) ? '' : normalized;
    }
    token = p.getString('token');
  }

  /// حفظ عنوان السيرفر بس، من غير ما نلمس التوكن
  Future<void> saveBaseUrl() async {
    baseUrl = normalizeServerUrl(baseUrl);
    final p = await SharedPreferences.getInstance();
    await p.setString('baseUrl', baseUrl);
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

  Map<String, String> get _h => {
        'content-type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<dynamic> _call(Future<http.Response> Function() send) async {
    if (!isValidServerUrl(baseUrl) ||
        (isMobilePlatform && isLocalhostUrl(baseUrl))) {
      throw ApiException(serverUnreachableMessage());
    }
    http.Response r;
    try {
      r = await send().timeout(const Duration(seconds: 30));
    } catch (_) {
      // أي فشل شبكة (ClientException/SocketException/timeout) بيتحول
      // لرسالة مفهومة، عمره ما يظهر خام للمستخدم.
      throw ApiException(serverUnreachableMessage());
    }
    dynamic data;
    try {
      data = r.body.isEmpty ? null : jsonDecode(r.body);
    } catch (_) {
      data = null;
    }
    if (r.statusCode >= 400) {
      throw ApiException(friendlyApiError(r.statusCode, data), r.statusCode);
    }
    return data;
  }

  Future<dynamic> get(String path) =>
      _call(() => http.get(Uri.parse('$baseUrl$path'), headers: _h));
  Future<dynamic> post(String path, Map<String, dynamic> body) =>
      _call(() => http.post(Uri.parse('$baseUrl$path'),
          headers: _h, body: jsonEncode(body)));
  Future<dynamic> patch(String path, Map<String, dynamic> body) =>
      _call(() => http.patch(Uri.parse('$baseUrl$path'),
          headers: _h, body: jsonEncode(body)));
  Future<dynamic> put(String path, Map<String, dynamic> body) =>
      _call(() => http.put(Uri.parse('$baseUrl$path'),
          headers: _h, body: jsonEncode(body)));
  Future<dynamic> delete(String path) =>
      _call(() => http.delete(Uri.parse('$baseUrl$path'), headers: _h));

  /// تنزيل خام (ملفات) بنفس التوكن، من غير مكتبات إضافية
  Future<http.Response> rawGetUrl(String url) =>
      http.get(Uri.parse(url), headers: _h);

  String absoluteUrl(String pathOrUrl) => pathOrUrl.startsWith('http')
      ? pathOrUrl
      : '$baseUrl${pathOrUrl.startsWith('/') ? '' : '/'}$pathOrUrl';

  String get wsUrl =>
      '${baseUrl.replaceFirst('http', 'ws')}/ws?token=${Uri.encodeQueryComponent(token ?? '')}';
}

final api = Api();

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
      'team' => t('ظاهر للفريق كله'),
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
    if (api.token != null && isValidServerUrl(api.baseUrl)) {
      try {
        final me = await api.get('/api/me');
        api.user = me['user'];
        if (!mounted) return;
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (_) => const HomePage()));
        return;
      } catch (e) {
        // نمسح التوكن بس لو السيرفر قال إنه مش صالح؛ لو السيرفر مش
        // واصل دلوقتي (واي فاي مقطوع مثلًا) نسيبه عشان الدخول الجاي
        // يرجع لنفس الحساب وبياناته من غير تسجيل دخول من الأول.
        if (e is ApiException && (e.status == 401 || e.status == 403)) {
          api.token = null;
          await api.save();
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
  final mobile = isMobilePlatform;
  return TextField(
    controller: controller,
    keyboardType: TextInputType.url,
    autocorrect: false,
    enableSuggestions: false,
    textDirection: TextDirection.ltr,
    onChanged: (_) => onChanged?.call(),
    decoration: InputDecoration(
      labelText:
          mobile ? t('عنوان السيرفر (IP الكمبيوتر)') : t('عنوان السيرفر'),
      hintText: mobile ? kMobileServerExample : kDesktopServerDefault,
      helperText: mobile
          ? t('حط IP الكمبيوتر اللي شغال عليه السيرفر، ولازم الموبايل والكمبيوتر يكونوا على نفس شبكة الواي فاي')
          : t('على نفس الجهاز: http://localhost:8790 — على الموبايل حط IP الكمبيوتر'),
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

  /// تطبيع + تحقق من العنوان قبل أي اتصال؛ بيرجع رسالة الخطأ أو null
  String? _validateServer() {
    final normalized = normalizeServerUrl(server.text);
    if (normalized.isEmpty) {
      return isMobilePlatform
          ? t('اكتب عنوان السيرفر الأول، مثال: http://192.168.1.10:8790')
          : t('اكتب عنوان السيرفر الأول، مثال: http://localhost:8790');
    }
    if (isMobilePlatform && isLocalhostUrl(normalized)) {
      return t(
          'localhost مش هيشتغل على الموبايل، حط IP الكمبيوتر على نفس الواي فاي، مثال: http://192.168.1.10:8790');
    }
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
      final data =
          await api.post(register ? '/api/auth/register' : '/api/auth/login', {
        if (register) 'name': name.text.trim(),
        'email': email.text.trim(),
        'password': password.text,
      });
      api.token = data['token'];
      api.user = data['user'];
      await api.save();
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
                                      ? kDesktopServerDefault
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
  int notifUnread = 0;
  WebSocketChannel? channel;
  final _events = StreamController<Map<String, dynamic>>.broadcast();

  void _langChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    langNotifier.addListener(_langChanged);
    load();
    _connectWs();
  }

  void _connectWs() {
    try {
      channel = WebSocketChannel.connect(Uri.parse(api.wsUrl));
      channel!.stream.listen((raw) {
        try {
          final e = jsonDecode(raw as String) as Map<String, dynamic>;
          _events.add(e);
          if (e['type'] == 'presence' ||
              e['type'] == 'message' ||
              e['type'] == 'notification') {
            load();
          }
        } catch (_) {}
      }, onDone: () {
        // إعادة اتصال بعد 5 ثواني
        Future.delayed(const Duration(seconds: 5), () {
          if (mounted && api.token != null) _connectWs();
        });
      }, onError: (_) {});
    } catch (_) {}
  }

  Future<void> load() async {
    try {
      final me = await api.get('/api/me');
      if (!mounted) return;
      setState(() {
        api.user = me['user'];
        conversations = me['conversations'] ?? [];
        agents = me['agents'] ?? [];
      });
    } catch (_) {}
    // عدّاد الإشعارات غير المقروءة (لو السيرفر لسه ما دعموش، يفضل صفر)
    try {
      final data = await api.get('/api/notifications');
      if (!mounted) return;
      setState(() =>
          notifUnread = notifUnreadOf(data, asList(data, ['notifications'])));
    } catch (_) {}
  }

  @override
  void dispose() {
    langNotifier.removeListener(_langChanged);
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
    await api.save();
    if (!mounted) return;
    navigator
        .pushReplacement(MaterialPageRoute(builder: (_) => const LoginPage()));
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
        AgentsPage(agents: agents, reload: load)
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
        SchedulesPage(conversations: conversations)
      ),
      (
        Icons.verified_outlined,
        Icons.verified,
        t('الموافقات'),
        const ApprovalsPage()
      ),
      (Icons.search_outlined, Icons.search, t('بحث'), const SearchPage()),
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
      icon: Badge(
        isLabelVisible: notifUnread > 0,
        label: Text(notifUnread > 99 ? '99+' : '$notifUnread'),
        child: const Icon(Icons.notifications_outlined),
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
          actions: [notificationsButton, themeButton(), langButton()],
        ),
        body: sections[tab].$4,
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: [
            for (final d in sections)
              NavigationDestination(
                  icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3),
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
                            leading: Icon(
                                tab == i ? sections[i].$2 : sections[i].$1,
                                color: tab == i ? kOrange : null),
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
              actions: [notificationsButton, themeButton(), langButton()],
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
  @override
  void dispose() {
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
                onChanged: (v) => setState(() => _query = v),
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
                          return Card(
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 6),
                              leading: CircleAvatar(
                                backgroundColor: kTeal.withValues(alpha: 0.13),
                                child: const Icon(Icons.forum_outlined,
                                    color: kTeal),
                              ),
                              title: Text(cv['title'] ?? t('محادثة'),
                                  style: TextStyle(
                                      fontWeight: unread > 0
                                          ? FontWeight.bold
                                          : FontWeight.w600)),
                              subtitle: Text(templateAr(cv['template'])),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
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
                                ],
                              ),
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

class ChatPage extends StatefulWidget {
  final Map<String, dynamic> conversation;
  final List<dynamic> agents;
  final Stream<Map<String, dynamic>> events;
  const ChatPage(
      {super.key,
      required this.conversation,
      required this.agents,
      required this.events});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  List<dynamic> messages = [];
  final input = TextEditingController();
  final scroll = ScrollController();
  String typing = '';
  String streaming = '';
  StreamSubscription? sub;

  int get convId => widget.conversation['id'];

  void _langChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    langNotifier.addListener(_langChanged);
    load();
    _markRead();
    sub = widget.events.listen((e) {
      if (e['conversation_id'] != convId) return;
      if (e['type'] == 'message') {
        _markRead();
        setState(() {
          typing = '';
          streaming = '';
        });
        load();
      } else if (e['type'] == 'typing') {
        setState(() => typing = '${e['agent_name']} ${t('بيكتب…')}');
      } else if (e['type'] == 'delta') {
        setState(() => streaming += e['text'] ?? '');
        _toBottom();
      }
    });
  }

  Future<void> load() async {
    try {
      final data = await api.get('/api/conversations/$convId/messages');
      if (!mounted) return;
      setState(() => messages = data);
      _toBottom();
    } catch (_) {}
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) {
          scroll.jumpTo(scroll.position.maxScrollExtent);
        }
      });

  Future<void> send() async {
    final text = input.text.trim();
    if (text.isEmpty) return;
    input.clear();
    try {
      await api.post('/api/conversations/$convId/messages', {'text': text});
      load();
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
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
      setState(() {
        typing = '';
        streaming = '';
      });
      snack(context, t('اتوقف الرد'));
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  String roleLabel(String? r) => switch (r) {
        'owner' => t('مالك'),
        'admin' => t('أدمن'),
        _ => t('عضو'),
      };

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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mentionQuery = () {
      final text = input.text;
      final i = text.lastIndexOf('@');
      if (i < 0 || text.substring(i).contains(' ')) return null;
      return text.substring(i + 1);
    }();
    final suggestions = mentionQuery == null
        ? <dynamic>[]
        : widget.agents
            .where((a) => (a['name'] as String).contains(mentionQuery))
            .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.conversation['title'] ?? t('محادثة')),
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
        Expanded(
          child: ListView.builder(
            controller: scroll,
            padding: const EdgeInsets.all(12),
            itemCount: messages.length + (streaming.isNotEmpty ? 1 : 0),
            itemBuilder: (_, i) {
              if (i == messages.length) {
                return _bubble(context, t('بيرد دلوقتي…'), streaming, false);
              }
              final m = messages[i];
              final mine = m['sender_type'] == 'user';
              Map<dynamic, dynamic>? senderAgent;
              for (final a in widget.agents) {
                if (a is Map &&
                    (a['id'] == m['agent_id'] ||
                        a['id'] == m['sender_id'] ||
                        a['name'] == m['sender_name'])) {
                  senderAgent = a;
                  break;
                }
              }
              return _bubble(
                  context, m['sender_name'] ?? '', m['text'] ?? '', mine,
                  system: m['sender_type'] == 'system',
                  agent: senderAgent,
                  time: firstText(m, ['created_at', 'time']));
            },
          ),
        ),
        if (typing.isNotEmpty)
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(typing,
                      style: const TextStyle(fontStyle: FontStyle.italic)))),
        if (typing.isNotEmpty || streaming.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                onPressed: _stop,
                icon: const Icon(Icons.stop),
                label: Text(t('إيقاف الرد')),
              ),
            ),
          ),
        if (suggestions.isNotEmpty)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final a in suggestions)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ActionChip(
                      label: Text('@${a['name']}'),
                      onPressed: () {
                        final text = input.text;
                        input.text =
                            '${text.substring(0, text.lastIndexOf('@'))}@${a['name']} ';
                        input.selection = TextSelection.fromPosition(
                            TextPosition(offset: input.text.length));
                        setState(() {});
                      },
                    ),
                  ),
              ],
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
                  maxLines: 5,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => send(),
                  decoration: InputDecoration(
                    hintText: t('اكتب رسالة… استخدم @ لمنشن AI'),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(26)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(26),
                        borderSide: BorderSide(
                            color:
                                Theme.of(context).colorScheme.outlineVariant)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(26),
                        borderSide:
                            const BorderSide(color: kOrange, width: 1.6)),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 14),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                decoration:
                    const BoxDecoration(color: kOrange, shape: BoxShape.circle),
                child: IconButton(
                  tooltip: t('إرسال'),
                  icon: Icon(
                      Directionality.of(context) == TextDirection.rtl
                          ? Icons.send
                          : Icons.send,
                      color: Colors.white),
                  onPressed: send,
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _bubble(BuildContext context, String name, String text, bool mine,
      {bool system = false, Map<dynamic, dynamic>? agent, String time = ''}) {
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
    final bubble = Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      constraints:
          BoxConstraints(maxWidth: width * (width > 860 ? 0.62 : 0.78)),
      decoration: BoxDecoration(
        color: mine ? kOrange : (dark ? const Color(0xFF211B15) : Colors.white),
        border: mine ? null : Border.all(color: cs.outlineVariant),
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
        SelectableText(text,
            style: TextStyle(
                fontSize: 15,
                height: 1.45,
                color: mine ? Colors.white : cs.onSurface)),
        if (time.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(time.length > 16 ? time.substring(11, 16) : time,
              style: TextStyle(
                  fontSize: 10.5,
                  color: mine
                      ? Colors.white.withValues(alpha: 0.75)
                      : cs.onSurfaceVariant)),
        ],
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
                : CircleAvatar(
                    radius: 16,
                    backgroundColor: kTeal.withValues(alpha: 0.14),
                    child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                        style: const TextStyle(
                            color: kTeal,
                            fontWeight: FontWeight.bold,
                            fontSize: 12))),
            const SizedBox(width: 8),
          ],
          Flexible(child: bubble),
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
  String get letter {
    final parts = displayName.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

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
  'claude': 'claude-sonnet-4-5',
  'chatgpt': 'gpt-4o-mini',
  'gemini': 'gemini-2.5-flash',
  'grok': 'grok-4',
  'kimi': 'moonshot-v1-8k',
  'qwen': 'qwen-plus',
  'deepseek': 'deepseek-chat',
  'mistral': 'mistral-large-latest',
  'perplexity': 'sonar',
  'openrouter': 'openai/gpt-4o-mini',
  'groq': 'llama-3.3-70b-versatile',
  'together': 'meta-llama/Llama-3.3-70B-Instruct-Turbo',
  'fireworks': 'accounts/fireworks/models/llama-v3p3-70b-instruct',
  'cohere': 'command-r-plus',
  'ai21': 'jamba-large',
  'glm': 'glm-4-plus',
  'yi': 'yi-large',
  'siliconflow': 'deepseek-ai/DeepSeek-V3',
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

/// أفاتار لكل AI حسب خدمته: لون الهوية + حرف + أيقونة صغيرة
Widget serviceAvatar(AiService s, {double radius = 24}) {
  final color = _brandColors[s.id] ?? s.color;
  return Stack(clipBehavior: Clip.none, children: [
    Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [color, color.withValues(alpha: 0.72)],
        ),
      ),
      alignment: Alignment.center,
      child: Text(s.letter,
          style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: radius * 0.72)),
    ),
    if (radius >= 18)
      PositionedDirectional(
        end: -2,
        bottom: -2,
        child: Container(
          padding: const EdgeInsets.all(2.5),
          decoration:
              const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          child: Icon(serviceIcon(s), size: radius * 0.52, color: color),
        ),
      ),
  ]);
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
  final name = '${a['name'] ?? ''}';
  return CircleAvatar(
    radius: radius,
    backgroundColor: kOrange.withValues(alpha: 0.16),
    child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
        style: TextStyle(
            color: kOrange,
            fontWeight: FontWeight.bold,
            fontSize: radius * 0.72)),
  );
}

/// حالة اتصال واضحة للـAI
(String, Color) agentStatus(Map<dynamic, dynamic> a) {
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
  }
  return (t('غير متصل'), Colors.grey);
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
  const AddAiPage({super.key, required this.reload});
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
    });
    final displayName =
        name.text.trim().isEmpty ? s.displayName : name.text.trim();
    try {
      final a = await api.post('/api/agents', {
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
      });
      await widget.reload();
      if (!mounted) return;
      String msg = '';
      if (a is Map) {
        msg = firstText(a, ['connect_message', 'connectMessage']);
        if (msg.isEmpty && a['agent'] is Map) {
          msg = firstText(
              a['agent'] as Map, ['connect_message', 'connectMessage']);
        }
      }
      if (type == 'bridge' && msg.isNotEmpty) {
        setState(() {
          connectMessage = msg;
          createdName = displayName;
        });
      } else {
        snack(context, '${t('اتضاف')} $displayName');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = errText(e));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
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
          OutlinedButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t('خلصت')),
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
            onChanged: (_) => setState(() {}),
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
                for (final v in ['private', 'shared', 'team'])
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
          label: Text(_useApi || isDemo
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
  const AgentsPage({super.key, required this.agents, required this.reload});

  Future<void> _add(BuildContext context) async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => AddAiPage(reload: reload)));
    await reload();
  }

  Future<void> _test(BuildContext context, Map<String, dynamic> a) async {
    try {
      final data = await api.post('/api/agents/${a['id']}/test', {});
      final detail =
          data is Map ? firstText(data, ['detail', 'message', 'error']) : '';
      if (context.mounted) {
        snack(context, detail.isEmpty ? t('تمام') : detail);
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
    String visibility = a['visibility'] ?? 'private';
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
                    for (final v in ['private', 'shared', 'team'])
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
                    return Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        leading: agentAvatar(a, radius: 24),
                        title: Text(name,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text([
                          if ('${a['role'] ?? ''}'.isNotEmpty) '${a['role']}',
                          if (svc != null) svc.displayName,
                          if ('${a['model'] ?? ''}'.isNotEmpty) '${a['model']}',
                          visibilityAr(a['visibility']?.toString()),
                        ].join(' • ')),
                        trailing:
                            Row(mainAxisSize: MainAxisSize.min, children: [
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
      if (mounted) setState(() => secrets = data);
    } catch (_) {}
  }

  Future<void> _add() async {
    final name = TextEditingController();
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
              TextField(
                  controller: value,
                  obscureText: true,
                  decoration: InputDecoration(
                      labelText: t('القيمة (هتتخفى بعد الحفظ)'))),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: kind,
                decoration: InputDecoration(labelText: t('النوع')),
                items: [
                  DropdownMenuItem(value: 'password', child: Text(t('باسورد'))),
                  DropdownMenuItem(
                      value: 'api_key', child: Text(t('مفتاح API'))),
                  DropdownMenuItem(value: 'token', child: Text(t('توكن'))),
                ],
                onChanged: (v) => setS(() => kind = v ?? 'password'),
              ),
              const SizedBox(height: 12),
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(t('مين من الـAI يقدر يستخدمه؟'))),
              for (final a in widget.agents)
                CheckboxListTile(
                  dense: true,
                  title: Text(a['name']),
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
        'agent_ids': selected.toList(),
      });
      load();
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  Future<void> _edit(Map<dynamic, dynamic> secret) async {
    final name = TextEditingController(text: '${secret['name'] ?? ''}');
    final value = TextEditingController();
    String kind = '${secret['kind'] ?? 'password'}';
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
              TextField(
                  controller: value,
                  obscureText: true,
                  decoration: InputDecoration(
                      labelText:
                          t('القيمة الجديدة (سيبها فاضية لو مش هتغيرها)'))),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: kind,
                decoration: InputDecoration(labelText: t('النوع')),
                items: [
                  DropdownMenuItem(value: 'password', child: Text(t('باسورد'))),
                  DropdownMenuItem(
                      value: 'api_key', child: Text(t('مفتاح API'))),
                  DropdownMenuItem(value: 'token', child: Text(t('توكن'))),
                ],
                onChanged: (v) => setS(() => kind = v ?? 'password'),
              ),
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
                onPressed: () => Navigator.pop(c, true), child: Text(t('حفظ'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await api.patch('/api/vault/${secret['id']}', {
        'name': name.text.trim(),
        'kind': kind,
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
                      subtitle: Text(
                          '${s['kind']} • ${t('القيمة مخفية • بيستخدمه:')} ${names.isEmpty ? t('ولا حد') : names}'),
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
  const SchedulesPage({super.key, required this.conversations});
  @override
  State<SchedulesPage> createState() => _SchedulesPageState();
}

class _SchedulesPageState extends State<SchedulesPage> {
  List<dynamic> schedules = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final data = await api.get('/api/schedules');
      if (mounted) setState(() => schedules = data);
    } catch (_) {}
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
  Widget build(BuildContext context) => Scaffold(
        body: schedules.isEmpty
            ? Center(child: Text(t('مفيش مهام مجدولة')))
            : RefreshIndicator(
                onRefresh: load,
                child: ListView.builder(
                  itemCount: schedules.length,
                  itemBuilder: (_, i) {
                    final s = schedules[i];
                    return Card(
                        child: ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.schedule)),
                      title: Text(s['title'] ?? ''),
                      subtitle: Text(
                          '${s['text']}\n${s['run_at']}${s['repeat_minutes'] != null ? ' • ${t('كل')} ${s['repeat_minutes']} ${t('دقيقة')}' : ''} • ${s['enabled'] == 1 ? t('شغالة') : t('خلصت')}'),
                      isThreeLine: true,
                      trailing: editDeleteMenu(
                        onEdit: () => _edit(s),
                        onDelete: () async {
                          if (!await confirmDelete(
                              context, '${s['title'] ?? ''}')) {
                            return;
                          }
                          try {
                            await api.delete('/api/schedules/${s['id']}');
                            load();
                            if (context.mounted) snack(context, t('اتحذف'));
                          } catch (e) {
                            if (context.mounted) snack(context, errText(e));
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

// ---------- الموافقات ----------
class ApprovalsPage extends StatefulWidget {
  const ApprovalsPage({super.key});
  @override
  State<ApprovalsPage> createState() => _ApprovalsPageState();
}

class _ApprovalsPageState extends State<ApprovalsPage> {
  List<dynamic> approvals = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final data = await api.get('/api/approvals');
      if (mounted) setState(() => approvals = data);
    } catch (_) {}
  }

  Future<void> decide(int id, String decision) async {
    try {
      await api.post('/api/approvals/$id/decide', {'decision': decision});
      load();
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: approvals.isEmpty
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
      );
}

// ---------- بحث ----------
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final q = TextEditingController();
  List<dynamic> results = [];

  Future<void> search() async {
    try {
      final data = await api
          .get('/api/search?q=${Uri.encodeQueryComponent(q.text.trim())}');
      if (mounted) setState(() => results = data);
    } catch (e) {
      if (mounted) snack(context, errText(e));
    }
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
                      border: const OutlineInputBorder()),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: search, child: Text(t('بحث'))),
            ]),
          ),
          Expanded(
            child: results.isEmpty
                ? Center(child: Text(t('مفيش نتائج')))
                : ListView.builder(
                    itemCount: results.length,
                    itemBuilder: (_, i) {
                      final m = results[i];
                      return Card(
                          child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: kTeal.withValues(alpha: 0.13),
                          child: const Icon(Icons.message, color: kTeal),
                        ),
                        title: Text(m['sender_name'] ?? ''),
                        subtitle: Text(m['text'] ?? ''),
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
                        value: a['id'] as int, child: Text(a['name'] ?? '')),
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
                        value: a['id'] as int, child: Text(a['name'] ?? '')),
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
    final normalized = normalizeServerUrl(server.text);
    if (normalized.isEmpty) {
      return isMobilePlatform
          ? t('اكتب عنوان السيرفر الأول، مثال: http://192.168.1.10:8790')
          : t('اكتب عنوان السيرفر الأول، مثال: http://localhost:8790');
    }
    if (isMobilePlatform && isLocalhostUrl(normalized)) {
      return t(
          'localhost مش هيشتغل على الموبايل، حط IP الكمبيوتر على نفس الواي فاي، مثال: http://192.168.1.10:8790');
    }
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
                    await api.saveBaseUrl();
                    if (context.mounted) {
                      snack(context,
                          t('اتحفظ، اقفل التطبيق وافتحه عشان يتصل بالجديد'));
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
