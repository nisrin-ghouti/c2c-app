import 'package:supabase_flutter/supabase_flutter.dart';

/// Student reads of `announcements` / `announcement_media`. Writes stay in
/// the admin RPCs. Realtime on these tables is what drops the cache; see
/// `announcementsLiveRefreshProvider`.
class AnnouncementsRemoteDataSource {
  const AnnouncementsRemoteDataSource(this._client);

  final SupabaseClient _client;

  Future<List<Map<String, dynamic>>> listAnnouncements() async {
    final rows = await _client
        .from('announcements')
        .select(
          'id, title, title_en, title_he, title_ar, published_at, pinned_at',
        )
        .order('pinned_at', ascending: false)
        .order('published_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<Map<String, dynamic>?> getAnnouncement(String id) async {
    return _client
        .from('announcements')
        .select(
          'id, title, body, title_en, title_he, title_ar, '
          'body_en, body_he, body_ar, published_at, pinned_at, '
          'announcement_media(id, media_type, url, sort_order)',
        )
        .eq('id', id)
        .maybeSingle();
  }
}
