// The app's client for the Worker's data routes (src/worker/api.ts), the Dart twin of the web
// app's src/app/api.ts. Every call carries the session token as a bearer header (ADR 0029). One
// rule: a 401 throws [SignedOutException], and tells [onSignedOut], so the app goes back to
// sign-in. Reads answer raw JSON, which the data cache keeps on the phone (./data_cache.dart).

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../core/alerts.dart';
import '../core/routines.dart';
import 'outbox.dart';

/// The session ended or never started: sign in again.
class SignedOutException implements Exception {
  const SignedOutException();

  @override
  String toString() => 'SignedOutException';
}

/// Any other answer that is not 2xx; [status] 0 when the request never got an answer.
class ApiException implements Exception {
  const ApiException(this.status);

  final int status;

  /// No answer at all: no signal, or the server unreachable.
  bool get offline => status == 0;

  @override
  String toString() => 'ApiException($status)';
}

class AnkrApi implements OutboxTransport {
  AnkrApi({
    required http.Client client,
    required this.baseUrl,
    required this._token,
    this.onSignedOut,
  }) : _http = client;

  final http.Client _http;
  final Uri baseUrl;
  final Future<String?> Function() _token;

  /// Called once per 401, before the [SignedOutException] is thrown.
  void Function()? onSignedOut;

  Future<http.Response> _send(
    String method,
    String path, {
    Object? json,
    Uint8List? jpeg,
  }) async {
    final token = await _token();
    if (token == null) {
      onSignedOut?.call();
      throw const SignedOutException();
    }
    final request = http.Request(method, baseUrl.resolve(path))
      ..headers['authorization'] = 'Bearer $token';
    if (json != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(json);
    } else if (jpeg != null) {
      request.headers['content-type'] = 'image/jpeg';
      request.bodyBytes = jpeg;
    }
    final http.Response answer;
    try {
      answer = await http.Response.fromStream(await _http.send(request));
    } on Exception {
      throw const ApiException(0);
    }
    if (answer.statusCode == 401) {
      onSignedOut?.call();
      throw const SignedOutException();
    }
    if (answer.statusCode < 200 || answer.statusCode >= 300) {
      throw ApiException(answer.statusCode);
    }
    return answer;
  }

  /// A GET whose answer is bytes (a photo).
  Future<Uint8List> getBytes(String path) async =>
      (await _send('GET', path)).bodyBytes;

  /// A GET whose answer is JSON.
  Future<Object?> getJson(String path) async =>
      jsonDecode((await _send('GET', path)).body);

  // --- Data ------------------------------------------------------------------------------------

  /// Creates an entry; the same id again is the same entry (ADR 0010).
  @override
  Future<void> putEntry(
    String id, {
    required int startedAt,
    required String tz,
    String? note,
  }) => _send(
    'PUT',
    '/api/entries/$id',
    json: {'startedAt': startedAt, 'tz': tz, 'note': note},
  );

  /// Replaces an entry's note; null takes it away (ADR 0040).
  @override
  Future<void> putNote(String entryId, String? note) =>
      _send('PUT', '/api/entries/$entryId/note', json: {'note': note});

  /// Deletes an entry and its photos for good; one already gone is fine (ADR 0040).
  @override
  Future<void> deleteEntry(String id) => _send('DELETE', '/api/entries/$id');

  /// Uploads one prepared JPEG to an entry; the same photo id again is the same photo.
  @override
  Future<void> putPhoto(
    String entryId,
    String photoId, {
    required int takenAt,
    required Uint8List jpeg,
  }) => _send(
    'PUT',
    '/api/entries/$entryId/photos/$photoId?takenAt=$takenAt',
    jpeg: jpeg,
  );

  /// Going to bed.
  @override
  Future<void> closeDay(String day) => _send('POST', '/api/days/$day/close');

  Future<void> putSettings({
    required String tz,
    required int dayCutoffMinutes,
  }) => _send(
    'PUT',
    '/api/settings',
    json: {'tz': tz, 'dayCutoffMinutes': dayCutoffMinutes},
  );

  /// Saves the nudge settings (ADR 0027).
  Future<void> putAlerts(AlertSettings alerts) =>
      _send('PUT', '/api/alerts', json: alerts.toJson());

  /// Saves the wake alarm and commitments (ADR 0031).
  @override
  Future<void> putRoutines(Routines routines) =>
      _send('PUT', '/api/routines', json: routines.toJson());

  /// Saves one alarm's morning; an older copy than the server's changes nothing.
  @override
  Future<void> putRun(
    String id, {
    required String day,
    required int updatedAt,
    required Map<String, Object?> body,
  }) => _send(
    'PUT',
    '/api/runs/$id',
    json: {'day': day, 'updatedAt': updatedAt, 'body': body},
  );

  /// Export my data (ADR 0020): the zip and the name the server gives it.
  Future<({String name, Uint8List bytes})> exportData() async {
    final answer = await _send('GET', '/api/account/export');
    final named = RegExp(r'filename="([^"]+)"')
        .firstMatch(answer.headers['content-disposition'] ?? '');
    return (
      name: named?.group(1) ?? 'ankr-export.zip',
      bytes: answer.bodyBytes,
    );
  }

  /// Delete account: every entry, photo, setting, passkey and session on the server.
  Future<void> deleteAccount() =>
      _send('DELETE', '/api/account', json: {'confirm': true});
}
