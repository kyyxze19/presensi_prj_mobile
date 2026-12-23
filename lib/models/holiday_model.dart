import '../core/utils/formatters.dart';

/// Validator input Hari Libur sesuai kontrak `HolidayController.php`.
class HolidayValidator {
  const HolidayValidator._();

  static const int maxNameLength = 150;
  static const int minYear = 2000;
  static const int maxYear = 2100;
  static const List<String> validTypes = [
    'Nasional',
    'Cuti Bersama',
    'Perusahaan',
  ];
  static const List<String> validScopes = ['reguler', 'semua', 'departemen'];
  static const List<String> validStatuses = ['Aktif', 'Tidak Aktif'];

  static final RegExp _isoDateRegex = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static String? validateTanggal(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Tanggal hari libur wajib diisi.';
    }
    if (!_isoDateRegex.hasMatch(trimmed) ||
        DateTime.tryParse(trimmed) == null) {
      return 'Format tanggal harus YYYY-MM-DD.';
    }
    return null;
  }

  static String? validateNamaLibur(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Nama hari libur wajib diisi.';
    }
    if (trimmed.length > maxNameLength) {
      return 'Nama hari libur maksimal $maxNameLength karakter.';
    }
    return null;
  }

  static String? validateJenisLibur(String? value) {
    final trimmed = value?.trim() ?? '';
    if (!validTypes.contains(trimmed)) {
      return 'Jenis libur harus Nasional, Cuti Bersama, atau Perusahaan.';
    }
    return null;
  }

  static String? validateBerlakuUntuk(String? value) {
    final trimmed = value?.trim().toLowerCase() ?? '';
    if (!validScopes.contains(trimmed)) {
      return 'Cakupan harus reguler, semua, atau departemen.';
    }
    return null;
  }

  static String? validateDepartmentForScope({
    required String berlakuUntuk,
    required int? idDepartment,
  }) {
    if (berlakuUntuk.trim().toLowerCase() == 'departemen' &&
        (idDepartment == null || idDepartment <= 0)) {
      return 'Departemen wajib dipilih jika berlaku untuk departemen.';
    }
    return null;
  }

  static String? validateStatus(String? value) {
    final trimmed = value?.trim() ?? '';
    if (!validStatuses.contains(trimmed)) {
      return 'Status libur harus Aktif atau Tidak Aktif.';
    }
    return null;
  }
}

/// Model data hari libur perusahaan/nasional dari backend Laravel (`GET /api/holidays`).
class HolidayModel {
  final int idHoliday;
  final String tanggal;
  final String namaLibur;
  final String? jenisLibur;
  final String? berlakuUntuk;
  final int? idDepartment;
  final String? departmentName;
  final String statusLibur;
  final String? keterangan;

  const HolidayModel({
    required this.idHoliday,
    required this.tanggal,
    required this.namaLibur,
    this.jenisLibur,
    this.berlakuUntuk,
    this.idDepartment,
    this.departmentName,
    required this.statusLibur,
    this.keterangan,
  });

  bool get isActive => statusLibur.trim().toLowerCase() == 'aktif';

  factory HolidayModel.fromJson(Map<String, dynamic> json) {
    final department = json['department'] is Map<String, dynamic>
        ? json['department'] as Map<String, dynamic>
        : null;

    String normalizeDate(dynamic raw) {
      final str = raw?.toString().trim() ?? '';
      if (str.length >= 10 && RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(str)) {
        return str.substring(0, 10);
      }
      return str;
    }

    return HolidayModel(
      idHoliday: json['id_holiday'] is int
          ? json['id_holiday'] as int
          : int.tryParse(
                  (json['id_holiday'] ?? json['id'])?.toString() ?? '0',
                ) ??
                0,
      tanggal: normalizeDate(json['tanggal']),
      namaLibur: json['nama_libur']?.toString().trim() ?? 'Hari Libur',
      jenisLibur: json['jenis_libur']?.toString(),
      berlakuUntuk: json['berlaku_untuk']?.toString(),
      idDepartment: json['id_department'] is int
          ? json['id_department'] as int
          : int.tryParse(json['id_department']?.toString() ?? ''),
      departmentName: department?['nama_departemen']?.toString(),
      statusLibur: json['status_libur']?.toString() ?? 'Aktif',
      keterangan: json['keterangan']?.toString(),
    );
  }

  DateTime? get parsedDate => DateTime.tryParse(tanggal);

  String get formattedTanggal =>
      AppFormatters.formatIndonesianDateFromIso(tanggal);

  String get formattedShortTanggal =>
      AppFormatters.formatShortDateFromIso(tanggal);

  String get berlakuUntukLabel {
    final raw = (berlakuUntuk ?? '').trim().toLowerCase();
    if (raw == 'semua') return 'Semua Karyawan';
    if (raw == 'reguler') return 'Jadwal Reguler';
    if (raw == 'shift') return 'Jadwal Shift';
    if (raw == 'departemen') {
      if (departmentName != null && departmentName!.trim().isNotEmpty) {
        return 'Departemen $departmentName';
      }
      if (idDepartment != null) {
        return 'Departemen #$idDepartment';
      }
      return 'Departemen';
    }
    if (berlakuUntuk != null && berlakuUntuk!.trim().isNotEmpty) {
      return berlakuUntuk!.trim();
    }
    return 'Perusahaan';
  }
}
