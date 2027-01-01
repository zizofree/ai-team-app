// فريق الـAI — تطبيق Flutter واحد لـ macOS وWindows وAndroid وiOS
// بيكلم نفس الـbackend: REST + WebSocket (/ws?token=...)
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

void main() => runApp(const AiTeamApp());

class AiTeamApp extends StatelessWidget {
  const AiTeamApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'فريق الـAI',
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
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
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
          (data is Map && data['error'] != null) ? data['error'] : 'خطأ ${r.statusCode}');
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
      'online' => 'متصل',
      'busy' => 'بيشتغل',
      _ => 'غير متصل',
    };
Color statusColor(String? s) => switch (s) {
      'online' => Colors.green,
      'busy' => Colors.orange,
      _ => Colors.grey,
    };
String visibilityAr(String? v) => switch (v) {
      'team' => 'ظاهر للفريق كله',
      'shared' => 'مشترك مع ناس معينة',
      _ => 'خاص بيا بس',
    };
String templateAr(String? t) => switch (t) {
      'leader' => 'قائد يوزع الشغل',
      'executor_reviewer' => 'منفذ ومراجع',
      'all' => 'الكل يرد',
      _ => 'اللي يتعمله منشن بس',
    };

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
                  const Icon(Icons.groups, size: 64, color: Colors.deepOrange),
                  const SizedBox(height: 8),
                  Text('فريق الـAI',
                      style: Theme.of(context).textTheme.headlineMedium),
                  const Text('كل مساعدينك في شات واحد'),
                  const SizedBox(height: 24),
                  if (register)
                    TextField(
                        controller: name,
                        decoration: const InputDecoration(
                            labelText: 'الاسم', border: OutlineInputBorder())),
                  if (register) const SizedBox(height: 12),
                  TextField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                          labelText: 'الإيميل', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextField(
                      controller: password,
                      obscureText: true,
                      onSubmitted: (_) => submit(),
                      decoration: const InputDecoration(
                          labelText: 'الباسورد', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextField(
                      controller: server,
                      decoration: const InputDecoration(
                          labelText: 'عنوان السيرفر',
                          helperText:
                              'على نفس الجهاز: http://localhost:8790 — على الموبايل حط IP الكمبيوتر',
                          border: OutlineInputBorder())),
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    Text(error!, style: const TextStyle(color: Colors.red)),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                      onPressed: busy ? null : submit,
                      child: Text(register ? 'إنشاء حساب' : 'دخول')),
                  TextButton(
                      onPressed: () => setState(() => register = !register),
                      child: Text(register
                          ? 'عندي حساب، دخول'
                          : 'معنديش حساب، إنشاء حساب')),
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
  WebSocketChannel? channel;
  final _events = StreamController<Map<String, dynamic>>.broadcast();

  @override
  void initState() {
    super.initState();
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
  }

  @override
  void dispose() {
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
      const ApprovalsPage(),
      const SearchPage(),
      SettingsPage(onLogout: () async {
        api.token = null;
        await api.save();
        if (!mounted) return;
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (_) => const LoginPage()));
      }),
    ];
    final dests = const [
      (Icons.chat, 'الشاتات'),
      (Icons.smart_toy, 'الـAI'),
      (Icons.lock, 'الخزنة'),
      (Icons.schedule, 'الجدولة'),
      (Icons.verified, 'الموافقات'),
      (Icons.search, 'بحث'),
      (Icons.settings, 'الإعدادات'),
    ];
    final wide = MediaQuery.of(context).size.width >= 800;
    return Scaffold(
      appBar: AppBar(
        title: Text('فريق الـAI — ${api.user?['name'] ?? ''}'),
        actions: [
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
          title: const Text('محادثة جديدة'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: title,
                  decoration: const InputDecoration(labelText: 'اسم المحادثة')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: template,
                decoration: const InputDecoration(labelText: 'مين يرد؟'),
                items: [
                  for (final t in ['mention', 'leader', 'executor_reviewer', 'all'])
                    DropdownMenuItem(value: t, child: Text(templateAr(t))),
                ],
                onChanged: (v) => setS(() => template = v ?? 'mention'),
              ),
              const SizedBox(height: 12),
              const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text('اختار الـAI اللي في المحادثة')),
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
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('إنشاء')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await api.post('/api/conversations', {
        'title': title.text.trim().isEmpty ? 'محادثة' : title.text.trim(),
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
            ? const Center(child: Text('مفيش محادثات لسه، اعمل أول محادثة'))
            : RefreshIndicator(
                onRefresh: reload,
                child: ListView.builder(
                  itemCount: conversations.length,
                  itemBuilder: (_, i) {
                    final cv = conversations[i];
                    return ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.group)),
                      title: Text(cv['title'] ?? 'محادثة'),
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
          icon: const Icon(Icons.add),
          label: const Text('محادثة'),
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

  @override
  void initState() {
    super.initState();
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
        setState(() => typing = '${e['agent_name']} بيكتب…');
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
    sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mentionQuery = () {
      final t = input.text;
      final i = t.lastIndexOf('@');
      if (i < 0 || t.substring(i).contains(' ')) return null;
      return t.substring(i + 1);
    }();
    final suggestions = mentionQuery == null
        ? <dynamic>[]
        : widget.agents
            .where((a) => (a['name'] as String).contains(mentionQuery))
            .toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.conversation['title'] ?? 'محادثة')),
      body: Column(children: [
        Expanded(
          child: ListView.builder(
            controller: scroll,
            padding: const EdgeInsets.all(12),
            itemCount: messages.length + (streaming.isNotEmpty ? 1 : 0),
            itemBuilder: (_, i) {
              if (i == messages.length) {
                return _bubble(context, 'بيرد دلوقتي…', streaming, false);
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
                        final t = input.text;
                        input.text =
                            '${t.substring(0, t.lastIndexOf('@'))}@${a['name']} ';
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
                  decoration: const InputDecoration(
                      hintText: 'اكتب رسالة… استخدم @ لمنشن AI',
                      border: OutlineInputBorder()),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: send, child: const Text('إرسال')),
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
          title: const Text('إضافة AI'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'الاسم')),
              TextField(
                  controller: role,
                  decoration: const InputDecoration(
                      labelText: 'الدور (قائد، منفذ، مراجع…)')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: type,
                decoration: const InputDecoration(labelText: 'النوع'),
                items: const [
                  DropdownMenuItem(value: 'demo', child: Text('تجريبي')),
                  DropdownMenuItem(
                      value: 'api', child: Text('نموذج API (رد فوري)')),
                  DropdownMenuItem(
                      value: 'bridge',
                      child: Text('Agent صاحب حساب (Muse/Instinct)')),
                ],
                onChanged: (v) => setS(() => type = v ?? 'demo'),
              ),
              if (type == 'api') ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: provider,
                  decoration: const InputDecoration(labelText: 'المزود'),
                  items: const [
                    DropdownMenuItem(value: 'openai', child: Text('OpenAI / ChatGPT')),
                    DropdownMenuItem(value: 'claude', child: Text('Claude')),
                    DropdownMenuItem(value: 'gemini', child: Text('Gemini')),
                  ],
                  onChanged: (v) => setS(() => provider = v ?? 'openai'),
                ),
                TextField(
                    controller: model,
                    decoration: const InputDecoration(
                        labelText: 'اسم النموذج (اختياري)')),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  value: secretId,
                  decoration: const InputDecoration(
                      labelText: 'مفتاح API من الخزنة'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('من غير مفتاح')),
                    for (final s in secrets)
                      DropdownMenuItem(value: s['id'] as int, child: Text(s['name'])),
                  ],
                  onChanged: (v) => setS(() => secretId = v),
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: visibility,
                decoration: const InputDecoration(labelText: 'مين يشوفه؟'),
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
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('إضافة')),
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
            title: const Text('رسالة التوصيل'),
            content: SelectableText(a['connect_message']),
            actions: [
              FilledButton(
                  onPressed: () => Navigator.pop(c), child: const Text('تمام')),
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
          title: Text('إعدادات ${a['name']}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: visibility,
              decoration: const InputDecoration(labelText: 'مين يشوفه؟'),
              items: [
                for (final v in ['private', 'shared', 'team'])
                  DropdownMenuItem(value: v, child: Text(visibilityAr(v))),
              ],
              onChanged: (v) => setS(() => visibility = v ?? 'private'),
            ),
            SwitchListTile(
              title: const Text('مفعّل'),
              value: enabled,
              onChanged: (v) => setS(() => enabled = v),
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('حفظ')),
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
          title: Text('مشاركة ${a['name']}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: email,
                decoration:
                    const InputDecoration(labelText: 'إيميل الشخص')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: permission,
              decoration: const InputDecoration(labelText: 'الصلاحية'),
              items: const [
                DropdownMenuItem(value: 'view', child: Text('يشوف بس')),
                DropdownMenuItem(value: 'chat', child: Text('يشوف ويكلم')),
                DropdownMenuItem(
                    value: 'task', child: Text('يشوف ويكلم ويكلّف بمهام')),
              ],
              onChanged: (v) => setS(() => permission = v ?? 'chat'),
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('مشاركة')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await api.post('/api/agents/${a['id']}/share',
          {'email': email.text.trim(), 'permission': permission});
      await reload();
      if (context.mounted) snack(context, 'تمت المشاركة');
    } catch (e) {
      if (context.mounted) snack(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: agents.isEmpty
            ? const Center(child: Text('مفيش AI لسه، ضيف أول واحد'))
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
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                    value: 'edit',
                                    child: Text('الظهور والإعدادات')),
                                PopupMenuItem(
                                    value: 'share', child: Text('مشاركة مع شخص')),
                                PopupMenuItem(value: 'delete', child: Text('حذف')),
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
          title: const Text('سر جديد في الخزنة'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: name,
                  decoration: const InputDecoration(
                      labelText: 'اسم السر (مفتاح OpenAI، باسورد الموقع…)')),
              TextField(
                  controller: value,
                  obscureText: true,
                  decoration: const InputDecoration(
                      labelText: 'القيمة (هتتخفى بعد الحفظ)')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: kind,
                decoration: const InputDecoration(labelText: 'النوع'),
                items: const [
                  DropdownMenuItem(value: 'password', child: Text('باسورد')),
                  DropdownMenuItem(value: 'api_key', child: Text('مفتاح API')),
                  DropdownMenuItem(value: 'token', child: Text('توكن')),
                ],
                onChanged: (v) => setS(() => kind = v ?? 'password'),
              ),
              const SizedBox(height: 12),
              const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text('مين من الـAI يقدر يستخدمه؟')),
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
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('حفظ مشفر')),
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
          title: Text('سجل استخدام ${s['name']}'),
          content: SizedBox(
            width: 400,
            child: (data as List).isEmpty
                ? const Text('لسه ما استخدمش')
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
                onPressed: () => Navigator.pop(c), child: const Text('تمام')),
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
            ? const Center(
                child: Text('الخزنة فاضية، ضيف باسورد أو مفتاح API'))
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
                        .join('، ');
                    return ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.key)),
                      title: Text(s['name']),
                      subtitle: Text(
                          '${s['kind']} • القيمة مخفية • بيستخدمه: ${names.isEmpty ? 'ولا حد' : names}'),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'log') _log(s);
                          if (v == 'delete') {
                            api.delete('/api/vault/${s['id']}').then((_) => load());
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'log', child: Text('سجل الاستخدام')),
                          PopupMenuItem(value: 'delete', child: Text('حذف')),
                        ],
                      ),
                    );
                  },
                ),
              ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _add,
          icon: const Icon(Icons.add),
          label: const Text('سر'),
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
      snack(context, 'اعمل محادثة الأول');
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
          title: const Text('مهمة مجدولة'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: title,
                  decoration: const InputDecoration(labelText: 'عنوان المهمة')),
              TextField(
                  controller: text,
                  maxLines: 3,
                  decoration: const InputDecoration(
                      labelText: 'الرسالة اللي هتتبعت للفريق')),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                value: convId,
                decoration: const InputDecoration(labelText: 'المحادثة'),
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
                title: Text('الوقت: ${when.toLocal()}'),
                trailing: const Icon(Icons.calendar_month),
                onTap: () async {
                  final d = await showDatePicker(
                      context: c,
                      initialDate: when,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)));
                  if (d == null || !c.mounted) return;
                  final t = await showTimePicker(
                      context: c, initialTime: TimeOfDay.fromDateTime(when));
                  if (t == null) return;
                  setS(() => when =
                      DateTime(d.year, d.month, d.day, t.hour, t.minute));
                },
              ),
              TextField(
                  controller: repeat,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'تكرار كل كام دقيقة؟ (فاضي = مرة واحدة)')),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('جدولة')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await api.post('/api/schedules', {
        'title': title.text.trim().isEmpty ? 'مهمة' : title.text.trim(),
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
            ? const Center(child: Text('مفيش مهام مجدولة'))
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
                          '${s['text']}\n${s['run_at']}${s['repeat_minutes'] != null ? ' • كل ${s['repeat_minutes']} دقيقة' : ''} • ${s['enabled'] == 1 ? 'شغالة' : 'خلصت'}'),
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
          label: const Text('مهمة'),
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
            ? const Center(child: Text('مفيش طلبات موافقة'))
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
                            '${a['detail'] ?? ''}\nالحالة: ${a['status']}'),
                        isThreeLine: true,
                        trailing: pending
                            ? Row(mainAxisSize: MainAxisSize.min, children: [
                                FilledButton(
                                    onPressed: () =>
                                        decide(a['id'], 'approved'),
                                    child: const Text('موافقة')),
                                const SizedBox(width: 8),
                                OutlinedButton(
                                    onPressed: () =>
                                        decide(a['id'], 'rejected'),
                                    child: const Text('رفض')),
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
                  decoration: const InputDecoration(
                      hintText: 'ابحث في كل الرسائل…',
                      border: OutlineInputBorder()),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: search, child: const Text('بحث')),
            ]),
          ),
          Expanded(
            child: results.isEmpty
                ? const Center(child: Text('مفيش نتائج'))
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

// ---------- الإعدادات ----------
class SettingsPage extends StatefulWidget {
  final Future<void> Function() onLogout;
  const SettingsPage({super.key, required this.onLogout});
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
          padding: const EdgeInsets.all(16),
          children: [
            Text('الحساب: ${api.user?['name'] ?? ''} (${api.user?['email'] ?? ''})'),
            const SizedBox(height: 16),
            TextField(
              controller: server,
              decoration: const InputDecoration(
                  labelText: 'عنوان السيرفر',
                  helperText:
                      'نفس الجهاز http://localhost:8790 — موبايل على نفس الشبكة حط IP الكمبيوتر، ومحاكي أندرويد 10.0.2.2',
                  border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () async {
                api.baseUrl =
                    server.text.trim().replaceAll(RegExp(r'/$'), '');
                await api.save();
                if (context.mounted) {
                  snack(context, 'اتحفظ، اقفل التطبيق وافتحه عشان يتصل بالجديد');
                }
              },
              child: const Text('حفظ عنوان السيرفر'),
            ),
            const SizedBox(height: 24),
            OutlinedButton(
                onPressed: widget.onLogout, child: const Text('تسجيل خروج')),
            const SizedBox(height: 24),
            Text('سجل النشاط',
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
