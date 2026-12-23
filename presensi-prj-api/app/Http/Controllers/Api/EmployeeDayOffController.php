<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\EmployeeDayOff;
use App\Services\ActivityLogService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class EmployeeDayOffController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $request->validate([
            'id_employee' => ['nullable', 'integer'],
            'tipe_override' => ['nullable', Rule::in(['OFF', 'KERJA'])],
            'tanggal_mulai' => ['nullable', 'date'],
            'tanggal_selesai' => ['nullable', 'date'],
            'per_page' => ['nullable', 'integer', 'between:1,100'],
        ]);

        $user = $request->user();
        $query = EmployeeDayOff::with(['employee', 'creator:id_user,username,role']);

        if ($user->role === 'karyawan') {
            if (!$user->id_employee) {
                return response()->json(['message' => 'Akun tidak tertaut dengan karyawan.'], 403);
            }
            $query->where('id_employee', $user->id_employee);
        } elseif ($request->filled('id_employee')) {
            $query->where('id_employee', (int) $request->input('id_employee'));
        }

        if ($request->filled('tipe_override')) {
            $query->where('tipe_override', $request->input('tipe_override'));
        }

        if ($request->filled('tanggal_mulai')) {
            $query->where('tanggal', '>=', $request->input('tanggal_mulai'));
        }

        if ($request->filled('tanggal_selesai')) {
            $query->where('tanggal', '<=', $request->input('tanggal_selesai'));
        }

        $perPage = (int) $request->input('per_page', 15);

        return response()->json([
            'message' => 'Daftar jadwal OFF/override khusus karyawan berhasil diambil.',
            'data' => $query->orderByDesc('tanggal')->paginate($perPage),
        ]);
    }

    public function store(Request $request, ActivityLogService $activityLog): JsonResponse
    {
        $validated = $request->validate([
            'id_employee' => ['required', 'integer', 'exists:employees,id_employee'],
            'tanggal' => ['required', 'date'],
            'tipe_override' => ['sometimes', Rule::in(['OFF', 'KERJA'])],
            'alasan' => ['nullable', 'string', 'max:255'],
        ]);

        $exists = EmployeeDayOff::where('id_employee', $validated['id_employee'])
            ->where('tanggal', $validated['tanggal'])
            ->exists();

        if ($exists) {
            return response()->json([
                'message' => 'Jadwal override untuk karyawan pada tanggal tersebut sudah terdaftar.',
            ], 422);
        }

        $dayOff = EmployeeDayOff::create([
            'id_employee' => $validated['id_employee'],
            'tanggal' => $validated['tanggal'],
            'tipe_override' => $validated['tipe_override'] ?? 'OFF',
            'alasan' => $validated['alasan'] ?? null,
            'created_by' => $request->user()->id_user,
        ]);

        $activityLog->record(
            $request->user(),
            'employee_day_off.created',
            'employee_day_offs',
            "Admin menetapkan {$dayOff->tipe_override} untuk karyawan ID {$dayOff->id_employee} pada {$dayOff->tanggal?->format('Y-m-d')}.",
            EmployeeDayOff::class,
            $dayOff->id_day_off,
            null,
            $request
        );

        return response()->json([
            'message' => 'Jadwal OFF/override khusus karyawan berhasil ditambahkan.',
            'data' => $dayOff->load(['employee']),
        ], 201);
    }

    public function show(Request $request, int $id): JsonResponse
    {
        $dayOff = EmployeeDayOff::with(['employee', 'creator:id_user,username,role'])->find($id);

        if (!$dayOff) {
            return response()->json(['message' => 'Data jadwal override tidak ditemukan.'], 404);
        }

        $user = $request->user();
        if ($user->role === 'karyawan' && $dayOff->id_employee !== $user->id_employee) {
            return response()->json(['message' => 'Anda tidak memiliki izin mengakses data ini.'], 403);
        }

        return response()->json([
            'message' => 'Detail jadwal override berhasil diambil.',
            'data' => $dayOff,
        ]);
    }

    public function update(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $dayOff = EmployeeDayOff::find($id);

        if (!$dayOff) {
            return response()->json(['message' => 'Data jadwal override tidak ditemukan.'], 404);
        }

        $validated = $request->validate([
            'tanggal' => ['sometimes', 'required', 'date'],
            'tipe_override' => ['sometimes', Rule::in(['OFF', 'KERJA'])],
            'alasan' => ['sometimes', 'nullable', 'string', 'max:255'],
        ]);

        if (isset($validated['tanggal']) && $validated['tanggal'] !== $dayOff->tanggal->toDateString()) {
            $dup = EmployeeDayOff::where('id_employee', $dayOff->id_employee)
                ->where('tanggal', $validated['tanggal'])
                ->where('id_day_off', '!=', $dayOff->id_day_off)
                ->exists();

            if ($dup) {
                return response()->json([
                    'message' => 'Jadwal override untuk karyawan pada tanggal tersebut sudah terdaftar.',
                ], 422);
            }
        }

        $dayOff->update($validated);

        $activityLog->record(
            $request->user(),
            'employee_day_off.updated',
            'employee_day_offs',
            "Admin memperbarui jadwal override ID {$dayOff->id_day_off}.",
            EmployeeDayOff::class,
            $dayOff->id_day_off,
            null,
            $request
        );

        return response()->json([
            'message' => 'Jadwal override berhasil diperbarui.',
            'data' => $dayOff->fresh(['employee']),
        ]);
    }

    public function destroy(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $dayOff = EmployeeDayOff::find($id);

        if (!$dayOff) {
            return response()->json(['message' => 'Data jadwal override tidak ditemukan.'], 404);
        }

        $targetId = $dayOff->id_day_off;
        $dayOff->delete();

        $activityLog->record(
            $request->user(),
            'employee_day_off.deleted',
            'employee_day_offs',
            "Admin menghapus jadwal override ID {$targetId}.",
            EmployeeDayOff::class,
            $targetId,
            null,
            $request
        );

        return response()->json(['message' => 'Jadwal override berhasil dihapus.']);
    }
}
