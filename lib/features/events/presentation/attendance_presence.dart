import '../domain/usecases/attendance_place.dart';

/// Whether the Confirm attendance control should be on screen.
///
/// After the event ends it stays hidden. Distance is checked when the
/// student taps, so someone farther than [attendanceNearRadiusMeters] can
/// still press the button and read that they need to come closer. A typed
/// address with no pin has nothing to measure, so the live time window
/// alone decides. Before the start, a tap explains that they need to wait.
bool confirmVisibleAtPlace({
  required bool windowOpen,
  required bool hasEnded,
  required double? latitude,
  required double? longitude,
}) {
  if (hasEnded) return false;
  if (!hasAttendancePin(latitude, longitude)) return windowOpen;
  return true;
}
