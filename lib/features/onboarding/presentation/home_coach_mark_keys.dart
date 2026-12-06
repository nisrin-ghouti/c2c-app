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

  static final List<GlobalKey> navTabs = [
    navHome,
    navMatches,
    navScan,
    navBenefits,
    navProfile,
  ];

  /// Home controls the ? guide explains, top to bottom.
  static final List<GlobalKey> homeButtonTourOrder = [
    pointsBadge,
    championsButton,
    statMyEvents,
    homeUpcomingEvents,
    surveysBanner,
    announcementsBanner,
    homeEvents,
    accessibilityButton,
    navHome,
    navMatches,
    navScan,
    navBenefits,
    navProfile,
  ];
}

/// Ordered (id, key) pairs matching the exact single `startShowCase` list
/// `home_screen.dart` runs for the whole Home tour segment — used only to
/// persist/resume "which Home step was last active" (`TourResumeController`),
/// not for any reactive UI gating (Home's sequence is already just one flat
/// native showcaseview list).
final List<MapEntry<String, GlobalKey>> homeTourStepOrder = [
  MapEntry('pointsBadge', HomeCoachMarkKeys.pointsBadge),
  MapEntry('championsButton', HomeCoachMarkKeys.championsButton),
  MapEntry('statMyEvents', HomeCoachMarkKeys.statMyEvents),
  MapEntry('homeUpcomingEvents', HomeCoachMarkKeys.homeUpcomingEvents),
  MapEntry('surveysBanner', HomeCoachMarkKeys.surveysBanner),
  MapEntry('announcementsBanner', HomeCoachMarkKeys.announcementsBanner),
  MapEntry('homeEvents', HomeCoachMarkKeys.homeEvents),
  MapEntry('accessibilityButton', HomeCoachMarkKeys.accessibilityButton),
  MapEntry('navHome', HomeCoachMarkKeys.navHome),
  MapEntry('navMatches', HomeCoachMarkKeys.navMatches),
  MapEntry('navScan', HomeCoachMarkKeys.navScan),
  MapEntry('navBenefits', HomeCoachMarkKeys.navBenefits),
  MapEntry('navProfile', HomeCoachMarkKeys.navProfile),
];
