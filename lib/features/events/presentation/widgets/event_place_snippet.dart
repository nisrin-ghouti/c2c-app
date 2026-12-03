import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/event_session.dart';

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

  /// Level or room, shown with the address and the map.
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
          _LocationLink(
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
        if (_hasPin) ...[
          const SizedBox(height: 10),
          _PlaceMap(latitude: latitude!, longitude: longitude!),
        ],
      ],
    );
  }
}

class _PlaceMap extends StatelessWidget {
  const _PlaceMap({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;

  @override
  Widget build(BuildContext context) {
    final point = LatLng(latitude, longitude);

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 160,
        width: double.infinity,
        child: FlutterMap(
          key: ValueKey('$latitude,$longitude'),
          options: MapOptions(
            initialCenter: point,
            initialZoom: 16,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.none,
            ),
          ),
          children: [
            TileLayer(
              urlTemplate:
                  'https://{s}.tile.openstreetmap.fr/osmfr/{z}/{x}/{y}.png',
              subdomains: const ['a', 'b', 'c'],
              userAgentPackageName: 'com.c2c.connecttocollect',
            ),
            MarkerLayer(
              markers: [
                Marker(
                  point: point,
                  width: 36,
                  height: 36,
                  alignment: Alignment.topCenter,
                  child: const Icon(
                    Icons.location_on,
                    color: AppColors.primaryStrong,
                    size: 36,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Directions icon and address as a single control that opens Google Maps.
///
/// The icon stays on the start edge of the text, so a long address wraps
/// beside it instead of leaving the icon on the far side of the card.
class _LocationLink extends StatelessWidget {
  const _LocationLink({
    required this.label,
    this.query,
    this.latitude,
    this.longitude,
  });

  /// What the row shows. A pin with no address uses the "Open in Maps" label.
  final String label;

  /// Address sent to Google Maps. Null keeps the search on the saved pin,
  /// so the fallback label is never searched as a place name.
  final String? query;
  final double? latitude;
  final double? longitude;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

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
      child: Row(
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
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.primaryStrong,
                decoration: TextDecoration.underline,
                decorationColor: AppColors.primaryStrong,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sessions that share a pin collapse into one place.
List<EventPlaceSnippet> programPlaceSnippets(
  List<EventSession> sessions,
  String language,
) {
  final order = <String>[];
  final labels = <String, String?>{};
  final titles = <String, List<String>>{};
  final rooms = <String, List<String>>{};
  final points = <String, ({double latitude, double longitude})>{};

  for (final session in sessions) {
    final latitude = session.latitude;
    final longitude = session.longitude;
    if (latitude == null || longitude == null) continue;

    final key =
        '${latitude.toStringAsFixed(5)}|${longitude.toStringAsFixed(5)}';
    if (!points.containsKey(key)) {
      order.add(key);
      points[key] = (latitude: latitude, longitude: longitude);
      final location = session.localizedLocation(language)?.trim();
      labels[key] = location == null || location.isEmpty ? null : location;
      rooms[key] = [];
    }
    final room = session.localizedLocationDetail(language)?.trim();
    if (room != null && room.isNotEmpty && !rooms[key]!.contains(room)) {
      rooms[key]!.add(room);
    }
    titles.putIfAbsent(key, () => []).add(session.localizedTitle(language));
  }

  return [
    for (final key in order)
      EventPlaceSnippet(
        caption: titles[key]!.join(' · '),
        label: labels[key],
        detail: rooms[key]!.isEmpty ? null : rooms[key]!.join('\n'),
        latitude: points[key]!.latitude,
        longitude: points[key]!.longitude,
      ),
  ];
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
