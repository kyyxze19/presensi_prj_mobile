<?php

namespace App\Services;

use App\Models\Employee;
use App\Models\EmployeeDayOff;
use App\Models\EmployeeWorkSchedule;
use App\Models\Holiday;
use App\Models\WorkSchedule;
use Carbon\Carbon;
use Illuminate\Support\Facades\Schema;

class WorkCalendarService
{
    protected array $daysMap = [
        1 => 'Senin',
        2 => 'Selasa',
        3 => 'Rabu',
        4 => 'Kamis',
        5 => 'Jumat',
        6 => 'Sabtu',
        7 => 'Minggu',
    ];

    /**
     * Memuat seluruh penugasan jadwal, hari libur aktif, dan override day-off
     * dalam satu batch query (menghilangkan N+1 query pada perulangan harian).
     *
     * @param array<int> $employeeIds
     * @return array<string, mixed>
     */
    public function preloadForPeriod(array $employeeIds, string $startDate, string $endDate): array
    {
        $schedulesByEmployee = [];
        if (!empty($employeeIds)) {
            $assignments = EmployeeWorkSchedule::with('workSchedule')
                ->whereIn('id_employee', $employeeIds)
                ->where('berlaku_mulai', '<=', $endDate)
                ->where(function ($q) use ($startDate) {
                    $q->whereNull('berlaku_sampai')
                      ->orWhere('berlaku_sampai', '>=', $startDate);
                })
                ->orderBy('berlaku_mulai')
                ->get();

            foreach ($assignments as $assignment) {
                $schedulesByEmployee[$assignment->id_employee][] = $assignment;
            }
        }

        $holidaysByDate = [];
        if (Schema::hasTable('holidays')) {
            $holidays = Holiday::active()
                ->whereBetween('tanggal', [$startDate, $endDate])
                ->get();

            foreach ($holidays as $holiday) {
                $dStr = Carbon::parse($holiday->tanggal)->toDateString();
                $holidaysByDate[$dStr][] = $holiday;
            }
        }

        $dayOffsByEmployeeDate = [];
        if (!empty($employeeIds) && Schema::hasTable('employee_day_offs')) {
            $dayOffs = EmployeeDayOff::whereIn('id_employee', $employeeIds)
                ->whereBetween('tanggal', [$startDate, $endDate])
                ->get();

            foreach ($dayOffs as $dayOff) {
                $dStr = Carbon::parse($dayOff->tanggal)->toDateString();
                $dayOffsByEmployeeDate[$dayOff->id_employee][$dStr] = $dayOff;
            }
        }

        return [
            'schedules_by_employee' => $schedulesByEmployee,
            'holidays_by_date' => $holidaysByDate,
            'day_offs_by_employee_date' => $dayOffsByEmployeeDate,
        ];
    }

    /**
     * Menentukan apakah tanggal tertentu merupakan hari kerja efektif bagi karyawan.
     * Prioritas evaluasi:
     * 1. employee_day_offs (OFF / KERJA khusus karyawan, mendukung grup shift PSF/Utility)
     * 2. holidays (hari libur nasional/perusahaan sesuai cakupan reguler/semua/departemen)
     * 3. work_schedules aktif (hari_kerja mingguan karyawan)
     *
     * @return array{is_working_day: bool, schedule: ?WorkSchedule, reason: string}
     */
    public function evaluateDay(Employee $employee, string $dateStr, array $calendarData): array
    {
        $schedule = $this->findActiveScheduleFromPreloaded(
            $calendarData['schedules_by_employee'][$employee->id_employee] ?? [],
            $dateStr
        );

        // Prioritas 1: Override khusus per karyawan-tanggal (employee_day_offs)
        $override = $calendarData['day_offs_by_employee_date'][$employee->id_employee][$dateStr] ?? null;
        if ($override !== null) {
            if ($override->tipe_override === 'OFF') {
                return [
                    'is_working_day' => false,
                    'schedule' => $schedule,
                    'reason' => 'Jadwal OFF khusus karyawan' . ($override->alasan ? ': ' . $override->alasan : ''),
                ];
            }

            if ($override->tipe_override === 'KERJA') {
                return [
                    'is_working_day' => true,
                    'schedule' => $schedule,
                    'reason' => 'Jadwal KERJA khusus karyawan' . ($override->alasan ? ': ' . $override->alasan : ''),
                ];
            }
        }

        // Prioritas 2: Kalender hari libur aktif (tidak memaksa grup shift libur kecuali berlaku_untuk = 'semua' atau departemen terkait)
        $holidaysOnDate = $calendarData['holidays_by_date'][$dateStr] ?? [];
        foreach ($holidaysOnDate as $holiday) {
            if ($this->holidayAppliesToEmployee($holiday, $employee, $schedule)) {
                return [
                    'is_working_day' => false,
                    'schedule' => $schedule,
                    'reason' => 'Hari libur: ' . $holiday->nama_libur,
                ];
            }
        }

        // Prioritas 3: Pola hari kerja pada jadwal kerja aktif karyawan
        if (!$schedule || !is_array($schedule->hari_kerja)) {
            return [
                'is_working_day' => false,
                'schedule' => null,
                'reason' => 'Tidak memiliki jadwal kerja aktif.',
            ];
        }

        $dayName = $this->daysMap[Carbon::parse($dateStr, 'Asia/Jakarta')->dayOfWeekIso];
        $isWorkingDay = in_array($dayName, $schedule->hari_kerja, true);

        return [
            'is_working_day' => $isWorkingDay,
            'schedule' => $schedule,
            'reason' => $isWorkingDay ? 'Hari kerja sesuai jadwal aktif.' : 'Hari libur mingguan sesuai jadwal.',
        ];
    }

    /**
     * Evaluasi cepat untuk satu karyawan pada satu tanggal (mis. saat check-in).
     *
     * @return array{is_working_day: bool, schedule: ?WorkSchedule, reason: string}
     */
    public function evaluateSingleDate(Employee $employee, string $dateStr): array
    {
        $calendarData = $this->preloadForPeriod([$employee->id_employee], $dateStr, $dateStr);

        return $this->evaluateDay($employee, $dateStr, $calendarData);
    }

    protected function findActiveScheduleFromPreloaded(array $assignments, string $dateStr): ?WorkSchedule
    {
        foreach ($assignments as $assignment) {
            $start = Carbon::parse($assignment->berlaku_mulai)->toDateString();
            $end = $assignment->berlaku_sampai !== null
                ? Carbon::parse($assignment->berlaku_sampai)->toDateString()
                : null;

            if ($start <= $dateStr && ($end === null || $end >= $dateStr)) {
                $schedule = $assignment->workSchedule;
                if ($schedule && $schedule->status_jadwal === 'Aktif') {
                    return $schedule;
                }
            }
        }

        return null;
    }

    protected function holidayAppliesToEmployee(Holiday $holiday, Employee $employee, ?WorkSchedule $schedule): bool
    {
        if ($holiday->berlaku_untuk === 'semua') {
            return true;
        }

        if ($holiday->berlaku_untuk === 'departemen') {
            return $employee->id_department !== null
                && $holiday->id_department !== null
                && (int) $employee->id_department === (int) $holiday->id_department;
        }

        // Default 'reguler': hanya berlaku untuk jadwal non-shift (tipe_jadwal = 'reguler')
        $tipeJadwal = $schedule?->tipe_jadwal ?? 'reguler';

        return $tipeJadwal === 'reguler';
    }
}
