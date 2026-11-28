import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../../../../core/l10n/generated/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/auth_text_field.dart';

/// Israel, with a little padding so the coast, the Golan, and Eilat stay
/// inside. A rectangle also covers parts of Jordan, so results are kept
/// only when their country code is IL.
const _israelSouth = 29.45;
const _israelNorth = 33.40;
const _israelWest = 34.22;
const _israelEast = 35.92;

final _israelBounds = LatLngBounds(
  LatLng(_israelSouth, _israelWest),
  LatLng(_israelNorth, _israelEast),
);

bool _isInIsrael(double latitude, double longitude) {
  return latitude >= _israelSouth &&
      latitude <= _israelNorth &&
      longitude >= _israelWest &&
      longitude <= _israelEast;
}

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
/// the address. A search result or a click on the map stores the same pin.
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
  static const _defaultCenter = LatLng(32.0853, 34.7818);

  final _mapController = MapController();
  Timer? _debounce;
  int _generation = 0;
  List<PlaceHit> _results = const [];
  bool _searching = false;
  bool _searched = false;
  bool _pickingOnMap = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  void _onTyped(String value) {
    _generation++;
    if (_pickingOnMap) {
      setState(() => _pickingOnMap = false);
    }
    if (widget.latitude != null || widget.longitude != null) {
      widget.onPinChanged(null, null);
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _search(value);
    });
  }

  void _toggleMap() {
    setState(() {
      _pickingOnMap = !_pickingOnMap;
      if (_pickingOnMap) {
        _results = const [];
        _searched = false;
        _debounce?.cancel();
      }
    });
  }

  Future<void> _dropPin(LatLng point) async {
    if (!_isInIsrael(point.latitude, point.longitude)) return;
    final generation = ++_generation;
    widget.onPinChanged(point.latitude, point.longitude);
    setState(() => _searching = true);
    try {
      final label = await reversePlace(point.latitude, point.longitude);
      if (!mounted || generation != _generation) return;
      final text =
          label ??
          '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}';
      widget.controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    } catch (_) {
      if (!mounted || generation != _generation) return;
      final text =
          '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}';
      widget.controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    } finally {
      if (mounted && generation == _generation) {
        // The pin is chosen. Leave the picker so the next scroll moves
        // the form instead of the map.
        setState(() {
          _searching = false;
          _pickingOnMap = false;
        });
      }
    }
  }

  void _zoom(double delta) {
    final camera = _mapController.camera;
    _mapController.move(camera.center, (camera.zoom + delta).clamp(3, 18));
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
      final hits = await searchPlaces(trimmed);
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
    final l10n = AppLocalizations.of(context);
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
          suffixIcon: IconButton(
            tooltip: _pickingOnMap
                ? l10n.eventFormLocationSearchAction
                : l10n.eventFormLocationMapAction,
            onPressed: _toggleMap,
            icon: Icon(
              _pickingOnMap ? Icons.search : Icons.map_outlined,
              color: _pickingOnMap
                  ? AppColors.primaryStrong
                  : AppColors.mutedForeground,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _pickingOnMap ? l10n.eventFormLocationMapHelp : widget.help,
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
        if (!_pickingOnMap && _results.isNotEmpty)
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
        else if (!_pickingOnMap && _searched && !_searching)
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
        if (_pickingOnMap || hasPin) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: _pickingOnMap ? 240 : 150,
              child: IgnorePointer(
                // A chosen place is a still preview. Scroll belongs to the
                // form, including a drag that starts on the map.
                ignoring: !_pickingOnMap,
                child: FlutterMap(
                  key: ValueKey(
                    _pickingOnMap ? 'pick' : '$latitude,$longitude',
                  ),
                  mapController: _pickingOnMap ? _mapController : null,
                  options: MapOptions(
                    initialCenter: hasPin
                        ? LatLng(latitude, longitude)
                        : _defaultCenter,
                    initialZoom: hasPin ? 16 : 12,
                    cameraConstraint: CameraConstraint.contain(
                      bounds: _israelBounds,
                    ),
                    onTap: _pickingOnMap ? (_, point) => _dropPin(point) : null,
                    interactionOptions: InteractionOptions(
                      // Wheel and trackpad scroll move the form. Zoom stays
                      // on the +/− buttons (and pinch, while the picker is open).
                      flags: _pickingOnMap
                          ? InteractiveFlag.all &
                                ~InteractiveFlag.rotate &
                                ~InteractiveFlag.scrollWheelZoom
                          : InteractiveFlag.none,
                    ),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://{s}.tile.openstreetmap.fr/osmfr/{z}/{x}/{y}.png',
                      subdomains: const ['a', 'b', 'c'],
                      userAgentPackageName: 'com.c2c.connecttocollect',
                    ),
                    if (hasPin)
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
                    if (_pickingOnMap)
                      Align(
                        alignment: Alignment.topRight,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            children: [
                              _MapZoomButton(
                                icon: Icons.add,
                                onPressed: () => _zoom(1),
                              ),
                              const SizedBox(height: 4),
                              _MapZoomButton(
                                icon: Icons.remove,
                                onPressed: () => _zoom(-1),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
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

Future<List<PlaceHit>> searchPlaces(String query) async {
  final uri = Uri.https('photon.komoot.io', '/api/', {
    'q': query,
    // Ask for more than we show. The box includes Jordan, and those hits
    // are dropped after the response, so a limit of 5 could come back empty.
    'limit': '15',
    'bbox': '$_israelWest,$_israelSouth,$_israelEast,$_israelNorth',
    'lat': '31.4',
    'lon': '35.0',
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
  return _hitsFromBody(response.body).take(5).toList();
}

Future<String?> reversePlace(double latitude, double longitude) async {
  final uri = Uri.https('photon.komoot.io', '/reverse', {
    'lat': latitude.toString(),
    'lon': longitude.toString(),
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
  if (response.statusCode != 200) return null;
  final hits = _hitsFromBody(response.body);
  if (hits.isEmpty) return null;
  return hits.first.label;
}

List<PlaceHit> _hitsFromBody(String body) {
  final decoded = jsonDecode(body);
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
    if (properties['countrycode']?.toString() != 'IL') continue;
    if (!_isInIsrael(latitude.toDouble(), longitude.toDouble())) continue;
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

class _MapZoomButton extends StatelessWidget {
  const _MapZoomButton({required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(icon, size: 18, color: AppColors.primaryForeground),
        ),
      ),
    );
  }
}
