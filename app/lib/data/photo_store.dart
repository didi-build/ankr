// The photos the screens draw (GET /api/photos/{id}, with the session token). A photo never
// changes once uploaded, so each is fetched once and kept: in memory for the screens in view, and
// as a file on the phone, so a cold open with no signal still shows yesterday's meals. The web
// leans on the browser's HTTP cache for the same thing.

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Where photo files outlive the app (a folder on the phone, memory in tests).
abstract interface class PhotoFiles {
  Future<Uint8List?> read(String id);
  Future<void> write(String id, Uint8List bytes);

  /// A photo not kept is fine.
  Future<void> remove(String id);
  Future<void> clear();
}

class MemoryPhotoFiles implements PhotoFiles {
  final files = <String, Uint8List>{};

  @override
  Future<Uint8List?> read(String id) async => files[id];

  @override
  Future<void> write(String id, Uint8List bytes) async => files[id] = bytes;

  @override
  Future<void> remove(String id) async => files.remove(id);

  @override
  Future<void> clear() async => files.clear();
}

/// One file per photo in [dir], named by its id.
class DirPhotoFiles implements PhotoFiles {
  DirPhotoFiles(this.dir);

  final Directory dir;

  /// Ids are uuids; anything else never reaches the file system.
  File? _file(String id) => RegExp(r'^[A-Za-z0-9-]{1,64}$').hasMatch(id)
      ? File('${dir.path}/$id.jpg')
      : null;

  @override
  Future<Uint8List?> read(String id) async {
    final file = _file(id);
    if (file == null || !await file.exists()) return null;
    return file.readAsBytes();
  }

  @override
  Future<void> write(String id, Uint8List bytes) async {
    final file = _file(id);
    if (file == null) return;
    await dir.create(recursive: true);
    // Written aside, then moved in, so a half-written file is never read as a photo.
    final part = File('${file.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(file.path);
  }

  @override
  Future<void> remove(String id) async {
    final file = _file(id);
    if (file != null && await file.exists()) await file.delete();
  }

  @override
  Future<void> clear() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}

class PhotoStore {
  PhotoStore({required this._fetch, PhotoFiles? files, this.keep = 80})
    : _files = files ?? MemoryPhotoFiles();

  /// Asks the server for a photo's bytes, by its path (`/api/photos/{id}`).
  final Future<Uint8List> Function(String url) _fetch;
  final PhotoFiles _files;

  /// How many photos stay in memory (most recently used).
  final int keep;

  /// Insertion-ordered (a LinkedHashMap): most recently used last.
  final _memory = <String, Uint8List>{};
  final _inFlight = <String, Future<Uint8List>>{};

  /// Bumped by [clear], so a photo on its way for the last account is dropped.
  int _generation = 0;

  /// The photo, if it is in memory: lets a screen draw it on its first frame.
  Uint8List? peek(String id) {
    final bytes = _memory.remove(id);
    if (bytes != null) _memory[id] = bytes;
    return bytes;
  }

  /// The photo: from memory, else the phone, else the server (then kept on the phone). The same
  /// object every time while it stays in memory, so the image cache keeps its decoded picture.
  Future<Uint8List> bytes(String id, String url) {
    final held = peek(id);
    if (held != null) return SynchronousFuture(held);
    // The callback must not return the removed future: whenComplete would wait on itself.
    return _inFlight[id] ??= _load(id, url).whenComplete(() {
      _inFlight.remove(id);
    });
  }

  Future<Uint8List> _load(String id, String url) async {
    final generation = _generation;
    var bytes = await _readFile(id);
    final fromServer = bytes == null;
    bytes ??= await _fetch(url);
    if (generation != _generation) return bytes;
    _remember(id, bytes);
    if (fromServer) unawaited(_writeFile(id, bytes));
    return bytes;
  }

  /// Loads [photos] (id, url) in the background, so the screens that show them next draw them
  /// at once. Failures are left for the screens.
  void prefetch(Iterable<(String, String)> photos) {
    for (final (id, url) in photos) {
      if (peek(id) == null) bytes(id, url).ignore();
    }
  }

  /// Drops photos of a deleted log (ADR 0040), from memory and the phone.
  Future<void> forget(Iterable<String> ids) async {
    for (final id in ids) {
      _memory.remove(id);
      try {
        await _files.remove(id);
      } on Object {
        // Goes with the rest at sign-out.
      }
    }
  }

  void _remember(String id, Uint8List bytes) {
    _memory
      ..remove(id)
      ..[id] = bytes;
    while (_memory.length > keep) {
      _memory.remove(_memory.keys.first);
    }
  }

  Future<Uint8List?> _readFile(String id) async {
    try {
      return await _files.read(id);
    } on Object {
      return null;
    }
  }

  Future<void> _writeFile(String id, Uint8List bytes) async {
    try {
      await _files.write(id, bytes);
    } on Object {
      // The phone's copy is a convenience: the screen already has the photo.
    }
  }

  /// Forgets every photo, on the phone too (signed out, account deleted).
  Future<void> clear() async {
    _generation += 1;
    _memory.clear();
    _inFlight.clear();
    await _files.clear();
  }
}
