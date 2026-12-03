import '../../../core/l10n/generated/app_localizations.dart';
import '../domain/entities/event_scan_result.dart';

/// The sentence shown after a student taps Confirm attendance.
String attendanceConfirmMessage(AppLocalizations l10n, EventScanResult result) {
  return switch (result.status) {
    EventScanStatus.confirmed => l10n.eventScanSuccess(result.points),
    EventScanStatus.alreadyScanned => l10n.eventScanErrorAlreadyScanned,
    EventScanStatus.notRegistered => l10n.eventScanErrorNotRegistered,
    EventScanStatus.notAccepted => l10n.eventScanErrorNotAccepted,
    EventScanStatus.notOpen => l10n.attendanceConfirmNotOpen,
    EventScanStatus.notStarted => l10n.attendanceConfirmNotStarted,
    EventScanStatus.tooFar => l10n.attendanceConfirmTooFar,
    EventScanStatus.locationUnavailable => l10n.attendanceConfirmLocationNeeded,
    _ => l10n.attendanceConfirmError,
  };
}
