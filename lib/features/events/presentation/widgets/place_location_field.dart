import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/auth_text_field.dart';

class PlaceHit {
  const PlaceHit({
    required this.label,
    required this.latitude,
    required this.longitude,
  });

  final String label;
  final double latitude;
  final double longitude;
}

/// Location text plus an optional OpenStreetMap place. Typing still saves
/// the address. Picking a result also stores a pin and shows a small map.
class PlaceLocationField extends StatefulWidget {
  const PlaceLocationField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    required this.help,
    required this.emptyMessage,
    this.validator,
    this.latitude,
    this.longitude,
    required this.onPinChanged,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final String help;
  final String emptyMessage;
  final String? Function(String?)? validator;
  final double? latitude;
  final double? longitude;
  final void Function(double? latitude, double? longitude) onPinChanged;

  @override
  State<PlaceLocationField> createState() => _PlaceLocationFieldState();
}

class _PlaceLocationFieldState extends State<PlaceLocationField> {
  Timer? _debounce;
  int _generation = 0;
  List<PlaceHit> _results = const [];
  bool _searching = false;
  bool _searched = false;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onTyped(String value) {
    if (widget.latitude != null || widget.longitude != null) {
      widget.onPinChanged(null, null);
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _search(value);
    });
  }

  Future<void> _search(String query) async {
    final generation = ++_generation;
    final trimmed = query.trim();
    if (trimmed.length < 3) {
      if (!mounted) return;
      setState(() {
        _results = const [];
        _searching = false;
        _searched = false;
      });
      return;
    }

    setState(() => _searching = true);
    try {
      final hits = await _searchPlaces(trimmed);
      if (!mounted || generation != _generation) return;
      setState(() {
        _results = hits;
        _searching = false;
        _searched = true;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _results = const [];
        _searching = false;
        _searched = false;
      });
    }
  }

  void _select(PlaceHit hit) {
    widget.controller.value = TextEditingValue(
      text: hit.label,
      selection: TextSelection.collapsed(offset: hit.label.length),
    );
    widget.onPinChanged(hit.latitude, hit.longitude);
    setState(() {
      _results = const [];
      _searched = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final latitude = widget.latitude;
    final longitude = widget.longitude;
    final hasPin = latitude != null && longitude != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuthTextField(
          controller: widget.controller,
          label: widget.label,
          hint: widget.hint,
          validator: widget.validator,
          onChanged: _onTyped,
        ),
        const SizedBox(height: 6),
        Text(
          widget.help,
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.mutedForeground,
          ),
        ),
        if (_searching)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if (_results.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Material(
              color: AppColors.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: AppColors.border),
              ),
              child: Column(
                children: [
                  for (final hit in _results)
                    ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.place_outlined,
                        color: AppColors.primaryStrong,
                      ),
                      title: Text(hit.label),
                      onTap: () => _select(hit),
                    ),
                ],
              ),
            ),
          )
        else if (_searched && !_searching)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              widget.emptyMessage,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.mutedForeground,
              ),
            ),
          ),
        if (hasPin) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 150,
              child: FlutterMap(
                key: ValueKey('$latitude,$longitude'),
                options: MapOptions(
                  initialCenter: LatLng(latitude, longitude),
                  initialZoom: 16,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.none,
                  ),
                ),
                children: [
                  TileLayer(
                    // CARTO's public raster tiles now return an
                    // "API key required" placeholder, so the preview
                    // was a blank square with a pin on it.
                    urlTemplate:
                        'https://{s}.tile.openstreetmap.fr/osmfr/{z}/{x}/{y}.png',
                    subdomains: const ['a', 'b', 'c'],
                    userAgentPackageName: 'com.c2c.connecttocollect',
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: LatLng(latitude, longitude),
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
          ),
          const SizedBox(height: 4),
          const Text(
            '© OpenStreetMap France © OpenStreetMap',
            style: TextStyle(fontSize: 11, color: AppColors.mutedForeground),
          ),
        ],
      ],
    );
  }
}

Future<List<PlaceHit>> _searchPlaces(String query) async {
  final uri = Uri.https('photon.komoot.io', '/api/', {
    'q': query,
    'limit': '5',
  });
  final response = await http
      .get(
        uri,
        headers: const {
          'User-Agent': 'C2C (https://c2c-connect2collect.com)',
          'Accept': 'application/json',
        },
      )
      .timeout(const Duration(seconds: 8));
  if (response.statusCode != 200) return const [];

  final decoded = jsonDecode(response.body);
  if (decoded is! Map) return const [];
  final features = decoded['features'];
  if (features is! List) return const [];

  final hits = <PlaceHit>[];
  for (final feature in features) {
    if (feature is! Map) continue;
    final geometry = feature['geometry'];
    final properties = feature['properties'];
    if (geometry is! Map || properties is! Map) continue;
    final coordinates = geometry['coordinates'];
    if (coordinates is! List || coordinates.length < 2) continue;
    final longitude = coordinates[0];
    final latitude = coordinates[1];
    if (longitude is! num || latitude is! num) continue;
    final label = _placeLabel(properties);
    if (label.isEmpty) continue;
    hits.add(
      PlaceHit(
        label: label,
        latitude: latitude.toDouble(),
        longitude: longitude.toDouble(),
      ),
    );
  }
  return hits;
}

String _placeLabel(Map properties) {
  final parts = <String>[];
  void add(Object? value) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty || parts.contains(text)) return;
    parts.add(text);
  }

  add(properties['name']);
  final street = properties['street']?.toString().trim() ?? '';
  final number = properties['housenumber']?.toString().trim() ?? '';
  if (street.isNotEmpty) {
    add(number.isEmpty ? street : '$street $number');
  }
  add(properties['city'] ?? properties['locality']);
  add(properties['state']);
  add(properties['country']);
  return parts.join(', ');
}
