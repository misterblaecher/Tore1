import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/network/error_mapper.dart';
import '../../product_api.dart';
import '../../shared/utils/api_date.dart';
import '../../shared/utils/date_labels.dart';
import '../../theme/da.dart';
import '../../ui/da/da_widgets.dart';
import 'create_market_screen.dart';

/// Vote dont TORÈ calcule le résultat (même liste que sur le Forum).
class ReadyMarket {
  ReadyMarket.fromJson(Json json)
      : key = json['key'].toString(),
        category = json['category']?.toString() ?? '',
        template = json['template']?.toString() ?? '',
        threshold = (json['threshold'] as num?)?.toInt() ?? 1,
        current = (json['current'] as num?)?.toInt() ?? 0,
        editable = json['editable'] == true,
        alreadyOpen = json['alreadyOpen'] == true,
        closesLabel = json['closesLabel']?.toString() ?? '',
        closesAt = parseApiDate(json['closesAt']);

  final String key;
  final String category;
  final String template;
  final int threshold;
  final int current;
  final bool editable;
  final bool alreadyOpen;
  final String closesLabel;
  final DateTime? closesAt;

  String question(int value) => template.replaceAll('{n}', '$value');

  /// En dessous, la réponse serait déjà connue.
  bool accepts(int value) => value > current && value <= 100000;
}

final readyMarketsProvider = FutureProvider.autoDispose.family<Json, int>(
    (ref, eventId) => ref.watch(productApiProvider).readyMarkets(eventId));

/// Choix de plusieurs votes à ouvrir d'un coup.
class ReadyMarketsScreen extends ConsumerStatefulWidget {
  const ReadyMarketsScreen({super.key, required this.eventId});

  final int eventId;

  @override
  ConsumerState<ReadyMarketsScreen> createState() => _ReadyMarketsScreenState();
}

class _ReadyMarketsScreenState extends ConsumerState<ReadyMarketsScreen> {
  /// Seuil retenu pour chaque vote coché.
  final Map<String, int> _picked = {};
  bool _busy = false;

  /// Clé anti-doublon : gardée tant que la sélection ne change pas.
  String _key = _newKey();

  static String _newKey() => 'ready-${DateTime.now().microsecondsSinceEpoch}'
      '-${Random().nextInt(1 << 30)}';

  void _change(VoidCallback update) => setState(() {
        update();
        _key = _newKey();
      });

  Future<void> _custom() async {
    final navigator = Navigator.of(context);
    final created = await navigator.push<bool>(
      MaterialPageRoute(
        builder: (_) => CreateMarketScreen(eventId: widget.eventId),
      ),
    );
    if (created == true && navigator.mounted) navigator.pop(true);
  }

  Future<void> _editThreshold(ReadyMarket item) async {
    final controller = TextEditingController(text: '${_picked[item.key]}');
    final value = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('OUI à partir de…'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          decoration: InputDecoration(
            helperText: 'Plus de ${item.current}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(context, int.tryParse(controller.text)),
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    if (value == null || !mounted) return;
    if (!item.accepts(value)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Choisis un nombre plus grand que ${item.current}.')));
      return;
    }
    _change(() => _picked[item.key] = value);
  }

  String _errorText(Object error) {
    final data = switch (error) {
      ApiException() => error.details,
      DioException() => error.response?.data,
      _ => null,
    };
    final detail = data is Map ? data['detail'] : null;
    return switch (detail is Map ? detail['reason'] : null) {
      'threshold_reached' => 'Un des seuils est déjà atteint. Augmente-le.',
      'suggestion_unavailable' =>
        'Un des votes n’est plus disponible. La liste est mise à jour.',
      'rate_limited' => 'Patiente deux minutes avant d’en ouvrir d’autres.',
      _ => ErrorMapper.message(error),
    };
  }

  Future<void> _submit(List<ReadyMarket> selected) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(productApiProvider).openReadyMarkets(
        widget.eventId,
        [
          for (final item in selected)
            {'key': item.key, 'threshold': _picked[item.key]},
        ],
        _key,
      );
      if (navigator.mounted) navigator.pop(true);
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(_errorText(error))));
      }
      if (mounted) ref.invalidate(readyMarketsProvider(widget.eventId));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(readyMarketsProvider(widget.eventId));
    final data = state.valueOrNull;
    final items =
        jsonList(data?['items']).map(ReadyMarket.fromJson).toList();
    final limit = (data?['maxPerRequest'] as num?)?.toInt() ?? 10;
    final selected = [
      for (final item in items)
        if (!item.alreadyOpen && _picked.containsKey(item.key)) item,
    ];
    final categories = {for (final item in items) item.category};
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nouveaux votes'),
        actions: [
          TextButton(
            onPressed: _busy ? null : _custom,
            child: const Text('Ma question'),
          ),
        ],
      ),
      bottomNavigationBar: selected.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: DaButton.gold(
                  label: _busy
                      ? 'Ouverture…'
                      : selected.length > 1
                          ? 'Ouvrir ${selected.length} votes'
                          : 'Ouvrir ce vote',
                  icon: Icons.check,
                  onPressed: _busy ? null : () => _submit(selected),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Text(
            'TORÈ compte et donne le résultat tout seul. '
            'Les seuils suivent la taille de la soirée.',
            style: DaText.meta,
          ),
          if (state.isLoading && data == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (data == null)
            DaEmptyState(
              icon: Icons.wifi_off_outlined,
              title: 'Impossible de charger les votes.',
              message: ErrorMapper.message(state.error ?? ''),
              action: DaButton.outlineGold(
                label: 'Réessayer',
                icon: Icons.refresh,
                onPressed: () =>
                    ref.invalidate(readyMarketsProvider(widget.eventId)),
              ),
            )
          else if (items.isEmpty)
            const DaEmptyState(
              icon: Icons.query_stats,
              title: 'Plus de vote automatique à proposer.',
              message: 'La soirée est terminée ou presque.',
            ),
          for (final category in categories) ...[
            const SizedBox(height: 16),
            DaSectionHeader(category.toUpperCase()),
            for (final item in items)
              if (item.category == category)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _tile(item, selected.length >= limit),
                ),
          ],
        ],
      ),
    );
  }

  Widget _tile(ReadyMarket item, bool full) {
    final on = !item.alreadyOpen && _picked.containsKey(item.key);
    final enabled = !_busy && !item.alreadyOpen && (on || !full);
    final closesAt = item.closesAt;
    final when = closesAt == null ? '' : ', ${dayTimeLabel(closesAt)}';
    return DaCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      highlight: on,
      child: Row(
        children: [
          Expanded(
            child: CheckboxListTile(
              value: on,
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              onChanged: enabled
                  ? (_) => _change(() => on
                      ? _picked.remove(item.key)
                      : _picked[item.key] = item.threshold)
                  : null,
              title: Text(
                item.question(_picked[item.key] ?? item.threshold),
                style: DaText.body,
              ),
              subtitle: Text(
                item.alreadyOpen
                    ? 'Déjà ouvert'
                    : 'Clôture ${item.closesLabel}$when',
                style: DaText.small,
              ),
            ),
          ),
          if (on && item.editable)
            IconButton(
              tooltip: 'Changer le seuil',
              icon: const Icon(Icons.edit_outlined),
              onPressed: _busy ? null : () => _editThreshold(item),
            ),
        ],
      ),
    );
  }
}
