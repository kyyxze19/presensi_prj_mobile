<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AttendanceSummary;
use App\Services\ActivityLogService;
use App\Services\AttendanceSummaryService;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Log;

class AttendanceSummaryController extends Controller
{
    /**
     * Menampilkan daftar rekapitulasi presensi bulanan.
     * Admin & HR dapat melihat seluruh data dengan pagination dan filter.
     * Karyawan hanya dapat melihat data miliknya sendiri.
     */
    public function index(Request $request): JsonResponse
    {
        $request->validate([
            'id_employee' => ['nullable', 'integer'],
            'id_department' => ['nullable', 'integer'],
            'bulan' => ['nullable', 'integer', 'between:1,12'],
            'tahun' => ['nullable', 'integer', 'min:2000', 'max:2100'],
            'per_page' => ['nullable', 'integer', 'between:1,100'],
        ]);

        $user = $request->user();

        if (!$user) {
            return response()->json(['message' => 'Unauthenticated.'], 401);
        }

        $query = AttendanceSummary::with(['employee.department', 'employee.position']);

        if ($user->hasRole('admin', 'hr')) {
            if ($request->filled('id_employee')) {
                $query->where('id_employee', (int) $request->input('id_employee'));
            }
            if ($request->filled('id_department')) {
                $deptId = (int) $request->input('id_department');
                $query->whereHas('employee', fn ($q) => $q->where('id_department', $deptId));
            }
        } else {
            if (!$user->id_employee) {
                return response()->json([
                    'message' => 'Akun pengguna ini tidak tertaut dengan data karyawan.',
                ], 403);
            }

            $query->where('id_employee', $user->id_employee);
        }

        if ($request->filled('bulan') && $request->filled('tahun')) {
            $m = (int) $request->input('bulan');
            $y = (int) $request->input('tahun');

            $start = Carbon::createFromDate($y, $m, 1, 'Asia/Jakarta')->startOfMonth()->toDateString();
            $end = Carbon::createFromDate($y, $m, 1, 'Asia/Jakarta')->endOfMonth()->toDateString();
            $query->where('tanggal_mulai', $start)->where('tanggal_selesai', $end);
        } elseif ($request->filled('tahun')) {
            $y = (int) $request->input('tahun');
            $query->whereYear('tanggal_mulai', $y);
        }

        $perPage = (int) $request->input('per_page', 15);
        $summaries = $query->orderByDesc('tanggal_mulai')->orderBy('id_employee')->paginate($perPage);

        return response()->json([
            'message' => 'Daftar rekapitulasi presensi bulanan berhasil diambil.',
            'data' => $summaries,
        ], 200);
    }

    /**
     * Menampilkan detail satu rekaman rekapitulasi presensi.
     */
    public function show(Request $request, int $id): JsonResponse
    {
        $user = $request->user();

        if (!$user) {
            return response()->json(['message' => 'Unauthenticated.'], 401);
        }

        $summary = AttendanceSummary::with(['employee.department', 'employee.position', 'classificationResult'])->find($id);

        if (!$summary) {
            return response()->json(['message' => 'Rekapitulasi presensi tidak ditemukan.'], 404);
        }

        if (!$user->hasRole('admin', 'hr')) {
            if (!$user->id_employee || $summary->id_employee !== $user->id_employee) {
                return response()->json([
                    'message' => 'Anda tidak memiliki izin untuk mengakses rekap presensi ini.',
                ], 403);
            }
        }

        return response()->json([
            'message' => 'Detail rekapitulasi presensi berhasil diambil.',
            'data' => $summary,
        ], 200);
    }

    /**
     * Menghitung ulang rekapitulasi presensi bulanan (Khusus HR).
     */
    public function recalculate(
        Request $request,
        AttendanceSummaryService $service,
        ActivityLogService $activityLog
    ): JsonResponse {
        $user = $request->user();

        if (!$user || $user->role !== 'hr') {
            return response()->json([
                'message' => 'Akses ditolak. Perhitungan ulang rekapitulasi presensi hanya diperbolehkan untuk role HR.',
            ], 403);
        }

        $validated = $request->validate([
            'bulan' => 'required|integer|between:1,12',
            'tahun' => 'required|integer|min:2000|max:2100',
            'id_employee' => 'nullable|integer|exists:employees,id_employee',
            'kelas_aktual' => 'nullable|in:Disiplin,Cukup Disiplin,Tidak Disiplin',
        ]);

        try {
            $periode = sprintf('%04d-%02d', (int) $validated['tahun'], (int) $validated['bulan']);

            if (!empty($validated['id_employee'])) {
                $summary = $service->calculateForEmployee(
                    (int) $validated['id_employee'],
                    (int) $validated['bulan'],
                    (int) $validated['tahun'],
                    $validated['kelas_aktual'] ?? null
                );

                $activityLog->record(
                    $user,
                    'attendance_summary.recalculated',
                    'attendance_summaries',
                    "HR menghitung ulang rekap presensi karyawan ID {$validated['id_employee']} periode {$periode}.",
                    AttendanceSummary::class,
                    $summary->id_summary,
                    ['periode' => $periode],
                    $request
                );

                return response()->json([
                    'message' => 'Rekapitulasi presensi karyawan berhasil dihitung ulang.',
                    'data' => $summary->fresh(['employee']),
                ], 200);
            }

            $summaries = $service->calculateForAllEmployees(
                (int) $validated['bulan'],
                (int) $validated['tahun']
            );

            $activityLog->record(
                $user,
                'attendance_summary.recalculated_batch',
                'attendance_summaries',
                "HR menghitung ulang rekap presensi massal periode {$periode} (" . count($summaries) . ' karyawan).',
                null,
                null,
                ['periode' => $periode, 'total_karyawan' => count($summaries)],
                $request
            );

            return response()->json([
                'message' => 'Rekapitulasi presensi seluruh karyawan berhasil dihitung ulang.',
                'total_karyawan_diproses' => count($summaries),
                'data' => $summaries,
            ], 200);
        } catch (\Throwable $e) {
            Log::error('Gagal menghitung ulang rekapitulasi presensi', ['error' => $e->getMessage()]);

            return response()->json([
                'message' => 'Terjadi kesalahan saat menghitung ulang rekapitulasi presensi.',
            ], 500);
        }
    }
}
