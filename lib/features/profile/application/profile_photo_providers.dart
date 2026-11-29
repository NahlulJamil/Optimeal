import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/config/app_config.dart';
import '../data/profile_photo_store.dart';
import 'profile_providers.dart';

final profilePhotoStoreProvider = Provider<ProfilePhotoStore>(
  (ref) =>
      AppConfig.useMock ? MemoryProfilePhotoStore() : FileProfilePhotoStore(),
);

/// Where a new profile photo comes from.
enum ProfilePhotoSource { gallery, camera }

/// Opens the gallery or the camera and returns a small JPEG, or `null` when
/// the user cancels. Overridden in tests.
typedef ProfilePhotoPicker = Future<Uint8List?> Function(
  ProfilePhotoSource source,
);

final profilePhotoPickerProvider = Provider<ProfilePhotoPicker>((ref) {
  final picker = ImagePicker();
  return (source) async {
    // image_picker resizes and re-encodes, so the saved file stays small
    // (an avatar is shown at most ~100 dp wide).
    final file = await picker.pickImage(
      source: source == ProfilePhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      preferredCameraDevice: CameraDevice.front,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
    );
    return file?.readAsBytes();
  };
});

/// The signed-in user's profile photo saved on this device (PRD v1.18), or
/// `null` when there is none. Changing it needs no connection.
class ProfilePhotoController extends AsyncNotifier<Uint8List?> {
  ProfilePhotoStore get _store => ref.read(profilePhotoStoreProvider);

  String? get _uid => ref.read(profileUserProvider)?.uid;

  @override
  Future<Uint8List?> build() async {
    ref.watch(profilePhotoStoreProvider);
    final uid = ref.watch(profileUserProvider.select((u) => u?.uid));
    if (uid == null) return null;
    try {
      return await _store.load(uid);
    } on Object catch (error) {
      // A missing photo is not an error: the avatar falls back to initials.
      debugPrint('Profile photo unavailable: $error');
      return null;
    }
  }

  Future<void> setPhoto(Uint8List bytes) async {
    final uid = _uid;
    if (uid == null) return;
    await _store.save(uid, bytes);
    state = AsyncData(bytes);
  }

  Future<void> remove() async {
    final uid = _uid;
    if (uid == null) return;
    await _store.delete(uid);
    state = const AsyncData(null);
  }
}

final profilePhotoProvider =
    AsyncNotifierProvider<ProfilePhotoController, Uint8List?>(
      ProfilePhotoController.new,
    );
