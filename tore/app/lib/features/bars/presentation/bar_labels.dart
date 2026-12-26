import 'package:flutter/material.dart';

/// Nom et icône des modules qu'un bar peut activer.
const _modules = <String, (String, IconData)>{
  'qr': ('QR', Icons.qr_code_2),
  'menu': ('Menu', Icons.restaurant_menu_outlined),
  'wallet': ('Crédits', Icons.account_balance_wallet_outlined),
  'bets': ('Polymarket', Icons.query_stats),
  'polymarket': ('Polymarket', Icons.query_stats),
  'events': ('Soirées', Icons.celebration_outlined),
  'map': ('Carte', Icons.map_outlined),
  'ticker': ('En direct', Icons.show_chart),
};

String barModuleLabel(String key) =>
    _modules[key.toLowerCase()]?.$1 ?? key.replaceAll('_', ' ');

IconData? barModuleIcon(String key) => _modules[key.toLowerCase()]?.$2;

String barStatusLabel(String? status) => switch (status?.toUpperCase()) {
      'LIVE' => 'SOIRÉE EN COURS',
      'OPEN' => 'SOIRÉE PRÉVUE',
      'CLOSED' => 'FERMÉ',
      _ => 'RIEN DE PRÉVU',
    };
