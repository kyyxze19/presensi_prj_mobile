<?php

namespace App\Services;

use App\Models\Attendance;
use App\Models\Employee;
use App\Models\LeaveRequest;
use App\Models\User;
use Carbon\Carbon;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;

class LeaveRequestService
{
    public function __construct(protected WorkCalendarService $calendarService)
    {
    }

    /**
     * Membuat pengajuan izin/sakit baru oleh karyawan.
     *
     * @throws InvalidArgumentException
     */
    public function submit(
        Employee $employee,
        string $jenisPengajuan,
        string $tanggalMulai,
        string $tanggalSelesai,
        string $alasan,
        ?UploadedFile $lampiran = null
    ): LeaveRequest {
        $start = Carbon::parse($tanggalMulai, 'Asia/Jakarta')->startOfDay();
        $end = Carbon::parse($tanggalSelesai, 'Asia/Jakarta')->startOfDay();

        if ($end->lessThan($start)) {
            throw new InvalidArgumentException('Tanggal selesai harus lebih besar atau sama dengan tanggal mulai.');
        }

        // Cek tumpang tindih dengan pengajuan lain yang masih Menunggu atau sudah Disetujui
        $overlap = LeaveRequest::where('id_employee', $employee->id_employee)
            ->whereIn('status_pengajuan', ['Menunggu', 'Disetujui'])
            ->where('tanggal_mulai', '<=', $end->toDateString())
            ->where('tanggal_selesai', '>=', $start->toDateString())
            ->exists();

        if ($overlap) {
            throw new InvalidArgumentException('Terdapat pengajuan izin/sakit lain yang bertumpang tindih pada rentang tanggal tersebut.');
        }

        // Cek apakah sudah ada presensi Hadir/Terlambat pada rentang tanggal tersebut
        $hasWorked = Attendance::where('id_employee', $employee->id_employee)
            ->whereBetween('tanggal_presensi', [$start->toDateString(), $end->toDateString()])
            ->whereIn('status_kehadiran', ['Hadir', 'Terlambat'])
            ->exists();

        if ($hasWorked) {
            throw new InvalidArgumentException('Tidak dapat mengajukan izin/sakit pada tanggal yang sudah tercatat presensi hadir/terlambat.');
        }

        $lampiranPath = null;
        if ($lampiran !== null) {
            $lampiranPath = $lampiran->store('leave_attachments', 'local');
        }

        $calendarData = $this->calendarService->preloadForPeriod(
            [$employee->id_employee],
            $start->toDateString(),
            $end->toDateString()
        );

        $workingDays = $this->collectEffectiveDates($employee, $start, $end, $calendarData);
        $jumlahHari = count($workingDays) > 0 ? count($workingDays) : ($start->diffInDays($end) + 1);

        return LeaveRequest::create([
            'id_employee' => $employee->id_employee,
            'jenis_pengajuan' => $jenisPengajuan,
            'tanggal_mulai' => $start->toDateString(),
            'tanggal_selesai' => $end->toDateString(),
            'jumlah_hari' => $jumlahHari,
            'alasan' => $alasan,
            'lampiran_path' => $lampiranPath,
            'status_pengajuan' => 'Menunggu',
        ]);
    }

    /**
     * Memverifikasi dan menyetujui pengajuan izin/sakit (khusus HR) serta menyinkronkan ke tabel attendances.
     *
     * @return array{leave_request: LeaveRequest, synced_dates: array<int, string>}
     * @throws InvalidArgumentException
     */
    public function approve(int $idLeaveRequest, User $verifier, ?string $catatanHr = null): array
    {
        return DB::transaction(function () use ($idLeaveRequest, $verifier, $catatanHr) {
            $leave = LeaveRequest::with('employee')->lockForUpdate()->find($idLeaveRequest);

            if (!$leave) {
                throw new InvalidArgumentException('NOT_FOUND');
            }

            if ($leave->status_pengajuan !== 'Menunggu') {
                throw new InvalidArgumentException(
                    "Pengajuan ini sudah diproses sebelumnya dengan status {$leave->status_pengajuan}."
                );
            }

            $employee = $leave->employee;
            $start = Carbon::parse($leave->tanggal_mulai, 'Asia/Jakarta')->startOfDay();
            $end = Carbon::parse($leave->tanggal_selesai, 'Asia/Jakarta')->startOfDay();

            $calendarData = $this->calendarService->preloadForPeriod(
                [$employee->id_employee],
                $start->toDateString(),
                $end->toDateString()
            );

            $effectiveDates = $this->collectEffectiveDates($employee, $start, $end, $calendarData);
            if (empty($effectiveDates)) {
                // Fallback jika karyawan belum punya jadwal kerja pada rentang tanggal tersebut
                $cursor = $start->copy();
                while ($cursor->lessThanOrEqualTo($end)) {
                    $effectiveDates[] = $cursor->toDateString();
                    $cursor->addDay();
                }
            }

            // Pastikan tidak menimpa record Hadir/Terlambat yang sudah terjadi
            $conflict = Attendance::where('id_employee', $employee->id_employee)
                ->whereIn('tanggal_presensi', $effectiveDates)
                ->whereIn('status_kehadiran', ['Hadir', 'Terlambat'])
                ->exists();

            if ($conflict) {
                throw new InvalidArgumentException('Pengajuan tidak dapat disetujui karena karyawan sudah memiliki presensi Hadir/Terlambat pada salah satu tanggal tersebut.');
            }

            foreach ($effectiveDates as $dateStr) {
                Attendance::updateOrCreate(
                    [
                        'id_employee' => $employee->id_employee,
                        'tanggal_presensi' => $dateStr,
                    ],
                    [
                        'id_location' => null,
                        'waktu_masuk' => null,
                        'waktu_pulang' => null,
                        'status_kehadiran' => $leave->jenis_pengajuan, // 'Izin' atau 'Sakit'
                        'durasi_jam_kerja' => null,
                        'keterangan' => "Disetujui HR (#{$leave->id_leave_request}): {$leave->alasan}",
                    ]
                );
            }

            $leave->update([
                'jumlah_hari' => count($effectiveDates),
                'status_pengajuan' => 'Disetujui',
                'id_verifier' => $verifier->id_user,
                'verified_at' => Carbon::now(),
                'catatan_hr' => $catatanHr,
            ]);

            return [
                'leave_request' => $leave->fresh(['employee', 'verifier:id_user,username,role']),
                'synced_dates' => $effectiveDates,
            ];
        });
    }

    /**
     * Menolak pengajuan izin/sakit (khusus HR).
     *
     * @throws InvalidArgumentException
     */
    public function reject(int $idLeaveRequest, User $verifier, ?string $catatanHr = null): LeaveRequest
    {
        return DB::transaction(function () use ($idLeaveRequest, $verifier, $catatanHr) {
            $leave = LeaveRequest::lockForUpdate()->find($idLeaveRequest);

            if (!$leave) {
                throw new InvalidArgumentException('NOT_FOUND');
            }

            if ($leave->status_pengajuan !== 'Menunggu') {
                throw new InvalidArgumentException(
                    "Pengajuan ini sudah diproses sebelumnya dengan status {$leave->status_pengajuan}."
                );
            }

            $leave->update([
                'status_pengajuan' => 'Ditolak',
                'id_verifier' => $verifier->id_user,
                'verified_at' => Carbon::now(),
                'catatan_hr' => $catatanHr,
            ]);

            return $leave->fresh(['employee', 'verifier:id_user,username,role']);
        });
    }

    /**
     * @return array<int, string>
     */
    protected function collectEffectiveDates(Employee $employee, Carbon $start, Carbon $end, array $calendarData): array
    {
        $dates = [];
        $cursor = $start->copy();

        while ($cursor->lessThanOrEqualTo($end)) {
            $dStr = $cursor->toDateString();
            $eval = $this->calendarService->evaluateDay($employee, $dStr, $calendarData);
            if ($eval['is_working_day']) {
                $dates[] = $dStr;
            }
            $cursor->addDay();
        }

        return $dates;
    }
}
