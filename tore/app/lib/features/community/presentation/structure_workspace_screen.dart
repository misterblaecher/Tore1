import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/error_mapper.dart';
import '../../../core/routing/forum_link.dart';
import '../../../product_api.dart';
import '../../../shared/utils/api_date.dart';
import '../../../shared/utils/date_labels.dart';

/// Discussions et planning de la structure : les mêmes données que le Forum.
class StructureWorkspaceScreen extends StatelessWidget {
  const StructureWorkspaceScreen(
      {super.key, required this.slug, required this.name});

  final String slug;
  final String name;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(name),
          actions: [
            IconButton(
              tooltip: 'Ouvrir sur le Forum',
              icon: const Icon(Icons.open_in_new),
              onPressed: () => openForum(
                  context, '$forumHomeUrl/structures/$slug/dashboard'),
            ),
          ],
          bottom: const TabBar(
              tabs: [Tab(text: 'Discussions'), Tab(text: 'Planning')]),
        ),
        body: TabBarView(children: [
          _DiscussionsTab(slug: slug),
          _PlanningTab(slug: slug),
        ]),
      ),
    );
  }
}

String _dateLabel(Object? raw) {
  final date = parseApiDate(raw);
  return date == null ? '' : dayTimeLabel(date);
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(ErrorMapper.message(error), textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Réessayer')),
          ]),
        ),
      );
}

class _DiscussionsTab extends ConsumerStatefulWidget {
  const _DiscussionsTab({required this.slug});

  final String slug;

  @override
  ConsumerState<_DiscussionsTab> createState() => _DiscussionsTabState();
}

class _DiscussionsTabState extends ConsumerState<_DiscussionsTab> {
  late Future<Json> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Json> _load() =>
      ref.read(productApiProvider).structureDiscussions(widget.slug);

  Future<void> _refresh() async {
    final next = _load();
    setState(() {
      _future = next;
    });
    try {
      await next;
    } catch (_) {}
  }

  Future<void> _compose(List<Json> channels, {Json? parent}) async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          _Composer(slug: widget.slug, channels: channels, parent: parent),
    );
    if (sent == true && mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Json>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return _LoadError(error: snap.error!, onRetry: _refresh);
        }
        final channels = jsonList(snap.data!['channels']);
        final posts = jsonList(snap.data!['posts']);
        final threads = posts.where((post) => post['parentId'] == null).toList()
          ..sort((a, b) => (b['pinned'] == true ? 1 : 0)
              .compareTo(a['pinned'] == true ? 1 : 0));
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              FilledButton.icon(
                onPressed: () => _compose(channels),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Nouvelle discussion'),
              ),
              const SizedBox(height: 8),
              if (threads.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: Text('Aucune discussion pour le moment.',
                      textAlign: TextAlign.center),
                ),
              for (final thread in threads)
                Card(
                  child: ExpansionTile(
                    leading: thread['pinned'] == true
                        ? const Icon(Icons.push_pin_outlined)
                        : null,
                    title: Text('${thread['title']}'),
                    subtitle: Text(
                        '${thread['channelName']} · ${thread['authorName']} · ${_dateLabel(thread['createdAt'])}'),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${thread['body']}'),
                      for (final reply in posts.reversed
                          .where((post) => post['parentId'] == thread['id']))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${reply['body']}'),
                          subtitle: Text(
                              '${reply['authorName']} · ${_dateLabel(reply['createdAt'])}'),
                        ),
                      TextButton.icon(
                        onPressed: () => _compose(channels, parent: thread),
                        icon: const Icon(Icons.reply),
                        label: const Text('Répondre'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Composer extends ConsumerStatefulWidget {
  const _Composer({required this.slug, required this.channels, this.parent});

  final String slug;
  final List<Json> channels;
  final Json? parent;

  @override
  ConsumerState<_Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<_Composer> {
  final _title = TextEditingController();
  final _body = TextEditingController();

  /// Gardée d'un essai à l'autre : un renvoi ne publie pas deux fois.
  final _key = 'structure-message-${DateTime.now().microsecondsSinceEpoch}';
  int? _channelId;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final parent = widget.parent;
    final title = parent == null ? _title.text.trim() : '${parent['title']}';
    final body = _body.text.trim();
    if (title.length < 2 || body.isEmpty) {
      setState(() => _error = 'Ajoute un titre et un message.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref.read(productApiProvider).sendStructureMessage(
            widget.slug,
            title: title,
            body: body,
            idempotencyKey: _key,
            channelId: parent == null
                ? _channelId
                : (parent['channelId'] as num?)?.toInt(),
            parentId: (parent?['id'] as num?)?.toInt(),
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = ErrorMapper.message(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final reply = widget.parent != null;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(reply ? 'Répondre' : 'Nouvelle discussion',
                style: Theme.of(context).textTheme.titleLarge),
            if (!reply && widget.channels.isNotEmpty)
              DropdownButtonFormField<int?>(
                initialValue: _channelId,
                decoration: const InputDecoration(labelText: 'Salon'),
                items: [
                  const DropdownMenuItem<int?>(
                      value: null, child: Text('Général')),
                  for (final channel in widget.channels)
                    if (channel['slug'] != 'general')
                      DropdownMenuItem<int?>(
                          value: (channel['id'] as num).toInt(),
                          child: Text('${channel['name']}')),
                ],
                onChanged: (value) => setState(() => _channelId = value),
              ),
            if (!reply)
              TextField(
                  controller: _title,
                  maxLength: 180,
                  decoration: const InputDecoration(labelText: 'Titre')),
            TextField(
                controller: _body,
                minLines: 3,
                maxLines: 8,
                decoration: const InputDecoration(labelText: 'Message')),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _sending ? null : _send,
              child: Text(_sending ? 'Envoi…' : 'Envoyer'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanningTab extends ConsumerStatefulWidget {
  const _PlanningTab({required this.slug});

  final String slug;

  @override
  ConsumerState<_PlanningTab> createState() => _PlanningTabState();
}

class _PlanningTabState extends ConsumerState<_PlanningTab> {
  late Future<List<Json>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Json>> _load() =>
      ref.read(productApiProvider).structurePlanning(widget.slug);

  Future<void> _refresh() async {
    final next = _load();
    setState(() {
      _future = next;
    });
    try {
      await next;
    } catch (_) {}
  }

  static const _kinds = {
    'MEETING': 'Réunion',
    'DEADLINE': 'Échéance',
    'SHIFT': 'Permanence',
    'EVENT': 'Soirée',
    'REHEARSAL': 'Répétition',
    'REMINDER': 'Rappel',
  };

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Json>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return _LoadError(error: snap.error!, onRetry: _refresh);
        }
        final items = snap.data!;
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: Text('Rien au planning pour le moment.',
                      textAlign: TextAlign.center),
                ),
              for (final item in items)
                Card(
                  child: ListTile(
                    title: Text('${item['title']}'),
                    subtitle: Text([
                      _dateLabel(item['startsAt']),
                      _kinds[item['kind']] ?? 'Autre',
                      if ((item['notes'] ?? '').toString().isNotEmpty)
                        '${item['notes']}',
                    ].join(' · ')),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
