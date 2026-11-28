import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../attendance_confirm_message.dart';
import '../controllers/event_actions_controller.dart';
import '../providers/events_providers.dart';
import 'event_detail_screen.dart';

/// Resolves a shared event link (`AppConfig.eventShareUrl`) to the real
/// [EventDetailScreen].
///
/// Every in-app route into an event detail already holds the `CampusEvent` and
/// pushes `EventDetailScreen` directly; this exists only for the one entry
/// point that has nothing but an id. It fetches through `eventByIdProvider`,
/// the same RLS-gated read every other screen uses, so an event the viewer
/// isn't entitled to simply comes back null and renders the not-found state —
/// a forwarded link can't reveal a private event, and nothing about it needs a
/// separate permission check here.
class EventByIdScreen extends ConsumerStatefulWidget {
  const EventByIdScreen({
    super.key,
    required this.eventId,
    this.confirmOnOpen = false,
    this.confirmSessionId,
  });

  final String eventId;

  /// The confirm-attendance notification opened this screen. The tap records
  /// attendance once; refreshing the event afterwards must not record it again.
  final bool confirmOnOpen;
  final String? confirmSessionId;

  @override
  ConsumerState<EventByIdScreen> createState() => _EventByIdScreenState();
}

class _EventByIdScreenState extends ConsumerState<EventByIdScreen> {
  var _confirmedFromNotification = false;

  @override
  void initState() {
    super.initState();
    if (!widget.confirmOnOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _confirmFromNotification());
  }

  Future<void> _confirmFromNotification() async {
    if (_confirmedFromNotification || !mounted) return;
    _confirmedFromNotification = true;
    final l10n = AppLocalizations.of(context);
    final result = await ref
        .read(eventActionsControllerProvider.notifier)
        .confirmAttendance(
          widget.eventId,
          sessionId: widget.confirmSessionId,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(attendanceConfirmMessage(l10n, result))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Keeps the confirm request alive while this route is open. The provider
    // is autoDispose, and a notification tap confirms before the detail
    // screen — the thing that otherwise watches it — has been built.
    ref.watch(eventActionsControllerProvider);
    final eventAsync = ref.watch(eventByIdProvider(widget.eventId));

    return eventAsync.when(
      loading: () => const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: CircularProgressIndicator()),
      ),
      // A failed fetch is indistinguishable from "not for you" as far as the
      // viewer is concerned, and saying which would leak whether the event
      // exists. Both render the same message.
      error: (_, _) => _NotFound(l10n: l10n),
      data: (event) {
        if (event == null) return _NotFound(l10n: l10n);
        return EventDetailScreen(event: event);
      },
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: AppColors.foreground,
        elevation: 0,
        title: Text(l10n.eventNotFoundTitle),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.event_busy_outlined,
                size: 44,
                color: AppColors.mutedForeground,
              ),
              const SizedBox(height: 12),
              Text(
                l10n.eventNotFoundMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.mutedForeground),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
