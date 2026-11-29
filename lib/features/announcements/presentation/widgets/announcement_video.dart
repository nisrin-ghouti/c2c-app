import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';

/// Inline player for an announcement attachment. Public storage URLs play
/// without auth headers.
class AnnouncementVideo extends StatefulWidget {
  const AnnouncementVideo({super.key, required this.url});

  final String url;

  @override
  State<AnnouncementVideo> createState() => _AnnouncementVideoState();
}

class _AnnouncementVideoState extends State<AnnouncementVideo> {
  late final VideoPlayerController _controller;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      await _controller.initialize();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    if (_failed) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: ColoredBox(
          color: AppColors.muted,
          child: Center(
            child: Text(
              l10n.announcementsVideoError,
              style: const TextStyle(color: AppColors.mutedForeground),
            ),
          ),
        ),
      );
    }

    if (!_controller.value.isInitialized) {
      return const AspectRatio(
        aspectRatio: 16 / 9,
        child: ColoredBox(
          color: AppColors.muted,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio: _controller.value.aspectRatio == 0
            ? 16 / 9
            : _controller.value.aspectRatio,
        child: Stack(
          alignment: Alignment.center,
          children: [
            VideoPlayer(_controller),
            ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: _controller,
              builder: (context, value, _) {
                final playing = value.isPlaying;
                return Material(
                  color: Colors.black45,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: IconButton(
                    iconSize: 36,
                    color: Colors.white,
                    onPressed: () {
                      if (playing) {
                        _controller.pause();
                      } else {
                        _controller.play();
                      }
                    },
                    icon: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
