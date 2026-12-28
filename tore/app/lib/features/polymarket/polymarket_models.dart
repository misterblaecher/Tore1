import '../../shared/utils/api_date.dart';

class CursorPage<T> {
  final List<T> items;
  final String? nextCursor;

  const CursorPage({required this.items, required this.nextCursor});
}

class MarketLite {
  final int id;
  final String question;
  final String status;
  final String scope;
  final String type;
  final double yesPrice;
  final double noPrice;
  final double yesPct;
  final double noPct;
  final int poolTickets;
  final int volume;
  final int myPositionYes;
  final int myPositionNo;
  final int myPositionTotal;
  final int? eventId;

  /// Soirée publique du marché, quand la liste en mélange plusieurs.
  final String? eventName;

  const MarketLite({
    required this.id,
    required this.question,
    required this.status,
    required this.scope,
    required this.type,
    required this.yesPrice,
    required this.noPrice,
    required this.yesPct,
    required this.noPct,
    required this.poolTickets,
    required this.volume,
    required this.myPositionYes,
    required this.myPositionNo,
    required this.myPositionTotal,
    required this.eventId,
    this.eventName,
  });

  factory MarketLite.fromJson(Map<String, dynamic> json) {
    int i(dynamic v) => (v as num?)?.toInt() ?? 0;
    double d(dynamic v) => (v as num?)?.toDouble() ?? 0;
    final yp = d(json['yesPct'] ?? json['yes_price']);
    final np = d(json['noPct'] ?? json['no_price']);
    return MarketLite(
      id: i(json['id']),
      question: json['question']?.toString() ?? '',
      status: json['status']?.toString() ?? 'live',
      scope: json['scope']?.toString() ?? 'global',
      type: json['type']?.toString() ??
          json['kind']?.toString().toLowerCase() ??
          'objective',
      yesPrice: d(json['yesPrice'] ?? json['yes_price']),
      noPrice: d(json['noPrice'] ?? json['no_price']),
      yesPct: yp,
      noPct: np > 0 ? np : (1 - yp),
      poolTickets: i(json['poolTickets'] ?? json['liquidity']),
      volume: i(json['volumeTickets'] ?? json['volume']),
      myPositionYes: i(json['my_position_yes']),
      myPositionNo: i(json['my_position_no']),
      myPositionTotal: i(json['my_total']),
      eventId: ((json['eventId'] ?? json['event_id']) as num?)?.toInt(),
      eventName: json['eventName']?.toString(),
    );
  }
}

class MarketDetail extends MarketLite {
  final String? outcome;
  final String? description;
  final String? rules;
  final int poolYes;
  final int poolNo;
  final int participants;
  final DateTime? closesAt;

  /// Part du OUI (0 à 1) après chaque Pick, du plus ancien au plus récent.
  final List<double> history;
  final int payoutYes;
  final int payoutNo;

  /// Faux quand les Picks avec crédits sont coupés côté serveur.
  final bool participationEnabled;

  /// Faux tant que le résultat peut encore être contesté.
  final bool isFinal;
  final DateTime? disputeUntil;
  final int disputesCount;
  final bool canDispute;
  final bool disputedByMe;

  /// Valeur comptée par TORÈ pour un marché automatique.
  final int? observedValue;
  final int? autoThreshold;

  const MarketDetail({
    required super.id,
    required super.question,
    required super.status,
    required super.scope,
    required super.type,
    required super.yesPrice,
    required super.noPrice,
    required super.yesPct,
    required super.noPct,
    required super.poolTickets,
    required super.volume,
    required super.myPositionYes,
    required super.myPositionNo,
    required super.myPositionTotal,
    required super.eventId,
    required this.outcome,
    required this.description,
    required this.rules,
    this.poolYes = 0,
    this.poolNo = 0,
    this.participants = 0,
    this.closesAt,
    this.history = const [],
    this.payoutYes = 0,
    this.payoutNo = 0,
    this.participationEnabled = true,
    this.isFinal = true,
    this.disputeUntil,
    this.disputesCount = 0,
    this.canDispute = false,
    this.disputedByMe = false,
    this.observedValue,
    this.autoThreshold,
  });

  bool get isLive => status.toLowerCase() == 'live';

  /// Gain estimé pour une mise, règle du pot commun : les gagnants se
  /// partagent tout le pot au prorata de leur mise. Change à chaque Pick.
  int estimatedPayout({required bool yes, required int stake}) {
    if (stake <= 0) return 0;
    final side = (yes ? poolYes : poolNo) + stake;
    return (stake * (poolYes + poolNo + stake) / side).round();
  }

  factory MarketDetail.fromJson(Map<String, dynamic> json) {
    final lite = MarketLite.fromJson(json);
    final position = (json['position'] is Map)
        ? Map<String, dynamic>.from(json['position'] as Map)
        : <String, dynamic>{};
    return MarketDetail(
      id: lite.id,
      question: lite.question,
      status: lite.status,
      scope: lite.scope,
      type: lite.type,
      yesPrice: lite.yesPrice,
      noPrice: lite.noPrice,
      yesPct: lite.yesPct,
      noPct: lite.noPct,
      poolTickets: lite.poolTickets,
      volume: lite.volume,
      myPositionYes:
          (position['yesShares'] as num?)?.toInt() ?? lite.myPositionYes,
      myPositionNo:
          (position['noShares'] as num?)?.toInt() ?? lite.myPositionNo,
      myPositionTotal:
          (position['totalShares'] as num?)?.toInt() ?? lite.myPositionTotal,
      eventId: lite.eventId,
      outcome:
          json['outcome']?.toString() ?? json['resolved_outcome']?.toString(),
      description: json['description']?.toString(),
      rules: json['rules']?.toString(),
      poolYes: (json['poolYes'] as num?)?.toInt() ?? 0,
      poolNo: (json['poolNo'] as num?)?.toInt() ?? 0,
      participants: (json['participants'] as num?)?.toInt() ?? 0,
      closesAt: parseApiDate(json['closesAt']),
      history: ((json['history'] as List?) ?? const [])
          .whereType<Map>()
          .map((point) => (point['yesPct'] as num?)?.toDouble())
          .whereType<double>()
          .toList(growable: false),
      payoutYes: (position['payoutYes'] as num?)?.toInt() ?? 0,
      payoutNo: (position['payoutNo'] as num?)?.toInt() ?? 0,
      participationEnabled: json['participationEnabled'] != false,
      isFinal: json['isFinal'] != false,
      disputeUntil: parseApiDate(json['disputeUntil']),
      disputesCount: (json['disputesCount'] as num?)?.toInt() ?? 0,
      canDispute: json['canDispute'] == true,
      disputedByMe: json['disputedByMe'] == true,
      observedValue: ((json['autoRule'] as Map?)?['observed'] as num?)?.toInt(),
      autoThreshold:
          ((json['autoRule'] as Map?)?['threshold'] as num?)?.toInt(),
    );
  }
}

class PositionRow {
  final int marketId;
  final String question;
  final int yesTotal;
  final int noTotal;
  final int total;
  final String status;
  final String? outcome;
  final double? pnl;

  const PositionRow({
    required this.marketId,
    required this.question,
    required this.yesTotal,
    required this.noTotal,
    required this.total,
    required this.status,
    required this.outcome,
    required this.pnl,
  });

  factory PositionRow.fromJson(Map<String, dynamic> json) {
    final sideTotals = (json['side_totals'] is Map)
        ? Map<String, dynamic>.from(json['side_totals'] as Map)
        : <String, dynamic>{};
    final yes = (sideTotals['yes'] as num?)?.toInt() ?? 0;
    final no = (sideTotals['no'] as num?)?.toInt() ?? 0;
    return PositionRow(
      marketId: (json['market_id'] as num?)?.toInt() ?? 0,
      question: json['question']?.toString() ?? '',
      yesTotal: yes,
      noTotal: no,
      total: yes + no,
      status: json['status']?.toString() ?? 'live',
      outcome: json['resolved_outcome']?.toString(),
      pnl: (json['pnl'] as num?)?.toDouble(),
    );
  }
}

class TradeRow {
  final String? rawId;
  final int? marketId;
  final String? kind;
  final String? outcome;
  final String side;
  final int amount;
  final DateTime ts;
  final String status;

  const TradeRow({
    required this.rawId,
    required this.marketId,
    required this.kind,
    required this.outcome,
    required this.side,
    required this.amount,
    required this.ts,
    required this.status,
  });

  String get id {
    if (rawId != null && rawId!.isNotEmpty) return rawId!;
    final normalizedSide = side.isNotEmpty ? side : (outcome ?? 'unknown');
    return '${marketId ?? 0}|${ts.toUtc().toIso8601String()}|${kind ?? 'trade'}|$normalizedSide|$amount';
  }

  factory TradeRow.fromJson(Map<String, dynamic> json) {
    return TradeRow(
      rawId: (json['id'] ?? json['trade_id'])?.toString(),
      marketId: (json['market_id'] as num?)?.toInt(),
      kind: json['kind']?.toString() ?? json['type']?.toString(),
      outcome: json['outcome']?.toString(),
      side: json['side']?.toString() ?? 'yes',
      amount: (json['amount_cents'] as num?)?.toInt() ?? 0,
      ts: parseApiDate(json['created_at']) ?? DateTime.now(),
      status: json['status']?.toString() ?? 'filled',
    );
  }
}

class MarketDetailResponse {
  final MarketDetail market;
  final List<TradeRow> myHistory;
  final String? nextCursor;

  const MarketDetailResponse(
      {required this.market,
      required this.myHistory,
      required this.nextCursor});

  factory MarketDetailResponse.fromJson(Map<String, dynamic> json) {
    final marketJson = (json['market'] is Map)
        ? Map<String, dynamic>.from(json['market'] as Map)
        : <String, dynamic>{};
    final history = ((json['my_history'] as List?) ?? const [])
        .map((e) => TradeRow.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return MarketDetailResponse(
      market: MarketDetail.fromJson(marketJson),
      myHistory: history,
      nextCursor: json['next_cursor']?.toString(),
    );
  }
}
