import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/auth/providers.dart';
import '../../../core/network/error_mapper.dart';
import '../../../product_api.dart';
import '../../../theme/da.dart';
import '../../../ui/da/da_widgets.dart';

/// État « ça m'intéresse » d'une soirée (null sans session).
final eventInterestProvider =
    FutureProvider.autoDispose.family<Json?, int>((ref, eventId) async {
  final session = ref.watch(authSessionProvider);
  if (!session.isAuthed && !session.isGuest) return null;
  return ref.watch(productApiProvider).interest(eventId);
});

final savedEventsProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  final session = ref.watch(authSessionProvider);
  if (!session.isAuthed && !session.isGuest) return const [];
  return ref.watch(productApiProvider).myInterests();
});

/// Propose un rappel puis ouvre l'agenda du téléphone.
Future<void> addToCalendar(
    BuildContext context, WidgetRef ref, int eventId) async {
  final messenger = ScaffoldMessenger.of(context);
  final minutes = await showModalBottomSheet<int>(
    context: context,
    backgroundColor: DaColors.bgRaised,
    builder: (context) => SafeArea(
      child: Material(
        color: Colors.transparent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 16),
            const Text('Me rappeler', style: DaText.section),
            for (final (minutes, label) in const [
              (0, 'Sans rappel'),
              (60, '1 heure avant'),
              (180, '3 heures avant'),
              (1440, 'La veille'),
            ])
              ListTile(
                leading: Icon(minutes == 0
                    ? Icons.event_outlined
                    : Icons.notifications_outlined),
                title: Text(label),
                onTap: () => Navigator.of(context).pop(minutes),
              ),
          ],
        ),
      ),
    ),
  );
  if (minutes == null) return;
  final url = ref.read(productApiProvider).calendarFileUrl(eventId,
      reminderMinutes: minutes == 0 ? null : minutes);
  final opened =
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!opened && messenger.mounted) {
    messenger.showSnackBar(
        const SnackBar(content: Text('Impossible d’ouvrir ton agenda.')));
  }
}

class EventInterestCard extends ConsumerStatefulWidget {
  const EventInterestCard({super.key, required this.eventId});

  final int eventId;

  @override
  ConsumerState<EventInterestCard> createState() => _EventInterestCardState();
}

class _EventInterestCardState extends ConsumerState<EventInterestCard> {
  bool _busy = false;

  Future<void> _toggle(bool interested) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(productApiProvider)
          .setInterest(widget.eventId, interested);
      ref.invalidate(eventInterestProvider(widget.eventId));
      ref.invalidate(savedEventsProvider);
    } catch (error) {
      if (messenger.mounted) {
        messenger
            .showSnackBar(SnackBar(content: Text(ErrorMapper.message(error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state =
        ref.watch(eventInterestProvider(widget.eventId)).valueOrNull;
    final interested = state?['interested'] == true;
    final count = (state?['count'] as num?)?.toInt() ?? 0;
    return DaCard(
      highlight: interested,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state != null) ...[
            DaButton.outlineGold(
              label: interested ? 'Sauvegardée' : 'Ça m’intéresse',
              icon: interested ? Icons.bookmark : Icons.bookmark_border,
              onPressed: _busy ? null : () => _toggle(!interested),
            ),
            const SizedBox(height: 8),
            if (count > 0)
              Text(
                count == 1
                    ? '1 personne intéressée'
                    : '$count personnes intéressées',
                textAlign: TextAlign.center,
                style: DaText.small,
              ),
            const SizedBox(height: 8),
          ],
          DaButton.ghost(
            label: 'Ajouter à mon agenda',
            icon: Icons.event_available_outlined,
            onPressed: () => addToCalendar(context, ref, widget.eventId),
          ),
        ],
      ),
    );
  }
}
