import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgresChangeEvent, SupabaseClient;

import '../../../../main.dart' show supabase;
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
