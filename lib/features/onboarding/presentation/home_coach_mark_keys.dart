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
  static final statMyEvents = GlobalKey();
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

  /// Tappable controls on the Home screen, top to bottom.
  ///
  /// The guide explains these buttons only. The events list, the points
  /// total, and the bottom Home tab stay out of the sequence.
  static final List<GlobalKey> homeButtonTourOrder = [
    championsButton,
    statMyEvents,
    homeUpcomingEvents,
    surveysBanner,
    announcementsBanner,
    accessibilityButton,
  ];
}

/// Ordered (id, key) pairs matching the exact single `startShowCase` list
/// `home_screen.dart` runs for the whole Home tour segment — used only to
/// persist/resume "which Home step was last active" (`TourResumeController`),
/// not for any reactive UI gating (Home's sequence is already just one flat
/// native showcaseview list).
final List<MapEntry<String, GlobalKey>> homeTourStepOrder = [
  MapEntry('championsButton', HomeCoachMarkKeys.championsButton),
  MapEntry('statMyEvents', HomeCoachMarkKeys.statMyEvents),
  MapEntry('homeUpcomingEvents', HomeCoachMarkKeys.homeUpcomingEvents),
  MapEntry('surveysBanner', HomeCoachMarkKeys.surveysBanner),
  MapEntry('announcementsBanner', HomeCoachMarkKeys.announcementsBanner),
  MapEntry('accessibilityButton', HomeCoachMarkKeys.accessibilityButton),
];
