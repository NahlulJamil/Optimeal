import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../recipes/presentation/recipes_screen.dart';
import '../application/menu_providers.dart';
import 'my_menus_view.dart';

/// Tab Menu (PRD §3.10): Menu Saya dan Ide Menu (resep AI).
class MenuScreen extends ConsumerWidget {
  const MenuScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final section = ref.watch(menuSectionProvider);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
              child: Row(
                children: [
                  _SectionTab(MenuSection.mine, 'Menu Saya', section),
                  _SectionTab(MenuSection.ideas, 'Ide Menu', section),
                ],
              ),
            ),
            Expanded(
              child: switch (section) {
                MenuSection.mine => const MyMenusView(),
                MenuSection.ideas => const RecipesScreen(),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTab extends ConsumerWidget {
  const _SectionTab(this.value, this.label, this.current);

  final MenuSection value;
  final String label;
  final MenuSection current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = value == current;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? AppColors.primary : AppColors.primarySoft,
          borderRadius: BorderRadius.horizontal(
            left: Radius.circular(value == MenuSection.mine ? 12 : 0),
            right: Radius.circular(value == MenuSection.ideas ? 12 : 0),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => ref.read(menuSectionProvider.notifier).select(value),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: selected ? AppColors.surface : AppColors.primary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
