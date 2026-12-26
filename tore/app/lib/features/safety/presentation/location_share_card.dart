import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/error_mapper.dart';
import '../../../product_api.dart';
import '../../../shared/utils/api_date.dart';
import '../../../shared/utils/date_labels.dart';
import '../../../theme/da.dart';
import '../../../ui/da/da_widgets.dart';
import '../../discovery/data/nearby_location_service.dart';

final safetyLocationsProvider = FutureProvider.autoDispose.family<Json, int>(
    (ref, eventId) => ref.watch(productApiProvider).locations(eventId));

Uri walkingDirections(double lat, double lng) => Uri.https(
      'www.google.com',
      '/maps/dir/',
      {'api': '1', 'destination': '$lat,$lng', 'travelmode': 'walking'},
    );

/// Partage ponctuel de sa position avec le binôme choisi.
class LocationShareCard extends ConsumerStatefulWidget {
  const LocationShareCard({super.key, required this.eventId});

  final int eventId;

  @override
  ConsumerState<LocationShareCard> createState() => _LocationShareCardState();
}

class _LocationShareCardState extends ConsumerState<LocationShareCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      ref.invalidate(safetyLocationsProvider(widget.eventId));
    } catch (error) {
      if (messenger.mounted) {
        messenger
            .showSnackBar(SnackBar(content: Text(ErrorMapper.message(error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share(int minutes) => _run(() async {
        final messenger = ScaffoldMessenger.of(context);
        final here = await NearbyLocationService().locate();
        if (here == null) {
          messenger.showSnackBar(const SnackBar(
              content: Text('Autorise la localisation pour la partager.')));
          return;
        }
        await ref.read(productApiProvider).shareLocation(widget.eventId,
            lat: here.lat, lng: here.lng, minutes: minutes);
      });

  @override
  Widget build(BuildContext context) {
    final data =
        ref.watch(safetyLocationsProvider(widget.eventId)).valueOrNull;
    final mine = data?['mine'] is Map ? data!['mine'] as Map : null;
    final until = parseApiDate(mine?['expiresAt']);
    return DaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Ma position', style: DaText.cardTitle),
          const SizedBox(height: 4),
          Text(
            mine == null
                ? 'Envoie ta position actuelle à ton binôme. Lui seul la voit, '
                    'et elle s’efface toute seule.'
                : 'Envoyée à ton binôme'
                    '${until == null ? '' : ', visible jusqu’à ${timeLabel(until)}'}.',
            style: DaText.meta,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (minutes, label) in const [
                (30, '30 min'),
                (60, '1 h'),
                (180, '3 h'),
              ])
                DaFilterPill(
                  label: mine == null ? label : 'Actualiser · $label',
                  selected: false,
                  onTap: _busy ? null : () => _share(minutes),
                ),
            ],
          ),
          if (mine != null) ...[
            const SizedBox(height: 10),
            DaButton.ghost(
              label: 'Arrêter le partage',
              icon: Icons.location_off_outlined,
              onPressed: _busy
                  ? null
                  : () => _run(() => ref
                      .read(productApiProvider)
                      .stopLocation(widget.eventId)),
            ),
          ],
          for (final shared in jsonList(data?['sharedWithMe'])) ...[
            const Divider(height: 28),
            Text('${shared['name']} partage sa position',
                style: DaText.body.copyWith(fontWeight: FontWeight.w700)),
            Text(
              'Reçue à ${timeLabel(parseApiDate(shared['updatedAt']) ?? DateTime.now())}',
              style: DaText.small,
            ),
            const SizedBox(height: 8),
            DaButton.outlineGold(
              label: 'Y aller à pied',
              icon: Icons.directions_walk,
              onPressed: () => launchUrl(
                walkingDirections((shared['lat'] as num).toDouble(),
                    (shared['lng'] as num).toDouble()),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
