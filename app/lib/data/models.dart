// What the Worker answers (src/worker/api.ts; the web app's types are in src/app/api.ts). Each
// model reads the JSON the server sends; the data cache keeps that JSON itself on the phone, so a
// model never needs to write it back.

import 'dart:typed_data';

import '../core/alerts.dart';
import '../core/entry_rules.dart';
import '../core/types.dart';

typedef Json = Map<String, dynamic>;

/// A photo as the Worker shows it. [url] is null until its file is uploaded.
class PhotoView {
  const PhotoView({
    required this.id,
    required this.entryId,
    required this.takenAt,
    required this.position,
    required this.width,
    required this.height,
    required this.uploadedAt,
    required this.url,
    this.bytes,
  });

  factory PhotoView.fromJson(Json j) => PhotoView(
    id: j['id'] as String,
    entryId: j['entryId'] as String,
    takenAt: j['takenAt'] as int,
    position: j['position'] as int,
    width: j['width'] as int,
    height: j['height'] as int,
    uploadedAt: j['uploadedAt'] as int?,
    url: j['url'] as String?,
  );

  final String id;
  final String entryId;
  final int takenAt;
  final int position;
  final int width;
  final int height;
  final int? uploadedAt;

  /// A path on the server (`/api/photos/{id}`), fetched with the session token.
  final String? url;

  /// The JPEG itself, for a photo taken on this phone that the screens draw before (or without)
  /// the server. Never from the server's answer.
  final Uint8List? bytes;

  PhotoView withBytes(Uint8List bytes) => PhotoView(
    id: id,
    entryId: entryId,
    takenAt: takenAt,
    position: position,
    width: width,
    height: height,
    uploadedAt: uploadedAt,
    url: url,
    bytes: bytes,
  );
}

/// An entry in a day, with what src/core derived for it on the server.
class DayEntryView implements TimedEntry {
  const DayEntryView({
    required this.id,
    required this.startedAt,
    required this.tz,
    required this.day,
    required this.note,
    required this.createdAt,
    required this.name,
    required this.gapMs,
    required this.duringTheNight,
    required this.photos,
  });

  factory DayEntryView.fromJson(Json j) => DayEntryView(
    id: j['id'] as String,
    startedAt: j['startedAt'] as int,
    tz: j['tz'] as String,
    day: j['day'] as String,
    note: j['note'] as String?,
    createdAt: j['createdAt'] as int,
    name: entryNameFromLabel(j['name'] as String),
    gapMs: j['gapMs'] as int?,
    duringTheNight: j['duringTheNight'] as bool,
    photos: [
      for (final p in j['photos'] as List<dynamic>)
        PhotoView.fromJson(p as Json),
    ],
  );

  @override
  final String id;
  @override
  final int startedAt;
  @override
  final String tz;

  /// The day key, `YYYY-MM-DD`.
  final String day;
  final String? note;
  final int createdAt;
  final EntryName name;
  final int? gapMs;
  final bool duringTheNight;
  final List<PhotoView> photos;
}

/// How and when a day was closed.
typedef DayClose = ({int closedAt, ClosedBy closedBy});

class DayView {
  const DayView({
    required this.day,
    required this.closed,
    required this.entries,
  });

  factory DayView.fromJson(Json j) {
    final closed = j['closed'] as Json?;
    return DayView(
      day: j['day'] as String,
      closed: closed == null
          ? null
          : (
              closedAt: closed['closedAt'] as int,
              closedBy: ClosedBy.values.byName(closed['closedBy'] as String),
            ),
      entries: [
        for (final e in j['entries'] as List<dynamic>)
          DayEntryView.fromJson(e as Json),
      ],
    );
  }

  final String day;
  final DayClose? closed;
  final List<DayEntryView> entries;
}

class SettingsView {
  const SettingsView({
    required this.tz,
    required this.dayCutoffMinutes,
    required this.alerts,
  });

  factory SettingsView.fromJson(Json j) => SettingsView(
    tz: j['tz'] as String?,
    dayCutoffMinutes: j['dayCutoffMinutes'] as int,
    alerts: alertsFrom(j['alerts']),
  );

  final String? tz;
  final int dayCutoffMinutes;

  /// Settings › My rhythm's nudge settings (ADR 0027); defaults for anything missing.
  final AlertSettings alerts;
}

/// Who is signed in, for the Account sheet (ADR 0027). The name is Google's, if any.
class AccountView {
  const AccountView({required this.email, required this.name});

  factory AccountView.fromJson(Json j) =>
      AccountView(email: j['email'] as String, name: j['name'] as String?);

  final String email;
  final String? name;
}

/// The entry name the server sends, by its label ("Breakfast", "Morning snack").
EntryName entryNameFromLabel(String label) =>
    EntryName.values.firstWhere((n) => n.label == label);

/// One alarm's run as Today reads it (`PUT /api/runs/{id}` / `GET /api/runs`).
class DayRun {
  const DayRun({
    required this.id,
    required this.day,
    required this.updatedAt,
    required this.body,
  });

  final String id;
  final String day;
  final int updatedAt;

  /// `RunBody` (src/core/routines.ts).
  final Map<String, Object?> body;

  static DayRun? fromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final day = value['day'];
    final updatedAt = value['updatedAt'];
    final body = value['body'];
    if (id is! String || day is! String || updatedAt is! int || body is! Map) {
      return null;
    }
    return DayRun(
      id: id,
      day: day,
      updatedAt: updatedAt,
      body: body.cast<String, Object?>(),
    );
  }

  String? get kind => body['kind'] as String?;

  /// Deleted by the user: only its mark is left (`DeletedRun` in src/core/routines.ts, ADR 0040).
  bool get deleted => body['deleted'] == true;

  /// The mark that replaces this run once it is deleted, at [now].
  DayRun asDeleted(int now) => DayRun(
    id: id,
    day: day,
    updatedAt: now,
    body: {
      'kind': kind,
      if (body['commitmentId'] case final String id) 'commitmentId': id,
      'deleted': true,
    },
  );
}
