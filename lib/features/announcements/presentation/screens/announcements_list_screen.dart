import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/announcement.dart';
import '../providers/announcements_providers.dart';

class AnnouncementsListScreen extends ConsumerWidget {
  const AnnouncementsListScreen({super.key});

  static String formatPublished(DateTime utc) {
    final local = utc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}.${two(local.month)}.${local.year}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final announcementsAsync = ref.watch(announcementsListProvider);
    final readIds = ref.watch(announcementReadIdsProvider);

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
        child: announcementsAsync.when(
          skipLoadingOnReload: true,
          skipLoadingOnRefresh: true,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(child: Text(l10n.announcementsLoadError)),
          data: (announcements) {
            if (announcements.isEmpty) {
              return Center(
                child: Text(
                  l10n.announcementsEmpty,
                  style: const TextStyle(color: AppColors.mutedForeground),
                  textAlign: TextAlign.center,
                ),
              );
            }
            return RefreshIndicator(
              onRefresh: () => ref.refresh(announcementsListProvider.future),
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                itemCount: announcements.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final announcement = announcements[index];
                  return _AnnouncementCard(
                    announcement: announcement,
                    unread: !readIds.contains(announcement.id),
                    onTap: () => context.push(
                      AppRoutes.announcementDetail(announcement.id),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({
    required this.announcement,
    required this.unread,
    required this.onTap,
  });

  final AnnouncementSummary announcement;
  final bool unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final titleColor = unread ? AppColors.unread : AppColors.mutedForeground;
    final borderColor = unread
        ? AppColors.unread.withValues(alpha: 0.35)
        : AppColors.border;
    final fill = unread
        ? AppColors.unread.withValues(alpha: 0.06)
        : AppColors.card;

    return Material(
      color: fill,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              if (unread) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.unread,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      announcement.localizedTitle(
                        Localizations.localeOf(context).languageCode,
                      ),
                      style: TextStyle(
                        fontWeight: unread ? FontWeight.w800 : FontWeight.w600,
                        fontSize: 15,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      AnnouncementsListScreen.formatPublished(
                        announcement.publishedAt,
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
                        color: unread
                            ? AppColors.foreground
                            : AppColors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
              if (announcement.pinned) ...[
                const SizedBox(width: 8),
                Tooltip(
                  message: AppLocalizations.of(context).announcementsPinned,
                  child: const Icon(
                    Icons.push_pin,
                    size: 18,
                    color: AppColors.primaryStrong,
                  ),
                ),
              ],
              Icon(
                Icons.chevron_right,
                color: unread ? AppColors.unread : AppColors.mutedForeground,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
