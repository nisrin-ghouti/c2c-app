import 'package:flutter/widgets.dart';

/// Shared GlobalKeys for the first-run step-by-step tour.
abstract final class HomeCoachMarkKeys {
  static final navHome = GlobalKey();
  static final navMatches = GlobalKey();
  static final navScan = GlobalKey();
  static final navBenefits = GlobalKey();
  static final navProfile = GlobalKey();

  /// The "All events" stat card.
  static final homeUpcomingEvents = GlobalKey();

  /// The "Events in the Next Month" list. This is the upcoming-events step.
  static final homeEvents = GlobalKey();
  static final statMyEvents = GlobalKey();
  static final pointsBadge = GlobalKey();
  static final championsButton = GlobalKey();
  static final surveysBanner = GlobalKey();
  static final announcementsBanner = GlobalKey();
  static final accessibilityButton = GlobalKey();

  /// First-start spotlight on the Home tab's ? button. Kept out of
  /// [homeButtonTourOrder] so the Help walk does not repeat it.
  static final homeHelpButton = GlobalKey();

  static final List<GlobalKey> navTabs = [
    navHome,
    navMatches,
    navScan,
    navBenefits,
    navProfile,
  ];

  /// Help guide order: bottom bar, next-month events, all events,
  /// announcements, my events, surveys, points, champions, accessibility.
  static final List<GlobalKey> homeButtonTourOrder = [
    navHome,
    navMatches,
    navScan,
    navBenefits,
    navProfile,
    homeEvents,
    homeUpcomingEvents,
    announcementsBanner,
    statMyEvents,
    surveysBanner,
    pointsBadge,
    championsButton,
    accessibilityButton,
  ];
}

/// Ordered (id, key) pairs matching the exact single `startShowCase` list
/// `home_screen.dart` runs for the whole Home tour segment — used only to
/// persist/resume "which Home step was last active" (`TourResumeController`),
/// not for any reactive UI gating (Home's sequence is already just one flat
/// native showcaseview list).
final List<MapEntry<String, GlobalKey>> homeTourStepOrder = [
  MapEntry('navHome', HomeCoachMarkKeys.navHome),
  MapEntry('navMatches', HomeCoachMarkKeys.navMatches),
  MapEntry('navScan', HomeCoachMarkKeys.navScan),
  MapEntry('navBenefits', HomeCoachMarkKeys.navBenefits),
  MapEntry('navProfile', HomeCoachMarkKeys.navProfile),
  MapEntry('homeEvents', HomeCoachMarkKeys.homeEvents),
  MapEntry('homeUpcomingEvents', HomeCoachMarkKeys.homeUpcomingEvents),
  MapEntry('announcementsBanner', HomeCoachMarkKeys.announcementsBanner),
  MapEntry('statMyEvents', HomeCoachMarkKeys.statMyEvents),
  MapEntry('surveysBanner', HomeCoachMarkKeys.surveysBanner),
  MapEntry('pointsBadge', HomeCoachMarkKeys.pointsBadge),
  MapEntry('championsButton', HomeCoachMarkKeys.championsButton),
  MapEntry('accessibilityButton', HomeCoachMarkKeys.accessibilityButton),
];
