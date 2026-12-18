// The server's day plus the logs this phone saved that the server's answer doesn't have yet:
// waiting in the outbox (no signal), or just sent and not yet in a refreshed answer. Today shows
// them at once, with their photos from the phone, so saving feels instant and a log never blinks
// out between the send and the refresh (ADR 0010). Pure.

import '../core/day_rules.dart';
import '../core/entry_rules.dart';
import '../core/types.dart';
import '../data/models.dart';
import '../data/outbox.dart';

DayView withLocalLogs(
  DayView server, {
  required Iterable<OutboxItem> local,
  required String zone,
  required int cutoffMinutes,
}) {
  final known = {for (final e in server.entries) e.id};
  final entries = [
    for (final item in local.whereType<EntryItem>())
      if (!known.contains(item.entryId) &&
          dayFor(
                item.startedAt,
                item.tz.isEmpty ? zone : item.tz,
                cutoffMinutes,
              ) ==
              server.day)
        item,
  ];
  final photos = local.whereType<PhotoItem>().toList();
  final photoBytes = {for (final p in photos) p.photoId: p.jpeg};
  // Nothing of this day on the phone: the server's answer as it is.
  if (entries.isEmpty && !photos.any((p) => known.contains(p.entryId))) {
    return server;
  }

  /// The server's photos, with the phone's bytes for any not uploaded yet, then the phone's own.
  List<PhotoView> photosOf(String entryId, List<PhotoView> stored) {
    final out = [
      for (final p in stored)
        if (p.url == null && photoBytes[p.id] != null)
          p.withBytes(photoBytes[p.id]!)
        else
          p,
    ];
    final ids = {for (final p in stored) p.id};
    for (final p in photos) {
      if (p.entryId != entryId || ids.contains(p.photoId)) continue;
      out.add(
        PhotoView(
          id: p.photoId,
          entryId: entryId,
          takenAt: p.takenAt,
          position: out.length,
          width: 0,
          height: 0,
          uploadedAt: null,
          url: null,
          bytes: p.jpeg,
        ),
      );
    }
    return out;
  }

  final all = <_Timed>[
    for (final e in server.entries)
      _Timed(e.id, e.startedAt, e.tz, e.note, e.createdAt),
    for (final e in entries)
      _Timed(
        e.entryId,
        e.startedAt,
        e.tz.isEmpty ? zone : e.tz,
        e.note,
        e.createdAt,
      ),
  ];
  final closed = server.closed;
  final described = describeDay(
    all,
    closed == null
        ? null
        : ClosedDay(
            userId: '',
            day: server.day,
            closedAt: closed.closedAt,
            closedBy: closed.closedBy,
          ),
    cutoffMinutes,
  );
  final byId = {for (final e in server.entries) e.id: e};
  return DayView(
    day: server.day,
    closed: server.closed,
    entries: [
      for (final item in described)
        DayEntryView(
          id: item.entry.id,
          startedAt: item.entry.startedAt,
          tz: item.entry.tz,
          day: server.day,
          note: item.entry.note,
          createdAt: item.entry.createdAt,
          name: item.name,
          gapMs: item.gapMs,
          duringTheNight: item.duringTheNight,
          photos: photosOf(
            item.entry.id,
            byId[item.entry.id]?.photos ?? const [],
          ),
        ),
    ],
  );
}

class _Timed implements TimedEntry {
  const _Timed(this.id, this.startedAt, this.tz, this.note, this.createdAt);

  @override
  final String id;
  @override
  final int startedAt;
  @override
  final String tz;
  final String? note;
  final int createdAt;
}

/// The entries still waiting on this phone to send: their own request, or a photo of theirs.
Set<String> waitingEntryIds(Iterable<OutboxItem> waiting) => {
  for (final item in waiting)
    if (item case EntryItem(:final entryId) || PhotoItem(:final entryId))
      entryId,
};
