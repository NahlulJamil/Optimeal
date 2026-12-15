import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_widgets.dart';

/// Profile → About (Figma "About").
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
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
                  tooltip: 'Kembali',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
            const Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(24, 16, 24, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Optimeal', style: AppTextStyles.heading),
                    SizedBox(height: 8),
                    Text(
                      'Kelola Makanan dengan Cerdas, Tanpa Terbuang',
                      style: AppTextStyles.body,
                    ),
                    SizedBox(height: 24),
                    Text(
                      'Tentang Optimeal',
                      style: TextStyle(
                        fontFamily: AppTextStyles.uiFont,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 14),
                    Text(
                      'Optimeal adalah aplikasi pengelolaan makanan berbasis AI '
                      'yang membantu rumah tangga, mahasiswa, dan usaha kuliner '
                      'mengurangi makanan terbuang. Dengan mencatat kondisi '
                      'bahan, memperkirakan masa simpan, dan merekomendasikan '
                      'resep kreatif dari bahan yang sudah ada, Optimeal '
                      'membuat hidup berkelanjutan jadi lebih mudah dan '
                      'hemat.',
                      style: AppTextStyles.body,
                    ),
                    SizedBox(height: 24),
                    Text(
                      'Fitur',
                      style: TextStyle(
                        fontFamily: AppTextStyles.uiFont,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 14),
                    _FeatureBullet(
                      'Pencatatan Stok Cerdas - Catat bahan di pantry dan '
                      'kulkas dalam satu tempat.',
                    ),
                    SizedBox(height: 8),
                    _FeatureBullet(
                      'Estimasi Masa Simpan AI - Dapatkan pengingat tepat '
                      'waktu sebelum bahanmu terbuang.',
                    ),
                    SizedBox(height: 8),
                    _FeatureBullet(
                      'Resep Tanpa Sisa - Temukan resep yang sesuai dengan '
                      'bahan yang perlu dipakai lebih dulu.',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureBullet extends StatelessWidget {
  const _FeatureBullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 8, right: 10),
          child: Text('•', style: AppTextStyles.body),
        ),
        Expanded(
          child: Text(text, style: AppTextStyles.body.copyWith(fontSize: 14)),
        ),
      ],
    );
  }
}
