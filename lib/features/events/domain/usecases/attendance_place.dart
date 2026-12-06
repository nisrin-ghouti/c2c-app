import 'dart:math' as math;

/// Indoor GPS is often off by a few dozen meters, so 200m still means
/// "at this place" without requiring an exact pin match.
const attendanceNearRadiusMeters = 200.0;

bool hasAttendancePin(double? latitude, double? longitude) =>
    latitude != null && longitude != null;

double attendanceDistanceMeters(
  double latitude,
  double longitude,
  double otherLatitude,
  double otherLongitude,
) {
  const earthRadiusMeters = 6371000.0;
  final lat1 = latitude * math.pi / 180;
  final lat2 = otherLatitude * math.pi / 180;
  final dLat = (otherLatitude - latitude) * math.pi / 180;
  final dLon = (otherLongitude - longitude) * math.pi / 180;
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLon / 2), 2);
  return earthRadiusMeters * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

bool attendanceWithinRadius({
  required double latitude,
  required double longitude,
  required double pinLatitude,
  required double pinLongitude,
}) {
  return attendanceDistanceMeters(
        latitude,
        longitude,
        pinLatitude,
        pinLongitude,
      ) <=
      attendanceNearRadiusMeters;
}

/// A typed address with no pin returns null, and the alert is not limited
/// by distance.
({double latitude, double longitude})? attendancePin({
  double? latitude,
  double? longitude,
}) {
  if (!hasAttendancePin(latitude, longitude)) return null;
  return (latitude: latitude!, longitude: longitude!);
}
