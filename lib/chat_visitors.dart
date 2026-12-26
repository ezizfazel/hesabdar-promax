// بازدیدکننده‌های آنلاین سایت و مشخصات دستگاه و مسیر بازدید مشتری.
import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'chat.dart';
import 'main.dart' show PromaxColors;

String visitorName(Map v) => '${v['name'] ?? ''}'.isNotEmpty ? '${v['name']}' : 'بازدیدکننده ${faDigits(v['vis'])}';
String _dur(int s) => s < 60 ? 'کمتر از یک دقیقه' : (s < 3600 ? faDigits('${s ~/ 60} دقیقه') : faDigits('${s ~/ 3600} ساعت'));
int _now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;
String _path(String u) {
  try {
    return Uri.decodeFull(Uri.parse(u).path);
  } catch (_) {
    return u;
  }
}

/// مشخصات بازدید: از کجا آمده، با چه دستگاهی، الان کجاست و چه صفحه‌هایی دیده.
class VisitorFacts extends StatelessWidget {
  final Map v;
  final ValueChanged<String> open;
  const VisitorFacts({super.key, required this.v, required this.open});

  Widget _row(String k, String x, [String? url]) => x.isEmpty
      ? const SizedBox.shrink()
      : InkWell(
          onTap: url == null || url.isEmpty ? null : () => open(url),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 118, child: Text(k, style: const TextStyle(fontSize: 13, color: PromaxColors.textMuted))),
              Expanded(child: Text(x, style: TextStyle(fontSize: 13.5, height: 1.6, color: url == null ? PromaxColors.textMain : PromaxColors.blueAction))),
            ]),
          ),
        );

  @override
  Widget build(BuildContext context) {
    final d = v['dev'] as Map? ?? {}, page = v['page'] as List, on = v['on'] == true;
    final pages = v['pages'] as List? ?? [];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _row('الان در', on ? ('${page[0]}'.isEmpty ? 'صفحه‌ی اصلی' : '${page[0]}') : 'بیرون رفته، ${chatAgo(v['last'] as int)}', on ? '${page[1]}' : null),
      _row('از کجا آمده', '${v['src']}${'${v['ref']}'.isEmpty ? '' : '، ${v['ref']}'}'),
      _row('اولین صفحه', _path('${v['land'] ?? ''}'), '${v['land'] ?? ''}'),
      _row('مدل دستگاه', '${d['m'] ?? ''}'),
      _row('سیستم و مرورگر', [d['o'], d['b']].where((x) => x != null && '$x'.isNotEmpty).join('، ')),
      _row('اندازه‌ی صفحه', '${d['s'] ?? ''}'),
      _row('مدت حضور', _dur((v['last'] as int) - (v['since'] as int))),
      _row('تعداد بازدید', faDigits('${v['visits']} بار، ${v['hits']} صفحه')),
      _row('اولین بار', chatAgo(v['first'] as int)),
      _row('سبد خرید', (v['cart'] as int) > 0 ? faDigits('${v['cart']} کالا') : 'خالی'),
      if (pages.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 14, bottom: 4), child: Text('صفحه‌هایی که دیده', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14))),
      for (final p in pages.take(20))
        InkWell(
          onTap: () => open('${p['u']}'),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(children: [
              Text(chatClock(p['at'] as int), style: const TextStyle(fontSize: 12.5, color: PromaxColors.textMuted)),
              const SizedBox(width: 10),
              Expanded(child: Text('${p['t']}'.isEmpty ? _path('${p['u']}') : '${p['t']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5))),
              if ((p['s'] as int? ?? 0) > 4) Text(_dur(p['s'] as int), style: const TextStyle(fontSize: 12, color: PromaxColors.textMuted)),
            ]),
          ),
        ),
    ]);
  }
}

class VisitorTile extends StatelessWidget {
  final Map v;
  final VoidCallback onTap;
  const VisitorTile({super.key, required this.v, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final d = v['dev'] as Map? ?? {}, page = '${(v['page'] as List)[0]}';
    final un = v['un'] as int? ?? 0, msgs = v['msgs'] as int?;
    final talk = (v['chat'] as int) == 0 ? '' : (msgs == null ? 'گفتگو دارد' : (msgs > 0 ? '${faDigits(msgs)} پیام داده' : 'هنوز جواب نداده'));
    final more = [talk, v['src'], d['m'], if ((v['cart'] as int) > 0) 'سبد: ${faDigits(v['cart'])}'].where((x) => x != null && '$x'.isNotEmpty).join('، ');
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        leading: const CircleAvatar(backgroundColor: Color(0xFFE3F6EA), child: Icon(Icons.person_outline_rounded, color: PromaxColors.greenAction)),
        title: Row(children: [
          Expanded(child: Text(visitorName(v), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5))),
          Text(_dur(_now() - (v['since'] as int)), style: const TextStyle(fontSize: 12, color: PromaxColors.textMuted)),
        ]),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(page.isEmpty ? 'صفحه‌ی اصلی' : page, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.7))),
            if (un > 0) Semantics(label: 'پیام خوانده‌نشده', child: Badge(backgroundColor: PromaxColors.alertText, label: Text(faDigits(un), style: const TextStyle(fontSize: 12)))),
          ]),
          Text(more, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, height: 1.7, color: un > 0 ? PromaxColors.textMain : null, fontWeight: un > 0 ? FontWeight.w600 : null)),
        ]),
      ),
    );
  }
}

/// دیدن یک بازدیدکننده و شروع گفتگو از طرف فروشگاه.
class VisitorScreen extends StatefulWidget {
  final Map visitor;
  final ValueChanged<String> open;
  const VisitorScreen({super.key, required this.visitor, required this.open});
  @override
  State<VisitorScreen> createState() => _VisitorScreenState();
}

class _VisitorScreenState extends State<VisitorScreen> {
  final _t = TextEditingController();
  final _key = chatKey();
  late Map _v = widget.visitor;
  Timer? _timer;
  bool _busy = false, _gone = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _t.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final d = await Api.chat(chatUrl, {'a': 'o_vis'});
    if (!mounted || d['ok'] != true) return;
    final l = (d['list'] as List).where((x) => x['vis'] == _v['vis']).toList();
    setState(() {
      _gone = l.isEmpty;
      if (l.isNotEmpty) _v = l.first as Map;
    });
  }

  Future<void> _send() async {
    if (_busy || _t.text.trim().isEmpty) return;
    setState(() => _busy = true);
    final d = await Api.chat(chatUrl, {'a': 'o_invite', 'vis': _v['vis'], 'text': _t.text, 'key': _key});
    if (!mounted) return;
    if (d['ok'] == true) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ChatScreen(id: d['id'] as int, title: visitorName(_v))));
      return;
    }
    setState(() {
      _busy = false;
      _error = '${d['msg']}';
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: PromaxColors.cardBackground,
        appBar: AppBar(backgroundColor: PromaxColors.background, foregroundColor: Colors.white, title: Text(visitorName(_v), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)), child: VisitorFacts(v: _v, open: widget.open)),
              ]),
            ),
            if (_gone || _error != null)
              Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 6), child: Text(_error ?? 'این بازدیدکننده از سایت بیرون رفت.', style: const TextStyle(color: PromaxColors.alertText, fontSize: 13))),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: TextField(controller: _t, minLines: 1, maxLines: 4, maxLength: 2000, decoration: const InputDecoration(hintText: 'شما اول پیام بدهید', isDense: true, counterText: '', filled: true, fillColor: Colors.white))),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _busy || _gone ? null : _send,
                  tooltip: 'فرستادن',
                  style: IconButton.styleFrom(backgroundColor: PromaxColors.blueAction, minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  icon: const Icon(Icons.send_rounded, color: Colors.white),
                ),
              ]),
            ),
          ]),
        ),
      );
}
