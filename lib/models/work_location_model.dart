/// Validator input form Lokasi Kerja & Geofence sesuai `WorkLocationController.php`.
class WorkLocationValidator {
  const WorkLocationValidator._();

  static const int maxNameLength = 100;
  static const double minLatitude = -90.0;
  static const double maxLatitude = 90.0;
  static const double minLongitude = -180.0;
  static const double maxLongitude = 180.0;
  static const int minRadiusMeter = 10;
  static const int maxRadiusMeter = 10000;
  static const List<String> validStatuses = ['Aktif', 'Tidak Aktif'];

  static String? validateNamaLokasi(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Nama lokasi wajib diisi.';
    }
    if (trimmed.length > maxNameLength) {
      return 'Nama lokasi maksimal $maxNameLength karakter.';
    }
    return null;
  }

  static String? validateLatitude(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Latitude wajib diisi.';
    }
    final parsed = double.tryParse(trimmed);
    if (parsed == null || !parsed.isFinite) {
      return 'Latitude harus berupa angka desimal valid (gunakan titik).';
    }
    if (parsed < minLatitude || parsed > maxLatitude) {
      return 'Latitude harus berada di antara -90 sampai 90.';
    }
    return null;
  }

  static String? validateLongitude(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Longitude wajib diisi.';
    }
    final parsed = double.tryParse(trimmed);
    if (parsed == null || !parsed.isFinite) {
      return 'Longitude harus berupa angka desimal valid (gunakan titik).';
    }
    if (parsed < minLongitude || parsed > maxLongitude) {
      return 'Longitude harus berada di antara -180 sampai 180.';
    }
    return null;
  }

  static String? validateRadiusMeter(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Radius geofence (meter) wajib diisi.';
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null) {
      return 'Radius geofence harus berupa bilangan bulat (meter).';
    }
    if (parsed < minRadiusMeter || parsed > maxRadiusMeter) {
      return 'Radius geofence harus antara $minRadiusMeter sampai $maxRadiusMeter meter.';
    }
    return null;
  }

  static String? validateStatus(String? value) {
    final trimmed = value?.trim() ?? '';
    if (!validStatuses.contains(trimmed)) {
      return 'Status lokasi harus Aktif atau Tidak Aktif.';
    }
    return null;
  }
}

/// Model data lokasi kerja dari backend Laravel
class WorkLocationModel {
  final int idLocation;
  final String namaLokasi;
  final String? alamat;
  final double latitude;
  final double longitude;
  final int radiusMeter;
  final String statusLokasi;

  const WorkLocationModel({
    required this.idLocation,
    required this.namaLokasi,
    this.alamat,
    required this.latitude,
    required this.longitude,
    required this.radiusMeter,
    required this.statusLokasi,
  });

  bool get isActive => statusLokasi.trim().toLowerCase() == 'aktif';

  String get formattedCoordinates =>
      '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';

  factory WorkLocationModel.fromJson(Map<String, dynamic> json) {
    return WorkLocationModel(
      idLocation: json['id_location'] is int
          ? json['id_location'] as int
          : int.tryParse(json['id_location']?.toString() ?? '1') ?? 1,
      namaLokasi: json['nama_lokasi']?.toString() ?? 'Kantor',
      alamat: json['alamat']?.toString(),
      latitude: json['latitude'] is num
          ? (json['latitude'] as num).toDouble()
          : double.tryParse(json['latitude']?.toString() ?? '0.0') ?? 0.0,
      longitude: json['longitude'] is num
          ? (json['longitude'] as num).toDouble()
          : double.tryParse(json['longitude']?.toString() ?? '0.0') ?? 0.0,
      radiusMeter: json['radius_meter'] is int
          ? json['radius_meter'] as int
          : int.tryParse(json['radius_meter']?.toString() ?? '100') ?? 100,
      statusLokasi: json['status_lokasi']?.toString() ?? 'Aktif',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id_location': idLocation,
      'nama_lokasi': namaLokasi,
      'alamat': alamat,
      'latitude': latitude,
      'longitude': longitude,
      'radius_meter': radiusMeter,
      'status_lokasi': statusLokasi,
    };
  }
}
