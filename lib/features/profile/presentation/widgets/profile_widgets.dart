import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../application/profile_photo_providers.dart';
import '../../data/profile_repository.dart';

/// Shared circular avatar for Profile Hub and Profile Details.
///
/// Shows the photo saved on this device (PRD v1.18) first, then Firebase's
/// `photoURL` (e.g. Google sign-in), then the user's initials (PRD §3.7).
/// With [onEdit], a camera badge (Figma "profile") opens the photo options.
class ProfileAvatar extends ConsumerWidget {
  const ProfileAvatar({
    super.key,
    required this.user,
    this.size = 97,
    this.onEdit,
  });

  final ProfileUser? user;
  final double size;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final localPhoto = ref.watch(profilePhotoProvider).value;
    final photoUrl = user?.photoUrl;
    final Widget picture;
    if (localPhoto != null) {
      picture = Image.memory(
        localPhoto,
        key: const Key('profile-avatar-local-photo'),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _Initials(name: user?.name),
      );
    } else if (photoUrl != null) {
      picture = Image.network(
        photoUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _Initials(name: user?.name),
      );
    } else {
      picture = _Initials(name: user?.name);
    }

    final avatar = Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        shape: BoxShape.circle,
      ),
      child: picture,
    );
    final onEdit = this.onEdit;
    if (onEdit == null) return avatar;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          Positioned(
            right: 0,
            bottom: 2,
            child: Material(
              color: AppColors.surface,
              shape: const CircleBorder(
                side: BorderSide(color: AppColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onEdit,
                child: Tooltip(
                  message: 'Change profile photo',
                  child: SizedBox(
                    width: 30,
                    height: 30,
                    child: Icon(
                      Icons.photo_camera,
                      size: 16,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Initials extends StatelessWidget {
  const _Initials({required this.name});

  final String? name;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        _initials(name),
        style: const TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w700,
          color: AppColors.primary,
        ),
      ),
    );
  }

  static String _initials(String? name) {
    final words = (name ?? '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return 'O';
    return words.take(2).map((w) => w[0].toUpperCase()).join();
  }
}

/// Logout action button on Profile Hub, styled with the same soft-danger
/// palette (`AppColors.dangerSoft` + `AppColors.danger`) as `ExpiringBanner`
/// on Home.
class LogoutRowButton extends StatelessWidget {
  const LogoutRowButton({super.key, required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(16),
        boxShadow: menuRowShadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: const Row(
              children: [
                Icon(Icons.logout, size: 23, color: AppColors.danger),
                SizedBox(width: 18),
                Expanded(
                  child: Text(
                    'Logout',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.danger,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
