// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/config_candidate.dart';
import '../app_preferences.dart';
import 'subscription_repository.dart';

class SubscriptionPage extends StatefulWidget {
  const SubscriptionPage({super.key, required this.repository, this.onProfileSelected});

  final SubscriptionRepository repository;
  final ValueChanged<ConfigCandidate>? onProfileSelected;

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


  Future<void> _addRemote() async {
    final nameController = TextEditingController();
    final urlController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(zvcText(dialogContext, 'Add HTTPS subscription')),
        content: SizedBox(
          width: 520,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: InputDecoration(labelText: zvcText(dialogContext, 'Subscription name')),
                  validator: (value) =>
                      (value == null || value.trim().isEmpty) ? 'Name is required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: urlController,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(labelText: zvcText(dialogContext, 'HTTPS URL')),
                  validator: (value) {
                    final uri = Uri.tryParse(value?.trim() ?? '');
                    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
                      return 'Enter a valid HTTPS URL without embedded credentials';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(zvcText(dialogContext, 'CANCEL')),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: Text(zvcText(dialogContext, 'ADD & SYNC')),
          ),
        ],
      ),
    );
    if (result == true) {
      try {
        final entry = await widget.repository.addRemote(
          name: nameController.text,
          url: urlController.text,
        );
        await widget.repository.refreshRemote(entry.id);
        await _reload();
      } catch (error) {
        await _reload();
        if (mounted) setState(() => _error = 'Subscription saved, but sync failed: $error');
      }
    }
    nameController.dispose();
    urlController.dispose();
  }

  Future<void> _refreshAll() async {
    try {
      final result = await widget.repository.refreshAll();
      await _reload();
      if (!mounted) return;
      final message =
          'Updated ${result.refreshedIds.length} • Failed ${result.failedIds.length} • Skipped ${result.skippedCount}';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (error) {
      if (mounted) setState(() => _error = 'Refresh all failed: $error');
    }
  }

  Future<void> _refreshRemote(SubscriptionEntry entry) async {
    try {
      await widget.repository.refreshRemote(entry.id);
      await _reload();
    } catch (error) {
      if (mounted) setState(() => _error = 'Sync failed: $error');
    }
  }

  Future<void> _importText() async {
    final nameController = TextEditingController();
    final contentController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(zvcText(dialogContext, 'Import profiles')),
        content: SizedBox(
          width: 560,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: InputDecoration(labelText: zvcText(dialogContext, 'Collection name')),
                  validator: (value) =>
                      (value == null || value.trim().isEmpty) ? 'Name is required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: contentController,
                  minLines: 6,
                  maxLines: 12,
                  decoration: InputDecoration(
                    labelText: zvcText(dialogContext, 'Paste links or WireGuard configuration'),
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
          TextButton.icon(
            onPressed: () async {
              final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
              if (clipboard?.text != null) contentController.text = clipboard!.text!;
            },
            icon: const Icon(Icons.content_paste),
            label: Text(zvcText(dialogContext, 'PASTE')),
          ),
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
            child: Text(zvcText(dialogContext, 'IMPORT')),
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
                      ? Center(child: Text(zvcText(context, 'No saved profiles in this collection.')))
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
                              onTap: () {
                                Navigator.pop(context);
                                if (!entry.enabled) {
                                  ScaffoldMessenger.of(this.context).showSnackBar(
                                    SnackBar(content: Text(zvcText(this.context, 'Enable this collection before connecting.'))),
                                  );
                                  return;
                                }
                                widget.onProfileSelected?.call(profile);
                              },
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

  Future<void> _copyCollection(SubscriptionEntry entry) async {
    try {
      final content = await widget.repository.exportText(entry.id);
      await Clipboard.setData(ClipboardData(text: content));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Exported ${entry.name} to clipboard')),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = 'Export failed: $error');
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
        title: Text(zvcText(context, 'Delete collection?')),
        content: Text('This permanently removes "${entry.name}" and its encrypted local data.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(zvcText(context, 'DELETE')),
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

  String _formatBytes(int value) {
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var amount = value.toDouble();
    var unit = 0;
    while (amount >= 1024 && unit < units.length - 1) {
      amount /= 1024;
      unit++;
    }
    return '${amount.toStringAsFixed(unit == 0 ? 0 : 1)} ${units[unit]}';
  }

  String _usageLabel(SubscriptionEntry entry) {
    final parts = <String>[];
    final used = (entry.uploadBytes ?? 0) + (entry.downloadBytes ?? 0);
    if (entry.totalBytes != null && entry.totalBytes! > 0) {
      parts.add('${_formatBytes(used)} / ${_formatBytes(entry.totalBytes!)}');
    } else if (used > 0) {
      parts.add('${_formatBytes(used)} used');
    }
    if (entry.expiresAt != null) {
      final expiry = entry.expiresAt!.toLocal();
      parts.add('Expires ${expiry.year.toString().padLeft(4, '0')}-${expiry.month.toString().padLeft(2, '0')}-${expiry.day.toString().padLeft(2, '0')}');
    }
    return parts.isEmpty ? '' : ' • ${parts.join(' • ')}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(zvcText(context, 'PROFILES & SUBSCRIPTIONS')),
          actions: [
            IconButton(
              tooltip: zvcText(context, 'Refresh all subscriptions'),
              onPressed: _loading ? null : _refreshAll,
              icon: const Icon(Icons.sync_alt),
            ),
            IconButton(
              tooltip: zvcText(context, 'Add HTTPS subscription'),
              onPressed: _addRemote,
              icon: const Icon(Icons.cloud_download_outlined),
            ),
            IconButton(
              tooltip: zvcText(context, 'Refresh list'),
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
                          child: Text(zvcText(context, 'DISMISS')),
                        ),
                      ],
                    ),
                  Expanded(
                    child: _entries.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Text(
                                zvcText(context, 'No collections yet. Import share links, a subscription text, or a standard WireGuard configuration.'),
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
                                    '${entry.kind.toUpperCase()} • ${entry.profileCount} profiles${_usageLabel(entry)}',
                                  ),
                                  trailing: SizedBox(
                                    width: 192,
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        IconButton(
                                          tooltip: zvcText(context, 'Export collection to clipboard'),
                                          onPressed: () => _copyCollection(entry),
                                          icon: const Icon(Icons.ios_share),
                                        ),
                                        if (entry.kind == 'remote')
                                          IconButton(
                                            tooltip: zvcText(context, 'Sync now'),
                                            onPressed: () => _refreshRemote(entry),
                                            icon: const Icon(Icons.sync),
                                          ),
                                        Switch(
                                          value: entry.enabled,
                                          onChanged: (value) => _setEnabled(entry, value),
                                        ),
                                        IconButton(
                                          tooltip: zvcText(context, 'Delete'),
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
