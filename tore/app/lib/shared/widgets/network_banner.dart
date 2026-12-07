import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/remote_config.dart';
import '../../core/network/network_state_provider.dart';
import '../../theme/da.dart';

class ToreNetworkBanner extends ConsumerWidget {
  const ToreNetworkBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final remoteMessage = ref.watch(remoteWriteMessageProvider);
    if (remoteMessage != null) {
      return _StatusBanner(
        icon: Icons.lock_clock_outlined,
        background: const Color(0x26F0A93B),
        border: DaColors.warning,
        text: remoteMessage,
      );
    }

    final snapshot = ref.watch(networkStateProvider);
    final isOnline = snapshot.state == NetworkState.online;
    final isOffline = snapshot.state == NetworkState.offline;
    if (isOnline) return const SizedBox.shrink();

    return _StatusBanner(
      icon: isOffline ? Icons.cloud_off : Icons.wifi_tethering_error_rounded,
      background: isOffline ? DaColors.redInk : const Color(0x26F0A93B),
      border: isOffline ? DaColors.red : DaColors.warning,
      text: isOffline
          ? 'Hors ligne — mode lecture.'
          : 'Réseau instable — certaines données peuvent dater.',
      action: TextButton(
        onPressed: () async {
          await ref.read(networkStateProvider.notifier).refresh();
        },
        child: const Text('Réessayer'),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.icon,
    required this.background,
    required this.border,
    required this.text,
    this.action,
  });

  final IconData icon;
  final Color background;
  final Color border;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: border)),
        ),
        child: Row(
          children: [
            Icon(icon, color: border, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                    color: DaColors.text, fontWeight: FontWeight.w600),
              ),
            ),
            if (action != null) action!,
          ],
        ),
      ),
    );
  }
}
