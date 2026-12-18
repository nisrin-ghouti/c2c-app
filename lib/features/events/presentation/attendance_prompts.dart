import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/push/push_service.dart';
import '../domain/repositories/events_repository.dart';
import '../domain/usecases/attendance_place.dart';
import '../domain/usecases/attendance_window.dart';
import 'attendance_position.dart';

/// Replaces the phone's confirm-attendance alerts with the student's current
/// registrations. No server job. An event that has not started yet is
/// scheduled for its start. An event already underway is shown immediately,
/// so opening the app during the event still raises the alert.
///
/// An event with a map pin is different: the alert is shown only while the
/// app is open during the event and the student is within 100 meters.
/// A typed address with no pin is unchanged.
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
    // A pin can only be checked while the app is open. Read the location
    // once, and only when an event that has a pin is already underway.
    final needsFix = prompts.any(
      (prompt) =>
          prompt.hasPin && attendanceWindowOpen(prompt.startsAt, prompt.endsAt),
    );
    final here = needsFix ? await readAttendancePosition() : null;

    for (final prompt in prompts) {
      final underway = attendanceWindowOpen(prompt.startsAt, prompt.endsAt);
      final upcoming = prompt.startsAt.isAfter(now);
      if (!underway && !upcoming) continue;
      // A saved pin is not scheduled ahead: at the start time the phone
      // cannot read a location without a background job. The alert appears
      // when the app is opened during the event and the student is nearby.
      // No pin keeps the previous behaviour, including a typed address.
      if (prompt.hasPin) {
        if (!underway) continue;
        final fix = here;
        final pinLatitude = prompt.latitude;
        final pinLongitude = prompt.longitude;
        if (fix == null ||
            pinLatitude == null ||
            pinLongitude == null ||
            !attendanceWithinRadius(
              latitude: fix.latitude,
              longitude: fix.longitude,
              pinLatitude: pinLatitude,
              pinLongitude: pinLongitude,
            )) {
          continue;
        }
      }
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
