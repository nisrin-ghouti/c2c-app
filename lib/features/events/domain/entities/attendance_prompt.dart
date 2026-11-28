/// One local "confirm attendance" alert: a one-time event, or a single
/// session of a program. [startsAt] is when the phone should show it.
class AttendancePrompt {
  const AttendancePrompt({
    required this.eventId,
    required this.title,
    required this.startsAt,
    required this.endsAt,
    this.sessionId,
    this.latitude,
    this.longitude,
  });

  final String eventId;
  final String? sessionId;
  final String title;
  final DateTime startsAt;
  final DateTime endsAt;

  /// Null when the event only has a typed address. The alert is then shown
  /// without a distance check.
  final double? latitude;
  final double? longitude;

  bool get hasPin => latitude != null && longitude != null;
}
