/// Type de soirée en clair : « STUDENT_PARTY » → « Soirée étudiante ».
String? eventTypeLabel(String? raw) {
  final value = (raw ?? '').trim();
  if (value.isEmpty) return null;
  return switch (value.toUpperCase()) {
    'STUDENT_PARTY' => 'Soirée étudiante',
    'CLUB_NIGHT' => 'Club',
    'DJ_SET' => 'DJ set',
    'AFTERWORK' => 'Afterwork',
    'TD' => 'TD',
    _ => value[0].toUpperCase() +
        value.substring(1).toLowerCase().replaceAll('_', ' '),
  };
}
