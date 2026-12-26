/// Dates courtes en français : « ven. 24 déc. à 21:30 ».
const _days = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
const _months = [
  'janv.',
  'févr.',
  'mars',
  'avr.',
  'mai',
  'juin',
  'juil.',
  'août',
  'sept.',
  'oct.',
  'nov.',
  'déc.',
];

String _two(int value) => value.toString().padLeft(2, '0');

String timeLabel(DateTime date) => '${_two(date.hour)}:${_two(date.minute)}';

String dayTimeLabel(DateTime date) =>
    '${_days[date.weekday - 1]} ${date.day} ${_months[date.month - 1]}'
    ' à ${timeLabel(date)}';
