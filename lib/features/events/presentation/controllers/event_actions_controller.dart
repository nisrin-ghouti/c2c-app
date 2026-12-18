import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/localization/locale_controller.dart';
import '../../../../core/push/push_service.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../home/presentation/controllers/home_controller.dart';
import '../../domain/entities/event_action_result.dart';
import '../../domain/entities/event_cancel_result.dart';
import '../../domain/entities/event_scan_result.dart';
import '../../domain/usecases/attendance_place.dart';
import '../../domain/usecases/attendance_window.dart';
import '../attendance_position.dart';
import '../attendance_prompts.dart';
import '../providers/events_providers.dart';

/// Tracks which event ids currently have an in-flight register/cancel/
/// delete request, so only that event's button shows a spinner.
class EventActionsController extends StateNotifier<Set<String>> {
  EventActionsController(this._ref) : super(const {});

  final Ref _ref;

  bool isBusy(String eventId) => state.contains(eventId);

  void _refreshLists() {
    _ref.invalidate(eventListProvider);
    _ref.invalidate(myEventsProvider);
    // The detail screen follows the live row through `eventByIdProvider`, so
    // without this the viewer's own register/cancel changed nothing on the
    // screen they just tapped: the CTA kept rendering the snapshot it was
    // pushed with — still offering Register — until the screen was closed and
    // reopened. Family: invalidating the provider clears every argument.
    _ref.invalidate(eventByIdProvider);
    // The viewer's own register/cancel moves the registration count, which is
    // what decides whether an event reads as full. `eventListProvider`'s
    // dependents recompute on their own; this family doesn't watch it.
    _ref.invalidate(eventRegistrationCountProvider);
    // Registering for a program makes the viewer a registrant who is not yet
    // accepted — exactly the "waiting for approval" state — so this has to be
    // re-read for the CTA to settle on it without a restart.
    _ref.invalidate(myAcceptedProgramIdsProvider);
    _ref.invalidate(eventSessionsProvider);
    _ref.invalidate(homeDashboardProvider);
  }

  void _syncPrompts() {
    final signedIn = _ref.read(currentAuthSessionProvider).userId != null;
    unawaited(syncAttendancePrompts(
      signedIn: signedIn,
      languageCode: _ref.read(localeControllerProvider).languageCode,
      events: _ref.read(eventsRepositoryProvider),
      push: _ref.read(pushServiceProvider),
    ));
  }

  Future<EventActionResult> register(String eventId) async {
    state = {...state, eventId};
    try {
      final result = await _ref.read(registerForEventProvider)(eventId);
      if (result == EventActionResult.ok) {
        _refreshLists();
        _syncPrompts();
      }
      return result;
    } finally {
      state = {...state}..remove(eventId);
    }
  }

  Future<EventCancelResult> cancel(String eventId) async {
    state = {...state, eventId};
    try {
      final result = await _ref.read(cancelEventRegistrationProvider)(eventId);
      if (result == EventCancelResult.ok) {
        _refreshLists();
        _syncPrompts();
      }
      return result;
    } finally {
      state = {...state}..remove(eventId);
    }
  }

  /// [sessionId] is the program session being confirmed. A one-time event
  /// leaves it null. The busy key is the session when there is one, so two
  /// sessions of the same program don't share a spinner.
  Future<EventScanResult> confirmAttendance(
    String eventId, {
    String? sessionId,
  }) async {
    final key = sessionId ?? eventId;
    state = {...state, key};
    try {
      // Time first. A student who is far away and early should hear that the
      // event has not started, not that they need to come closer.
      final timing = await _outsideConfirmWindow(eventId, sessionId);
      if (timing != null) return timing;
      final blocked = await _outsidePinnedPlace(eventId, sessionId);
      if (blocked != null) return blocked;
      final result = await _ref.read(confirmOwnAttendanceProvider)(
        eventId,
        sessionId: sessionId,
      );
      if (result.status == EventScanStatus.confirmed ||
          result.status == EventScanStatus.alreadyScanned) {
        _refreshLists();
        _syncPrompts();
      }
      return result;
    } finally {
      state = {...state}..remove(key);
    }
  }

  /// Null when the event has no pin, or the student is within range.
  /// A typed address with no pin is always allowed.
  Future<EventScanResult?> _outsidePinnedPlace(
    String eventId,
    String? sessionId,
  ) async {
    final events = _ref.read(eventsRepositoryProvider);
    double? latitude;
    double? longitude;
    if (sessionId != null) {
      final sessions = await events.getEventSessions(eventId);
      for (final session in sessions) {
        if (session.id != sessionId) continue;
        latitude = session.latitude;
        longitude = session.longitude;
        break;
      }
    } else {
      final event = await events.getEventById(eventId);
      latitude = event?.latitude;
      longitude = event?.longitude;
    }
    if (!hasAttendancePin(latitude, longitude)) return null;

    final here = await readAttendancePosition();
    if (here == null) {
      return const EventScanResult(
        status: EventScanStatus.locationUnavailable,
      );
    }
    if (!attendanceWithinRadius(
      latitude: here.latitude,
      longitude: here.longitude,
      pinLatitude: latitude!,
      pinLongitude: longitude!,
    )) {
      return const EventScanResult(status: EventScanStatus.tooFar);
    }
    return null;
  }

  /// Null while the confirm window is open. Before start asks the student to
  /// wait; after end reuses the closed-window status the server would return.
  Future<EventScanResult?> _outsideConfirmWindow(
    String eventId,
    String? sessionId,
  ) async {
    final events = _ref.read(eventsRepositoryProvider);
    DateTime? startsAt;
    DateTime? endsAt;
    if (sessionId != null) {
      final sessions = await events.getEventSessions(eventId);
      for (final session in sessions) {
        if (session.id != sessionId) continue;
        startsAt = session.startsAt;
        endsAt = session.endsAt;
        break;
      }
    } else {
      final event = await events.getEventById(eventId);
      startsAt = event?.startsAt;
      endsAt = event?.endsAt;
    }
    if (startsAt == null || endsAt == null) return null;
    if (attendanceNotStartedYet(startsAt)) {
      return const EventScanResult(status: EventScanStatus.notStarted);
    }
    if (attendanceAlreadyEnded(endsAt)) {
      return const EventScanResult(status: EventScanStatus.notOpen);
    }
    return null;
  }

  Future<bool> delete(String eventId) async {
    state = {...state, eventId};
    try {
      await _ref.read(deleteEventProvider)(eventId);
      _refreshLists();
      return true;
    } catch (_) {
      return false;
    } finally {
      state = {...state}..remove(eventId);
    }
  }
}

final eventActionsControllerProvider =
    StateNotifierProvider.autoDispose<EventActionsController, Set<String>>((
      ref,
    ) {
      return EventActionsController(ref);
    });
