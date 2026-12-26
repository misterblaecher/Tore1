import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../product_api.dart';

class MapPoint {
  const MapPoint({
    required this.id,
    required this.kind,
    required this.name,
    required this.lat,
    required this.lng,
    this.note,
  });

  final int id;
  final String kind;
  final String name;
  final String? note;
  final double lat;
  final double lng;

  static MapPoint? tryParse(Json json) {
    final id = json['id'], lat = json['lat'], lng = json['lng'];
    if (id is! num || lat is! num || lng is! num) return null;
    return MapPoint(
      id: id.toInt(),
      kind: (json['kind'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      note: json['note']?.toString(),
      lat: lat.toDouble(),
      lng: lng.toDouble(),
    );
  }

  String get kindLabel => _kinds[kind]?.$1 ?? 'Point utile';
  IconData get icon => _kinds[kind]?.$2 ?? Icons.place;
}

const _kinds = <String, (String, IconData)>{
  'WATER': ('Point d’eau', Icons.water_drop),
  'TOILET': ('Toilettes', Icons.wc),
  'MEETING': ('Point de rendez-vous', Icons.groups),
  'SAFE': ('Point sûr', Icons.health_and_safety),
  'TD': ('Salle de TD', Icons.speaker_group),
  'FOOD': ('De quoi manger', Icons.lunch_dining),
};

final mapPointsProvider =
    FutureProvider.autoDispose<List<MapPoint>>((ref) async {
  final rows = await ref.watch(productApiProvider).mapPoints();
  return rows.map(MapPoint.tryParse).whereType<MapPoint>().toList();
});
