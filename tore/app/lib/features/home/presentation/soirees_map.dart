import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../shared/models/bar.dart';
import '../../../theme/da.dart';
import '../../../ui/da/da_widgets.dart';
import '../../bars/presentation/bar_detail_screen.dart';
import '../../discovery/data/nearby_location_service.dart';
import '../../discovery/domain/discovery_models.dart';
import '../../discovery/presentation/discovery_screen.dart';
import '../../safety/presentation/location_share_card.dart';
import 'home_providers.dart';
import 'map_points.dart';

const liegeCenter = LatLng(50.6412, 5.5718);
const _minZoom = 5.0;
const _maxZoom = 18.0;

/// Assombrit les tuiles OpenStreetMap pour coller à la DA (gris inversés).
const darkMapTiles = ColorFilter.matrix(<double>[
  -0.2126, -0.7152, -0.0722, 0, 255, //
  -0.2126, -0.7152, -0.0722, 0, 255, //
  -0.2126, -0.7152, -0.0722, 0, 255, //
  0, 0, 0, 1, 0, //
]);

/// Carte interactive : soirées en rouge, bars en or, position en bleu.
class SoireesMap extends ConsumerStatefulWidget {
  const SoireesMap({
    super.key,
    required this.events,
    this.bars = const [],
    this.position,
    this.compact = false,
    this.onEventTap,
    this.onBarTap,
    this.points = const [],
    this.onPointTap,
  });

  final List<DiscoveryEvent> events;
  final List<Bar> bars;
  final NearbyCoordinates? position;

  /// Aperçu de l'accueil : cadrage un peu plus large que le plein écran.
  final bool compact;
  final ValueChanged<DiscoveryEvent>? onEventTap;
  final ValueChanged<Bar>? onBarTap;

  /// Points utiles (eau, toilettes…), affichés sous les soirées et les bars.
  final List<MapPoint> points;
  final ValueChanged<MapPoint>? onPointTap;

  @override
  ConsumerState<SoireesMap> createState() => _SoireesMapState();
}

class _SoireesMapState extends ConsumerState<SoireesMap> {
  final _controller = MapController();
  bool _ready = false;

  LatLng? _point(double? lat, double? lng) =>
      lat == null || lng == null ? null : LatLng(lat, lng);

  LatLng get _center {
    final position = widget.position;
    if (position != null) return LatLng(position.lat, position.lng);
    for (final event in widget.events) {
      final point = _point(event.lat, event.lng);
      if (point != null) return point;
    }
    return liegeCenter;
  }

  @override
  void didUpdateWidget(SoireesMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final position = widget.position;
    if (position == null || !_ready) return;
    if (oldWidget.position?.lat == position.lat &&
        oldWidget.position?.lng == position.lng) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.move(LatLng(position.lat, position.lng), 13);
    });
  }

  void _zoomBy(double delta) {
    if (!_ready) return;
    final camera = _controller.camera;
    _controller.move(
      camera.center,
      (camera.zoom + delta).clamp(_minZoom, _maxZoom).toDouble(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final position = widget.position;
    final markers = <Marker>[
      for (final point in widget.points)
        Marker(
          point: LatLng(point.lat, point.lng),
          width: 28,
          height: 28,
          child: _MapPin(
            icon: point.icon,
            color: DaColors.info,
            label: '${point.kindLabel} : ${point.name}',
            onTap: () => widget.onPointTap?.call(point),
          ),
        ),
      for (final bar in widget.bars)
        if (_point(bar.lat, bar.lng) case final point?)
          Marker(
            point: point,
            width: 34,
            height: 34,
            child: _MapPin(
              icon: Icons.local_bar,
              color: DaColors.goldDeep,
              label: bar.name,
              onTap: () => widget.onBarTap != null
                  ? widget.onBarTap!(bar)
                  : openBarDetail(context, bar),
            ),
          ),
      for (final event in widget.events)
        if (_point(event.lat, event.lng) case final point?)
          Marker(
            point: point,
            width: 40,
            height: 40,
            child: _MapPin(
              icon: Icons.celebration,
              color: event.isLive ? DaColors.red : DaColors.redDeep,
              glow: event.isLive,
              label: event.name,
              onTap: () => widget.onEventTap != null
                  ? widget.onEventTap!(event)
                  : openEventDetail(context, event),
            ),
          ),
      if (position != null)
        Marker(
          point: LatLng(position.lat, position.lng),
          width: 22,
          height: 22,
          child: Container(
            decoration: BoxDecoration(
              color: DaColors.info,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
            ),
          ),
        ),
    ];

    final map = FlutterMap(
      mapController: _controller,
      options: MapOptions(
        initialCenter: _center,
        initialZoom: widget.compact ? 13 : 14,
        minZoom: _minZoom,
        maxZoom: _maxZoom,
        backgroundColor: DaColors.bgRaised,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onMapReady: () => _ready = true,
      ),
      children: [
        if (ref.watch(mapTilesEnabledProvider))
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'be.tore.app',
            tileBuilder: (_, tile, __) =>
                ColorFiltered(colorFilter: darkMapTiles, child: tile),
          ),
        MarkerLayer(markers: markers),
        // Mention obligatoire (licence ODbL d'OpenStreetMap).
        IgnorePointer(
          child: Align(
            alignment: Alignment.bottomRight,
            child: Container(
              color: DaColors.bg.withValues(alpha: 0.7),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              child: Text(
                '© OpenStreetMap',
                style: DaText.small.copyWith(fontSize: 10),
              ),
            ),
          ),
        ),
      ],
    );
    return Stack(
      children: [
        Positioned.fill(child: map),
        Positioned(
          top: 10,
          right: 10,
          child: Column(
            children: [
              _ZoomButton(
                key: const ValueKey('map-zoom-in'),
                icon: Icons.add,
                tooltip: 'Zoomer',
                onTap: () => _zoomBy(1),
              ),
              const SizedBox(height: 6),
              _ZoomButton(
                key: const ValueKey('map-zoom-out'),
                icon: Icons.remove,
                tooltip: 'Dézoomer',
                onTap: () => _zoomBy(-1),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ZoomButton extends StatelessWidget {
  const _ZoomButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: DaColors.bgRaised.withValues(alpha: 0.92),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: DaColors.goldDeep),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(icon, size: 22, color: DaColors.gold),
            ),
          ),
        ),
      );
}

void openBarDetail(BuildContext context, Bar bar) {
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => BarDetailScreen(barId: bar.id)),
  );
}

class _MapPin extends StatelessWidget {
  const _MapPin({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
    this.glow = false,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.35),
              ),
              boxShadow: glow
                  ? [
                      BoxShadow(
                        color: DaColors.red.withValues(alpha: 0.7),
                        blurRadius: 14,
                        spreadRadius: 2,
                      ),
                    ]
                  : null,
            ),
            child: Icon(icon, size: 18, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// « Voir la carte » : carte plein écran, fiche en bas au tap.
class SoireesMapScreen extends ConsumerStatefulWidget {
  const SoireesMapScreen({
    super.key,
    required this.events,
    required this.bars,
    this.position,
  });

  final List<DiscoveryEvent> events;
  final List<Bar> bars;
  final NearbyCoordinates? position;

  @override
  ConsumerState<SoireesMapScreen> createState() => _SoireesMapScreenState();
}

class _SoireesMapScreenState extends ConsumerState<SoireesMapScreen> {
  DiscoveryEvent? _event;
  Bar? _bar;
  MapPoint? _selectedPoint;
  bool _showPoints = true;

  (double, double)? get _destination {
    final (lat, lng) = _event != null
        ? (_event!.lat, _event!.lng)
        : _bar != null
            ? (_bar!.lat, _bar!.lng)
            : (_selectedPoint?.lat, _selectedPoint?.lng);
    return lat == null || lng == null ? null : (lat, lng);
  }

  void _select({DiscoveryEvent? event, Bar? bar, MapPoint? point}) =>
      setState(() {
        _event = event;
        _bar = bar;
        _selectedPoint = point;
      });

  @override
  Widget build(BuildContext context) {
    final event = _event;
    final bar = _bar;
    final point = _selectedPoint;
    final destination = _destination;
    final points = ref.watch(mapPointsProvider).valueOrNull ?? const [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('CARTE DES SOIRÉES'),
        actions: [
          if (points.isNotEmpty)
            IconButton(
              tooltip: _showPoints
                  ? 'Masquer les points utiles'
                  : 'Afficher les points utiles',
              onPressed: () => setState(() {
                _showPoints = !_showPoints;
                _selectedPoint = null;
              }),
              icon: Icon(_showPoints ? Icons.layers : Icons.layers_clear),
            ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: SoireesMap(
              events: widget.events,
              bars: widget.bars,
              position: widget.position,
              points: _showPoints ? points : const [],
              onEventTap: (value) => _select(event: value),
              onBarTap: (value) => _select(bar: value),
              onPointTap: (value) => _select(point: value),
            ),
          ),
          if (event != null || bar != null || point != null)
            Positioned(
              left: 12,
              right: 12,
              bottom: 28,
              child: Container(
                decoration: DaDecor.card(highlight: true),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (event != null)
                      EventCompactTile(event: event)
                    else
                      Material(
                        color: Colors.transparent,
                        child: bar != null
                            ? ListTile(
                                leading: const Icon(Icons.local_bar,
                                    color: DaColors.gold),
                                title: Text(bar.name),
                                subtitle: Text(bar.address ?? bar.city),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => openBarDetail(context, bar),
                              )
                            : ListTile(
                                leading:
                                    Icon(point!.icon, color: DaColors.info),
                                title: Text(point.name),
                                subtitle: Text([point.kindLabel, point.note]
                                    .whereType<String>()
                                    .join(' · ')),
                              ),
                      ),
                    if (destination != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                        child: DaButton.outlineGold(
                          label: 'Itinéraire à pied',
                          icon: Icons.directions_walk,
                          onPressed: () => launchUrl(
                            walkingDirections(destination.$1, destination.$2),
                            mode: LaunchMode.externalApplication,
                          ),
                        ),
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
