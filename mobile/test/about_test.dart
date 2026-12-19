import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:innersight_mobile/src/about.dart';
import 'package:url_launcher/link.dart';

const _repository = 'https://github.com/morre95/InnerSight';

Future<void> _openAbout(
  WidgetTester tester, {
  String version = '0.1.9',
  bool tagged = true,
  required Future<http.Response> Function(http.Request) respond,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: InnerSightAboutDialog(
        buildName: version,
        sourceUrl: tagged ? '$_repository/releases/tag/v$version' : _repository,
        createClient: () => MockClient(respond),
      ),
    ),
  );
}

Future<void> _check(WidgetTester tester) async {
  await tester.tap(find.text('Check for updates'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Play builds offer rating on the store and the offline privacy policy',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: InnerSightAboutDialog(
            playBuild: true,
            buildName: '0.1.8',
            createClient: () => fail('Play must not request GitHub updates'),
          ),
        ),
      );
      expect(find.text('Google Play build'), findsOneWidget);
      expect(find.text('Check for updates'), findsNothing);
      final link = tester.widget<Link>(
        find.widgetWithText(Link, 'Rate InnerSight on Google Play'),
      );
      expect(
        link.uri?.queryParameters['id'],
        'com.innersight.innersight_mobile',
      );
      await tester.tap(find.text('Privacy policy'));
      await tester.pumpAndSettle();
      expect(find.textContaining('contact@morencv.se'), findsOneWidget);
    },
  );

  testWidgets(
    'only checks GitHub when asked and identifies a matching release',
    (tester) async {
      final requests = <http.Request>[];
      await _openAbout(
        tester,
        respond: (request) async {
          requests.add(request);
          return http.Response('{"tag_name":"v0.1.9"}', 200);
        },
      );
      expect(requests, isEmpty);
      expect(find.text('InnerSight v0.1.9'), findsOneWidget);
      expect(find.text('Release build'), findsOneWidget);

      await _check(tester);

      expect(requests.single.method, 'GET');
      expect(
        requests.single.url.toString(),
        'https://api.github.com/repos/morre95/InnerSight/releases/latest',
      );
      expect(find.text('You’re on the latest release.'), findsOneWidget);
    },
  );

  testWidgets('offers the newer release without changing the running version', (
    tester,
  ) async {
    await _openAbout(
      tester,
      respond: (_) async => http.Response('{"tag_name":"v0.1.10"}', 200),
    );
    await _check(tester);

    expect(find.text('InnerSight v0.1.9'), findsOneWidget);
    final link = find.widgetWithText(Link, 'View new release v0.1.10');
    expect(
      tester.widget<Link>(link).uri.toString(),
      '$_repository/releases/latest',
    );
    expect(find.text('Get the source code'), findsOneWidget);
  });

  testWidgets('a development build can share a version with a release', (
    tester,
  ) async {
    await _openAbout(
      tester,
      tagged: false,
      respond: (_) async => http.Response('{"tag_name":"v0.1.9"}', 200),
    );
    await _check(tester);

    expect(find.text('Development build'), findsOneWidget);
    expect(find.text('The latest release is v0.1.9.'), findsOneWidget);
  });

  testWidgets('does not suggest downgrading a newer build', (tester) async {
    await _openAbout(
      tester,
      version: '0.2.0',
      tagged: false,
      respond: (_) async => http.Response('{"tag_name":"v0.1.10"}', 200),
    );
    await _check(tester);

    expect(
      find.textContaining('newer than the latest release'),
      findsOneWidget,
    );
    expect(find.textContaining('View new release'), findsNothing);
  });

  testWidgets(
    'times out and lets the player retry without losing the version',
    (tester) async {
      var attempts = 0;
      await _openAbout(
        tester,
        respond: (_) async {
          if (++attempts == 1) return Completer<http.Response>().future;
          return http.Response('{"tag_name":"v0.1.9"}', 200);
        },
      );
      await _check(tester);
      expect(find.text('Checking for updates…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text('Couldn’t check for updates.'), findsOneWidget);
      expect(find.text('InnerSight v0.1.9'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('You’re on the latest release.'), findsOneWidget);
    },
  );

  for (final (status, body) in [
    (403, '{}'),
    (200, '{"tag_name":"unrecognized"}'),
    (200, '{"tag_name":"v0.2.0-beta"}'),
  ]) {
    testWidgets('reports a failed check for $status $body', (tester) async {
      await _openAbout(
        tester,
        respond: (_) async => http.Response(body, status),
      );
      await _check(tester);
      expect(find.text('Couldn’t check for updates.'), findsOneWidget);
      expect(find.text('View licenses'), findsOneWidget);
    });
  }
}
