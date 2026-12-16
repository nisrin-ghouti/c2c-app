import '../../domain/entities/announcement.dart';
import '../../domain/repositories/announcements_repository.dart';
import '../datasources/announcements_remote_data_source.dart';

class AnnouncementsRepositoryImpl implements AnnouncementsRepository {
  AnnouncementsRepositoryImpl(this._remote);

  final AnnouncementsRemoteDataSource _remote;

  @override
  Future<List<AnnouncementSummary>> listAnnouncements() async {
    final rows = await _remote.listAnnouncements();
    final items = rows.map(_summaryFromRow).toList()..sort(_byPinThenPublished);
    return items;
  }

  @override
  Future<AnnouncementDetail?> getAnnouncement(String id) async {
    final row = await _remote.getAnnouncement(id);
    if (row == null) return null;
    return _detailFromRow(row);
  }

  AnnouncementSummary _summaryFromRow(Map<String, dynamic> row) {
    return AnnouncementSummary(
      id: row['id'] as String,
      title: row['title'] as String? ?? '',
      titleEn: row['title_en'] as String?,
      titleHe: row['title_he'] as String?,
      titleAr: row['title_ar'] as String?,
      publishedAt: DateTime.parse(row['published_at'] as String),
      pinnedAt: _pinnedAt(row['pinned_at']),
    );
  }

  int _byPinThenPublished(AnnouncementSummary a, AnnouncementSummary b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    if (a.pinned && a.pinnedAt != null && b.pinnedAt != null) {
      final byPin = b.pinnedAt!.compareTo(a.pinnedAt!);
      if (byPin != 0) return byPin;
    }
    return b.publishedAt.compareTo(a.publishedAt);
  }

  DateTime? _pinnedAt(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.parse(value);
  }

  AnnouncementDetail _detailFromRow(Map<String, dynamic> row) {
    final mediaRows = List<Map<String, dynamic>>.from(
      (row['announcement_media'] as List?) ?? const [],
    );
    final media = mediaRows.map(_mediaFromRow).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return AnnouncementDetail(
      id: row['id'] as String,
      title: row['title'] as String? ?? '',
      body: row['body'] as String? ?? '',
      titleEn: row['title_en'] as String?,
      titleHe: row['title_he'] as String?,
      titleAr: row['title_ar'] as String?,
      bodyEn: row['body_en'] as String?,
      bodyHe: row['body_he'] as String?,
      bodyAr: row['body_ar'] as String?,
      publishedAt: DateTime.parse(row['published_at'] as String),
      pinnedAt: _pinnedAt(row['pinned_at']),
      media: media,
    );
  }

  AnnouncementMedia _mediaFromRow(Map<String, dynamic> row) {
    return AnnouncementMedia(
      mediaType: row['media_type'] as String? ?? 'image',
      url: row['url'] as String? ?? '',
      sortOrder: (row['sort_order'] as num?)?.toInt() ?? 0,
    );
  }
}
