import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/network_state_provider.dart';
import '../../broadcast/broadcast_screen.dart';
import '../../community/community_models.dart' show orgaRoleLabel;
import '../../entry/presentation/entry_mode_screen.dart';
import '../../reports/presentation/report_providers.dart';
import '../../reports/presentation/report_screen.dart';
import '../domain/operational_models.dart';
import 'operational_providers.dart';
import '../../../shared/utils/credits_label.dart';
import '../../../shared/utils/date_labels.dart';

class EventOperationalHubScreen extends ConsumerWidget {
  const EventOperationalHubScreen({super.key, required this.capability});

  final ScopedCapability capability;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eventId = capability.eventId!;
    final hub = ref.watch(eventOperationalHubProvider(eventId));
    final network = ref.watch(networkStatusProvider);
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(operationalCapabilitiesProvider);
        final _ =
            await ref.refresh(eventOperationalHubProvider(eventId).future);
        if (capability.allows('event.manage_staff')) {
          ref.invalidate(eventOperationalStaffProvider(eventId));
        }
        if (OperationalGuard.canViewReport(capability, eventId)) {
          ref.invalidate(eventReportProvider(eventId));
        }
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(capability.displayName,
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(orgaRoleLabel(capability.role)),
          const SizedBox(height: 12),
          if (network != NetworkState.online) ...[
            const Chip(label: Text('Connexion instable')),
            const SizedBox(height: 12),
          ],
          hub.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => _ErrorCard(onRetry: () {
              ref.invalidate(eventOperationalHubProvider(eventId));
              ref.invalidate(operationalCapabilitiesProvider);
            }),
            data: (result) {
              final event = result.data['event'] is Map
                  ? (result.data['event'] as Map).cast<String, dynamic>()
                  : const <String, dynamic>{};
              final currentState =
                  (event['state'] ?? 'LIVE').toString().toUpperCase();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('État : ${_eventRuntimeStateLabel(currentState)}'),
                          Text('Entrées : ${result.data['entry_count'] ?? '—'}'),
                          Text(result.isFromCache
                              ? 'Dernières données : ${result.cachedAt == null ? '—' : dayTimeLabel(result.cachedAt!.toLocal())}'
                              : 'À jour à ${timeLabel((result.cachedAt ?? DateTime.now()).toLocal())}'),
                        ],
                      ),
                    ),
                  ),
                  if (OperationalGuard.canPerform(
                    capability: capability,
                    action: 'event.manage_state',
                    mode: OperationalMode.orga,
                    scopeId: eventId,
                  )) ...[
                    const SizedBox(height: 8),
                    _EventRuntimeStateControl(
                      eventId: eventId,
                      currentState: currentState,
                      network: network,
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          if (OperationalGuard.canPerform(
              capability: capability,
              action: 'event.manage_entry',
              mode: OperationalMode.orga,
              scopeId: eventId))
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => EntryModeScreen(eventId: eventId))),
              icon: const Icon(Icons.qr_code_scanner),
              label: Text(network == NetworkState.online
                  ? 'Contrôle des entrées'
                  : 'Contrôle des entrées · hors ligne'),
            ),
          if (OperationalGuard.canViewReport(capability, eventId)) ...[
            const SizedBox(height: 24),
            _ReportSection(capability: capability),
          ],
          if (OperationalGuard.canPerform(
              capability: capability,
              action: 'event.broadcast',
              mode: OperationalMode.orga,
              scopeId: eventId)) ...[
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: network == NetworkState.online
                  ? () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) =>
                          BroadcastScreen(eventId: eventId, canCompose: true)))
                  : null,
              icon: const Icon(Icons.campaign_outlined),
              label: Text(network == NetworkState.online
                  ? 'Envoyer une annonce'
                  : 'Annonces bloquées hors ligne'),
            ),
          ],
          if (capability.allows('event.manage_staff')) ...[
            const SizedBox(height: 24),
            _StaffSection(eventId: eventId),
          ],
        ],
      ),
    );
  }
}

const _eventRuntimeStateLabels = <String, String>{
  'LIVE': 'En cours',
  'PAUSE': 'En pause',
  'MENU_ONLY': 'Menu uniquement',
  'DEGRADED': 'Mode dégradé',
  'FROZEN': 'Gelé',
  'CLOSED': 'Terminé',
};

String _staffStatusLabel(Object? raw) => switch ('$raw') {
      'ACTIVE' => 'Actif',
      'PENDING' => 'En attente',
      'ACCEPTED' => 'Acceptée',
      'DECLINED' => 'Refusée',
      'REVOKED' => 'Retiré',
      'EXPIRED' => 'Expiré',
      final other => other,
    };

String _eventRuntimeStateLabel(String state) =>
    _eventRuntimeStateLabels[state.toUpperCase()] ?? state;

class _EventStateRequest {
  const _EventStateRequest({required this.state, required this.reason});

  final String state;
  final String reason;
}

class _EventRuntimeStateControl extends ConsumerStatefulWidget {
  const _EventRuntimeStateControl({
    required this.eventId,
    required this.currentState,
    required this.network,
  });

  final int eventId;
  final String currentState;
  final NetworkState network;

  @override
  ConsumerState<_EventRuntimeStateControl> createState() =>
      _EventRuntimeStateControlState();
}

class _EventRuntimeStateControlState
    extends ConsumerState<_EventRuntimeStateControl> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonalIcon(
      onPressed: widget.network == NetworkState.online && !_busy
          ? _changeState
          : null,
      icon: _busy
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.tune),
      label: const Text("Changer l'état"),
    );
  }

  Future<void> _changeState() async {
    if (_busy || widget.network != NetworkState.online) return;
    var selected = _eventRuntimeStateLabels.containsKey(widget.currentState)
        ? widget.currentState
        : 'LIVE';
    var reason = '';
    final request = await showDialog<_EventStateRequest>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text("Changer l'état de la soirée"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selected,
                decoration: const InputDecoration(labelText: 'Nouvel état'),
                items: _eventRuntimeStateLabels.entries
                    .map(
                      (entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (value) => setDialogState(() {
                  selected = value ?? selected;
                }),
              ),
              const SizedBox(height: 12),
              TextField(
                decoration:
                    const InputDecoration(labelText: 'Motif obligatoire'),
                maxLength: 180,
                onChanged: (value) => setDialogState(() {
                  reason = value;
                }),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: reason.trim().length >= 3
                  ? () => Navigator.pop(
                        dialogContext,
                        _EventStateRequest(
                          state: selected,
                          reason: reason.trim(),
                        ),
                      )
                  : null,
              child: const Text('Continuer'),
            ),
          ],
        ),
      ),
    );
    if (request == null || !mounted) return;

    if (request.state == 'FROZEN' || request.state == 'CLOSED') {
      final confirmed = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text("Confirmer le changement d'état"),
              content: Text(
                'Passer la soirée à « ${_eventRuntimeStateLabel(request.state)} » ?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Retour'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Confirmer'),
                ),
              ],
            ),
          ) ??
          false;
      if (!confirmed || !mounted) return;
    }

    setState(() => _busy = true);
    Map<String, dynamic> response;
    try {
      response = await ref.read(eventRuntimeStateUpdateProvider)(
        eventId: widget.eventId,
        state: request.state,
        reason: request.reason,
        idempotencyKey:
            'mobile-event-state-${widget.eventId}-${DateTime.now().microsecondsSinceEpoch}',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Changement d'état refusé par le serveur"),
          ),
        );
        setState(() => _busy = false);
      }
      return;
    }

    try {
      ref.invalidate(eventOperationalHubProvider(widget.eventId));
      await ref.read(eventOperationalHubProvider(widget.eventId).future);
    } catch (_) {
      // The command already succeeded; keep the visible state server-driven.
    }
    try {
      ref.invalidate(operationalCapabilitiesProvider);
      await ref.read(operationalCapabilitiesProvider.future);
    } catch (_) {
      // Capabilities are refreshed independently from the hub.
    }

    if (!mounted) return;
    setState(() => _busy = false);
    final serverState = response['state']?.toString();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          serverState == null || serverState.isEmpty
              ? 'État serveur rechargé'
              : 'État serveur : ${_eventRuntimeStateLabel(serverState)}',
        ),
      ),
    );
  }
}

class _ReportSection extends ConsumerWidget {
  const _ReportSection({required this.capability});

  final ScopedCapability capability;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eventId = capability.eventId!;
    final report = ref.watch(eventReportProvider(eventId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Bilan soirée', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        report.when(
          loading: () => const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
          error: (_, __) => Card(
            child: ListTile(
              leading: const Icon(Icons.error_outline),
              title: const Text('Bilan indisponible'),
              trailing: IconButton(
                tooltip: 'Réessayer le bilan',
                onPressed: () => ref.invalidate(eventReportProvider(eventId)),
                icon: const Icon(Icons.refresh),
              ),
            ),
          ),
          data: (result) {
            final report = result.report;
            return Card(
              child: Column(
                children: [
                  if (result.fromCache)
                    const ListTile(
                      leading: Icon(Icons.cloud_off_outlined),
                      title: Text('Bilan en cache · lecture seule'),
                    ),
                  ListTile(
                    title: const Text('Recettes estimées'),
                    trailing: Text(euroLabel(report.sales.grossRevenueCents)),
                  ),
                  ListTile(
                    title: const Text('Coûts'),
                    trailing: Text(euroLabel(report.costs.totalCostCents)),
                  ),
                  ListTile(
                    title: const Text('Résultat estimé'),
                    trailing: Text(euroLabel(report.profit.grossProfitCents)),
                  ),
                  ListTile(
                    title: const Text('Ouvrir le bilan soirée'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => ReportScreen(capability: capability),
                    )),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _StaffSection extends ConsumerWidget {
  const _StaffSection({required this.eventId});

  final int eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staff = ref.watch(eventOperationalStaffProvider(eventId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child:
                  Text('Équipe', style: Theme.of(context).textTheme.titleLarge),
            ),
            FilledButton.tonalIcon(
              onPressed: () => _createInvite(context, ref),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Inviter'),
            ),
          ],
        ),
        staff.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, __) => _ErrorCard(
              onRetry: () =>
                  ref.invalidate(eventOperationalStaffProvider(eventId))),
          data: (result) {
            final items = (result.data['items'] as List? ?? const [])
                .whereType<Map>()
                .map((item) => item.cast<String, dynamic>());
            final invitations =
                (result.data['invitations'] as List? ?? const [])
                    .whereType<Map>()
                    .map((item) => item.cast<String, dynamic>());
            return Column(
              children: [
                if (result.isFromCache)
                  const ListTile(
                      leading: Icon(Icons.cloud_off_outlined),
                      title:
                          Text('Liste locale — actions à confirmer en ligne')),
                for (final item in items)
                  ListTile(
                    leading: const Icon(Icons.badge_outlined),
                    title: Text(
                        (item['display_name'] ?? item['user_id']).toString()),
                    subtitle: Text(
                        '${orgaRoleLabel(item['role'])} · ${_staffStatusLabel(item['status'])}'),
                    trailing: item['status'] == 'ACTIVE'
                        ? IconButton(
                            tooltip: 'Révoquer',
                            onPressed: () => _revoke(
                                context, ref, item['user_id'].toString()),
                            icon: const Icon(Icons.person_remove_outlined),
                          )
                        : null,
                  ),
                if (invitations.isNotEmpty)
                  const ListTile(
                      title: Text('Invitations'),
                      leading: Icon(Icons.mail_outline)),
                for (final invitation in invitations)
                  ListTile(
                    leading: const Icon(Icons.schedule_send_outlined),
                    title: Text((invitation['target_user_id'] ?? 'Compte cible')
                        .toString()),
                    subtitle:
                        Text(
                            '${orgaRoleLabel(invitation['role'])} · ${_staffStatusLabel(invitation['status'])}'),
                    trailing: invitation['status'] == 'PENDING'
                        ? IconButton(
                            tooltip: 'Révoquer l’invitation',
                            onPressed: () => _revokeInvitation(context, ref,
                                (invitation['id'] as num).toInt()),
                            icon:
                                const Icon(Icons.cancel_schedule_send_outlined),
                          )
                        : null,
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _createInvite(BuildContext context, WidgetRef ref) async {
    final user = TextEditingController();
    String role = 'ENTRY';
    final submitted = await showDialog<bool>(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, setState) => AlertDialog(
              title: const Text('Inviter un membre'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: user,
                    decoration: const InputDecoration(
                        labelText: 'Identifiant utilisateur'),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: role,
                    items: const ['ENTRY', 'HELPER', 'MANAGER', 'BAR']
                        .map((value) =>
                            DropdownMenuItem(
                                value: value,
                                child: Text(orgaRoleLabel(value))))
                        .toList(),
                    onChanged: (value) => setState(() => role = value ?? role),
                    decoration: const InputDecoration(labelText: 'Rôle'),
                  ),
                ],
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Annuler')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Créer')),
              ],
            ),
          ),
        ) ??
        false;
    if (!submitted || user.text.trim().isEmpty) {
      user.dispose();
      return;
    }
    try {
      final response =
          await ref.read(operationalRepositoryProvider).createInvitation(
                eventId: eventId,
                targetUserId: user.text,
                role: role,
                expiresInHours: 12,
                idempotencyKey:
                    'mobile-invite-${DateTime.now().microsecondsSinceEpoch}',
              );
      final link = response['deep_link']?.toString() ?? '';
      if (link.isNotEmpty) await Clipboard.setData(ClipboardData(text: link));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(link.isEmpty
                ? 'Invitation créée'
                : 'Lien à usage unique copié')));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Invitation refusée par le serveur')));
      }
    } finally {
      user.dispose();
    }
  }

  Future<void> _revoke(
      BuildContext context, WidgetRef ref, String targetUserId) async {
    try {
      await ref
          .read(operationalRepositoryProvider)
          .revokeStaff(eventId, targetUserId, 'Retiré depuis l’application');
      ref.invalidate(eventOperationalStaffProvider(eventId));
      ref.invalidate(operationalCapabilitiesProvider);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Révocation impossible')));
      }
    }
  }

  Future<void> _revokeInvitation(
      BuildContext context, WidgetRef ref, int invitationId) async {
    try {
      await ref.read(operationalRepositoryProvider).revokeInvitation(
          eventId, invitationId, 'Invitation retirée depuis l’application');
      ref.invalidate(eventOperationalStaffProvider(eventId));
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Révocation impossible')));
      }
    }
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: const Icon(Icons.error_outline),
          title: const Text('Données opérationnelles indisponibles'),
          trailing:
              IconButton(onPressed: onRetry, icon: const Icon(Icons.refresh)),
        ),
      );
}
