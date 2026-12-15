/// Aturan validasi form autentikasi.
///
/// Dipisah dari widget supaya bisa diuji tanpa Firebase (DevelopmentPlan
/// prinsip "contract-first"): aturan yang sama dipakai Login dan Registrasi.
library;

final RegExp _emailPattern = RegExp(
  r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$",
);

/// Minimal 8 karakter, mengandung huruf dan angka.
const int kMinPasswordLength = 8;

/// Mengembalikan pesan error (English, sesuai keputusan UI English-only) atau
/// `null` bila valid.
String? validateEmail(String? value) {
  final email = (value ?? '').trim();
  if (email.isEmpty) return 'Isi alamat emailmu.';
  if (!_emailPattern.hasMatch(email)) return 'Alamat email tidak valid.';
  return null;
}

String? validatePassword(String? value, {bool requireStrength = true}) {
  final password = value ?? '';
  if (password.isEmpty) return 'Isi kata sandimu.';
  if (!requireStrength) return null;
  if (password.length < kMinPasswordLength) {
    return 'Pakai minimal $kMinPasswordLength karakter.';
  }
  if (!password.contains(RegExp(r'[A-Za-z]'))) {
    return 'Sertakan minimal satu huruf.';
  }
  if (!password.contains(RegExp(r'[0-9]'))) {
    return 'Sertakan minimal satu angka.';
  }
  return null;
}

String? validateName(String? value) {
  final name = (value ?? '').trim();
  if (name.isEmpty) return 'Isi namamu.';
  if (name.length < 2) return 'Nama terlalu pendek.';
  if (name.length > 60) return 'Nama terlalu panjang.';
  return null;
}

String? validatePasswordConfirmation(String? value, String password) {
  if ((value ?? '').isEmpty) return 'Ulangi kata sandimu.';
  if (value != password) return 'Kata sandi tidak sama.';
  return null;
}

/// Password rules shown on Profile → Password (Figma "Change Your Password"):
/// minimum 8 characters, at least one uppercase letter (A-Z), at least one
/// number (0-9).
String? validateNewPassword(String? value) {
  final password = value ?? '';
  if (password.isEmpty) return 'Isi kata sandi barumu.';
  if (password.length < kMinPasswordLength) {
    return 'Pakai minimal $kMinPasswordLength karakter.';
  }
  if (!password.contains(RegExp(r'[A-Z]'))) {
    return 'Sertakan minimal satu huruf besar (A-Z).';
  }
  if (!password.contains(RegExp(r'[0-9]'))) {
    return 'Sertakan minimal satu angka (0-9).';
  }
  return null;
}

String? validateOptionalPhoneNumber(String? value) {
  final raw = (value ?? '').trim();
  if (raw.isEmpty) return null;
  final digits = raw.replaceAll(RegExp(r'[\s-]'), '');
  if (!RegExp(r'^\d{6,15}$').hasMatch(digits)) {
    return 'Isi nomor telepon yang valid (6–15 digit).';
  }
  return null;
}
