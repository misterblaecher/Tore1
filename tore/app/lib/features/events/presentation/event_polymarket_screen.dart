import 'package:flutter/material.dart';

import '../../navigation/presentation/polymarket_tab_screen.dart';

/// Marchés liés à une soirée, accessibles depuis son hub uniquement.
class EventPolymarketScreen extends StatelessWidget {
  const EventPolymarketScreen({super.key, required this.eventId});

  final int eventId;

  @override
  Widget build(BuildContext context) {
    return PolymarketTabScreen(eventId: eventId);
  }
}
