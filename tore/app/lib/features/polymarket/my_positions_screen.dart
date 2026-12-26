import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/error_mapper.dart';
import '../../core/auth/auth_session_provider.dart';
import '../../state.dart';
import '../../theme/da.dart';
import '../../ui/da/da_widgets.dart';
import '../auth/presentation/email_auth_screen.dart';
import 'market_detail_screen.dart';
import 'polymarket_models.dart';

class MyPositionsScreen extends ConsumerStatefulWidget {
  const MyPositionsScreen(
      {super.key, required this.scope, required this.eventId});

  final String scope;
  final int? eventId;

  @override
  ConsumerState<MyPositionsScreen> createState() => _MyPositionsScreenState();
}

class _MyPositionsScreenState extends ConsumerState<MyPositionsScreen> {
  final _ctrl = ScrollController();
  List<PositionRow> _items = [];
  String? _nextCursor;
  bool _loading = true;
  bool _paging = false;
  String? _error;
  bool _finished = false;
  final Set<int> _seenMarketIds = <int>{};
  final Set<String> _seenCursors = <String>{};

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() {
      if (_ctrl.position.pixels > _ctrl.position.maxScrollExtent - 260)
        _loadMore();
    });
    _refresh();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _items = [];
      _nextCursor = null;
      _loading = true;
      _error = null;
      _seenMarketIds.clear();
      _seenCursors.clear();
    });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_paging) return;
    if (!_loading && _nextCursor == null) return;
    if (_nextCursor != null && _seenCursors.contains(_nextCursor)) return;
    if (_nextCursor != null) _seenCursors.add(_nextCursor!);
    _paging = true;
    try {
      final page = await ref.read(apiProvider).fetchMyPositions(
            scope: widget.scope,
            eventId: widget.eventId,
            status: _finished ? 'resolved' : 'open',
            cursor: _nextCursor,
          );
      if (!mounted) return;
      setState(() {
        final fresh =
            page.items.where((e) => _seenMarketIds.add(e.marketId)).toList();
        _items = [..._items, ...fresh];
        _nextCursor = page.nextCursor;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (e is DioException &&
          (e.response?.statusCode == 401 || e.response?.statusCode == 403)) {
        await ref.read(authSessionProvider.notifier).markUnauthenticated();
        return;
      }
      setState(() => _error = ErrorMapper.message(e));
    } finally {
      _paging = false;
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authSessionProvider);
    if (session.status == AuthStatus.unauthenticated) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mes Picks')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Connecte-toi pour voir tes Picks.',
                    textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const EmailAuthScreen())),
                  child: const Text('Se connecter'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes Picks'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(54),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(
              children: [
                for (final finished in const [false, true])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: DaFilterPill(
                      label: finished ? 'Terminés' : 'En cours',
                      selected: _finished == finished,
                      onTap: _loading || _finished == finished
                          ? null
                          : () {
                              _finished = finished;
                              _refresh();
                            },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : (_error != null)
                ? ListView(
                    children: [
                      const SizedBox(height: 180),
                      Center(child: Text(_error!)),
                      const SizedBox(height: 12),
                      Center(
                          child: OutlinedButton(
                              onPressed: _refresh,
                              child: const Text('Réessayer'))),
                    ],
                  )
                : _items.isEmpty
                    ? ListView(
                        children: const [
                          SizedBox(height: 200),
                          Center(
                              child: Text('Aucun Pick pour le moment.')),
                        ],
                      )
                    : ListView.builder(
                        controller: _ctrl,
                        itemCount: _items.length + 1,
                        itemBuilder: (_, i) {
                          if (i == _items.length) {
                            if (_nextCursor == null)
                              return const SizedBox(height: 30);
                            return Padding(
                              padding: const EdgeInsets.all(12),
                              child: Center(
                                child: OutlinedButton.icon(
                                  onPressed: _loadMore,
                                  icon: const Icon(Icons.expand_more),
                                  label: const Text('Charger plus'),
                                ),
                              ),
                            );
                          }
                          final p = _items[i];
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                            child: DaCard(
                              onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => MarketDetailScreen(
                                          marketId: p.marketId))),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p.question,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: DaText.body.copyWith(
                                          fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 10),
                                  Wrap(spacing: 8, runSpacing: 8, children: [
                                    if (p.yesTotal > 0)
                                      DaTag(
                                          label: 'OUI · ${p.yesTotal} crédits',
                                          color: DaColors.goldBright),
                                    if (p.noTotal > 0)
                                      DaTag(
                                          label: 'NON · ${p.noTotal} crédits',
                                          color: DaColors.redBright),
                                    if (p.outcome != null)
                                      DaTag(
                                          label:
                                              'Résultat : ${sideLabel(p.outcome!)}'),
                                  ]),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
      ),
    );
  }
}
