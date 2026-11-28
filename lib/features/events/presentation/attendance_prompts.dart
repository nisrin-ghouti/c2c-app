import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/push/push_service.dart';
import '../domain/repositories/events_repository.dart';
import '../domain/usecases/attendance_window.dart';

/// Replaces the phone's confirm-attendance alerts with the student's current
/// registrations. No server job. An event that has not started yet is
/// scheduled for its start. An event already underway is shown immediately,
/// so opening the app during the event still raises the alert.
///
/// Failures leave whatever was already scheduled. Signing out clears them.
Future<void> syncAttendancePrompts({
  required bool signedIn,
  required String languageCode,
  required EventsRepository events,
  required PushService push,
}) async {
  if (!signedIn) {
    await push.clearAttendancePrompts();
    return;
  }

  try {
    final prompts = await events.listAttendancePrompts(languageCode);
    final l10n = lookupAppLocalizations(Locale(languageCode));
    final now = DateTime.now();
    final notifications = <ScheduledAttendanceNotification>[];

    for (final prompt in prompts) {
      final underway = attendanceWindowOpen(prompt.startsAt, prompt.endsAt);
      final upcoming = prompt.startsAt.isAfter(now);
      if (!underway && !upcoming) continue;
      final sessionId = prompt.sessionId;
      notifications.add(
        ScheduledAttendanceNotification(
          id: _attendanceNotificationId(prompt.eventId, sessionId),
          title: l10n.attendanceConfirmNotificationTitle,
          body: l10n.attendanceConfirmNotificationBody(prompt.title),
          when: underway ? now : prompt.startsAt,
          showNow: underway,
          payload: jsonEncode({
            'type': 'confirm_attendance',
            'event_id': prompt.eventId,
            'session_id': ?sessionId,
          }),
        ),
      );
      if (notifications.length >= 60) break;
    }

    await push.replaceAttendancePrompts(notifications);
  } catch (e) {
    debugPrint('Attendance prompts: sync failed: $e');
  }
}

/// Stable across app launches so opening the app again during the same event
/// replaces the existing alert instead of stacking another one.
int _attendanceNotificationId(String eventId, String? sessionId) {
  final raw = '$eventId|${sessionId ?? ''}';
  var hash = 0;
  for (final unit in raw.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return 800000 + (hash % 100000);
}
