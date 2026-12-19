import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show appBuildName;
import 'package:http/http.dart' as http;
import 'package:pub_semver/pub_semver.dart';
import 'package:url_launcher/link.dart';

import 'distribution.dart';

class InnerSightAboutDialog extends StatefulWidget {
  const InnerSightAboutDialog({
    super.key,
    this.buildName = appBuildName,
    this.sourceUrl = const String.fromEnvironment(
      'INNERSIGHT_SOURCE_URL',
      defaultValue: 'https://github.com/morre95/InnerSight',
    ),
    this.createClient = http.Client.new,
    this.playBuild = isPlayBuild,
  });

  final String? buildName;
  final String sourceUrl;
  final http.Client Function() createClient;
  final bool playBuild;

  @override
  State<InnerSightAboutDialog> createState() => _InnerSightAboutDialogState();
}

class _InnerSightAboutDialogState extends State<InnerSightAboutDialog> {
  Future<({Version running, Version latest})?>? _check;

  Future<void> _showPrivacyPolicy() async {
    final policy = await DefaultAssetBundle.of(
      context,
    ).loadString('web/play-privacy.txt');
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        content: SelectableText(policy),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<({Version running, Version latest})?> _compareRelease(
    String repository,
    String buildName,
  ) async {
    final client = widget.createClient();
    try {
      final running = Version.parse(buildName);
      final url = Uri.https(
        'api.github.com',
        '/repos/$repository/releases/latest',
      );
      final body = await client.read(url).timeout(const Duration(seconds: 5));
      if (jsonDecode(body) case {'tag_name': final String tag}) {
        final version = Version.parse(tag.replaceFirst(RegExp('^v'), ''));
        if (!version.isPreRelease) {
          // A build number does not change the release.
          return (
            running: running,
            latest: Version(version.major, version.minor, version.patch),
          );
        }
      }
      return null;
    } on Exception {
      // Offline, rate limited or an unrecognized version. Allow a retry.
      return null;
    } finally {
      client.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.buildName;
    final source = Uri.parse(widget.sourceUrl);
    // Both development and tagged builds can be compiled in release mode.
    final tagged = name != null && source.path.endsWith('/releases/tag/v$name');
    return AboutDialog(
      applicationName: name == null ? 'InnerSight' : 'InnerSight v$name',
      applicationVersion: widget.playBuild
          ? 'Google Play build'
          : tagged
          ? 'Release build'
          : 'Development build',
      applicationLegalese: 'Copyright © 2026 Erik Morén',
      children: [
        if (widget.playBuild)
          _link(
            Uri.https('play.google.com', '/store/apps/details', {
              'id': 'com.innersight.innersight_mobile',
            }),
            'Rate InnerSight on Google Play',
          )
        else if (source.pathSegments case [
          final owner,
          final project,
          ...,
        ] when name != null && source.host == 'github.com')
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Semantics(
              liveRegion: true,
              child: _releaseStatus('$owner/$project', name, tagged),
            ),
          ),
        const Text(
          'InnerSight and its card recognition model are available under the MIT License.',
        ),
        _link(source, 'Get the source code'),
        if (widget.playBuild)
          TextButton(
            onPressed: _showPrivacyPolicy,
            child: const Text('Privacy policy'),
          ),
      ],
    );
  }

  Widget _releaseStatus(String repository, String name, bool tagged) {
    return FutureBuilder(
      future: _check,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Text('Checking for updates…');
        }
        if (snapshot.data case (:final running, :final latest)) {
          if (latest > running) {
            return _link(
              Uri.https('github.com', '/$repository/releases/latest'),
              'View new release v$latest',
            );
          }
          if (latest < running) {
            return Text(
              'This build is newer than the latest release (v$latest).',
            );
          }
          return Text(
            tagged
                ? 'You’re on the latest release.'
                : 'The latest release is v$latest.',
          );
        }
        final failed = snapshot.connectionState == ConnectionState.done;
        return Column(
          children: [
            if (failed) const Text('Couldn’t check for updates.'),
            TextButton(
              onPressed: () => setState(() {
                _check = _compareRelease(repository, name);
              }),
              child: Text(failed ? 'Try again' : 'Check for updates'),
            ),
          ],
        );
      },
    );
  }

  Widget _link(Uri url, String label) => Link(
    uri: url,
    target: LinkTarget.blank,
    builder: (context, followLink) =>
        TextButton(onPressed: followLink, child: Text(label)),
  );
}
