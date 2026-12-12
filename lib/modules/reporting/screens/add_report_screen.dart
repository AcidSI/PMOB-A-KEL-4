import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import 'package:find_it/core/data/app_data.dart';
import 'package:find_it/core/data/item_repository.dart';
import 'package:find_it/modules/reporting/data/report_draft_store.dart';
import 'package:find_it/modules/reporting/domain/camera_photo_status.dart';
import 'package:find_it/modules/reporting/domain/report_rules.dart';
import 'package:find_it/core/models/item.dart';
import 'package:find_it/modules/reporting/models/item_color.dart';
import 'package:find_it/modules/reporting/models/report_category.dart';
import 'package:find_it/modules/reporting/models/report_photo_entry.dart';
import 'package:find_it/core/routes/app_routes.dart';
import 'package:find_it/modules/reporting/screens/blur_editor_screen.dart';
import 'package:find_it/modules/location_discovery/screens/campus_location_picker_screen.dart';
import 'package:find_it/core/services/app_session.dart';
import 'package:find_it/modules/reporting/services/device_image_picker.dart';
import 'package:find_it/modules/location_discovery/services/location_service.dart';
import 'package:find_it/modules/location_discovery/utils/campus_locations.dart';
import 'package:find_it/core/utils/validators.dart';
import 'package:find_it/modules/reporting/widgets/report_components.dart';
import 'package:find_it/modules/reporting/widgets/report_theme.dart';
import 'package:find_it/modules/reporting/widgets/report_photo_section.dart';
import 'package:find_it/modules/reporting/widgets/report_published_sheet.dart';

/// Argumen rute `AppRoutes.addReport`. Rute juga masih menerima `bool`
/// (isFound) agar pemanggil lama tetap berjalan.
class ReportFormArgs {
  final bool isFound;

  /// Laporan pasangan yang sedang dilihat pengguna di halaman Detail.
  /// Nama, kategori, warna, dan merek disalin agar tidak diketik ulang dan
  /// skor pencocokan otomatis lebih tinggi.
  final Item? prefillFrom;

  const ReportFormArgs({required this.isFound, this.prefillFrom});
}

/// Form buat/ubah laporan (FR-R01, FR-R02, FR-R04).
///
/// Form menyimpan sendiri ke repository lalu `pop` dengan `Item` yang
/// tersimpan; pemanggil cukup memuat ulang daftar dan menampilkan snackbar.
/// Jika [editItem] diisi, layar berjalan dalam mode edit.
class AddReportScreen extends StatefulWidget {
  final bool isFound;
  final Item? editItem;
  final ItemRepository? repository;

  /// Lihat [ReportFormArgs.prefillFrom].
  final Item? prefillFrom;

  const AddReportScreen({
    super.key,
    required this.isFound,
    this.editItem,
    this.repository,
    this.prefillFrom,
  });

  @override
  State<AddReportScreen> createState() => _AddReportScreenState();
}

class _AddReportScreenState extends State<AddReportScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _colorController = TextEditingController();
  final _brandController = TextEditingController();
  final _secretDetailController = TextEditingController();
  final _locationController = TextEditingController();
  final _keepingNoteController = TextEditingController();
  final _imagePicker = const DeviceImagePicker();
  final _locationService = const LocationService();

  late final ItemRepository _repository;
  final List<ReportPhotoEntry> _photos = [];

  /// Untuk menggulir otomatis ke kotak error saat validasi gagal.
  final _errorBoxKey = GlobalKey();

  String? _category;
  String? _category2;
  ItemKeeping? _keeping;
  double? _latitude;
  double? _longitude;
  bool _isLocationApproximate = false;
  bool _useTimeRange = false;
  bool _cameraUnavailable = false;
  bool _hasAttemptedSubmit = false;
  bool _isSubmitting = false;
  bool _isPickingPhoto = false;
  bool _isLocating = false;
  bool _isDirty = false;
  bool _allowPop = false;
  bool _canRetry = false;

  /// Penemu menyatakan barang tidak punya ciri yang bisa dirahasiakan.
  bool _noSecretDetail = false;

  /// Memperbarui sisa waktu foto kamera (FR-R11) selama form terbuka.
  Timer? _photoTicker;
  String? _errorMessage;
  ReportDraft? _pendingDraft;
  DateTime _eventStart = _trimSeconds(DateTime.now());
  DateTime _eventEnd = _trimSeconds(DateTime.now());

  bool get _isEdit => widget.editItem != null;

  /// Mode ringkas "Saya menemukan barang ini": laporan Ditemukan yang
  /// dibuat dari detail laporan Hilang. Data barang sudah terisi, jadi
  /// penemu cukup memotret, mengisi kapan & di mana, dan keberadaan barang.
  bool get _isQuickFound =>
      widget.isFound && widget.prefillFrom != null && !_isEdit;

  /// Mode ringkas: true bila penemu membuka kembali field detail barang.
  bool _quickShowDetails = false;

  /// FR-R09: field inti dikunci saat ada klaim yang sedang diverifikasi.
  bool get _coreLocked =>
      _isEdit && !ReportRules.canEditCoreFields(widget.editItem!);

  bool get _isSensitiveCategory => ReportCategories.isSensitiveName(_category);

  bool get _allowGalleryFallback =>
      widget.isFound &&
      (_cameraUnavailable || _keeping == ItemKeeping.atSecurityPost);

  static DateTime _trimSeconds(DateTime value) =>
      DateTime(value.year, value.month, value.day, value.hour, value.minute);

  // ------------------------------------------------------------ Lifecycle

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AppData.repository;
    final item = widget.editItem;
    if (item != null) {
      _fillFromItem(item);
    } else {
      if (widget.prefillFrom case final source?) {
        _fillFromCounterpart(source);
      } else {
        _pendingDraft = AppData.reportDrafts.read(isFound: widget.isFound);
      }
      _useTimeRange = !widget.isFound;
      if (_useTimeRange) {
        _eventStart = _eventEnd.subtract(const Duration(hours: 2));
      }
    }
    for (final controller in _controllers) {
      controller.addListener(_markDirty);
    }
    // Saran kategori & lokasi diperbarui saat pengguna mengetik.
    _suggestedCategory = ReportCategories.suggestFor(_nameController.text);
    _nameController.addListener(_onNameChanged);
    _nameController.addListener(_onColorSourceChanged);
    _descriptionController.addListener(_onColorSourceChanged);
    _suggestedColor = ItemColorOptions.suggestFor(
      '${_nameController.text} ${_descriptionController.text}',
    );
    _locationController.addListener(_onLocationChanged);
    if (widget.isFound) {
      _photoTicker = Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted && _photos.any((p) => p.isFromCamera && !p.isExisting)) {
          setState(() {});
        }
      });
    }
  }

  List<TextEditingController> get _controllers => [
    _nameController,
    _descriptionController,
    _colorController,
    _brandController,
    _secretDetailController,
    _locationController,
    _keepingNoteController,
  ];

  void _markDirty() => _isDirty = true;

  /// Kategori yang disarankan dari nama barang (B1).
  ReportCategory? _suggestedCategory;

  /// Kelompok warna yang disarankan dari nama/deskripsi barang.
  ItemColorOption? _suggestedColor;

  void _onColorSourceChanged() {
    final suggestion = ItemColorOptions.suggestFor(
      '${_nameController.text} ${_descriptionController.text}',
    );
    if (suggestion?.id != _suggestedColor?.id) {
      setState(() => _suggestedColor = suggestion);
    }
  }

  /// Warna lama berupa teks bebas → kelompok baku bila dikenali; bila tidak,
  /// teks lama dipertahankan apa adanya.
  static String _normalizeColor(String? value) =>
      ItemColorOptions.fromLegacy(value)?.name ?? (value ?? '').trim();

  void _setColor(String? name) {
    setState(() {
      _colorController.text = name ?? '';
      _isDirty = true;
    });
  }

  void _onNameChanged() {
    final suggestion = ReportCategories.suggestFor(_nameController.text);
    if (suggestion?.id != _suggestedCategory?.id) {
      setState(() => _suggestedCategory = suggestion);
    }
  }

  void _onLocationChanged() => setState(() {});

  /// Saran landmark (B2): tanpa ketikan → 8 landmark pertama; dengan
  /// ketikan → cari di semua landmark. Kosong bila teks sudah persis sama
  /// dengan salah satu landmark.
  List<String> _landmarkSuggestions() {
    final names = CampusLocations.landmarkNames;
    final query = _locationController.text.trim().toLowerCase();
    if (query.isEmpty) return names.take(8).toList();
    if (names.any((name) => name.toLowerCase() == query)) return const [];
    final words = query
        .split(RegExp(r'\s+'))
        .where((word) => word.length >= 3)
        .toList();
    return names
        .where((name) {
          final lower = name.toLowerCase();
          return lower.contains(query) ||
              words.any((word) => lower.contains(word));
        })
        .take(8)
        .toList();
  }

  void _fillFromItem(Item item) {
    _nameController.text = item.nameItem;
    _descriptionController.text = item.description;
    _colorController.text = _normalizeColor(item.color);
    _brandController.text = item.brand ?? '';
    _secretDetailController.text = item.secretDetail ?? '';
    _locationController.text = item.location;
    _keepingNoteController.text = item.keepingNote ?? '';
    _category = ReportCategories.byName(item.category) != null
        ? item.category
        : ReportCategories.fromLegacy(item.category);
    _category2 = item.category2;
    _keeping = item.keeping;
    _latitude = item.latitude;
    _longitude = item.longitude;
    _isLocationApproximate = item.isLocationApproximate;
    final start = item.eventDate;
    if (start != null) _eventStart = _trimSeconds(start);
    final end = item.eventEndDate;
    _useTimeRange = end != null;
    _eventEnd = end != null ? _trimSeconds(end) : _eventStart;
    _noSecretDetail = item.isFound && item.verificationDetails.isEmpty;
    final wasSensitive = ReportCategories.isSensitiveName(item.category);
    for (final bytes in item.photos) {
      // Foto lama sudah lolos validasi saat diterbitkan; tidak dicek ulang.
      // - Tanda "tidak diambil langsung" ikut dibawa, agar tidak hilang
      //   hanya karena laporan diedit.
      // - Foto dianggap sudah ditangani privasinya hanya bila kategorinya
      //   memang sensitif sejak awal; bila kategori diganti ke kategori
      //   sensitif, pengguna tetap diingatkan untuk menyamarkan.
      _photos.add(
        ReportPhotoEntry(
          bytes,
          blurred: wasSensitive,
          isExisting: true,
          isUnverified: item.isFound && item.hasUnverifiedPhoto,
        ),
      );
    }
  }

  /// Mengisi form dari laporan pasangan yang sedang dilihat di Detail
  /// (Hilang ↔ Ditemukan). Lokasi, waktu, deskripsi, dan ciri rahasia
  /// sengaja tidak disalin: pelapor mengisi keadaannya sendiri.
  void _fillFromCounterpart(Item source) {
    _nameController.text = source.nameItem;
    // Deskripsi publik ikut disalin agar penemu tidak mengetik ulang dan
    // pencocokan dengan laporan pasangan lebih akurat. Tetap bisa diubah.
    _descriptionController.text = source.description;
    _colorController.text = _normalizeColor(source.color);
    _brandController.text = source.brand ?? '';
    _category = ReportCategories.byName(source.category) != null
        ? source.category
        : ReportCategories.fromLegacy(source.category);
    // Kategori kedua tidak lagi diisi lewat form, jadi tidak disalin.
  }

  void _applyDraft(ReportDraft draft) {
    setState(() {
      _nameController.text = draft.name;
      _descriptionController.text = draft.description;
      _locationController.text = draft.location;
      _colorController.text = _normalizeColor(draft.color);
      _brandController.text = draft.brand;
      _secretDetailController.text = draft.secretDetail;
      _keepingNoteController.text = draft.keepingNote;
      _noSecretDetail = draft.noSecretDetail;
      _category = draft.category;
      _category2 = draft.category2;
      _keeping = draft.keeping;
      _latitude = draft.latitude;
      _longitude = draft.longitude;
      _isLocationApproximate = draft.isLocationApproximate;
      _eventStart = draft.eventStart;
      _useTimeRange = draft.eventEnd != null;
      _eventEnd = draft.eventEnd ?? draft.eventStart;
      _photos
        ..clear()
        ..addAll(
          draft.galleryPhotos.map(
            (bytes) => ReportPhotoEntry(
              bytes,
              blurred: true,
              isUnverified: widget.isFound,
            ),
          ),
        );
      _pendingDraft = null;
    });
    if (widget.isFound) {
      _showSnack(
        'Draf dipulihkan. Ambil ulang foto kamera karena foto Found harus '
        'diambil maksimal 30 menit sebelum dikirim.',
      );
    }
  }

  void _discardDraft() {
    AppData.reportDrafts.clear(isFound: widget.isFound);
    setState(() => _pendingDraft = null);
  }

  ReportDraft _currentDraft() => ReportDraft(
    isFound: widget.isFound,
    name: _nameController.text,
    description: _descriptionController.text,
    location: _locationController.text,
    category: _category,
    category2: _category2,
    color: _colorController.text,
    brand: _brandController.text,
    secretDetail: _secretDetailController.text,
    keepingNote: _keepingNoteController.text,
    noSecretDetail: _noSecretDetail,
    keeping: _keeping,
    latitude: _latitude,
    longitude: _longitude,
    isLocationApproximate: _isLocationApproximate,
    eventStart: _eventStart,
    eventEnd: _useTimeRange ? _eventEnd : null,
    galleryPhotos: [
      for (final photo in _photos)
        if (!photo.isFromCamera) photo.bytes,
    ],
    savedAt: DateTime.now(),
  );

  @override
  void dispose() {
    _photoTicker?.cancel();
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // --------------------------------------------------------- Keluar form

  Future<void> _handlePop() async {
    if (_isSubmitting) return;
    if (!_isDirty) {
      _leave();
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_isEdit ? 'Buang perubahan?' : 'Simpan sebagai draf?'),
        content: Text(
          _isEdit
              ? 'Perubahan yang belum disimpan akan hilang.'
              : 'Isian laporan belum dikirim. Simpan sebagai draf agar bisa '
                    'dilanjutkan nanti?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'discard'),
            child: Text(_isEdit ? 'Buang' : 'Buang isian'),
          ),
          if (!_isEdit)
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'draft'),
              child: const Text('Simpan draf'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, 'stay'),
            child: const Text('Lanjut mengisi'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'discard':
        if (!_isEdit) AppData.reportDrafts.clear(isFound: widget.isFound);
        _leave();
      case 'draft':
        AppData.reportDrafts.save(_currentDraft());
        _leave();
      default:
        break;
    }
  }

  void _leave([Item? result]) {
    setState(() => _allowPop = true);
    Navigator.pop<Item>(context, result);
  }

  // ------------------------------------------------------------- Waktu

  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final now = DateTime.now();
    final safeInitial = initial.isAfter(now) ? now : initial;
    final oneYearAgo = now.subtract(const Duration(days: 365));
    final date = await showDatePicker(
      context: context,
      initialDate: safeInitial,
      // Jangan sampai firstDate > initialDate (laporan lama saat diedit).
      firstDate: safeInitial.isBefore(oneYearAgo) ? safeInitial : oneYearAgo,
      lastDate: now,
    );
    if (!mounted || date == null) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (!mounted || time == null) return null;
    final picked = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    // Pemilih jam tidak bisa dibatasi, jadi waktu yang belum terjadi
    // (mis. hari ini jam 15.00 padahal baru jam 14.00) langsung ditolak di
    // sini, bukan baru saat laporan dikirim.
    if (picked.isAfter(DateTime.now())) {
      _showSnack(
        'Waktu ${Item.formatDateTime(picked)} belum terjadi. Pilih waktu '
        'sekarang atau sebelumnya.',
      );
      return null;
    }
    return picked;
  }

  Future<void> _selectStart() async {
    final picked = await _pickDateTime(_eventStart);
    if (picked == null) return;
    setState(() {
      _eventStart = picked;
      if (_useTimeRange && _eventEnd.isBefore(picked)) _eventEnd = picked;
      _isDirty = true;
    });
  }

  Future<void> _selectEnd() async {
    final picked = await _pickDateTime(_eventEnd);
    if (picked == null) return;
    if (picked.isBefore(_eventStart)) {
      _showSnack('Waktu "sampai" harus setelah waktu "dari".');
      return;
    }
    if (picked.difference(_eventStart) > ReportRules.maxEventRange) {
      _showSnack(
        'Rentang waktu maksimal ${ReportRules.maxEventRange.inDays} hari.',
      );
      return;
    }
    setState(() {
      _eventEnd = picked;
      _isDirty = true;
    });
  }

  // ------------------------------------------------------------ Lokasi

  Future<void> _useCurrentLocation() async {
    if (_isLocating || _isSubmitting) return;
    setState(() {
      _isLocating = true;
      _errorMessage = null;
    });
    final result = await _locationService.determinePosition();
    if (!mounted) return;
    setState(() => _isLocating = false);
    final position = result.position;
    if (!result.isSuccess || position == null) {
      // NFR-03/NFR-06: izin ditolak / GPS mati tidak menghalangi isian manual.
      _showSnack('${result.message} Isi nama gedung/area secara manual.');
      return;
    }
    final landmark = CampusLocations.getNearestLandmark(position);
    setState(() {
      _locationController.text = landmark;
      _latitude = position.latitude;
      _longitude = position.longitude;
      _isLocationApproximate = false;
      _isDirty = true;
    });
    _showSnack(
      widget.isFound
          ? 'Lokasi terdeteksi: $landmark'
          : 'Lokasi diisi dari posisi Anda sekarang: $landmark. Ubah bila '
                'barang hilang di tempat lain.',
    );
  }

  Future<void> _openLocationPicker() async {
    if (_isSubmitting) return;
    FocusScope.of(context).unfocus();
    final result = await Navigator.pushNamed<CampusLocationResult>(
      context,
      AppRoutes.locationPicker,
      arguments: <String, dynamic>{
        'initialLocationName': _locationController.text.trim(),
        'initialCenter': _latitude != null && _longitude != null
            ? LatLng(_latitude!, _longitude!)
            : null,
      },
    );
    if (!mounted || result == null) return;
    setState(() {
      _locationController.text = result.locationName;
      _latitude = result.latitude;
      _longitude = result.longitude;
      _isDirty = true;
    });
  }

  void _selectLandmark(String landmark) {
    final coords = CampusLocations.landmarks[landmark];
    setState(() {
      _locationController.text = landmark;
      if (coords != null) {
        _latitude = coords.latitude;
        _longitude = coords.longitude;
      }
      _isDirty = true;
    });
  }

  void _clearPin() {
    setState(() {
      _latitude = null;
      _longitude = null;
      _isDirty = true;
    });
  }

  // -------------------------------------------------------------- Foto

  Future<void> _addPhoto({bool fromGallery = false}) async {
    if (_isPickingPhoto ||
        _isSubmitting ||
        _photos.length >= ReportRules.maxPhotos) {
      return;
    }
    setState(() {
      _isPickingPhoto = true;
      _errorMessage = null;
    });
    ReportPhotoEntry? added;
    try {
      if (widget.isFound && !fromGallery) {
        final shot = await _imagePicker.captureWithCamera();
        if (shot != null) {
          added = ReportPhotoEntry(
            shot.bytes,
            takenAt: shot.takenAt,
            latitude: shot.latitude,
            longitude: shot.longitude,
            isUnverified: !shot.isVerified,
          );
          final age = DateTime.now().difference(shot.takenAt);
          if (shot.isVerified && age > ReportRules.foundPhotoMaxAge) {
            _showSnack(
              'Foto ini diambil ${age.inMinutes} menit lalu, lebih dari '
              '${ReportRules.foundPhotoMaxAge.inMinutes} menit. Ambil foto '
              'baru agar laporan bisa dikirim.',
            );
          } else if (!shot.isVerified) {
            _showSnack(
              'Waktu pengambilan foto tidak terbaca. Foto tetap dipakai, '
              'tetapi laporan ditandai "foto belum terverifikasi".',
            );
          }
        }
      } else {
        final bytes = await _imagePicker.pickFromGallery();
        if (bytes != null) {
          added = ReportPhotoEntry(bytes, isUnverified: widget.isFound);
        }
      }
      if (!mounted) return;
      if (added != null) {
        setState(() {
          _photos.add(added!);
          _isDirty = true;
        });
        _fillLocationFromPhoto(added);
      }
    } on PhotoAccessException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.message;
        if (error.cameraUnavailable) _cameraUnavailable = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = '$error'.replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _isPickingPhoto = false);
    }
    if (!mounted || added == null) return;
    if (_isSensitiveCategory) await _warnSensitive(added);
  }

  /// B3: laporan Ditemukan dengan lokasi masih kosong diisi dari GPS foto
  /// kamera (landmark terdekat), sehingga lokasi laporan dan lokasi foto
  /// tidak berselisih jauh (FR-R11).
  void _fillLocationFromPhoto(ReportPhotoEntry photo) {
    final lat = photo.latitude;
    final lng = photo.longitude;
    if (!widget.isFound ||
        _coreLocked ||
        lat == null ||
        lng == null ||
        _locationController.text.trim().isNotEmpty) {
      return;
    }
    final landmark = CampusLocations.getNearestLandmark(LatLng(lat, lng));
    setState(() {
      _locationController.text = landmark;
      _latitude = lat;
      _longitude = lng;
      _isLocationApproximate = false;
    });
    _showSnack('Lokasi diisi dari GPS foto: $landmark. Ubah bila perlu.');
  }

  /// FR-R07: peringatan wajib untuk kategori sensitif setelah foto ditambah.
  Future<void> _warnSensitive(ReportPhotoEntry photo) async {
    final shouldBlur = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.privacy_tip_outlined,
          color: ReportColors.green,
          size: 36,
        ),
        title: const Text('Foto berisi data pribadi?'),
        content: const Text(
          'Kategori ini sering memuat nama, NIM, nomor kartu, atau foto '
          'wajah. Samarkan bagian tersebut sebelum laporan dipublikasikan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Lanjut tanpa blur'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Samarkan sekarang'),
          ),
        ],
      ),
    );
    if (!mounted || shouldBlur != true) return;
    await _blurPhoto(_photos.indexOf(photo));
  }

  Future<void> _blurPhoto(int index) async {
    if (index < 0 || index >= _photos.length) return;
    final entry = _photos[index];
    final result = await Navigator.push<Uint8List>(
      context,
      MaterialPageRoute(
        builder: (_) => BlurEditorScreen(imageBytes: entry.bytes),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      entry.bytes = result; // hanya hasil blur yang disimpan
      entry.blurred = true;
      _isDirty = true;
    });
  }

  void _removePhoto(int index) {
    setState(() {
      _photos.removeAt(index);
      _isDirty = true;
    });
  }

  // ------------------------------------------------------------ Submit

  /// Pesan yang menyebut field mana saja yang belum benar.
  String _invalidFieldsMessage() {
    final invalid = <String>[
      if (_validateName(_nameController.text) != null) 'nama barang',
      if (_category == null) 'kategori',
      if (_validateDescription(_descriptionController.text) != null)
        'deskripsi',
      if (ReportRules.validateLocation(_locationController.text) != null) 'lokasi',
      if (ReportRules.validateColorBrand(_brandController.text) != null)
        'merek',
      if (widget.isFound &&
          _validateSecret(_secretDetailController.text) != null)
        'ciri rahasia',
    ];
    if (invalid.isEmpty) return 'Periksa kembali isian yang ditandai merah.';
    return 'Lengkapi atau perbaiki: ${invalid.join(', ')}.';
  }

  String? _validateName(String? value) =>
      Validators.reportName(value) ??
      ReportRules.validateSensitiveTitle(_category, value ?? '') ??
      ReportRules.validatePublicText(value);

  String? _validateDescription(String? value) =>
      ReportRules.validateDescription(value);

  /// Ciri rahasia wajib untuk laporan Ditemukan, kecuali penemu memilih
  /// "Tidak ada ciri". Tidak divalidasi saat dikunci verifikasi klaim.
  String? _validateSecret(String? value) => _coreLocked
      ? null
      : ReportRules.validateSecretDetail(
          value,
          required: widget.isFound && !_noSecretDetail,
        );

  /// Tampilkan error di kotak bawah form, gulir ke sana, dan munculkan
  /// snackbar agar pengguna langsung tahu kenapa laporan belum terkirim.
  void _showValidationError(String message) {
    setState(() => _errorMessage = message);
    _showSnack(message);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final boxContext = _errorBoxKey.currentContext;
      if (boxContext != null && boxContext.mounted) {
        Scrollable.ensureVisible(
          boxContext,
          duration: const Duration(milliseconds: 300),
          alignment: 0.5,
        );
      }
    });
  }

  /// Mengembalikan pesan error validasi di luar `Form`, atau null.
  String? _validateExtra(DateTime now) {
    final timeError = ReportRules.validateEventTime(
      _eventStart,
      now,
      end: _useTimeRange ? _eventEnd : null,
    );
    if (timeError != null) return timeError;
    if (_category == null) return 'Pilih kategori barang.';
    if (_isQuickFound && !_quickShowDetails) {
      // Field nama & deskripsi tersembunyi di mode ringkas: bila isian
      // salinan tidak lolos aturan, buka kembali agar bisa diperbaiki.
      final hiddenError =
          _validateName(_nameController.text) ??
          _validateDescription(_descriptionController.text);
      if (hiddenError != null) {
        setState(() => _quickShowDetails = true);
        return hiddenError;
      }
    }
    if (widget.isFound) {
      if (_keeping == null) return 'Pilih keberadaan barang saat ini.';
      if (_keeping == ItemKeeping.atSecurityPost) {
        final noteError = ReportRules.validateKeepingNote(
          _keepingNoteController.text,
          required: true,
        );
        if (noteError != null) return noteError;
      }
      if (_photos.isEmpty) {
        return 'Laporan barang ditemukan wajib menyertakan minimal 1 foto.';
      }
    }
    return null;
  }

  /// FR-R11: validasi foto kamera baru. Foto yang gagal dikeluarkan.
  bool _validateCameraPhotos(DateTime now) {
    if (!widget.isFound) return true;
    final reportLat = _latitude;
    final reportLng = _longitude;
    final rejected = <ReportPhotoEntry>[];
    String? firstError;
    for (final photo in _photos) {
      if (photo.isExisting || !photo.isFromCamera) continue;
      final error = ReportRules.validateFoundPhoto(
        takenAt: photo.takenAt,
        now: now,
        photoLat: photo.latitude,
        photoLng: photo.longitude,
        reportLat: reportLat,
        reportLng: reportLng,
      );
      if (error != null) {
        rejected.add(photo);
        firstError ??= error;
      }
    }
    if (rejected.isEmpty) return true;
    setState(() {
      _photos.removeWhere(rejected.contains);
      _errorMessage = firstError;
    });
    return false;
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
    String cancelLabel = 'Periksa lagi',
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(cancelLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _submitReport() async {
    if (_isSubmitting) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _hasAttemptedSubmit = true;
      _errorMessage = null;
      _canRetry = false;
    });
    final formValid = _formKey.currentState?.validate() ?? false;
    final now = DateTime.now();
    final extraError = _validateExtra(now);
    if (!formValid || extraError != null) {
      _showValidationError(formValid ? extraError! : _invalidFieldsMessage());
      return;
    }
    if (!_validateCameraPhotos(now)) return;

    // Deretan angka panjang (NIM, nomor kartu, nomor seri) di teks publik.
    if (ReportRules.hasLongNumber(_nameController.text) ||
        ReportRules.hasLongNumber(_descriptionController.text)) {
      final hint = widget.isFound
          ? ' Nomor seri lebih aman ditulis di ciri rahasia.'
          : '';
      final proceed = await _confirm(
        title: 'Ada deretan angka panjang',
        message:
            'Nama atau deskripsi memuat deretan angka panjang, misalnya NIM, '
            'nomor kartu, atau nomor seri. Teks ini tampil ke semua '
            'pengguna.$hint Tetap publikasikan?',
        confirmLabel: 'Tetap publikasikan',
      );
      if (!mounted || !proceed) return;
    }

    // FR-R07: konfirmasi bila kategori sensitif tetapi foto belum diblur.
    if (_isSensitiveCategory && _photos.any((p) => !p.blurred)) {
      final proceed = await _confirm(
        title: 'Foto belum disamarkan',
        message:
            'Ada foto yang belum diblur pada kategori yang rawan data '
            'pribadi. Tetap publikasikan?',
        confirmLabel: 'Tetap publikasikan',
      );
      if (!mounted || !proceed) return;
    }

    final userId = AppSession.userId ?? 'user:local';
    if (!_isEdit) {
      final limitError = ReportRules.checkRateLimit(
        _repository.items,
        userId,
        now,
      );
      if (limitError != null) {
        setState(() => _errorMessage = limitError);
        return;
      }
      final duplicate = ReportRules.findPossibleDuplicate(
        _repository.items,
        userId: userId,
        isFound: widget.isFound,
        category: _category!,
        name: _nameController.text,
        now: now,
      );
      if (duplicate != null) {
        final proceed = await _confirm(
          title: 'Mungkin laporan ganda',
          message:
              'Anda sudah melaporkan "${duplicate.nameItem}" pada kategori '
              'yang sama dalam 24 jam terakhir. Lebih baik perbarui laporan '
              'tersebut. Tetap buat laporan baru?',
          confirmLabel: 'Tetap buat baru',
          cancelLabel: 'Batal',
        );
        if (!mounted || !proceed) return;
      }
    }

    setState(() => _isSubmitting = true);
    try {
      final draft = _buildItem(userId);
      final Item stored = _isEdit
          ? await _repository.saveEdit(draft)
          : await _repository.submit(draft);
      // Modul 3: laporan baru/berubah langsung ikut dicocokkan ulang.
      AppData.matchingService.refreshMatches();
      if (!_isEdit) AppData.reportDrafts.clear(isFound: widget.isFound);
      if (!mounted) return;
      if (_isEdit) {
        _leave(stored);
        return;
      }
      setState(() => _isSubmitting = false);
      final openMatches = await _showPublishedSheet(stored);
      if (!mounted) return;
      final navigator = Navigator.of(context);
      _leave(stored);
      if (openMatches) {
        navigator.pushNamed<void>(
          AppRoutes.matches,
          arguments: AppData.matchingService,
        );
      }
    } on ReportSubmitException catch (error) {
      // NFR-06: isian tidak hilang; disimpan sebagai draf + bisa coba lagi.
      if (!_isEdit) {
        AppData.reportDrafts.save(_currentDraft());
        AppData.reportNotifications.notifySubmitFailed(
          _nameController.text.trim(),
        );
      }
      if (!mounted) return;
      setState(() {
        _errorMessage = error.message;
        _canRetry = true;
      });
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = error.message);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Laporan gagal dikirim: $error';
        _canRetry = true;
      });
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  /// B4: lembar ringkasan setelah laporan terbit. True = buka Matching.
  Future<bool> _showPublishedSheet(Item stored) {
    final matchCount = AppData.matchingService.visibleMatches
        .where(
          (match) =>
              match.lostItemId == stored.id || match.foundItemId == stored.id,
        )
        .length;
    return showReportPublishedSheet(
      context,
      report: stored,
      matchCount: matchCount,
    );
  }

  Item _buildItem(String userId) {
    final name = _capitalize(_nameController.text);
    final location = _capitalize(_locationController.text);
    final description = _capitalize(_descriptionController.text);
    final subtitle =
        '${widget.isFound ? 'Ditemukan' : 'Hilang'} di sekitar $location';

    // Metadata foto kamera pertama (untuk validasi ulang di server).
    ReportPhotoEntry? camera;
    for (final photo in _photos) {
      if (photo.isFromCamera) {
        camera = photo;
        break;
      }
    }

    // Prioritas titik: pin pilihan > posisi foto kamera > titik landmark
    // (perkiraan, agar tetap tampil di peta Modul 2).
    var latitude = _latitude ?? camera?.latitude;
    var longitude = _longitude ?? camera?.longitude;
    var approximate = _isLocationApproximate;
    final existingItem = widget.editItem;
    if (_coreLocked && existingItem != null) {
      // Lokasi dikunci selama verifikasi klaim: pakai nilai tersimpan.
      latitude = existingItem.latitude;
      longitude = existingItem.longitude;
      approximate = existingItem.isLocationApproximate;
    } else if (latitude == null || longitude == null) {
      final fallback = CampusLocations.getCoordinates(location);
      latitude = fallback.latitude;
      longitude = fallback.longitude;
      approximate = true;
    }
    final photos = _photos.map((p) => p.bytes).toList();
    final existingDetails = widget.editItem?.verificationDetails ?? const [];
    // Ciri rahasia hanya diisi penemu (laporan Ditemukan). Pemilik barang
    // menyebutkan cirinya saat mengajukan klaim, jadi tidak diminta dua kali.
    final secret = _noSecretDetail
        ? null
        : _optionalValue(_secretDetailController.text);
    final verificationDetails = !widget.isFound || _coreLocked
        ? existingDetails
        : (secret == null ? <String>[] : [secret]);
    // WhatsApp diambil dari Profil, hanya untuk penemu (dibuka ke pengklaim
    // setelah klaim disetujui). Pengklaim mengisinya di form klaim.
    final profileWhatsapp = _optionalValue(AppSession.whatsapp ?? '');
    final whatsapp = widget.isFound
        ? (profileWhatsapp ?? widget.editItem?.whatsapp)
        : widget.editItem?.whatsapp;
    final hasUnverifiedPhoto =
        widget.isFound && _photos.any((p) => p.isUnverified);
    final keepingNote = _keeping == ItemKeeping.atSecurityPost
        ? _optionalValue(_keepingNoteController.text)
        : null;

    final existing = widget.editItem;
    if (existing != null) {
      return existing.copyWith(
        nameItem: name,
        subtitle: subtitle,
        description: description,
        location: location,
        category: _category,
        category2: _category2,
        clearCategory2: _category2 == null,
        eventDate: _eventStart,
        eventEndDate: _useTimeRange ? _eventEnd : null,
        clearEventEndDate: !_useTimeRange,
        photos: photos,
        color: _optionalValue(_colorController.text),
        clearColor: _optionalValue(_colorController.text) == null,
        brand: _optionalValue(_brandController.text),
        clearBrand: _optionalValue(_brandController.text) == null,
        verificationDetails: verificationDetails,
        whatsapp: whatsapp,
        clearWhatsapp: whatsapp == null,
        keeping: _keeping,
        keepingNote: keepingNote,
        clearKeepingNote: keepingNote == null,
        latitude: latitude,
        longitude: longitude,
        isLocationApproximate: approximate,
        photoTakenAt: camera?.takenAt,
        photoLat: camera?.latitude,
        photoLng: camera?.longitude,
        hasUnverifiedPhoto: hasUnverifiedPhoto,
      );
    }

    return Item(
      id: 'rpt-${DateTime.now().microsecondsSinceEpoch}',
      nameItem: name,
      subtitle: subtitle,
      description: description,
      location: location,
      isFound: widget.isFound,
      category: _category!,
      category2: _category2,
      eventDate: _eventStart,
      eventEndDate: _useTimeRange ? _eventEnd : null,
      photos: photos,
      color: _optionalValue(_colorController.text),
      brand: _optionalValue(_brandController.text),
      reporter: AppSession.emailVerified
          ? 'Sivitas Unand (email terverifikasi)'
          : 'Pengguna Find!t',
      ownerId: userId,
      isOwner: true,
      verificationDetails: verificationDetails,
      whatsapp: whatsapp,
      latitude: latitude,
      longitude: longitude,
      isLocationApproximate: approximate,
      keeping: widget.isFound ? _keeping : null,
      keepingNote: keepingNote,
      photoTakenAt: camera?.takenAt,
      photoLat: camera?.latitude,
      photoLng: camera?.longitude,
      hasUnverifiedPhoto: hasUnverifiedPhoto,
    );
  }

  String _capitalize(String value) {
    final text = value.trim();
    if (text.isEmpty) return text;
    return text[0].toUpperCase() + text.substring(1);
  }

  String? _optionalValue(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  // =============================================================== Build
  //
  // Susunan mengikuti kanvas desain:
  //  - Hilang   : 1 Barang · 2 Kapan & di mana · 3 Foto
  //  - Ditemukan: Foto (kartu gelap) · Detail barang · Keberadaan barang ·
  //               Ciri rahasia untuk verifikasi

  @override
  Widget build(BuildContext context) {
    final locked = _coreLocked;
    final quickSource = _isQuickFound ? widget.prefillFrom : null;
    final sections = quickSource != null
        ? <Widget>[
            _buildPhotoCard(),
            if (_quickShowDetails)
              _buildFoundDetailsCard(locked)
            else ...[
              _buildQuickSummaryCard(),
              _buildQuickWhereCard(locked),
            ],
            _buildKeepingCard(),
            _buildSecretCard(locked),
          ]
        : widget.isFound
        ? <Widget>[
            _buildPhotoCard(),
            _buildFoundDetailsCard(locked),
            _buildKeepingCard(),
            _buildSecretCard(locked),
          ]
        : <Widget>[
            _buildItemCard(locked),
            _buildWhenWhereCard(locked),
            _buildPhotoCard(),
          ];

    return PopScope<Item>(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handlePop();
      },
      child: Scaffold(
        backgroundColor: ReportColors.background,
        body: Column(
          children: [
            ReportHeader(
              title: _isEdit
                  ? 'Ubah laporan'
                  : _isQuickFound
                  ? 'Saya menemukan barang ini'
                  : widget.isFound
                  ? 'Lapor barang ditemukan'
                  : 'Lapor barang hilang',
              subtitle: _isEdit
                  ? 'Perubahan tercatat di riwayat laporan'
                  : 'Isian bisa disimpan sebagai draf saat keluar',
              onBack: _isSubmitting ? null : _handlePop,
              trailing: ReportTag(
                widget.isFound ? 'TEMUAN' : 'HILANG',
                foreground: widget.isFound ? Colors.white : ReportColors.lost,
                background: widget.isFound
                    ? ReportColors.green
                    : ReportColors.lostTint,
              ),
            ),
            Expanded(
              child: Form(
                key: _formKey,
                autovalidateMode: _hasAttemptedSubmit
                    ? AutovalidateMode.onUserInteraction
                    : AutovalidateMode.disabled,
                // SingleChildScrollView (bukan ListView) agar SEMUA field
                // selalu dibangun dan ikut divalidasi, termasuk yang sedang
                // tergulir di luar layar.
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.prefillFrom case final source?) ...[
                        ReportBanner(
                          tone: ReportBannerTone.info,
                          icon: Icons.link,
                          text: _isQuickFound
                              ? 'Terhubung dengan laporan kehilangan '
                                    '"${source.nameItem}". Cukup foto barang, '
                                    'isi kapan & di mana ditemukan, dan di '
                                    'mana barang sekarang. Pemilik diberi tahu '
                                    'bila laporan cocok.'
                              : 'Nama, kategori, warna, dan merek terisi dari '
                                    'laporan "${source.nameItem}". Periksa lalu '
                                    'lengkapi sisanya.',
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (_pendingDraft case final draft?) ...[
                        _buildDraftBanner(draft),
                        const SizedBox(height: 14),
                      ],
                      if (locked) ...[
                        const ReportBanner(
                          icon: Icons.lock_outline,
                          text:
                              'Laporan ini sedang diverifikasi. Kategori, '
                              'lokasi, dan detail pembeda dikunci sampai klaim '
                              'selesai.',
                        ),
                        const SizedBox(height: 14),
                      ],
                      for (final section in sections) ...[
                        section,
                        const SizedBox(height: 14),
                      ],
                      if (_errorMessage != null) _buildErrorBox(),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: ReportBottomBar(
          buttonKey: const Key('submit-report'),
          label: _isEdit
              ? 'Simpan perubahan'
              : _isQuickFound
              ? 'Kirim temuan'
              : widget.isFound
              ? 'Publikasikan temuan'
              : 'Publikasikan laporan',
          busy: _isSubmitting,
          busyLabel: _photos.isEmpty
              ? 'Mengirim laporan...'
              : 'Mengunggah ${_photos.length} foto...',
          onPressed: _submitReport,
        ),
      ),
    );
  }

  // ------------------------------------------------------- Kartu: Hilang

  Widget _buildItemCard(bool locked) {
    return ReportSectionCard(
      step: 1,
      title: 'Barang apa yang hilang?',
      children: [
        _nameField(),
        _categoryField(locked),
        _descriptionField(),
        _colorBrandRow(),
      ],
    );
  }

  Widget _buildWhenWhereCard(bool locked) {
    return ReportSectionCard(
      step: 2,
      title: 'Kapan & di mana?',
      children: [
        _timeRangeSwitch(),
        _timeTiles(),
        _locationField(locked),
        _approximateCheckbox(locked),
      ],
    );
  }

  // ------------------------------------------- Kartu: mode ringkas temuan

  Widget _buildQuickSummaryCard() {
    final category = _category2 == null
        ? (_category ?? '-')
        : '${_category ?? '-'} · $_category2';
    final extras = [
      if (_colorController.text.trim().isNotEmpty) _colorController.text.trim(),
      if (_brandController.text.trim().isNotEmpty) _brandController.text.trim(),
    ].join(' · ');
    return ReportSectionCard(
      title: 'Barang yang kamu temukan',
      icon: Icons.inventory_2_outlined,
      children: [
        Text(
          _nameController.text.trim(),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: ReportColors.ink,
          ),
        ),
        Text(
          extras.isEmpty ? category : '$category · $extras',
          style: const TextStyle(fontSize: 13, color: ReportColors.muted),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('report-quick-edit-details'),
            onPressed: _isSubmitting
                ? null
                : () => setState(() => _quickShowDetails = true),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Barangnya sedikit berbeda? Ubah detail'),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickWhereCard(bool locked) {
    return ReportSectionCard(
      title: 'Kapan & di mana kamu menemukannya?',
      children: [_timeTiles(), _locationField(locked)],
    );
  }

  // ---------------------------------------------------- Kartu: Ditemukan

  Widget _buildFoundDetailsCard(bool locked) {
    return ReportSectionCard(
      title: 'Detail barang',
      children: [
        _nameField(),
        _categoryField(locked),
        _descriptionField(),
        _colorBrandRow(),
        _timeTiles(),
        _locationField(locked),
      ],
    );
  }

  Widget _buildKeepingCard() {
    return ReportSectionCard(
      title: 'Barang sekarang di mana? *',
      children: [
        Row(
          children: [
            Expanded(
              child: ReportOptionCard(
                key: const Key('report-keeping-withFinder'),
                icon: Icons.shopping_bag_outlined,
                label: 'Saya bawa',
                selected: _keeping == ItemKeeping.withFinder,
                onTap: _isSubmitting
                    ? null
                    : () => _setKeeping(ItemKeeping.withFinder),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ReportOptionCard(
                key: const Key('report-keeping-atSecurityPost'),
                icon: Icons.home_work_outlined,
                label: 'Dititipkan ke pos',
                selected: _keeping == ItemKeeping.atSecurityPost,
                onTap: _isSubmitting
                    ? null
                    : () => _setKeeping(ItemKeeping.atSecurityPost),
              ),
            ),
          ],
        ),
        if (_keeping == ItemKeeping.atSecurityPost)
          TextFormField(
            key: const Key('report-keeping-note'),
            controller: _keepingNoteController,
            enabled: !_isSubmitting,
            textCapitalization: TextCapitalization.sentences,
            maxLength: ReportRules.maxKeepingNoteLength,
            validator: (v) =>
                ReportRules.validateKeepingNote(v, required: true),
            decoration: reportInputDecoration(
              hint: 'Tempat penitipan, mis. Pos satpam Gedung F',
              prefixIcon: const Icon(Icons.location_city_outlined),
            ),
          ),
      ],
    );
  }

  void _setKeeping(ItemKeeping value) {
    setState(() {
      _keeping = _keeping == value ? null : value;
      _isDirty = true;
    });
  }

  // ------------------------------------------------------- Kartu: umum

  Widget _buildPhotoCard() {
    final photoStatus = _cameraPhotoStatus();
    return ReportSectionCard(
      step: widget.isFound ? null : 3,
      dark: widget.isFound,
      title: widget.isFound ? 'Foto barang *' : 'Foto (opsional)',
      trailing: Text(
        '${_photos.length} / ${ReportRules.maxPhotos}',
        style: TextStyle(
          fontSize: 12,
          color: widget.isFound ? ReportColors.onDeepMuted : ReportColors.muted,
        ),
      ),
      children: [
        ReportPhotoSection(
          photos: _photos,
          isFound: widget.isFound,
          isBusy: _isPickingPhoto || _isSubmitting,
          dark: widget.isFound,
          statusText: photoStatus?.text,
          statusIsWarning: photoStatus?.warning ?? false,
          onAdd: _addPhoto,
          onAddFromGallery: _allowGalleryFallback
              ? () => _addPhoto(fromGallery: true)
              : null,
          onRemove: _removePhoto,
          onBlur: _blurPhoto,
        ),
      ],
    );
  }

  /// Status foto kamera (FR-R11) untuk ditampilkan di bawah foto.
  CameraPhotoStatus? _cameraPhotoStatus() {
    if (!widget.isFound) return null;
    return CameraPhotoStatus.describe(
      _photos,
      now: DateTime.now(),
      reportLat: _latitude,
      reportLng: _longitude,
    );
  }

  /// Khusus laporan Ditemukan: ciri yang hanya diketahui pemilik asli,
  /// dipakai penemu untuk menilai jawaban pengklaim.
  Widget _buildSecretCard(bool locked) {
    final whatsapp = AppSession.whatsapp?.trim() ?? '';
    return ReportSectionCard(
      dark: true,
      icon: Icons.lock_outline,
      title: 'Ciri rahasia untuk verifikasi',
      subtitle:
          'Tulis ciri yang hanya diketahui pemilik asli. Tidak tampil publik; '
          'pengklaim harus menyebutkannya.',
      children: [
        ReportField(
          dark: true,
          label: 'Ciri rahasia',
          required: !_noSecretDetail,
          helper: 'Hanya kamu yang melihatnya saat meninjau klaim.',
          child: TextFormField(
            key: const Key('report-secret-detail'),
            controller: _secretDetailController,
            enabled: !_isSubmitting && !locked && !_noSecretDetail,
            minLines: 2,
            maxLines: 3,
            maxLength: ReportRules.maxSecretDetailLength,
            validator: _validateSecret,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: reportInputDecoration(
              dark: true,
              hint: 'mis. isi dompet, wallpaper HP, goresan di sudut',
            ),
          ),
        ),
        Theme(
          // Warna kotak centang di atas kartu gelap.
          data: Theme.of(context).copyWith(
            unselectedWidgetColor: ReportColors.onDeepMuted,
          ),
          child: CheckboxListTile(
            key: const Key('report-no-secret'),
            value: _noSecretDetail,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: ReportColors.limeText,
            checkColor: ReportColors.greenDeep,
            side: const BorderSide(color: ReportColors.onDeepMuted, width: 1.5),
            onChanged: _isSubmitting || locked
                ? null
                : (value) => setState(() {
                    _noSecretDetail = value ?? false;
                    _isDirty = true;
                  }),
            title: const Text(
              'Tidak ada ciri yang bisa dirahasiakan',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            subtitle: const Text(
              'Mis. payung polos atau botol tanpa tanda. Klaim akan dinilai '
              'dari alasan dan bukti pengklaim saja, jadi lebih mudah ditiru.',
              style: TextStyle(fontSize: 12, color: ReportColors.onDeepMuted),
            ),
          ),
        ),
        Text(
          whatsapp.isEmpty
              ? 'Nomor WhatsApp belum diisi di Profil. Isi di menu Akun agar '
                    'bisa bertukar kontak setelah klaim disetujui.'
              : 'WhatsApp dari Profil ($whatsapp) dibagikan hanya setelah '
                    'klaim disetujui dan kedua pihak setuju.',
          key: const Key('report-whatsapp-info'),
          style: const TextStyle(
            fontSize: 12,
            color: ReportColors.onDeepMuted,
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------- Field

  Widget _nameField() {
    return ReportField(
      label: 'Nama barang',
      required: true,
      child: TextFormField(
        key: const Key('report-name'),
        controller: _nameController,
        enabled: !_isSubmitting,
        maxLength: ReportRules.maxNameLength,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.next,
        validator: _validateName,
        decoration: reportInputDecoration(
          hint: widget.isFound
              ? 'mis. Dompet kulit coklat'
              : 'mis. Tumbler hijau',
        ),
      ),
    );
  }

  Widget _categoryField(bool locked) {
    return FormField<String>(
      key: const Key('report-category'),
      initialValue: _category,
      validator: (_) => Validators.reportCategory(_category),
      builder: (field) => ReportField(
        label: 'Kategori',
        required: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Semua kategori terlihat sekaligus (bukan baris geser), dan
            // contoh isi kategori terpilih ditampilkan di bawahnya.
            Wrap(
              key: const Key('report-category-list'),
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final category in ReportCategories.all)
                  ReportChoicePill(
                    label: category.name,
                    tooltip: category.examples,
                    selected: _category == category.name,
                    onSelected: _isSubmitting || locked
                        ? null
                        : (selected) => _setCategory(
                            field,
                            selected ? category.name : null,
                          ),
                  ),
              ],
            ),
            if (ReportCategories.byName(_category) case final selected?) ...[
              const SizedBox(height: 8),
              Text(
                'Contoh: ${selected.examples}',
                style: const TextStyle(fontSize: 12, color: ReportColors.muted),
              ),
            ] else if (_suggestedCategory case final suggestion?
                when !locked) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: ActionChip(
                  key: const Key('report-category-suggestion'),
                  avatar: const Icon(
                    Icons.auto_awesome_outlined,
                    size: 16,
                    color: ReportColors.green,
                  ),
                  label: Text('Saran: ${suggestion.name}'),
                  labelStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: ReportColors.green,
                  ),
                  backgroundColor: ReportColors.mint,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  onPressed: _isSubmitting
                      ? null
                      : () => _setCategory(field, suggestion.name),
                ),
              ),
            ],
            if (field.hasError) ...[
              const SizedBox(height: 6),
              Text(
                field.errorText!,
                style: const TextStyle(color: ReportColors.lost, fontSize: 12),
              ),
            ],
            if (_isSensitiveCategory) ...[
              const SizedBox(height: 10),
              const ReportBanner(
                icon: Icons.shield_outlined,
                text:
                    'Kategori ini rawan data pribadi. Jangan tulis nama atau '
                    'nomor kartu, dan samarkan KTM/ATM di foto.',
              ),
            ],
            // Kategori kedua tidak lagi diisi lewat form. Laporan lama yang
            // sudah punya kategori kedua tetap menampilkannya dan bisa
            // menghapusnya.
            if (_category2 case final second?) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: InputChip(
                  key: const Key('report-category2-legacy'),
                  label: Text('Kategori kedua: $second'),
                  labelStyle: const TextStyle(fontSize: 12),
                  onDeleted: _isSubmitting || locked
                      ? null
                      : () => setState(() {
                          _category2 = null;
                          _isDirty = true;
                        }),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _setCategory(FormFieldState<String> field, String? value) {
    field.didChange(value);
    setState(() {
      _category = value;
      if (_category2 == value) _category2 = null;
      _isDirty = true;
    });
  }

  Widget _descriptionField() {
    return ReportField(
      label: 'Deskripsi umum',
      required: true,
      helper:
          'Model, ukuran, isi, kondisi, stiker, atau nuansa warna (mis. '
          'navy). Ciri khusus simpan di bagian rahasia agar tidak ditiru.',
      child: TextFormField(
        key: const Key('report-description'),
        controller: _descriptionController,
        enabled: !_isSubmitting,
        minLines: 2,
        maxLines: 4,
        maxLength: ReportRules.maxDescriptionLength,
        textCapitalization: TextCapitalization.sentences,
        validator: _validateDescription,
        decoration: reportInputDecoration(
          hint: 'mis. Biru navy, ukuran sedang, ada stiker, resleting rusak',
        ),
      ),
    );
  }

  /// Warna dominan (pilihan kelompok baku) + merek (teks singkat).
  Widget _colorBrandRow() {
    final current = _colorController.text.trim();
    final legacy = current.isNotEmpty && ItemColorOptions.byName(current) == null
        ? current
        : null;
    final suggestion = current.isEmpty ? _suggestedColor : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReportField(
          label: 'Warna dominan',
          helper: 'Pilih kelompok warnanya. Nuansa spesifik (navy, maroon, '
              'dll.) tulis di deskripsi.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (suggestion != null) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: ActionChip(
                    key: const Key('report-color-suggestion'),
                    avatar: const Icon(
                      Icons.auto_awesome_outlined,
                      size: 16,
                      color: ReportColors.green,
                    ),
                    label: Text('Saran: ${suggestion.name}'),
                    labelStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: ReportColors.green,
                    ),
                    backgroundColor: ReportColors.mint,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    onPressed: _isSubmitting
                        ? null
                        : () => _setColor(suggestion.name),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Wrap(
                key: const Key('report-color-list'),
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in ItemColorOptions.all)
                    _ColorChip(
                      key: Key('report-color-${option.id}'),
                      option: option,
                      selected: current == option.name,
                      onTap: _isSubmitting
                          ? null
                          : () => _setColor(
                              current == option.name ? null : option.name,
                            ),
                    ),
                  if (legacy != null)
                    InputChip(
                      key: const Key('report-color-legacy'),
                      label: Text(legacy),
                      selected: true,
                      showCheckmark: false,
                      onDeleted: _isSubmitting ? null : () => _setColor(null),
                    ),
                ],
              ),
            ],
          ),
        ),
        ReportField(
          label: 'Merek',
          child: TextFormField(
            key: const Key('report-brand'),
            controller: _brandController,
            enabled: !_isSubmitting,
            textCapitalization: TextCapitalization.words,
            inputFormatters: [
              LengthLimitingTextInputFormatter(ReportRules.maxColorBrandLength),
            ],
            validator: (v) => ReportRules.validateColorBrand(v, field: 'Merek'),
            decoration: reportInputDecoration(
              hint: 'mis. Eiger. Kosongkan kalau tidak tahu',
            ),
          ),
        ),
      ],
    );
  }

  Widget _timeRangeSwitch() {
    return Container(
      decoration: BoxDecoration(
        color: ReportColors.background,
        borderRadius: BorderRadius.circular(ReportRadius.field),
      ),
      child: SwitchListTile(
        key: const Key('report-time-range'),
        value: _useTimeRange,
        activeThumbColor: Colors.white,
        activeTrackColor: ReportColors.green,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ReportRadius.field),
        ),
        onChanged: _isSubmitting
            ? null
            : (value) => setState(() {
                _useTimeRange = value;
                if (value && _eventEnd.isBefore(_eventStart)) {
                  _eventEnd = _eventStart;
                }
                _isDirty = true;
              }),
        title: const Text(
          'Tidak tahu waktu pastinya',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        subtitle: const Text(
          'Isi rentang waktu, mis. 10.00–13.00',
          style: TextStyle(fontSize: 12, color: ReportColors.muted),
        ),
      ),
    );
  }

  Widget _timeTiles() {
    final range = !widget.isFound && _useTimeRange;
    return ReportField(
      label: widget.isFound ? 'Waktu ditemukan' : 'Waktu hilang',
      required: true,
      child: Row(
        children: [
          Expanded(
            child: ReportDateTimeTile(
              key: const Key('report-time-start'),
              caption: range ? 'Dari' : 'Tanggal & jam',
              value: Item.formatDateTime(_eventStart),
              onTap: _isSubmitting ? null : _selectStart,
            ),
          ),
          if (range) ...[
            const SizedBox(width: 10),
            Expanded(
              child: ReportDateTimeTile(
                key: const Key('report-time-end'),
                caption: 'Sampai',
                value: Item.formatDateTime(_eventEnd),
                onTap: _isSubmitting ? null : _selectEnd,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _locationField(bool locked) {
    final hasPin = _latitude != null && _longitude != null;
    return ReportField(
      label: widget.isFound ? 'Lokasi ditemukan' : 'Perkiraan lokasi hilang',
      required: true,
      helper: widget.isFound
          ? null
          : 'Pilih tempat barang kemungkinan hilang, bukan lokasi Anda '
                'sekarang.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const Key('report-location'),
            controller: _locationController,
            enabled: !_isSubmitting && !locked,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [
              LengthLimitingTextInputFormatter(ReportRules.maxLocationLength),
            ],
            validator: ReportRules.validateLocation,
            decoration: reportInputDecoration(
              hint: 'Nama gedung / area kampus',
              prefixIcon: Icon(
                Icons.location_on_outlined,
                color: ReportColors.typeColor(widget.isFound),
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: const Key('report-use-gps'),
                    tooltip: widget.isFound
                        ? 'Gunakan lokasi saya (GPS)'
                        : 'Saya masih di lokasi kehilangan (GPS)',
                    onPressed: _isSubmitting || _isLocating || locked
                        ? null
                        : _useCurrentLocation,
                    icon: _isLocating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(
                            Icons.my_location,
                            color: ReportColors.green,
                          ),
                  ),
                  IconButton(
                    key: const Key('report-pick-map'),
                    tooltip: 'Pilih di peta kampus',
                    onPressed: _isSubmitting || locked
                        ? null
                        : _openLocationPicker,
                    icon: const Icon(
                      Icons.map_outlined,
                      color: ReportColors.green,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_landmarkSuggestions() case final suggestions
              when suggestions.isNotEmpty && !locked) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 34,
            child: ListView(
              key: const Key('report-landmark-suggestions'),
              scrollDirection: Axis.horizontal,
              children: [
                for (final landmark in suggestions)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      label: Text(landmark),
                      labelStyle: const TextStyle(
                        fontSize: 11,
                        color: ReportColors.ink,
                      ),
                      backgroundColor: ReportColors.surface,
                      side: const BorderSide(color: Color(0xFFD3E0DA)),
                      shape: const StadiumBorder(),
                      visualDensity: VisualDensity.compact,
                      onPressed: _isSubmitting || locked
                          ? null
                          : () => _selectLandmark(landmark),
                    ),
                  ),
              ],
            ),
          ),
          ],
          if (hasPin) ...[
            const SizedBox(height: 8),
            Container(
              key: const Key('report-pin-info'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: ReportColors.mint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle,
                    size: 14,
                    color: ReportColors.green,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Titik di peta: ${_latitude!.toStringAsFixed(5)}, '
                      '${_longitude!.toStringAsFixed(5)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: ReportColors.green,
                      ),
                    ),
                  ),
                  if (!locked)
                    TextButton(
                      onPressed: _isSubmitting ? null : _clearPin,
                      style: TextButton.styleFrom(
                        foregroundColor: ReportColors.green,
                        visualDensity: VisualDensity.compact,
                        textStyle: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: const Text('Hapus titik'),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _approximateCheckbox(bool locked) {
    return CheckboxListTile(
      key: const Key('report-location-approx'),
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      activeColor: ReportColors.green,
      value: _isLocationApproximate,
      onChanged: _isSubmitting || locked
          ? null
          : (value) => setState(() {
              _isLocationApproximate = value ?? false;
              _isDirty = true;
            }),
      title: const Text(
        'Saya tidak yakin lokasi pastinya',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      subtitle: const Text(
        'Laporan ditandai "lokasi perkiraan".',
        style: TextStyle(fontSize: 12, color: ReportColors.muted),
      ),
    );
  }

  // ------------------------------------------------------ Banner & error

  Widget _buildDraftBanner(ReportDraft draft) {
    return ReportBanner(
      key: const Key('report-draft-banner'),
      tone: ReportBannerTone.success,
      icon: Icons.description_outlined,
      text: 'Ada draf tersimpan (${Item.formatDateTime(draft.savedAt)}).',
      action: Wrap(
        spacing: 8,
        children: [
          FilledButton(
            key: const Key('report-draft-use'),
            onPressed: () => _applyDraft(draft),
            style: FilledButton.styleFrom(
              backgroundColor: ReportColors.green,
              visualDensity: VisualDensity.compact,
            ),
            child: const Text('Lanjutkan draf'),
          ),
          TextButton(
            onPressed: _discardDraft,
            style: TextButton.styleFrom(
              foregroundColor: ReportColors.greenDeep,
              visualDensity: VisualDensity.compact,
            ),
            child: const Text('Buang'),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBox() {
    return ReportBanner(
      key: _errorBoxKey,
      tone: ReportBannerTone.danger,
      icon: Icons.error_outline,
      text: _errorMessage!,
      action: _canRetry
          ? OutlinedButton.icon(
              key: const Key('report-retry'),
              onPressed: _isSubmitting ? null : _submitReport,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Coba kirim lagi'),
              style: OutlinedButton.styleFrom(
                foregroundColor: ReportColors.lost,
                side: const BorderSide(color: ReportColors.lost),
                visualDensity: VisualDensity.compact,
              ),
            )
          : null,
    );
  }
}

/// Chip kelompok warna dengan lingkaran contoh warna.
class _ColorChip extends StatelessWidget {
  const _ColorChip({
    super.key,
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final ItemColorOption option;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isMotif = option.id == 'motif';
    final swatch = Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isMotif ? null : Color(option.swatch),
        gradient: isMotif
            ? const SweepGradient(
                colors: [
                  Color(0xFFC62828),
                  Color(0xFFF2C230),
                  Color(0xFF2E7D32),
                  Color(0xFF1E4DB7),
                  Color(0xFFC62828),
                ],
              )
            : null,
        border: Border.all(color: const Color(0x33000000)),
      ),
    );
    return Semantics(
      selected: selected,
      button: true,
      label: 'Warna ${option.name}',
      excludeSemantics: true,
      child: ChoiceChip(
        avatar: swatch,
        label: Text(option.name),
        selected: selected,
        showCheckmark: false,
        onSelected: onTap == null ? null : (_) => onTap!(),
        labelStyle: TextStyle(
          color: selected ? Colors.white : ReportColors.ink,
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
        ),
        backgroundColor: ReportColors.surface,
        selectedColor: ReportColors.green,
        disabledColor: ReportColors.surface,
        side: BorderSide(
          color: selected ? ReportColors.green : const Color(0xFFD3E0DA),
        ),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      ),
    );
  }
}