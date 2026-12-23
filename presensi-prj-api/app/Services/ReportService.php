<?php

namespace App\Services;

use App\Models\AttendanceSummary;
use App\Models\ClassificationResult;
use Carbon\Carbon;
use Illuminate\Support\Collection;

class ReportService
{
    public function getAttendanceReport(
        int $bulan,
        int $tahun,
        ?int $idDepartment = null,
        ?int $idEmployee = null
    ): array {
        $start = Carbon::createFromDate($tahun, $bulan, 1, 'Asia/Jakarta')->startOfMonth()->toDateString();
        $end = Carbon::createFromDate($tahun, $bulan, 1, 'Asia/Jakarta')->endOfMonth()->toDateString();

        $query = AttendanceSummary::with(['employee.department', 'employee.position'])
            ->where('tanggal_mulai', $start)
            ->where('tanggal_selesai', $end);

        if ($idEmployee !== null) {
            $query->where('id_employee', $idEmployee);
        }

        if ($idDepartment !== null) {
            $query->whereHas('employee', fn ($q) => $q->where('id_department', $idDepartment));
        }

        /** @var Collection<int, AttendanceSummary> $rows */
        $rows = $query->orderBy('id_employee')->get();

        return [
            'periode' => sprintf('%04d-%02d', $tahun, $bulan),
            'tanggal_mulai' => $start,
            'tanggal_selesai' => $end,
            'summary' => [
                'total_karyawan' => $rows->count(),
                'total_hadir' => (int) $rows->sum(fn ($r) => (int) ($r->jumlah_kehadiran ?? 0)),
                'total_terlambat' => (int) $rows->sum('jumlah_keterlambatan'),
                'total_izin' => (int) $rows->sum(fn ($r) => (int) ($r->jumlah_izin ?? 0)),
                'total_sakit' => (int) $rows->sum(fn ($r) => (int) ($r->jumlah_sakit ?? 0)),
                'total_alpha' => (int) $rows->sum('jumlah_alpha'),
                'total_durasi_jam_kerja' => round((float) $rows->sum('durasi_jam_kerja'), 2),
            ],
            'rows' => $rows,
        ];
    }

    public function getClassificationReport(
        int $bulan,
        int $tahun,
        ?int $idDepartment = null,
        ?int $idEmployee = null,
        ?string $kelasPrediksi = null
    ): array {
        $start = Carbon::createFromDate($tahun, $bulan, 1, 'Asia/Jakarta')->startOfMonth()->toDateString();
        $end = Carbon::createFromDate($tahun, $bulan, 1, 'Asia/Jakarta')->endOfMonth()->toDateString();

        $query = ClassificationResult::with(['attendanceSummary.employee.department', 'attendanceSummary.employee.position'])
            ->whereHas('attendanceSummary', function ($q) use ($start, $end, $idEmployee, $idDepartment) {
                $q->where('tanggal_mulai', $start)->where('tanggal_selesai', $end);
                if ($idEmployee !== null) {
                    $q->where('id_employee', $idEmployee);
                }
                if ($idDepartment !== null) {
                    $q->whereHas('employee', fn ($emp) => $emp->where('id_department', $idDepartment));
                }
            });

        if ($kelasPrediksi !== null) {
            $query->where('kelas_prediksi', $kelasPrediksi);
        }

        /** @var Collection<int, ClassificationResult> $rows */
        $rows = $query->orderByDesc('id_classification')->get();

        $distribusi = [
            'Disiplin' => 0,
            'Cukup Disiplin' => 0,
            'Tidak Disiplin' => 0,
        ];

        foreach ($rows as $row) {
            if (array_key_exists($row->kelas_prediksi, $distribusi)) {
                $distribusi[$row->kelas_prediksi]++;
            }
        }

        return [
            'periode' => sprintf('%04d-%02d', $tahun, $bulan),
            'tanggal_mulai' => $start,
            'tanggal_selesai' => $end,
            'summary' => [
                'total_karyawan_diklasifikasi' => $rows->count(),
                'distribusi_kelas' => $distribusi,
            ],
            'disclaimer' => 'Hasil klasifikasi Gaussian Naive Bayes (prototype-1.0) merupakan informasi pendukung evaluasi, bukan keputusan final perusahaan.',
            'rows' => $rows,
        ];
    }
}
