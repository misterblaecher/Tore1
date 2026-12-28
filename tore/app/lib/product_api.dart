import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/network/providers.dart';

typedef Json = Map<String, dynamic>;

List<Json> jsonList(Object? raw) => (raw as List? ?? const [])
    .whereType<Map>()
    .map((row) => Map<String, dynamic>.from(row))
    .toList(growable: false);

/// Appels de la roadmap produit V2 (sauvegardes, récompenses, Safe Kit,
/// carte, baptême…). Le reste de l'app passe par [ToreApi].
class ProductApi {
  const ProductApi(this._dio);

  final Dio _dio;

  Json _map(Response<dynamic> response) =>
      Map<String, dynamic>.from(response.data as Map);

  // Soirées sauvegardées
  Future<Json> interest(int eventId) async =>
      _map(await _dio.get('/events/$eventId/interest'));

  Future<Json> setInterest(int eventId, bool interested) async =>
      _map(interested
          ? await _dio.put('/events/$eventId/interest')
          : await _dio.delete('/events/$eventId/interest'));

  Future<List<Json>> myInterests() async =>
      jsonList(_map(await _dio.get('/me/interests'))['items']);

  String calendarFileUrl(int eventId, {int? reminderMinutes}) =>
      '${_dio.options.baseUrl}/calendar/events/$eventId.ics'
      '${reminderMinutes == null ? '' : '?reminder=$reminderMinutes'}';

  // Espace de la structure, commun avec le Forum
  String _structure(String slug) =>
      '/forum/structures/${Uri.encodeComponent(slug)}';

  Future<Json> structureDiscussions(String slug) async =>
      _map(await _dio.get('${_structure(slug)}/discussions'));

  Future<void> sendStructureMessage(
    String slug, {
    required String title,
    required String body,
    required String idempotencyKey,
    int? channelId,
    int? parentId,
  }) =>
      _dio.post(
        '${_structure(slug)}/discussions',
        data: {
          'title': title,
          'body': body,
          if (channelId != null) 'channel_id': channelId,
          if (parentId != null) 'parent_id': parentId,
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );

  Future<List<Json>> structurePlanning(String slug) async =>
      jsonList(_map(await _dio.get('${_structure(slug)}/planning'))['items']);

  // Récompenses
  Future<Json> rewards() async => _map(await _dio.get('/me/rewards'));

  Future<List<Json>> perks() async =>
      jsonList(_map(await _dio.get('/rewards/perks'))['items']);

  Future<String> claimPerk(int perkId) async =>
      _map(await _dio.post('/rewards/perks/$perkId/claim'))['code'].toString();

  // Marchés
  Future<void> disputeMarket(int marketId, String reason) =>
      _dio.post('/polymarket/bets/$marketId/dispute', data: {'reason': reason});

  Future<Json> marketSettings(int eventId) async =>
      _map(await _dio.get('/events/$eventId/polymarket/settings'));

  Future<void> setStaffCanPlay(int eventId, bool value) =>
      _dio.put('/events/$eventId/polymarket/settings',
          data: {'staffCanPlay': value});

  Future<void> createMarket(int eventId, Json body, String key) =>
      _dio.post('/events/$eventId/polymarket',
          data: body, options: Options(headers: {'Idempotency-Key': key}));

  /// Votes automatiques proposés pour cette soirée.
  Future<Json> readyMarkets(int eventId) async =>
      _map(await _dio.get('/events/$eventId/polymarket/suggestions'));

  Future<void> openReadyMarkets(int eventId, List<Json> items, String key) =>
      _dio.post('/events/$eventId/polymarket/suggestions',
          data: {'items': items},
          options: Options(headers: {'Idempotency-Key': key}));

  // Safe Kit
  Future<Json> locations(int eventId) async =>
      _map(await _dio.get('/events/$eventId/safety/location'));

  Future<void> shareLocation(int eventId,
          {required double lat, required double lng, required int minutes}) =>
      _dio.put('/events/$eventId/safety/location',
          data: {'lat': lat, 'lng': lng, 'minutes': minutes});

  Future<void> stopLocation(int eventId) =>
      _dio.delete('/events/$eventId/safety/location');

  // Carte
  Future<List<Json>> mapPoints({int? eventId}) async =>
      jsonList(_map(await _dio.get('/map/points',
          queryParameters: {if (eventId != null) 'eventId': eventId}))['items']);

  // Signalement
  Future<void> report(String slug,
          {required String targetType,
          int? targetId,
          required String reason,
          String? details}) =>
      _dio.post('/forum/structures/$slug/reports', data: {
        'targetType': targetType,
        if (targetId != null) 'targetId': targetId,
        'reason': reason,
        if (details != null && details.isNotEmpty) 'details': details,
      });

  // Commandes bar
  Future<Json> changeOrderItem(
          {required int barId,
          required int orderId,
          required int itemId,
          int? substituteId,
          required String reason,
          required String key}) async =>
      _map(await _dio.post(
          '/ops/bars/$barId/orders/$orderId/items/$itemId/change',
          data: {
            if (substituteId != null) 'substitute_menu_item_id': substituteId,
            'reason': reason,
          },
          options: Options(headers: {'Idempotency-Key': key})));

  // Baptême
  String _campaign(int committeeId, int campaignId) =>
      '/committees/$committeeId/bapteme/campaigns/$campaignId';

  Future<Json> bapteme(int committeeId, int campaignId) async =>
      _map(await _dio
          .get('${_campaign(committeeId, campaignId)}/organisation'));

  Future<void> addSupervisor(
          int committeeId, int campaignId, String name, String role) =>
      _dio.post('${_campaign(committeeId, campaignId)}/supervisors',
          data: {'name': name, if (role.isNotEmpty) 'role': role});

  Future<void> removeSupervisor(int committeeId, int campaignId, int id) =>
      _dio.delete('${_campaign(committeeId, campaignId)}/supervisors/$id');

  Future<void> markAttendance(int committeeId, int campaignId,
          {required int slotId,
          required int inviteId,
          required String status}) =>
      _dio.put('${_campaign(committeeId, campaignId)}/attendance', data: {
        'slotId': slotId,
        'inviteId': inviteId,
        'status': status,
      });

  /// Heures saisies par le comité, envoyées telles quelles.
  Future<void> addSlot(int committeeId, int campaignId,
          {required DateTime start, required String place}) =>
      _dio.post('/committees/$committeeId/bapteme/slots',
          data: {
            'campaignId': campaignId,
            'startsAt': start.toIso8601String(),
            'endsAt': start.add(const Duration(hours: 2)).toIso8601String(),
            'location': place,
            'description': 'Créneau',
          },
          options: Options(headers: {
            'Idempotency-Key': 'slot-${DateTime.now().microsecondsSinceEpoch}',
          }));

  Future<void> addChecklistItem(
          int committeeId, int campaignId, String label) =>
      _dio.post('${_campaign(committeeId, campaignId)}/checklist',
          data: {'label': label});

  Future<void> setChecklistItem(
          int committeeId, int campaignId, int id, bool done) =>
      _dio.patch('${_campaign(committeeId, campaignId)}/checklist/$id',
          data: {'done': done});

  Future<void> archiveCampaign(int committeeId, int campaignId) =>
      _dio.post('${_campaign(committeeId, campaignId)}/archive',
          data: {'anonymize': true});
}

final productApiProvider = Provider<ProductApi>(
    (ref) => ProductApi(ref.watch(apiClientProvider).dio));
