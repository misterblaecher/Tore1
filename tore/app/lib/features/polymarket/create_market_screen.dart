import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/error_mapper.dart';
import '../../product_api.dart';
import '../../shared/utils/date_labels.dart';
import '../../theme/da.dart';
import '../../ui/da/da_widgets.dart';

/// Réglages des marchés d'une soirée : droits, jeu du staff, compteurs.
final marketSettingsProvider = FutureProvider.autoDispose.family<Json, int>(
    (ref, eventId) => ref.watch(productApiProvider).marketSettings(eventId));

enum MarketKind {
  automatic('Automatique', 'TORÈ compte et donne le résultat tout seul.'),
  objective('Vérifiable', 'Tu donnes le résultat, sur un fait précis.'),
  subjective('Avis', 'Tu tranches : tu ne pourras pas jouer dessus.');

  const MarketKind(this.label, this.help);

  final String label;
  final String help;
}

/// Création d'un marché de soirée par son organisateur.
class CreateMarketScreen extends ConsumerStatefulWidget {
  const CreateMarketScreen({super.key, required this.eventId});

  final int eventId;

  @override
  ConsumerState<CreateMarketScreen> createState() => _CreateMarketScreenState();
}

class _CreateMarketScreenState extends ConsumerState<CreateMarketScreen> {
  final _question = TextEditingController();
  final _rules = TextEditingController();
  final _threshold = TextEditingController(text: '100');
  final _key = 'market-create-${DateTime.now().microsecondsSinceEpoch}';
  MarketKind _kind = MarketKind.automatic;
  String? _metric;
  int _hours = 2;
  bool _busy = false;

  @override
  void dispose() {
    _question.dispose();
    _rules.dispose();
    _threshold.dispose();
    super.dispose();
  }

  String? _problem() {
    if (_question.text.trim().length < 6) {
      return 'Écris une question plus longue.';
    }
    if (_kind == MarketKind.automatic) {
      if ((int.tryParse(_threshold.text) ?? 0) < 1) {
        return 'Le seuil doit être d’au moins 1.';
      }
    } else if (_rules.text.trim().length < 10) {
      return 'Explique comment le résultat sera décidé.';
    }
    return null;
  }

  Future<void> _submit(String metric) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final problem = _problem();
    if (problem != null) {
      messenger.showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(productApiProvider).createMarket(
            widget.eventId,
            {
              'question': _question.text.trim(),
              'type':
                  _kind == MarketKind.subjective ? 'subjective' : 'objective',
              'resolvesAt': DateTime.now()
                  .toUtc()
                  .add(Duration(hours: _hours))
                  .toIso8601String(),
              if (_kind == MarketKind.automatic)
                'rule': {
                  'metric': metric,
                  'threshold': int.parse(_threshold.text),
                }
              else
                'rules': _rules.text.trim(),
            },
            _key,
          );
      if (navigator.mounted) navigator.pop(true);
    } catch (error) {
      if (messenger.mounted) {
        messenger
            .showSnackBar(SnackBar(content: Text(ErrorMapper.message(error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(marketSettingsProvider(widget.eventId)).valueOrNull;
    final metrics = jsonList(settings?['metrics']);
    final metric =
        _metric ?? (metrics.isEmpty ? 'entries' : metrics.first['key'] as String);
    return Scaffold(
      appBar: AppBar(title: const Text('Nouveau marché')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          TextField(
            controller: _question,
            maxLength: 160,
            decoration: const InputDecoration(
              labelText: 'Question à laquelle on répond OUI ou NON',
            ),
          ),
          const SizedBox(height: 12),
          const DaSectionHeader('RÉSULTAT'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final kind in MarketKind.values)
                DaFilterPill(
                  label: kind.label,
                  selected: kind == _kind,
                  onTap: () => setState(() => _kind = kind),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(_kind.help, style: DaText.meta),
          const SizedBox(height: 12),
          if (_kind == MarketKind.automatic) ...[
            for (final row in metrics)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: DaCard(
                  padding: const EdgeInsets.all(12),
                  highlight: row['key'] == metric,
                  onTap: () => setState(() => _metric = row['key'] as String),
                  child: Text('Nombre d’${row['label']}'
                      .replaceFirst('d’participants', 'de participants')
                      .replaceFirst('d’commandes', 'de commandes')),
                ),
              ),
            TextField(
              controller: _threshold,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration:
                  const InputDecoration(labelText: 'OUI à partir de…'),
            ),
          ] else
            TextField(
              controller: _rules,
              maxLines: 3,
              decoration: const InputDecoration(
                  labelText: 'Comment le résultat est-il décidé ?'),
            ),
          const SizedBox(height: 20),
          const DaSectionHeader('FIN DES PICKS'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final hours in const [1, 2, 4, 8])
                DaFilterPill(
                  label: 'Dans $hours h',
                  selected: hours == _hours,
                  onTap: () => setState(() => _hours = hours),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
              dayTimeLabel(DateTime.now().add(Duration(hours: _hours))),
              style: DaText.small),
          const SizedBox(height: 24),
          DaButton.gold(
            label: _busy ? 'Création…' : 'Ouvrir le marché',
            icon: Icons.check,
            onPressed: _busy ? null : () => _submit(metric),
          ),
        ],
      ),
    );
  }
}
