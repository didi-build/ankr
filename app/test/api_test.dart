// Unit seam: AnkrApi over a MockClient, and the models reading the Worker's JSON.

import 'dart:convert';
import 'dart:typed_data';

import 'package:ankr/core/entry_rules.dart';
import 'package:ankr/core/types.dart';
import 'package:ankr/data/api.dart';
import 'package:ankr/data/models.dart';
import 'package:ankr/data/queries.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A day as src/worker/api.ts `dayView` sends it.
const _day = {
  'day': '2026-12-18',
  'closed': {'closedAt': 1766100000000, 'closedBy': 'bed'},
  'entries': [
    {
      'id': 'e1',
      'startedAt': 1766040000000,
      'tz': 'America/Toronto',
      'day': '2026-12-18',
      'note': null,
      'createdAt': 1766040001000,
      'name': 'Morning snack',
      'gapMs': null,
      'duringTheNight': false,
      'photos': [
        {
          'id': 'p1',
          'entryId': 'e1',
          'takenAt': 1766040000000,
          'position': 0,
          'width': 1200,
          'height': 1600,
          'uploadedAt': 1766040002000,
          'url': '/api/photos/p1',
        },
      ],
    },
  ],
};

void main() {
  late List<http.Request> requests;
  late int status;
  late Object answer;
  var signedOut = 0;
  String? token = 'tok';

  AnkrApi api({bool offline = false}) => AnkrApi(
    client: MockClient((request) async {
      requests.add(request);
      if (offline) throw http.ClientException('no network');
      return http.Response(jsonEncode(answer), status);
    }),
    baseUrl: Uri.parse('https://ankr.test'),
    token: () async => token,
    onSignedOut: () => signedOut++,
  );

  setUp(() {
    requests = [];
    status = 200;
    answer = _day;
    signedOut = 0;
    token = 'tok';
  });

  test('reads carry the bearer token and decode into models', () async {
    final day = dayQuery(api(), '2026-12-18');
    final view = day.decode(await day.fetch());
    expect(
      requests.single.url.toString(),
      'https://ankr.test/api/days/2026-12-18',
    );
    expect(requests.single.headers['authorization'], 'Bearer tok');
    expect(view.closed?.closedBy, ClosedBy.bed);
    final entry = view.entries.single;
    expect(entry.name, EntryName.morningSnack);
    expect(entry.photos.single.url, '/api/photos/p1');
  });

  test('recent days ask for 28 days up to today', () async {
    answer = {
      'days': [_day],
    };
    final q = recentDaysQuery(api(), '2026-12-18');
    expect(q.key, 'days:2026-11-21:2026-12-18');
    expect(q.decode(await q.fetch()).single.day, '2026-12-18');
    expect(requests.single.url.query, 'from=2026-11-21&to=2026-12-18');
  });

  test('a 401 tells the app and throws SignedOutException', () async {
    status = 401;
    answer = {'error': 'signed_out'};
    await expectLater(
      api().getJson('/api/settings'),
      throwsA(isA<SignedOutException>()),
    );
    expect(signedOut, 1);
  });

  test('no token is signed out without asking the server', () async {
    token = null;
    await expectLater(
      api().closeDay('2026-12-18'),
      throwsA(isA<SignedOutException>()),
    );
    expect(requests, isEmpty);
  });

  test('no answer is offline; other errors keep their status', () async {
    await expectLater(
      api(offline: true).getJson('/api/settings'),
      throwsA(isA<ApiException>().having((e) => e.offline, 'offline', isTrue)),
    );
    status = 503;
    await expectLater(
      api().getJson('/api/settings'),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 503)),
    );
  });

  test('writes send what the Worker reads', () async {
    answer = {};
    final client = api();
    await client.putEntry('e1', startedAt: 5, tz: 'UTC', note: 'hi');
    await client.putPhoto(
      'e1',
      'p1',
      takenAt: 6,
      jpeg: Uint8List.fromList([1, 2]),
    );
    expect(requests[0].method, 'PUT');
    expect(jsonDecode(requests[0].body), {
      'startedAt': 5,
      'tz': 'UTC',
      'note': 'hi',
    });
    expect(requests[1].url.path, '/api/entries/e1/photos/p1');
    expect(requests[1].url.query, 'takenAt=6');
    expect(requests[1].headers['content-type'], 'image/jpeg');
    expect(requests[1].bodyBytes, [1, 2]);
  });

  test('settings and account decode', () {
    final s = SettingsView.fromJson({
      'tz': null,
      'dayCutoffMinutes': 240,
      'alerts': {'nudgesOn': false},
    });
    expect(s.dayCutoffMinutes, 240);
    expect(s.alerts.nudgesOn, isFalse);
    expect(
      s.alerts.nudgeAfterMinutes,
      180,
      reason: 'missing fields take the defaults',
    );
    final a = AccountView.fromJson({
      'email': 'a@b.c',
      'name': null,
      'pictureUrl': null,
    });
    expect(a.email, 'a@b.c');
  });
}
