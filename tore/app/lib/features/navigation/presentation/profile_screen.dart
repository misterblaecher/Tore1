import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/providers.dart';
import '../../../core/routing/forum_link.dart';
import '../../../state.dart' show apiProvider;
import '../../../theme/da.dart';
import '../../../ui/app_design_system.dart';
import '../../../ui/da/da_widgets.dart';
import '../../committees/presentation/committees_screens.dart';
import '../../community/community_models.dart' show orgaRoleLabel;
import '../../community/presentation/community_screen.dart';
import '../../community/presentation/orga_detail_screen.dart';
import '../../glossary/glossary_screens.dart';
import '../../profile/data/profile_repository.dart';
import '../../profile/domain/profile_models.dart';
import '../../profile/presentation/profile_providers.dart';
import '../../rewards/rewards_screen.dart';
import '../../settings/display_settings.dart';
import '../../../shared/widgets/require_auth_sheet.dart';

/// Onglet « Profil » (maquette UI profil V2).
/// Modules globaux allumés (comités, glossaire). Éteint ou injoignable : rien.
final appModulesProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  try {
    return await ref.watch(apiProvider).modulesState();
  } catch (_) {
    return const {};
  }
});

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authSessionProvider);
    final Widget body;
    if (session.isGuest) {
      body = const _GuestProfile();
    } else if (!session.isAuthed) {
      body = _SessionExpiredProfile(message: session.message);
    } else {
      final profileAsync = ref.watch(ownerProfileProvider);
      body = profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ProfileError(
          error: error,
          onRetry: () => _refresh(ref),
        ),
        data: (result) => _OwnerProfileBody(result: result),
      );
    }
    // Poussé comme une page (hors onglet) : on garde une barre de retour.
    final canPop = Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor: DaColors.bg,
      appBar: canPop ? AppBar(title: const Text('PROFIL')) : null,
      body: body,
    );
  }

  static void _refresh(WidgetRef ref) {
    ref.invalidate(ownerProfileProvider);
    ref.invalidate(affiliationsProvider);
    ref.invalidate(effectiveCapabilitiesProvider);
  }
}

class _GuestProfile extends ConsumerWidget {
  const _GuestProfile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        const DaScreenTitle('PROFIL'),
        const SizedBox(height: 18),
        DaCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const DaAvatar(name: '?', size: 92, glow: true),
              const SizedBox(height: 14),
              Text('Mode invité',
                  style: DaText.cardTitle.copyWith(fontSize: 24)),
              const SizedBox(height: 6),
              const Text(
                'Tu peux découvrir les soirées et les profils publics. Connecte-toi pour créer et modifier ton profil TORÈ.',
                textAlign: TextAlign.center,
                style: DaText.meta,
              ),
              const SizedBox(height: 18),
              ToreButton.primary(
                label: 'Se connecter',
                icon: Icons.login,
                onPressed: () => RequireAuthSheet.show(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ToreButton.secondary(
          label: 'Quitter le mode invité',
          icon: Icons.logout,
          onPressed: () => ref.read(authSessionProvider.notifier).logout(),
        ),
      ],
    );
  }
}

class _SessionExpiredProfile extends StatelessWidget {
  const _SessionExpiredProfile({this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: DaEmptyState(
          icon: Icons.lock_clock_outlined,
          title: message ?? 'Ta session a expiré.',
          action: ToreButton.primary(
            label: 'Se reconnecter',
            icon: Icons.login,
            onPressed: () => RequireAuthSheet.show(context),
          ),
        ),
      ),
    );
  }
}

class _ProfileError extends StatelessWidget {
  const _ProfileError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: DaEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Profil indisponible pour le moment.',
          action: ToreButton.secondary(
            label: 'Réessayer',
            icon: Icons.refresh,
            onPressed: onRetry,
          ),
        ),
      ),
    );
  }
}

class _OwnerProfileBody extends ConsumerWidget {
  const _OwnerProfileBody({required this.result});

  final ProfileLoadResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = result.profile;
    final affiliations = ref.watch(affiliationsProvider);
    final modules = ref.watch(appModulesProvider).valueOrNull ?? const {};
    final capabilities = ref.watch(effectiveCapabilitiesProvider);
    final historyVisible = profile.privacy?.eventHistoryOptIn == true;
    return RefreshIndicator(
      onRefresh: () async {
        ProfileScreen._refresh(ref);
        await ref.read(ownerProfileProvider.future);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (result.isFromCache)
            _OfflineCacheNotice(cachedAt: result.cachedAt),
          _IdentityHeader(profile: profile),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: DaButton.ghost(
                  label: 'Modifier',
                  icon: Icons.edit_outlined,
                  onPressed: () => _editProfile(context, ref, profile),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DaButton.ghost(
                  label: 'Aperçu',
                  icon: Icons.visibility_outlined,
                  onPressed: () => _previewProfile(context, ref),
                ),
              ),
            ],
          ),
          if (profile.isMinimal) ...[
            const SizedBox(height: 14),
            const _MinimalProfileNotice(),
          ],
          const SizedBox(height: 16),
          _StatsRow(
            affiliations: affiliations.valueOrNull
                    ?.where((a) => a.status.toUpperCase() == 'ACTIVE')
                    .length ??
                0,
            events: historyVisible ? profile.eventHistory.length : null,
            memberSince: _yearOf(profile.createdAt),
          ),
          const SizedBox(height: 16),
          DaButton.outlineGold(
            label: 'Mes récompenses',
            icon: Icons.emoji_events_outlined,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const RewardsScreen()),
            ),
          ),
          const SizedBox(height: 10),
          DaButton.outlineGold(
            label: 'Ouvrir le Forum',
            icon: Icons.forum_outlined,
            onPressed: () => openForum(context, forumHomeUrl),
          ),
          if (modules['committee_os'] == true) ...[
            const SizedBox(height: 10),
            DaButton.outlineGold(
              label: 'Comités et baptême',
              icon: Icons.groups_outlined,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CommitteesListScreen()),
              ),
            ),
          ],
          if (modules['folklore_glossary'] == true) ...[
            const SizedBox(height: 10),
            DaButton.outlineGold(
              label: 'Glossaire du folklore',
              icon: Icons.menu_book_outlined,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const GlossaryHomeScreen()),
              ),
            ),
          ],
          const SizedBox(height: 24),
          DaSectionHeader(
            'MES AFFILIATIONS',
            actionLabel: 'Explorer',
            onAction: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const CommunityScreen()),
            ),
          ),
          affiliations.when(
            loading: () => const SizedBox(
                height: 72,
                child: DaCard(child: Center(child: LinearProgressIndicator()))),
            error: (_, __) => const DaCard(
                child: Text('Affiliations temporairement indisponibles.')),
            data: (items) => _AffiliationsList(items: items),
          ),
          if (historyVisible) ...[
            const SizedBox(height: 24),
            const DaSectionHeader('MES DERNIERS ÉVÉNEMENTS'),
            _EventHistory(events: profile.eventHistory),
          ],
          const SizedBox(height: 24),
          const DaSectionHeader('CONFIDENTIALITÉ & VISIBILITÉ'),
          _PrivacyCard(profile: profile),
          const SizedBox(height: 24),
          const DaSectionHeader('AFFICHAGE'),
          const DisplaySettingsCard(),
          const SizedBox(height: 24),
          const DaSectionHeader('Rôles et accès'),
          capabilities.when(
            loading: () => const SizedBox(
                height: 72,
                child: DaCard(child: Center(child: LinearProgressIndicator()))),
            error: (_, __) => const DaCard(
                child: Text('Les accès ne peuvent pas être vérifiés.')),
            data: (value) => _CapabilitiesCard(capabilities: value),
          ),
          const SizedBox(height: 24),
          ToreButton.secondary(
            label: 'Déconnexion',
            icon: Icons.logout,
            onPressed: () => ref.read(authSessionProvider.notifier).logout(),
          ),
        ],
      ),
    );
  }

  static String? _yearOf(String? iso) {
    final date = iso == null ? null : DateTime.tryParse(iso);
    return date?.year.toString();
  }
}

class _OfflineCacheNotice extends StatelessWidget {
  const _OfflineCacheNotice({this.cachedAt});

  final DateTime? cachedAt;

  @override
  Widget build(BuildContext context) {
    final age = cachedAt == null
        ? null
        : DateTime.now().difference(cachedAt!).inMinutes.clamp(0, 99999);
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: DaColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: DaColors.warning.withValues(alpha: 0.4)),
      ),
      child: Text(
        age == null
            ? 'Mode hors ligne · copie privée en cache'
            : 'Mode hors ligne · cache privé âgé de $age min',
        style: DaText.meta.copyWith(color: DaColors.text),
      ),
    );
  }
}

/// Avatar à halo rouge + nom + ville / pseudo + bio.
class _IdentityHeader extends ConsumerWidget {
  const _IdentityHeader({required this.profile});

  final ToreProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name =
        profile.displayName.isEmpty ? 'Profil minimal' : profile.displayName;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            DaAvatar(
              name: profile.displayName,
              imageUrl: profile.avatarUrl,
              size: 104,
              glow: true,
            ),
            Positioned(
              right: -2,
              bottom: -2,
              child: Material(
                color: DaColors.bgRaised,
                shape: const CircleBorder(
                    side: BorderSide(color: DaColors.goldDeep)),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _editProfile(context, ref, profile),
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(Icons.edit_outlined,
                        size: 18, color: DaColors.gold),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(width: 18),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: DaText.screenTitle.copyWith(fontSize: 30),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (profile.city?.isNotEmpty == true)
                    DaTag(label: profile.city!, icon: Icons.place_outlined),
                  if (profile.username?.isNotEmpty == true)
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () async {
                        await Clipboard.setData(
                            ClipboardData(text: '@${profile.username}'));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Pseudo copié.')));
                        }
                      },
                      child: DaTag(
                          label: '@${profile.username}',
                          icon: Icons.copy_rounded),
                    ),
                ],
              ),
              if (profile.bio.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(profile.bio, style: DaText.body),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({
    required this.affiliations,
    required this.events,
    required this.memberSince,
  });

  final int affiliations;
  final int? events;
  final String? memberSince;

  @override
  Widget build(BuildContext context) {
    final stats = <(IconData, String, String)>[
      (Icons.shield_outlined, '$affiliations', 'AFFILIATIONS'),
      if (events != null)
        (Icons.confirmation_number_outlined, '$events', 'ÉVÉNEMENTS'),
      if (memberSince != null)
        (Icons.local_fire_department_outlined, memberSince!, 'SUR TORÈ DEPUIS'),
    ];
    return DaCard(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (var i = 0; i < stats.length; i++) ...[
              if (i > 0) const VerticalDivider(width: 1),
              Expanded(
                child: Column(
                  children: [
                    Icon(stats[i].$1, color: DaColors.gold, size: 24),
                    const SizedBox(height: 6),
                    Text(stats[i].$2, style: DaText.metric.copyWith(
                        color: DaColors.text, fontSize: 28)),
                    const SizedBox(height: 4),
                    Text(
                      stats[i].$3,
                      textAlign: TextAlign.center,
                      style: DaText.small.copyWith(
                          color: DaColors.textSoft,
                          letterSpacing: 0.6,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MinimalProfileNotice extends StatelessWidget {
  const _MinimalProfileNotice();

  @override
  Widget build(BuildContext context) => const DaCard(
        child: Row(
          children: [
            Icon(Icons.info_outline, color: DaColors.gold),
            SizedBox(width: AppSpacing.sm),
            Expanded(
                child: Text(
                    'Choisis un pseudo unique pour compléter ton profil.')),
          ],
        ),
      );
}

class _EventHistory extends StatelessWidget {
  const _EventHistory({required this.events});

  final List<Map<String, dynamic>> events;

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) {
      return const DaCard(
          child: Text('Aucun événement visible dans ton historique.'));
    }
    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: events.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, index) => Container(
          width: 170,
          padding: const EdgeInsets.all(12),
          decoration: DaDecor.card(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.event_outlined, color: DaColors.gold, size: 20),
              const Spacer(),
              Text(
                (events[index]['name'] ?? '').toString(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: DaText.body.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Réglages de visibilité (lecture) ; tap = dialogue de confidentialité.
class _PrivacyCard extends ConsumerWidget {
  const _PrivacyCard({required this.profile});

  final ToreProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final privacy = profile.privacy;
    if (privacy == null) {
      return const DaCard(
          child: Text('Réglages de confidentialité indisponibles.'));
    }
    final rows = <(IconData, String, String)>[
      (Icons.person_outline, 'Profil', _visibilityLabel(privacy.profile)),
      (Icons.photo_camera_outlined, 'Photo', _visibilityLabel(privacy.photo)),
      (Icons.notes_outlined, 'Bio', _visibilityLabel(privacy.bio)),
      (
        Icons.shield_outlined,
        'Affiliations',
        _visibilityLabel(privacy.affiliations)
      ),
      (
        Icons.history,
        'Historique d’événements',
        privacy.eventHistoryOptIn ? 'Activé' : 'Désactivé'
      ),
    ];
    return DaCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 52),
            ListTile(
              leading: Icon(rows[i].$1, color: DaColors.textSoft),
              title: Text(rows[i].$2,
                  style: DaText.body.copyWith(fontWeight: FontWeight.w600)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(rows[i].$3, style: DaText.meta),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right, color: DaColors.textMuted),
                ],
              ),
              onTap: () => _editPrivacy(context, ref, profile),
            ),
          ],
        ],
      ),
    );
  }
}

class _AffiliationsList extends StatelessWidget {
  const _AffiliationsList({required this.items});

  final List<Affiliation> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const DaCard(
          child: Text('Aucune affiliation validée ou en attente.'));
    }
    return Column(
      children: items
          .map((item) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: DaCard(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    leading: DaAvatar(
                      name: item.structure.name,
                      size: 46,
                      ringColor: _statusColor(item.status),
                    ),
                    title: Text(item.structure.name,
                        style:
                            DaText.body.copyWith(fontWeight: FontWeight.w700)),
                    subtitle: Text([
                      orgaRoleLabel(item.role),
                      _statusLabel(item.status),
                      if (item.mandate?.isNotEmpty == true) item.mandate!,
                      _visibilityLabel(item.visibility),
                    ].join(' · ')),
                    trailing: item.structure.id > 0
                        ? const Icon(Icons.chevron_right)
                        : null,
                    onTap: item.structure.id > 0
                        ? () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) =>
                                OrgaDetailScreen(orgId: item.structure.id)))
                        : null,
                  ),
                ),
              ))
          .toList(),
    );
  }

  static String _statusLabel(String status) {
    switch (status.toUpperCase()) {
      case 'ACTIVE':
        return 'Active';
      case 'PENDING':
        return 'En attente';
      case 'ENDED':
        return 'Mandat terminé';
      case 'REVOKED':
        return 'Révoquée';
      default:
        return 'Rejetée';
    }
  }

  static Color _statusColor(String status) {
    switch (status.toUpperCase()) {
      case 'ACTIVE':
        return DaColors.gold;
      case 'PENDING':
        return DaColors.warning;
      default:
        return DaColors.lineStrong;
    }
  }

}

class _CapabilitiesCard extends StatelessWidget {
  const _CapabilitiesCard({required this.capabilities});

  final EffectiveCapabilities capabilities;

  @override
  Widget build(BuildContext context) {
    final labels = <String>{
      ...capabilities.globalRoles,
      ...capabilities.structures
          .where((item) => item['role'] != 'FOLLOWER')
          .map((item) =>
              '${orgaRoleLabel('${item['role']}')} · ${item['name'] ?? 'structure ${item['organization_id']}'}'),
      ...capabilities.events
          .map((item) => '${orgaRoleLabel('${item['role']}')} · ${(item['event'] as Map?)?['name'] ?? 'soirée ${item['event_id']}'}'),
      ...capabilities.bars
          .map((item) => '${orgaRoleLabel('${item['role']}')} · ${(item['bar'] as Map?)?['name'] ?? 'bar ${item['bar_id']}'}'),
    }.where((item) => item != 'USER').toList();
    return DaCard(
      child: labels.isEmpty
          ? const Text(
              'Aucun rôle opérationnel. Ton compte reste utilisateur TORÈ.',
              style: DaText.meta)
          : Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: labels
                  .map((label) => DaTag(
                      label: label,
                      icon: Icons.verified_outlined,
                      color: DaColors.goldBright))
                  .toList(),
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Actions profil (logique inchangée, déplacée hors des widgets)
// ---------------------------------------------------------------------------

Future<void> _editProfile(
    BuildContext context, WidgetRef ref, ToreProfile profile) async {
  final values = await showDialog<Map<String, String>>(
    context: context,
    builder: (_) => _EditProfileDialog(profile: profile),
  );
  if (values == null || !context.mounted) return;
  try {
    await ref.read(profileRepositoryProvider).patchProfile(
          username: values['username'],
          displayName: values['display_name'],
          avatarUrl: values['avatar_url'],
          oripeaux: values['oripeaux'],
          bio: values['bio'],
          city: values['city'],
        );
    ProfileScreen._refresh(ref);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profil enregistré sur TORÈ.')));
    }
  } on DioException catch (error) {
    if (!context.mounted) return;
    final conflict = error.response?.statusCode == 409;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(conflict
            ? 'Ce pseudo est déjà utilisé.'
            : 'Impossible d’enregistrer le profil.')));
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Impossible d’enregistrer le profil.')));
    }
  }
}

Future<void> _editPrivacy(
    BuildContext context, WidgetRef ref, ToreProfile profile) async {
  final current = profile.privacy;
  if (current == null) return;
  final values = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (_) => _PrivacyDialog(privacy: current),
  );
  if (values == null || !context.mounted) return;
  try {
    await ref.read(profileRepositoryProvider).patchPrivacy(values);
    ProfileScreen._refresh(ref);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Confidentialité enregistrée sur TORÈ.')));
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Impossible d’enregistrer la confidentialité.')));
    }
  }
}

Future<void> _previewProfile(BuildContext context, WidgetRef ref) async {
  final selected = await showModalBottomSheet<String>(
    context: context,
    builder: (_) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ListTile(title: Text('Voir mon profil comme…')),
          ListTile(
              leading: const Icon(Icons.public),
              title: const Text('Visiteur public'),
              onTap: () => Navigator.pop(context, 'PUBLIC')),
          ListTile(
              leading: const Icon(Icons.people_outline),
              title: const Text('Utilisateur TORÈ connecté'),
              onTap: () => Navigator.pop(context, 'TORE_USER')),
          ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('Propriétaire'),
              onTap: () => Navigator.pop(context, 'OWNER')),
        ],
      ),
    ),
  );
  if (selected == null || !context.mounted) return;
  showDialog<void>(
    context: context,
    builder: (_) => _PreviewDialog(
      future: ref.read(profileRepositoryProvider).preview(selected),
      contextLabel: selected,
    ),
  );
}

String _visibilityLabel(ProfileVisibility value) {
  switch (value) {
    case ProfileVisibility.public:
      return 'Public';
    case ProfileVisibility.toreUsers:
      return 'Utilisateurs TORÈ';
    case ProfileVisibility.private:
      return 'Privé';
  }
}

class _EditProfileDialog extends StatefulWidget {
  const _EditProfileDialog({required this.profile});
  final ToreProfile profile;

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  late final TextEditingController username;
  late final TextEditingController displayName;
  late final TextEditingController avatar;
  late final TextEditingController oripeaux;
  late final TextEditingController bio;
  late final TextEditingController city;
  final formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    username = TextEditingController(text: widget.profile.username);
    displayName = TextEditingController(text: widget.profile.displayName);
    avatar = TextEditingController(text: widget.profile.avatarUrl);
    oripeaux = TextEditingController(text: widget.profile.oripeaux);
    bio = TextEditingController(text: widget.profile.bio);
    city = TextEditingController(text: widget.profile.city);
  }

  @override
  void dispose() {
    username.dispose();
    displayName.dispose();
    avatar.dispose();
    oripeaux.dispose();
    bio.dispose();
    city.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Modifier mon profil'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: username,
                  decoration: const InputDecoration(labelText: 'Pseudo unique'),
                  validator: (value) => RegExp(r'^[a-z0-9._]{3,40}$')
                          .hasMatch((value ?? '').trim().toLowerCase())
                      ? null
                      : '3 à 40 caractères : a-z, 0-9, point ou underscore',
                ),
                TextFormField(
                  controller: displayName,
                  decoration: const InputDecoration(labelText: 'Nom affiché'),
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? 'Nom affiché requis'
                      : null,
                ),
                TextFormField(
                    controller: avatar,
                    decoration: const InputDecoration(labelText: 'URL photo')),
                TextFormField(
                    controller: oripeaux,
                    maxLength: 500,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Oripeaux associés')),
                TextFormField(
                  controller: bio,
                  maxLength: 280,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Bio'),
                ),
                TextFormField(
                    controller: city,
                    decoration: const InputDecoration(labelText: 'Ville')),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler')),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(context, {
                'username': username.text.trim().toLowerCase(),
                'display_name': displayName.text.trim(),
                'avatar_url': avatar.text.trim(),
                'oripeaux': oripeaux.text.trim(),
                'bio': bio.text.trim(),
                'city': city.text.trim(),
              });
            },
            child: const Text('Enregistrer'),
          ),
        ],
      );
}

class _PrivacyDialog extends StatefulWidget {
  const _PrivacyDialog({required this.privacy});
  final ProfilePrivacy privacy;

  @override
  State<_PrivacyDialog> createState() => _PrivacyDialogState();
}

class _PrivacyDialogState extends State<_PrivacyDialog> {
  late ProfileVisibility profile = widget.privacy.profile;
  late ProfileVisibility photo = widget.privacy.photo;
  late ProfileVisibility bio = widget.privacy.bio;
  late ProfileVisibility affiliations = widget.privacy.affiliations;
  late bool history = widget.privacy.eventHistoryOptIn;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Confidentialité'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _VisibilityField(
                  label: 'Profil général',
                  value: profile,
                  onChanged: (v) => setState(() => profile = v)),
              _VisibilityField(
                  label: 'Photo',
                  value: photo,
                  onChanged: (v) => setState(() => photo = v)),
              _VisibilityField(
                  label: 'Bio',
                  value: bio,
                  onChanged: (v) => setState(() => bio = v)),
              _VisibilityField(
                  label: 'Affiliations',
                  value: affiliations,
                  onChanged: (v) => setState(() => affiliations = v)),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: history,
                title: const Text('Historique d’événements'),
                subtitle: const Text('Désactivé et privé par défaut'),
                onChanged: (value) => setState(() => history = value),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(context, {
              'profile': profileVisibilityToJson(profile),
              'photo': profileVisibilityToJson(photo),
              'bio': profileVisibilityToJson(bio),
              'affiliations': profileVisibilityToJson(affiliations),
              'event_history_opt_in': history,
            }),
            child: const Text('Enregistrer'),
          ),
        ],
      );
}

class _VisibilityField extends StatelessWidget {
  const _VisibilityField(
      {required this.label, required this.value, required this.onChanged});
  final String label;
  final ProfileVisibility value;
  final ValueChanged<ProfileVisibility> onChanged;

  @override
  Widget build(BuildContext context) =>
      DropdownButtonFormField<ProfileVisibility>(
        initialValue: value,
        decoration: InputDecoration(labelText: label),
        items: const [
          DropdownMenuItem(
              value: ProfileVisibility.public, child: Text('Public')),
          DropdownMenuItem(
              value: ProfileVisibility.toreUsers,
              child: Text('Utilisateurs TORÈ')),
          DropdownMenuItem(
              value: ProfileVisibility.private, child: Text('Privé')),
        ],
        onChanged: (value) {
          if (value != null) onChanged(value);
        },
      );
}

class _PreviewDialog extends StatelessWidget {
  const _PreviewDialog({required this.future, required this.contextLabel});
  final Future<ToreProfile?> future;
  final String contextLabel;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Aperçu · $contextLabel'),
        content: FutureBuilder<ToreProfile?>(
          future: future,
          builder: (_, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const SizedBox(
                  height: 100,
                  child: Center(child: CircularProgressIndicator()));
            }
            if (snapshot.hasError) {
              return const Text('Aperçu indisponible.');
            }
            final profile = snapshot.data;
            if (profile == null) {
              return const Text(
                  'Ce profil n’est pas visible dans ce contexte.');
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(profile.displayName,
                    style: Theme.of(context).textTheme.titleLarge),
                if (profile.username != null) Text('@${profile.username}'),
                if (profile.bio.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(profile.bio),
                ],
                if (profile.affiliations.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                      '${profile.affiliations.length} affiliation(s) visible(s)'),
                ],
              ],
            );
          },
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fermer')),
        ],
      );
}
