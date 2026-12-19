import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:showcaseview/showcaseview.dart';
import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_gradients.dart';
import '../../../../core/utils/initials.dart';
import '../../../../core/widgets/app_header_bar.dart';
import '../../../../core/widgets/initials_avatar.dart';
import '../../../events/domain/entities/campus_event.dart';
import '../../../events/presentation/widgets/campus_event_card.dart';
import '../../../onboarding/domain/entities/demo_key.dart';
import '../../../onboarding/presentation/controllers/demo_flags_controller.dart';
import '../../../onboarding/presentation/controllers/guided_matching_tour_controller.dart';
import '../../../onboarding/presentation/controllers/home_coach_mark_controller.dart';
import '../../../onboarding/presentation/home_coach_mark_keys.dart';
import '../../../onboarding/presentation/widgets/contextual_showcase.dart';
import '../../../onboarding/presentation/widgets/tour_intro_overlay.dart';
import '../../../points/presentation/providers/scanning_tab_provider.dart';
import '../../../events/presentation/providers/events_providers.dart';
import '../../../points/domain/entities/champions_announcement.dart';
import '../../../points/presentation/providers/points_providers.dart';
import '../../../points/presentation/widgets/month_announcement_dialog.dart';
import '../../../points/presentation/widgets/winner_bonus_dialog.dart';
import '../../../profile/presentation/providers/profile_providers.dart';
import '../../domain/entities/home_dashboard.dart';
import '../controllers/home_controller.dart';
import '../widgets/home_stat_card.dart';
import '../widgets/points_badge.dart';

/// How far the stat-card row hangs below the hero card's bottom edge.
const double _statCardOverhang = 46;

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _tourLaunchScheduled = false;

  /// One spotlight on the Home ? button, after the signed-in welcome.
  /// The Help walk does not include this step.
  Future<void> _showFirstRunHelpSpotlight() async {
    final view = ShowcaseView.get();
    final done = Completer<void>();
    late final VoidCallback onFinish;
    late final OnDismissCallback onDismiss;

    void complete() {
      if (done.isCompleted) return;
      done.complete();
      scheduleMicrotask(() {
        view.removeOnFinishCallback(onFinish);
        view.removeOnDismissCallback(onDismiss);
      });
    }

    onFinish = complete;
    onDismiss = (_) => complete();
    view.addOnFinishCallback(onFinish);
    view.addOnDismissCallback(onDismiss);

    var started = false;
    for (var i = 0; i < 15; i++) {
      if (!mounted) break;
      if (view.isTargetRendered(HomeCoachMarkKeys.homeHelpButton)) {
        view.startShowCase([HomeCoachMarkKeys.homeHelpButton]);
        started = true;
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    if (!started) {
      complete();
      return;
    }
    await done.future;
  }

  void _startHomeCoachMarkTour(ProviderContainer container) {
    final epoch = container.read(tourEpochProvider);
    late VoidCallback homeFinishListener;
    homeFinishListener = () {
      // Deferred: showcaseview invokes these with `for (final cb in
      // _onFinishCallbacks)`, and mutating that list inside a callback throws
      // ConcurrentModificationError on the next moveNext(), silently skipping
      // every callback after this one — including the tour's own listener.
      scheduleMicrotask(
        () => ShowcaseView.get().removeOnFinishCallback(homeFinishListener),
      );
      if (!mainTourStillCurrent(container, epoch)) return;
      container
          .read(demoFlagsControllerProvider)
          .markSeen(DemoKey.accessibility);
      container.read(homeCoachMarkControllerProvider.notifier).markSeen();
    };
    ShowcaseView.get().addOnFinishCallback(homeFinishListener);
    ShowcaseView.get().startShowCase(HomeCoachMarkKeys.homeButtonTourOrder);
  }

  Future<void> _showChampionsAnnouncements(
    BuildContext context,
    WidgetRef ref,
    ChampionsAnnouncement announcement,
  ) async {
    // Never interrupt a running showcase. These dialogs are triggered by an
    // async provider settling, so they can land in the middle of the first-run
    // tour, cover the spotlight and leave the sequence stranded. The
    // announcement stays unseen and shows next time Home is opened.
    if (ShowcaseView.get().isShowcaseRunning) return;

    // Winner popup first (personal, only for top 3), then the general one —
    // both "OK only", each marked seen individually so a re-render never
    // re-shows one the user already dismissed.
    if (announcement.hasUnseenWinner && announcement.amIWinner) {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => WinnerBonusDialog(announcement: announcement),
      );
      if (!mounted) return;
      await ref.read(markChampionsAnnouncementSeenProvider)(
        general: false,
        winner: true,
      );
    }
    if (!context.mounted) return;
    if (announcement.hasUnseenGeneral) {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => MonthAnnouncementDialog(announcement: announcement),
      );
      if (!mounted) return;
      await ref.read(markChampionsAnnouncementSeenProvider)(
        general: true,
        winner: false,
      );
    }
    if (!mounted) return;
    ref.invalidate(championsAnnouncementProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final dashboardAsync = ref.watch(homeDashboardProvider);

    dismissPushedRoutesOnTourReplay(context, ref);

    ref.listen(championsAnnouncementProvider, (previous, next) {
      final announcement = next.valueOrNull;
      if (announcement != null && announcement.hasAnyUnseen) {
        _showChampionsAnnouncements(context, ref, announcement);
      }
    });

    // First sign-in shows the success dialog, then the app. The guide starts
    // only from this tab's header button, and it stays on Home.
    final hasSeenHomeTour = ref.watch(hasSeenHomeCoachMarkProvider);
    if (hasSeenHomeTour) {
      _tourLaunchScheduled = false;
    } else if (!_tourLaunchScheduled) {
      _tourLaunchScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!context.mounted) return;
        final container = ProviderScope.containerOf(context, listen: false);

        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => TourIntroOverlay(
            onNext: () => Navigator.of(dialogContext).pop(),
            onClose: () => Navigator.of(dialogContext).pop(),
          ),
        );
        if (!context.mounted) return;

        await _showFirstRunHelpSpotlight();

        // Mark accessibility seen before the Home flag, or the floating
        // button's own demo starts the moment the guide is recorded as seen.
        await container
            .read(demoFlagsControllerProvider)
            .markSeen(DemoKey.accessibility);
        closeMainTour(container);
      });
    }

    ref.listen(tabGuideRequestProvider, (previous, next) {
      if (next != TabGuideTarget.home) return;
      ref.read(tabGuideRequestProvider.notifier).state = null;
      _startHomeCoachMarkTour(
        ProviderScope.containerOf(context, listen: false),
      );
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppHeaderBar(
        title: l10n.navHome,
        onOpenGuide: () {
          final view = ShowcaseView.get();
          if (view.isShowcaseRunning &&
              view.getActiveShowcaseKey == HomeCoachMarkKeys.homeHelpButton) {
            return;
          }
          requestTabGuide(ref, TabGuideTarget.home);
        },
        wrapGuideButton: (child) => ContextualShowcase(
          showcaseKey: HomeCoachMarkKeys.homeHelpButton,
          title: l10n.tourHomeHelpTitle,
          description: l10n.tourHomeHelpDescription,
          child: child,
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(homeDashboardProvider.future),
          child: dashboardAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stackTrace) => ListView(
              children: [
                const SizedBox(height: 120),
                Icon(
                  Icons.error_outline,
                  color: AppColors.destructive,
                  size: 40,
                ),
                const SizedBox(height: 12),
                Center(
                  child: Text(l10n.homeLoadError, textAlign: TextAlign.center),
                ),
              ],
            ),
            data: (dashboard) {
              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: _Hero(dashboard: dashboard, l10n: l10n),
                  ),
                  // Reserves the space the stat cards hang into below the hero.
                  const SliverToBoxAdapter(
                    child: SizedBox(height: _statCardOverhang + 8),
                  ),
                  SliverToBoxAdapter(child: _HomeShortcutRow(l10n: l10n)),
                  SliverToBoxAdapter(
                    child: TourShowcase(
                      showcaseKey: HomeCoachMarkKeys.homeEvents,
                      title: l10n.tourEventsNextMonthTitle,
                      description: l10n.tourEventsNextMonthDescription,
                      // Above the list. A tooltip underneath this block is
                      // what the guide scrolled past in Hebrew and Arabic.
                      tooltipPosition: TooltipPosition.top,
                      child: _CampusEventsSection(l10n: l10n),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Hero extends ConsumerWidget {
  const _Hero({required this.dashboard, required this.l10n});

  final HomeDashboard dashboard;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider).valueOrNull;

    // The stat cards sit in a Stack so they can hang below the gradient card's
    // bottom edge (half on the card, half on the page background).
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          // Extra bottom padding leaves room for the portion of the (fairly
          // tall, two-line-label) stat cards that overlaps the hero, so the
          // champions button clears them. Must be >= cardHeight - overhang.
          padding: EdgeInsets.fromLTRB(16, 12, 16, _statCardOverhang + 58),
          decoration: const BoxDecoration(
            gradient: AppGradients.hero,
            borderRadius: BorderRadius.only(
              bottomLeft: Radius.circular(32),
              bottomRight: Radius.circular(32),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Greeting, with the user's avatar directly beneath it.
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (dashboard.greetingName.isNotEmpty)
                          Text(
                            '👋 ${l10n.homeGreeting(dashboard.greetingName)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        const SizedBox(height: 10),
                        InitialsAvatar(
                          initials: initialsOf(
                            profile?.fullName.isNotEmpty == true
                                ? profile!.fullName
                                : dashboard.greetingName,
                          ),
                          hue: profile?.avatarHue ?? 220,
                          imageUrl: profile?.avatarUrl,
                          size: 48,
                        ),
                      ],
                    ),
                  ),
                  TourShowcase(
                    showcaseKey: HomeCoachMarkKeys.pointsBadge,
                    title: l10n.tourPointsTitle,
                    description: l10n.tourPointsDescription,
                    child: PointsBadge(points: dashboard.summary.points),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                l10n.homeHeroTitle,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TourShowcase(
                  showcaseKey: HomeCoachMarkKeys.championsButton,
                  title: l10n.tourChampionsTitle,
                  description: l10n.tourChampionsDescription,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      // Force the Champions tab, then switch to the Scanning
                      // branch — so this always lands on Champions even if Scan
                      // was the last tab open there.
                      ref.read(scanningTabRequestProvider.notifier).state =
                          ScanningTab.champions;
                      context.go(AppRoutes.connect);
                    },
                    style: OutlinedButton.styleFrom(
                      backgroundColor: AppColors.surface,
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    icon: const Text('🏆'),
                    label: Text(
                      l10n.homeMonthlyChampions,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        // Straddling stat-card row: hangs `_statCardOverhang` below the card.
        Positioned(
          left: 16,
          right: 16,
          bottom: -_statCardOverhang,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: TourShowcase(
                    showcaseKey: HomeCoachMarkKeys.statMyEvents,
                    title: l10n.tourMyEventsTitle,
                    description: l10n.tourMyEventsDescription,
                    child: HomeStatCard(
                      icon: Icons.event_note_outlined,
                      iconColor: AppColors.foreground,
                      backgroundColor: AppColors.pink,
                      label: l10n.homeMyEventsCalendar,
                      onTap: () => context.push(AppRoutes.myEvents),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TourShowcase(
                    showcaseKey: HomeCoachMarkKeys.homeUpcomingEvents,
                    title: l10n.tourUpcomingEventsTitle,
                    description: l10n.tourUpcomingEventsDescription,
                    child: HomeStatCard(
                      icon: Icons.calendar_month_outlined,
                      iconColor: AppColors.secondaryForeground,
                      backgroundColor: AppColors.sky,
                      label: l10n.homeUpcomingEvents,
                      count: dashboard.summary.upcomingEventsCount,
                      onTap: () => context.push(AppRoutes.events),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A preview of the campus events happening within the next 30 days, shown
/// below the Surveys banner. Cards open the full Events tab, which owns
/// registration/management — this is just a glance.
///
/// Distinct from the "Upcoming Events" stat card higher up the page, which
/// counts every future event with no horizon. Both used to be titled
/// "Upcoming Events", which read as the same section twice.
class _CampusEventsSection extends ConsumerStatefulWidget {
  const _CampusEventsSection({required this.l10n});

  final AppLocalizations l10n;

  @override
  ConsumerState<_CampusEventsSection> createState() =>
      _CampusEventsSectionState();
}

class _CampusEventsSectionState extends ConsumerState<_CampusEventsSection> {
  static const _pageSize = 5;

  final ScrollController _scroll = ScrollController();

  /// How many of the already-loaded next-month events the row is showing.
  /// Starts at five and grows by five each time the row is scrolled to its end.
  int _visible = _pageSize;
  int _total = 0;

  /// True until the user reaches the end, so one gesture reveals one page
  /// instead of every remaining event.
  bool _armed = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients || _visible >= _total) return;
    final position = _scroll.position;
    if (position.maxScrollExtent <= 0) return;
    final atEnd = position.pixels >= position.maxScrollExtent - 48;
    if (!atEnd) {
      _armed = true;
      return;
    }
    if (!_armed) return;
    _armed = false;
    setState(() => _visible += _pageSize);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    final eventsAsync = ref.watch(eventsNextThirtyDaysProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.homeEventsNextMonth,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
              ),
              TextButton(
                // The next-month variant of the Events list, not the whole
                // tab: "See All" of a section that shows only the coming
                // month has to stay inside that window.
                onPressed: () => context.push(AppRoutes.eventsNextMonth),
                child: Text(l10n.homeSeeAll),
              ),
            ],
          ),
          eventsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, _) => const SizedBox.shrink(),
            data: (events) {
              if (events.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    l10n.homeEmptyEventsNextMonth,
                    style: const TextStyle(color: AppColors.mutedForeground),
                  ),
                );
              }
              _total = events.length;
              final shown = _visible < events.length ? _visible : events.length;
              final preview = events.take(shown).toList();
              return SizedBox(
                height: 214,
                child: ListView.separated(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  itemCount: preview.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) => _EventPreviewCard(
                    event: preview[index],
                    onTap: () => context.push(AppRoutes.events),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The two home shortcuts, side by side. Children are in logical order:
/// the poll stays at the start, and announcements follows it. In RTL that
/// puts announcements on the visual left of the poll.
class _HomeShortcutRow extends StatelessWidget {
  const _HomeShortcutRow({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: SizedBox(
        height: 88,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _SurveysBanner(l10n: l10n)),
            const SizedBox(width: 10),
            Expanded(child: _AnnouncementsBanner(l10n: l10n)),
          ],
        ),
      ),
    );
  }
}

class _SurveysBanner extends StatelessWidget {
  const _SurveysBanner({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return TourShowcase(
      showcaseKey: HomeCoachMarkKeys.surveysBanner,
      title: l10n.tourSurveysTitle,
      description: l10n.tourSurveysDescription,
      child: _ShortcutStrip(
        background: AppColors.mint.withValues(alpha: 0.4),
        onTap: () => context.push(AppRoutes.surveys),
        leading: ClipOval(
          child: Image.asset(
            'assets/logo/surveyicon.jpeg',
            width: 36,
            height: 36,
            fit: BoxFit.cover,
          ),
        ),
        label: l10n.homeSurveysBannerCta,
      ),
    );
  }
}

class _AnnouncementsBanner extends StatelessWidget {
  const _AnnouncementsBanner({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return TourShowcase(
      showcaseKey: HomeCoachMarkKeys.announcementsBanner,
      title: l10n.tourAnnouncementsTitle,
      description: l10n.tourAnnouncementsDescription,
      child: _ShortcutStrip(
        background: AppColors.primary.withValues(alpha: 0.4),
        onTap: () => context.push(AppRoutes.announcements),
        leading: Container(
          width: 36,
          height: 36,
          decoration: const BoxDecoration(
            color: AppColors.surface,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: const Icon(
            Icons.campaign_outlined,
            size: 20,
            color: AppColors.foreground,
          ),
        ),
        label: l10n.homeAnnouncementsBanner,
      ),
    );
  }
}

class _ShortcutStrip extends StatelessWidget {
  const _ShortcutStrip({
    required this.background,
    required this.onTap,
    required this.leading,
    required this.label,
  });

  final Color background;
  final VoidCallback onTap;
  final Widget leading;
  final String label;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  height: 1.25,
                  color: AppColors.foreground,
                ),
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.foreground),
          ],
        ),
      ),
    );
  }
}

class _EventPreviewCard extends StatelessWidget {
  const _EventPreviewCard({required this.event, required this.onTap});

  final CampusEvent event;
  final VoidCallback onTap;

  String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final start = event.startsAt.toLocal();
    final languageCode = Localizations.localeOf(context).languageCode;
    final title = event.localizedTitle(languageCode);
    final location = event.localizedLocation(languageCode);
    final dateLine =
        '${_two(start.day)}.${_two(start.month)}  ${_two(start.hour)}:${_two(start.minute)}';

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 220,
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 90,
              child: (event.imageUrl != null && event.imageUrl!.isNotEmpty)
                  ? Image.network(
                      event.imageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const _EventImageFallback(),
                    )
                  : const _EventImageFallback(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _MetaLine(
                    icon: Icons.calendar_today_outlined,
                    text: dateLine,
                  ),
                  if (event.isRepeated) ...[
                    const SizedBox(height: 6),
                    RepeatedEventBadge(label: l10n.eventRepeatedLabel),
                  ],
                  if (location != null && location.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    _MetaLine(icon: Icons.location_on_outlined, text: location),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EventImageFallback extends StatelessWidget {
  const _EventImageFallback();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(gradient: AppGradients.hero),
      child: Center(
        child: Icon(Icons.event, color: AppColors.foreground, size: 30),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 13, color: AppColors.mutedForeground),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.mutedForeground,
            ),
          ),
        ),
      ],
    );
  }
}
