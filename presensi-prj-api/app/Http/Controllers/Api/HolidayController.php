<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Holiday;
use App\Services\ActivityLogService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class HolidayController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $request->validate([
            'tahun' => ['nullable', 'integer', 'min:2000', 'max:2100'],
            'bulan' => ['nullable', 'integer', 'between:1,12'],
            'status_libur' => ['nullable', Rule::in(['Aktif', 'Tidak Aktif'])],
            'per_page' => ['nullable', 'integer', 'between:1,100'],
        ]);

        $query = Holiday::with(['department']);

        if ($request->user()->role === 'karyawan') {
            $query->active();
        } elseif ($request->filled('status_libur')) {
            $query->where('status_libur', $request->input('status_libur'));
        }

        if ($request->filled('tahun')) {
            $query->whereYear('tanggal', (int) $request->input('tahun'));
        }

        if ($request->filled('bulan')) {
            $query->whereMonth('tanggal', (int) $request->input('bulan'));
        }

        $perPage = (int) $request->input('per_page', 31);

        return response()->json([
            'message' => 'Daftar hari libur berhasil diambil.',
            'data' => $query->orderBy('tanggal')->paginate($perPage),
        ]);
    }

    public function store(Request $request, ActivityLogService $activityLog): JsonResponse
    {
        $validated = $request->validate([
            'tanggal' => ['required', 'date'],
            'nama_libur' => ['required', 'string', 'max:150'],
            'jenis_libur' => ['sometimes', Rule::in(['Nasional', 'Cuti Bersama', 'Perusahaan'])],
            'berlaku_untuk' => ['sometimes', Rule::in(['reguler', 'semua', 'departemen'])],
            'id_department' => ['nullable', 'integer', 'exists:departments,id_department'],
            'status_libur' => ['sometimes', Rule::in(['Aktif', 'Tidak Aktif'])],
            'keterangan' => ['nullable', 'string'],
        ]);

        if (($validated['berlaku_untuk'] ?? 'reguler') === 'departemen' && empty($validated['id_department'])) {
            return response()->json([
                'message' => 'id_department wajib diisi jika berlaku_untuk bernilai departemen.',
            ], 422);
        }

        $holiday = Holiday::create($validated);

        $activityLog->record(
            $request->user(),
            'holiday.created',
            'holidays',
            "Admin menambahkan hari libur {$holiday->nama_libur} ({$holiday->tanggal?->format('Y-m-d')}).",
            Holiday::class,
            $holiday->id_holiday,
            null,
            $request
        );

        return response()->json([
            'message' => 'Hari libur berhasil ditambahkan.',
            'data' => $holiday->load(['department']),
        ], 201);
    }

    public function show(int $id): JsonResponse
    {
        $holiday = Holiday::with(['department'])->find($id);

        if (!$holiday) {
            return response()->json(['message' => 'Hari libur tidak ditemukan.'], 404);
        }

        return response()->json([
            'message' => 'Detail hari libur berhasil diambil.',
            'data' => $holiday,
        ]);
    }

    public function update(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $holiday = Holiday::find($id);

        if (!$holiday) {
            return response()->json(['message' => 'Hari libur tidak ditemukan.'], 404);
        }

        $validated = $request->validate([
            'tanggal' => ['sometimes', 'required', 'date'],
            'nama_libur' => ['sometimes', 'required', 'string', 'max:150'],
            'jenis_libur' => ['sometimes', Rule::in(['Nasional', 'Cuti Bersama', 'Perusahaan'])],
            'berlaku_untuk' => ['sometimes', Rule::in(['reguler', 'semua', 'departemen'])],
            'id_department' => ['sometimes', 'nullable', 'integer', 'exists:departments,id_department'],
            'status_libur' => ['sometimes', Rule::in(['Aktif', 'Tidak Aktif'])],
            'keterangan' => ['sometimes', 'nullable', 'string'],
        ]);

        $scope = $validated['berlaku_untuk'] ?? $holiday->berlaku_untuk;
        $deptId = array_key_exists('id_department', $validated) ? $validated['id_department'] : $holiday->id_department;

        if ($scope === 'departemen' && empty($deptId)) {
            return response()->json([
                'message' => 'id_department wajib diisi jika berlaku_untuk bernilai departemen.',
            ], 422);
        }

        $holiday->update($validated);

        $activityLog->record(
            $request->user(),
            'holiday.updated',
            'holidays',
            "Admin memperbarui hari libur {$holiday->nama_libur}.",
            Holiday::class,
            $holiday->id_holiday,
            null,
            $request
        );

        return response()->json([
            'message' => 'Hari libur berhasil diperbarui.',
            'data' => $holiday->fresh(['department']),
        ]);
    }

    public function destroy(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $holiday = Holiday::find($id);

        if (!$holiday) {
            return response()->json(['message' => 'Hari libur tidak ditemukan.'], 404);
        }

        $name = $holiday->nama_libur;
        $targetId = $holiday->id_holiday;
        $holiday->delete();

        $activityLog->record(
            $request->user(),
            'holiday.deleted',
            'holidays',
            "Admin menghapus hari libur {$name}.",
            Holiday::class,
            $targetId,
            null,
            $request
        );

        return response()->json(['message' => 'Hari libur berhasil dihapus.']);
    }
}
