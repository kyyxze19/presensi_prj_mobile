<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Attendance;
use App\Models\Employee;
use App\Models\EmployeeWorkSchedule;
use App\Models\OvertimeRecord;
use App\Models\WorkLocation;
use App\Services\ActivityLogService;
use App\Services\LocationService;
use App\Services\WorkCalendarService;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Validation\Rule;

class AttendanceController extends Controller
{
    /**
     * Menampilkan daftar riwayat presensi.
     * Admin & HR dapat memantau seluruh karyawan; Karyawan hanya melihat miliknya sendiri.
     */
    public function index(Request $request): JsonResponse
    {
        $request->validate([
            'id_employee' => ['nullable', 'integer'],
            'id_department' => ['nullable', 'integer'],
            'status_kehadiran' => ['nullable', Rule::in(['Hadir', 'Terlambat', 'Izin', 'Sakit', 'Alpha'])],
            'tanggal_mulai' => ['nullable', 'date'],
            'tanggal_selesai' => ['nullable', 'date'],
            'per_page' => ['nullable', 'integer', 'between:1,100'],
        ]);

        $user = $request->user();
        $query = Attendance::with(['employee.department', 'employee.position', 'location', 'overtimeRecord']);

        if ($user->role === 'karyawan') {
            if (!$user->id_employee) {
                return response()->json([
                    'message' => 'Akun pengguna ini tidak tertaut dengan data karyawan.',
                ], 403);
            }
            $query->where('id_employee', $user->id_employee);
        } else {
            if ($request->filled('id_employee')) {
                $query->where('id_employee', (int) $request->input('id_employee'));
            }
            if ($request->filled('id_department')) {
                $deptId = (int) $request->input('id_department');
                $query->whereHas('employee', fn ($q) => $q->where('id_department', $deptId));
            }
        }

        if ($request->filled('status_kehadiran')) {
            $query->where('status_kehadiran', $request->input('status_kehadiran'));
        }

        if ($request->filled('tanggal_mulai')) {
            $query->where('tanggal_presensi', '>=', $request->input('tanggal_mulai'));
        }

        if ($request->filled('tanggal_selesai')) {
            $query->where('tanggal_presensi', '<=', $request->input('tanggal_selesai'));
        }

        $perPage = (int) $request->input('per_page', 15);
        $attendances = $query->orderByDesc('tanggal_presensi')->orderByDesc('id_attendance')->paginate($perPage);

        return response()->json([
            'message' => 'Daftar presensi berhasil diambil.',
            'data' => $attendances,
        ]);
    }

    /**
     * Menampilkan detail satu rekaman presensi.
     */
    public function show(Request $request, int $id): JsonResponse
    {
        $user = $request->user();
        $attendance = Attendance::with(['employee.department', 'employee.position', 'location', 'overtimeRecord'])->find($id);

        if (!$attendance) {
            return response()->json(['message' => 'Data presensi tidak ditemukan.'], 404);
        }

        if ($user->role === 'karyawan' && (!$user->id_employee || $attendance->id_employee !== $user->id_employee)) {
            return response()->json([
                'message' => 'Anda tidak memiliki izin untuk mengakses data presensi ini.',
            ], 403);
        }

        return response()->json([
            'message' => 'Detail presensi berhasil diambil.',
            'data' => $attendance,
        ]);
    }

    /**
     * Memeriksa status presensi hari ini untuk karyawan yang sedang login.
     */
    public function todayStatus(Request $request): JsonResponse
    {
        $user = $request->user();

        if (!$user || !$user->id_employee) {
            return response()->json([
                'has_attendance' => false,
                'data' => null,
            ]);
        }

        $today = Carbon::now('Asia/Jakarta')->toDateString();
        $attendance = Attendance::with(['location'])
            ->where('id_employee', $user->id_employee)
            ->where('tanggal_presensi', $today)
            ->first();

        return response()->json([
            'has_attendance' => $attendance !== null,
            'data' => $attendance,
        ]);
    }

    /**
     * Menyimpan presensi masuk berbasis GPS (LBS) dan jadwal kerja aktif.
     * Hanya diperbolehkan untuk role karyawan yang aktif dengan id_employee valid.
     */
    public function checkIn(
        Request $request,
        LocationService $locationService,
        WorkCalendarService $calendarService,
        ActivityLogService $activityLog
    ): JsonResponse {
        $user = $request->user();

        // 1. Verifikasi role karyawan aktif & tautan id_employee valid
        if (!$user || $user->role !== 'karyawan' || $user->status_user !== 'Aktif' || !$user->id_employee) {
            return response()->json([
                'message' => 'Presensi hanya diperbolehkan untuk akun dengan role karyawan aktif yang tertaut dengan data karyawan.',
            ], 403);
        }

        $employee = Employee::find($user->id_employee);
        if (!$employee || $employee->status_karyawan !== 'Aktif') {
            return response()->json([
                'message' => 'Status karyawan tidak aktif atau data karyawan tidak ditemukan.',
            ], 403);
        }

        // 2. Validasi input koordinat dan lokasi kerja
        $validated = $request->validate([
            'id_location' => ['required', 'integer'],
            'latitude' => ['required', 'numeric', 'between:-90,90'],
            'longitude' => ['required', 'numeric', 'between:-180,180'],
        ]);

        $location = WorkLocation::active()
            ->where('id_location', $validated['id_location'])
            ->first();

        if (!$location) {
            return response()->json([
                'message' => 'Lokasi kerja tidak ditemukan atau sedang tidak aktif.',
            ], 404);
        }

        // 3. Validasi radius lokasi LBS di sisi server
        $locResult = $locationService->isWithinRadius(
            (float) $validated['latitude'],
            (float) $validated['longitude'],
            (float) $location->latitude,
            (float) $location->longitude,
            (float) $location->radius_meter
        );

        $jarakMeter = $locResult['jarak_meter'];
        $dalamRadius = $locResult['dalam_radius'];

        if (!$dalamRadius) {
            return response()->json([
                'message' => 'Presensi masuk ditolak. Posisi Anda berada di luar radius presensi (' . $jarakMeter . ' meter dari kantor, batas radius: ' . $location->radius_meter . ' meter).',
                'jarak_meter' => $jarakMeter,
                'radius_meter' => (int) $location->radius_meter,
                'dalam_radius' => false,
            ], 422);
        }

        // 4. Penanganan tanggal lokal & cegah presensi ganda pada tanggal yang sama
        $now = Carbon::now();
        $nowWib = Carbon::now('Asia/Jakarta');
        $today = $nowWib->toDateString();

        $existing = Attendance::where('id_employee', $user->id_employee)
            ->where('tanggal_presensi', $today)
            ->first();

        if ($existing) {
            if (in_array($existing->status_kehadiran, ['Izin', 'Sakit'], true)) {
                return response()->json([
                    'message' => 'Anda sudah tercatat berstatus ' . $existing->status_kehadiran . ' untuk hari ini.',
                    'data' => $existing->load(['location']),
                ], 422);
            }

            $jamMasuk = $existing->waktu_masuk ? Carbon::parse($existing->waktu_masuk)->setTimezone('Asia/Jakarta')->format('H:i:s') : '-';
            return response()->json([
                'message' => 'Anda sudah melakukan presensi masuk untuk hari ini pada pukul ' . $jamMasuk . ' WIB.',
                'data' => $existing->load(['location']),
            ], 422);
        }

        // 5. Validasi dan penentuan jadwal kerja aktif + kalender libur/OFF untuk tanggal presensi
        $scheduleResult = $this->resolveActiveSchedule($user->id_employee, $today);

        if ($scheduleResult['status'] !== 'success') {
            return response()->json([
                'message' => $scheduleResult['message'],
            ], 422);
        }

        $dayEvaluation = $calendarService->evaluateSingleDate($employee, $today);
        if (!$dayEvaluation['is_working_day']) {
            return response()->json([
                'message' => 'Presensi masuk ditolak. Hari ini bukan hari kerja aktif Anda (' . $dayEvaluation['reason'] . ').',
            ], 422);
        }

        $schedule = $scheduleResult['schedule'];

        // 6. Klasifikasi status kehadiran berdasarkan jam masuk dan toleransi keterlambatan
        $jamMasukStr = $schedule->jam_masuk;
        $toleransiMenit = (int) ($schedule->toleransi_menit ?? 0);

        $waktuJadwalMasuk = Carbon::parse($today . ' ' . $jamMasukStr, 'Asia/Jakarta');
        $batasToleransi = $waktuJadwalMasuk->copy()->addMinutes($toleransiMenit);

        $statusKehadiran = $nowWib->greaterThan($batasToleransi) ? 'Terlambat' : 'Hadir';

        try {
            $attendance = Attendance::create([
                'id_employee' => $user->id_employee,
                'id_location' => $location->id_location,
                'tanggal_presensi' => $today,
                'waktu_masuk' => $now,
                'latitude_masuk' => $validated['latitude'],
                'longitude_masuk' => $validated['longitude'],
                'jarak_masuk_meter' => $jarakMeter,
                'status_kehadiran' => $statusKehadiran,
            ]);

            $activityLog->record(
                $user,
                'attendance.check_in',
                'attendances',
                "Karyawan ID {$user->id_employee} melakukan check-in ({$statusKehadiran}) pada {$today}.",
                Attendance::class,
                $attendance->id_attendance,
                ['jarak_meter' => $jarakMeter, 'status_kehadiran' => $statusKehadiran],
                $request
            );

            return response()->json([
                'message' => 'Presensi masuk berhasil dicatat.',
                'data' => $attendance->load(['location']),
                'jarak_meter' => $jarakMeter,
                'radius_meter' => (int) $location->radius_meter,
                'dalam_radius' => true,
            ], 201);
        } catch (\Throwable $e) {
            Log::error('Gagal menyimpan presensi masuk', ['error' => $e->getMessage()]);

            return response()->json([
                'message' => 'Terjadi kesalahan saat menyimpan data presensi masuk.',
            ], 500);
        }
    }

    /**
     * Menyimpan presensi pulang berbasis GPS (LBS) dan menghitung durasi jam kerja.
     * Hanya diperbolehkan untuk role karyawan yang aktif dengan id_employee valid.
     */
    public function checkOut(
        Request $request,
        LocationService $locationService,
        ActivityLogService $activityLog
    ): JsonResponse {
        $user = $request->user();

        // 1. Verifikasi role karyawan aktif & tautan id_employee valid
        if (!$user || $user->role !== 'karyawan' || $user->status_user !== 'Aktif' || !$user->id_employee) {
            return response()->json([
                'message' => 'Presensi pulang hanya diperbolehkan untuk akun dengan role karyawan aktif yang tertaut dengan data karyawan.',
            ], 403);
        }

        $employee = Employee::find($user->id_employee);
        if (!$employee || $employee->status_karyawan !== 'Aktif') {
            return response()->json([
                'message' => 'Status karyawan tidak aktif atau data karyawan tidak ditemukan.',
            ], 403);
        }

        // 2. Validasi input koordinat dan lokasi kerja
        $validated = $request->validate([
            'id_location' => ['required', 'integer'],
            'latitude' => ['required', 'numeric', 'between:-90,90'],
            'longitude' => ['required', 'numeric', 'between:-180,180'],
        ]);

        $location = WorkLocation::active()
            ->where('id_location', $validated['id_location'])
            ->first();

        if (!$location) {
            return response()->json([
                'message' => 'Lokasi kerja tidak ditemukan atau sedang tidak aktif.',
            ], 404);
        }

        // 3. Validasi radius lokasi LBS di sisi server
        $locResult = $locationService->isWithinRadius(
            (float) $validated['latitude'],
            (float) $validated['longitude'],
            (float) $location->latitude,
            (float) $location->longitude,
            (float) $location->radius_meter
        );

        $jarakMeter = $locResult['jarak_meter'];
        $dalamRadius = $locResult['dalam_radius'];

        if (!$dalamRadius) {
            return response()->json([
                'message' => 'Presensi pulang ditolak. Posisi Anda berada di luar radius presensi (' . $jarakMeter . ' meter dari kantor, batas radius: ' . $location->radius_meter . ' meter).',
                'jarak_meter' => $jarakMeter,
                'radius_meter' => (int) $location->radius_meter,
                'dalam_radius' => false,
            ], 422);
        }

        $now = Carbon::now();
        $nowWib = Carbon::now('Asia/Jakarta');
        $today = $nowWib->toDateString();

        try {
            $txResult = DB::transaction(function () use ($user, $today, $now, $validated) {
                $attendance = Attendance::where('id_employee', $user->id_employee)
                    ->where('tanggal_presensi', $today)
                    ->lockForUpdate()
                    ->first();

                if (!$attendance || !$attendance->waktu_masuk) {
                    return [
                        'status' => 422,
                        'body' => [
                            'message' => 'Presensi pulang ditolak. Anda belum melakukan presensi masuk untuk hari ini.',
                        ],
                    ];
                }

                if ($attendance->waktu_pulang !== null) {
                    $jamPulang = Carbon::parse($attendance->waktu_pulang)->setTimezone('Asia/Jakarta')->format('H:i:s');
                    return [
                        'status' => 422,
                        'body' => [
                            'message' => 'Anda sudah melakukan presensi pulang untuk hari ini pada pukul ' . $jamPulang . ' WIB.',
                            'data' => $attendance->load(['location']),
                            'durasi_jam_kerja' => (float) $attendance->durasi_jam_kerja,
                        ],
                    ];
                }

                $waktuMasuk = Carbon::parse($attendance->waktu_masuk);
                if ($now->lessThan($waktuMasuk)) {
                    return [
                        'status' => 422,
                        'body' => [
                            'message' => 'Waktu presensi pulang tidak valid karena lebih awal daripada waktu presensi masuk.',
                        ],
                    ];
                }

                $diffInSeconds = $waktuMasuk->diffInSeconds($now);
                $durasiJam = max(0.00, round($diffInSeconds / 3600, 2));

                $hours = floor($diffInSeconds / 3600);
                $minutes = floor(($diffInSeconds % 3600) / 60);
                $formattedDurasi = $hours > 0 ? "{$hours} jam {$minutes} menit" : "{$minutes} menit";

                $attendance->update([
                    'waktu_pulang' => $now,
                    'latitude_pulang' => $validated['latitude'],
                    'longitude_pulang' => $validated['longitude'],
                    'durasi_jam_kerja' => $durasiJam,
                ]);

                // Deteksi potensi lembur jika waktu pulang melebihi jam pulang jadwal aktif
                $attendanceDate = Carbon::parse($attendance->tanggal_presensi)->format('Y-m-d');
                $schedule = null;
                try {
                    $scheduleResult = $this->resolveActiveSchedule($user->id_employee, $attendanceDate);
                    $schedule = ($scheduleResult['status'] === 'success') ? $scheduleResult['schedule'] : null;
                } catch (\Throwable $e) {
                    $schedule = null;
                }

                if ($schedule && !empty($schedule->jam_pulang)) {
                    $jadwalPulang = Carbon::createFromFormat('Y-m-d H:i:s', $attendanceDate . ' ' . $schedule->jam_pulang, 'Asia/Jakarta');
                    $waktuPulangWib = $now->copy()->setTimezone('Asia/Jakarta');

                    if ($waktuPulangWib->greaterThan($jadwalPulang)) {
                        $durasiPotensiMenit = (int) $jadwalPulang->diffInMinutes($waktuPulangWib);

                        if ($durasiPotensiMenit > 0) {
                            OvertimeRecord::firstOrCreate(
                                ['id_attendance' => $attendance->id_attendance],
                                [
                                    'waktu_mulai_potensi' => $jadwalPulang->copy()->setTimezone('UTC'),
                                    'waktu_selesai_potensi' => $now->copy(),
                                    'durasi_potensi_menit' => $durasiPotensiMenit,
                                    'durasi_disetujui_menit' => 0,
                                    'status_overtime' => 'Menunggu',
                                    'id_approver' => null,
                                    'catatan_admin' => null,
                                ]
                            );
                        }
                    }
                }

                return [
                    'status' => 200,
                    'attendance' => $attendance->fresh(['location']),
                    'durasi_jam_kerja' => $durasiJam,
                    'formatted_durasi' => $formattedDurasi,
                ];
            });

            if ($txResult['status'] !== 200) {
                return response()->json($txResult['body'], $txResult['status']);
            }

            $attendance = $txResult['attendance'];
            $jamPulangWib = $now->copy()->setTimezone('Asia/Jakarta')->format('H:i:s');

            $activityLog->record(
                $user,
                'attendance.check_out',
                'attendances',
                "Karyawan ID {$user->id_employee} melakukan check-out pada {$today} ({$txResult['durasi_jam_kerja']} jam).",
                Attendance::class,
                $attendance->id_attendance,
                ['durasi_jam_kerja' => $txResult['durasi_jam_kerja']],
                $request
            );

            return response()->json([
                'message' => 'Presensi pulang berhasil dicatat pada pukul ' . $jamPulangWib . ' WIB.',
                'data' => $attendance,
                'waktu_pulang' => $now->toIso8601String(),
                'durasi_jam_kerja' => $txResult['durasi_jam_kerja'],
                'formatted_durasi' => $txResult['formatted_durasi'],
                'jarak_meter' => $jarakMeter,
                'radius_meter' => (int) $location->radius_meter,
                'dalam_radius' => true,
            ], 200);
        } catch (\Throwable $e) {
            Log::error('Gagal menyimpan presensi pulang', ['error' => $e->getMessage()]);

            return response()->json([
                'message' => 'Terjadi kesalahan saat menyimpan data presensi pulang.',
            ], 500);
        }
    }

    /**
     * Menemukan jadwal kerja aktif karyawan pada tanggal tertentu.
     */
    protected function resolveActiveSchedule(int $idEmployee, string $date): array
    {
        $assignments = EmployeeWorkSchedule::with('workSchedule')
            ->where('id_employee', $idEmployee)
            ->where('berlaku_mulai', '<=', $date)
            ->where(function ($query) use ($date) {
                $query->whereNull('berlaku_sampai')
                      ->orWhere('berlaku_sampai', '>=', $date);
            })
            ->get();

        if ($assignments->count() > 1) {
            return [
                'status' => 'overlapping',
                'message' => 'Konfigurasi jadwal kerja bermasalah. Ditemukan lebih dari satu jadwal kerja aktif yang bertumpang tindih untuk tanggal presensi ini. Silakan hubungi admin.',
                'schedule' => null,
            ];
        }

        if ($assignments->isEmpty()) {
            return [
                'status' => 'not_found',
                'message' => 'Presensi masuk ditolak. Anda belum memiliki jadwal kerja aktif yang berlaku untuk tanggal presensi ini. Silakan hubungi admin.',
                'schedule' => null,
            ];
        }

        $schedule = $assignments->first()->workSchedule;

        if (!$schedule || $schedule->status_jadwal !== 'Aktif') {
            return [
                'status' => 'inactive',
                'message' => 'Jadwal kerja yang ditugaskan kepada Anda saat ini berstatus tidak aktif. Silakan hubungi admin.',
                'schedule' => null,
            ];
        }

        return [
            'status' => 'success',
            'message' => null,
            'schedule' => $schedule,
        ];
    }
}
