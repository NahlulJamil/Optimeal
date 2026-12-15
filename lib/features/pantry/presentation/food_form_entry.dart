import 'dart:io';
import 'dart:typed_data';

import '../../../core/format/formatters.dart';
import '../../../core/models/food_item.dart';
import '../data/pantry_repository.dart';
import '../domain/shelf_life.dart';

/// Editable state for one food in the "Food Details" form (Figma 355:94).
///
/// Used both for adding (one entry per scanned photo / barcode, or a manual
/// entry) and for "Edit food details" of a saved item.
class FoodFormEntry {
  FoodFormEntry({
    required this._name,
    required String category,
    required this._location,
    required this.purchaseDate,
    this.estimate,
    this.quantityText = '',
    this.priceText = '',
    String? visualCondition,
    this.aiNote,
    this.confidence,
    this.photoBytes,
    this.photoFile,
    int? shelfLifeDays,
    this.manualShelfLife = false,
  }) : conditionText = visualCondition ?? '',
       _category = normalizeCategory(category) {
    _shelfLifeDays = shelfLifeDays ?? _defaultShelfLifeDays;
    _initialUnit = parsedQuantity?.unit;
  }

  /// Entry for editing a saved item. The per-location AI estimate is not
  /// stored, so a location change falls back to the catalog (PRD §3.3 rule 3).
  factory FoodFormEntry.fromItem(FoodItem item, {File? photo}) {
    return FoodFormEntry(
      name: item.name,
      category: item.category,
      location: item.storageLocation,
      purchaseDate: item.purchaseDate,
      quantityText: item.quantityLabel == '—' ? '' : item.quantityLabel,
      priceText: switch (item.unitPrice) {
        final price? => formatNumber(price),
        null => '',
      },
      visualCondition: item.visualCondition,
      aiNote: item.aiNote,
      photoFile: photo,
      shelfLifeDays: item.shelfLifeDays,
    );
  }

  DateTime purchaseDate;
  String quantityText;

  /// "Harga satuan" as typed. Change it through [setPriceText] so the form
  /// knows the price belongs to the unit on screen.
  String priceText;
  bool _priceTyped = false;
  late final String? _initialUnit;
  final ShelfLifeEstimate? estimate;

  /// "Condition" field: how the food looks. Filled by the scan when the AI
  /// describes it, and correctable before saving (PRD §3.3).
  String conditionText;
  final String? aiNote;
  final double? confidence;
  final Uint8List? photoBytes;

  /// Saved local photo (edit mode). Locked: it cannot be replaced.
  File? photoFile;
  bool manualShelfLife;

  /// Add mode: already written to the pantry, so it must not be saved again.
  bool isSaved = false;

  String _name;
  String _category;
  StorageLocation _location;
  late int _shelfLifeDays;

  bool get hasPhoto => photoBytes != null || photoFile != null;

  /// Below this the UI suggests correcting the name (PRD §3.3).
  bool get lowConfidence => confidence != null && confidence! < 0.6;

  StorageLocation get location => _location;

  /// Changing location re-selects the default estimate unless the user set
  /// the estimate manually (PRD §3.4).
  set location(StorageLocation value) {
    _location = value;
    if (!manualShelfLife) {
      _shelfLifeDays = resolveShelfLifeDays(
        location: value,
        estimate: estimate,
        category: category,
        name: name,
      );
    }
  }

  String get name => _name;
  set name(String value) => _keepDefault(() => _name = value);

  String get category => _category;
  set category(String value) => _keepDefault(() => _category = value);

  /// The catalog estimate depends on the name and category (PRD §3.3 rule 3),
  /// so a correction updates it. Only a value that is still the default
  /// changes: a manual estimate, or a different one saved with the item, is
  /// kept.
  void _keepDefault(void Function() change) {
    final wasDefault = _shelfLifeDays == _defaultShelfLifeDays;
    change();
    if (!manualShelfLife && wasDefault) {
      _shelfLifeDays = _defaultShelfLifeDays;
    }
  }

  int get _defaultShelfLifeDays => resolveShelfLifeDays(
    location: _location,
    estimate: estimate,
    category: _category,
    name: _name,
  );

  int get shelfLifeDays => _shelfLifeDays;

  DateTime get estimatedEndDate =>
      computeEstimatedEndDate(purchaseDate, _shelfLifeDays);

  /// User override, e.g. the date printed on the package (PRD §3.3 rule 6).
  void setEstimatedEndDate(DateTime endDate) {
    final days = calendarDaysBetween(purchaseDate, endDate);
    if (days < 1) {
      throw ArgumentError('The estimate must end after the purchase date.');
    }
    _shelfLifeDays = days;
    manualShelfLife = true;
  }

  /// Parsed "Qty / Size" (e.g. `1 bunch`, `500 g`). Empty is allowed.
  ({num? quantity, String? unit})? get parsedQuantity =>
      parseQuantity(quantityText);

  void setPriceText(String value) {
    priceText = value;
    _priceTyped = true;
  }

  /// The saved price was per another unit, so saving drops it unless the user
  /// types a new one (Contracts §3.1).
  bool get priceIsStale {
    final parsed = parsedQuantity;
    return parsed != null &&
        !_priceTyped &&
        priceText.trim().isNotEmpty &&
        parsed.unit != _initialUnit;
  }

  num? get _unitPrice =>
      priceText.trim().isEmpty || priceIsStale ? null : parseNumber(priceText);

  /// Returns an error message, or `null` when the entry can be saved.
  String? validate() {
    if (name.trim().isEmpty) return 'Isi nama bahan.';
    if (!foodCategories.contains(category)) return 'Pilih kategori.';
    if (parsedQuantity == null) {
      return 'Tulis jumlah beserta satuan, mis. "1 ikat" atau "500 g".';
    }
    if (priceText.trim().isNotEmpty && !priceIsStale) {
      if (parsedQuantity!.unit == null) {
        return 'Isi jumlah dan satuan sebelum mengisi harga.';
      }
      if (parseNumber(priceText) == null) {
        return 'Tulis harga dengan angka, mis. "14.000".';
      }
    }
    if (_shelfLifeDays < 1) return 'Masa simpan minimal 1 hari.';
    return null;
  }

  FoodDraft toDraft() {
    final q = parsedQuantity!;
    return FoodDraft(
      name: name.trim(),
      category: category,
      quantity: q.quantity,
      unit: q.unit,
      unitPrice: _unitPrice,
      storageLocation: _location,
      purchaseDate: dateOnly(purchaseDate),
      shelfLifeDays: _shelfLifeDays,
      visualCondition: conditionText.trim().isEmpty
          ? null
          : conditionText.trim(),
      aiNote: aiNote,
      hasPhoto: photoBytes != null,
    );
  }

  FoodItem applyTo(FoodItem item) {
    final q = parsedQuantity!;
    return item.copyWith(
      name: name.trim(),
      category: category,
      quantity: () => q.quantity,
      unit: () => q.unit,
      unitPrice: () => _unitPrice,
      storageLocation: _location,
      purchaseDate: dateOnly(purchaseDate),
      shelfLifeDays: _shelfLifeDays,
      estimatedEndDate: estimatedEndDate,
    );
  }
}

final _quantityPattern = RegExp(r'^(\d[\d.,]*)\s*(.*)$');

/// Parses "Qty / Size". Returns `(null, null)` for empty input and `null`
/// when invalid (a number without a unit is invalid — Contracts §3.1).
({num? quantity, String? unit})? parseQuantity(String text) {
  final t = text.trim();
  if (t.isEmpty) return (quantity: null, unit: null);
  final m = _quantityPattern.firstMatch(t);
  if (m == null) return null;
  final unit = m.group(2)!.trim();
  if (unit.isEmpty) return null;
  final quantity = parseNumber(m.group(1)!);
  if (quantity == null || quantity <= 0) return null;
  return (quantity: quantity, unit: unit);
}
