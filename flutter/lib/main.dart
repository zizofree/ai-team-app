// فريق الـAI — تطبيق Flutter واحد لـ macOS وWindows وAndroid وiOS
// بيكلم نفس الـbackend: REST + WebSocket (/ws?token=...)
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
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
        icon: Icon(Icons.language),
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
  'خلصت': 'Done'};
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final p = await SharedPreferences.getInstance();
  langNotifier.value = p.getString('lang') ?? 'ar';
  runApp(AiTeamApp());
}

class AiTeamApp extends StatelessWidget {
  AiTeamApp({super.key});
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
            child: child ?? SizedBox.shrink(),
          ),
        ),
        home: BootPage(),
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
      _ => t('اللي يتعمله منشن بس'),
    };

class BootPage extends StatefulWidget {
  BootPage({super.key});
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
            context, MaterialPageRoute(builder: (_) => HomePage()));
        return;
      } catch (_) {
        api.token = null;
        await api.save();
      }
    }
    if (!mounted) return;
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => LoginPage()));
  }

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: Center(child: CircularProgressIndicator()));
}

class LoginPage extends StatefulWidget {
  LoginPage({super.key});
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
          context, MaterialPageRoute(builder: (_) => HomePage()));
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
            padding: EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(alignment: AlignmentDirectional.centerEnd, child: langButton()),
                  Icon(Icons.groups, size: 64, color: Colors.deepOrange),
                  SizedBox(height: 8),
                  Text(t('فريق الـAI'),
                      style: Theme.of(context).textTheme.headlineMedium),
                  Text(t('كل مساعدينك في شات واحد')),
                  SizedBox(height: 24),
                  if (register)
                    TextField(
                        controller: name,
                        decoration: InputDecoration(
                            labelText: t('الاسم'), border: OutlineInputBorder())),
                  if (register) SizedBox(height: 12),
                  TextField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                          labelText: t('الإيميل'), border: OutlineInputBorder())),
                  SizedBox(height: 12),
                  TextField(
                      controller: password,
                      obscureText: true,
                      onSubmitted: (_) => submit(),
                      decoration: InputDecoration(
                          labelText: t('الباسورد'), border: OutlineInputBorder())),
                  SizedBox(height: 12),
                  TextField(
                      controller: server,
                      decoration: InputDecoration(
                          labelText: t('عنوان السيرفر'),
                          helperText:
                              t('على نفس الجهاز: http://localhost:8790 — على الموبايل حط IP الكمبيوتر'),
                          border: OutlineInputBorder())),
                  if (error != null) ...[
                    SizedBox(height: 12),
                    Text(error!, style: TextStyle(color: Colors.red)),
                  ],
                  SizedBox(height: 16),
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
  HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;
  List<dynamic> conversations = [];
  List<dynamic> agents = [];
  WebSocketChannel? channel;
  final _events = StreamController<Map<String, dynamic>>.broadcast();

  @override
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
          if (e['type'] == 'presence' || e['type'] == 'message') load();
        } catch (_) {}
      }, onDone: () {
        // إعادة اتصال بعد 5 ثواني
        Future.delayed(Duration(seconds: 5), () {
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
      VaultPage(agents: agents),
      SchedulesPage(conversations: conversations),
      ApprovalsPage(),
      SearchPage(),
      SettingsPage(onLogout: () async {
        api.token = null;
        await api.save();
        if (!mounted) return;
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (_) => LoginPage()));
      }),
    ];
    final dests = [
      (Icons.chat, t('الشاتات')),
      (Icons.smart_toy, t('الـAI')),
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
          langButton(),
          IconButton(icon: Icon(Icons.refresh), onPressed: load),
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
              VerticalDivider(width: 1),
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
  ChatsPage(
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
              SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: template,
                decoration: InputDecoration(labelText: t('مين يرد؟')),
                items: [
                  for (final tmpl in ['mention', 'leader', 'executor_reviewer', 'all'])
                    DropdownMenuItem(value: tmpl, child: Text(templateAr(tmpl))),
                ],
                onChanged: (v) => setS(() => template = v ?? 'mention'),
              ),
              SizedBox(height: 12),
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

  @override
  Widget build(BuildContext context) => Scaffold(
        body: conversations.isEmpty
            ? Center(child: Text(t('مفيش محادثات لسه، اعمل أول محادثة')))
            : RefreshIndicator(
                onRefresh: reload,
                child: ListView.builder(
                  itemCount: conversations.length,
                  itemBuilder: (_, i) {
                    final cv = conversations[i];
                    return ListTile(
                      leading: CircleAvatar(child: Icon(Icons.group)),
                      title: Text(cv['title'] ?? t('محادثة')),
                      subtitle: Text(templateAr(cv['template'])),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => ChatPage(
                                  conversation: cv,
                                  agents: agents,
                                  events: events))),
                    );
                  },
                ),
              ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _newChat(context),
          icon: Icon(Icons.add),
          label: Text(t('محادثة')),
        ),
      );
}

class ChatPage extends StatefulWidget {
  final Map<String, dynamic> conversation;
  final List<dynamic> agents;
  final Stream<Map<String, dynamic>> events;
  ChatPage(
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

  @override
  void _langChanged() { if (mounted) setState(() {}); }
  @override
  void initState() {
    super.initState();
    langNotifier.addListener(_langChanged);
    load();
    sub = widget.events.listen((e) {
      if (e['conversation_id'] != convId) return;
      if (e['type'] == 'message') {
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
      appBar: AppBar(title: Text(widget.conversation['title'] ?? t('محادثة'))),
      body: Column(children: [
        Expanded(
          child: ListView.builder(
            controller: scroll,
            padding: EdgeInsets.all(12),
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
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(typing,
                      style: TextStyle(fontStyle: FontStyle.italic)))),
        if (suggestions.isNotEmpty)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final a in suggestions)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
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
            padding: EdgeInsets.all(8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: input,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => send(),
                  decoration: InputDecoration(
                      hintText: t('اكتب رسالة… استخدم @ لمنشن AI'),
                      border: OutlineInputBorder()),
                ),
              ),
              SizedBox(width: 8),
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
        margin: EdgeInsets.symmetric(vertical: 4),
        padding: EdgeInsets.all(10),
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
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          SizedBox(height: 2),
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
  AgentsPage({super.key, required this.agents, required this.reload});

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
              SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: type,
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
                SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: provider,
                  decoration: InputDecoration(labelText: t('المزود')),
                  items: [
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
                SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  value: secretId,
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
              SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: visibility,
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
              value: visibility,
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
            SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: permission,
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
                        CircleAvatar(child: Icon(Icons.smart_toy)),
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
          icon: Icon(Icons.add),
          label: Text('AI'),
        ),
      );
}

// ---------- الخزنة ----------
class VaultPage extends StatefulWidget {
  final List<dynamic> agents;
  VaultPage({super.key, required this.agents});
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
              SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: kind,
                decoration: InputDecoration(labelText: t('النوع')),
                items: [
                  DropdownMenuItem(value: 'password', child: Text(t('باسورد'))),
                  DropdownMenuItem(value: 'api_key', child: Text(t('مفتاح API'))),
                  DropdownMenuItem(value: 'token', child: Text(t('توكن'))),
                ],
                onChanged: (v) => setS(() => kind = v ?? 'password'),
              ),
              SizedBox(height: 12),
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
                      leading: CircleAvatar(child: Icon(Icons.key)),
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
          icon: Icon(Icons.add),
          label: Text(t('سر')),
        ),
      );
}

// ---------- الجدولة ----------
class SchedulesPage extends StatefulWidget {
  final List<dynamic> conversations;
  SchedulesPage({super.key, required this.conversations});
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
    DateTime when = DateTime.now().add(Duration(hours: 1));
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
              SizedBox(height: 12),
              DropdownButtonFormField<int>(
                value: convId,
                decoration: InputDecoration(labelText: t('المحادثة')),
                items: [
                  for (final cv in widget.conversations)
                    DropdownMenuItem(
                        value: cv['id'] as int, child: Text(cv['title'] ?? '')),
                ],
                onChanged: (v) => setS(() => convId = v ?? convId),
              ),
              SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${t('الوقت')}: ${when.toLocal()}'),
                trailing: Icon(Icons.calendar_month),
                onTap: () async {
                  final d = await showDatePicker(
                      context: c,
                      initialDate: when,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(Duration(days: 365)));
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
                      leading: CircleAvatar(child: Icon(Icons.schedule)),
                      title: Text(s['title'] ?? ''),
                      subtitle: Text(
                          '${s['text']}\n${s['run_at']}${s['repeat_minutes'] != null ? ' • ${t('كل')} ${s['repeat_minutes']} ${t('دقيقة')}' : ''} • ${s['enabled'] == 1 ? t('شغالة') : t('خلصت')}'),
                      isThreeLine: true,
                      trailing: IconButton(
                        icon: Icon(Icons.delete),
                        onPressed: () =>
                            api.delete('/api/schedules/${s['id']}').then((_) => load()),
                      ),
                    );
                  },
                ),
              ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _add,
          icon: Icon(Icons.add),
          label: Text(t('مهمة')),
        ),
      );
}

// ---------- الموافقات ----------
class ApprovalsPage extends StatefulWidget {
  ApprovalsPage({super.key});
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
                      margin: EdgeInsets.all(8),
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
                                SizedBox(width: 8),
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
  SearchPage({super.key});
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
            padding: EdgeInsets.all(12),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: q,
                  onSubmitted: (_) => search(),
                  decoration: InputDecoration(
                      hintText: t('ابحث في كل الرسائل…'),
                      border: OutlineInputBorder()),
                ),
              ),
              SizedBox(width: 8),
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
                        leading: Icon(Icons.message),
                        title: Text(m['sender_name'] ?? ''),
                        subtitle: Text(m['text'] ?? ''),
                      );
                    },
                  ),
          ),
        ]),
      );
}

// ---------- الإعدادات ----------
class SettingsPage extends StatefulWidget {
  final Future<void> Function() onLogout;
  SettingsPage({super.key, required this.onLogout});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final server = TextEditingController(text: api.baseUrl);
  List<dynamic> activity = [];

  @override
  void initState() {
    super.initState();
    _loadActivity();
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
          padding: EdgeInsets.all(16),
          children: [
            ListTile(title: Text(t('اللغة')), trailing: langButton()),
            Text('${t('الحساب')}: ${api.user?['name'] ?? ''} (${api.user?['email'] ?? ''})'),
            SizedBox(height: 16),
            TextField(
              controller: server,
              decoration: InputDecoration(
                  labelText: t('عنوان السيرفر'),
                  helperText:
                      t('نفس الجهاز http://localhost:8790 — موبايل على نفس الشبكة حط IP الكمبيوتر، ومحاكي أندرويد 10.0.2.2'),
                  border: OutlineInputBorder()),
            ),
            SizedBox(height: 8),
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
            SizedBox(height: 24),
            OutlinedButton(
                onPressed: widget.onLogout, child: Text(t('تسجيل خروج'))),
            SizedBox(height: 24),
            Text(t('سجل النشاط'),
                style: Theme.of(context).textTheme.titleMedium),
            for (final a in activity)
              ListTile(
                dense: true,
                leading: Icon(Icons.history),
                title: Text(a['text'] ?? ''),
                subtitle: Text(a['created_at'] ?? ''),
              ),
          ],
        ),
      );
}
