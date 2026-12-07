import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Onglets du shell principal (ordre = ordre de la barre du bas).
enum ShellTab { home, soirees, scanner, bars, profil }

/// Onglet actif du shell. Les écrans peuvent changer d'onglet via
/// `ref.read(shellTabProvider.notifier).state = ShellTab.bars`.
final shellTabProvider = StateProvider<ShellTab>((ref) => ShellTab.home);
