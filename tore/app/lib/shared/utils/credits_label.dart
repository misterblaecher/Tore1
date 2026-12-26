/// « 1 crédit », « 12 crédits ».
String creditsLabel(int amount) =>
    amount.abs() <= 1 ? '$amount crédit' : '$amount crédits';

/// Prix en centimes à la belge : 250 → « 2,50 € ».
String euroLabel(num cents) =>
    '${(cents / 100).toStringAsFixed(2).replaceAll('.', ',')} €';

/// « 12,50 » → 1250 ; null si ce n'est pas un montant positif.
int? parseEuroCents(String raw) {
  final text = raw.trim().replaceAll(' ', '').replaceAll(',', '.');
  if (!RegExp(r'^\d{1,7}(\.\d{1,2})?$').hasMatch(text)) return null;
  final cents = (double.parse(text) * 100).round();
  return cents > 0 ? cents : null;
}
