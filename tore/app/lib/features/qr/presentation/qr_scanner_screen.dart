import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/perf/perf_tracer.dart';
import '../../../core/perf/scan_suppression.dart';
import '../../../core/qr/qr_parser.dart';
import '../../../theme/da.dart';
import '../../../ui/app_design_system.dart';
import '../../../ui/da/da_widgets.dart';
import '../qr_router.dart';

enum QrScannerMode { route, pickRaw }

/// Scanner QR universel.
///
/// - `embedded: true` : onglet « Accès » du shell (maquette UI ACCES), sous
///   l'en-tête TORÈ, avec cadre lumineux, actions et accès rapides.
/// - sinon : écran plein cadre poussé par un autre écran (mode `pickRaw`…).
class QrScannerScreen extends ConsumerStatefulWidget {
  const QrScannerScreen({
    super.key,
    this.mode = QrScannerMode.route,
    this.embedded = false,
  });

  final QrScannerMode mode;
  final bool embedded;

  @override
  ConsumerState<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends ConsumerState<QrScannerScreen> {
  final MobileScannerController _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates, autoStart: true);
  final ScanSuppression _suppression = ScanSuppression();

  bool _handling = false;
  bool _torchOn = false;
  bool _detectedFlash = false;
  DateTime _scanLockUntil = DateTime.fromMillisecondsSinceEpoch(0);
  QrRouteOutcome? _lastOutcome;
  String _hint = 'Aligne un QR TORÈ dans le cadre';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _localValidate(QrPayload payload) {
    final expiry = payload.expiresAt;
    if (expiry != null && expiry.isBefore(DateTime.now())) {
      setState(() => _lastOutcome = const QrRouteOutcome.denied('QR expiré'));
      return false;
    }
    return true;
  }

  Future<void> _handleDetectedRaw(String raw) async {
    if (_handling || DateTime.now().isBefore(_scanLockUntil)) return;
    if (_suppression.shouldSuppress(hash: hashQr(raw), now: DateTime.now())) {
      return;
    }

    HapticFeedback.selectionClick();
    setState(() {
      _detectedFlash = true;
      _scanLockUntil = DateTime.now().add(const Duration(milliseconds: 600));
    });
    Future<void>.delayed(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _detectedFlash = false);
    });

    if (widget.mode == QrScannerMode.pickRaw) {
      Navigator.of(context).pop(raw.trim());
      return;
    }

    final payload = ref.read(qrParserProvider).parse(raw);
    if (!_localValidate(payload)) return;

    setState(() => _handling = true);
    final scannerContext = context;
    await _controller.stop();
    if (!scannerContext.mounted) return;

    await ref.read(qrRouterServiceProvider).route(
          context: scannerContext,
          raw: raw,
          onOutcome: (outcome) => setState(() => _lastOutcome = outcome),
        );

    ref.read(perfTracerProvider).mark('screen_pushed');

    if (mounted) {
      setState(() => _handling = false);
      unawaited(_controller.start());
    }
  }

  Future<void> _handleBarcode(BarcodeCapture capture) async {
    final raw = capture.barcodes.map((b) => b.rawValue).firstWhere(
        (v) => v != null && v.trim().isNotEmpty,
        orElse: () => null);
    if (raw == null) return;
    await _handleDetectedRaw(raw);
  }

  Future<void> _toggleTorch() async {
    await _controller.toggleTorch();
    if (mounted) setState(() => _torchOn = !_torchOn);
  }

  Future<void> _manualCodeEntry() async {
    final controller = TextEditingController();
    final raw = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 4,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('CODE MANUEL', style: DaText.section),
            const SizedBox(height: 4),
            const Text('Saisis le code imprimé sous le QR.',
                style: DaText.meta),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                hintText: 'Code alphanumérique',
                prefixIcon: Icon(Icons.keyboard_outlined),
              ),
              onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
            ),
            const SizedBox(height: 14),
            ToreButton.primary(
                label: 'Valider',
                icon: Icons.check,
                onPressed: () =>
                    Navigator.of(context).pop(controller.text.trim())),
          ],
        ),
      ),
    );
    if (raw != null && raw.isNotEmpty) {
      await _handleDetectedRaw(raw);
    }
  }

  Future<void> _openHelp() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('AIDE SCAN', style: DaText.section),
              const SizedBox(height: 10),
              const _HelpLine(
                  icon: Icons.crop_free,
                  text: 'Centre le QR dans le cadre, à 15–25 cm.'),
              const _HelpLine(
                  icon: Icons.flashlight_on_outlined,
                  text: 'Active la lampe si la salle est sombre.'),
              const _HelpLine(
                  icon: Icons.keyboard_outlined,
                  text: 'QR abîmé ? Utilise « Code manuel ».'),
              const _HelpLine(
                  icon: Icons.verified_user_outlined,
                  text:
                      'Les QR sensibles sont signés et expirent : demande-en un nouveau au staff si besoin.'),
              const SizedBox(height: 14),
              ToreButton.primary(
                  label: 'Compris',
                  icon: Icons.check,
                  onPressed: () => Navigator.of(context).pop()),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return widget.embedded ? _buildEmbedded(context) : _buildFullScreen();
  }

  // ------------------------------------------------------------------ Onglet

  Widget _buildEmbedded(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final frameSize = (width - 48).clamp(220.0, 380.0);
    return Scaffold(
      backgroundColor: DaColors.bg,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          DaScreenTitle(
            'ACCÈS',
            subtitle: 'Scanne, entre un code ou lance une action rapide',
            trailing: IconButton(
              tooltip: 'Aide',
              onPressed: _openHelp,
              style: IconButton.styleFrom(
                side: const BorderSide(color: DaColors.lineStrong),
              ),
              icon: const Icon(Icons.question_mark_rounded, size: 20),
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: SizedBox(
              width: frameSize,
              height: frameSize,
              child: _scannerStack(rounded: true),
            ),
          ),
          const SizedBox(height: 12),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.verified_user_outlined,
                  size: 18, color: DaColors.textSoft),
              SizedBox(width: 6),
              Text('QR sécurisé', style: DaText.meta),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _ActionPill(
                  icon: _torchOn
                      ? Icons.flashlight_on_outlined
                      : Icons.flashlight_off_outlined,
                  label: 'Lampe',
                  trailing: _torchOn ? 'ON' : 'OFF',
                  onTap: _toggleTorch,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionPill(
                  icon: Icons.keyboard_outlined,
                  label: 'Code manuel',
                  onTap: _manualCodeEntry,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionPill(
                  icon: Icons.help_outline,
                  label: 'Aide',
                  onTap: _openHelp,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _QuickAccessCard(
            onPick: (hint) => setState(() => _hint = hint),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ Plein écran

  Widget _buildFullScreen() {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          _scannerStack(rounded: false),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  DaIconBox(
                    icon: Icons.close,
                    tooltip: 'Fermer',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  DaIconBox(
                    icon: _torchOn ? Icons.flash_on : Icons.flash_off,
                    tooltip: 'Lampe',
                    onTap: _toggleTorch,
                  ),
                ],
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    Expanded(
                        child: ToreButton.secondary(
                            label: 'Code manuel',
                            icon: Icons.keyboard,
                            onPressed: _manualCodeEntry)),
                    const SizedBox(width: 8),
                    Expanded(
                        child: ToreButton.secondary(
                            label: 'Aide',
                            icon: Icons.help_outline,
                            onPressed: _openHelp)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Caméra + visuel TORÈ + cadre lumineux + message.
  Widget _scannerStack({required bool rounded}) {
    final stack = Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Colors.black),
        // Visuel de marque, visible tant que la caméra n'a pas d'image.
        Opacity(
          opacity: 0.55,
          child: Image.asset(
            'assets/branding/scan_hero.jpg',
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
        ),
        MobileScanner(
          controller: _controller,
          onDetect: _handleBarcode,
        ),
        const IgnorePointer(child: _ScanFrame()),
        const IgnorePointer(child: _ScanLine()),
        Align(
          alignment: const Alignment(0, 0.78),
          child: IgnorePointer(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _lastOutcome?.label ?? _hint,
                textAlign: TextAlign.center,
                style: DaText.body.copyWith(fontSize: 14.5),
              ),
            ),
          ),
        ),
        if (_detectedFlash)
          IgnorePointer(
              child: ColoredBox(color: DaColors.red.withValues(alpha: 0.25))),
        if (_handling)
          const Center(child: CircularProgressIndicator()),
      ],
    );
    if (!rounded) return stack;
    return ClipRRect(
      borderRadius: BorderRadius.circular(DaRadii.xl),
      child: stack,
    );
  }
}

/// Coins lumineux rouges du cadre de scan.
class _ScanFrame extends StatelessWidget {
  const _ScanFrame();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = constraints.biggest.shortestSide * 0.78;
        return Center(
          child: SizedBox(
            width: side,
            height: side,
            child: const CustomPaint(painter: _CornerPainter()),
          ),
        );
      },
    );
  }
}

class _CornerPainter extends CustomPainter {
  const _CornerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final arm = size.shortestSide * 0.2;
    const radius = 18.0;
    final glow = Paint()
      ..color = DaColors.red.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    final line = Paint()
      ..color = const Color(0xFFFFE3E7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    Path corner(Offset origin, double dx, double dy) {
      return Path()
        ..moveTo(origin.dx, origin.dy + dy * arm)
        ..lineTo(origin.dx, origin.dy + dy * radius)
        ..quadraticBezierTo(
            origin.dx, origin.dy, origin.dx + dx * radius, origin.dy)
        ..lineTo(origin.dx + dx * arm, origin.dy);
    }

    final paths = [
      corner(Offset.zero, 1, 1),
      corner(Offset(size.width, 0), -1, 1),
      corner(Offset(0, size.height), 1, -1),
      corner(Offset(size.width, size.height), -1, -1),
    ];
    for (final path in paths) {
      canvas.drawPath(path, glow);
      canvas.drawPath(path, line);
    }
  }

  @override
  bool shouldRepaint(covariant _CornerPainter oldDelegate) => false;
}

/// Ligne de scan rouge qui balaie le cadre.
class _ScanLine extends StatefulWidget {
  const _ScanLine();

  @override
  State<_ScanLine> createState() => _ScanLineState();
}

class _ScanLineState extends State<_ScanLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = constraints.biggest.shortestSide * 0.78;
        return Center(
          child: SizedBox(
            width: side,
            height: side,
            child: AnimatedBuilder(
              animation: _anim,
              builder: (_, __) => Align(
                alignment: Alignment(0, -0.9 + 1.8 * _anim.value),
                child: Container(
                  height: 2,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: DaColors.redBright,
                    boxShadow: [
                      BoxShadow(
                        color: DaColors.red.withValues(alpha: 0.8),
                        blurRadius: 12,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: DaColors.surface,
      shape: const StadiumBorder(side: BorderSide(color: DaColors.lineStrong)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: SizedBox(
          height: 46,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: DaColors.text),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DaText.body
                      .copyWith(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 4),
                Text(
                  trailing!,
                  style: DaText.label.copyWith(
                    fontSize: 13,
                    color: trailing == 'ON'
                        ? DaColors.goldBright
                        : DaColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// « ACCÈS RAPIDES » : indique quel QR scanner pour chaque usage.
class _QuickAccessCard extends StatelessWidget {
  const _QuickAccessCard({required this.onPick});

  final ValueChanged<String> onPick;

  static const _items = <(IconData, String, String, bool)>[
    (Icons.confirmation_number_outlined, 'Soirée',
        'Scanne le QR de la soirée (affiche, flyer, bracelet)', true),
    (Icons.room_service_outlined, 'Menu',
        'Scanne le QR posé sur le comptoir ou la table', false),
    (Icons.door_front_door_outlined, 'Entrée',
        'Présente ou scanne le QR d’entrée au staff', false),
    (Icons.local_drink_outlined, 'Commande',
        'Scanne le QR de commande affiché au bar', false),
    (Icons.wifi, 'WiFi', 'Scanne le QR WiFi de la soirée', false),
    (Icons.inventory_2_outlined, 'Hunt',
        'Scanne les QR cachés de la chasse au trésor', true),
    (Icons.badge_outlined, 'Staff',
        'Scanne le QR d’invitation staff reçu de l’orga', false),
  ];

  @override
  Widget build(BuildContext context) {
    return DaCard(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
      child: Column(
        children: [
          Text(
            'ACCÈS RAPIDES',
            style: DaText.label.copyWith(
                color: DaColors.textSoft, fontSize: 15, letterSpacing: 1.2),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth > 420 ? 7 : 4;
              final itemWidth = constraints.maxWidth / columns;
              return Wrap(
                alignment: WrapAlignment.center,
                children: [
                  for (final item in _items)
                    SizedBox(
                      width: itemWidth,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => onPick(item.$3),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Column(
                            children: [
                              Icon(item.$1,
                                  size: 30,
                                  color: item.$4
                                      ? DaColors.redBright
                                      : DaColors.text),
                              const SizedBox(height: 6),
                              Text(
                                item.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: DaText.meta.copyWith(
                                    color: DaColors.text, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _HelpLine extends StatelessWidget {
  const _HelpLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: DaColors.gold),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: DaText.body)),
        ],
      ),
    );
  }
}
