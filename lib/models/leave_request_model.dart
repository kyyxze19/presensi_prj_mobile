import 'dart:typed_data';

import '../core/utils/formatters.dart';

/// File lampiran yang dipilih pengguna sebelum dikirim melalui multipart `POST /api/leave-requests`.
class PickedAttachment {
  final String fileName;
  final Uint8List bytes;
  final int sizeBytes;
  final String? path;

  const PickedAttachment({
    required this.fileName,
    required this.bytes,
    required this.sizeBytes,
    this.path,
  });

  /// Ekstensi file huruf kecil tanpa titik (contoh: `pdf`, `jpg`, `png`).
  String get extension {
    final trimmed = fileName.trim();
    final dotIdx = trimmed.lastIndexOf('.');
    if (dotIdx <= 0 || dotIdx == trimmed.length - 1) return '';
    return trimmed.substring(dotIdx + 1).toLowerCase();
  }

  /// Format ukuran file yang mudah dibaca (`KB` atau `MB`).
  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    final kb = sizeBytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(2)} MB';
  }
}

/// Validator sisi klien yang selaras 100% dengan aturan `LeaveRequestController@store` Laravel:
/// - `jenis_pengajuan`: `Izin` atau `Sakit`
/// - `tanggal_selesai`: `after_or_equal:tanggal_mulai`
/// - `alasan`: wajib diisi, maksimal 1000 karakter
/// - `lampiran`: opsional, ekstensi `pdf, jpg, jpeg, png`, maksimal `2048 KB` (2 MB)
class LeaveRequestValidator {
  const LeaveRequestValidator._();

  static const List<String> allowedTypes = ['Izin', 'Sakit'];
  static const List<String> allowedExtensions = ['pdf', 'jpg', 'jpeg', 'png'];
  static const int maxAttachmentBytes = 2 * 1024 * 1024; // 2048 KB = 2 MB
  static const int maxReasonLength = 1000;

  static String? validateType(String? jenisPengajuan) {
    final value = jenisPengajuan?.trim() ?? '';
    if (!allowedTypes.contains(value)) {
      return 'Jenis pengajuan harus dipilih (Izin atau Sakit).';
    }
    return null;
  }

  static String? validateDateRange(DateTime? startDate, DateTime? endDate) {
    if (startDate == null) {
      return 'Tanggal mulai wajib dipilih.';
    }
    if (endDate == null) {
      return 'Tanggal selesai wajib dipilih.';
    }
    final normalizedStart = DateTime(
      startDate.year,
      startDate.month,
      startDate.day,
    );
    final normalizedEnd = DateTime(endDate.year, endDate.month, endDate.day);
    if (normalizedEnd.isBefore(normalizedStart)) {
      return 'Tanggal selesai tidak boleh lebih awal daripada tanggal mulai.';
    }
    return null;
  }

  static String? validateReason(String? reason) {
    final trimmed = reason?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Alasan atau keterangan pengajuan wajib diisi.';
    }
    if (trimmed.length > maxReasonLength) {
      return 'Alasan tidak boleh melebihi $maxReasonLength karakter.';
    }
    return null;
  }

  static String? validateAttachment(PickedAttachment? attachment) {
    if (attachment == null) return null;

    if (attachment.fileName.trim().isEmpty) {
      return 'Nama file lampiran tidak valid.';
    }
    if (attachment.sizeBytes <= 0 || attachment.bytes.isEmpty) {
      return 'File lampiran kosong atau tidak dapat dibaca.';
    }
    final ext = attachment.extension;
    if (!allowedExtensions.contains(ext)) {
      return 'Format lampiran ".$ext" tidak didukung. Gunakan file PDF, JPG, JPEG, atau PNG.';
    }
    if (attachment.sizeBytes > maxAttachmentBytes) {
      return 'Ukuran lampiran (${attachment.formattedSize}) melebihi batas maksimal 2 MB.';
    }
    return null;
  }
}

/// Model data Pengajuan Izin dan Sakit dari backend Laravel (`leave_requests`).
class LeaveRequestModel {
  final int idLeaveRequest;
  final int idEmployee;
  final String jenisPengajuan;
  final String tanggalMulai;
  final String tanggalSelesai;
  final String alasan;
  final String? lampiranPath;
  final String? lampiranUrl;
  final String statusPengajuan;
  final String? catatanHr;
  final int? verifiedBy;
  final String? verifierName;
  final String? verifiedAt;
  final String? createdAt;
  final String? employeeName;
  final String? employeeCode;
  final String? departmentName;

  const LeaveRequestModel({
    required this.idLeaveRequest,
    required this.idEmployee,
    required this.jenisPengajuan,
    required this.tanggalMulai,
    required this.tanggalSelesai,
    required this.alasan,
    this.lampiranPath,
    this.lampiranUrl,
    required this.statusPengajuan,
    this.catatanHr,
    this.verifiedBy,
    this.verifierName,
    this.verifiedAt,
    this.createdAt,
    this.employeeName,
    this.employeeCode,
    this.departmentName,
  });

  factory LeaveRequestModel.fromJson(Map<String, dynamic> json) {
    int? parseNullableInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString());
    }

    String? parseNonEmptyString(dynamic v) {
      final s = v?.toString().trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    final employee = json['employee'] is Map<String, dynamic>
        ? json['employee'] as Map<String, dynamic>
        : null;
    final department = employee?['department'] is Map<String, dynamic>
        ? employee!['department'] as Map<String, dynamic>
        : null;
    final verifier = json['verifier'] is Map<String, dynamic>
        ? json['verifier'] as Map<String, dynamic>
        : null;

    return LeaveRequestModel(
      idLeaveRequest:
          parseNullableInt(json['id_leave_request'] ?? json['id']) ?? 0,
      idEmployee: parseNullableInt(json['id_employee']) ?? 0,
      jenisPengajuan: parseNonEmptyString(json['jenis_pengajuan']) ?? 'Izin',
      tanggalMulai: json['tanggal_mulai']?.toString() ?? '',
      tanggalSelesai: json['tanggal_selesai']?.toString() ?? '',
      alasan: json['alasan']?.toString() ?? '',
      lampiranPath: parseNonEmptyString(
        json['lampiran_path'] ?? json['lampiran'],
      ),
      lampiranUrl: parseNonEmptyString(json['lampiran_url']),
      statusPengajuan:
          parseNonEmptyString(json['status_pengajuan']) ?? 'Menunggu',
      catatanHr: parseNonEmptyString(json['catatan_hr']),
      verifiedBy: parseNullableInt(json['verified_by']),
      verifierName: parseNonEmptyString(verifier?['username']),
      verifiedAt: parseNonEmptyString(json['verified_at']),
      createdAt: parseNonEmptyString(json['created_at']),
      employeeName: parseNonEmptyString(employee?['nama_karyawan']),
      employeeCode: parseNonEmptyString(employee?['employee_code']),
      departmentName:
          parseNonEmptyString(department?['nama_departemen']) ??
          parseNonEmptyString(employee?['unit_kerja']),
    );
  }

  String get displayEmployeeName => employeeName ?? 'Karyawan #$idEmployee';

  bool get isPending => statusPengajuan.trim().toLowerCase() == 'menunggu';
  bool get isApproved => statusPengajuan.trim().toLowerCase() == 'disetujui';
  bool get isRejected => statusPengajuan.trim().toLowerCase() == 'ditolak';

  bool get hasAttachment => lampiranPath != null || lampiranUrl != null;

  String get attachmentFileName {
    final source = lampiranPath ?? lampiranUrl ?? '';
    if (source.isEmpty) return '-';
    final segments = source.split(RegExp(r'[/\\]'));
    final last = segments.isNotEmpty ? segments.last.trim() : source;
    return last.isEmpty ? source : last;
  }

  /// Ekstensi file lampiran huruf kecil tanpa titik (contoh: `pdf`, `jpg`, `png`).
  String get attachmentExtension {
    final name = attachmentFileName.trim();
    if (name.isEmpty || name == '-') return '';
    final dotIdx = name.lastIndexOf('.');
    if (dotIdx <= 0 || dotIdx == name.length - 1) return '';
    return name.substring(dotIdx + 1).toLowerCase();
  }

  bool get isPdfAttachment => attachmentExtension == 'pdf';

  bool get isImageAttachment =>
      attachmentExtension == 'jpg' ||
      attachmentExtension == 'jpeg' ||
      attachmentExtension == 'png';

  /// Label jenis file yang mudah dibaca oleh pengguna.
  String get attachmentTypeLabel {
    switch (attachmentExtension) {
      case 'pdf':
        return 'Dokumen PDF';
      case 'jpg':
      case 'jpeg':
        return 'Gambar JPG';
      case 'png':
        return 'Gambar PNG';
      default:
        if (attachmentExtension.isNotEmpty) {
          return 'File ${attachmentExtension.toUpperCase()}';
        }
        return 'Dokumen Lampiran';
    }
  }

  int get jumlahHari {
    final start = DateTime.tryParse(tanggalMulai);
    final end = DateTime.tryParse(tanggalSelesai);
    if (start == null || end == null) return 1;
    final s = DateTime(start.year, start.month, start.day);
    final e = DateTime(end.year, end.month, end.day);
    final diff = e.difference(s).inDays + 1;
    return diff < 1 ? 1 : diff;
  }

  String get formattedTanggalMulai =>
      AppFormatters.formatShortDateFromIso(tanggalMulai);

  String get formattedTanggalSelesai =>
      AppFormatters.formatShortDateFromIso(tanggalSelesai);

  String get formattedRentangTanggal {
    final startIso = tanggalMulai.length >= 10
        ? tanggalMulai.substring(0, 10)
        : tanggalMulai;
    final endIso = tanggalSelesai.length >= 10
        ? tanggalSelesai.substring(0, 10)
        : tanggalSelesai;
    if (startIso == endIso) {
      return formattedTanggalMulai;
    }
    return '$formattedTanggalMulai - $formattedTanggalSelesai';
  }

  String get formattedCreatedAt {
    if (createdAt == null) return '-';
    final parsed = DateTime.tryParse(createdAt!);
    if (parsed == null) return createdAt!;
    final local = parsed.toLocal();
    return '${local.day} ${AppFormatters.monthName(local.month)} ${local.year}, '
        '${AppFormatters.twoDigits(local.hour)}:${AppFormatters.twoDigits(local.minute)} WIB';
  }

  String get formattedVerifiedAt {
    if (verifiedAt == null) return '-';
    final parsed = DateTime.tryParse(verifiedAt!);
    if (parsed == null) return verifiedAt!;
    final local = parsed.toLocal();
    return '${local.day} ${AppFormatters.monthName(local.month)} ${local.year}, '
        '${AppFormatters.twoDigits(local.hour)}:${AppFormatters.twoDigits(local.minute)} WIB';
  }
}

/// File lampiran biner yang berhasil diambil secara terautentikasi dari
/// `GET /api/leave-requests/{id}/attachment` (preview maupun download).
class LeaveAttachmentFile {
  final String filename;
  final String contentType;
  final Uint8List bytes;

  const LeaveAttachmentFile({
    required this.filename,
    required this.contentType,
    required this.bytes,
  });

  /// MIME type utama tanpa parameter charset/boundary.
  String get normalizedContentType =>
      contentType.split(';').first.trim().toLowerCase();

  bool get isPdf => normalizedContentType == 'application/pdf';

  bool get isJpeg =>
      normalizedContentType == 'image/jpeg' ||
      normalizedContentType == 'image/jpg';

  bool get isPng => normalizedContentType == 'image/png';

  bool get isImage => isJpeg || isPng;

  String get fileTypeLabel {
    if (isPdf) return 'Dokumen PDF';
    if (isJpeg) return 'Gambar JPG';
    if (isPng) return 'Gambar PNG';
    return 'Dokumen Lampiran';
  }

  String get formattedSize {
    final sizeBytes = bytes.length;
    if (sizeBytes < 1024) return '$sizeBytes B';
    final kb = sizeBytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(2)} MB';
  }
}
