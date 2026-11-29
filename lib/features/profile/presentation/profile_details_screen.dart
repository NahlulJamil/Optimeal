import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/connectivity/offline_error.dart';
import '../../../core/connectivity/online_status.dart';
import '../../../core/connectivity/sync_status.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/domain/auth_validation.dart';
import '../../auth/presentation/widgets/auth_scaffold.dart';
import '../application/profile_photo_providers.dart';
import '../application/profile_providers.dart';
import 'widgets/profile_widgets.dart';

/// Profile → Profile Details (Figma "Profile Details").
class ProfileDetailsScreen extends ConsumerStatefulWidget {
  const ProfileDetailsScreen({super.key});

  @override
  ConsumerState<ProfileDetailsScreen> createState() =>
      _ProfileDetailsScreenState();
}

class _ProfileDetailsScreenState extends ConsumerState<ProfileDetailsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _displayName;
  late final TextEditingController _fullName;
  late final TextEditingController _email;

  bool _saving = false;
  bool _changingPhoto = false;
  bool _dirty = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = ref.read(profileUserProvider);
    _displayName = TextEditingController(text: user?.name ?? '');
    _fullName = TextEditingController(text: user?.fullName ?? '');
    _email = TextEditingController(text: user?.email ?? '');
  }

  void _syncFromProfile(ProfileUser? loaded) {
    if (loaded == null || _dirty) return;
    _displayName.text = loaded.name;
    _fullName.text = loaded.fullName ?? '';
    _email.text = loaded.email;
  }

  @override
  void dispose() {
    _displayName.dispose();
    _fullName.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (ref.read(writeBlockedProvider)) {
      setState(() => _error = offlineActionMessage);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ref
          .read(profileControllerProvider.notifier)
          .saveDetails(
            displayName: _displayName.text,
            fullName: _fullName.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Profile details saved.')));
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = isOfflineError(error)
              ? offlineActionMessage
              : 'Could not save your profile. Please try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Profile photo options (PRD v1.18). The photo stays on this device, so
  /// this also works offline.
  Future<void> _changePhoto() async {
    if (_changingPhoto) return;
    final hasPhoto = ref.read(profilePhotoProvider).value != null;
    final choice = await showModalBottomSheet<_PhotoAction>(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.of(context).pop(_PhotoAction.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.of(context).pop(_PhotoAction.camera),
            ),
            if (hasPhoto)
              ListTile(
                leading: const Icon(
                  Icons.delete_outline,
                  color: AppColors.danger,
                ),
                title: const Text(
                  'Remove photo',
                  style: TextStyle(color: AppColors.danger),
                ),
                onTap: () => Navigator.of(context).pop(_PhotoAction.remove),
              ),
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 4, 24, 16),
              child: Text(
                'Your photo is saved on this device only.',
                style: AppTextStyles.helper,
              ),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;

    setState(() => _changingPhoto = true);
    final photos = ref.read(profilePhotoProvider.notifier);
    try {
      if (choice == _PhotoAction.remove) {
        await photos.remove();
        _showMessage('Profile photo removed.');
        return;
      }
      final bytes = await ref.read(profilePhotoPickerProvider)(
        choice == _PhotoAction.camera
            ? ProfilePhotoSource.camera
            : ProfilePhotoSource.gallery,
      );
      if (bytes == null) return;
      await photos.setPhoto(bytes);
      _showMessage('Profile photo updated.');
    } catch (_) {
      _showMessage(
        choice == _PhotoAction.camera
            ? 'Could not open the camera.'
            : 'Could not update your profile photo.',
      );
    } finally {
      if (mounted) setState(() => _changingPhoto = false);
    }
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<ProfileUser?>>(profileControllerProvider, (_, next) {
      if (mounted && next.hasValue) {
        setState(() => _syncFromProfile(next.value));
      }
    });
    final user = ref.watch(profileUserProvider);
    final canWrite = !ref.watch(writeBlockedProvider);
    final busy = _saving;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: CircleIconButton(
                  icon: Icons.arrow_back,
                  tooltip: 'Back',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  24,
                  8,
                  24,
                  32 + MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: ProfileAvatar(user: user, onEdit: _changePhoto),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        user?.name ?? 'Optimeal user',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 22),
                      if (_error != null) AuthErrorBanner(message: _error!),
                      AuthTextField(
                        label: 'Display Name',
                        hint: 'Sarah',
                        controller: _displayName,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.words,
                        validator: validateName,
                        enabled: canWrite && !busy,
                        onChanged: (_) => _dirty = true,
                      ),
                      const SizedBox(height: 16),
                      AuthTextField(
                        label: 'Full Name',
                        hint: 'Sarah Amalia',
                        controller: _fullName,
                        textInputAction: TextInputAction.done,
                        textCapitalization: TextCapitalization.words,
                        enabled: canWrite && !busy,
                        onChanged: (_) => _dirty = true,
                      ),
                      const SizedBox(height: 16),
                      AuthTextField(
                        label: 'Email',
                        controller: _email,
                        enabled: false,
                      ),
                      const SizedBox(height: 28),
                      AuthSubmitButton(
                        label: 'Save',
                        busy: _saving,
                        onPressed: canWrite ? _save : null,
                      ),
                      if (!canWrite)
                        const OfflineHint(
                          'Saving profile details needs an internet connection.',
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _PhotoAction { gallery, camera, remove }
