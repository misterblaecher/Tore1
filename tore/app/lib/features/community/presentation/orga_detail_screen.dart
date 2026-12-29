import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../shared/utils/write_gate.dart';
import '../../../shared/utils/share_text.dart';
import '../../../shared/utils/share_intent.dart';
import '../../../core/network/network_state_provider.dart';
import '../../../core/routing/forum_link.dart';
import '../community_models.dart';
import '../../events/presentation/event_hub_screen.dart';
import '../../events/presentation/event_manage_landing_screen.dart';
import '../../events/presentation/event_public_screen.dart';
import '../../../state.dart';
import '../../../ui/da/da_widgets.dart' show DaAvatar;
import '../../../ui/components/tore_card.dart';
import '../../../ui/components/tore_chip.dart';
import '../../../ui/components/tore_cta.dart';
import '../../../ui/components/tore_list_row.dart';
import '../../events/presentation/create_event_wizard_screen.dart';
import 'report_content_sheet.dart';
import 'orga_events_list_screen.dart';
import 'orga_invites_admin_screen.dart';
import 'orga_members_admin_screen.dart';
import 'orga_posts_screen.dart';
import 'orga_settings_screen.dart';
import 'structure_workspace_screen.dart';

class OrgaDetailScreen extends ConsumerStatefulWidget {
  const OrgaDetailScreen({super.key, required this.orgId, this.myRole});

  final int orgId;
  final String? myRole;

  @override
  ConsumerState<OrgaDetailScreen> createState() => _OrgaDetailScreenState();
}

class _OrgaDetailScreenState extends ConsumerState<OrgaDetailScreen> {
  String _idem() =>
      'orga-detail-${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(9999)}';

  String? _fetchedRole;
  String? get _role => widget.myRole ?? _fetchedRole;
  bool get _isAdmin => canManageStructure(_role);
  bool _adminTab = false;

  @override
  void initState() {
    super.initState();
    if (widget.myRole == null) _loadRole();
  }

  /// Ouvert depuis l'accueil, un QR ou le Forum : le rôle n'est pas fourni.
  Future<void> _loadRole() async {
    try {
      final result =
          await ref.read(apiProvider).orgaMyMembership(orgId: widget.orgId);
      final membership = result['membership'];
      if (!mounted || membership is! Map) return;
      if (membership['status']?.toString().toUpperCase() != 'ACTIVE') return;
      setState(() => _fetchedRole = membership['role']?.toString());
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiProvider);
    final writeAllowed = canWrite(ref, intent: WriteIntent.nonCritical);
    final writeReason =
        writeDisabledReason(ref, intent: WriteIntent.nonCritical);

    return Scaffold(
      appBar: AppBar(title: const Text('Structure')),
      body: FutureBuilder<List<dynamic>>(
        future: Future.wait([
          api.getOrga(widget.orgId),
          api.listOrgaPublicEvents(widget.orgId),
          api.listOrgaPosts(widget.orgId),
          api.orgaMyMembership(orgId: widget.orgId),
          if (_isAdmin) api.listOrgaPrivateEvents(widget.orgId),
          if (_isAdmin) api.orgaMembers(orgId: widget.orgId),
        ]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting)
            return const Center(child: CircularProgressIndicator());
          if (snap.hasError || !snap.hasData)
            return const Center(child: Text('Structure indisponible.'));
          final orga = Map<String, dynamic>.from(snap.data![0] as Map);
          final publicResult = snap.data![1] as OrgaEventsResult;
          final posts =
              ((Map<String, dynamic>.from(snap.data![2] as Map)['items']
                          as List?) ??
                      const [])
                  .cast<dynamic>();
          final myMembershipJson =
              (Map<String, dynamic>.from(snap.data![3] as Map)['membership']
                      as Map?)
                  ?.cast<String, dynamic>();
          final myMembership = myMembershipJson == null
              ? null
              : OrgaMembership.fromJson(myMembershipJson);
          final privateResult = _isAdmin && snap.data!.length > 4
              ? (snap.data![4] as OrgaEventsResult)
              : const OrgaEventsResult(
                  buckets: {},
                  nextCursor: null,
                  isCached: false,
                  lastSyncAt: null);
          final members = _isAdmin && snap.data!.length > 5
              ? ((Map<String, dynamic>.from(snap.data![5] as Map)['items']
                      as List?) ??
                  const [])
              : const [];
          final pendingCount =
              members.where((e) => (e as Map)['status'] == 'PENDING').length;

          final joinMode = parseOrgaJoinMode(orga['join_mode']?.toString());
          final status = myMembership?.status;
          final ctaLabel =
              orgaPrimaryCtaLabel(joinMode: joinMode, status: status);

          Future<void> joinOrLeave() async {
            if (status == MembershipStatus.active) {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Quitter cette structure ?'),
                  content: const Text(
                      'Tu perdras tes accès et ton rôle dans la structure.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text('Annuler')),
                    TextButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: const Text('Quitter')),
                  ],
                ),
              );
              if (confirmed != true || !mounted) return;
            }
            if (status == MembershipStatus.pending ||
                status == MembershipStatus.active) {
              await api.orgaLeave(orgId: widget.orgId, idempotencyKey: _idem());
            } else {
              await api.orgaJoin(orgId: widget.orgId, idempotencyKey: _idem());
            }
            if (mounted) setState(() {});
          }

          final showingAdmin = _isAdmin && _adminTab;
          final current = showingAdmin ? privateResult : publicResult;

          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if ((orga['slug'] ?? '').toString().isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => reportContent(context, ref,
                        slug: orga['slug'].toString(),
                        targetType: 'STRUCTURE'),
                    icon: const Icon(Icons.flag_outlined, size: 18),
                    label: const Text('Signaler'),
                  ),
                ),
              ToreCard(
                header: Text(orga['name']?.toString() ?? 'Orga',
                    style: Theme.of(context).textTheme.titleLarge),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if ((orga['logo_url'] ?? '').toString().isNotEmpty) ...[
                        DaAvatar(
                            name: orga['name']?.toString() ?? '',
                            imageUrl: orga['logo_url'].toString(),
                            size: 64),
                        const SizedBox(height: 10),
                      ],
                      Text(orga['description']?.toString() ?? '-'),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        ToreChip(
                            label: (orga['city'] ?? '-').toString(),
                            variant: ToreChipVariant.info),
                        if ((orga['instagram_handle'] ?? '')
                            .toString()
                            .isNotEmpty)
                          ToreChip(
                              label: orga['instagram_handle'].toString(),
                              variant: ToreChipVariant.closed),
                        if (status == MembershipStatus.pending)
                          const ToreChip(
                              label: 'Demande envoyée',
                              variant: ToreChipVariant.warn),
                        if (status == MembershipStatus.active)
                          ToreChip(
                              label:
                                  myMembership?.role == MembershipRole.follower
                                      ? 'Abonné'
                                      : 'Membre',
                              variant: ToreChipVariant.ok),
                        if (current.isCached)
                          const ToreChip(
                              label: 'Hors ligne',
                              variant: ToreChipVariant.warn),
                      ]),
                    ]),
              ),
              const SizedBox(height: 8),
              ToreCTA(
                  label: ctaLabel,
                  style: status == MembershipStatus.active
                      ? ToreCTAStyle.secondary
                      : ToreCTAStyle.primary,
                  onPressed: writeAllowed ? joinOrLeave : null),
              if (!writeAllowed && writeReason != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(writeReason,
                      style: Theme.of(context).textTheme.bodySmall),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final share = await api.getOrgaShare(widget.orgId);
                  String? shortUrl;
                  final online =
                      ref.read(networkStatusProvider) == NetworkState.online;
                  if (online) {
                    try {
                      final short = await api.createShortlink(
                          kind: 'orga_share',
                          orgaId: widget.orgId,
                          idempotencyKey: _idem());
                      shortUrl = (short['shortUrl'] ?? '').toString();
                    } catch (_) {}
                  }
                  final builder = ShareIntentBuilder(ShareIntentInput(
                    shortUrl: shortUrl,
                    openUrl: pickShareUrl(
                        webUrl: (share['webUrl'] ?? '').toString(),
                        openUrl: (share['https_link'] ?? '').toString()),
                    copyHint: kShareFallbackHintOffline,
                  ));
                  await Share.share(builder.shareText,
                      subject: 'Organisation TORÈ');
                },
                icon: const Icon(Icons.ios_share_outlined),
                label: const Text('Partager le lien'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  String? url;
                  try {
                    final share = await api.getOrgaShare(widget.orgId);
                    url = share['forumUrl']?.toString();
                  } catch (_) {}
                  if (!context.mounted) return;
                  await openForum(context, url);
                },
                icon: const Icon(Icons.open_in_new),
                label: const Text('Voir la page Forum'),
              ),
              if (status == MembershipStatus.active &&
                  myMembership?.role != MembershipRole.follower &&
                  (orga['slug'] ?? '').toString().isNotEmpty) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => StructureWorkspaceScreen(
                          slug: orga['slug'].toString(),
                          name: orga['name']?.toString() ?? 'Structure'),
                    ),
                  ),
                  icon: const Icon(Icons.forum_outlined),
                  label: const Text('Discussions et planning'),
                ),
              ],
              const SizedBox(height: 12),
              if (_isAdmin)
                ToreCard(
                  header: const Text('Admin'),
                  child: Column(children: [
                    ToreListRow(
                        title: 'Créer un event',
                        subtitle: 'Organisé par la structure',
                        onTap: () async {
                          await Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => CreateEventWizardScreen(
                                  prefillHostOrgaId: widget.orgId)));
                          if (mounted) setState(() {});
                        }),
                    if (pendingCount > 0)
                      ToreListRow(
                        title: 'Demandes',
                        subtitle: '$pendingCount en attente',
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => OrgaMembersAdminScreen(
                                    orgId: widget.orgId))),
                      ),
                    ToreListRow(
                        title: 'Invitations',
                        subtitle: 'Créer & révoquer',
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => OrgaInvitesAdminScreen(
                                    orgId: widget.orgId)))),
                    ToreListRow(
                        title: 'Membres & rôles',
                        subtitle: '${members.length} membre(s)',
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => OrgaMembersAdminScreen(
                                    orgId: widget.orgId,
                                    myRole: _role ?? 'MANAGER')))),
                    ToreListRow(
                        title: 'Paramètres',
                        subtitle: 'Visibilité, join mode, infos',
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) =>
                                    OrgaSettingsScreen(orgId: widget.orgId)))),
                    ToreListRow(
                        title: 'Annonces',
                        subtitle: '${posts.length} publiée(s)',
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => OrgaPostsScreen(
                                    orgId: widget.orgId,
                                    canModerate: _isAdmin,
                                    canPost: true)))),
                  ]),
                ),
              const SizedBox(height: 12),
              ToreCard(
                header: const Text('Soirées'),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_isAdmin)
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment<bool>(
                                value: false, label: Text('Public')),
                            ButtonSegment<bool>(
                                value: true, label: Text('Admin')),
                          ],
                          selected: {_adminTab},
                          onSelectionChanged: (v) =>
                              setState(() => _adminTab = v.first),
                        ),
                      for (final bucket in _bucketLabels.entries)
                        if (current.buckets[bucket.key]?.isNotEmpty ??
                            false) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 10, bottom: 6),
                            child: Text(bucket.value,
                                style: Theme.of(context).textTheme.titleSmall),
                          ),
                          for (final event in current.buckets[bucket.key]!)
                            _eventRow(event),
                        ],
                      if (current.buckets.values.every((rows) => rows.isEmpty))
                        const Padding(
                          padding: EdgeInsets.only(top: 10),
                          child: Text('Aucune soirée annoncée.'),
                        ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => OrgaEventsListScreen(
                                      orgId: widget.orgId,
                                      isAdmin: _isAdmin,
                                      startAdmin: showingAdmin))),
                          child: const Text('Voir tout'),
                        ),
                      ),
                    ]),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _eventRow(MyEventSummary event) {
    return ToreListRow(
      title: event.name,
      subtitle: _dateRange(event),
      trailing: event.publicationStatus.toUpperCase() == 'PUBLISHED'
          ? const Icon(Icons.chevron_right)
          : const ToreChip(label: 'Brouillon', variant: ToreChipVariant.info),
      onTap: () {
        if (event.joined) {
          Navigator.of(context).push(MaterialPageRoute(
              builder: (_) =>
                  EventHubScreen(eventId: event.id, eventName: event.name)));
          return;
        }
        if (event.canManage) {
          Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => EventManageLandingScreen(event: event)));
          return;
        }
        final isPublic = event.visibility.toUpperCase() == 'PUBLIC';
        if (isPublic) {
          Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => EventPublicScreen(eventId: event.id)));
          return;
        }
        Navigator.of(context).push(MaterialPageRoute(
            builder: (_) =>
                EventHubScreen(eventId: event.id, eventName: event.name)));
      },
    );
  }

  static const _bucketLabels = {
    'LIVE': 'En cours',
    'TODAY': 'Aujourd’hui',
    'UPCOMING': 'À venir',
    'PAST': 'Passées',
  };

  String _dateRange(MyEventSummary event) {
    final s = event.startAt;
    final e = event.endAt;
    return '${s.day.toString().padLeft(2, '0')}/${s.month.toString().padLeft(2, '0')} ${s.hour.toString().padLeft(2, '0')}:${s.minute.toString().padLeft(2, '0')} - ${e.hour.toString().padLeft(2, '0')}:${e.minute.toString().padLeft(2, '0')}';
  }
}
