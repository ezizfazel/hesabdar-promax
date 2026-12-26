// ضبط و پخش پیام صوتی.
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'chat.dart' show faDigits;
import 'main.dart' show PromaxColors;

String voiceTime(num s) => faDigits('${s.round() ~/ 60}:${(s.round() % 60).toString().padLeft(2, '0')}');

/// فقط یک صدا همزمان پخش می‌شود؛ وضعیت پخش با تازه شدن فهرست از بین نمی‌رود.
class VoicePlayer extends ChangeNotifier {
  VoicePlayer._() {
    _p.onPositionChanged.listen((d) {
      position = d.inMilliseconds / 1000;
      notifyListeners();
    });
    _p.onPlayerComplete.listen((_) => _reset());
  }
  static final VoicePlayer instance = VoicePlayer._();
  final AudioPlayer _p = AudioPlayer();
  String url = '';
  bool playing = false, failed = false;
  double position = 0;

  void _reset() {
    playing = false;
    position = 0;
    url = '';
    notifyListeners();
  }

  Future<void> toggle(String u) async {
    try {
      failed = false;
      if (url == u) {
        playing ? await _p.pause() : await _p.resume();
        playing = !playing;
      } else {
        await _p.stop();
        url = u;
        position = 0;
        playing = true;
        notifyListeners();
        await _p.play(UrlSource(u));
      }
    } catch (_) {
      playing = false;
      failed = true;
    }
    notifyListeners();
  }

  Future<void> seek(double sec) => _p.seek(Duration(milliseconds: (sec * 1000).round()));
  Future<void> stop() async {
    await _p.stop();
    _reset();
  }
}

class VoiceBubble extends StatelessWidget {
  final String url;
  final int seconds;
  final Color background, foreground;
  final VoidCallback? onLongPress;
  const VoiceBubble({super.key, required this.url, required this.seconds, required this.background, required this.foreground, this.onLongPress});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: VoicePlayer.instance,
        builder: (_, __) {
          final p = VoicePlayer.instance, mine = p.url == url;
          final pos = mine ? p.position.clamp(0, seconds).toDouble() : 0.0;
          return GestureDetector(
            onLongPress: onLongPress,
            child: Container(
              width: 236,
              padding: const EdgeInsets.fromLTRB(6, 4, 12, 4),
              decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(18)),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(children: [
                  IconButton(tooltip: mine && p.playing ? 'توقف صدا' : 'پخش پیام صوتی', onPressed: () => p.toggle(url), icon: Icon(mine && p.playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded, size: 36, color: foreground)),
                  Expanded(
                    child: SliderTheme(
                      data: SliderThemeData(trackHeight: 3, activeTrackColor: foreground, inactiveTrackColor: foreground.withAlpha(70), thumbColor: foreground, overlayShape: SliderComponentShape.noOverlay, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5)),
                      child: Slider(max: seconds.toDouble(), value: pos, onChanged: mine ? (x) => p.seek(x) : null),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(mine && p.failed ? 'خطا' : voiceTime(mine && pos > 0 ? seconds - pos : seconds), style: TextStyle(color: foreground, fontSize: 12.5)),
                ]),
              ),
            ),
          );
        },
      );
}

/// نوار ضبط؛ تا وقتی باز است جای کادر نوشتن می‌نشیند.
class VoiceRecorderBar extends StatefulWidget {
  final void Function(List<int> bytes, int seconds) onDone;
  final void Function(String? error) onCancel;
  const VoiceRecorderBar({super.key, required this.onDone, required this.onCancel});
  @override
  State<VoiceRecorderBar> createState() => _VoiceRecorderBarState();
}

class _VoiceRecorderBarState extends State<VoiceRecorderBar> {
  final _r = AudioRecorder();
  final _w = Stopwatch();
  Timer? _t;
  bool _ending = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _t?.cancel();
    _r.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      if (!await _r.hasPermission()) return widget.onCancel('اجازه‌ی میکروفون داده نشده. در تنظیمات گوشی روشنش کنید.');
      await VoicePlayer.instance.stop();
      final aac = await _r.isEncoderSupported(AudioEncoder.aacLc);
      final path = kIsWeb ? '' : '${(await getTemporaryDirectory()).path}/voice.m4a';
      await _r.start(RecordConfig(encoder: aac ? AudioEncoder.aacLc : AudioEncoder.opus, bitRate: 48000, sampleRate: aac ? 44100 : 48000, numChannels: 1), path: path);
      if (!mounted) return;
      _w.start();
      _t = Timer.periodic(const Duration(milliseconds: 300), (_) {
        if (_w.elapsed.inSeconds >= 180) _end(true);
        if (mounted) setState(() {});
      });
      setState(() {});
    } catch (_) {
      widget.onCancel('ضبط صدا شروع نشد. دوباره امتحان کنید.');
    }
  }

  Future<void> _end(bool send) async {
    if (_ending) return;
    _ending = true;
    _t?.cancel();
    _w.stop();
    final path = await _r.stop();
    if (!send || path == null) return widget.onCancel(null);
    if (_w.elapsedMilliseconds < 800) return widget.onCancel('خیلی کوتاه بود. دوباره ضبط کنید.');
    final b = await XFile(path).readAsBytes();
    widget.onDone(b, max1(_w.elapsedMilliseconds / 1000));
  }

  static int max1(double s) => s < 1 ? 1 : s.round();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        child: Row(children: [
          IconButton(tooltip: 'دور انداختن صدا', onPressed: () => _end(false), icon: const Icon(Icons.delete_outline_rounded, color: PromaxColors.alertText)),
          const Icon(Icons.fiber_manual_record_rounded, size: 14, color: PromaxColors.alertText),
          const SizedBox(width: 8),
          Text(voiceTime(_w.elapsed.inSeconds), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(width: 12),
          const Expanded(child: Text('در حال ضبط', style: TextStyle(color: PromaxColors.textMuted))),
          IconButton.filled(
            onPressed: () => _end(true),
            tooltip: 'فرستادن صدا',
            style: IconButton.styleFrom(backgroundColor: PromaxColors.blueAction, minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            icon: const Icon(Icons.send_rounded, color: Colors.white),
          ),
        ]),
      );
}
