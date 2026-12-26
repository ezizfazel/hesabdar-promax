// اعلان سفارشی پیام تازه: صدا، لرزش، ساعت سکوت و خبر دادن وقتی اپ بسته است.
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat.dart' show faDigits;
import 'chat_service.dart';
import 'main.dart' show PromaxColors;

const Map<String, String> alertSounds = {
  'chat_ding': 'دینگ',
  'chat_doorbell': 'زنگ در',
  'chat_bubble': 'حباب',
  'chat_marimba': 'ماریمبا',
  'chat_bell': 'ناقوس',
  'chat_urgent': 'هشدار بلند',
  'phone': 'صدای خود گوشی',
  'none': 'بی‌صدا',
};

class AlertPrefs {
  bool on, background, showName;
  String sound;
  int vibrate; // ۰ خاموش، ۱ کوتاه، ۲ بلند
  bool quiet;
  int from, to; // دقیقه از نیمه‌شب
  AlertPrefs({this.on = true, this.background = false, this.showName = true, this.sound = 'chat_ding', this.vibrate = 1, this.quiet = false, this.from = 23 * 60, this.to = 8 * 60});

  factory AlertPrefs.read(String? s) {
    try {
      final m = jsonDecode(s ?? '{}') as Map;
      return AlertPrefs(
        on: m['on'] as bool? ?? true,
        background: m['bg'] as bool? ?? false,
        showName: m['name'] as bool? ?? true,
        sound: alertSounds.containsKey(m['snd']) ? m['snd'] as String : 'chat_ding',
        vibrate: m['vib'] as int? ?? 1,
        quiet: m['q'] as bool? ?? false,
        from: m['qf'] as int? ?? 23 * 60,
        to: m['qt'] as int? ?? 8 * 60,
      );
    } catch (_) {
      return AlertPrefs();
    }
  }
  String write() => jsonEncode({'on': on, 'bg': background, 'name': showName, 'snd': sound, 'vib': vibrate, 'q': quiet, 'qf': from, 'qt': to});

  bool silentAt(DateTime t) {
    if (!quiet || from == to) return false;
    final m = t.hour * 60 + t.minute;
    return from < to ? m >= from && m < to : m >= from || m < to;
  }
}

class ChatAlert {
  static final _store = SharedPreferencesAsync();
  static final _n = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// گفتگویی که همین الان باز است؛ برای آن اعلان نمی‌آید.
  static int openChat = 0;

  /// با زدن روی اعلان صدا زده می‌شود؛ اگر هنوز وارد نشده باشند شماره می‌ماند.
  static int pending = 0;
  static void Function(int id)? onOpen;

  static Future<AlertPrefs> prefs() async => AlertPrefs.read(await _store.getString('chat_alert'));
  static Future<void> save(AlertPrefs p) => _store.setString('chat_alert', p.write());

  static Future<void> initPlugin() async {
    if (_ready || kIsWeb) return;
    _ready = true;
    await _n.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')), onDidReceiveNotificationResponse: (r) => _tap(r.payload));
  }

  static void _tap(String? payload) {
    final id = int.tryParse(payload ?? '') ?? 0;
    if (id == 0) return;
    onOpen == null ? pending = id : onOpen!(id);
  }

  static Future<void> startInApp() async {
    if (kIsWeb) return;
    await initPlugin();
    final l = await _n.getNotificationAppLaunchDetails();
    if (l?.didNotificationLaunchApp == true) _tap(l!.notificationResponse?.payload);
    final p = await prefs();
    if (p.on && p.background) await ChatService.start();
  }

  static Future<void> askPermission() async => _n.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();

  /// جواب o_count را می‌گیرد؛ فقط برای پیامی که قبلاً خبرش داده نشده اعلان می‌سازد.
  static Future<bool> onCount(Map d) async {
    if (d['ok'] != true) return false;
    final mx = d['mx'] as int? ?? 0, id = d['id'] as int? ?? 0;
    final last = await _store.getInt('chat_mx');
    if (last == null) {
      await _store.setInt('chat_mx', mx);
      return false;
    }
    if (mx <= last) return false;
    await _store.setInt('chat_mx', mx);
    final p = await prefs();
    if (!p.on || id == openChat || p.silentAt(DateTime.now())) return false;
    final n = d['n'] as int? ?? 1;
    await show(p, id, p.showName ? 'پیام تازه از ${faDigits(d['who'] ?? 'مشتری')}' : 'پیام تازه در سایت', n > 1 ? '${faDigits(n)} گفتگو منتظر جواب است' : 'برای جواب دادن بزنید');
    return true;
  }

  static Future<void> show(AlertPrefs p, int id, String title, String body) async {
    if (kIsWeb) return playSound(p.sound);
    await initPlugin();
    // اندروید صدا و لرزش هر کانال را بعد از ساختن قفل می‌کند؛ پس هر ترکیب کانال خودش را دارد
    final v = [
      null,
      Int64List.fromList([0, 250]),
      Int64List.fromList([0, 500, 200, 500, 200, 500]),
    ][p.vibrate];
    await _n.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'chat_${p.sound}_${p.vibrate}',
          'پیام مشتری (${alertSounds[p.sound]})',
          importance: Importance.max,
          priority: Priority.high,
          category: AndroidNotificationCategory.message,
          playSound: p.sound != 'none',
          sound: p.sound == 'none' || p.sound == 'phone' ? null : RawResourceAndroidNotificationSound(p.sound),
          enableVibration: v != null,
          vibrationPattern: v,
        ),
      ),
      payload: '$id',
    );
  }

  static final _preview = AudioPlayer();
  static Future<void> playSound(String s) async {
    await _preview.stop();
    if (s.startsWith('chat_')) await _preview.play(AssetSource('sounds/$s.ogg'));
  }
}

class ChatAlertScreen extends StatefulWidget {
  const ChatAlertScreen({super.key});
  @override
  State<ChatAlertScreen> createState() => _ChatAlertScreenState();
}

class _ChatAlertScreenState extends State<ChatAlertScreen> {
  AlertPrefs? _p;

  @override
  void initState() {
    super.initState();
    ChatAlert.prefs().then((p) {
      if (mounted) setState(() => _p = p);
    });
  }

  void _set(VoidCallback f) {
    setState(f);
    ChatAlert.save(_p!);
  }

  void _say(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _background(bool v) async {
    if (!v) {
      _set(() => _p!.background = false);
      return ChatService.stop();
    }
    if (!ChatService.supported) return _say('این گزینه فقط روی گوشی اندروید کار می‌کند.');
    final ok = await ChatService.start();
    if (!mounted) return;
    ok ? _set(() => _p!.background = true) : _say('روشن نشد. اجازه‌ی اعلان را برای اپ باز کنید.');
  }

  Future<void> _time(bool start) async {
    final m = start ? _p!.from : _p!.to;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60));
    if (t != null) _set(() => start ? _p!.from = t.hour * 60 + t.minute : _p!.to = t.hour * 60 + t.minute);
  }

  static String _hm(int m) => faDigits('${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}');

  Widget _box(List<Widget> c) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Material(color: Colors.transparent, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: c)),
      );
  Widget _head(String t) => Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 4), child: Text(t, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)));

  @override
  Widget build(BuildContext context) {
    final p = _p;
    return Scaffold(
      backgroundColor: PromaxColors.cardBackground,
      appBar: AppBar(backgroundColor: PromaxColors.background, foregroundColor: Colors.white, title: const Text('اعلان پیام مشتری', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
      body: p == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              _box([
                SwitchListTile(
                  title: const Text('اعلان پیام تازه'),
                  value: p.on,
                  onChanged: (v) {
                    _set(() => p.on = v);
                    if (!v) ChatService.stop();
                    if (v) ChatAlert.askPermission();
                    if (v && p.background) ChatService.start();
                  },
                ),
                SwitchListTile(
                  title: const Text('وقتی اپ بسته است هم خبر بده'),
                  subtitle: const Text('یک اعلان کوچک همیشه بالای گوشی می‌ماند و کمی باتری مصرف می‌شود.', style: TextStyle(fontSize: 12.5, height: 1.7)),
                  value: p.background,
                  onChanged: p.on ? _background : null,
                ),
                SwitchListTile(title: const Text('نام مشتری در اعلان دیده شود'), value: p.showName, onChanged: p.on ? (v) => _set(() => p.showName = v) : null),
              ]),
              _box([
                _head('صدا'),
                RadioGroup<String>(
                  groupValue: p.sound,
                  onChanged: (v) {
                    if (v == null) return;
                    _set(() => p.sound = v);
                    ChatAlert.playSound(v);
                  },
                  child: Column(children: [
                    for (final s in alertSounds.entries)
                      RadioListTile<String>(value: s.key, title: Text(s.value), dense: true, secondary: s.key.startsWith('chat_') ? IconButton(tooltip: 'شنیدن ${s.value}', onPressed: () => ChatAlert.playSound(s.key), icon: const Icon(Icons.volume_up_outlined)) : null),
                  ]),
                ),
              ]),
              _box([
                _head('لرزش'),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [ButtonSegment(value: 0, label: Text('خاموش')), ButtonSegment(value: 1, label: Text('کوتاه')), ButtonSegment(value: 2, label: Text('بلند'))],
                    selected: {p.vibrate},
                    onSelectionChanged: (v) {
                      _set(() => p.vibrate = v.first);
                      if (v.first > 0) HapticFeedback.vibrate();
                    },
                  ),
                ),
              ]),
              _box([
                SwitchListTile(title: const Text('ساعت سکوت'), subtitle: const Text('در این ساعت‌ها اعلان نمی‌آید.', style: TextStyle(fontSize: 12.5)), value: p.quiet, onChanged: (v) => _set(() => p.quiet = v)),
                if (p.quiet)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Row(children: [
                      Expanded(child: OutlinedButton(onPressed: () => _time(true), child: Text('از ${_hm(p.from)}'))),
                      const SizedBox(width: 10),
                      Expanded(child: OutlinedButton(onPressed: () => _time(false), child: Text('تا ${_hm(p.to)}'))),
                    ]),
                  ),
              ]),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: PromaxColors.blueAction, minimumSize: const Size.fromHeight(50)),
                onPressed: () async {
                  await ChatAlert.askPermission();
                  await ChatAlert.show(p, 0, 'پیام تازه از رضا نمونه', 'این یک اعلان آزمایشی است');
                },
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('امتحان اعلان'),
              ),
            ]),
    );
  }
}
