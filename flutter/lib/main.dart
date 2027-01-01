// فريق الـAI — تطبيق Flutter واحد لـ macOS وWindows وAndroid وiOS
// بيكلم نفس الـbackend: REST + WebSocket (/ws?token=...)
import 'dart:async';
import 'dart:convert';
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
Widget langButton() => ValueListenableBuilder<String>(
      valueListenable: langNotifier,
      builder: (_, v, __) => TextButton.icon(
        onPressed: () => setLang(v == 'ar' ? 'en' : 'ar'),
        icon: const Icon(Icons.language),
        label: Text(v == 'ar' ? 'English' : 'العربية'),
      ),
    );
const _en = <String, String>{  'Agent صاحب حساب (Muse/Instinct)': 'Account agent (Muse/Instinct)',
  'إرسال': 'Send',
  'إضافة': 'Add',
  'إضافة AI': 'Add AI',
  'إلغاء': 'Cancel',
  'إنشاء': 'Create',
  'إنشاء حساب': 'Create account',
  'إيميل الشخص': 'Person\'s email',
  'ابحث في كل الرسائل…': 'Search all messages…',
  'اتحفظ، اقفل التطبيق وافتحه عشان يتصل بالجديد': 'Saved. Close and reopen the app to connect to the new server',
  'اختار الـAI اللي في المحادثة': 'Choose the AIs in this conversation',
  'اسم السر (مفتاح OpenAI، باسورد الموقع…)': 'Secret name (OpenAI key, website password…)',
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
  'الخزنة فاضية، ضيف باسورد أو مفتاح API': 'Vault is empty. Add a password or API key',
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
  'تكرار كل كام دقيقة؟ (فاضي = مرة واحدة)': 'Repeat every how many minutes? (empty = once)',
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
  'على نفس الجهاز: http://localhost:8790 — على الموبايل حط IP الكمبيوتر': 'Same device: http://localhost:8790 — on mobile use the computer IP',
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
  'مفيش محادثات لسه، اعمل أول محادثة': 'No conversations yet. Create the first one',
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
  'نفس الجهاز http://localhost:8790 — موبايل على نفس الشبكة حط IP الكمبيوتر، ومحاكي أندرويد 10.0.2.2': 'Same device http://localhost:8790 — phone on same network: use computer IP; Android emulator: 10.0.2.2',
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
  'ابعت الكود ده للشخص عشان ينضم': 'Send this code to the person so they can join',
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
  'الباسورد الجديد مش زي التأكيد': 'New password does not match the confirmation',
  'اكتب الباسورد الحالي والجديد': 'Enter your current and new password',
  'اتغير الباسورد': 'Password changed',
  'متأكد إنك عايز تسجل خروج؟': 'Are you sure you want to log out?',
  'أيوه، خروج': 'Yes, log out',
  '، ': ', '};
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final p = await SharedPreferences.getInstance();
  langNotifier.value = p.getString('lang') ?? 'ar';
  runApp(const AiTeamApp());
}

class AiTeamApp extends StatelessWidget {
  const AiTeamApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'AI Team',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: Colors.deepOrange,
          brightness: Brightness.light,
        ),
        darkTheme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: Colors.deepOrange,
          brightness: Brightness.dark,
        ),
        builder: (context, child) => ValueListenableBuilder<String>(
          valueListenable: langNotifier,
          child: child,
          builder: (_, lang, child) => Directionality(
            textDirection: lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
            child: child ?? const SizedBox.shrink(),
          ),
        ),
        home: const BootPage(),
      );
}

/// عميل الـAPI: عنوان السيرفر والتوكن محفوظين على الجهاز
class Api {
  String baseUrl = 'http://localhost:8790';
  String? token;
  Map<String, dynamic>? user;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    baseUrl = p.getString('baseUrl') ?? baseUrl;
    token = p.getString('token');
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('baseUrl', baseUrl);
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

  Future<dynamic> _call(Future<http.Response> f) async {
    final r = await f;
    final data = r.body.isEmpty ? null : jsonDecode(r.body);
    if (r.statusCode >= 400) {
      throw Exception(
          (data is Map && data['error'] != null) ? data['error'] : '${t('خطأ')} ${r.statusCode}');
    }
    return data;
  }

  Future<dynamic> get(String path) =>
      _call(http.get(Uri.parse('$baseUrl$path'), headers: _h));
  Future<dynamic> post(String path, Map<String, dynamic> body) => _call(
      http.post(Uri.parse('$baseUrl$path'), headers: _h, body: jsonEncode(body)));
  Future<dynamic> patch(String path, Map<String, dynamic> body) => _call(
      http.patch(Uri.parse('$baseUrl$path'), headers: _h, body: jsonEncode(body)));
  Future<dynamic> delete(String path) =>
      _call(http.delete(Uri.parse('$baseUrl$path'), headers: _h));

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
        if (!mounted) return;
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (_) => const HomePage()));
        return;
      } catch (_) {
        api.token = null;
        await api.save();
      }
    }
    if (!mounted) return;
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => const LoginPage()));
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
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
  String? error;
  void _langChanged() { if (mounted) setState(() {}); }
  @override
  void initState() { super.initState(); langNotifier.addListener(_langChanged); }
  @override
  void dispose() { langNotifier.removeListener(_langChanged); super.dispose(); }

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    api.baseUrl = server.text.trim().replaceAll(RegExp(r'/$'), '');
    try {
      final data = await api.post(
          register ? '/api/auth/register' : '/api/auth/login', {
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
      setState(() => error = e.toString().replaceFirst('Exception: ', ''));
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
                  Align(alignment: AlignmentDirectional.centerEnd, child: langButton()),
                  const Icon(Icons.groups, size: 64, color: Colors.deepOrange),
                  const SizedBox(height: 8),
                  Text(t('فريق الـAI'),
                      style: Theme.of(context).textTheme.headlineMedium),
                  Text(t('كل مساعدينك في شات واحد')),
                  const SizedBox(height: 24),
                  if (register)
                    TextField(
                        controller: name,
                        decoration: InputDecoration(
                            labelText: t('الاسم'), border: const OutlineInputBorder())),
                  if (register) const SizedBox(height: 12),
                  TextField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                          labelText: t('الإيميل'), border: const OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextField(
                      controller: password,
                      obscureText: true,
                      onSubmitted: (_) => submit(),
                      decoration: InputDecoration(
                          labelText: t('الباسورد'), border: const OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextField(
                      controller: server,
                      decoration: InputDecoration(
                          labelText: t('عنوان السيرفر'),
                          helperText:
                              t('على نفس الجهاز: http://localhost:8790 — على الموبايل حط IP الكمبيوتر'),
                          border: const OutlineInputBorder())),
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    Text(error!, style: const TextStyle(color: Colors.red)),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                      onPressed: busy ? null : submit,
                      child: Text(register ? t('إنشاء حساب') : t('دخول'))),
                  TextButton(
                      onPressed: () => setState(() => register = !register),
                      child: Text(register
                          ? t('عندي حساب، دخول')
                          : t('معنديش حساب، إنشاء حساب'))),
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

  void _langChanged() { if (mounted) setState(() {}); }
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
          if (e['type'] == 'presence' || e['type'] == 'message' || e['type'] == 'notification') load();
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

  @override
  Widget build(BuildContext context) {
    final pages = [
      ChatsPage(conversations: conversations, agents: agents, reload: load, events: _events.stream),
      AgentsPage(agents: agents, reload: load),
      TasksPage(conversations: conversations, agents: agents),
      VaultPage(agents: agents),
      SchedulesPage(conversations: conversations),
      const ApprovalsPage(),
      const SearchPage(),
      SettingsPage(onLogout: () async {
        final navigator = Navigator.of(context);
        // خروج فعلي من السيرفر الأول، وبعدين مسح التوكن من الجهاز
        try {
          await api.post('/api/auth/logout', {});
        } catch (_) {}
        api.token = null;
        api.user = null;
        await api.save();
        if (!mounted) return;
        navigator.pushReplacement(
            MaterialPageRoute(builder: (_) => const LoginPage()));
      }),
    ];
    final dests = [
      (Icons.chat, t('الشاتات')),
      (Icons.smart_toy, t('الـAI')),
      (Icons.task_alt, t('المهام')),
      (Icons.lock, t('الخزنة')),
      (Icons.schedule, t('الجدولة')),
      (Icons.verified, t('الموافقات')),
      (Icons.search, t('بحث')),
      (Icons.settings, t('الإعدادات')),
    ];
    final wide = MediaQuery.of(context).size.width >= 800;
    return Scaffold(
      appBar: AppBar(
        title: Text('${t('فريق الـAI')} — ${api.user?['name'] ?? ''}'),
        actions: [
          IconButton(
            tooltip: t('الإشعارات'),
            icon: Badge(
              isLabelVisible: notifUnread > 0,
              label: Text(notifUnread > 99 ? '99+' : '$notifUnread'),
              child: const Icon(Icons.notifications),
            ),
            onPressed: () async {
              await Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) =>
                          NotificationsPage(onChanged: load)));
              load();
            },
          ),
          langButton(),
          IconButton(icon: const Icon(Icons.refresh), onPressed: load),
        ],
      ),
      body: wide
          ? Row(children: [
              NavigationRail(
                selectedIndex: tab,
                onDestinationSelected: (i) => setState(() => tab = i),
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (final d in dests)
                    NavigationRailDestination(
                        icon: Icon(d.$1), label: Text(d.$2)),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: pages[tab]),
            ])
          : pages[tab],
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => setState(() => tab = i),
              destinations: [
                for (final d in dests)
                  NavigationDestination(icon: Icon(d.$1), label: d.$2),
              ],
            ),
    );
  }
}

// ---------- الشاتات ----------
class ChatsPage extends StatelessWidget {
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

  Future<void> _newChat(BuildContext context) async {
    final title = TextEditingController();
    String template = 'mention';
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
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: template,
                decoration: InputDecoration(labelText: t('مين يرد؟')),
                items: [
                  for (final tmpl in ['mention', 'leader', 'executor_reviewer', 'all', 'sequential', 'debate'])
                    DropdownMenuItem(value: tmpl, child: Text(templateAr(tmpl))),
                ],
                onChanged: (v) => setS(() => template = v ?? 'mention'),
              ),
              const SizedBox(height: 12),
              Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(t('اختار الـAI اللي في المحادثة'))),
              for (final a in agents)
                CheckboxListTile(
                  dense: true,
                  title: Text('${a['name']} — ${a['role'] ?? ''}'),
                  value: selected.contains(a['id']),
                  onChanged: (v) => setS(() =>
                      v == true ? selected.add(a['id']) : selected.remove(a['id'])),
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
      await reload();
    } catch (e) {
      if (context.mounted) snack(context, '$e');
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
              labelText: t('كود الدعوة'), border: const OutlineInputBorder()),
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
    if (ok != true || !context.mounted || code.text.trim().isEmpty) return;
    try {
      await api.post('/api/conversations/join',
          {'code': code.text.trim(), 'invite_code': code.text.trim()});
      await reload();
      if (context.mounted) snack(context, t('تم الانضمام للمحادثة'));
    } catch (e) {
      if (context.mounted) snack(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: () => _joinByCode(context),
                icon: const Icon(Icons.group_add),
                label: Text(t('انضمام بكود')),
              ),
            ),
          ),
          Expanded(
            child: conversations.isEmpty
                ? Center(child: Text(t('مفيش محادثات لسه، اعمل أول محادثة')))
                : RefreshIndicator(
                    onRefresh: reload,
                    child: ListView.builder(
                      itemCount: conversations.length,
                      itemBuilder: (_, i) {
                        final cv = conversations[i];
                        final unread = asInt(cv['unread_count']);
                        return ListTile(
                          leading: const CircleAvatar(child: Icon(Icons.group)),
                          title: Text(cv['title'] ?? t('محادثة'),
                              style: unread > 0
                                  ? const TextStyle(fontWeight: FontWeight.bold)
                                  : null),
                          subtitle: Text(templateAr(cv['template'])),
                          trailing: unread > 0
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                      unread > 99 ? '99+' : '$unread',
                                      style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onPrimary,
                                          fontWeight: FontWeight.bold)),
                                )
                              : null,
                          onTap: () async {
                            await Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => ChatPage(
                                        conversation: cv,
                                        agents: agents,
                                        events: events)));
                            reload();
                          },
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

  void _langChanged() { if (mounted) setState(() {}); }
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
      if (mounted) snack(context, '$e');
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
      if (mounted) snack(context, '$e');
    }
  }

  Future<void> _members() async {
    List<dynamic> members = [];
    try {
      final data = await api.get('/api/conversations/$convId/members');
      members = asList(data, ['members']);
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
    if (!mounted) return;
    String inviteCode =
        firstText(widget.conversation, ['invite_code', 'code']);
    String inviteLink = '';
    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text(t('أعضاء المحادثة')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (members.isEmpty)
                  Text(t('مفيش أعضاء لسه'))
                else
                  for (final member in members)
                    ListTile(
                      dense: true,
                      leading: const CircleAvatar(child: Icon(Icons.person)),
                      title: Text(member is Map
                          ? firstText(member, [
                              'name',
                              'user_name',
                              'member_name',
                              'email'
                            ])
                          : '$member'),
                      subtitle: Text(member is Map
                          ? firstText(member,
                              ['email', 'role', 'permission'])
                          : ''),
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
                      dynamic data;
                      try {
                        data = await api
                            .post('/api/conversations/$convId/invite-code', {});
                      } catch (_) {
                        data = await api
                            .post('/api/conversations/$convId/invite-code', {});
                      }
                      if (data is Map) {
                        inviteCode = firstText(
                            data, ['invite_code', 'code', 'inviteCode']);
                        inviteLink =
                            firstText(data, ['invite_link', 'link', 'url']);
                        final nested = data['invite'];
                        if (inviteCode.isEmpty && nested is Map) {
                          inviteCode = firstText(
                              nested, ['invite_code', 'code']);
                          inviteLink =
                              firstText(nested, ['link', 'url']);
                        }
                      }
                      setS(() {});
                    } catch (e) {
                      if (c.mounted) snack(c, '$e');
                    }
                  },
                  icon: const Icon(Icons.link),
                  label: Text(t('إنشاء كود دعوة')),
                ),
                if (inviteCode.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SelectableText('${t('كود الدعوة')}: $inviteCode',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                  TextButton.icon(
                    onPressed: () => copyText(c, inviteCode),
                    icon: const Icon(Icons.copy),
                    label: Text(t('نسخ')),
                  ),
                ],
                if (inviteLink.isNotEmpty) ...[
                  SelectableText('${t('رابط الدعوة')}: $inviteLink'),
                  TextButton.icon(
                    onPressed: () => copyText(c, inviteLink),
                    icon: const Icon(Icons.copy),
                    label: Text(t('نسخ')),
                  ),
                ],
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

  Future<void> _notes() async {
    List<dynamic> notes = [];
    try {
      final data = await api.get('/api/conversations/$convId/notes');
      notes = asList(data, ['notes']);
    } catch (e) {
      if (mounted) snack(context, '$e');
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
                          ? IconButton(
                              icon: const Icon(Icons.delete),
                              onPressed: () async {
                                try {
                                  try {
                                    await api.delete(
                                        '/api/conversations/$convId/notes/${note['id']}');
                                  } catch (_) {
                                    await api
                                        .delete('/api/notes/${note['id']}');
                                  }
                                  final data = await api.get(
                                      '/api/conversations/$convId/notes');
                                  setS(() => notes = asList(data, ['notes']));
                                } catch (e) {
                                  if (c.mounted) snack(c, '$e');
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
                onPressed: () => Navigator.pop(c),
                child: Text(t('إلغاء'))),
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
                  if (c.mounted) snack(c, '$e');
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
    try {
      dynamic data;
      try {
        data = await api.get('/api/conversations/$convId/files');
      } catch (_) {
        data = await api.get('/api/files?conversation_id=$convId');
      }
      files = asList(data, ['files']);
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('ملفات المحادثة')),
        content: SizedBox(
          width: 420,
          child: files.isEmpty
              ? Text(t('مفيش ملفات لسه'))
              : SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final file in files)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.insert_drive_file),
                        title: Text(file is Map
                            ? firstText(file,
                                ['name', 'filename', 'original_name'])
                            : '$file'),
                        subtitle: Text(file is Map
                            ? firstText(
                                file, ['size', 'created_at', 'mime_type'])
                            : ''),
                        trailing: const Icon(Icons.download),
                        onTap: () {
                          Navigator.pop(c);
                          if (file is Map) _downloadFile(Map<dynamic, dynamic>.from(file));
                        },
                      ),
                  ]),
                ),
        ),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(c), child: Text(t('تمام'))),
        ],
      ),
    );
  }

  Future<void> _downloadFile(Map<dynamic, dynamic> file) async {
    final rawUrl = firstText(file, ['download_url', 'url', 'path']);
    final url = api.absoluteUrl(
        rawUrl.isNotEmpty ? rawUrl : '/api/files/${file['id']}/download');
    final fileName =
        firstText(file, ['name', 'filename', 'original_name']);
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
                  if (c.mounted) snack(c, '$e');
                }
              },
              icon: const Icon(Icons.download),
              label: Text(t('تنزيل')),
            ),
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(t('إلغاء'))),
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
              return _bubble(context, m['sender_name'] ?? '', m['text'] ?? '', mine,
                  system: m['sender_type'] == 'system');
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
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: input,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => send(),
                  decoration: InputDecoration(
                      hintText: t('اكتب رسالة… استخدم @ لمنشن AI'),
                      border: const OutlineInputBorder()),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: send, child: Text(t('إرسال'))),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _bubble(BuildContext context, String name, String text, bool mine,
      {bool system = false}) {
    final cs = Theme.of(context).colorScheme;
    return Align(
      alignment:
          mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(10),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
        decoration: BoxDecoration(
          color: system
              ? cs.surfaceContainerHighest
              : mine
                  ? cs.primaryContainer
                  : cs.secondaryContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          const SizedBox(height: 2),
          SelectableText(text),
        ]),
      ),
    );
  }
}

// ---------- الـAI ----------
class AgentsPage extends StatelessWidget {
  final List<dynamic> agents;
  final Future<void> Function() reload;
  const AgentsPage({super.key, required this.agents, required this.reload});

  Future<void> _add(BuildContext context) async {
    final name = TextEditingController();
    final role = TextEditingController();
    final model = TextEditingController();
    String type = 'demo';
    String provider = 'openai';
    String visibility = 'private';
    int? secretId;
    List<dynamic> secrets = [];
    try {
      secrets = await api.get('/api/vault');
    } catch (_) {}
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text(t('إضافة AI')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: name,
                  decoration: InputDecoration(labelText: t('الاسم'))),
              TextField(
                  controller: role,
                  decoration: InputDecoration(
                      labelText: t('الدور (قائد، منفذ، مراجع…)'))),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: InputDecoration(labelText: t('النوع')),
                items: [
                  DropdownMenuItem(value: 'demo', child: Text(t('تجريبي'))),
                  DropdownMenuItem(
                      value: 'api', child: Text(t('نموذج API (رد فوري)'))),
                  DropdownMenuItem(
                      value: 'bridge',
                      child: Text(t('Agent صاحب حساب (Muse/Instinct)'))),
                ],
                onChanged: (v) => setS(() => type = v ?? 'demo'),
              ),
              if (type == 'api') ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: provider,
                  decoration: InputDecoration(labelText: t('المزود')),
                  items: const [
                    DropdownMenuItem(value: 'openai', child: Text('OpenAI / ChatGPT')),
                    DropdownMenuItem(value: 'claude', child: Text('Claude')),
                    DropdownMenuItem(value: 'gemini', child: Text('Gemini')),
                  ],
                  onChanged: (v) => setS(() => provider = v ?? 'openai'),
                ),
                TextField(
                    controller: model,
                    decoration: InputDecoration(
                        labelText: t('اسم النموذج (اختياري)'))),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: secretId,
                  decoration: InputDecoration(
                      labelText: t('مفتاح API من الخزنة')),
                  items: [
                    DropdownMenuItem(value: null, child: Text(t('من غير مفتاح'))),
                    for (final s in secrets)
                      DropdownMenuItem(value: s['id'] as int, child: Text(s['name'])),
                  ],
                  onChanged: (v) => setS(() => secretId = v),
                ),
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
    if (ok != true || !context.mounted) return;
    try {
      final a = await api.post('/api/agents', {
        'name': name.text.trim(),
        'role': role.text.trim(),
        'type': type,
        if (type == 'api') 'provider': provider,
        if (type == 'api' && model.text.trim().isNotEmpty)
          'model': model.text.trim(),
        if (secretId != null) 'secret_id': secretId,
        'visibility': visibility,
      });
      await reload();
      if (a['connect_message'] != null && context.mounted) {
        showDialog(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(t('رسالة التوصيل')),
            content: SelectableText(a['connect_message']),
            actions: [
              FilledButton(
                  onPressed: () => Navigator.pop(c), child: Text(t('تمام'))),
            ],
          ),
        );
      }
    } catch (e) {
      if (context.mounted) snack(context, '$e');
    }
  }

  Future<void> _edit(BuildContext context, Map<String, dynamic> a) async {
    String visibility = a['visibility'] ?? 'private';
    bool enabled = a['enabled'] == 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: Text('${t('إعدادات')} ${a['name']}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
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
              title: Text(t('مفعّل')),
              value: enabled,
              onChanged: (v) => setS(() => enabled = v),
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(t('إلغاء'))),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(t('حفظ'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await api.patch('/api/agents/${a['id']}',
          {'visibility': visibility, 'enabled': enabled ? 1 : 0});
      await reload();
    } catch (e) {
      if (context.mounted) snack(context, '$e');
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
                decoration:
                    InputDecoration(labelText: t('إيميل الشخص'))),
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
      if (context.mounted) snack(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: agents.isEmpty
            ? Center(child: Text(t('مفيش AI لسه، ضيف أول واحد')))
            : RefreshIndicator(
                onRefresh: reload,
                child: ListView.builder(
                  itemCount: agents.length,
                  itemBuilder: (_, i) {
                    final a = agents[i];
                    final mine = a['permission'] == 'owner';
                    return ListTile(
                      leading: Stack(children: [
                        const CircleAvatar(child: Icon(Icons.smart_toy)),
                        PositionedDirectional(
                          end: 0,
                          bottom: 0,
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                                color: statusColor(a['status']),
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: Colors.white, width: 2)),
                          ),
                        ),
                      ]),
                      title: Text(a['name'] ?? ''),
                      subtitle: Text(
                          '${a['role'] ?? ''} • ${statusAr(a['status'])} • ${visibilityAr(a['visibility'])}'),
                      trailing: mine
                          ? PopupMenuButton<String>(
                              onSelected: (v) {
                                if (v == 'edit') _edit(context, a);
                                if (v == 'share') _share(context, a);
                                if (v == 'delete') {
                                  api
                                      .delete('/api/agents/${a['id']}')
                                      .then((_) => reload());
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                    value: 'edit',
                                    child: Text(t('الظهور والإعدادات'))),
                                PopupMenuItem(
                                    value: 'share', child: Text(t('مشاركة مع شخص'))),
                                PopupMenuItem(value: 'delete', child: Text(t('حذف'))),
                              ],
                            )
                          : null,
                    );
                  },
                ),
              ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _add(context),
          icon: const Icon(Icons.add),
          label: const Text('AI'),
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
                  DropdownMenuItem(value: 'api_key', child: Text(t('مفتاح API'))),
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
                  onChanged: (v) => setS(() =>
                      v == true ? selected.add(a['id']) : selected.remove(a['id'])),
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
      if (mounted) snack(context, '$e');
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
                          title: Text('${l['agent_name'] ?? ''} — ${l['action']}'),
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
      if (mounted) snack(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: secrets.isEmpty
            ? Center(
                child: Text(t('الخزنة فاضية، ضيف باسورد أو مفتاح API')))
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
                    return ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.key)),
                      title: Text(s['name']),
                      subtitle: Text(
                          '${s['kind']} • ${t('القيمة مخفية • بيستخدمه:')} ${names.isEmpty ? t('ولا حد') : names}'),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'log') _log(s);
                          if (v == 'delete') {
                            api.delete('/api/vault/${s['id']}').then((_) => load());
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(value: 'log', child: Text(t('سجل الاستخدام'))),
                          PopupMenuItem(value: 'delete', child: Text(t('حذف'))),
                        ],
                      ),
                    );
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
      if (mounted) snack(context, '$e');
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
                    return ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.schedule)),
                      title: Text(s['title'] ?? ''),
                      subtitle: Text(
                          '${s['text']}\n${s['run_at']}${s['repeat_minutes'] != null ? ' • ${t('كل')} ${s['repeat_minutes']} ${t('دقيقة')}' : ''} • ${s['enabled'] == 1 ? t('شغالة') : t('خلصت')}'),
                      isThreeLine: true,
                      trailing: IconButton(
                        icon: const Icon(Icons.delete),
                        onPressed: () =>
                            api.delete('/api/schedules/${s['id']}').then((_) => load()),
                      ),
                    );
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
      if (mounted) snack(context, '$e');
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
      final data =
          await api.get('/api/search?q=${Uri.encodeQueryComponent(q.text.trim())}');
      if (mounted) setState(() => results = data);
    } catch (e) {
      if (mounted) snack(context, '$e');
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
                      return ListTile(
                        leading: const Icon(Icons.message),
                        title: Text(m['sender_name'] ?? ''),
                        subtitle: Text(m['text'] ?? ''),
                      );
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
  const TasksPage({super.key, required this.conversations, required this.agents});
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
        'in_progress' || 'doing' => t('قيد التنفيذ'),
        _ => t('لسه ما بدأتش'),
      };

  Future<void> _setStatus(Map<dynamic, dynamic> task, String status) async {
    try {
      await api.patch('/api/tasks/${task['id']}',
          {'status': status, 'done': status == 'done'});
      load();
    } catch (e) {
      if (mounted) snack(context, '$e');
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
        'status': 'todo',
        if (convId != null) 'conversation_id': convId,
        if (agentId != null) 'assignee_agent_id': agentId,
        if (agentId != null) 'agent_id': agentId,
      });
      load();
    } catch (e) {
      if (mounted) snack(context, '$e');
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
                    return ListTile(
                      leading: Checkbox(
                        value: done,
                        onChanged: (v) =>
                            _setStatus(task, v == true ? 'done' : 'todo'),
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
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) => _setStatus(task, v),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                              value: 'todo', child: Text(t('لسه ما بدأتش'))),
                          PopupMenuItem(
                              value: 'in_progress',
                              child: Text(t('قيد التنفيذ'))),
                          PopupMenuItem(value: 'done', child: Text(t('خلصت'))),
                        ],
                      ),
                    );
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
      if (mounted) snack(context, '$e');
    }
  }

  Future<void> _markRead(Map<dynamic, dynamic> n) async {
    if (notifIsRead(n) || n['id'] == null) return;
    try {
      await api.post('/api/notifications/${n['id']}/read', {});
      await load();
      await widget.onChanged?.call();
    } catch (e) {
      if (mounted) snack(context, '$e');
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
      if (mounted) snack(context, '$e');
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
      if (mounted) snack(context, '$e');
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
            ListTile(title: Text(t('اللغة')), trailing: langButton()),
            Text('${t('الحساب')}: ${api.user?['name'] ?? ''} (${api.user?['email'] ?? ''})'),
            const SizedBox(height: 16),
            TextField(
              controller: server,
              decoration: InputDecoration(
                  labelText: t('عنوان السيرفر'),
                  helperText:
                      t('نفس الجهاز http://localhost:8790 — موبايل على نفس الشبكة حط IP الكمبيوتر، ومحاكي أندرويد 10.0.2.2'),
                  border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () async {
                api.baseUrl =
                    server.text.trim().replaceAll(RegExp(r'/$'), '');
                await api.save();
                if (context.mounted) {
                  snack(context, t('اتحفظ، اقفل التطبيق وافتحه عشان يتصل بالجديد'));
                }
              },
              child: Text(t('حفظ عنوان السيرفر')),
            ),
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
