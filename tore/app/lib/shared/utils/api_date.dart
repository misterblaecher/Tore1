final _hasOffset = RegExp(r'(z|[+-]\d{2}:?\d{2})$', caseSensitive: false);

/// Lit une date de l'API et la rend dans l'heure locale du téléphone.
///
/// Le backend stocke tout en UTC mais renvoie souvent la date sans suffixe
/// (« 2026-12-23T21:00:00 »). Dart la prendrait pour une heure locale : une
/// soirée de 22 h s'afficherait à 21 h en Belgique.
DateTime? parseApiDate(Object? raw) {
  final text = (raw ?? '').toString().trim();
  if (text.isEmpty) return null;
  final hasTime = text.contains('T') || text.contains(' ');
  final normalized = hasTime && !_hasOffset.hasMatch(text) ? '${text}Z' : text;
  return DateTime.tryParse(normalized)?.toLocal();
}
