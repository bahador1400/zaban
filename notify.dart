import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// نوتیفیکیشن روزانه «وقت مرور لغت‌هاست»
class Notify {
  static final _p = FlutterLocalNotificationsPlugin();

  static Future<void> init({int hour = 20, int minute = 0}) async {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Tehran'));
    await _p.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    ));
    await _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    var t = tz.TZDateTime.now(tz.local);
    t = tz.TZDateTime(tz.local, t.year, t.month, t.day, hour, minute);
    if (t.isBefore(tz.TZDateTime.now(tz.local))) t = t.add(const Duration(days: 1));
    await _p.zonedSchedule(
      1, 'لغت امروز', 'وقت مرور لغت‌هاست 📚', t,
      const NotificationDetails(
        android: AndroidNotificationDetails('daily', 'یادآور روزانه'),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }
}
