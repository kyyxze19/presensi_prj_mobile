<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Department;
use App\Services\ActivityLogService;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class DepartmentController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $request->validate([
            'status_departemen' => ['nullable', Rule::in(['Aktif', 'Tidak Aktif'])],
            'per_page' => ['nullable', 'integer', 'between:1,100'],
        ]);

        $query = Department::withCount('employees');

        if ($request->filled('status_departemen')) {
            $query->where('status_departemen', $request->input('status_departemen'));
        }

        $perPage = (int) $request->input('per_page', 15);

        return response()->json([
            'message' => 'Daftar departemen berhasil diambil.',
            'data' => $query->orderBy('nama_departemen')->paginate($perPage),
        ]);
    }

    public function store(Request $request, ActivityLogService $activityLog): JsonResponse
    {
        $validated = $request->validate([
            'kode_departemen' => ['required', 'string', 'max:30', 'unique:departments,kode_departemen'],
            'nama_departemen' => ['required', 'string', 'max:100', 'unique:departments,nama_departemen'],
            'deskripsi' => ['nullable', 'string'],
            'status_departemen' => ['sometimes', Rule::in(['Aktif', 'Tidak Aktif'])],
        ]);

        $department = Department::create($validated);

        $activityLog->record(
            $request->user(),
            'department.created',
            'departments',
            "Admin menambahkan departemen {$department->nama_departemen}.",
            Department::class,
            $department->id_department,
            null,
            $request
        );

        return response()->json([
            'message' => 'Departemen berhasil ditambahkan.',
            'data' => $department->fresh(),
        ], 201);
    }

    public function show(int $id): JsonResponse
    {
        $department = Department::withCount('employees')->find($id);

        if (!$department) {
            return response()->json(['message' => 'Departemen tidak ditemukan.'], 404);
        }

        return response()->json([
            'message' => 'Detail departemen berhasil diambil.',
            'data' => $department,
        ]);
    }

    public function update(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $department = Department::find($id);

        if (!$department) {
            return response()->json(['message' => 'Departemen tidak ditemukan.'], 404);
        }

        $validated = $request->validate([
            'kode_departemen' => ['sometimes', 'required', 'string', 'max:30', Rule::unique('departments', 'kode_departemen')->ignore($department->id_department, 'id_department')],
            'nama_departemen' => ['sometimes', 'required', 'string', 'max:100', Rule::unique('departments', 'nama_departemen')->ignore($department->id_department, 'id_department')],
            'deskripsi' => ['sometimes', 'nullable', 'string'],
            'status_departemen' => ['sometimes', Rule::in(['Aktif', 'Tidak Aktif'])],
        ]);

        $department->update($validated);

        $activityLog->record(
            $request->user(),
            'department.updated',
            'departments',
            "Admin memperbarui departemen {$department->nama_departemen}.",
            Department::class,
            $department->id_department,
            null,
            $request
        );

        return response()->json([
            'message' => 'Departemen berhasil diperbarui.',
            'data' => $department->fresh(),
        ]);
    }

    public function destroy(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $department = Department::find($id);

        if (!$department) {
            return response()->json(['message' => 'Departemen tidak ditemukan.'], 404);
        }

        try {
            $name = $department->nama_departemen;
            $targetId = $department->id_department;
            $department->delete();

            $activityLog->record(
                $request->user(),
                'department.deleted',
                'departments',
                "Admin menghapus departemen {$name}.",
                Department::class,
                $targetId,
                null,
                $request
            );

            return response()->json(['message' => 'Departemen berhasil dihapus.']);
        } catch (QueryException $e) {
            return response()->json([
                'message' => 'Departemen tidak dapat dihapus karena masih digunakan data lain.',
            ], 422);
        }
    }
}
