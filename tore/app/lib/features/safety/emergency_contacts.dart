import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../theme/da.dart';
import '../../ui/da/da_widgets.dart';

class EmergencyContact {
  const EmergencyContact(this.name, this.phone);

  final String name;
  final String phone;
}

/// Contacts d'urgence gardés sur le téléphone : ils ne partent jamais sur
/// les serveurs TORÈ.
class EmergencyContactsController
    extends StateNotifier<List<EmergencyContact>> {
  EmergencyContactsController() : super(const []) {
    _load();
  }

  static const _storageKey = 'safety.emergency_contacts';
  static const maxContacts = 5;
  bool _changed = false;

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || !mounted || _changed) return;
      state = [
        for (final row in (jsonDecode(raw) as List).whereType<Map>())
          EmergencyContact(row['name'].toString(), row['phone'].toString()),
      ];
    } catch (_) {
      // Stockage illisible : la personne pourra ressaisir ses contacts.
    }
  }

  Future<void> _save(List<EmergencyContact> next) async {
    _changed = true;
    state = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _storageKey,
        jsonEncode([
          for (final contact in next)
            {'name': contact.name, 'phone': contact.phone},
        ]));
  }

  Future<void> add(String name, String phone) => _save(
      [...state, EmergencyContact(name, phone)].take(maxContacts).toList());

  Future<void> removeAt(int index) => _save([...state]..removeAt(index));
}

final emergencyContactsProvider = StateNotifierProvider<
    EmergencyContactsController,
    List<EmergencyContact>>((ref) => EmergencyContactsController());

/// Numéro appelable, ou null si la saisie n'en est pas un.
String? normalizePhone(String raw) {
  final cleaned = raw.replaceAll(RegExp(r'[\s./()-]'), '');
  return RegExp(r'^\+?\d{3,15}$').hasMatch(cleaned) ? cleaned : null;
}

class EmergencyContactsCard extends ConsumerWidget {
  const EmergencyContactsCard({super.key});

  Future<void> _call(String phone) => launchUrl(Uri(scheme: 'tel', path: phone));

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final result = await showDialog<EmergencyContact>(
      context: context,
      builder: (_) => const _ContactDialog(),
    );
    if (result == null) return;
    await ref
        .read(emergencyContactsProvider.notifier)
        .add(result.name, result.phone);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contacts = ref.watch(emergencyContactsProvider);
    return DaCard(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Material(
        color: Colors.transparent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text('En cas d’urgence', style: DaText.cardTitle),
            ),
            ListTile(
              leading: const Icon(Icons.emergency, color: DaColors.redBright),
              title: const Text('112'),
              subtitle: const Text('Secours et police, partout en Europe'),
              trailing: const Icon(Icons.call_outlined),
              onTap: () => _call('112'),
            ),
            for (final (index, contact) in contacts.indexed)
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(contact.name),
                subtitle: Text(contact.phone),
                onTap: () => _call(contact.phone),
                trailing: IconButton(
                  tooltip: 'Supprimer',
                  icon: const Icon(Icons.close),
                  onPressed: () => ref
                      .read(emergencyContactsProvider.notifier)
                      .removeAt(index),
                ),
              ),
            if (contacts.length < EmergencyContactsController.maxContacts)
              ListTile(
                leading: const Icon(Icons.add, color: DaColors.gold),
                title: const Text('Ajouter un proche'),
                subtitle: const Text('Reste uniquement sur ton téléphone'),
                onTap: () => _add(context, ref),
              ),
          ],
        ),
      ),
    );
  }
}

class _ContactDialog extends StatefulWidget {
  const _ContactDialog();

  @override
  State<_ContactDialog> createState() => _ContactDialogState();
}

class _ContactDialogState extends State<_ContactDialog> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _submit() {
    final phone = normalizePhone(_phone.text);
    if (_name.text.trim().isEmpty || phone == null) {
      setState(() => _error = 'Indique un nom et un numéro valides.');
      return;
    }
    Navigator.of(context).pop(EmergencyContact(_name.text.trim(), phone));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Ajouter un proche'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Nom')),
            const SizedBox(height: 8),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration:
                  InputDecoration(labelText: 'Téléphone', errorText: _error),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Annuler')),
          FilledButton(onPressed: _submit, child: const Text('Ajouter')),
        ],
      );
}
