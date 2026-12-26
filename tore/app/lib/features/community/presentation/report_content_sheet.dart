import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/providers.dart';
import '../../../core/network/error_mapper.dart';
import '../../../product_api.dart';
import '../../../shared/widgets/require_auth_sheet.dart';
import '../../../theme/da.dart';

const _reasons = {
  'PRIVACY': 'Photo ou info sur moi sans accord',
  'HARASSMENT': 'Harcèlement ou humiliation',
  'HATE': 'Propos haineux',
  'SEXUAL': 'Contenu sexuel',
  'VIOLENCE': 'Violence',
  'SPAM': 'Spam ou arnaque',
  'OTHER': 'Autre',
};

/// Signale une structure ou un de ses contenus, sans révéler son identité.
Future<void> reportContent(
  BuildContext context,
  WidgetRef ref, {
  required String slug,
  required String targetType,
  int? targetId,
}) async {
  if (!ref.read(authSessionProvider).isAuthed) {
    await RequireAuthSheet.show(context,
        message: 'Connecte-toi pour signaler un contenu.');
    return;
  }
  final messenger = ScaffoldMessenger.of(context);
  final reason = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: DaColors.bgRaised,
    builder: (context) => SafeArea(
      child: Material(
        color: Colors.transparent,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 16),
              const Text('Signaler', style: DaText.section),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  'La structure voit le motif, jamais ton nom.',
                  style: DaText.meta,
                  textAlign: TextAlign.center,
                ),
              ),
              for (final entry in _reasons.entries)
                ListTile(
                  title: Text(entry.value),
                  onTap: () => Navigator.of(context).pop(entry.key),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  if (reason == null) return;
  try {
    await ref.read(productApiProvider).report(slug,
        targetType: targetType, targetId: targetId, reason: reason);
    if (messenger.mounted) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Merci, c’est signalé.')));
    }
  } catch (error) {
    if (messenger.mounted) {
      messenger
          .showSnackBar(SnackBar(content: Text(ErrorMapper.message(error))));
    }
  }
}
