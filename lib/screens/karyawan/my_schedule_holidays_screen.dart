import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/holiday_model.dart';
import '../../models/user_model.dart';
import '../../models/work_schedule_model.dart';
import '../../services/schedule_holiday_service.dart';
import '../../widgets/enterprise_components.dart';
import '../../widgets/state_feedback_views.dart';

/// Halaman Jadwal Kerja Pribadi (`GET /api/my-schedule`) & Kalender Hari Libur (`GET /api/holidays`).
/// Seluruh jam kerja, hari kerja, dan hari libur bersumber dari backend Laravel (tanpa hardcode).
class MyScheduleHolidaysScreen extends StatefulWidget {
  final UserModel user;
  final ScheduleHolidayService? service;
  final DateTime? initialFocusedMonth;

  const MyScheduleHolidaysScreen({
    super.key,
    required this.user,
    this.service,
    this.initialFocusedMonth,
  });

  @override
  State<MyScheduleHolidaysScreen> createState() =>
      _MyScheduleHolidaysScreenState();
}

class _MyScheduleHolidaysScreenState extends State<MyScheduleHolidaysScreen> {
  late final ScheduleHolidayService _service;
  late DateTime _focusedMonth;

  bool _isLoadingSchedule = true;
  String? _scheduleError;
  MyScheduleModel? _mySchedule;

  bool _isLoadingHolidays = true;
  String? _holidaysError;
  List<HolidayModel> _holidays = const [];

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? ScheduleHolidayService();
    final base = widget.initialFocusedMonth ?? DateTime.now();
    _focusedMonth = DateTime(base.year, base.month, 1);
    _loadAll();
  }

  Future<void> _loadAll() async {
    await Future.wait([_loadSchedule(), _loadHolidays()]);
  }

  Future<void> _loadSchedule() async {
    setState(() {
      _isLoadingSchedule = true;
      _scheduleError = null;
    });

    final result = await _service.fetchMySchedule();
    if (!mounted) return;

    setState(() {
      _isLoadingSchedule = false;
      if (result.isSuccess) {
        _mySchedule = result.data;
        _scheduleError = null;
      } else {
        _scheduleError = result.message;
      }
    });
  }

  Future<void> _loadHolidays() async {
    setState(() {
      _isLoadingHolidays = true;
      _holidaysError = null;
    });

    final result = await _service.fetchHolidays(
      bulan: _focusedMonth.month,
      tahun: _focusedMonth.year,
    );
    if (!mounted) return;

    setState(() {
      _isLoadingHolidays = false;
      if (result.isSuccess) {
        _holidays = result.items;
        _holidaysError = null;
      } else {
        _holidaysError = result.message;
      }
    });
  }

  void _changeMonth(int deltaMonths) {
    setState(() {
      _focusedMonth = DateTime(
        _focusedMonth.year,
        _focusedMonth.month + deltaMonths,
        1,
      );
    });
    _loadHolidays();
  }

  Map<String, List<HolidayModel>> _holidaysByDateMap() {
    final map = <String, List<HolidayModel>>{};
    for (final h in _holidays) {
      final key = h.tanggal.length >= 10
          ? h.tanggal.substring(0, 10)
          : h.tanggal;
      map.putIfAbsent(key, () => []).add(h);
    }
    return map;
  }

  Set<String> _dayOffDateSet() {
    final dayOffs = _mySchedule?.dayOffs ?? const <EmployeeDayOffModel>[];
    return dayOffs
        .map(
          (d) =>
              d.tanggal.length >= 10 ? d.tanggal.substring(0, 10) : d.tanggal,
        )
        .toSet();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: buildEnterpriseAppBar(
        title: 'Jadwal Kerja & Hari Libur',
        subtitle: 'Jadwal aktif dan kalender perusahaan',
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadAll,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadAll,
        child: ListView(
          padding: const EdgeInsets.all(16),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            _buildScheduleSection(),
            const SizedBox(height: 16),
            _buildWeeklyScheduleSection(),
            if ((_mySchedule?.dayOffs ?? const []).isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildDayOffsSection(_mySchedule!.dayOffs),
            ],
            const SizedBox(height: 16),
            _buildCalendarAndHolidaysSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildScheduleSection() {
    if (_isLoadingSchedule) {
      return const Card(
        child: SizedBox(
          height: 140,
          child: AppLoadingView(message: 'Memuat jadwal kerja pribadi...'),
        ),
      );
    }

    if (_scheduleError != null) {
      return AppErrorView(
        title: 'Gagal Memuat Jadwal Kerja',
        message: _scheduleError!,
        onRetry: _loadSchedule,
      );
    }

    final schedule = _mySchedule?.schedule;
    if (schedule == null) {
      return AppEmptyView(
        icon: Icons.schedule_rounded,
        title: 'Jadwal Kerja Belum Ditetapkan',
        subtitle: _mySchedule?.message ?? 'Belum ada jadwal kerja aktif yang ditugaskan ke akun Anda. Hubungi Admin atau HR.',
        actionLabel: 'Periksa Lagi',
        onAction: _loadSchedule,
      );
    }

    final todayStatus = _mySchedule?.todayStatus;
    final now = DateTime.now();
    final todayIso = AppFormatters.toIsoDate(now);
    final todayHolidays = _holidaysByDateMap()[todayIso] ?? const [];
    final isTodayDayOff = _dayOffDateSet().contains(todayIso);
    final isTodayWorking =
        todayStatus?.isWorkingDay ??
        (todayHolidays.isEmpty &&
            !isTodayDayOff &&
            schedule.isWorkingWeekday(now.weekday));

    String todaySummaryLabel;
    if (todayStatus?.reason != null && todayStatus!.reason!.trim().isNotEmpty) {
      todaySummaryLabel = todayStatus.reason!.trim();
    } else if (todayStatus?.isHoliday == true || todayHolidays.isNotEmpty) {
      final hName = todayStatus?.holidayName ?? todayHolidays.first.namaLibur;
      todaySummaryLabel = 'Hari Libur: $hName';
    } else if (todayStatus?.isDayOff == true || isTodayDayOff) {
      todaySummaryLabel = 'Jadwal OFF Khusus Hari Ini';
    } else if (isTodayWorking) {
      todaySummaryLabel = 'Hari Kerja Aktif (${schedule.formattedJamKerja})';
    } else {
      todaySummaryLabel = 'Libur Mingguan';
    }

    return EnterpriseCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              EnterprisePillBadge(
                label: 'JADWAL ${schedule.tipeJadwalLabel.toUpperCase()}',
                foregroundColor: AppColors.primary,
                backgroundColor: AppColors.primarySoft,
                borderColor: AppColors.primaryBorder,
              ),
              const Spacer(),
              AppStatusBadge(
                label: isTodayWorking ? 'Hari Kerja' : 'Hari Libur',
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            schedule.namaJadwal,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Hari Ini (${AppFormatters.formatIndonesianDate(now)}): $todaySummaryLabel',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _HeaderMetric(
                    label: 'Jam Masuk',
                    value: schedule.formattedJamMasuk,
                  ),
                ),
                Expanded(
                  child: _HeaderMetric(
                    label: 'Jam Pulang',
                    value: schedule.formattedJamPulang,
                  ),
                ),
                Expanded(
                  child: _HeaderMetric(
                    label: 'Toleransi',
                    value: schedule.toleransiMenit != null
                        ? '${schedule.toleransiMenit} mnt'
                        : '-',
                  ),
                ),
              ],
            ),
          ),
          if (_mySchedule?.berlakuMulai != null ||
              _mySchedule?.berlakuSampai != null) ...[
            const SizedBox(height: 10),
            Text(
              'Berlaku: ${AppFormatters.formatShortDateFromIso(_mySchedule?.berlakuMulai)}'
              '${_mySchedule?.berlakuSampai != null ? ' s.d. ${AppFormatters.formatShortDateFromIso(_mySchedule?.berlakuSampai)}' : ' (Seterusnya)'}',
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWeeklyScheduleSection() {
    final schedule = _mySchedule?.schedule;
    if (schedule == null) return const SizedBox.shrink();

    final offDays = schedule.weeklyOffDays;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.view_week_rounded,
                size: 19,
                color: AppTheme.primaryNavy,
              ),
              SizedBox(width: 8),
              Text(
                'Jadwal Mingguan',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryNavy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Hari kerja (${schedule.hariKerja.length} hari) & libur mingguan (${offDays.isEmpty ? '-' : offDays.join(', ')})',
            style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
          ),
          const SizedBox(height: 12),
          ...List.generate(AppFormatters.indonesianDays.length, (idx) {
            final dayName = AppFormatters.indonesianDays[idx];
            final isWorkDay = schedule.isWorkingWeekday(idx + 1);
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isWorkDay
                    ? AppTheme.backgroundLight
                    : AppTheme.errorBg.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isWorkDay
                      ? AppTheme.borderLight
                      : AppTheme.errorBorder,
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 86,
                    child: Text(
                      dayName,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primaryNavy,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      isWorkDay ? schedule.formattedJamKerja : 'Libur Mingguan',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: isWorkDay
                            ? AppTheme.textDark
                            : AppTheme.errorRed,
                      ),
                    ),
                  ),
                  AppStatusBadge(label: isWorkDay ? 'Hari Kerja' : 'Libur'),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDayOffsSection(List<EmployeeDayOffModel> dayOffs) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.event_available_rounded,
                size: 19,
                color: AppTheme.warningAmber,
              ),
              SizedBox(width: 8),
              Text(
                'Jadwal OFF Khusus',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryNavy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...dayOffs.map(
            (d) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.warningBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.warningBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.formattedTanggal,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryNavy,
                          ),
                        ),
                        if (d.alasan != null &&
                            d.alasan!.trim().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            d.alasan!.trim(),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textDark,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const AppStatusBadge(label: 'OFF Khusus'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarAndHolidaysSection() {
    final holidayMap = _holidaysByDateMap();
    final dayOffDates = _dayOffDateSet();
    final monthLabel =
        '${AppFormatters.monthName(_focusedMonth.month)} ${_focusedMonth.year}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.calendar_month_rounded,
                size: 20,
                color: AppTheme.primaryNavy,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Kalender & Hari Libur',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryNavy,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: 'Bulan sebelumnya',
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () => _changeMonth(-1),
              ),
              Expanded(
                child: Text(
                  monthLabel,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryNavy,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Bulan berikutnya',
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: () => _changeMonth(1),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _buildMonthCalendarGrid(
            holidayMap: holidayMap,
            dayOffDates: dayOffDates,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: const [
              _LegendDot(color: AppTheme.errorRed, label: 'Hari Libur'),
              _LegendDot(color: AppTheme.warningAmber, label: 'OFF Khusus'),
              _LegendDot(color: AppTheme.primaryNavy, label: 'Hari Ini'),
            ],
          ),
          const Divider(height: 24),
          Text(
            'Daftar Hari Libur — $monthLabel',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              color: AppTheme.primaryNavy,
            ),
          ),
          const SizedBox(height: 10),
          if (_isLoadingHolidays)
            const AppLoadingView(message: 'Memuat daftar hari libur...')
          else if (_holidaysError != null)
            AppErrorView(
              title: 'Gagal Memuat Hari Libur',
              message: _holidaysError!,
              onRetry: _loadHolidays,
            )
          else if (_holidays.isEmpty)
            AppEmptyView(
              icon: Icons.event_note_outlined,
              title: 'Belum Ada Hari Libur',
              subtitle:
                  'Tidak ada hari libur aktif yang terdaftar di server untuk periode $monthLabel.',
              actionLabel: 'Muat Ulang',
              onAction: _loadHolidays,
            )
          else
            ..._holidays.map(_buildHolidayCard),
        ],
      ),
    );
  }

  Widget _buildMonthCalendarGrid({
    required Map<String, List<HolidayModel>> holidayMap,
    required Set<String> dayOffDates,
  }) {
    const headers = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
    final firstDay = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final daysInMonth = DateTime(
      _focusedMonth.year,
      _focusedMonth.month + 1,
      0,
    ).day;
    final leadingEmpty = firstDay.weekday - 1;
    final totalCells = leadingEmpty + daysInMonth;
    final rowCount = (totalCells / 7).ceil();
    final today = DateTime.now();
    final schedule = _mySchedule?.schedule;

    return Column(
      children: [
        Row(
          children: headers
              .map(
                (label) => Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        ...List.generate(rowCount, (row) {
          return Row(
            children: List.generate(7, (col) {
              final cellIndex = row * 7 + col;
              final dayNumber = cellIndex - leadingEmpty + 1;
              if (dayNumber < 1 || dayNumber > daysInMonth) {
                return const Expanded(child: SizedBox(height: 40));
              }

              final date = DateTime(
                _focusedMonth.year,
                _focusedMonth.month,
                dayNumber,
              );
              final iso = AppFormatters.toIsoDate(date);
              final dayHolidays = holidayMap[iso] ?? const [];
              final isHoliday = dayHolidays.isNotEmpty;
              final isDayOff = dayOffDates.contains(iso);
              final isWeeklyOff =
                  schedule != null && !schedule.isWorkingWeekday(date.weekday);
              final isToday =
                  date.year == today.year &&
                  date.month == today.month &&
                  date.day == today.day;

              Color? bgColor;
              Color textColor = AppTheme.textDark;
              if (isHoliday) {
                bgColor = AppTheme.errorBg;
                textColor = AppTheme.errorRed;
              } else if (isDayOff) {
                bgColor = AppTheme.warningBg;
                textColor = AppTheme.warningAmber;
              } else if (isWeeklyOff) {
                bgColor = AppTheme.backgroundLight;
                textColor = AppTheme.textMuted;
              }

              return Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: isHoliday
                      ? () => _showHolidayInfoSnackbar(dayHolidays.first)
                      : null,
                  child: Container(
                    height: 40,
                    margin: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(8),
                      border: isToday
                          ? Border.all(color: AppTheme.primaryNavy, width: 1.8)
                          : (isHoliday
                                ? Border.all(color: AppTheme.errorBorder)
                                : null),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$dayNumber',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: (isToday || isHoliday)
                                ? FontWeight.bold
                                : FontWeight.w500,
                            color: textColor,
                          ),
                        ),
                        if (isHoliday || isDayOff)
                          Container(
                            margin: const EdgeInsets.only(top: 2),
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isHoliday
                                  ? AppTheme.errorRed
                                  : AppTheme.warningAmber,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          );
        }),
      ],
    );
  }

  void _showHolidayInfoSnackbar(HolidayModel holiday) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${holiday.namaLibur} (${holiday.formattedShortTanggal})'
          '${holiday.keterangan != null && holiday.keterangan!.trim().isNotEmpty ? ' — ${holiday.keterangan!.trim()}' : ''}',
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Widget _buildHolidayCard(HolidayModel holiday) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.errorBg.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.errorBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.surfaceWhite,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.errorBorder),
            ),
            child: const Icon(
              Icons.celebration_rounded,
              size: 18,
              color: AppTheme.errorRed,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  holiday.namaLibur,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryNavy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  holiday.formattedTanggal,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.errorDark,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Berlaku: ${holiday.berlakuUntukLabel}'
                  '${holiday.jenisLibur != null && holiday.jenisLibur!.trim().isNotEmpty ? ' • ${holiday.jenisLibur}' : ''}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.textMuted,
                  ),
                ),
                if (holiday.keterangan != null &&
                    holiday.keterangan!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    holiday.keterangan!.trim(),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textDark,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderMetric extends StatelessWidget {
  final String label;
  final String value;

  const _HeaderMetric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
        ),
      ],
    );
  }
}
