/// True from the scheduled start through the scheduled end, inclusive.
///
/// Matches `confirm_own_attendance`: the tap is accepted once the event (or
/// session) has started, and refused after it has ended.
bool attendanceWindowOpen(DateTime startsAt, DateTime endsAt) {
  final now = DateTime.now();
  return !now.isBefore(startsAt) && !now.isAfter(endsAt);
}
