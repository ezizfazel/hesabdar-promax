// گفتگو با مشتری‌های سایت. سرور آن افزونه‌ی «گفتگوی پرومکس» است و با همین ورود اپ کار می‌کند.
import 'dart:async';
import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'chat_alert.dart';
import 'chat_extras.dart';
import 'chat_visitors.dart';
import 'chat_voice.dart';
import 'main.dart' show PromaxColors, serverUrl;

const String _chatEnv = String.fromEnvironment('CHAT_URL');
final Uri chatUrl = Uri.parse(_chatEnv.isNotEmpty ? _chatEnv : Uri.parse(serverUrl).resolve('/wp-content/plugins/promax-chat/api.php').toString());

String faDigits(Object v) => v.toString().replaceAllMapped(RegExp(r'\d'), (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)]);
String _two(int n) => n.toString().padLeft(2, '0');
String chatKey() {
  final r = Random.secure();
  return List.generate(20, (_) => '0123456789abcdef'[r.nextInt(16)]).join();
}

DateTime _at(int t) => DateTime.fromMillisecondsSinceEpoch(t * 1000);
String chatClock(int t) => faDigits('${_two(_at(t).hour)}:${_two(_at(t).minute)}');
String _day(int t) {
  final d = _at(t), n = DateTime.now();
  final diff = DateTime(n.year, n.month, n.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (diff == 0) return 'امروز';
  if (diff == 1) return 'دیروز';
  final j = Jalali.fromDateTime(d);
  return faDigits('${j.day} ${j.formatter.mN}');
}

String chatAgo(int t) {
  final s = DateTime.now().difference(_at(t)).inSeconds;
  if (s < 60) return 'الان';
  if (s < 3600) return faDigits('${s ~/ 60} دقیقه');
  if (s < 86400) return faDigits('${s ~/ 3600} ساعت');
  return _day(t);
}

String chatTitle(Map c) {
  final n = (c['name'] ?? '').toString(), p = (c['phone'] ?? '').toString();
  return n.isNotEmpty ? n : (p.isNotEmpty ? faDigits(p) : 'مهمان ${faDigits(c['id'])}');
}

String _fileUrl(Map meta) => chatUrl.replace(queryParameters: {'f': '${meta['k']}'}).toString();
Future<void> _open(String url) async {
  final u = Uri.tryParse(url);
  if (u != null && const ['http', 'https', 'tel'].contains(u.scheme)) await launchUrl(u, mode: LaunchMode.externalApplication);
}

/// تکرار منظم درخواست، فقط وقتی اپ جلوی چشم کاربر است.
mixin _Polling<T extends StatefulWidget> on State<T> implements WidgetsBindingObserver {
  Timer? _timer;
  bool _awake = true;
  Future<bool> tick();
  Duration get every => const Duration(seconds: 5);

  void startPolling() {
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  Future<void> refresh() async {
    _timer?.cancel();
    final ok = await tick();
    if (!mounted || !_awake) return;
    _timer?.cancel();
    _timer = Timer(ok ? every : const Duration(seconds: 12), refresh);
  }

  void stopPolling() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _awake = state == AppLifecycleState.resumed;
    _awake ? refresh() : _timer?.cancel();
  }
}

class ChatListScreen extends StatefulWidget {
  final ValueChanged<int>? onUnread;
  const ChatListScreen({super.key, this.onUnread});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> with WidgetsBindingObserver, _Polling {
  final _q = TextEditingController();
  Timer? _debounce;
  String _filter = 'open', _mode = 'auto';
  List<dynamic>? _list;
  Map<String, dynamic> _n = {};
  String? _error;
  int _seq = 0;
  Map<String, dynamic>? _me;
  bool _inChat = false;
  List<dynamic>? _vis;

  @override
  void initState() {
    super.initState();
    startPolling();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    stopPolling();
    super.dispose();
  }

  @override
  Future<bool> tick() async {
    if (_inChat) return true;
    final n = ++_seq;
    final d = await Api.chat(chatUrl, {'a': 'o_poll', 'f': _filter, 'q': _q.text});
    if (!mounted || n != _seq) return true;
    setState(() {
      if (d['ok'] == true) {
        _error = null;
        _list = d['list'] as List;
        _n = Map<String, dynamic>.from(d['n'] as Map);
        _mode = '${d['mode']}';
        _me = Map<String, dynamic>.from(d['me'] as Map);
      } else {
        _error = '${d['msg'] ?? 'مشکلی پیش آمد.'}';
      }
    });
    if (_filter == 'vis') {
      final v = await Api.chat(chatUrl, {'a': 'o_vis'});
      if (!mounted || n != _seq) return true;
      if (v['ok'] == true) setState(() => _vis = v['list'] as List);
    }
    if (d['ok'] == true) widget.onUnread?.call(_n['un'] as int? ?? 0);
    return d['ok'] == true;
  }

  Future<void> _openChat(Map c) async {
    _inChat = true;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(id: c['id'] as int, title: chatTitle(c))));
    _inChat = false;
    if (mounted) refresh();
  }

  Future<void> _openVisitor(Map v) async {
    if ((v['chat'] as int) > 0) return _openChat({'id': v['chat'], 'name': v['name'], 'phone': ''});
    _inChat = true;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => VisitorScreen(visitor: v, open: _open)));
    _inChat = false;
    if (mounted) refresh();
  }

  Future<void> _setMode(String m) async {
    setState(() => _mode = m);
    final d = await Api.chat(chatUrl, {'a': 'o_mode', 'mode': m});
    if (d['ok'] != true && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${d['msg']}')));
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    const modes = {'auto': 'طبق ساعت کاری', 'on': 'آنلاین', 'off': 'آفلاین'};
    const tabs = {'vis': 'در سایت', 'open': 'باز', 'un': 'بی‌جواب', 'mine': 'مال من', 'closed': 'بسته', 'blocked': 'مسدود'};
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(
            children: [
              Semantics(
                button: true,
                label: 'پروفایل من',
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _me == null
                      ? null
                      : () async {
                          final v = await Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(builder: (_) => ChatProfileScreen(me: _me!)));
                          if (v != null && mounted) setState(() => _me = v);
                        },
                  child: StaffAvatar(fileKey: '${_me?['av'] ?? ''}', name: '${_me?['name'] ?? ''}', radius: 24),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _q,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(hintText: 'نام، موبایل، متن', prefixIcon: Icon(Icons.search_rounded), isDense: true),
                  onChanged: (_) {
                    _debounce?.cancel();
                    _debounce = Timer(const Duration(milliseconds: 400), refresh);
                  },
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                tooltip: 'وضعیت آنلاین بودن',
                initialValue: _mode,
                onSelected: _setMode,
                itemBuilder: (_) => [for (final m in modes.entries) PopupMenuItem(value: m.key, child: Text(m.value))],
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: PromaxColors.fieldBorder)),
                  child: Row(children: [
                    Icon(Icons.circle, size: 10, color: _mode == 'off' ? PromaxColors.textMuted : PromaxColors.greenAction),
                    const SizedBox(width: 6),
                    Text(_mode == 'auto' ? 'خودکار' : modes[_mode] ?? '', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 60,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            children: [
              for (final t in tabs.entries)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    label: Text((t.key == 'un' || t.key == 'vis') && (_n[t.key] ?? 0) > 0 ? '${t.value} ${faDigits(_n[t.key])}' : t.value),
                    selected: _filter == t.key,
                    showCheckmark: false,
                    onSelected: (_) {
                      setState(() {
                        _filter = t.key;
                        _list = null;
                      });
                      refresh();
                    },
                  ),
                ),
            ],
          ),
        ),
        if (_error != null && _list != null) _ErrorBar(_error!),
        Expanded(child: _body()),
      ],
    );
  }

  Widget _body() {
    final l = _filter == 'vis' ? _vis : _list;
    if (l == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, height: 1.8)),
                  const SizedBox(height: 12),
                  OutlinedButton(onPressed: refresh, child: const Text('دوباره امتحان کن')),
                ]),
              ),
            );
    }
    return RefreshIndicator(
      onRefresh: refresh,
      child: l.isEmpty
          ? ListView(children: [
              Padding(
                padding: const EdgeInsets.all(40),
                child: Text(
                  _q.text.isNotEmpty ? 'چیزی پیدا نشد.' : _filter == 'vis' ? 'الان کسی در سایت نیست.' : (_filter == 'open' ? 'هنوز گفتگویی نیست. وقتی مشتری پیام بدهد اینجا می‌آید.' : 'اینجا خالی است.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: PromaxColors.textMuted, height: 1.9),
                ),
              )
            ])
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              itemCount: l.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) => _filter == 'vis' ? VisitorTile(v: l[i] as Map, onTap: () => _openVisitor(l[i] as Map)) : _tile(l[i] as Map),
            ),
    );
  }

  Widget _tile(Map c) {
    final un = c['un'] as int? ?? 0, last = c['last'] as List?;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openChat(c),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Stack(children: [
              CircleAvatar(radius: 23, backgroundColor: const Color(0xFFE8EFFE), child: Text(chatTitle(c).characters.first, style: const TextStyle(color: PromaxColors.blueAction, fontWeight: FontWeight.bold, fontSize: 17))),
              if (c['on'] == true)
                Positioned(
                  bottom: 0,
                  left: 0,
                  child: Semantics(
                    label: 'الان در سایت است',
                    child: Container(width: 14, height: 14, decoration: BoxDecoration(color: PromaxColors.greenAction, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2))),
                  ),
                ),
            ]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  if (c['pin'] == true) const Padding(padding: EdgeInsetsDirectional.only(end: 4), child: Icon(Icons.push_pin_rounded, size: 15, color: PromaxColors.blueAction)),
                  Expanded(child: Text(chatTitle(c), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5))),
                  Text(chatAgo(c['at'] as int), style: const TextStyle(fontSize: 12, color: PromaxColors.textMuted)),
                ]),
                const SizedBox(height: 4),
                Row(children: [
                  Expanded(
                    child: EmojiText(
                      last == null ? '' : '${last[0] == 'o' ? 'شما: ' : ''}${last[1]}',
                      maxLines: 1,
                      style: TextStyle(fontSize: 13, color: un > 0 ? PromaxColors.textMain : PromaxColors.textMuted, fontWeight: un > 0 ? FontWeight.w600 : FontWeight.normal),
                    ),
                  ),
                  if (un > 0) Badge(backgroundColor: PromaxColors.alertText, label: Text(faDigits(un), style: const TextStyle(fontSize: 12))),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ErrorBar extends StatelessWidget {
  final String text;
  const _ErrorBar(this.text);
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: PromaxColors.alertBg,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text(text, style: const TextStyle(fontSize: 13, color: Color(0xFF991B1B))),
      );
}

class ChatScreen extends StatefulWidget {
  final int id;
  final String title;
  const ChatScreen({super.key, required this.id, required this.title});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _Pending {
  final String key, text;
  final bool note;
  final List<int>? file;
  String? error;
  final Map? re;
  final int sec;
  final String name;
  final int at = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  _Pending(this.key, this.text, {this.note = false, this.file, this.re, this.sec = 0, this.name = 'photo.jpg'});
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver, _Polling {
  final _t = TextEditingController();
  final _msgs = <int, Map>{};
  final _pend = <_Pending>[];
  List<dynamic> _canned = [], _my = [], _ops = [];
  Map? _chat, _reply, _editing;
  final _focus = FocusNode();
  int _rv = -1;
  bool _boss = false, _emoji = false, _rec = false;
  String? _error, _me;
  bool _note = false, _more = true, _loadingMore = false;
  DateTime _typed = DateTime(2000);
  bool _typing = false;

  int get _last => _msgs.isEmpty ? 0 : _msgs.keys.reduce(max);

  @override
  Duration get every => const Duration(seconds: 4);

  @override
  void initState() {
    super.initState();
    ChatAlert.openChat = widget.id;
    startPolling();
  }

  @override
  void dispose() {
    ChatAlert.openChat = 0;
    VoicePlayer.instance.stop();
    _t.dispose();
    _focus.dispose();
    stopPolling();
    super.dispose();
  }

  @override
  Future<bool> tick() async {
    final d = await Api.chat(chatUrl, {'a': 'o_poll', 'f': 'un', 'id': widget.id, 'after': _last, 'rv': _rv, if (_canned.isEmpty) 'first': 1, if (_typing) 'typing': 1});
    _typing = false;
    if (!mounted) return true;
    setState(() {
      _error = d['ok'] == true ? null : '${d['msg']}';
      if (d['ok'] != true) return;
      if (d['canned'] is List) {
        _canned = d['canned'] as List;
        _my = d['my'] as List? ?? [];
      }
      _ops = d['ops'] as List? ?? [];
      _me = (d['me'] as Map?)?['k']?.toString();
      _boss = (d['me'] as Map?)?['boss'] == true;
      _eat(d);
    });
    return d['ok'] == true;
  }

  void _eat(Map d) {
    if (d['chat'] is Map) _chat = d['chat'] as Map;
    for (final m in (d['msgs'] as List? ?? [])) {
      _msgs[(m as Map)['id'] as int] = m;
      _pend.removeWhere((p) => p.key == m['key']);
    }
    for (final m in (d['chg'] as List? ?? [])) {
      if (_msgs.containsKey((m as Map)['id'])) _msgs[m['id'] as int] = m;
    }
    _rv = max(_rv, d['rv'] as int? ?? -1);
  }

  Future<void> _older() async {
    if (_loadingMore || !_more || _msgs.length < 60) return;
    _loadingMore = true;
    final d = await Api.chat(chatUrl, {'a': 'o_more', 'id': widget.id, 'before': _msgs.keys.reduce(min)});
    _loadingMore = false;
    if (!mounted || d['ok'] != true) return;
    setState(() {
      _more = (d['msgs'] as List).length >= 60;
      for (final m in d['msgs'] as List) {
        _msgs[(m as Map)['id'] as int] = m;
      }
    });
  }

  void _send() {
    final x = _t.text.trim();
    if (x.isEmpty) return;
    if (_editing != null) {
      _saveEdit(x);
      return;
    }
    final p = _Pending(chatKey(), x, note: _note, re: _reply);
    setState(() {
      _t.clear();
      _typing = false;
      _note = false;
      _reply = null;
      _pend.add(p);
    });
    _go(p);
  }

  Future<void> _go(_Pending p) async {
    setState(() => p.error = null);
    // با همان کلید فرستاده می‌شود؛ اگر بار اول رسیده باشد پیام دوم ساخته نمی‌شود.
    final d = p.file != null
        ? await Api.chat(chatUrl, {'a': 'o_upload', 'id': widget.id, 'key': p.key, 'sec': p.sec, 're': p.re?['id'] ?? 0, 'after': _last, 'rv': _rv}, file: p.file, fileName: p.name)
        : await Api.chat(chatUrl, {'a': 'o_send', 'id': widget.id, 'text': p.text, 'key': p.key, 'note': p.note ? 1 : 0, 're': p.re?['id'] ?? 0, 'after': _last, 'rv': _rv});
    if (!mounted) return;
    setState(() {
      if (d['ok'] == true) {
        _pend.remove(p);
        _eat(d);
      } else {
        p.error = '${d['msg']}';
      }
    });
  }

  Future<void> _saveEdit(String x) async {
    final m = _editing!;
    if (x == m['text'] || await _act('o_edit', m, {'text': x})) {
      if (!mounted) return;
      setState(() {
        _editing = null;
        _t.clear();
      });
    }
  }

  Future<bool> _act(String a, Map m, [Map<String, dynamic> x = const {}]) async {
    final d = await Api.chat(chatUrl, {'a': a, 'id': widget.id, 'mid': m['id'], 'after': _last, 'rv': _rv, ...x});
    if (!mounted) return false;
    if (d['ok'] == true) {
      setState(() => _eat(d));
      return true;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${d['msg']}')));
    return false;
  }

  void _startReply(Map m) {
    setState(() {
      if (_editing != null) _t.clear();
      _editing = null;
      _reply = m;
      if (m['who'] == 'n') _note = true;
    });
    _focus.requestFocus();
  }

  void _insert(String x) {
    final v = _t.value, a = v.selection.isValid ? v.selection.start : v.text.length, b = v.selection.isValid ? v.selection.end : v.text.length;
    _t.value = TextEditingValue(text: v.text.replaceRange(a, b, x), selection: TextSelection.collapsed(offset: a + x.length));
  }

  void _useCanned(String x) {
    final n = '${_chat?['name'] ?? ''}';
    final t = x.replaceAll(RegExp(r'\s*\{نام\}'), n.isEmpty ? '' : ' $n').trim();
    _insert(_t.text.isEmpty || _t.text.endsWith('\n') ? t : '\n$t');
  }

  Future<void> _openCanned() async {
    final r = await Navigator.of(context).push<(List<dynamic>, List<dynamic>, String)>(MaterialPageRoute(builder: (_) => CannedScreen(my: _my, shared: _canned, boss: _boss)));
    if (r == null || !mounted) return;
    setState(() {
      _my = r.$1;
      _canned = r.$2;
    });
    if (r.$3.isNotEmpty) _useCanned(r.$3);
  }

  void _menu(Map m) {
    final who = m['who'], own = (who == 'o' || who == 'n') && m['ok'] == _me, text = m['type'] == 'text';
    final fresh = DateTime.now().difference(_at(m['at'] as int)).inHours < 48;
    final mineRx = (m['rx'] as Map?)?['o'];
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (x) {
        void run(VoidCallback f) {
          Navigator.pop(x);
          f();
        }

        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (who != 'n')
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                for (final e in chatReactions)
                  IconButton(
                    tooltip: 'واکنش $e',
                    style: IconButton.styleFrom(backgroundColor: mineRx == e ? const Color(0xFFDCE7FE) : null, minimumSize: const Size(52, 52)),
                    onPressed: () => run(() => _act('o_rx', m, {'e': mineRx == e ? '' : e})),
                    icon: EmojiView(e, size: 32),
                  ),
              ]),
            ListTile(leading: const Icon(Icons.reply_rounded), title: const Text('پاسخ به این پیام'), onTap: () => run(() => _startReply(m))),
            if (text)
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('کپی متن'),
                onTap: () => run(() => Clipboard.setData(ClipboardData(text: '${m['text']}'))),
              ),
            if (text && own && fresh)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('ویرایش'),
                onTap: () => run(() {
                  setState(() {
                    _reply = null;
                    _editing = m;
                    _t.text = '${m['text']}';
                  });
                  _focus.requestFocus();
                }),
              ),
            if (own || (_boss && (who == 'o' || who == 'n')))
              ListTile(leading: const Icon(Icons.delete_outline_rounded, color: PromaxColors.alertText), title: const Text('حذف برای همه', style: TextStyle(color: PromaxColors.alertText)), onTap: () => run(() => _act('o_del', m))),
          ]),
        );
      },
    );
  }

  String _brief(Map m) {
    final live = _msgs[m['id']] ?? m;
    if (live['del'] == true) return 'پیام حذف شد';
    return switch (live['type']) { 'image' => 'عکس', 'file' => 'فایل', 'voice' => 'پیام صوتی', 'product' => '${(live['meta'] as Map)['title']}', _ => '${live['text']}' };
  }

  void _push(_Pending p) {
    setState(() {
      _reply = null;
      _pend.add(p);
    });
    _go(p);
  }

  Future<void> _file() async {
    try {
      final f = await openFile(acceptedTypeGroups: const [
        XTypeGroup(
          label: 'فایل',
          extensions: ['pdf', 'docx', 'xlsx', 'jpg', 'jpeg', 'png', 'webp'],
          mimeTypes: ['application/pdf', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 'image/jpeg', 'image/png', 'image/webp'],
        ),
      ]);
      if (f == null || !mounted) return;
      if (await f.length() > 10485760) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('حجم فایل باید کمتر از ۱۰ مگابایت باشد.')));
        return;
      }
      final b = await f.readAsBytes();
      if (mounted) _push(_Pending(chatKey(), f.name, file: b, name: f.name, re: _reply));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('فایل باز نشد.')));
    }
  }

  Future<void> _photo() async {
    final src = await showModalBottomSheet<Object>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('انتخاب از گالری'), onTap: () => Navigator.pop(c, ImageSource.gallery)),
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('گرفتن عکس'), onTap: () => Navigator.pop(c, ImageSource.camera)),
          ListTile(leading: const Icon(Icons.description_outlined), title: const Text('فرستادن فایل'), subtitle: const Text('PDF، ورد و اکسل'), onTap: () => Navigator.pop(c, 'file')),
        ]),
      ),
    );
    if (src == 'file') return _file();
    if (src is! ImageSource) return;
    try {
      final f = await ImagePicker().pickImage(source: src, maxWidth: 1600, maxHeight: 1600, imageQuality: 82);
      if (f == null || !mounted) return;
      final b = await f.readAsBytes();
      if (mounted) _push(_Pending(chatKey(), 'عکس', file: b, re: _reply));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('عکس باز نشد. اجازه‌ی دوربین یا گالری را بررسی کنید.')));
    }
  }

  Future<void> _set(String what, [String v = '']) async {
    final d = await Api.chat(chatUrl, {'a': 'o_set', 'id': widget.id, 'do': what, 'v': v, 'after': _last, 'rv': _rv});
    if (!mounted) return;
    if (d['ok'] == true) {
      setState(() => _eat(d));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${d['msg']}')));
    }
  }

  Future<void> _ask(String title, String what, String value, String hint) async {
    final c = TextEditingController(text: value);
    final v = await showDialog<String>(
      context: context,
      builder: (x) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, maxLength: 60, decoration: InputDecoration(hintText: hint)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(x), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(x, c.text), child: const Text('ذخیره')),
        ],
      ),
    );
    if (v != null) _set(what, v);
  }

  Future<void> _block() async {
    final y = await showDialog<bool>(
      context: context,
      builder: (x) => AlertDialog(
        title: const Text('مسدود شود؟'),
        content: const Text('این شخص دیگر نمی‌تواند پیام بدهد.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('انصراف')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: PromaxColors.alertText), onPressed: () => Navigator.pop(x, true), child: const Text('مسدود کن')),
        ],
      ),
    );
    if (y == true) _set('block');
  }

  void _info() {
    final c = _chat;
    if (c == null) return;
    final phone = '${c['phone']}', tags = (c['tags'] as List).join('، ');
    final others = _ops.where((o) => o['k'] != _me && o['k'] != c['mine']).toList();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (x) {
        void run(VoidCallback f) {
          Navigator.pop(x);
          f();
        }

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(x).size.height * 0.8),
            child: ListView(shrinkWrap: true, children: [
              ListTile(
                title: Text(chatTitle(c), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                subtitle: Text('${'${c['ext'] ?? ''}'.isEmpty ? '' : '${c['ext']}\n'}${c['v'] is Map && '${(c['v']['dev'] as Map?)?['m'] ?? ''}'.isNotEmpty ? c['v']['dev']['m'] : c['dev']}، ${c['user'] == true ? 'عضو سایت' : 'مهمان'}${(c['rate'] ?? 0) > 0 ? '، امتیاز ${faDigits(c['rate'])} از ۵' : ''}'),
              ),
              if (phone.isNotEmpty) ListTile(leading: const Icon(Icons.call_outlined, color: PromaxColors.greenAction), title: Text('تماس با ${faDigits(phone)}'), onTap: () => run(() => _open('tel:$phone'))),
              ListTile(leading: const Icon(Icons.badge_outlined), title: const Text('نام مشتری'), subtitle: Text('${c['name']}'.isEmpty ? 'ثبت نشده' : '${c['name']}'), onTap: () => run(() => _ask('نام مشتری', 'name', '${c['name']}', 'نام'))),
              ListTile(leading: const Icon(Icons.phone_iphone_rounded), title: const Text('شماره موبایل'), subtitle: Text(phone.isEmpty ? 'ثبت نشده' : faDigits(phone)), onTap: () => run(() => _ask('شماره موبایل', 'phone', phone, '09123456789'))),
              ListTile(leading: const Icon(Icons.location_on_outlined), title: const Text('شهر'), subtitle: Text('${c['city'] ?? ''}'.isEmpty ? 'ثبت نشده' : '${c['city']}'), onTap: () => run(() => _ask('شهر', 'city', '${c['city'] ?? ''}', 'شهر محل سکونت'))),
              ListTile(leading: const Icon(Icons.sell_outlined), title: const Text('برچسب‌ها'), subtitle: Text(tags.isEmpty ? 'ندارد' : tags), onTap: () => run(() => _ask('برچسب‌ها', 'tags', tags, 'با ویرگول جدا کنید'))),
              ListTile(
                leading: const Icon(Icons.support_agent_rounded),
                title: Text('${c['op']}'.isEmpty ? 'هنوز کسی مسئول نیست' : 'مسئول: ${c['op']}'),
                trailing: c['mine'] == _me ? null : TextButton(onPressed: () => run(() => _set('take')), child: const Text('من جواب می‌دهم')),
              ),
              ListTile(leading: const Icon(Icons.push_pin_outlined), title: Text(c['pin'] == true ? 'برداشتن سنجاق' : 'سنجاق بالای فهرست'), onTap: () => run(() => _set('pin', c['pin'] == true ? '' : '1'))),
              ListTile(
                leading: const Icon(Icons.mark_chat_unread_outlined),
                title: const Text('بعداً می‌خوانم'),
                onTap: () => run(() async {
                  stopPolling();
                  await Api.chat(chatUrl, {'a': 'o_set', 'id': widget.id, 'do': 'unread'});
                  if (mounted) Navigator.of(context).pop();
                }),
              ),
              for (final o in others) ListTile(leading: const Icon(Icons.forward_rounded), title: Text('سپردن به ${o['name']}'), onTap: () => run(() => _set('give', '${o['k']}'))),
              if (c['v'] is Map) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: VisitorFacts(v: c['v'] as Map, open: _open)),
              if (c['v'] is! Map && (c['pages'] as List).isNotEmpty) const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text('صفحه‌هایی که دیده', style: TextStyle(fontWeight: FontWeight.bold))),
              if (c['v'] is! Map)
              for (final p in (c['pages'] as List).take(6))
                ListTile(dense: true, leading: Text(chatClock(p['at'] as int), style: const TextStyle(color: PromaxColors.textMuted)), title: Text('${p['t']}'.isEmpty ? 'صفحه‌ی سایت' : '${p['t']}', maxLines: 1, overflow: TextOverflow.ellipsis), onTap: () => _open('${p['u']}')),
              if (c['st'] != 'blocked') ListTile(leading: const Icon(Icons.block_rounded, color: PromaxColors.alertText), title: const Text('مسدود کردن مزاحم', style: TextStyle(color: PromaxColors.alertText)), onTap: () => run(_block)),
            ]),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _chat, st = c?['st'];
    final page = c == null ? '' : '${(c['page'] as List)[0]}';
    final sub = c == null ? '' : (c['typing'] == true ? 'در حال نوشتن' : (c['on'] == true ? 'الان در سایت: ${page.isEmpty ? 'صفحه‌ی اصلی' : page}' : 'آخرین پیام: ${chatAgo(c['at'] as int)}'));
    return Scaffold(
      backgroundColor: PromaxColors.cardBackground,
      appBar: AppBar(
        backgroundColor: PromaxColors.background,
        foregroundColor: Colors.white,
        titleSpacing: 0,
        title: InkWell(
          onTap: _info,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c == null ? widget.title : chatTitle(c), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
            if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0xFFB6C2D6))),
          ]),
        ),
        actions: [
          IconButton(onPressed: c == null ? null : _info, tooltip: 'مشخصات مشتری', icon: const Icon(Icons.info_outline_rounded)),
          if (c != null) TextButton(onPressed: () => _set(st == 'open' ? 'close' : 'open'), child: Text(st == 'open' ? 'پایان' : (st == 'blocked' ? 'رفع مسدودی' : 'باز کردن'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          if (_error != null) _ErrorBar(_error!),
          Expanded(child: c == null && _error == null ? const Center(child: CircularProgressIndicator()) : _messages()),
          if (_canned.isNotEmpty || _my.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ActionChip(avatar: const Icon(Icons.bolt_rounded, size: 18), label: const Text('جواب‌ها'), onPressed: _openCanned),
                  ),
                  for (final k in [..._my, ..._canned])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: ActionChip(
                        label: EmojiText('${k[0]}', style: const TextStyle(fontSize: 13.5, color: PromaxColors.textMain)),
                        onPressed: () => _useCanned('${k[1]}'),
                      ),
                    ),
                ],
              ),
            ),
          if (_editing != null || _reply != null) _quoteBar(),
          if (_rec)
            VoiceRecorderBar(
              onDone: (b, sec) {
                if (!mounted) return;
                setState(() => _rec = false);
                _push(_Pending(chatKey(), 'پیام صوتی', file: b, sec: sec, name: 'voice', re: _reply));
              },
              onCancel: (e) {
                if (!mounted) return;
                setState(() => _rec = false);
                if (e != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e)));
              },
            )
          else
            _composer(),
          if (_emoji && !_rec)
            SizedBox(
              height: 210,
              child: GridView.count(
                crossAxisCount: 8,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [for (final e in chatEmojis) IconButton(tooltip: e, onPressed: () => _insert(e), icon: EmojiView(e, size: 30))],
              ),
            ),
        ]),
      ),
    );
  }

  Widget _quoteBar() {
    final m = (_editing ?? _reply)!;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      padding: const EdgeInsetsDirectional.only(start: 12),
      decoration: const BoxDecoration(color: Colors.white, border: BorderDirectional(start: BorderSide(color: PromaxColors.blueAction, width: 3))),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_editing != null ? 'ویرایش پیام' : 'پاسخ به ${m['who'] == 'c' ? chatTitle(_chat ?? {'id': widget.id}) : m['op']}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: PromaxColors.blueAction)),
            EmojiText(_brief(m), maxLines: 1, style: const TextStyle(fontSize: 13, color: PromaxColors.textMain)),
          ]),
        ),
        IconButton(
          tooltip: 'انصراف',
          icon: const Icon(Icons.close_rounded, size: 20),
          onPressed: () => setState(() {
            if (_editing != null) _t.clear();
            _editing = _reply = null;
          }),
        ),
      ]),
    );
  }

  Widget _composer() => Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          IconButton(onPressed: _photo, visualDensity: VisualDensity.compact, tooltip: 'فرستادن عکس یا فایل', icon: const Icon(Icons.attach_file_rounded)),
          IconButton(
            onPressed: () => setState(() => _note = !_note),
            visualDensity: VisualDensity.compact,
            tooltip: 'یادداشت مخفی برای همکارها',
            isSelected: _note,
            style: IconButton.styleFrom(backgroundColor: _note ? const Color(0xFFFDE68A) : null),
            icon: const Icon(Icons.sticky_note_2_outlined),
          ),
          IconButton(
            onPressed: () {
              setState(() => _emoji = !_emoji);
              if (_emoji) _focus.unfocus();
            },
            visualDensity: VisualDensity.compact,
            tooltip: 'ایموجی',
            icon: Icon(_emoji ? Icons.keyboard_alt_outlined : Icons.emoji_emotions_outlined),
          ),
          Expanded(
            child: TextField(
              controller: _t,
              focusNode: _focus,
              onTap: () => setState(() => _emoji = false),
              minLines: 1,
              maxLines: 5,
              keyboardType: TextInputType.multiline,
              inputFormatters: [LengthLimitingTextInputFormatter(2000)],
              onChanged: (_) {
                if (!_note && DateTime.now().difference(_typed).inSeconds > 4) {
                  _typed = DateTime.now();
                  _typing = true;
                }
              },
              decoration: InputDecoration(hintText: _note ? 'یادداشت، مشتری نمی‌بیند' : 'جواب شما', isDense: true, filled: true, fillColor: _note ? const Color(0xFFFFF7DB) : Colors.white),
            ),
          ),
          const SizedBox(width: 6),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _t,
            builder: (_, v, __) {
              final mic = v.text.trim().isEmpty && _editing == null && !_note;
              return IconButton.filled(
            onPressed: mic ? () => setState(() => _rec = true) : _send,
            tooltip: mic ? 'ضبط پیام صوتی' : 'فرستادن',
            style: IconButton.styleFrom(backgroundColor: PromaxColors.blueAction, minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            icon: Icon(mic ? Icons.mic_none_rounded : Icons.send_rounded, color: Colors.white),
              );
            },
          ),
        ]),
      );

  Widget _messages() {
    final ids = _msgs.keys.toList()..sort();
    final items = <Widget>[];
    String day = '';
    final mine = ids.where((i) => _msgs[i]!['who'] == 'o');
    final lastMine = mine.isEmpty ? 0 : mine.last;
    for (final i in ids) {
      final m = _msgs[i]!, d = _day(m['at'] as int);
      if (d != day) {
        items.add(Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(d, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: PromaxColors.textMuted))));
        day = d;
      }
      items.add(_bubble(m, seen: i == lastMine && (_chat?['seen'] as int? ?? 0) >= i));
    }
    for (final p in _pend) {
      items.add(_bubble({'who': p.note ? 'n' : 'o', 'type': 'text', 'text': p.text, 'at': p.at, 're': p.re == null ? null : {'id': p.re!['id'], 'who': p.re!['who'], 'op': p.re!['op'], 'text': _brief(p.re!)}}, pending: p));
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 80) _older();
        return false;
      },
      child: ListView.builder(reverse: true, padding: const EdgeInsets.all(14), itemCount: items.length, itemBuilder: (_, i) => items[items.length - 1 - i]),
    );
  }

  Widget _bubble(Map m, {bool seen = false, _Pending? pending}) {
    final who = m['who'], type = m['type'], meta = m['meta'] as Map?;
    if (who == 's') {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(10)),
          child: Text('${m['text']}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569))),
        ),
      );
    }
    final cust = who == 'c', note = who == 'n';
    final fg = cust ? PromaxColors.textMain : (note ? const Color(0xFF5B4300) : Colors.white);
    final live = pending == null && m['del'] != true, re = m['re'] as Map?;
    Widget inner;
    if (m['del'] == true) {
      inner = Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFCBD5E1))),
        child: const Text('پیام حذف شد', style: TextStyle(fontSize: 13.5, color: PromaxColors.textMuted)),
      );
    } else if (type == 'text' && re == null && onlyEmoji('${m['text']}')) {
      inner = GestureDetector(onTap: live ? () => _menu(m) : null, child: EmojiText('${m['text']}', style: const TextStyle(fontSize: 32)));
    } else if (type == 'image' && meta != null) {
      final w = (meta['w'] as num? ?? 0).toDouble(), h = (meta['h'] as num? ?? 0).toDouble();
      inner = Semantics(
        label: 'عکس، برای دیدن کامل بزنید',
        child: GestureDetector(
          onTap: () => _open(_fileUrl(meta)),
          onLongPress: () => _menu(m),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: 230,
              height: w > 0 ? (230 * h / w).clamp(80, 300).toDouble() : 200,
              child: Image.network(_fileUrl(meta), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFFE2E8F0), child: Center(child: Text('عکس باز نشد')))),
            ),
          ),
        ),
      );
    } else if (type == 'voice' && meta != null) {
      inner = VoiceBubble(url: _fileUrl(meta), seconds: meta['sec'] as int? ?? 1, background: cust ? Colors.white : PromaxColors.blueAction, foreground: cust ? PromaxColors.textMain : Colors.white, onLongPress: () => _menu(m));
    } else {
      final t = type == 'product' ? 'سؤال درباره‌ی ${meta?['title']}' : (type == 'file' ? '${meta?['name']}' : '${m['text']}');
      final link = type == 'product' ? '${meta?['url']}' : (type == 'file' && meta != null ? _fileUrl(meta) : null);
      inner = GestureDetector(
        onTap: link != null ? () => _open(link) : (live ? () => _menu(m) : null),
        onLongPress: live ? () => _menu(m) : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: cust ? Colors.white : (note ? const Color(0xFFFEF3C7) : PromaxColors.blueAction),
            borderRadius: BorderRadiusDirectional.only(topStart: const Radius.circular(16), topEnd: const Radius.circular(16), bottomStart: Radius.circular(cust ? 16 : 4), bottomEnd: Radius.circular(cust ? 4 : 16)),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (re != null)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: fg.withAlpha(28), border: BorderDirectional(start: BorderSide(color: fg.withAlpha(170), width: 3))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(re['who'] == 'c' ? 'مشتری' : '${re['op']}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: fg)),
                  EmojiText(_msgs.containsKey(re['id']) ? _brief(re) : '${re['text']}', maxLines: 1, style: TextStyle(fontSize: 12.5, color: fg)),
                ]),
              ),
            Row(mainAxisSize: MainAxisSize.min, children: [
            if (link != null) ...[Icon(type == 'file' ? Icons.description_outlined : Icons.phone_iphone_rounded, size: 19, color: cust ? PromaxColors.blueAction : fg), const SizedBox(width: 8)],
            Flexible(child: EmojiText(t, style: TextStyle(color: link != null && cust ? PromaxColors.blueAction : fg, fontSize: 14.5, height: 1.75))),
            ]),
          ]),
        ),
      );
    }
    final op = '${m['op'] ?? ''}';
    final foot = pending != null ? (pending.error ?? 'در حال فرستادن') : '${note ? 'یادداشت مخفی، ' : ''}${op.isEmpty ? '' : '$op، '}${chatClock(m['at'] as int)}${m['ed'] == true ? '، ویرایش شد' : ''}${seen ? '، دیده شد' : ''}';
    return Align(
      alignment: cust ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(crossAxisAlignment: cust ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
            live
                ? Dismissible(
                    key: ValueKey('m${m['id']}'),
                    direction: DismissDirection.startToEnd,
                    dismissThresholds: const {DismissDirection.startToEnd: 0.2},
                    confirmDismiss: (_) async {
                      HapticFeedback.selectionClick();
                      _startReply(m);
                      return false;
                    },
                    background: const Align(alignment: AlignmentDirectional.centerStart, child: Icon(Icons.reply_rounded, color: PromaxColors.textMuted)),
                    child: inner,
                  )
                : inner,
            if (m['rx'] is Map)
              Container(
                margin: const EdgeInsets.only(top: 2, left: 8, right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: PromaxColors.fieldBorder)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [for (final e in (m['rx'] as Map).values) EmojiView('$e', size: 18)]),
              ),
            if (m['orig'] != null) Padding(padding: const EdgeInsets.fromLTRB(6, 3, 6, 0), child: Text('قبلاً نوشته بود: ${m['orig']}', maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: Color(0xFF7A5A00)))),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 3, 6, 0),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Text(foot, style: TextStyle(fontSize: 11.5, color: pending?.error != null ? PromaxColors.alertText : PromaxColors.textMuted))),
                if (pending?.error != null) TextButton(onPressed: () => _go(pending!), child: const Text('دوباره بفرست')),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
