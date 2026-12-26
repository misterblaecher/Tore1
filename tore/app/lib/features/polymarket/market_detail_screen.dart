import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/network/error_mapper.dart';
import '../../state.dart';
import '../../shared/utils/runtime_write_guard.dart';
import '../../shared/utils/write_gate.dart';
import '../../shared/utils/date_labels.dart';
import '../../shared/widgets/service_limited_banner.dart';
import '../../theme/da.dart';
import '../../ui/da/da_widgets.dart';
import '../../product_api.dart';
import '../home/presentation/home_providers.dart';
import 'create_market_screen.dart';
import 'market_chart.dart';
import 'polymarket_models.dart';

const _quickStakes = [5, 10, 25, 50];

String sideLabel(String side) => switch (side.toUpperCase()) {
      'YES' => 'OUI',
      'NO' => 'NON',
      _ => 'ANNULÉ',
    };

class MarketDetailScreen extends ConsumerStatefulWidget {
  const MarketDetailScreen(
      {super.key,
      required this.marketId,
      this.eventId,
      this.canResolve = false});

  final int marketId;
  final int? eventId;
  final bool canResolve;

  @override
  ConsumerState<MarketDetailScreen> createState() => _MarketDetailScreenState();
}

class _MarketDetailScreenState extends ConsumerState<MarketDetailScreen> {
  MarketDetail? _market;
  List<TradeRow> _history = [];
  String? _nextCursor;
  bool _loading = true;
  bool _submitting = false;
  String? _bannerReason;
  final _customCtrl = TextEditingController();
  int _amount = 10;

  /// Clé anti-doublon du Pick en cours : conservée si l'envoi échoue (un
  /// nouvel essai ne débite pas deux fois), renouvelée après un succès.
  String? _pendingKey;
  String? _pendingPick;
  final Set<String> _historyIds = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _customCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_market == null) setState(() => _loading = true);
    try {
      final res =
          await ref.read(apiProvider).fetchPolymarketMarket(widget.marketId);
      if (!mounted) return;
      setState(() {
        _market = res.market;
        _history = res.myHistory;
        _historyIds
          ..clear()
          ..addAll(res.myHistory.map((e) => e.id));
        _nextCursor = res.nextCursor;
      });
      await _resolveRuntimeBlock();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              ErrorMapper.runtimeBlockedMessage(e) ?? ErrorMapper.message(e))));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resolveRuntimeBlock() async {
    final eventId = widget.eventId ?? _market?.eventId;
    if (eventId == null) return;
    try {
      final event = await ref.read(apiProvider).getEvent(eventId);
      final reason = _extractRuntimeReason(event);
      if (mounted) setState(() => _bannerReason = reason);
    } catch (_) {}
  }

  String? _extractRuntimeReason(Map<String, dynamic> json) {
    final reason = json['reason']?.toString();
    final state = (json['runtime_state'] ?? json['state'] ?? json['status'])
        ?.toString()
        .toLowerCase();
    if (json['event_paused'] == true) return 'event_paused';
    if (json['read_only'] == true) return 'read_only';
    if (json['frozen'] == true) return 'frozen';
    if (json['closed'] == true) return 'closed';
    return normalizeRuntimeBlockReason(state: state, reason: reason);
  }

  bool get _writeBlocked => _bannerReason != null;

  String _keyFor(String side) {
    final pick = '$side-$_amount';
    if (_pendingKey == null || _pendingPick != pick) {
      _pendingPick = pick;
      _pendingKey = 'pm-${widget.marketId}'
          '-${DateTime.now().millisecondsSinceEpoch}'
          '-${Random().nextInt(1 << 30)}';
    }
    return _pendingKey!;
  }

  Future<void> _submit(String side) async {
    final market = _market;
    if (_submitting || _writeBlocked || market == null) return;
    final messenger = ScaffoldMessenger.of(context);
    if (_amount < 1) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Montant invalide (minimum 1).')));
      return;
    }
    final yes = side == 'yes';
    final gain = market.estimatedPayout(yes: yes, stake: _amount);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Pick ${sideLabel(side)}'),
        content: Text(
          'Tu engages $_amount crédits. Si ${sideLabel(side)} l’emporte, tu '
          'récupères environ $gain crédits. Sinon, ils sont perdus.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Valider')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _submitting = true);
    try {
      await ref.read(apiProvider).postPolymarketPosition(
            marketId: widget.marketId,
            eventId: widget.eventId,
            side: side,
            amountCents: _amount,
            idempotencyKey: _keyFor(side),
          );
      _pendingKey = null;
      if (!mounted) return;
      ref.invalidate(creditBalanceProvider);
      ref.invalidate(liveMarketsProvider);
      await _load();
      if (!messenger.mounted) return;
      messenger
          .showSnackBar(const SnackBar(content: Text('Pick enregistré ✅')));
    } catch (e) {
      if (!messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(ErrorMapper.message(e))));
      final runtimeReason =
          normalizeRuntimeBlockReason(reason: _extractErrorReason(e));
      if (runtimeReason != null && mounted) {
        setState(() => _bannerReason = runtimeReason);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _resolveMarket() async {
    final eventId = widget.eventId ?? _market?.eventId;
    if (eventId == null || _market == null) return;
    String outcome = 'YES';
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clôturer ce marché'),
        content: StatefulBuilder(
          builder: (context, setLocal) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButton<String>(
                  value: outcome,
                  items: const [
                    DropdownMenuItem(value: 'YES', child: Text('OUI')),
                    DropdownMenuItem(value: 'NO', child: Text('NON')),
                    DropdownMenuItem(value: 'VOID', child: Text('Annuler le marché'))
                  ],
                  onChanged: (v) => setLocal(() => outcome = v ?? 'YES')),
              TextField(
                  controller: reasonCtrl,
                  decoration: const InputDecoration(labelText: 'Raison (3 lettres minimum)')),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Valider'))
        ],
      ),
    );
    if (ok != true || reasonCtrl.text.trim().length < 3) return;
    try {
      await ref.read(apiProvider).resolveEventPolymarketMarket(
          eventId: eventId,
          marketId: widget.marketId,
          outcome: outcome,
          reason: reasonCtrl.text.trim());
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(ErrorMapper.message(error))));
    }
  }

  String? _extractErrorReason(Object e) {
    if (e is ApiException) {
      final detail = e.details;
      if (detail is Map && detail['detail'] is Map) {
        return (detail['detail'] as Map)['reason']?.toString();
      }
    }
    return null;
  }

  Future<void> _loadMoreHistory() async {
    if (_nextCursor == null) return;
    try {
      final page = await ref
          .read(apiProvider)
          .fetchMyHistory(marketId: widget.marketId, cursor: _nextCursor);
      if (!mounted) return;
      setState(() {
        final fresh = page.items.where((e) => _historyIds.add(e.id)).toList();
        _history = [..._history, ...fresh];
        _nextCursor = page.nextCursor;
      });
    } catch (_) {}
  }

  Future<void> _dispute() async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Contester le résultat'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Les paiements sont bloqués jusqu’à la décision de '
                'l’organisateur.'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLines: 3,
              maxLength: 300,
              decoration:
                  const InputDecoration(labelText: 'Pourquoi est-ce faux ?'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Retour')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('Contester')),
        ],
      ),
    );
    if (reason == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (reason.length < 5) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Explique en quelques mots.')));
      return;
    }
    setState(() => _submitting = true);
    try {
      await ref
          .read(productApiProvider)
          .disputeMarket(widget.marketId, reason);
      await _load();
    } catch (error) {
      if (messenger.mounted) {
        messenger
            .showSnackBar(SnackBar(content: Text(ErrorMapper.message(error))));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final readOnly = isReadOnly(ref);
    final degradedBlocked = isWriteDegradedBlocked(ref, WriteIntent.critical);
    final market = _market;
    if (_loading || market == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('MARCHÉ')),
        body: Center(
          child: _loading
              ? const CircularProgressIndicator()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Marché introuvable.'),
                    const SizedBox(height: 12),
                    DaButton.ghost(
                      label: 'Réessayer',
                      icon: Icons.refresh,
                      onPressed: _load,
                    ),
                  ],
                ),
        ),
      );
    }

    final eventId = widget.eventId ?? market.eventId;
    final canResolve = eventId != null &&
        (widget.canResolve ||
            ref
                    .watch(marketSettingsProvider(eventId))
                    .valueOrNull?['canManage'] ==
                true);
    final closed = !market.isLive || market.outcome != null;
    final expired =
        market.closesAt != null && market.closesAt!.isBefore(DateTime.now());
    final networkBlocked = isWriteBlocked(
        readOnly: readOnly,
        degradedBlocked: degradedBlocked,
        runtimeBlocked: _writeBlocked);
    final blocked = networkBlocked ||
        closed ||
        expired ||
        !market.participationEnabled;
    final blockedMessage = closed || expired
        ? 'Marché clôturé : les Picks sont terminés.'
        : !market.participationEnabled
            ? 'Les Picks avec crédits ne sont pas encore ouverts.'
            : writeBlockedMessage(
                readOnly: readOnly,
                degradedBlocked: degradedBlocked,
                runtimeReason: _bannerReason);

    return Scaffold(
      appBar: AppBar(title: const Text('MARCHÉ')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Row(
              children: [
                if (closed)
                  const DaTag(label: 'Résolu')
                else if (expired)
                  const DaTag(label: 'En attente du résultat')
                else
                  const DaLiveBadge(),
                const SizedBox(width: 8),
                DaTag(
                  label: market.type.toLowerCase() == 'subjective'
                      ? 'Subjectif'
                      : 'Objectif',
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(market.question, style: DaText.section),
            const SizedBox(height: 14),
            if (market.outcome != null) ...[
              _OutcomeCard(market: market),
              const SizedBox(height: 14),
              if (!market.isFinal) ...[
                _PendingCard(
                  market: market,
                  onDispute: market.canDispute && !_submitting ? _dispute : null,
                ),
                const SizedBox(height: 14),
              ],
            ],
            _ChartCard(market: market),
            const SizedBox(height: 14),
            _StatsCard(market: market),
            if (market.myPositionTotal > 0) ...[
              const SizedBox(height: 14),
              _PositionCard(market: market),
            ],
            const SizedBox(height: 14),
            if (blocked)
              ServiceLimitedBanner(message: blockedMessage)
            else
              _pickForm(market),
            if (canResolve &&
                (market.outcome == null ||
                    (!market.isFinal && market.disputesCount > 0))) ...[
              const SizedBox(height: 14),
              DaButton.outlineGold(
                label: market.outcome == null
                    ? 'Clôturer ce marché'
                    : 'Trancher la contestation',
                icon: Icons.gavel_outlined,
                onPressed: _resolveMarket,
              ),
            ],
            if ((market.rules ?? market.description ?? '').isNotEmpty) ...[
              const SizedBox(height: 22),
              const DaSectionHeader('RÈGLE DU MARCHÉ'),
              Text(market.rules ?? market.description!, style: DaText.meta),
            ],
            const SizedBox(height: 10),
            Text(
              'Tous les crédits engagés forment un pot commun. Les gagnants '
              'se le partagent selon leur mise.',
              style: DaText.small,
            ),
            if (_history.isNotEmpty) ...[
              const SizedBox(height: 22),
              const DaSectionHeader('MES PICKS'),
              for (final trade in _history) _TradeLine(trade: trade),
              if (_nextCursor != null)
                TextButton(
                    onPressed: _loadMoreHistory,
                    child: const Text('Charger plus')),
            ],
          ],
        ),
      ),
    );
  }

  Widget _pickForm(MarketDetail market) {
    final balance = ref.watch(creditBalanceProvider).valueOrNull;
    final tooMuch = balance != null && _amount > balance;
    final canPick = !_submitting && _amount > 0 && !tooMuch;
    return DaCard(
      highlight: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Ma mise', style: DaText.cardTitle)),
              if (balance != null)
                Text('Solde : $balance crédits', style: DaText.small),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final stake in _quickStakes)
                DaFilterPill(
                  label: '$stake',
                  selected: _amount == stake,
                  onTap: () => setState(() {
                    _amount = stake;
                    _customCtrl.clear();
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _customCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: InputDecoration(
              labelText: 'Autre montant',
              suffixText: 'crédits',
              errorText: tooMuch ? 'Ton solde est de $balance crédits.' : null,
            ),
            onChanged: (value) => setState(
                () => _amount = value.isEmpty ? 10 : int.parse(value)),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (final yes in const [true, false]) ...[
                if (!yes) const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                yes ? DaColors.gold : DaColors.red,
                            foregroundColor:
                                yes ? DaColors.goldInk : Colors.white,
                          ),
                          onPressed:
                              canPick ? () => _submit(yes ? 'yes' : 'no') : null,
                          child: Text(yes ? 'Pick OUI' : 'Pick NON'),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Gain possible ≈ '
                        '${market.estimatedPayout(yes: yes, stake: _amount)}',
                        style: DaText.small,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.market});

  final MarketDetail market;

  @override
  Widget build(BuildContext context) {
    final yes = (market.yesPct.clamp(0.0, 1.0) * 100).round();
    return DaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('OUI $yes %',
                  style: DaText.metric.copyWith(color: DaColors.goldBright)),
              const Spacer(),
              Text('NON ${100 - yes} %',
                  style: DaText.metric.copyWith(color: DaColors.redBright)),
            ],
          ),
          const SizedBox(height: 14),
          MarketChart(values: market.history),
          const SizedBox(height: 6),
          Text('Part du OUI, Pick après Pick', style: DaText.small),
        ],
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.market});

  final MarketDetail market;

  @override
  Widget build(BuildContext context) {
    final closesAt = market.closesAt;
    return DaCard(
      child: Column(
        children: [
          _StatLine('Pot commun', '${market.poolYes + market.poolNo} crédits'),
          _StatLine('Répartition',
              'OUI ${market.poolYes} · NON ${market.poolNo}'),
          _StatLine('Participants', '${market.participants}'),
          if (market.observedValue != null)
            _StatLine('Compté par TORÈ',
                '${market.observedValue} (seuil ${market.autoThreshold})'),
          if (closesAt != null)
            _StatLine(
              closesAt.isBefore(DateTime.now()) ? 'Clôturé' : 'Clôture',
              dayTimeLabel(closesAt),
            ),
        ],
      ),
    );
  }
}

class _StatLine extends StatelessWidget {
  const _StatLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Text(label, style: DaText.meta),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: DaText.body.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
}

class _PositionCard extends StatelessWidget {
  const _PositionCard({required this.market});

  final MarketDetail market;

  @override
  Widget build(BuildContext context) => DaCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ma position', style: DaText.cardTitle),
            const SizedBox(height: 6),
            if (market.myPositionYes > 0)
              _StatLine('OUI · ${market.myPositionYes} engagés',
                  '≈ ${market.payoutYes} si OUI'),
            if (market.myPositionNo > 0)
              _StatLine('NON · ${market.myPositionNo} engagés',
                  '≈ ${market.payoutNo} si NON'),
          ],
        ),
      );
}

/// Résultat encore provisoire : délai de contestation avant paiement.
class _PendingCard extends StatelessWidget {
  const _PendingCard({required this.market, required this.onDispute});

  final MarketDetail market;
  final VoidCallback? onDispute;

  @override
  Widget build(BuildContext context) {
    final until = market.disputeUntil;
    final disputed = market.disputesCount > 0;
    return DaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(disputed ? 'Résultat contesté' : 'Résultat provisoire',
              style: DaText.cardTitle),
          const SizedBox(height: 4),
          Text(
            disputed
                ? 'L’organisateur doit trancher avant tout paiement.'
                : 'Les gains sont versés'
                    '${until == null ? ' bientôt' : ' après ${timeLabel(until)}'},'
                    ' si personne ne conteste.',
            style: DaText.meta,
          ),
          if (market.disputedByMe)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: DaTag(label: 'Tu as contesté'),
            ),
          if (onDispute != null) ...[
            const SizedBox(height: 12),
            DaButton.ghost(
              label: 'Contester',
              icon: Icons.gavel_outlined,
              onPressed: onDispute,
            ),
          ],
        ],
      ),
    );
  }
}

/// Résultat du marché, avec une courte animation d'apparition.
class _OutcomeCard extends StatelessWidget {
  const _OutcomeCard({required this.market});

  final MarketDetail market;

  @override
  Widget build(BuildContext context) {
    final outcome = market.outcome!;
    final cancelled = outcome != 'YES' && outcome != 'NO';
    final played = market.myPositionTotal > 0;
    final won = (outcome == 'YES' && market.myPositionYes > 0) ||
        (outcome == 'NO' && market.myPositionNo > 0);
    final (IconData icon, Color color, String title) = cancelled
        ? (Icons.undo, DaColors.textSoft, 'Marché annulé')
        : !played
            ? (Icons.flag_outlined, DaColors.gold,
                'Résultat : ${sideLabel(outcome)}')
            : won
                ? (Icons.emoji_events, DaColors.goldBright, 'Gagné !')
                : (Icons.close, DaColors.redBright, 'Perdu');
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutBack,
      builder: (_, value, child) => Opacity(
        opacity: value.clamp(0.0, 1.0),
        child: Transform.scale(scale: 0.9 + 0.1 * value, child: child),
      ),
      child: DaCard(
        highlight: played && won,
        child: Row(
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: DaText.cardTitle.copyWith(color: color)),
                  if (played && !cancelled)
                    Text('Le résultat est ${sideLabel(outcome)}.',
                        style: DaText.meta),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TradeLine extends StatelessWidget {
  const _TradeLine({required this.trade});

  final TradeRow trade;

  @override
  Widget build(BuildContext context) {
    final yes = trade.side.toUpperCase() == 'YES';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          DaTag(
            label: sideLabel(trade.side),
            color: yes ? DaColors.goldBright : DaColors.redBright,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(dayTimeLabel(trade.ts), style: DaText.meta)),
          Text('${trade.amount} crédits', style: DaText.body),
        ],
      ),
    );
  }
}
