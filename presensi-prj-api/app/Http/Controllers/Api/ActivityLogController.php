<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\ActivityLog;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class ActivityLogController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $request->validate([
            'modul' => ['nullable', 'string', 'max:50'],
            'aksi' => ['nullable', 'string', 'max:100'],
            'id_user' => ['nullable', 'integer'],
            'role' => ['nullable', Rule::in(['admin', 'hr', 'karyawan'])],
            'tanggal_mulai' => ['nullable', 'date'],
            'tanggal_selesai' => ['nullable', 'date'],
            'per_page' => ['nullable', 'integer', 'between:1,100'],
        ]);

        $query = ActivityLog::with(['user:id_user,username,role']);

        if ($request->filled('modul')) {
            $query->where('modul', $request->input('modul'));
        }

        if ($request->filled('aksi')) {
            $query->where('aksi', $request->input('aksi'));
        }

        if ($request->filled('id_user')) {
            $query->where('id_user', (int) $request->input('id_user'));
        }

        if ($request->filled('role')) {
            $query->where('role', $request->input('role'));
        }

        if ($request->filled('tanggal_mulai')) {
            $query->whereDate('created_at', '>=', $request->input('tanggal_mulai'));
        }

        if ($request->filled('tanggal_selesai')) {
            $query->whereDate('created_at', '<=', $request->input('tanggal_selesai'));
        }

        $perPage = (int) $request->input('per_page', 20);

        return response()->json([
            'message' => 'Daftar activity log berhasil diambil.',
            'data' => $query->orderByDesc('id_log')->paginate($perPage),
        ]);
    }

    public function show(int $id): JsonResponse
    {
        $log = ActivityLog::with(['user:id_user,username,role'])->find($id);

        if (!$log) {
            return response()->json(['message' => 'Activity log tidak ditemukan.'], 404);
        }

        return response()->json([
            'message' => 'Detail activity log berhasil diambil.',
            'data' => $log,
        ]);
    }
}
