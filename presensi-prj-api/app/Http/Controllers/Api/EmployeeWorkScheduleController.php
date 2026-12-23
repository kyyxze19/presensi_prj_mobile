<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\EmployeeWorkSchedule;
use App\Services\ActivityLogService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class EmployeeWorkScheduleController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $request->validate([
            'id_employee' => ['nullable', 'integer'],
            'id_schedule' => ['nullable', 'integer'],
            'per_page' => ['nullable', 'integer', 'between:1,100'],
        ]);

        $query = EmployeeWorkSchedule::with(['employee', 'workSchedule']);

        if ($request->filled('id_employee')) {
            $query->where('id_employee', (int) $request->input('id_employee'));
        }

        if ($request->filled('id_schedule')) {
            $query->where('id_schedule', (int) $request->input('id_schedule'));
        }

        $perPage = (int) $request->input('per_page', 15);

        return response()->json([
            'message' => 'Daftar penugasan jadwal karyawan berhasil diambil.',
            'data' => $query->orderByDesc('berlaku_mulai')->paginate($perPage),
        ]);
    }

    public function store(Request $request, ActivityLogService $activityLog): JsonResponse
    {
        $validated = $request->validate([
            'id_employee' => ['required', 'integer', 'exists:employees,id_employee'],
            'id_schedule' => ['required', 'integer', 'exists:work_schedules,id_schedule'],
            'berlaku_mulai' => ['required', 'date'],
            'berlaku_sampai' => ['nullable', 'date', 'after_or_equal:berlaku_mulai'],
        ]);

        if ($this->hasOverlap($validated['id_employee'], $validated['berlaku_mulai'], $validated['berlaku_sampai'] ?? null)) {
            return response()->json([
                'message' => 'Rentang tanggal penugasan jadwal bertumpang tindih dengan jadwal karyawan yang sudah ada.',
            ], 422);
        }

        $assignment = EmployeeWorkSchedule::create($validated);

        $activityLog->record(
            $request->user(),
            'employee_schedule.created',
            'work_schedules',
            "Admin menugaskan jadwal ID {$assignment->id_schedule} kepada karyawan ID {$assignment->id_employee}.",
            EmployeeWorkSchedule::class,
            $assignment->id,
            $validated,
            $request
        );

        return response()->json([
            'message' => 'Penugasan jadwal karyawan berhasil ditambahkan.',
            'data' => $assignment->load(['employee', 'workSchedule']),
        ], 201);
    }

    public function show(int $id): JsonResponse
    {
        $assignment = EmployeeWorkSchedule::with(['employee', 'workSchedule'])->find($id);

        if (!$assignment) {
            return response()->json(['message' => 'Penugasan jadwal tidak ditemukan.'], 404);
        }

        return response()->json([
            'message' => 'Detail penugasan jadwal berhasil diambil.',
            'data' => $assignment,
        ]);
    }

    public function update(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $assignment = EmployeeWorkSchedule::find($id);

        if (!$assignment) {
            return response()->json(['message' => 'Penugasan jadwal tidak ditemukan.'], 404);
        }

        $validated = $request->validate([
            'id_schedule' => ['sometimes', 'required', 'integer', 'exists:work_schedules,id_schedule'],
            'berlaku_mulai' => ['sometimes', 'required', 'date'],
            'berlaku_sampai' => ['sometimes', 'nullable', 'date'],
        ]);

        $start = $validated['berlaku_mulai'] ?? $assignment->berlaku_mulai->toDateString();
        $end = array_key_exists('berlaku_sampai', $validated)
            ? $validated['berlaku_sampai']
            : $assignment->berlaku_sampai?->toDateString();

        if ($end !== null && $end < $start) {
            return response()->json([
                'message' => 'Tanggal berlaku_sampai harus lebih besar atau sama dengan berlaku_mulai.',
            ], 422);
        }

        if ($this->hasOverlap($assignment->id_employee, $start, $end, $assignment->id)) {
            return response()->json([
                'message' => 'Rentang tanggal penugasan jadwal bertumpang tindih dengan jadwal karyawan yang sudah ada.',
            ], 422);
        }

        $assignment->update($validated);

        $activityLog->record(
            $request->user(),
            'employee_schedule.updated',
            'work_schedules',
            "Admin memperbarui penugasan jadwal ID {$assignment->id}.",
            EmployeeWorkSchedule::class,
            $assignment->id,
            null,
            $request
        );

        return response()->json([
            'message' => 'Penugasan jadwal karyawan berhasil diperbarui.',
            'data' => $assignment->fresh(['employee', 'workSchedule']),
        ]);
    }

    public function destroy(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $assignment = EmployeeWorkSchedule::find($id);

        if (!$assignment) {
            return response()->json(['message' => 'Penugasan jadwal tidak ditemukan.'], 404);
        }

        $targetId = $assignment->id;
        $assignment->delete();

        $activityLog->record(
            $request->user(),
            'employee_schedule.deleted',
            'work_schedules',
            "Admin menghapus penugasan jadwal ID {$targetId}.",
            EmployeeWorkSchedule::class,
            $targetId,
            null,
            $request
        );

        return response()->json(['message' => 'Penugasan jadwal karyawan berhasil dihapus.']);
    }

    protected function hasOverlap(int $idEmployee, string $startDate, ?string $endDate, ?int $ignoreId = null): bool
    {
        $query = EmployeeWorkSchedule::where('id_employee', $idEmployee);

        if ($ignoreId !== null) {
            $query->where('id', '!=', $ignoreId);
        }

        $existing = $query->get();

        foreach ($existing as $row) {
            $rowStart = $row->berlaku_mulai->toDateString();
            $rowEnd = $row->berlaku_sampai?->toDateString();

            $startsBeforeRowEnds = ($rowEnd === null || $startDate <= $rowEnd);
            $endsAfterRowStarts = ($endDate === null || $endDate >= $rowStart);

            if ($startsBeforeRowEnds && $endsAfterRowStarts) {
                return true;
            }
        }

        return false;
    }
}
