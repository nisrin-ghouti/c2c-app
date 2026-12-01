import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgresChangeEvent, SupabaseClient;

import '../../../../core/storage/app_preferences.dart';
import '../../../../core/storage/shared_preferences_provider.dart';
import '../../../../main.dart' show supabase;
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/datasources/announcements_remote_data_source.dart';
import '../../data/repositories/announcements_repository_impl.dart';
import '../../domain/entities/announcement.dart';
import '../../domain/repositories/announcements_repository.dart';

final _announcementsClientProvider = Provider<SupabaseClient>(
  (ref) => supabase,
);

final _announcementsRemoteDataSourceProvider =
    Provider<AnnouncementsRemoteDataSource>((ref) {
      return AnnouncementsRemoteDataSource(
        ref.watch(_announcementsClientProvider),
      );
    });

final announcementsRepositoryProvider = Provider<AnnouncementsRepository>((
  ref,
) {
  return AnnouncementsRepositoryImpl(
    ref.watch(_announcementsRemoteDataSourceProvider),
  );
});

final announcementsListProvider =
    FutureProvider.autoDispose<List<AnnouncementSummary>>((ref) {
      return ref.watch(announcementsRepositoryProvider).listAnnouncements();
    });

final announcementDetailProvider = FutureProvider.autoDispose
    .family<AnnouncementDetail?, String>((ref, id) {
      return ref.watch(announcementsRepositoryProvider).getAnnouncement(id);
    });

/// Ids this student has opened. Opening the detail screen marks one read so
/// the list can paint unread and read titles in different colors.
class AnnouncementReadController extends StateNotifier<Set<String>> {
  AnnouncementReadController(this._prefs, this._userId)
    : super(_userId == null ? const {} : _prefs.readAnnouncementIds(_userId));

  final AppPreferences _prefs;
  final String? _userId;

  Future<void> markRead(String announcementId) async {
    final userId = _userId;
    if (userId == null ||
        announcementId.isEmpty ||
        state.contains(announcementId)) {
      return;
    }
    final next = {...state, announcementId};
    state = next;
    await _prefs.setReadAnnouncementIds(userId, next);
  }
}

final announcementReadIdsProvider =
    StateNotifierProvider<AnnouncementReadController, Set<String>>((ref) {
      final userId = ref.watch(currentAuthSessionProvider).userId;
      return AnnouncementReadController(
        ref.watch(appPreferencesProvider),
        userId,
      );
    });

/// Drops the announcement caches when an admin creates, edits, or deletes
/// one, including when they add or remove an image or video.
///
/// Mounted once by `AppShell`, so it lives for the signed-in session. The
/// list and detail providers are `autoDispose` and only stay alive while a
/// screen is watching them; invalidating from here is what repaints that
/// open screen. An admin save writes the announcement row and then its
/// media rows, so the callback is debounced to one refetch per burst.
///
/// Requires `announcements` and `announcement_media` in the
/// `supabase_realtime` publication (migration 20261129100000). Without that
/// the subscription connects and never fires.
final announcementsLiveRefreshProvider = Provider<void>((ref) {
  final channel = supabase.channel('public:announcements');
  Timer? debounce;

  void invalidate() {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 400), () {
      ref.invalidate(announcementsListProvider);
      ref.invalidate(announcementDetailProvider);
    });
  }

  for (final table in const ['announcements', 'announcement_media']) {
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: table,
      callback: (_) => invalidate(),
    );
  }

  channel.subscribe();

  ref.onDispose(() {
    debounce?.cancel();
    supabase.removeChannel(channel);
  });
});
