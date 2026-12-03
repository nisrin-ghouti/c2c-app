/// True from the scheduled start through the scheduled end, inclusive.
///
/// Matches `confirm_own_attendance`: the tap is accepted once the event (or
/// session) has started, and refused after it has ended.
bool attendanceWindowOpen(DateTime startsAt, DateTime endsAt) {
  final now = DateTime.now();
  return !now.isBefore(startsAt) && !now.isAfter(endsAt);
}

/// True before the scheduled start. Matches `confirm_own_attendance`
/// (`now() < _starts`).
bool attendanceNotStartedYet(DateTime startsAt) =>
    DateTime.now().isBefore(startsAt);

/// True after the scheduled end. Matches `confirm_own_attendance`
/// (`now() > _ends`).
bool attendanceAlreadyEnded(DateTime endsAt) =>
    DateTime.now().isAfter(endsAt);
