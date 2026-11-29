import '../entities/announcement.dart';

abstract interface class AnnouncementsRepository {
  Future<List<AnnouncementSummary>> listAnnouncements();

  /// Null when the announcement was deleted or is not visible.
  Future<AnnouncementDetail?> getAnnouncement(String id);
}
