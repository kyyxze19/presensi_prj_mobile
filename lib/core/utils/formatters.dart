/// Utilitas pemformatan tanggal, waktu, bulan, dan nilai nullable secara konsisten.
class AppFormatters {
  const AppFormatters._();

  static const List<String> indonesianDays = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];

  static const List<String> indonesianMonths = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  static String twoDigits(int n) => n.toString().padLeft(2, '0');

  static String monthName(int month) {
    return indonesianMonths[(month - 1).clamp(0, 11)];
  }

  static String formatIndonesianDate(DateTime dt) {
    final dayName = indonesianDays[dt.weekday - 1];
    final month = indonesianMonths[dt.month - 1];
    return '$dayName, ${dt.day} $month ${dt.year}';
  }

  static String formatClockWib(DateTime dt) {
    return '${twoDigits(dt.hour)}:${twoDigits(dt.minute)}:${twoDigits(dt.second)} WIB';
  }

  static String formatNullableInt(int? value) =>
      value == null ? '-' : value.toString();

  static String formatGreeting(DateTime dt) {
    final hour = dt.hour;
    if (hour >= 4 && hour < 11) return 'Selamat Pagi';
    if (hour >= 11 && hour < 15) return 'Selamat Siang';
    if (hour >= 15 && hour < 18) return 'Selamat Sore';
    return 'Selamat Malam';
  }

  /// Format string tanggal ISO (`YYYY-MM-DD` atau ISO-8601) ke format lengkap Indonesia.
  static String formatIndonesianDateFromIso(String? isoDate) {
    if (isoDate == null || isoDate.trim().isEmpty) return '-';
    final parsed = DateTime.tryParse(isoDate.trim());
    if (parsed == null) return isoDate.trim();
    return formatIndonesianDate(parsed.toLocal());
  }

  /// Format string tanggal ISO ke format ringkas (`12 Mei 2025`).
  static String formatShortDateFromIso(String? isoDate) {
    if (isoDate == null || isoDate.trim().isEmpty) return '-';
    final parsed = DateTime.tryParse(isoDate.trim());
    if (parsed == null) return isoDate.trim();
    final local = parsed.toLocal();
    return '${local.day} ${monthName(local.month)} ${local.year}';
  }

  /// Format durasi dalam menit menjadi teks terbaca (`1 jam 30 menit` / `45 menit`).
  static String formatDurationMinutes(int? minutes) {
    if (minutes == null) return '-';
    if (minutes <= 0) return '0 menit';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h > 0 && m > 0) return '$h jam $m menit';
    if (h > 0) return '$h jam';
    return '$m menit';
  }

  /// Format string jam (`HH:mm:ss`, `HH:mm`, atau ISO timestamp) menjadi `HH:mm WIB`.
  static String formatTimeHm(String? rawTime) {
    if (rawTime == null || rawTime.trim().isEmpty) return '-';
    final trimmed = rawTime.trim();
    final isoParsed = DateTime.tryParse(trimmed);
    if (isoParsed != null) {
      final local = isoParsed.toLocal();
      return '${twoDigits(local.hour)}:${twoDigits(local.minute)} WIB';
    }
    final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(trimmed);
    if (match != null) {
      final hh = match.group(1)!.padLeft(2, '0');
      final mm = match.group(2)!;
      return '$hh:$mm WIB';
    }
    return trimmed;
  }

  /// Format DateTime lokal menjadi `YYYY-MM-DD`.
  static String toIsoDate(DateTime dt) {
    return '${dt.year}-${twoDigits(dt.month)}-${twoDigits(dt.day)}';
  }
}
