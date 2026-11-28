import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/push/push_service.dart';
import '../domain/repositories/events_repository.dart';

/// Replaces the phone's confirm-attendance alerts with the student's current
/// registrations. No server job: the next time the app is open, it schedules
/// one local notification per upcoming event or session.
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
    final scheduled = <ScheduledAttendanceNotification>[];

    for (final prompt in prompts) {
      if (!prompt.startsAt.isAfter(now)) continue;
      final sessionId = prompt.sessionId;
      scheduled.add(
        ScheduledAttendanceNotification(
          id: 900000 + scheduled.length,
          title: l10n.attendanceConfirmNotificationTitle,
          body: l10n.attendanceConfirmNotificationBody(prompt.title),
          when: prompt.startsAt,
          payload: jsonEncode({
            'type': 'confirm_attendance',
            'event_id': prompt.eventId,
            'session_id': ?sessionId,
          }),
        ),
      );
      if (scheduled.length >= 60) break;
    }

    await push.replaceAttendancePrompts(scheduled);
  } catch (e) {
    debugPrint('Attendance prompts: sync failed: $e');
  }
}
