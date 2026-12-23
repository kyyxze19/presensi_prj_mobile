<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\OvertimeRecord;
use App\Services\ActivityLogService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Validation\Rule;

class OvertimeController extends Controller
{
    /**
     * Menampilkan daftar catatan lembur.
     * Admin & HR dapat melihat seluruh catatan dan memfilter; Karyawan hanya melihat miliknya sendiri.
     */
    public function index(Request $request): JsonResponse
    {
        $request->validate([
            'id_employee' => ['nullable', 'integer'],
            'status' => ['nullable', Rule::in(['Menunggu', 'Disetujui', 'Ditolak'])],
            'status_overtime' => ['nullable', Rule::in(['Menunggu', 'Disetujui', 'Ditolak'])],
            'tanggal_mulai' => ['nullable', 'date'],
            'tanggal_selesai' => ['nullable', 'date'],
            'per_page' => ['nullable', 'integer', 'between:1,100'],
        ]);

        $user = $request->user();

        if (!$user) {
            return response()->json(['message' => 'Unauthenticated.'], 401);
        }

        $query = OvertimeRecord::with([
            'attendance.employee',
            'attendance.location',
            'approver:id_user,username,role',
        ]);

        if ($user->hasRole('admin', 'hr')) {
            if ($request->filled('id_employee')) {
                $query->whereHas('attendance', function ($q) use ($request) {
                    $q->where('id_employee', (int) $request->input('id_employee'));
                });
            }
        } else {
            if (!$user->id_employee) {
                return response()->json([
                    'message' => 'Akun pengguna ini tidak tertaut dengan data karyawan.',
                ], 403);
            }

            $query->whereHas('attendance', function ($q) use ($user) {
                $q->where('id_employee', $user->id_employee);
            });
        }

        if ($request->filled('status')) {
            $query->where('status_overtime', $request->input('status'));
        } elseif ($request->filled('status_overtime')) {
            $query->where('status_overtime', $request->input('status_overtime'));
        }

        if ($request->filled('tanggal_mulai')) {
            $query->whereHas('attendance', function ($q) use ($request) {
                $q->where('tanggal_presensi', '>=', $request->input('tanggal_mulai'));
            });
        }

        if ($request->filled('tanggal_selesai')) {
            $query->whereHas('attendance', function ($q) use ($request) {
                $q->where('tanggal_presensi', '<=', $request->input('tanggal_selesai'));
            });
        }

        $totalRecords = (clone $query)->count();
        $totalPotensi = (int) (clone $query)->sum('durasi_potensi_menit');
        $totalDisetujui = (int) (clone $query)->sum('durasi_disetujui_menit');

        $perPage = (int) $request->input('per_page', 15);
        $paginator = $query->orderByDesc('id_overtime')->paginate($perPage);

        return response()->json([
            'message' => 'Daftar catatan lembur berhasil diambil.',
            'summary' => [
                'total_records' => $totalRecords,
                'total_potensi_menit' => $totalPotensi,
                'total_disetujui_menit' => $totalDisetujui,
            ],
            'meta' => [
                'current_page' => $paginator->currentPage(),
                'last_page' => $paginator->lastPage(),
                'per_page' => $paginator->perPage(),
                'total' => $paginator->total(),
            ],
            'data' => $paginator->items(),
        ], 200);
    }

    /**
     * Menampilkan detail satu catatan lembur.
     * Admin & HR dapat melihat catatan mana pun; karyawan hanya boleh melihat miliknya.
     */
    public function show(Request $request, int $id): JsonResponse
    {
        $user = $request->user();

        if (!$user) {
            return response()->json(['message' => 'Unauthenticated.'], 401);
        }

        $overtime = OvertimeRecord::with([
            'attendance.employee',
            'attendance.location',
            'approver:id_user,username,role',
        ])->find($id);

        if (!$overtime) {
            return response()->json(['message' => 'Catatan lembur tidak ditemukan.'], 404);
        }

        if (!$user->hasRole('admin', 'hr')) {
            if (!$user->id_employee || !$overtime->attendance || $overtime->attendance->id_employee !== $user->id_employee) {
                return response()->json([
                    'message' => 'Anda tidak memiliki izin untuk mengakses catatan lembur ini.',
                ], 403);
            }
        }

        return response()->json([
            'message' => 'Detail catatan lembur berhasil diambil.',
            'data' => $overtime,
        ], 200);
    }

    /**
     * Menyetujui catatan lembur (Khusus HR).
     */
    public function approve(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $user = $request->user();

        if (!$user || $user->role !== 'hr') {
            return response()->json([
                'message' => 'Akses ditolak. Persetujuan lembur hanya diperbolehkan untuk role HR.',
            ], 403);
        }

        $validated = $request->validate([
            'durasi_disetujui_menit' => ['required', 'integer', 'min:1'],
            'catatan_hr' => ['nullable', 'string', 'max:1000'],
            'catatan_admin' => ['nullable', 'string', 'max:1000'],
        ]);

        // Prioritas catatan: gunakan catatan_hr jika dikirim (non-null), fallback ke catatan_admin demi kompatibilitas klien lama
        $catatan = (array_key_exists('catatan_hr', $validated) && $validated['catatan_hr'] !== null)
            ? $validated['catatan_hr']
            : ($validated['catatan_admin'] ?? null);

        try {
            $result = DB::transaction(function () use ($id, $validated, $user, $catatan) {
                $overtime = OvertimeRecord::lockForUpdate()->find($id);

                if (!$overtime) {
                    return [
                        'status' => 404,
                        'data' => ['message' => 'Catatan lembur tidak ditemukan.'],
                    ];
                }

                if ($overtime->status_overtime !== 'Menunggu') {
                    return [
                        'status' => 422,
                        'data' => [
                            'message' => 'Catatan lembur ini sudah diproses sebelumnya dengan status ' . $overtime->status_overtime . ' dan tidak dapat disetujui ulang.',
                        ],
                    ];
                }

                if ($validated['durasi_disetujui_menit'] > $overtime->durasi_potensi_menit) {
                    return [
                        'status' => 422,
                        'data' => [
                            'message' => 'Durasi lembur yang disetujui (' . $validated['durasi_disetujui_menit'] . ' menit) tidak boleh melampaui durasi potensi (' . $overtime->durasi_potensi_menit . ' menit).',
                        ],
                    ];
                }

                $overtime->update([
                    'durasi_disetujui_menit' => $validated['durasi_disetujui_menit'],
                    'status_overtime' => 'Disetujui',
                    'id_approver' => $user->id_user,
                    'catatan_admin' => $catatan,
                ]);

                return [
                    'status' => 200,
                    'data' => [
                        'message' => 'Catatan lembur berhasil disetujui.',
                        'data' => $overtime->fresh([
                            'attendance.employee',
                            'attendance.location',
                            'approver:id_user,username,role',
                        ]),
                    ],
                ];
            });

            if ($result['status'] === 200) {
                $activityLog->record(
                    $user,
                    'overtime.approved',
                    'overtimes',
                    "HR menyetujui lembur ID {$id} ({$validated['durasi_disetujui_menit']} menit).",
                    OvertimeRecord::class,
                    $id,
                    ['durasi_disetujui_menit' => $validated['durasi_disetujui_menit']],
                    $request
                );
            }

            return response()->json($result['data'], $result['status']);
        } catch (\Throwable $e) {
            Log::error('Gagal memproses persetujuan lembur', ['error' => $e->getMessage()]);

            return response()->json([
                'message' => 'Terjadi kesalahan saat memproses persetujuan lembur.',
            ], 500);
        }
    }

    /**
     * Menolak catatan lembur (Khusus HR).
     */
    public function reject(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $user = $request->user();

        if (!$user || $user->role !== 'hr') {
            return response()->json([
                'message' => 'Akses ditolak. Penolakan lembur hanya diperbolehkan untuk role HR.',
            ], 403);
        }

        $validated = $request->validate([
            'catatan_hr' => ['nullable', 'string', 'max:1000'],
            'catatan_admin' => ['nullable', 'string', 'max:1000'],
        ]);

        // Prioritas catatan: gunakan catatan_hr jika dikirim (non-null), fallback ke catatan_admin demi kompatibilitas klien lama
        $catatan = (array_key_exists('catatan_hr', $validated) && $validated['catatan_hr'] !== null)
            ? $validated['catatan_hr']
            : ($validated['catatan_admin'] ?? null);

        try {
            $result = DB::transaction(function () use ($id, $user, $catatan) {
                $overtime = OvertimeRecord::lockForUpdate()->find($id);

                if (!$overtime) {
                    return [
                        'status' => 404,
                        'data' => ['message' => 'Catatan lembur tidak ditemukan.'],
                    ];
                }

                if ($overtime->status_overtime !== 'Menunggu') {
                    return [
                        'status' => 422,
                        'data' => [
                            'message' => 'Catatan lembur ini sudah diproses sebelumnya dengan status ' . $overtime->status_overtime . ' dan tidak dapat diproses ulang.',
                        ],
                    ];
                }

                $overtime->update([
                    'durasi_disetujui_menit' => 0,
                    'status_overtime' => 'Ditolak',
                    'id_approver' => $user->id_user,
                    'catatan_admin' => $catatan,
                ]);

                return [
                    'status' => 200,
                    'data' => [
                        'message' => 'Catatan lembur berhasil ditolak.',
                        'data' => $overtime->fresh([
                            'attendance.employee',
                            'attendance.location',
                            'approver:id_user,username,role',
                        ]),
                    ],
                ];
            });

            if ($result['status'] === 200) {
                $activityLog->record(
                    $user,
                    'overtime.rejected',
                    'overtimes',
                    "HR menolak lembur ID {$id}.",
                    OvertimeRecord::class,
                    $id,
                    null,
                    $request
                );
            }

            return response()->json($result['data'], $result['status']);
        } catch (\Throwable $e) {
            Log::error('Gagal memproses penolakan lembur', ['error' => $e->getMessage()]);

            return response()->json([
                'message' => 'Terjadi kesalahan saat memproses penolakan lembur.',
            ], 500);
        }
    }
}
