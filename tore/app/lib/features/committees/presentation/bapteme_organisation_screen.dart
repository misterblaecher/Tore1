import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/error_mapper.dart';
import '../../../product_api.dart';
import '../../../shared/utils/date_labels.dart';
import '../../../theme/da.dart';
import '../../../ui/da/da_widgets.dart';

typedef BaptemeRef = ({int committeeId, int campaignId});

final baptemeProvider = FutureProvider.autoDispose.family<Json, BaptemeRef>(
    (ref, key) => ref
        .watch(productApiProvider)
        .bapteme(key.committeeId, key.campaignId));

const _statuses = {
  'PRESENT': ('Présent', DaColors.success),
  'EXCUSED': ('Excusé', DaColors.gold),
  'ABSENT': ('Absent', DaColors.redBright),
};

/// Présences, encadrants et checklist d'une campagne (responsables seulement).
class BaptemeOrganisationScreen extends ConsumerStatefulWidget {
  const BaptemeOrganisationScreen({
    super.key,
    required this.committeeId,
    required this.campaignId,
  });

  final int committeeId;
  final int campaignId;

  @override
  ConsumerState<BaptemeOrganisationScreen> createState() =>
      _BaptemeOrganisationScreenState();
}

class _BaptemeOrganisationScreenState
    extends ConsumerState<BaptemeOrganisationScreen> {
  bool _busy = false;

  BaptemeRef get _key =>
      (committeeId: widget.committeeId, campaignId: widget.campaignId);

  Future<void> _run(Future<void> Function(ProductApi api) action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action(ref.read(productApiProvider));
      ref.invalidate(baptemeProvider(_key));
    } catch (error) {
      if (messenger.mounted) {
        messenger
            .showSnackBar(SnackBar(content: Text(ErrorMapper.message(error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _ask(String title, String label) async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(controller.text.trim()),
              child: const Text('Ajouter')),
        ],
      ),
    );
    return value == null || value.length < 2 ? null : value;
  }

  Future<void> _addSlot() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 730)),
      helpText: 'Jour du créneau',
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 18, minute: 0),
      helpText: 'Heure de début',
    );
    if (time == null || !mounted) return;
    final place = await _ask('Nouveau créneau', 'Lieu');
    if (place == null) return;
    await _run((api) => api.addSlot(
          widget.committeeId,
          widget.campaignId,
          start: DateTime(day.year, day.month, day.day, time.hour, time.minute),
          place: place,
        ));
  }

  Future<void> _archive() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Archiver la campagne ?'),
        content: const Text(
            'Les noms des participants et des encadrants, et les notes '
            'd’incident, sont effacés définitivement. Les dates et les '
            'présences restent. Exporte d’abord ce que tu dois garder.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Retour')),
          FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Effacer et archiver')),
        ],
      ),
    );
    if (confirmed != true) return;
    await _run(
        (api) => api.archiveCampaign(widget.committeeId, widget.campaignId));
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(baptemeProvider(_key));
    return Scaffold(
      appBar: AppBar(title: const Text('Organisation')),
      body: data.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DaEmptyState(
              icon: Icons.lock_outline,
              title: 'Organisation indisponible.',
              message: ErrorMapper.message(error),
            ),
          ],
        ),
        data: _content,
      ),
    );
  }

  Widget _content(Json data) {
    final campaign = data['campaign'] as Map;
    final active = campaign['isActive'] == true;
    final participants = jsonList(data['participants']);
    final slots = jsonList(data['slots']);
    final supervisors = jsonList(data['supervisors']);
    final checklist = jsonList(data['checklist']);
    final done = checklist.where((item) => item['done'] == true).length;
    final enabled = active && !_busy;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Text(campaign['name'].toString(), style: DaText.section),
        if (!active) ...[
          const SizedBox(height: 8),
          const DaTag(label: 'Archivée · lecture seule'),
        ],
        const SizedBox(height: 20),
        DaSectionHeader('CHECKLIST · $done/${checklist.length}'),
        DaCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Material(
            color: Colors.transparent,
            child: Column(
              children: [
                for (final item in checklist)
                  CheckboxListTile(
                    value: item['done'] == true,
                    title: Text(item['label'].toString()),
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: enabled
                        ? (value) => _run((api) => api.setChecklistItem(
                            widget.committeeId,
                            widget.campaignId,
                            (item['id'] as num).toInt(),
                            value == true))
                        : null,
                  ),
                if (active)
                  ListTile(
                    leading: const Icon(Icons.add, color: DaColors.gold),
                    title: const Text('Ajouter une tâche'),
                    onTap: enabled
                        ? () async {
                            final label = await _ask('Nouvelle tâche', 'Tâche');
                            if (label == null) return;
                            await _run((api) => api.addChecklistItem(
                                widget.committeeId, widget.campaignId, label));
                          }
                        : null,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        const DaSectionHeader('ENCADRANTS'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final row in supervisors)
              InputChip(
                label: Text('${row['name']} · ${row['role']}'),
                onDeleted: enabled
                    ? () => _run((api) => api.removeSupervisor(
                        widget.committeeId,
                        widget.campaignId,
                        (row['id'] as num).toInt()))
                    : null,
              ),
            if (active)
              ActionChip(
                avatar: const Icon(Icons.add, size: 18),
                label: const Text('Ajouter'),
                onPressed: enabled
                    ? () async {
                        final name = await _ask('Nouvel encadrant', 'Nom');
                        if (name == null) return;
                        await _run((api) => api.addSupervisor(
                            widget.committeeId, widget.campaignId, name, ''));
                      }
                    : null,
              ),
          ],
        ),
        const SizedBox(height: 24),
        const DaSectionHeader('PRÉSENCES'),
        if (active) ...[
          DaButton.outlineGold(
            label: 'Ajouter un créneau',
            icon: Icons.event_outlined,
            onPressed: enabled ? _addSlot : null,
          ),
          const SizedBox(height: 10),
        ],
        if (slots.isEmpty || participants.isEmpty)
          const DaCard(
            child: Text('Il faut au moins un créneau et un participant pour '
                'prendre les présences.'),
          )
        else
          for (final slot in slots)
            _SlotCard(
              slot: slot,
              participants: participants,
              onMark: enabled
                  ? (inviteId, status) => _run((api) => api.markAttendance(
                      widget.committeeId, widget.campaignId,
                      slotId: (slot['id'] as num).toInt(),
                      inviteId: inviteId,
                      status: status))
                  : null,
            ),
        if (active) ...[
          const SizedBox(height: 24),
          DaButton.ghost(
            label: 'Archiver la campagne',
            icon: Icons.archive_outlined,
            onPressed: enabled ? _archive : null,
          ),
        ],
      ],
    );
  }
}

class _SlotCard extends StatelessWidget {
  const _SlotCard({
    required this.slot,
    required this.participants,
    required this.onMark,
  });

  final Json slot;
  final List<Json> participants;
  final void Function(int inviteId, String status)? onMark;

  @override
  Widget build(BuildContext context) {
    final attendance = (slot['attendance'] as Map?) ?? const {};
    final assigned = ((slot['assignedInviteIds'] as List?) ?? const []).toSet();
    // Sans affectation, le créneau concerne tout le monde.
    final expected = assigned.isEmpty
        ? participants
        : participants.where((row) => assigned.contains(row['id'])).toList();
    final present =
        attendance.values.where((status) => status == 'PRESENT').length;
    // Heure saisie par le comité : affichée telle quelle.
    final start = DateTime.tryParse('${slot['startsAt']}');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DaCard(
        padding: EdgeInsets.zero,
        child: Material(
          color: Colors.transparent,
          child: ExpansionTile(
            title: Text(
                start == null ? '${slot['location']}' : dayTimeLabel(start)),
            subtitle: Text(
                '${slot['location']} · $present/${expected.length} présents'),
            children: [
              for (final row in expected)
                ListTile(
                  title: Text(row['name'].toString()),
                  trailing: Wrap(
                    spacing: 2,
                    children: [
                      for (final entry in _statuses.entries)
                        IconButton(
                          tooltip: entry.value.$1,
                          onPressed: onMark == null
                              ? null
                              : () => onMark!(
                                  (row['id'] as num).toInt(), entry.key),
                          icon: Icon(
                            switch (entry.key) {
                              'PRESENT' => Icons.check_circle_outline,
                              'EXCUSED' => Icons.event_busy_outlined,
                              _ => Icons.highlight_off,
                            },
                            color: attendance['${row['id']}'] == entry.key
                                ? entry.value.$2
                                : DaColors.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
