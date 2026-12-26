import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/error_mapper.dart';
import '../../../shared/utils/runtime_write_guard.dart';
import '../../../shared/utils/write_gate.dart';
import '../../../shared/widgets/service_limited_banner.dart';
import '../../../state.dart';
import '../../../ui/components/tore_card.dart';
import '../../../ui/components/tore_cta.dart';
import '../../../ui/components/tore_divider.dart';
import '../../../ui/components/tore_list_row.dart';
import '../../orders/presentation/order_qr_screen.dart';
import 'cart_state.dart';
import 'menu_item_availability.dart';
import '../../../shared/utils/credits_label.dart';

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({
    super.key,
    required this.eventId,
    required this.tickets,
    required this.eventState,
    this.menuItems = const [],
  });

  final int eventId;
  final int? tickets;
  final String eventState;
  final List<Map<String, dynamic>> menuItems;

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  bool _submitting = false;

  Map<int, Map<String, dynamic>> get _menuById {
    return {
      for (final item in widget.menuItems)
        ((item['id'] as int?) ??
            (item['item_id'] as int?) ??
            (item['drink_id'] as int?) ??
            -1): item,
    };
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider(widget.eventId));
    final controller = ref.read(cartProvider(widget.eventId).notifier);
    final userId = ref.watch(userIdProvider);
    final runtimeWriteBlocked = isWriteBlockedByEventState(widget.eventState);
    final readOnly = isReadOnly(ref);
    final degradedBlocked = isWriteDegradedBlocked(ref, WriteIntent.critical);
    final writeBlocked = isWriteBlocked(
        readOnly: readOnly,
        degradedBlocked: degradedBlocked,
        runtimeBlocked: runtimeWriteBlocked);
    final insufficientBalance =
        widget.tickets != null && cart.totalEstimatedTickets > widget.tickets!;
    final outLines = cart.lines.where((line) {
      final menuItem = _menuById[line.itemId];
      if (menuItem != null) {
        return isMenuItemOut(menuItem);
      }
      final status = line.stockStatus?.toUpperCase();
      return line.available == false || status == 'OUT';
    }).toList();
    final hasUnavailable = outLines.isNotEmpty;
    final canConfirm = !cart.isEmpty &&
        !writeBlocked &&
        !insufficientBalance &&
        !hasUnavailable &&
        userId != null &&
        !_submitting;

    return Scaffold(
      appBar: AppBar(title: const Text('Panier')),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            if (writeBlocked)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ServiceLimitedBanner(
                    message: writeBlockedMessage(
                        readOnly: readOnly,
                        degradedBlocked: degradedBlocked,
                        runtimeState: widget.eventState)),
              ),
            if (insufficientBalance)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: ServiceLimitedBanner(
                    message: 'Crédits insuffisants pour confirmer ce panier.'),
              ),
            if (hasUnavailable)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: ServiceLimitedBanner(
                    message:
                        'Un ou plusieurs articles sont indisponibles. Retire-les pour confirmer.'),
              ),
            ToreCard(
              child: Column(
                children: [
                  ToreListRow(
                      title: 'Articles',
                      trailing: Text(cart.totalItems.toString())),
                  const ToreDivider(),
                  ToreListRow(
                      title: 'Total',
                      trailing: Text(creditsLabel(cart.totalTickets))),
                  if (cart.totalFeesTickets > 0) ...[
                    const ToreDivider(),
                    ToreListRow(
                        title: 'Frais estimés',
                        trailing: Text(creditsLabel(cart.totalFeesTickets))),
                  ],
                  const ToreDivider(),
                  ToreListRow(
                      title: 'Total estimé',
                      trailing: Text(creditsLabel(cart.totalEstimatedTickets))),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: cart.isEmpty
                  ? const Center(
                      child: Text(
                          'Panier vide. Ajoute un article depuis le menu.'))
                  : ListView.separated(
                      itemCount: cart.lines.length,
                      separatorBuilder: (_, __) => const ToreDivider(),
                      itemBuilder: (context, index) {
                        final line = cart.lines[index];
                        final unavailable = outLines
                            .any((entry) => entry.itemId == line.itemId);
                        return ToreListRow(
                          title: '${line.name} ×${line.qty}',
                          subtitle: unavailable
                              ? 'Indispo'
                              : '${creditsLabel(line.ticketCost)} par article',
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                  onPressed: _submitting ? null : () =>
                                      controller.decrement(line.itemId),
                                  icon:
                                      const Icon(Icons.remove_circle_outline)),
                              IconButton(
                                  onPressed: _submitting || unavailable ? null : () =>
                                      controller.increment(line.itemId),
                                  icon: const Icon(Icons.add_circle_outline)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            if (hasUnavailable)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ToreCTA(
                  label: 'Retirer indisponibles',
                  style: ToreCTAStyle.secondary,
                  onPressed: _submitting ? null : () {
                    for (final line in outLines) {
                      controller.remove(line.itemId);
                    }
                  },
                ),
              ),
            const SizedBox(height: 8),
            ToreCTA(
              label: _submitting ? 'Confirmation...' : 'Confirmer',
              busy: _submitting,
              onPressed: canConfirm
                  ? () => _confirmOrder(context, userId: userId, cart: cart)
                  : null,
            ),
            const SizedBox(height: 8),
            ToreCTA(
              label: 'Vider',
              style: ToreCTAStyle.secondary,
              onPressed:
                  (cart.isEmpty || writeBlocked || _submitting) ? null : controller.clear,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmOrder(BuildContext context,
      {required String userId, required CartState cart}) async {
    if (_submitting || cart.isEmpty) return;
    setState(() => _submitting = true);
    try {
      final api = ref.read(apiProvider);
      final barId = cart.lines.first.barId;
      final key = ref.read(cartProvider(widget.eventId).notifier)
          .orderIdempotencyKey(eventId: widget.eventId, userId: userId);
      final order = await api.createOrder(
        barId: barId,
        eventId: widget.eventId,
        userId: userId,
        paymentMode: 'tickets',
        items: cart.lines
            .map(
              (line) => {
                'item_id': line.itemId,
                'qty': line.qty,
              },
            )
            .toList(),
        idempotencyKey: key,
      );
      final orderId = (order['id'] as num?)?.toInt() ??
          int.tryParse(order['id']?.toString() ?? '');
      if (orderId == null || orderId <= 0) {
        throw const FormatException('La commande n’a pas pu être confirmée. Réessaie avec le même panier.');
      }
      if (!context.mounted) return;

      ref.read(cartProvider(widget.eventId).notifier).clear();
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
            builder: (_) => OrderQrScreen(
                orderId: orderId,
                estimatedTickets: cart.totalEstimatedTickets)),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_friendlyError(e))));
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  String _friendlyError(Object error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout) {
        return 'Timeout réseau. Réessaie.';
      }
      if (error.response?.statusCode == 429) {
        return 'Trop de requêtes. Réessaie dans quelques secondes.';
      }
      final data = error.response?.data;
      if (data is Map && data['detail'] is Map) {
        final detail = Map<String, dynamic>.from(data['detail'] as Map);
        final reason = detail['reason']?.toString();
        if (reason == 'insufficient_balance') return 'Pas assez de crédits.';
      }
    }
    final runtimeMessage = ErrorMapper.runtimeBlockedMessage(error);
    return runtimeMessage ?? ErrorMapper.message(error);
  }
}
