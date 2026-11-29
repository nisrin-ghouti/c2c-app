import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/announcement.dart';
import '../providers/announcements_providers.dart';
import '../widgets/announcement_video.dart';
import 'announcements_list_screen.dart';

class AnnouncementDetailScreen extends ConsumerWidget {
  const AnnouncementDetailScreen({super.key, required this.announcementId});

  final String announcementId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final detailAsync = ref.watch(announcementDetailProvider(announcementId));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          l10n.announcementsTitle,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: AppColors.foreground,
          ),
        ),
      ),
      body: SafeArea(
        child: detailAsync.when(
          skipLoadingOnReload: true,
          skipLoadingOnRefresh: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(child: Text(l10n.announcementsLoadError)),
          data: (detail) {
            if (detail == null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    l10n.announcementsNotFound,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.mutedForeground),
                  ),
                ),
              );
            }
            return _AnnouncementBody(detail: detail);
          },
        ),
      ),
    );
  }
}

class _AnnouncementBody extends StatelessWidget {
  const _AnnouncementBody({required this.detail});

  final AnnouncementDetail detail;

  @override
  Widget build(BuildContext context) {
    final body = detail.body.trim();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(
          detail.title,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 22,
            height: 1.25,
            color: AppColors.foreground,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          AnnouncementsListScreen.formatPublished(detail.publishedAt),
          style: const TextStyle(color: AppColors.mutedForeground),
        ),
        if (body.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            body,
            style: const TextStyle(
              fontSize: 16,
              height: 1.45,
              color: AppColors.foreground,
            ),
          ),
        ],
        for (final media in detail.media) ...[
          if (media.url.isNotEmpty) ...[
            const SizedBox(height: 16),
            if (media.isVideo)
              AnnouncementVideo(url: media.url)
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.network(
                  media.url,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox(
                    height: 160,
                    child: ColoredBox(
                      color: AppColors.muted,
                      child: Center(
                        child: Icon(
                          Icons.broken_image_outlined,
                          color: AppColors.mutedForeground,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ],
    );
  }
}
