import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Stores the profile photo on the device only (PRD §3.7, §6.7, v1.18).
///
/// Like food photos, nothing is uploaded: the app has no Cloud Storage
/// (PRD §5.6). There is one photo per account, so it does not follow the user
/// to another device, and every photo is removed on logout.
abstract class ProfilePhotoStore {
  /// The saved photo for [uid], or `null` when this device has none.
  Future<Uint8List?> load(String uid);

  Future<void> save(String uid, Uint8List bytes);

  Future<void> delete(String uid);

  /// Removes every saved profile photo (called on logout).
  Future<void> clear();
}

/// `<app documents>/profile_photo/<uid>.jpg`.
class FileProfilePhotoStore implements ProfilePhotoStore {
  FileProfilePhotoStore({Future<Directory> Function()? baseDir})
    : _baseDir = baseDir ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _baseDir;

  Future<Directory> _dir() async =>
      Directory('${(await _baseDir()).path}/profile_photo');

  Future<File> _fileFor(String uid) async {
    final key = uid.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return File('${(await _dir()).path}/$key.jpg');
  }

  @override
  Future<Uint8List?> load(String uid) async {
    final file = await _fileFor(uid);
    return await file.exists() ? file.readAsBytes() : null;
  }

  @override
  Future<void> save(String uid, Uint8List bytes) async {
    final file = await _fileFor(uid);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  }

  @override
  Future<void> delete(String uid) async {
    final file = await _fileFor(uid);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> clear() async {
    final dir = await _dir();
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}

/// In-memory store for mock mode and tests.
class MemoryProfilePhotoStore implements ProfilePhotoStore {
  final Map<String, Uint8List> photos = {};

  @override
  Future<Uint8List?> load(String uid) async => photos[uid];

  @override
  Future<void> save(String uid, Uint8List bytes) async => photos[uid] = bytes;

  @override
  Future<void> delete(String uid) async => photos.remove(uid);

  @override
  Future<void> clear() async => photos.clear();
}
