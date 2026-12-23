<?php

namespace App\Services;

use App\Models\Attendance;
use App\Models\AttendanceSummary;
use App\Models\Employee;
use Carbon\Carbon;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;

class AttendanceSummaryService
{
    public function __construct(protected WorkCalendarService $calendarService)
    {
    }

    /**
     * Menghitung atau memperbarui rekapitulasi presensi bulanan untuk satu karyawan.
     * Konsisten dengan dataset training Python:
     * persentase_kehadiran = (jumlah_kehadiran / hari_kerja_terverifikasi) * 100
     * Jumlah keterlambatan TIDAK ditambahkan ke jumlah kehadiran.
     */
    public function calculateForEmployee(
        int $idEmployee,
        int $month,
        int $year,
        ?string $kelasAktual = null,
        ?array $preloadedCalendar = null,
        ?array $preloadedAttendancesByDate = null,
        ?Employee $preloadedEmployee = null
    ): AttendanceSummary {
        if ($month < 1 || $month > 12) {
            throw new InvalidArgumentException('Bulan presensi harus bernilai antara 1 dan 12.');
        }

        if ($year < 2000 || $year > 2100) {
            throw new InvalidArgumentException('Tahun presensi tidak valid.');
        }

        $employee = $preloadedEmployee ?? Employee::find($idEmployee);
        if (!$employee) {
            throw new InvalidArgumentException("Karyawan dengan ID {$idEmployee} tidak ditemukan.");
        }

        $startOfMonth = Carbon::createFromDate($year, $month, 1, 'Asia/Jakarta')->startOfMonth();
        $endOfMonth = Carbon::createFromDate($year, $month, 1, 'Asia/Jakarta')->endOfMonth();
        $tanggalMulai = $startOfMonth->toDateString();
        $tanggalSelesai = $endOfMonth->toDateString();
        $todayWib = Carbon::now('Asia/Jakarta')->startOfDay();

        // Preload kalender kerja (jadwal aktif, hari libur, day-off) tanpa N+1 query
        $calendarData = $preloadedCalendar ?? $this->calendarService->preloadForPeriod(
            [$idEmployee],
            $tanggalMulai,
            $tanggalSelesai
        );

        if ($preloadedAttendancesByDate !== null) {
            $attendanceByDate = $preloadedAttendancesByDate;
        } else {
            $attendances = Attendance::where('id_employee', $idEmployee)
                ->whereBetween('tanggal_presensi', [$tanggalMulai, $tanggalSelesai])
                ->get();

            $attendanceByDate = [];
            foreach ($attendances as $att) {
                $dStr = Carbon::parse($att->tanggal_presensi)->format('Y-m-d');
                $attendanceByDate[$dStr] = $att;
            }
        }

        $jumlahKehadiran = 0;             // Hadir tepat waktu (status_kehadiran = 'Hadir')
        $jumlahKeterlambatan = 0;         // Datang terlambat (status_kehadiran = 'Terlambat')
        $jumlahIzin = 0;                  // Izin sah (status_kehadiran = 'Izin')
        $jumlahSakit = 0;                 // Sakit sah (status_kehadiran = 'Sakit')
        $durasiJamKerja = 0.00;           // Total jam kerja terakumulasi
        $jumlahAlpha = 0;                 // Tidak hadir tanpa keterangan pada hari kerja wajib
        $hariKerjaTerverifikasiCount = 0; // Total hari kerja efektif sesuai jadwal + libur + day-off

        $currentDate = $startOfMonth->copy();
        while ($currentDate->lessThanOrEqualTo($endOfMonth)) {
            $dateStr = $currentDate->toDateString();
            $isPastOrToday = $currentDate->lessThanOrEqualTo($todayWib);

            $dayEval = $this->calendarService->evaluateDay($employee, $dateStr, $calendarData);
            $isWorkingDay = $dayEval['is_working_day'];

            if ($isWorkingDay) {
                $hariKerjaTerverifikasiCount++;
            }

            if (isset($attendanceByDate[$dateStr])) {
                $att = $attendanceByDate[$dateStr];

                switch ($att->status_kehadiran) {
                    case 'Hadir':
                        $jumlahKehadiran++;
                        break;
                    case 'Terlambat':
                        $jumlahKeterlambatan++;
                        break;
                    case 'Izin':
                        $jumlahIzin++;
                        break;
                    case 'Sakit':
                        $jumlahSakit++;
                        break;
                    case 'Alpha':
                        $jumlahAlpha++;
                        break;
                }

                if ($att->durasi_jam_kerja !== null) {
                    $durasiJamKerja += (float) $att->durasi_jam_kerja;
                }
            } else {
                if ($isWorkingDay && $isPastOrToday) {
                    $jumlahAlpha++;
                }
            }

            $currentDate->addDay();
        }

        $durasiJamKerja = round($durasiJamKerja, 2);

        // Hanya isi hari_kerja_terverifikasi dan persentase_kehadiran jika jadwal kerja aktif terverifikasi (> 0).
        // Konsisten dengan dataset training: persentase_kehadiran = (jumlah_kehadiran / hari_kerja_terverifikasi) * 100.
        // Jumlah keterlambatan TIDAK ditambahkan ke jumlah kehadiran.
        $hariKerjaTerverifikasi = $hariKerjaTerverifikasiCount > 0 ? $hariKerjaTerverifikasiCount : null;
        $persentaseKehadiran = $hariKerjaTerverifikasi !== null
            ? round(($jumlahKehadiran / $hariKerjaTerverifikasi) * 100, 2)
            : null;

        $existing = AttendanceSummary::where('id_employee', $idEmployee)
            ->where('tanggal_mulai', $tanggalMulai)
            ->where('tanggal_selesai', $tanggalSelesai)
            ->first();

        $finalKelasAktual = $kelasAktual ?? ($existing ? $existing->kelas_aktual : null);

        return DB::transaction(function () use (
            $idEmployee,
            $tanggalMulai,
            $tanggalSelesai,
            $jumlahKehadiran,
            $jumlahKeterlambatan,
            $jumlahIzin,
            $jumlahSakit,
            $durasiJamKerja,
            $jumlahAlpha,
            $hariKerjaTerverifikasi,
            $persentaseKehadiran,
            $finalKelasAktual
        ) {
            return AttendanceSummary::updateOrCreate(
                [
                    'id_employee' => $idEmployee,
                    'tanggal_mulai' => $tanggalMulai,
                    'tanggal_selesai' => $tanggalSelesai,
                ],
                [
                    'jumlah_kehadiran' => $jumlahKehadiran,
                    'jumlah_keterlambatan' => $jumlahKeterlambatan,
                    'jumlah_izin' => $jumlahIzin,
                    'jumlah_sakit' => $jumlahSakit,
                    'durasi_jam_kerja' => $durasiJamKerja,
                    'jumlah_alpha' => $jumlahAlpha,
                    'hari_kerja_terverifikasi' => $hariKerjaTerverifikasi,
                    'persentase_kehadiran' => $persentaseKehadiran,
                    'kelas_aktual' => $finalKelasAktual,
                ]
            );
        });
    }

    /**
     * Menghitung atau memperbarui rekapitulasi bulanan untuk seluruh karyawan aktif
     * menggunakan batch preload (menghilangkan N+1 query).
     *
     * @return array<int, AttendanceSummary>
     */
    public function calculateForAllEmployees(int $month, int $year): array
    {
        $employees = Employee::where('status_karyawan', 'Aktif')->get();
        if ($employees->isEmpty()) {
            return [];
        }

        $startOfMonth = Carbon::createFromDate($year, $month, 1, 'Asia/Jakarta')->startOfMonth()->toDateString();
        $endOfMonth = Carbon::createFromDate($year, $month, 1, 'Asia/Jakarta')->endOfMonth()->toDateString();
        $employeeIds = $employees->pluck('id_employee')->all();

        // Batch preload seluruh kalender dan presensi dalam ~4 query total
        $calendarData = $this->calendarService->preloadForPeriod($employeeIds, $startOfMonth, $endOfMonth);

        $allAttendances = Attendance::whereIn('id_employee', $employeeIds)
            ->whereBetween('tanggal_presensi', [$startOfMonth, $endOfMonth])
            ->get();

        $attendancesByEmployee = [];
        foreach ($allAttendances as $att) {
            $dStr = Carbon::parse($att->tanggal_presensi)->format('Y-m-d');
            $attendancesByEmployee[$att->id_employee][$dStr] = $att;
        }

        $results = [];
        foreach ($employees as $employee) {
            $results[] = $this->calculateForEmployee(
                $employee->id_employee,
                $month,
                $year,
                null,
                $calendarData,
                $attendancesByEmployee[$employee->id_employee] ?? [],
                $employee
            );
        }

        return $results;
    }
}
