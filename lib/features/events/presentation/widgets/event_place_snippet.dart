import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
/// Address as one Google Maps link: the directions icon sits against the text.
class EventPlaceSnippet extends StatelessWidget {
  const EventPlaceSnippet({
    super.key,
    this.label,
    this.caption,
    this.detail,
    this.latitude,
    this.longitude,
  });

  final String? label;
  final String? caption;

  /// Level or room, shown under the address link.
  final String? detail;
  final double? latitude;
  final double? longitude;

  bool get _hasPin => latitude != null && longitude != null;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final address = label?.trim();
    final title = caption?.trim();
    final room = detail?.trim();
    final hasAddress = address != null && address.isNotEmpty;
    final hasRoom = room != null && room.isNotEmpty;
    final linkLabel = hasAddress ? address : l10n.eventPlaceOpenMaps;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null && title.isNotEmpty)
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
        if (hasAddress || _hasPin) ...[
          if (title != null && title.isNotEmpty) const SizedBox(height: 2),
          PlaceLocationLink(
            latitude: latitude,
            longitude: longitude,
            label: linkLabel,
            query: hasAddress ? address : null,
          ),
        ],
        if (hasRoom) ...[
          const SizedBox(height: 6),
          Text(room, style: const TextStyle(height: 1.3)),
        ],
      ],
    );
  }
}

/// Address as one control that opens Google Maps.
///
/// With [showIcon], the directions icon stays on the start edge of the text,
/// so a long address wraps beside it instead of leaving the icon on the far
/// side of the card. The sessions table turns the icon off: that column is
/// already only a couple of words wide.
class PlaceLocationLink extends StatelessWidget {
  const PlaceLocationLink({
    super.key,
    required this.label,
    this.query,
    this.latitude,
    this.longitude,
    this.textStyle,
    this.showIcon = true,
  });

  /// What the row shows. A pin with no address uses the "Open in Maps" label.
  final String label;

  /// Address sent to Google Maps. Null keeps the search on the saved pin,
  /// so the fallback label is never searched as a place name.
  final String? query;
  final double? latitude;
  final double? longitude;
  final TextStyle? textStyle;

  /// Directions icon beside the label. Off in a narrow table cell.
  final bool showIcon;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Text(
      label,
      style:
          textStyle ??
          const TextStyle(
            color: AppColors.primaryStrong,
            decoration: TextDecoration.underline,
            decorationColor: AppColors.primaryStrong,
          ),
    );

    return InkWell(
      onTap: () async {
        final opened = await openPlaceInGoogleMaps(
          latitude: latitude,
          longitude: longitude,
          label: query,
        );
        if (!context.mounted || opened) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.eventPlaceOpenMapsFailed)),
        );
      },
      borderRadius: BorderRadius.circular(8),
      child: showIcon
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.directions_outlined,
                    size: 18,
                    color: AppColors.primaryStrong,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: text),
              ],
            )
          : text,
    );
  }
}

/// Opens the saved place in Google Maps. Coordinates win over the address.
Future<bool> openPlaceInGoogleMaps({
  double? latitude,
  double? longitude,
  String? label,
}) async {
  final uri = googleMapsPlaceUri(
    latitude: latitude,
    longitude: longitude,
    label: label,
  );
  if (uri == null) return false;

  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// Google Maps search for a pin, or for the address when no pin was saved.
Uri? googleMapsPlaceUri({
  double? latitude,
  double? longitude,
  String? label,
}) {
  final address = label?.trim();
  final hasPin = latitude != null && longitude != null;
  final hasLabel = address != null && address.isNotEmpty;
  if (!hasPin && !hasLabel) return null;

  return Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': hasPin ? '$latitude,$longitude' : address!,
  });
}
