import '../../discovery/domain/discovery_models.dart';
import '../../profile/domain/profile_models.dart';

/// Règles d'ordre de l'accueil, isolées de l'UI pour être testables.

String _norm(String? value) => (value ?? '').trim().toLowerCase();

/// Vrai si [event] est organisé par [structure], ou a lieu dans son bar.
///
/// L'identifiant d'hôte prime. Le nom ne sert de repli que si le backend ne
/// renvoie pas d'identifiant, et pour relier un bar à sa page.
bool isHostedBy(DiscoveryEvent event, ProfileStructure structure) {
  final name = _norm(structure.name);
  if (_norm(event.hostType) == 'orga') {
    if (event.hostId != null && structure.id > 0) {
      if (event.hostId == structure.id) return true;
    } else if (name.isNotEmpty && _norm(event.hostName) == name) {
      return true;
    }
  }
  return name.isNotEmpty && _norm(event.barName) == name;
}

/// Pages réellement suivies : demandes en attente et départs exclus.
List<ProfileStructure> activeStructures(Iterable<Affiliation> affiliations) => [
      for (final item in affiliations)
        if (item.status.toUpperCase() == 'ACTIVE') item.structure,
    ];

bool isOver(DiscoveryEvent event, DateTime now) =>
    !event.isLive && event.endsAt.isBefore(now);

/// Soirée en cours, ou qui commence avant 6 h demain matin.
bool isTonight(DiscoveryEvent event, DateTime now) {
  if (isOver(event, now)) return false;
  final cutoff = DateTime(now.year, now.month, now.day + 1, 6);
  return event.isLive || event.startsAt.isBefore(cutoff);
}

/// Ordre « Autour de moi » : pages suivies d'abord, puis soirées en cours,
/// puis heure de début, puis distance.
List<DiscoveryEvent> sortAroundMe(
  Iterable<DiscoveryEvent> events, {
  required List<ProfileStructure> followed,
  required DateTime now,
}) {
  final items = events.where((event) => !isOver(event, now)).toList();
  final followedIds = <int>{
    for (final event in items)
      if (followed.any((structure) => isHostedBy(event, structure))) event.id,
  };
  items.sort((a, b) {
    final aFollowed = followedIds.contains(a.id);
    if (aFollowed != followedIds.contains(b.id)) return aFollowed ? -1 : 1;
    if (a.isLive != b.isLive) return a.isLive ? -1 : 1;
    final byStart = a.startsAt.compareTo(b.startsAt);
    if (byStart != 0) return byStart;
    return (a.distanceKm ?? double.infinity)
        .compareTo(b.distanceKm ?? double.infinity);
  });
  return items;
}
