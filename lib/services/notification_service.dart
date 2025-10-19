import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:adhan_dart/adhan_dart.dart';
import 'prayer_service.dart';

class NotificationService {
  static const String _notificationsEnabledKey = 'notifications_enabled';
  static const String _reminderMinutesKey = 'reminder_minutes';

  static FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static Future<void> initialize() async {
    tz_data.initializeTimeZones();

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initializationSettings =
        InitializationSettings(android: initializationSettingsAndroid);

    await flutterLocalNotificationsPlugin.initialize(initializationSettings);
  }

  static Future<bool> areNotificationsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_notificationsEnabledKey) ?? true;
  }

  static Future<void> setNotificationsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_notificationsEnabledKey, enabled);

    if (enabled) {
      await scheduleAllPrayerNotifications();
    } else {
      await cancelAllNotifications();
    }
  }

  static Future<int> getReminderMinutes() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_reminderMinutesKey) ?? 15;
  }

  static Future<void> setReminderMinutes(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_reminderMinutesKey, minutes);

    // Reschedule all notifications with the new reminder time
    if (await areNotificationsEnabled()) {
      await scheduleAllPrayerNotifications();
    }
  }

  static Future<void> cancelPrayerNotification(String prayerName) async {
    // Cancel today's notification
    await flutterLocalNotificationsPlugin.cancel(_getNotificationId(DateTime.now(), prayerName));

    // Cancel tomorrow's notification
    await flutterLocalNotificationsPlugin.cancel(_getNotificationId(DateTime.now().add(const Duration(days: 1)), prayerName));
  }

  static Future<void> schedulePrayerNotification(String prayerName) async {
    if (!await areNotificationsEnabled()) return;

    final coordinates = await PrayerService.getStoredCoordinates();
    if (coordinates == null) return;

    final reminderMinutes = await getReminderMinutes();

    // Cancel existing notification for this prayer first
    await cancelPrayerNotification(prayerName);

    // Schedule for today
    await _schedulePrayerNotificationForDateAndPrayer(DateTime.now(), coordinates, reminderMinutes, prayerName);

    // Schedule for tomorrow
    await _schedulePrayerNotificationForDateAndPrayer(
      DateTime.now().add(const Duration(days: 1)),
      coordinates,
      reminderMinutes,
      prayerName
    );
  }

  static Future<void> scheduleAllPrayerNotifications() async {
    await cancelAllNotifications();

    if (!await areNotificationsEnabled()) return;

    final coordinates = await PrayerService.getStoredCoordinates();
    if (coordinates == null) return;

    final reminderMinutes = await getReminderMinutes();

    // Schedule today's prayers
    await _schedulePrayerNotificationsForDate(DateTime.now(), coordinates, reminderMinutes);

    // Schedule tomorrow's prayers to ensure continuous notifications
    await _schedulePrayerNotificationsForDate(
      DateTime.now().add(const Duration(days: 1)),
      coordinates,
      reminderMinutes
    );
  }

  static Future<void> _schedulePrayerNotificationsForDate(
    DateTime date,
    Coordinates coordinates,
    int reminderMinutes,
  ) async {
    final prayerTimes = await PrayerService.getPrayerTimes(
      coordinates: coordinates,
      date: date,
    );

    if (prayerTimes == null) return;

    final prayerNames = await PrayerService.getPrayerNames();
    final prayerDateTimes = [
      prayerTimes.fajr,
      prayerTimes.dhuhr,
      prayerTimes.asr,
      prayerTimes.maghrib,
      prayerTimes.isha,
    ];

    for (int i = 0; i < prayerNames.length; i++) {
      final prayerName = prayerNames[i];
      final prayerTime = prayerDateTimes[i];

      // Skip if prayer time is null (can happen with invalid coordinates or edge cases)
      if (prayerTime == null) continue;

      final notificationTime = prayerTime.subtract(Duration(minutes: reminderMinutes));

      // Only schedule if the notification time is in the future
      if (notificationTime.isAfter(DateTime.now())) {
        await _schedulePrayerNotification(
          id: _getNotificationId(date, prayerName),
          title: 'Prayer Reminder',
          body: 'It\'s time for $prayerName prayer in $reminderMinutes minutes',
          scheduledTime: notificationTime,
          prayerName: prayerName,
        );
      }
    }
  }

  static Future<void> _schedulePrayerNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
    required String prayerName,
  }) async {
    const AndroidNotificationDetails androidPlatformChannelSpecifics =
        AndroidNotificationDetails(
      'prayer_reminders',
      'Prayer Reminders',
      channelDescription: 'Notifications for Islamic prayer times',
      importance: Importance.max,
      priority: Priority.high,
      showWhen: false,
      icon: '@mipmap/ic_launcher',
    );

    const NotificationDetails platformChannelSpecifics =
        NotificationDetails(android: androidPlatformChannelSpecifics);

    await flutterLocalNotificationsPlugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(scheduledTime, tz.local),
      platformChannelSpecifics,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  static int _getNotificationId(DateTime date, String prayerName) {
    final dateHash = date.day * 1000000 + date.month * 10000 + date.year;
    final prayerHash = prayerName.hashCode % 1000;
    return dateHash + prayerHash;
  }

  static Future<void> _schedulePrayerNotificationForDateAndPrayer(
    DateTime date,
    Coordinates coordinates,
    int reminderMinutes,
    String prayerName,
  ) async {
    final prayerTimes = await PrayerService.getPrayerTimes(
      coordinates: coordinates,
      date: date,
    );

    if (prayerTimes == null) return;

    final prayerNames = await PrayerService.getPrayerNames();
    final prayerIndex = prayerNames.indexOf(prayerName);

    if (prayerIndex == -1) return;

    final prayerDateTimes = [
      prayerTimes.fajr,
      prayerTimes.dhuhr,
      prayerTimes.asr,
      prayerTimes.maghrib,
      prayerTimes.isha,
    ];

    final prayerTime = prayerDateTimes[prayerIndex];

    // Skip if prayer time is null (can happen with invalid coordinates or edge cases)
    if (prayerTime == null) return;

    final notificationTime = prayerTime.subtract(Duration(minutes: reminderMinutes));

    // Only schedule if the notification time is in the future
    if (notificationTime.isAfter(DateTime.now())) {
      await _schedulePrayerNotification(
        id: _getNotificationId(date, prayerName),
        title: 'Prayer Reminder',
        body: 'It\'s time for $prayerName prayer in $reminderMinutes minutes',
        scheduledTime: notificationTime,
        prayerName: prayerName,
      );
    }
  }

  static Future<void> cancelAllNotifications() async {
    await flutterLocalNotificationsPlugin.cancelAll();
  }

  static Future<void> showTestNotification() async {
    const AndroidNotificationDetails androidPlatformChannelSpecifics =
        AndroidNotificationDetails(
      'test_notification',
      'Test Notifications',
      channelDescription: 'Test notifications for the app',
      importance: Importance.max,
      priority: Priority.high,
      showWhen: false,
    );

    const NotificationDetails platformChannelSpecifics =
        NotificationDetails(android: androidPlatformChannelSpecifics);

    await flutterLocalNotificationsPlugin.show(
      0,
      'Prayer Reminder App',
      'Test notification - notifications are working!',
      platformChannelSpecifics,
    );
  }

  static Future<bool> requestPermissions() async {
    final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
        FlutterLocalNotificationsPlugin();

    final AndroidFlutterLocalNotificationsPlugin? androidImplementation =
        flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (androidImplementation != null) {
      final bool? granted = await androidImplementation.requestNotificationsPermission();
      return granted ?? false;
    }

    return true; // iOS permissions are handled differently
  }
}
