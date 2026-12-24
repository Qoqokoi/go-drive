import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static String? _lastKey;
  static DateTime? _lastShownAt;

  static Future<void> init() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: androidInit);
    await _plugin.initialize(settings: settings);

    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  static Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async {
    final key = '$id|$title|$body';
    final now = DateTime.now();
    if (_lastKey == key &&
        _lastShownAt != null &&
        now.difference(_lastShownAt!) < const Duration(seconds: 2)) {
      return;
    }
    _lastKey = key;
    _lastShownAt = now;

    const androidDetails = AndroidNotificationDetails(
      'go_drive_channel',
      'Notifikasi Go-Drive',
      channelDescription: 'Status reservasi dan pembayaran Go-Drive',
      importance: Importance.high,
      priority: Priority.high,
    );
    const details = NotificationDetails(android: androidDetails);
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
    );
  }

  static Future<void> cancelAll() async {
    _lastKey = null;
    _lastShownAt = null;
    await _plugin.cancelAll();
  }
}
