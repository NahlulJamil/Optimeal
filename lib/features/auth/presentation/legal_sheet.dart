import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Isi ringkas Syarat & Ketentuan (PRD §3.1, v1.10).
///
/// Ditampilkan di bottom sheet agar tautan pada checkbox persetujuan tidak
/// menuju halaman kosong. Teks sengaja ringkas dan faktual.
const String kTermsBody =
    'Optimeal membantumu mencatat bahan di pantry, memperkirakan '
    'masa simpannya, dan mendapatkan ide resep.\n\n'
    '1. Kamu perlu akun untuk memakai Optimeal. Rahasiakan kata sandimu; kamu '
    'bertanggung jawab atas aktivitas di akunmu.\n\n'
    '2. Data bahan dan resep disimpan di akunmu sendiri. Estimasi masa simpan '
    'dan saran resep dibuat oleh layanan AI dan hanya berupa '
    'perkiraan — selalu periksa sendiri makanan sebelum dikonsumsi.\n\n'
    '3. Saat kamu memindai bahan, fotonya dikirim ke layanan AI untuk '
    'dianalisis. Optimeal hanya menyimpan foto di perangkatmu.\n\n'
    '4. Jangan memakai Optimeal sebagai saran medis, alergi, atau keamanan '
    'pangan. Bila ragu dengan suatu makanan, buang saja.\n\n'
    '5. Ketentuan ini dapat berubah seiring pengembangan aplikasi. Dengan tetap '
    'memakai aplikasi setelah perubahan, kamu menyetujui versi terbaru.';

/// Isi ringkas Kebijakan Privasi (PRD §3.1, v1.10).
const String kPrivacyBody =
    'Data yang kami simpan\n'
    '• Data akun: nama, alamat email, dan pengaturan profil.\n'
    '• Data Pantry, favorit, dan notifikasi yang terhubung ke akunmu.\n'
    '• Data menu warung: nama menu, target porsi, serta bahan dan '
    'takarannya.\n'
    '• Data Agen Dapur: tujuan yang kamu tulis, riwayat rencana, daftar '
    'belanja, serta nama dan nomor WhatsApp pemasok.\n'
    '• Foto makanan, hanya di penyimpanan perangkatmu.\n\n'
    'Cara kami memakainya\n'
    'Data hanya dipakai untuk menjalankan fitur di aplikasi: daftar Pantry, '
    'menu warung, pengingat masa simpan, saran resep, dan Agen Dapur.\n\n'
    'Data yang kami bagikan\n'
    'Foto makanan yang diunggah dan ringkasan Pantry dikirim ke layanan AI '
    'lewat proxy kami untuk membuat analisis dan resep. Tidak ada jaringan '
    'iklan atau analitik pihak ketiga yang dipakai.\n\n'
    'Saat kamu memindai barcode, nomornya dicari di katalog publik Open Food '
    'Facts lewat proxy kami. Detail produk yang ditemukan lalu diproses '
    'layanan AI untuk menentukan kategori dan estimasi masa simpan.\n\n'
    'Saat kamu meminta usulan bahan untuk sebuah menu, nama menunya dikirim ke '
    'layanan AI.\n\n'
    'Saat kamu memakai Agen Dapur, tujuan, jumlah porsi, tanggal masak, batas '
    'belanja, jawabanmu, menu warung, dan stok Pantry beserta harganya juga '
    'diproses layanan AI. Data pemasok tidak dikirim ke layanan AI.\n\n'
    'Kendali di tanganmu\n'
    'Kamu dapat mengubah atau menghapus bahan di Pantry dan menu warung, serta '
    'keluar kapan saja. '
    'Untuk meminta penghapusan akun, buka Profil, pilih Bantuan, lalu ketuk '
    'Hubungi bantuan.\n\n'
    'Keamanan\n'
    'Akses ke datamu memerlukan sesi yang sudah masuk, dan aturan keamanan '
    'membatasi setiap akun pada datanya sendiri.';

/// Menampilkan isi dokumen legal dalam bottom sheet.
Future<void> showLegalSheet(
  BuildContext context, {
  required String title,
  required String body,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        builder: (context, scrollController) {
          return Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(32, 20, 32, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(title, style: AppTextStyles.sectionTitle),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(32, 8, 32, 24),
                  child: Text(
                    body,
                    style: AppTextStyles.body.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  32,
                  8,
                  32,
                  24 + MediaQuery.paddingOf(sheetContext).bottom,
                ),
                child: AuthSheetCloseButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

/// Tombol tutup bottom sheet (pill, gaya sama dengan tombol utama).
class AuthSheetCloseButton extends StatelessWidget {
  const AuthSheetCloseButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.surface,
          shape: const StadiumBorder(),
          textStyle: AppTextStyles.button.copyWith(fontSize: 15),
        ),
        child: const Text('Tutup'),
      ),
    );
  }
}
