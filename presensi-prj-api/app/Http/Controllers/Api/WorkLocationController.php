<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\WorkLocation;
use App\Services\ActivityLogService;
use App\Services\LocationService;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class WorkLocationController extends Controller
{
    /**
     * Mengambil daftar lokasi kerja (aktif secara default; Admin/HR dapat melihat nonaktif via ?include_inactive=1).
     */
    public function index(Request $request): JsonResponse
    {
        $query = WorkLocation::query();
        $user = $request->user();

        if (!($user && $user->hasRole('admin', 'hr') && $request->boolean('include_inactive'))) {
            $query->active();
        }

        $locations = $query->orderBy('id_location', 'asc')->get();

        return response()->json([
            'data' => $locations,
        ]);
    }

    /**
     * Mengambil detail satu lokasi kerja berdasarkan ID.
     */
    public function show(Request $request, string $id): JsonResponse
    {
        $query = WorkLocation::where('id_location', $id);
        $user = $request->user();

        if (!($user && $user->hasRole('admin', 'hr'))) {
            $query->active();
        }

        $location = $query->first();

        if (!$location) {
            return response()->json([
                'message' => 'Lokasi kerja tidak ditemukan.',
            ], 404);
        }

        return response()->json([
            'data' => $location,
        ]);
    }

    /**
     * Menambahkan lokasi kerja baru (Khusus Admin).
     */
    public function store(Request $request, ActivityLogService $activityLog): JsonResponse
    {
        $validated = $request->validate([
            'nama_lokasi' => ['required', 'string', 'max:100'],
            'alamat' => ['nullable', 'string'],
            'latitude' => ['required', 'numeric', 'between:-90,90'],
            'longitude' => ['required', 'numeric', 'between:-180,180'],
            'radius_meter' => ['required', 'integer', 'min:10', 'max:10000'],
            'status_lokasi' => ['sometimes', Rule::in(['Aktif', 'Tidak Aktif'])],
        ]);

        $location = WorkLocation::create($validated);

        $activityLog->record(
            $request->user(),
            'work_location.created',
            'work_locations',
            "Admin menambahkan lokasi kerja {$location->nama_lokasi}.",
            WorkLocation::class,
            $location->id_location,
            null,
            $request
        );

        return response()->json([
            'message' => 'Lokasi kerja berhasil ditambahkan.',
            'data' => $location->fresh(),
        ], 201);
    }

    /**
     * Memperbarui lokasi kerja (Khusus Admin).
     */
    public function update(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $location = WorkLocation::find($id);

        if (!$location) {
            return response()->json(['message' => 'Lokasi kerja tidak ditemukan.'], 404);
        }

        $validated = $request->validate([
            'nama_lokasi' => ['sometimes', 'required', 'string', 'max:100'],
            'alamat' => ['sometimes', 'nullable', 'string'],
            'latitude' => ['sometimes', 'required', 'numeric', 'between:-90,90'],
            'longitude' => ['sometimes', 'required', 'numeric', 'between:-180,180'],
            'radius_meter' => ['sometimes', 'required', 'integer', 'min:10', 'max:10000'],
            'status_lokasi' => ['sometimes', Rule::in(['Aktif', 'Tidak Aktif'])],
        ]);

        $location->update($validated);

        $activityLog->record(
            $request->user(),
            'work_location.updated',
            'work_locations',
            "Admin memperbarui lokasi kerja {$location->nama_lokasi}.",
            WorkLocation::class,
            $location->id_location,
            null,
            $request
        );

        return response()->json([
            'message' => 'Lokasi kerja berhasil diperbarui.',
            'data' => $location->fresh(),
        ]);
    }

    /**
     * Menghapus lokasi kerja (Khusus Admin).
     */
    public function destroy(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $location = WorkLocation::find($id);

        if (!$location) {
            return response()->json(['message' => 'Lokasi kerja tidak ditemukan.'], 404);
        }

        try {
            $name = $location->nama_lokasi;
            $targetId = $location->id_location;
            $location->delete();

            $activityLog->record(
                $request->user(),
                'work_location.deleted',
                'work_locations',
                "Admin menghapus lokasi kerja {$name}.",
                WorkLocation::class,
                $targetId,
                null,
                $request
            );

            return response()->json(['message' => 'Lokasi kerja berhasil dihapus.']);
        } catch (QueryException $e) {
            return response()->json([
                'message' => 'Lokasi kerja tidak dapat dihapus karena masih digunakan oleh data presensi. Ubah status_lokasi menjadi Tidak Aktif sebagai gantinya.',
            ], 422);
        }
    }

    /**
     * Memvalidasi apakah koordinat GPS pengguna berada di dalam radius lokasi kerja.
     */
    public function validateLocation(Request $request, LocationService $locationService): JsonResponse
    {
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
                'message' => 'Lokasi kerja tidak ditemukan.',
            ], 404);
        }

        $result = $locationService->isWithinRadius(
            (float) $validated['latitude'],
            (float) $validated['longitude'],
            (float) $location->latitude,
            (float) $location->longitude,
            (float) $location->radius_meter
        );

        $jarakMeter = $result['jarak_meter'];
        $dalamRadius = $result['dalam_radius'];

        $message = $dalamRadius
            ? 'Posisi Anda berada di dalam radius presensi.'
            : 'Posisi Anda berada di luar radius presensi yang diizinkan.';

        return response()->json([
            'id_location' => (int) $location->id_location,
            'nama_lokasi' => $location->nama_lokasi,
            'jarak_meter' => $jarakMeter,
            'radius_meter' => (int) $location->radius_meter,
            'dalam_radius' => $dalamRadius,
            'message' => $message,
        ], 200);
    }
}
