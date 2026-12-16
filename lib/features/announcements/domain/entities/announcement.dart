class AnnouncementMedia {
  const AnnouncementMedia({
    required this.mediaType,
    required this.url,
    this.sortOrder = 0,
  });

  /// `image` or `video`.
  final String mediaType;
  final String url;
  final int sortOrder;

  bool get isVideo => mediaType == 'video';
}

class AnnouncementSummary {
  const AnnouncementSummary({
    required this.id,
    required this.title,
    required this.publishedAt,
    this.pinnedAt,
    this.titleEn,
    this.titleHe,
    this.titleAr,
  });

  final String id;
  final String title;
  final DateTime publishedAt;
  final DateTime? pinnedAt;
  final String? titleEn;
  final String? titleHe;
  final String? titleAr;

  bool get pinned => pinnedAt != null;

  String localizedTitle(String languageCode) =>
      _localize(languageCode, title, titleEn, titleAr, titleHe)!;
}

class AnnouncementDetail {
  const AnnouncementDetail({
    required this.id,
    required this.title,
    required this.body,
    required this.publishedAt,
    required this.media,
    this.pinnedAt,
    this.titleEn,
    this.titleHe,
    this.titleAr,
    this.bodyEn,
    this.bodyHe,
    this.bodyAr,
  });

  final String id;
  final String title;
  final String body;
  final DateTime publishedAt;
  final List<AnnouncementMedia> media;
  final DateTime? pinnedAt;
  final String? titleEn;
  final String? titleHe;
  final String? titleAr;
  final String? bodyEn;
  final String? bodyHe;
  final String? bodyAr;

  bool get pinned => pinnedAt != null;

  String localizedTitle(String languageCode) =>
      _localize(languageCode, title, titleEn, titleAr, titleHe)!;

  String localizedBody(String languageCode) =>
      _localize(languageCode, body, bodyEn, bodyAr, bodyHe) ?? '';
}

String? _localize(
  String languageCode,
  String? canonical,
  String? en,
  String? ar,
  String? he,
) {
  final translated = switch (languageCode) {
    'en' => en,
    'ar' => ar,
    'he' => he,
    _ => null,
  };
  if (translated != null && translated.trim().isNotEmpty) return translated;
  return canonical;
}
