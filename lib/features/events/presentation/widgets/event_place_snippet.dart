import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/event_session.dart';

/// Address, a still map when a pin was saved, and a button that opens Maps.
class EventPlaceSnippet extends StatelessWidget {
  const EventPlaceSnippet({
    super.key,
    this.label,
    this.caption,
    this.latitude,
    this.longitude,
  });

  final String? label;
  final String? caption;
  final double? latitude;
  final double? longitude;

  bool get _hasPin => latitude != null && longitude != null;

  @override
  Widget build(BuildContext context) {
    final address = label?.trim();
    final title = caption?.trim();
    final hasAddress = address != null && address.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null && title.isNotEmpty)
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
        if (hasAddress) ...[
          if (title != null && title.isNotEmpty) const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(address)),
              _OpenMapsButton(
                latitude: latitude,
                longitude: longitude,
                label: address,
              ),
            ],
          ),
        ] else if (_hasPin)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: _OpenMapsButton(
              latitude: latitude,
              longitude: longitude,
            ),
          ),
        if (_hasPin) ...[
          const SizedBox(height: 8),
          _PlaceMap(latitude: latitude!, longitude: longitude!),
        ],
      ],
    );
  }
}

/// Sessions that share a pin collapse into one map.
List<EventPlaceSnippet> programPlaceSnippets(
  List<EventSession> sessions,
  String language,
) {
  final order = <String>[];
  final labels = <String, String?>{};
  final titles = <String, List<String>>{};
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
    }
    titles.putIfAbsent(key, () => []).add(session.localizedTitle(language));
  }

  return [
    for (final key in order)
      EventPlaceSnippet(
        caption: titles[key]!.join(' · '),
        label: labels[key],
        latitude: points[key]!.latitude,
        longitude: points[key]!.longitude,
      ),
  ];
}

class _OpenMapsButton extends StatelessWidget {
  const _OpenMapsButton({
    this.latitude,
    this.longitude,
    this.label,
  });

  final double? latitude;
  final double? longitude;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return IconButton(
      tooltip: l10n.eventPlaceOpenMaps,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      onPressed: () async {
        final opened = await openPlaceInMaps(
          latitude: latitude,
          longitude: longitude,
          label: label,
        );
        if (!context.mounted || opened) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.eventPlaceOpenMapsFailed)),
        );
      },
      icon: const Icon(
        Icons.directions_outlined,
        size: 22,
        color: AppColors.primaryStrong,
      ),
    );
  }
}

/// Opens the saved pin in Apple Maps on iPhone, the maps app on Android,
/// and Google Maps everywhere else. Coordinates win over the address text.
Future<bool> openPlaceInMaps({
  double? latitude,
  double? longitude,
  String? label,
}) async {
  final address = label?.trim();
  final hasPin = latitude != null && longitude != null;
  final hasLabel = address != null && address.isNotEmpty;
  if (!hasPin && !hasLabel) return false;

  final google = Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': hasPin ? '$latitude,$longitude' : address!,
  });

  final Uri primary;
  if (kIsWeb) {
    primary = google;
  } else if (defaultTargetPlatform == TargetPlatform.iOS) {
    primary = Uri.https('maps.apple.com', '/', {
      if (hasPin) 'll': '$latitude,$longitude',
      'q': hasLabel ? address : '$latitude,$longitude',
    });
  } else if (defaultTargetPlatform == TargetPlatform.android) {
    primary = hasPin
        ? Uri.parse('geo:$latitude,$longitude?q=$latitude,$longitude')
        : Uri.parse('geo:0,0?q=${Uri.encodeComponent(address!)}');
  } else {
    primary = google;
  }

  final targets = <Uri>[primary];
  if (primary != google) targets.add(google);

  for (final uri in targets) {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        return true;
      }
    } catch (_) {
      // Try the Google Maps page next.
    }
  }
  return false;
}

class _PlaceMap extends StatelessWidget {
  const _PlaceMap({
    required this.latitude,
    required this.longitude,
  });

  final double latitude;
  final double longitude;

  @override
  Widget build(BuildContext context) {
    final point = LatLng(latitude, longitude);

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 180,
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
              const Align(
                alignment: Alignment.bottomLeft,
                child: _MapCredit(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapCredit extends StatelessWidget {
  const _MapCredit();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Text(
        '© OpenStreetMap France © OpenStreetMap',
        style: TextStyle(fontSize: 10, color: AppColors.mutedForeground),
      ),
    );
  }
}
