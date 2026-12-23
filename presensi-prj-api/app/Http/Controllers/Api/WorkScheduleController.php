<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Employee;
use App\Models\EmployeeDayOff;
use App\Models\WorkSchedule;
use App\Services\ActivityLogService;
use App\Services\WorkCalendarService;
use Carbon\Carbon;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class WorkScheduleController extends Controller
{
    protected array $validDays = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

    public function index(Request $request): JsonResponse
    {
        $request->validate([
            'tipe_jadwal' => ['nullable', Rule::in(['reguler', 'shift'])],
            'status_jadwal' => ['nullable', Rule::in(['Aktif', 'Tidak Aktif'])],
            'per_page' => ['nullable', 'integer', 'between:1,100'],
        ]);

        $query = WorkSchedule::query();

        if ($request->filled('tipe_jadwal')) {
            $query->where('tipe_jadwal', $request->input('tipe_jadwal'));
        }

        if ($request->filled('status_jadwal')) {
            $query->where('status_jadwal', $request->input('status_jadwal'));
        }

        $perPage = (int) $request->input('per_page', 15);

        return response()->json([
            'message' => 'Daftar jadwal kerja berhasil diambil.',
            'data' => $query->orderBy('id_schedule')->paginate($perPage),
        ]);
    }

    public function store(Request $request, ActivityLogService $activityLog): JsonResponse
    {
        $validated = $request->validate([
            'nama_jadwal' => ['required', 'string', 'max:100'],
            'tipe_jadwal' => ['sometimes', Rule::in(['reguler', 'shift'])],
            'jam_masuk' => ['required', 'date_format:H:i:s'],
            'jam_pulang' => ['required', 'date_format:H:i:s'],
            'toleransi_menit' => ['required', 'integer', 'min:0', 'max:180'],
            'hari_kerja' => ['required', 'array', 'min:1'],
            'hari_kerja.*' => ['required', Rule::in($this->validDays)],
            'status_jadwal' => ['sometimes', Rule::in(['Aktif', 'Tidak Aktif'])],
        ]);

        $validated['hari_kerja'] = array_values(array_unique($validated['hari_kerja']));
        $validated['tipe_jadwal'] = $validated['tipe_jadwal'] ?? 'reguler';
        $validated['status_jadwal'] = $validated['status_jadwal'] ?? 'Aktif';

        $schedule = WorkSchedule::create($validated);

        $activityLog->record(
            $request->user(),
            'work_schedule.created',
            'work_schedules',
            "Admin menambahkan jadwal kerja {$schedule->nama_jadwal} ({$schedule->tipe_jadwal}).",
            WorkSchedule::class,
            $schedule->id_schedule,
            null,
            $request
        );

        return response()->json([
            'message' => 'Jadwal kerja berhasil ditambahkan.',
            'data' => $schedule,
        ], 201);
    }

    public function show(int $id): JsonResponse
    {
        $schedule = WorkSchedule::find($id);

        if (!$schedule) {
            return response()->json(['message' => 'Jadwal kerja tidak ditemukan.'], 404);
        }

        return response()->json([
            'message' => 'Detail jadwal kerja berhasil diambil.',
            'data' => $schedule,
        ]);
    }

    public function update(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $schedule = WorkSchedule::find($id);

        if (!$schedule) {
            return response()->json(['message' => 'Jadwal kerja tidak ditemukan.'], 404);
        }

        $validated = $request->validate([
            'nama_jadwal' => ['sometimes', 'required', 'string', 'max:100'],
            'tipe_jadwal' => ['sometimes', Rule::in(['reguler', 'shift'])],
            'jam_masuk' => ['sometimes', 'required', 'date_format:H:i:s'],
            'jam_pulang' => ['sometimes', 'required', 'date_format:H:i:s'],
            'toleransi_menit' => ['sometimes', 'required', 'integer', 'min:0', 'max:180'],
            'hari_kerja' => ['sometimes', 'required', 'array', 'min:1'],
            'hari_kerja.*' => ['required', Rule::in($this->validDays)],
            'status_jadwal' => ['sometimes', Rule::in(['Aktif', 'Tidak Aktif'])],
        ]);

        if (isset($validated['hari_kerja'])) {
            $validated['hari_kerja'] = array_values(array_unique($validated['hari_kerja']));
        }

        $schedule->update($validated);

        $activityLog->record(
            $request->user(),
            'work_schedule.updated',
            'work_schedules',
            "Admin memperbarui jadwal kerja {$schedule->nama_jadwal}.",
            WorkSchedule::class,
            $schedule->id_schedule,
            null,
            $request
        );

        return response()->json([
            'message' => 'Jadwal kerja berhasil diperbarui.',
            'data' => $schedule->fresh(),
        ]);
    }

    public function destroy(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $schedule = WorkSchedule::find($id);

        if (!$schedule) {
            return response()->json(['message' => 'Jadwal kerja tidak ditemukan.'], 404);
        }

        try {
            $name = $schedule->nama_jadwal;
            $targetId = $schedule->id_schedule;
            $schedule->delete();

            $activityLog->record(
                $request->user(),
                'work_schedule.deleted',
                'work_schedules',
                "Admin menghapus jadwal kerja {$name}.",
                WorkSchedule::class,
                $targetId,
                null,
                $request
            );

            return response()->json(['message' => 'Jadwal kerja berhasil dihapus.']);
        } catch (QueryException $e) {
            return response()->json([
                'message' => 'Jadwal kerja tidak dapat dihapus karena masih ditugaskan kepada karyawan.',
            ], 422);
        }
    }

    /**
     * Mengambil jadwal kerja aktif & daftar OFF bulan berjalan untuk karyawan login.
     */
    public function mySchedule(Request $request, WorkCalendarService $calendarService): JsonResponse
    {
        $user = $request->user();

        if (!$user || !$user->id_employee) {
            return response()->json([
                'message' => 'Akun pengguna ini tidak tertaut dengan data karyawan.',
            ], 403);
        }

        $employee = Employee::find($user->id_employee);
        if (!$employee) {
            return response()->json(['message' => 'Data karyawan tidak ditemukan.'], 404);
        }

        $todayWib = Carbon::now('Asia/Jakarta');
        $todayStr = $todayWib->toDateString();
        $todayEval = $calendarService->evaluateSingleDate($employee, $todayStr);

        $dayOffs = EmployeeDayOff::where('id_employee', $employee->id_employee)
            ->whereBetween('tanggal', [$todayWib->copy()->startOfMonth()->toDateString(), $todayWib->copy()->endOfMonth()->toDateString()])
            ->orderBy('tanggal')
            ->get();

        return response()->json([
            'message' => 'Jadwal kerja karyawan berhasil diambil.',
            'data' => [
                'tanggal_hari_ini' => $todayStr,
                'is_working_day_today' => $todayEval['is_working_day'],
                'keterangan_hari_ini' => $todayEval['reason'],
                'active_schedule' => $todayEval['schedule'],
                'day_offs_bulan_ini' => $dayOffs,
            ],
        ]);
    }
}
