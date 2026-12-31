import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

/// Checks only the release asset for the current operating system.
class UpdateStatusBanner extends StatefulWidget {
  const UpdateStatusBanner({super.key});

  @override
  State<UpdateStatusBanner> createState() => _UpdateStatusBannerState();
}

class _UpdateStatusBannerState extends State<UpdateStatusBanner> {
  late Future<_ReleaseStatus> _status;

  @override
  void initState() {
    super.initState();
    _status = _check();
  }

  Future<_ReleaseStatus> _check() async {
    final info = await PackageInfo.fromPlatform();
    final platform = Platform.isAndroid
        ? 'Android'
        : Platform.isWindows
            ? 'Windows'
            : null;
    if (platform == null) {
      return _ReleaseStatus.unsupported(info.version);
    }

    final response = await http.get(
      Uri.parse('https://api.github.com/repos/ZerynxITC/ZERYNX-VPN-CLIENT/releases?per_page=30'),
      headers: const {
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      },
    ).timeout(const Duration(seconds: 12));

    if (response.statusCode != 200) {
      throw HttpException('GitHub release check returned HTTP ${response.statusCode}');
    }
    final releases = (jsonDecode(response.body) as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .where((release) => release['draft'] != true && release['prerelease'] != true)
        .map((release) {
          final tag = (release['tag_name'] as String? ?? '').replaceFirst(RegExp(r'^v'), '');
          final assets = (release['assets'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .toList();
          final asset = assets.where((item) {
            final name = (item['name'] as String? ?? '').toLowerCase();
            return name.contains(platform.toLowerCase()) &&
                (name.endsWith('.zip') || name.endsWith('.apk') || name.endsWith('.exe'));
          }).cast<Map<String, dynamic>?>().firstWhere(
            (item) => item != null,
            orElse: () => null,
          );
          return (release: release, tag: tag, asset: asset);
        })
        .where((item) => item.tag.isNotEmpty && item.asset != null)
        .toList()
      ..sort((a, b) => _compareVersions(b.tag, a.tag));

    if (releases.isEmpty) {
      throw FormatException('No published release asset found for $platform.');
    }
    final latest = releases.first;
    final comparison = _compareVersions(latest.tag, info.version);
    return _ReleaseStatus(
      installedVersion: info.version,
      latestVersion: latest.tag,
      platform: platform,
      downloadUrl: latest.asset!['browser_download_url'] as String?,
      releaseUrl: latest.release['html_url'] as String?,
      isUpdateAvailable: comparison > 0,
      isNewerBuild: comparison < 0,
    );
  }

  int _compareVersions(String a, String b) {
    final left = a.split('.').map((part) => int.tryParse(part) ?? 0).toList();
    final right = b.split('.').map((part) => int.tryParse(part) ?? 0).toList();
    for (var i = 0; i < (left.length > right.length ? left.length : right.length); i++) {
      final l = i < left.length ? left[i] : 0;
      final r = i < right.length ? right[i] : 0;
      if (l != r) return l.compareTo(r);
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_ReleaseStatus>(
    future: _status,
    builder: (context, snapshot) {
      final colors = Theme.of(context).colorScheme;
      if (snapshot.hasError) {
        return _banner(
          context,
          icon: Icons.cloud_off_outlined,
          message: 'Could not check for updates. Check your internet connection.',
          color: colors.onSurfaceVariant,
          onRetry: () => setState(() => _status = _check()),
        );
      }
      if (!snapshot.hasData) {
        return const Padding(
          padding: EdgeInsets.only(top: 10),
          child: LinearProgressIndicator(minHeight: 2),
        );
      }
      final status = snapshot.data!;
      if (status.platform == null) return const SizedBox.shrink();
      if (status.isUpdateAvailable) {
        return _banner(
          context,
          icon: Icons.system_update_alt,
          message: 'Update available for ${status.platform}: ${status.latestVersion} (installed: ${status.installedVersion})',
          color: colors.primary,
          url: status.downloadUrl ?? status.releaseUrl,
        );
      }
      if (status.isNewerBuild) {
        return _banner(
          context,
          icon: Icons.info_outline,
          message: 'Installed build ${status.installedVersion} is newer than the latest public ${status.platform} release (${status.latestVersion}).',
          color: colors.onSurfaceVariant,
        );
      }
      return _banner(
        context,
        icon: Icons.verified_outlined,
        message: 'You are using the latest ${status.platform} release (${status.latestVersion}).',
        color: colors.primary,
      );
    },
  );

  Widget _banner(
    BuildContext context, {
    required IconData icon,
    required String message,
    required Color color,
    String? url,
    VoidCallback? onRetry,
  }) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: color.withValues(alpha: .25)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 19),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message, style: TextStyle(color: color, fontSize: 12)),
              if (url != null) ...[
                const SizedBox(height: 5),
                SelectableText(url, style: TextStyle(color: color, fontSize: 11)),
              ],
            ],
          ),
        ),
        if (onRetry != null)
          IconButton(
            tooltip: 'Retry update check',
            visualDensity: VisualDensity.compact,
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
          ),
      ],
    ),
  );
}

class _ReleaseStatus {
  const _ReleaseStatus({
    required this.installedVersion,
    required this.latestVersion,
    required this.platform,
    required this.downloadUrl,
    required this.releaseUrl,
    required this.isUpdateAvailable,
    required this.isNewerBuild,
  });

  const _ReleaseStatus.unsupported(this.installedVersion)
      : latestVersion = '',
        platform = null,
        downloadUrl = null,
        releaseUrl = null,
        isUpdateAvailable = false,
        isNewerBuild = false;

  final String installedVersion;
  final String latestVersion;
  final String? platform;
  final String? downloadUrl;
  final String? releaseUrl;
  final bool isUpdateAvailable;
  final bool isNewerBuild;
}
