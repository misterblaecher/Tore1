import 'package:flutter_riverpod/flutter_riverpod.dart';

enum TickerFilter { all, prices, orders, gifts, alerts }

final tickerFilterProvider =
    StateProvider.family<TickerFilter, int>((ref, eventId) => TickerFilter.all);

extension TickerFilterLabel on TickerFilter {
  String get label {
    switch (this) {
      case TickerFilter.all:
        return 'Tout';
      case TickerFilter.prices:
        return 'Prix';
      case TickerFilter.orders:
        return 'Commandes';
      case TickerFilter.gifts:
        return 'Cadeaux';
      case TickerFilter.alerts:
        return 'Annonces';
    }
  }
}
