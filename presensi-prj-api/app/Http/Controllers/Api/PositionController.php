<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Position;
use App\Services\ActivityLogService;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class PositionController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $request->validate([
            'status_jabatan' => ['nullable', Rule::in(['Aktif', 'Tidak Aktif'])],
            'per_page' => ['nullable', 'integer', 'between:1,100'],
        ]);

        $query = Position::withCount('employees');

        if ($request->filled('status_jabatan')) {
            $query->where('status_jabatan', $request->input('status_jabatan'));
        }

        $perPage = (int) $request->input('per_page', 15);

        return response()->json([
            'message' => 'Daftar jabatan berhasil diambil.',
            'data' => $query->orderBy('nama_jabatan')->paginate($perPage),
        ]);
    }

    public function store(Request $request, ActivityLogService $activityLog): JsonResponse
    {
        $validated = $request->validate([
            'kode_jabatan' => ['required', 'string', 'max:30', 'unique:positions,kode_jabatan'],
            'nama_jabatan' => ['required', 'string', 'max:100', 'unique:positions,nama_jabatan'],
            'level_jabatan' => ['nullable', 'string', 'max:50'],
            'deskripsi' => ['nullable', 'string'],
            'status_jabatan' => ['sometimes', Rule::in(['Aktif', 'Tidak Aktif'])],
        ]);

        $position = Position::create($validated);

        $activityLog->record(
            $request->user(),
            'position.created',
            'positions',
            "Admin menambahkan jabatan {$position->nama_jabatan}.",
            Position::class,
            $position->id_position,
            null,
            $request
        );

        return response()->json([
            'message' => 'Jabatan berhasil ditambahkan.',
            'data' => $position->fresh(),
        ], 201);
    }

    public function show(int $id): JsonResponse
    {
        $position = Position::withCount('employees')->find($id);

        if (!$position) {
            return response()->json(['message' => 'Jabatan tidak ditemukan.'], 404);
        }

        return response()->json([
            'message' => 'Detail jabatan berhasil diambil.',
            'data' => $position,
        ]);
    }

    public function update(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $position = Position::find($id);

        if (!$position) {
            return response()->json(['message' => 'Jabatan tidak ditemukan.'], 404);
        }

        $validated = $request->validate([
            'kode_jabatan' => ['sometimes', 'required', 'string', 'max:30', Rule::unique('positions', 'kode_jabatan')->ignore($position->id_position, 'id_position')],
            'nama_jabatan' => ['sometimes', 'required', 'string', 'max:100', Rule::unique('positions', 'nama_jabatan')->ignore($position->id_position, 'id_position')],
            'level_jabatan' => ['sometimes', 'nullable', 'string', 'max:50'],
            'deskripsi' => ['sometimes', 'nullable', 'string'],
            'status_jabatan' => ['sometimes', Rule::in(['Aktif', 'Tidak Aktif'])],
        ]);

        $position->update($validated);

        $activityLog->record(
            $request->user(),
            'position.updated',
            'positions',
            "Admin memperbarui jabatan {$position->nama_jabatan}.",
            Position::class,
            $position->id_position,
            null,
            $request
        );

        return response()->json([
            'message' => 'Jabatan berhasil diperbarui.',
            'data' => $position->fresh(),
        ]);
    }

    public function destroy(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $position = Position::find($id);

        if (!$position) {
            return response()->json(['message' => 'Jabatan tidak ditemukan.'], 404);
        }

        try {
            $name = $position->nama_jabatan;
            $targetId = $position->id_position;
            $position->delete();

            $activityLog->record(
                $request->user(),
                'position.deleted',
                'positions',
                "Admin menghapus jabatan {$name}.",
                Position::class,
                $targetId,
                null,
                $request
            );

            return response()->json(['message' => 'Jabatan berhasil dihapus.']);
        } catch (QueryException $e) {
            return response()->json([
                'message' => 'Jabatan tidak dapat dihapus karena masih digunakan data lain.',
            ], 422);
        }
    }
}
