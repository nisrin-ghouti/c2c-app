import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/usecases/attendance_place.dart';
import 'attendance_position.dart';

/// Whether the signed-in student is close enough to this pin to confirm.
///
/// One foreground reading. False when location is off or the student is
/// farther than [attendanceNearRadiusMeters]. A new pin (the admin moved
/// the event) is a new key, so the check runs again.
final atPinnedPlaceProvider = FutureProvider.autoDispose
    .family<bool, ({double latitude, double longitude})>((ref, pin) async {
      final here = await readAttendancePosition();
      if (here == null) return false;
      return attendanceWithinRadius(
        latitude: here.latitude,
        longitude: here.longitude,
        pinLatitude: pin.latitude,
        pinLongitude: pin.longitude,
      );
    });

/// The confirm button is on only during the event, and only at the pin
/// when one was saved. A typed address with no pin has nothing to measure,
/// so the time window alone decides.
bool confirmVisibleAtPlace(
  WidgetRef ref, {
  required bool windowOpen,
  required double? latitude,
  required double? longitude,
}) {
  if (!windowOpen) return false;
  if (!hasAttendancePin(latitude, longitude)) return true;
  return ref
          .watch(
            atPinnedPlaceProvider((
              latitude: latitude!,
              longitude: longitude!,
            )),
          )
          .valueOrNull ??
      false;
}
