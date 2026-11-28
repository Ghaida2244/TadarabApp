import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/calendar_event.dart';
import '../theme/app_theme.dart';
import '../utils/event_time.dart';

/// Returns the event reminder's title: the event name, plus the course
/// name after " · " when [courseName] is given.
String eventReminderTitle(String eventName, String? courseName) {
  final name = eventName.trim();
  final course = courseName?.trim() ?? '';
  return course.isEmpty ? name : '$name · $course';
}

/// Returns the event reminder's body text: a fixed opening sentence, then
/// when [event] happens relative to [fireTime] ("today", "tomorrow", or a
/// short date) and its time.
String eventReminderBody(CalendarEvent event, DateTime fireTime) {
  final when = eventDateTime(event);
  final time = formatStoredTimeForDisplay(event.eventTime);

  if (isSameDay(when, fireTime)) {
    return "Don't forget your upcoming event today at $time.";
  }
  if (isSameDay(when, fireTime.add(const Duration(days: 1)))) {
    return "Don't forget your upcoming event tomorrow at $time.";
  }
  final date = _shortEventDate(when, fireTime);
  return "Don't forget your upcoming event on $date at $time.";
}

/// Returns a short date string for the reminder body, like `"Nov 1"` or
/// `"Jan 5, 2027"` when [date] falls in a different year than [fireTime].
String _shortEventDate(DateTime date, DateTime fireTime) {
  final month = kMonthNames[date.month - 1].substring(0, 3);
  return date.year == fireTime.year
      ? '$month ${date.day}'
      : '$month ${date.day}, ${date.year}';
}

/// The daily study reminder's notification title.
const kStudyReminderTitle = 'Time to Study!';

/// The daily study reminder's notification body.
const kStudyReminderBody = 'Open Tadarab and continue your learning journey.';

/// The fixed notification ID reserved for the daily study reminder.
/// Negative on purpose, since [notificationIdFor] only ever returns a
/// non-negative value, so this can never collide with an event's ID.
const int kStudyReminderNotificationId = -1;

/// Schedules and cancels the local notification for a calendar event's
/// reminder, and the student's daily study reminder. Every method
/// swallows platform errors rather than throwing, since a reminder is a
/// convenience on top of the event it belongs to; success or failure is
/// reported through the return value instead.
class ReminderScheduler {
  /// Creates the scheduler. [plugin] can be replaced during testing; the
  /// real shared plugin is used when not given.
  ReminderScheduler({FlutterLocalNotificationsPlugin? plugin})
    : _pluginOverride = plugin;

  /// A test-supplied notifications plugin; null means use the shared one.
  final FlutterLocalNotificationsPlugin? _pluginOverride;

  /// The one real plugin instance shared by every scheduler.
  static final FlutterLocalNotificationsPlugin _sharedPlugin =
      FlutterLocalNotificationsPlugin();

  // Returns the test override when given, otherwise the shared plugin.
  FlutterLocalNotificationsPlugin get _plugin =>
      _pluginOverride ?? _sharedPlugin;

  /// Whether the plugin and time zone have already been set up.
  bool _initialized = false;

  /// The Android notification channel for event reminders.
  static const _androidDetails = AndroidNotificationDetails(
    'event_reminders',
    'Event reminders',
    channelDescription: 'Reminders for events you added to your calendar.',
    importance: Importance.high,
    priority: Priority.high,
    color: AppColors.navy,
  );

  /// The Android notification channel for the daily study reminder, kept
  /// separate so a student can silence one without losing the other.
  static const _studyAndroidDetails = AndroidNotificationDetails(
    'study_reminder',
    'Daily study reminder',
    channelDescription: 'Your daily nudge to open Tadarab and study.',
    importance: Importance.high,
    priority: Priority.high,
    color: AppColors.navy,
  );

  /// Loads the time zone database and points it at the device's zone, so
  /// reminders fire at the right local time.
  Future<void> init() async {
    // Skip setup when it already ran.
    if (_initialized) return;
    try {
      tz_data.initializeTimeZones();
      final localZone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(localZone.identifier));
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_notification'),
        ),
      );
      _initialized = true;
    } catch (_) {
      // Leave initialization false; scheduling will report failure instead.
    }
  }

  /// Asks for the Android notification permission. Returns false if the
  /// student declines or the platform call fails.
  Future<bool> requestPermission() async {
    await init();
    if (!_initialized) return false;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android == null) return false;
      return await android.requestNotificationsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Schedules [event]'s reminder. Returns false, without throwing, when
  /// the event has no usable reminder, its fire time has already passed,
  /// or the platform refuses the request. [courseName] is the linked
  /// course's display name, used in the title; pass null when the event
  /// has no course or the name can't be resolved.
  Future<bool> scheduleReminder(
    CalendarEvent event, {
    String? courseName,
  }) async {
    // Work out when the reminder should fire.
    final fireTime = reminderFireTime(event);
    if (fireTime == null) return false;

    await init();
    if (!_initialized) return false;

    // Stop if the fire time has already passed.
    final scheduled = tz.TZDateTime.from(fireTime, tz.local);
    if (!scheduled.isAfter(tz.TZDateTime.now(tz.local))) return false;

    try {
      // Schedule the event reminder notification.
      await _plugin.zonedSchedule(
        id: notificationIdFor(event.eventId),
        title: eventReminderTitle(event.eventName, courseName),
        body: eventReminderBody(event, fireTime),
        scheduledDate: scheduled,
        notificationDetails: const NotificationDetails(
          android: _androidDetails,
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Cancels a previously scheduled event reminder. Safe to call for an
  /// event that never had one.
  Future<void> cancelReminder(String eventId) async {
    try {
      await _plugin.cancel(id: notificationIdFor(eventId));
    } catch (_) {
      // Nothing to do; the reminder is gone either way.
    }
  }

  /// Schedules the daily study reminder for [time], replacing any
  /// previous one, and reports whether it was actually set. Repeats every
  /// day at the same time; the first occurrence is today if [time] is
  /// still ahead, otherwise tomorrow.
  Future<bool> scheduleDailyStudyReminder(TimeOfDay time) async {
    await init();
    if (!_initialized) return false;

    try {
      // Schedule the daily study reminder notification.
      await _plugin.zonedSchedule(
        id: kStudyReminderNotificationId,
        title: kStudyReminderTitle,
        body: kStudyReminderBody,
        scheduledDate: _nextOccurrenceOf(time),
        notificationDetails: const NotificationDetails(
          android: _studyAndroidDetails,
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        // Makes it repeat daily instead of firing only once.
        matchDateTimeComponents: DateTimeComponents.time,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Cancels the daily study reminder. Safe to call when none is set.
  Future<void> cancelDailyStudyReminder() async {
    try {
      await _plugin.cancel(id: kStudyReminderNotificationId);
    } catch (_) {
      // Nothing to do; the reminder is gone either way.
    }
  }

  /// Returns the next moment the clock reads [time], today or tomorrow.
  tz.TZDateTime _nextOccurrenceOf(TimeOfDay time) {
    final now = tz.TZDateTime.now(tz.local);
    var next = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    // Push to tomorrow when today's occurrence has already passed.
    if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
    return next;
  }
}

/// Returns a fixed notification ID for an event, derived from its
/// document ID, so a reminder can be cancelled later without storing a
/// second identifier alongside it.
int notificationIdFor(String eventId) => eventId.hashCode & 0x7FFFFFFF;
