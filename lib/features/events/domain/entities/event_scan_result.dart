/// Outcome of `scan_event_attendance` — mirrors `MeetingClaimStatus`'s
/// shape, giving the UI a rich enough status to show the exact spec
/// strings ("Scanning is closed.", "You scanned after the time limit.",
/// "You have already scanned this event. You cannot scan it again.").
enum EventScanStatus {
  confirmed,
  scanningClosed,
  expired,
  alreadyScanned,
  notRegistered,
  notAccepted,

  /// The self-confirm window is closed: the event or session has not started,
  /// or it has already ended.
  notOpen,

  /// The student is ready to confirm, but the event or session has not
  /// started yet.
  notStarted,

  /// The event has a map pin and the student is farther than the radius.
  tooFar,

  /// The event has a map pin and the phone could not read a location.
  locationUnavailable,
  invalid,
}

class EventScanResult {
  const EventScanResult({
    required this.status,
    this.points = 0,
    this.eventTitle,
  });

  final EventScanStatus status;
  final int points;
  final String? eventTitle;
}
