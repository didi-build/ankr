// Changing and deleting what was logged (ADR 0040), from Today and Looking back. A deleted log,
// gym or wake-up leaves the screens at once; for [undoFor] an Undo brings it back, and only then
// does the delete go in the outbox. Leaving the app sends it straight away, so closing Ankr never
// loses it. What My rhythm deletes gets the same Undo (ADR 0041). The value is the notice on screen: what just happened, with or without Undo.

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'models.dart' show DayRun;
import 'outbox.dart';
import 'photo_store.dart';

typedef EditNotice = ({String text, bool canUndo});

class LogEdits extends ValueNotifier<EditNotice?> {
  LogEdits({required this._outbox, required this._photos}) : super(null);

  final Outbox _outbox;
  final PhotoStore _photos;

  /// How long Undo stays.
  static const undoFor = Duration(seconds: 7);

  /// How long a notice without Undo stays.
  static const noticeFor = Duration(seconds: 3);

  Timer? _timer;

  /// The held log's photos, to drop from the phone once its delete can't be undone.
  List<String> _photoIds = const [];

  /// Undoes what [offerUndo] offers; null for a held delete.
  VoidCallback? _putBack;

  /// Replaces a log's note; a blank one takes it away.
  Future<void> saveNote(String entryId, String note) async {
    await settle();
    final text = note.trim();
    await _outbox.saveNote(entryId, text.isEmpty ? null : text);
    _say((text: 'Note saved', canUndo: false), noticeFor);
  }

  /// Deletes a log called [name], with its photos.
  Future<void> deleteEntry(
    String entryId, {
    required String name,
    Iterable<String> photoIds = const [],
  }) async {
    await settle();
    await _outbox.holdDeleteEntry(entryId);
    _photoIds = photoIds.toList();
    _say((text: '$name deleted', canUndo: true), undoFor);
  }

  /// Deletes one alarm's morning, called [name]: that day only. [said] replaces "Gym deleted".
  Future<void> deleteRun(
    DayRun run, {
    required String name,
    String? said,
  }) async {
    await settle();
    await _outbox.holdDeleteRun(run);
    _say((text: said ?? '$name deleted', canUndo: true), undoFor);
  }

  /// Saves [body] as run [runId] of [day], said as [text]; Undo puts [before] back, or takes the
  /// run away when there was none (ADR 0042).
  Future<void> putRun({
    required String runId,
    required String day,
    required Map<String, Object?> body,
    required String text,
    DayRun? before,
  }) async {
    await _outbox.saveRun(runId: runId, day: day, body: body);
    await offerUndo(text, () async {
      if (before != null) {
        await _outbox.saveRun(runId: runId, day: day, body: before.body);
        return;
      }
      await _outbox.holdDeleteRun(
        DayRun(id: runId, day: day, updatedAt: 0, body: body),
      );
      await _outbox.releaseHeld();
    });
  }

  /// Says [text], with nothing to undo.
  void tell(String text) => _say((text: text, canUndo: false), noticeFor);

  /// Offers Undo for a change already made and saved: [undo] puts it back.
  Future<void> offerUndo(String text, VoidCallback undo) async {
    await settle();
    _putBack = undo;
    _say((text: text, canUndo: true), undoFor);
  }

  void undo() {
    final putBack = _putBack;
    _outbox.undoHeld();
    _photoIds = const [];
    _close();
    putBack?.call();
  }

  /// Ends the chance to undo now and sends the delete, if there is one.
  Future<void> settle() async {
    final photoIds = _photoIds;
    _photoIds = const [];
    _close();
    await _outbox.releaseHeld();
    await _photos.forget(photoIds);
  }

  void _say(EditNotice notice, Duration stays) {
    _timer?.cancel();
    value = notice;
    _timer = Timer(stays, () => settle().ignore());
  }

  void _close() {
    _putBack = null;
    _timer?.cancel();
    _timer = null;
    value = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
