// سرویس پس‌زمینه‌ی اندروید: وقتی اپ بسته است هم پیام تازه را بررسی می‌کند.
import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import 'api.dart';
import 'chat.dart' show chatUrl;
import 'chat_alert.dart';

@pragma('vm:entry-point')
void chatServiceMain() => FlutterForegroundTask.setTaskHandler(ChatTaskHandler());

class ChatTaskHandler extends TaskHandler {
  bool _busy = false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    await Api.restoreToken();
    await ChatAlert.initPlugin();
  }

  @override
  void onRepeatEvent(DateTime timestamp) => _check();

  Future<void> _check() async {
    if (_busy) return;
    _busy = true;
    try {
      // اگر از حسابدار خارج شده باشند توکنی نیست و سرویس خاموش می‌شود
      if (!await Api.restoreToken()) {
        await FlutterForegroundTask.stopService();
        return;
      }
      if (await FlutterForegroundTask.isAppOnForeground) return; // خود اپ خبر می‌دهد
      final d = await Api.chat(chatUrl, {'a': 'o_count'});
      if (d['code'] == 401 || d['code'] == 403) {
        await FlutterForegroundTask.stopService();
        return;
      }
      await ChatAlert.onCount(d);
    } finally {
      _busy = false;
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

class ChatService {
  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> start() async {
    if (!supported) return false;
    if (await FlutterForegroundTask.isRunningService) return true;
    if (await FlutterForegroundTask.checkNotificationPermission() != NotificationPermission.granted) {
      if (await FlutterForegroundTask.requestNotificationPermission() != NotificationPermission.granted) return false;
    }
    // بدون این اجازه، بعضی گوشی‌ها با خاموش شدن صفحه سرویس را می‌خوابانند
    if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(channelId: 'chat_service', channelName: 'روشن بودن گفتگو', channelImportance: NotificationChannelImportance.MIN, priority: NotificationPriority.MIN),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(eventAction: ForegroundTaskEventAction.repeat(40000), autoRunOnBoot: true, autoRunOnMyPackageReplaced: true, allowWakeLock: true, allowWifiLock: false),
    );
    final r = await FlutterForegroundTask.startService(serviceId: 4101, serviceTypes: const [ForegroundServiceTypes.remoteMessaging], notificationTitle: 'حسابدار پرومکس', notificationText: 'منتظر پیام مشتری‌ها', callback: chatServiceMain);
    return r is ServiceRequestSuccess;
  }

  static Future<void> stop() async {
    if (supported && await FlutterForegroundTask.isRunningService) await FlutterForegroundTask.stopService();
  }
}
