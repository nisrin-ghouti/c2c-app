/// One local "confirm attendance" alert: a one-time event, or a single
/// session of a program. [startsAt] is when the phone should show it.
class AttendancePrompt {
  const AttendancePrompt({
    required this.eventId,
    required this.title,
    required this.startsAt,
    required this.endsAt,
    this.sessionId,
  });

  final String eventId;
  final String? sessionId;
  final String title;
  final DateTime startsAt;
  final DateTime endsAt;
}
