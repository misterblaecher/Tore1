import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/providers.dart';
import '../../../theme/da.dart';
import '../../../ui/da/da_widgets.dart';
import '../../home/presentation/home_providers.dart';
import '../../operations/presentation/invitation_center_screen.dart';
import '../../profile/presentation/profile_providers.dart';
import '../../wallet/presentation/credit_screen.dart';
import 'shell_tab_provider.dart';

/// En-tête TORÈ des maquettes : avatar à gauche, logo feu au centre,
/// cloche (invitations) et Crédit TORÈ à droite.
class ToreTopBar extends ConsumerWidget {
  const ToreTopBar({super.key, this.leading, this.trailing});

  /// Remplace l'avatar (ex. bouton d'actualisation sur le profil).
  final Widget? leading;

  /// Remplace la cloche.
  final Widget? trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authSessionProvider);

    Widget left;
    if (leading != null) {
      left = leading!;
    } else {
      String name = '';
      String? avatarUrl;
      if (session.isAuthed) {
        final profile = ref.watch(ownerProfileProvider).valueOrNull?.profile;
        name = profile?.displayName ?? '';
        avatarUrl = profile?.avatarUrl;
      }
      left = Semantics(
        button: true,
        label: 'Mon profil',
        child: GestureDetector(
          onTap: () =>
              ref.read(shellTabProvider.notifier).state = ShellTab.profil,
          child: DaAvatar(
            name: name,
            imageUrl: avatarUrl,
            size: 48,
            glow: true,
          ),
        ),
      );
    }

    final right = trailing ??
        (session.isAuthed
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DaIconBox(
                    icon: Icons.notifications_none_rounded,
                    tooltip: 'Notifications',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                          builder: (_) => const InvitationCenterScreen()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const _CreditPill(),
                ],
              )
            : const SizedBox(width: 46));

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: SizedBox(
        height: 62,
        child: Row(
          children: [
            SizedBox(width: 50, child: Align(alignment: Alignment.centerLeft, child: left)),
            const Expanded(child: Center(child: ToreWordmark(height: 52))),
            right,
          ],
        ),
      ),
    );
  }
}

/// Solde de Crédits TORÈ, ouvre le détail.
class _CreditPill extends ConsumerWidget {
  const _CreditPill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance = ref.watch(creditBalanceProvider).valueOrNull;
    final label = balance == null
        ? '—'
        : balance >= 10000
            ? '${balance ~/ 1000}k'
            : '$balance';
    return Semantics(
      button: true,
      label: balance == null
          ? 'Crédit TORÈ indisponible'
          : 'Crédit TORÈ : $balance',
      excludeSemantics: true,
      child: Material(
        color: DaColors.goldInk,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DaRadii.md),
          side: const BorderSide(color: DaColors.goldDeep),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(DaRadii.md),
          onTap: () async {
            await Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const CreditScreen()),
            );
            if (context.mounted) ref.invalidate(creditBalanceProvider);
          },
          child: SizedBox(
            height: 46,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.account_balance_wallet_outlined,
                      size: 18, color: DaColors.gold),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: DaText.metric.copyWith(fontSize: 19),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Logo « TORÈ » en feu (repli texte doré si l'image manque).
class ToreWordmark extends StatelessWidget {
  const ToreWordmark({super.key, this.height = 48});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'TORÈ',
      image: true,
      child: Image.asset(
        'assets/branding/wordmark_fire.png',
        height: height,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Text(
          'TORÈ',
          style: TextStyle(
            fontFamily: DaFonts.display,
            fontWeight: FontWeight.w800,
            fontSize: height * 0.7,
            letterSpacing: 1.5,
            color: DaColors.goldBright,
          ),
        ),
      ),
    );
  }
}
