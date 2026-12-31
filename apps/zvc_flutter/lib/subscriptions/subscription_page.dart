import 'package:flutter/material.dart';

import '../domain/config_candidate.dart';
import 'subscription_repository.dart';

class SubscriptionPage extends StatefulWidget {
  const SubscriptionPage({super.key, required this.repository});

  final SubscriptionRepository repository;

  @override
  State<SubscriptionPage> createState() => _SubscriptionPageState();
}

class _SubscriptionPageState extends State<SubscriptionPage> {
  List<SubscriptionEntry> _entries = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final entries = await widget.repository.list();
      if (!mounted) return;
      setState(() => _entries = entries);
    } catch (error) {
      if (mounted) setState(() => _error = 'Storage error: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _importText() async {
    final nameController = TextEditingController();
    final contentController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Import profiles'),
        content: SizedBox(
          width: 560,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Collection name'),
                  validator: (value) =>
                      (value == null || value.trim().isEmpty) ? 'Name is required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: contentController,
                  minLines: 6,
                  maxLines: 12,
                  decoration: const InputDecoration(
                    labelText: 'Paste links or WireGuard configuration',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) =>
                      (value == null || value.trim().isEmpty) ? 'Configuration is required' : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('IMPORT'),
          ),
        ],
      ),
    );
    if (result == true) {
      try {
        await widget.repository.importText(
          name: nameController.text,
          text: contentController.text,
        );
        await _reload();
      } catch (error) {
        if (mounted) setState(() => _error = 'Import failed: $error');
      }
    }
    nameController.dispose();
    contentController.dispose();
  }

  Future<void> _showProfiles(SubscriptionEntry entry) async {
    try {
      final profiles = await widget.repository.profiles(entry.id);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .72,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(entry.name,
                            style: Theme.of(context).textTheme.titleLarge),
                      ),
                      Text('${profiles.length} profiles'),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: profiles.isEmpty
                      ? const Center(child: Text('No saved profiles in this collection.'))
                      : ListView.separated(
                          itemCount: profiles.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final profile = profiles[index];
                            return ListTile(
                              leading: const Icon(Icons.dns_outlined),
                              title: Text(profile.name ?? profile.host ?? 'Unnamed profile'),
                              subtitle: Text(
                                '${profile.protocol.name.toUpperCase()} • ${profile.host}:${profile.port}',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.pop(context),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not read profiles: $error');
    }
  }

  Future<void> _setEnabled(SubscriptionEntry entry, bool enabled) async {
    try {
      await widget.repository.setEnabled(entry.id, enabled);
      await _reload();
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not update collection: $error');
    }
  }

  Future<void> _remove(SubscriptionEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete collection?'),
        content: Text('This permanently removes "${entry.name}" and its encrypted local data.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.repository.remove(entry.id);
      await _reload();
    } catch (error) {
      if (mounted) setState(() => _error = 'Delete failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('PROFILES & SUBSCRIPTIONS'),
          actions: [
            IconButton(
              tooltip: 'Refresh list',
              onPressed: _loading ? null : _reload,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _importText,
          icon: const Icon(Icons.add),
          label: const Text('IMPORT'),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  if (_error != null)
                    MaterialBanner(
                      content: Text(_error!),
                      actions: [
                        TextButton(
                          onPressed: () => setState(() => _error = null),
                          child: const Text('DISMISS'),
                        ),
                      ],
                    ),
                  Expanded(
                    child: _entries.isEmpty
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(32),
                              child: Text(
                                'No collections yet. Import share links, a subscription text, or a standard WireGuard configuration.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                            itemCount: _entries.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final entry = _entries[index];
                              return Card(
                                child: ListTile(
                                  onTap: () => _showProfiles(entry),
                                  leading: Icon(
                                    entry.kind == 'remote'
                                        ? Icons.cloud_outlined
                                        : Icons.folder_copy_outlined,
                                  ),
                                  title: Text(entry.name),
                                  subtitle: Text(
                                    '${entry.kind.toUpperCase()} • ${entry.profileCount} profiles',
                                  ),
                                  trailing: SizedBox(
                                    width: 112,
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        Switch(
                                          value: entry.enabled,
                                          onChanged: (value) => _setEnabled(entry, value),
                                        ),
                                        IconButton(
                                          tooltip: 'Delete',
                                          onPressed: () => _remove(entry),
                                          icon: const Icon(Icons.delete_outline),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
      );
}
