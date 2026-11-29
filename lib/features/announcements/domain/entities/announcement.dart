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
  });

  final String id;
  final String title;
  final DateTime publishedAt;
}

class AnnouncementDetail {
  const AnnouncementDetail({
    required this.id,
    required this.title,
    required this.body,
    required this.publishedAt,
    required this.media,
  });

  final String id;
  final String title;
  final String body;
  final DateTime publishedAt;
  final List<AnnouncementMedia> media;
}
