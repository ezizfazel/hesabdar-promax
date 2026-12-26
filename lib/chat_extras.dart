// ایموجی، پروفایل همکار و جواب‌های آماده برای بخش گفتگو.
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'api.dart';
import 'chat.dart' show chatUrl;
import 'chat_alert.dart';
import 'main.dart' show PromaxColors;

final List<String> chatEmojis = '😀 😃 😄 😁 😅 😂 🤣 😊 🙂 😉 😍 🥰 😘 😋 😎 🤩 🥳 🤔 🤗 😏 😐 🙄 😴 😮 😱 😢 😭 😔 😕 🙁 😡 🤯 🤝 👍 👎 👌 ✌️ 🤞 👋 🙏 💪 👏 🙌 👀 ❤️ 💙 💚 💛 🧡 💔 🔥 ⭐ ✨ 🎉 🎁 🌹 🌸 ☀️ ✅ ❌ ❗ ❓ ⚠️ 📱 🔋 🎧 ⌚ 💻 📷 📦 🚚 🛒 💳 💰 📞 📍 🏠 ⏰ 📝 💯'.split(' ');
const List<String> chatReactions = ['❤️', '👍', '😂', '😮', '😢', '🙏'];

String _bare(String e) => e.replaceAll('\uFE0F', '');
final Set<String> _known = chatEmojis.map(_bare).toSet();

/// تصویر سه‌بعدی یکدست، تا روی همه‌ی گوشی‌های اندروید یک شکل دیده شود.
class EmojiView extends StatelessWidget {
  final String emoji;
  final double size;
  const EmojiView(this.emoji, {super.key, this.size = 22});
  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/emoji/${_bare(emoji).runes.map((r) => r.toRadixString(16)).join('-')}.webp',
        width: size,
        height: size,
        semanticLabel: emoji,
        errorBuilder: (_, __, ___) => Text(emoji, style: TextStyle(fontSize: size * 0.8)),
      );
}

/// متن همراه با ایموجی‌های تصویری.
class EmojiText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final int? maxLines;
  const EmojiText(this.text, {super.key, required this.style, this.maxLines});
  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    final buf = StringBuffer();
    final size = (style.fontSize ?? 14) * 1.35;
    for (final ch in text.characters) {
      if (_known.contains(_bare(ch))) {
        if (buf.isNotEmpty) spans.add(TextSpan(text: buf.toString()));
        buf.clear();
        spans.add(WidgetSpan(alignment: PlaceholderAlignment.middle, child: EmojiView(ch, size: size)));
      } else {
        buf.write(ch);
      }
    }
    if (buf.isNotEmpty) spans.add(TextSpan(text: buf.toString()));
    return Text.rich(TextSpan(children: spans), style: style, maxLines: maxLines, overflow: maxLines == null ? null : TextOverflow.ellipsis);
  }
}

/// پیامی که فقط یک تا سه ایموجی است بزرگ نشان داده می‌شود.
bool onlyEmoji(String t) {
  final c = t.characters.where((x) => x.trim().isNotEmpty).toList();
  return c.isNotEmpty && c.length < 4 && c.every((x) => _known.contains(_bare(x)));
}

class StaffAvatar extends StatelessWidget {
  final String fileKey, name;
  final double radius;
  const StaffAvatar({super.key, required this.fileKey, required this.name, this.radius = 20});
  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: radius,
        backgroundColor: const Color(0xFFE8EFFE),
        foregroundImage: fileKey.isEmpty ? null : NetworkImage(chatUrl.replace(queryParameters: {'f': fileKey}).toString()),
        onForegroundImageError: fileKey.isEmpty ? null : (_, __) {},
        child: Text(name.isEmpty ? '؟' : name.characters.first, style: TextStyle(color: PromaxColors.blueAction, fontWeight: FontWeight.bold, fontSize: radius * 0.8)),
      );
}

/// پروفایل من: نام و عکسی که مشتری بالای گفتگو می‌بیند.
class ChatProfileScreen extends StatefulWidget {
  final Map<String, dynamic> me;
  const ChatProfileScreen({super.key, required this.me});
  @override
  State<ChatProfileScreen> createState() => _ChatProfileScreenState();
}

class _ChatProfileScreenState extends State<ChatProfileScreen> {
  late Map<String, dynamic> _me = widget.me;
  late final _name = TextEditingController(text: '${widget.me['name']}');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<bool> _save(Map<String, dynamic> body, {List<int>? file}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final d = await Api.chat(chatUrl, {'a': 'o_me', ...body}, file: file, fileName: 'me.jpg');
    if (!mounted) return false;
    setState(() {
      _busy = false;
      if (d['ok'] == true) {
        _me = Map<String, dynamic>.from(d['me'] as Map);
      } else {
        _error = '${d['msg']}';
      }
    });
    return d['ok'] == true;
  }

  Future<void> _pick() async {
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 480, maxHeight: 480, imageQuality: 85);
      if (f != null) await _save({}, file: await f.readAsBytes());
    } catch (_) {
      if (mounted) setState(() => _error = 'عکس باز نشد. اجازه‌ی گالری را بررسی کنید.');
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (did, _) {
          if (!did) Navigator.pop(context, _me);
        },
        child: Scaffold(
          backgroundColor: PromaxColors.cardBackground,
          appBar: AppBar(backgroundColor: PromaxColors.background, foregroundColor: Colors.white, title: const Text('پروفایل من در گفتگو', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
          body: ListView(padding: const EdgeInsets.all(20), children: [
            Center(child: StaffAvatar(fileKey: '${_me['av']}', name: '${_me['name']}', radius: 52)),
            const SizedBox(height: 12),
            Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
              OutlinedButton.icon(onPressed: _busy ? null : _pick, icon: const Icon(Icons.photo_library_outlined), label: Text('${_me['av']}'.isEmpty ? 'گذاشتن عکس' : 'عوض کردن عکس')),
              if ('${_me['av']}'.isNotEmpty) TextButton(onPressed: _busy ? null : () => _save({'noav': 1}), child: const Text('حذف عکس', style: TextStyle(color: PromaxColors.alertText))),
            ]),
            const SizedBox(height: 24),
            TextField(controller: _name, maxLength: 40, decoration: const InputDecoration(labelText: 'نامی که مشتری می‌بیند')),
            const Text('مشتری این نام و عکس را بالای گفتگو می‌بیند. نام ورود شما به حسابدار عوض نمی‌شود.', style: TextStyle(fontSize: 13, height: 1.9, color: PromaxColors.textMuted)),
            const SizedBox(height: 16),
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              child: ListTile(
                leading: const Icon(Icons.notifications_active_outlined, color: PromaxColors.blueAction),
                title: const Text('اعلان پیام مشتری'),
                subtitle: const Text('صدا، لرزش و ساعت سکوت'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChatAlertScreen())),
              ),
            ),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: PromaxColors.alertText))),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: PromaxColors.blueAction, minimumSize: const Size.fromHeight(50)),
              onPressed: _busy
                  ? null
                  : () async {
                      if (await _save({'name': _name.text}) && context.mounted) Navigator.pop(context, _me);
                    },
              child: Text(_busy ? 'در حال ذخیره' : 'ذخیره'),
            ),
          ]),
        ),
      );
}

/// جواب‌های آماده: شخصی برای هر همکار، مشترک برای همه (فقط مدیر عوض می‌کند).
class CannedScreen extends StatefulWidget {
  final List<dynamic> my, shared;
  final bool boss;
  const CannedScreen({super.key, required this.my, required this.shared, required this.boss});
  @override
  State<CannedScreen> createState() => _CannedScreenState();
}

class _CannedScreenState extends State<CannedScreen> {
  late List<dynamic> _my = List.of(widget.my), _shared = List.of(widget.shared);

  Future<void> _save(bool shared, List<dynamic> list) async {
    final d = await Api.chat(chatUrl, {'a': 'o_canned', 'scope': shared ? 'all' : 'my', 'list': list});
    if (!mounted) return;
    if (d['ok'] == true) {
      setState(() => shared ? _shared = d['list'] as List : _my = d['list'] as List);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${d['msg']}')));
    }
  }

  Future<void> _edit(bool shared, [int? i]) async {
    final src = shared ? _shared : _my;
    final t = TextEditingController(text: i == null ? '' : '${src[i][0]}'), b = TextEditingController(text: i == null ? '' : '${src[i][1]}');
    final r = await showDialog<String>(
      context: context,
      builder: (x) => AlertDialog(
        title: Text(i == null ? 'جواب تازه' : 'ویرایش جواب'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: t, maxLength: 40, decoration: const InputDecoration(labelText: 'عنوان کوتاه')),
            const SizedBox(height: 8),
            TextField(controller: b, maxLength: 1000, minLines: 3, maxLines: 7, decoration: const InputDecoration(labelText: 'متن جواب', helperText: 'به جای {نام}، نام مشتری می‌آید.')),
          ]),
        ),
        actions: [
          if (i != null) TextButton(onPressed: () => Navigator.pop(x, 'del'), child: const Text('حذف', style: TextStyle(color: PromaxColors.alertText))),
          TextButton(onPressed: () => Navigator.pop(x), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(x, 'ok'), child: const Text('ذخیره')),
        ],
      ),
    );
    if (r == null) return;
    final l = List.of(src);
    if (r == 'del') {
      l.removeAt(i!);
    } else {
      if (b.text.trim().isEmpty) return;
      i == null ? l.add([t.text, b.text]) : l[i] = [t.text, b.text];
    }
    _save(shared, l);
  }

  List<Widget> _group(String title, bool shared, bool can) {
    final l = shared ? _shared : _my;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        child: Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15))),
          if (can) TextButton.icon(onPressed: () => _edit(shared), icon: const Icon(Icons.add_rounded), label: const Text('افزودن')),
        ]),
      ),
      if (l.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('هنوز جوابی نساخته‌اید.', style: TextStyle(color: PromaxColors.textMuted))),
      for (var i = 0; i < l.length; i++)
        Card(
          elevation: 0,
          color: Colors.white,
          child: ListTile(
            title: EmojiText('${l[i][0]}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: PromaxColors.textMain)),
            subtitle: EmojiText('${l[i][1]}', maxLines: 2, style: const TextStyle(fontSize: 13, height: 1.7, color: PromaxColors.textMuted)),
            onTap: () => Navigator.pop(context, (_my, _shared, '${l[i][1]}')),
            trailing: can ? IconButton(tooltip: 'ویرایش', onPressed: () => _edit(shared, i), icon: const Icon(Icons.edit_outlined)) : null,
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (did, _) {
          if (!did) Navigator.pop(context, (_my, _shared, ''));
        },
        child: Scaffold(
          backgroundColor: PromaxColors.cardBackground,
          appBar: AppBar(backgroundColor: PromaxColors.background, foregroundColor: Colors.white, title: const Text('جواب‌های آماده', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
          body: ListView(padding: const EdgeInsets.all(16), children: [..._group('جواب‌های من', false, true), const SizedBox(height: 12), ..._group('مشترک بین همه', true, widget.boss)]),
        ),
      );
}
