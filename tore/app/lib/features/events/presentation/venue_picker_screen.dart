import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../state.dart';
import '../../../theme/da.dart';
import '../../home/presentation/home_providers.dart';
import '../../home/presentation/soirees_map.dart';

class PickedVenue {
  const PickedVenue({
    required this.name,
    required this.address,
    this.city,
    this.lat,
    this.lng,
    this.group,
  });

  final String name;
  final String address;
  final String? city;
  final double? lat;
  final double? lng;
  final String? group;

  LatLng? get point => lat == null || lng == null ? null : LatLng(lat!, lng!);

  static PickedVenue? tryParse(Map<String, dynamic> json) {
    final lat = json['lat'], lng = json['lng'];
    if (lat is! num || lng is! num) return null;
    return PickedVenue(
      name: (json['name'] ?? '').toString(),
      address: (json['address'] ?? '').toString(),
      city: json['city']?.toString(),
      lat: lat.toDouble(),
      lng: lng.toDouble(),
      group: json['group']?.toString(),
    );
  }

  /// Réponse de Photon, la recherche d'adresses basée sur OpenStreetMap.
  static PickedVenue? fromPhoton(Map<String, dynamic> feature) {
    final coordinates = (feature['geometry'] as Map?)?['coordinates'];
    final p = Map<String, dynamic>.from(feature['properties'] as Map? ?? {});
    if (coordinates is! List || coordinates.length < 2) return null;
    final kind = p['osm_key'];
    final street = [
      p['street'] ?? (kind == 'highway' ? p['name'] : null),
      p['housenumber'],
    ].whereType<String>().join(' ');
    final town = [p['postcode'], p['city']].whereType<String>().join(' ');
    return PickedVenue(
      name: kind == 'highway' || kind == 'place'
          ? ''
          : (p['name'] ?? '').toString(),
      address: [street, town].where((part) => part.isNotEmpty).join(', '),
      city: p['city']?.toString(),
      lat: (coordinates[1] as num).toDouble(),
      lng: (coordinates[0] as num).toDouble(),
    );
  }
}

typedef PhotonFetch = Future<List<PickedVenue>> Function(
  String path,
  Map<String, dynamic> query,
);

/// Remplaçable dans les tests, qui n'appellent jamais le réseau.
final photonProvider = Provider<PhotonFetch>((ref) {
  final dio = Dio(BaseOptions(
    baseUrl: 'https://photon.komoot.io',
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 8),
  ));
  ref.onDispose(dio.close);
  return (path, query) async {
    final res = await dio.get(path, queryParameters: {...query, 'lang': 'fr'});
    final features = (res.data as Map)['features'] as List? ?? const [];
    return features
        .whereType<Map>()
        .map((row) => PickedVenue.fromPhoton(Map<String, dynamic>.from(row)))
        .whereType<PickedVenue>()
        .toList();
  };
});

final venuesProvider = FutureProvider.autoDispose
    .family<List<PickedVenue>, String?>((ref, structure) async {
  final rows = await ref.watch(apiProvider).venues(structure: structure);
  return rows.map(PickedVenue.tryParse).whereType<PickedVenue>().toList();
});

/// Un lieu connu, une adresse cherchée, ou un point posé sur la carte.
class VenuePickerScreen extends ConsumerStatefulWidget {
  const VenuePickerScreen({super.key, required this.initial, this.structure});

  final PickedVenue initial;
  final String? structure;

  @override
  ConsumerState<VenuePickerScreen> createState() => _VenuePickerScreenState();
}

class _VenuePickerScreenState extends ConsumerState<VenuePickerScreen> {
  final _map = MapController();
  final _search = TextEditingController();
  late PickedVenue _venue = widget.initial;
  List<PickedVenue>? _results;
  String? _message;
  Timer? _debounce;
  bool _ready = false;
  int _request = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _map.dispose();
    super.dispose();
  }

  void _choose(PickedVenue venue) {
    _request++;
    _debounce?.cancel();
    _search.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _results = null;
      _message = null;
      _venue = PickedVenue(
        name: venue.name.isEmpty ? _venue.name : venue.name,
        address: venue.address,
        city: venue.city ?? _venue.city,
        lat: venue.lat,
        lng: venue.lng,
      );
    });
    final point = venue.point;
    if (_ready && point != null) _map.move(point, 16);
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    final query = text.trim();
    final request = ++_request;
    if (query.length < 3) {
      setState(() => _results = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final found = await ref.read(photonProvider)('/api/', {
          'q': query,
          'limit': 5,
          'lat': liegeCenter.latitude,
          'lon': liegeCenter.longitude,
        });
        if (!mounted || request != _request) return;
        setState(() {
          _results = found;
          _message = found.isEmpty ? 'Aucune adresse trouvée.' : null;
        });
      } catch (_) {
        if (!mounted || request != _request) return;
        setState(() {
          _results = null;
          _message = 'La recherche ne répond pas. Touche la carte.';
        });
      }
    });
  }

  Future<void> _onTapMap(LatLng point) async {
    final request = ++_request;
    // L'ancienne adresse ne correspond plus au point choisi.
    setState(() {
      _results = null;
      _message = null;
      _venue = PickedVenue(
        name: _venue.name,
        address: '',
        city: _venue.city,
        lat: point.latitude,
        lng: point.longitude,
      );
    });
    try {
      final found = await ref.read(photonProvider)('/reverse', {
        'lat': point.latitude,
        'lon': point.longitude,
      });
      if (!mounted || request != _request || found.isEmpty) return;
      setState(() => _venue = PickedVenue(
            name: _venue.name,
            address: found.first.address,
            city: found.first.city ?? _venue.city,
            lat: point.latitude,
            lng: point.longitude,
          ));
    } catch (_) {
      // L'adresse est un confort : la position suffit.
    }
  }

  @override
  Widget build(BuildContext context) {
    final known =
        ref.watch(venuesProvider(widget.structure)).valueOrNull ?? const [];
    final point = _venue.point;
    final results = _results;
    final label = [_venue.name, _venue.address]
        .where((part) => part.trim().isNotEmpty)
        .join(' · ');
    return Scaffold(
      appBar: AppBar(title: const Text('LIEU DE LA SOIRÉE')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: TextField(
              controller: _search,
              onChanged: _onSearch,
              decoration: const InputDecoration(
                labelText: 'Chercher une adresse',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          if (results != null && results.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final item in results)
                    ListTile(
                      leading: const Icon(Icons.place, color: DaColors.gold),
                      title: Text(
                          item.name.isEmpty ? item.address : item.name),
                      subtitle:
                          item.name.isEmpty ? null : Text(item.address),
                      onTap: () => _choose(item),
                    ),
                ],
              ),
            )
          else if (known.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final item in known)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        tooltip: item.group,
                        label: Text(item.name),
                        onPressed: () => _choose(item),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: point ?? liegeCenter,
                initialZoom: point == null ? 14 : 16,
                minZoom: 5,
                maxZoom: 18,
                backgroundColor: DaColors.bgRaised,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
                onMapReady: () => _ready = true,
                onTap: (_, value) => _onTapMap(value),
              ),
              children: [
                if (ref.watch(mapTilesEnabledProvider))
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'be.tore.app',
                    tileBuilder: (_, tile, __) =>
                        ColorFiltered(colorFilter: darkMapTiles, child: tile),
                  ),
                MarkerLayer(
                  markers: [
                    if (point != null)
                      Marker(
                        point: point,
                        width: 40,
                        height: 40,
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            color: DaColors.red,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.celebration, color: Colors.white),
                        ),
                      ),
                  ],
                ),
                // Mention obligatoire (licence ODbL d'OpenStreetMap).
                const IgnorePointer(
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: Padding(
                      padding: EdgeInsets.all(4),
                      child: Text(
                        '© OpenStreetMap',
                        style: TextStyle(fontSize: 10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _message ??
                          (point == null
                              ? 'Choisis un lieu ou touche la carte.'
                              : label.isEmpty
                                  ? 'Position choisie sur la carte'
                                  : label),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: point == null
                        ? null
                        : () => Navigator.of(context).pop(_venue),
                    child: const Text('Valider'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
