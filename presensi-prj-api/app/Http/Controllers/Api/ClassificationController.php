<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AttendanceSummary;
use App\Models\ClassificationResult;
use App\Services\ActivityLogService;
use App\Services\GaussianNaiveBayesService;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Validation\Rule;
use InvalidArgumentException;
use RuntimeException;

class ClassificationController extends Controller
{
    /**
     * Menjalankan klasifikasi Gaussian Naive Bayes berdasarkan parameter JSON prototipe
     * dan data attendance_summaries pada periode yang sudah selesai.
     * Khusus HR. Admin hanya memiliki akses read-only pada hasil klasifikasi.
     */
    public function classify(
        Request $request,
        GaussianNaiveBayesService $gnbService,
        ActivityLogService $activityLog
    ): JsonResponse {
        $user = $request->user();

        if (!$user || $user->role !== 'hr') {
            return response()->json([
                'message' => 'Akses ditolak. Eksekusi klasifikasi Gaussian Naive Bayes hanya diperbolehkan untuk role HR.',
            ], 403);
        }

        if (!$request->filled('id_employee') && $request->filled('employee_id')) {
            $request->merge(['id_employee' => $request->input('employee_id')]);
        }

        $validated = $request->validate([
            'id_summary' => ['nullable', 'integer', 'exists:attendance_summaries,id_summary'],
            'id_employee' => ['nullable', 'integer', 'exists:employees,id_employee'],
            'periode' => ['nullable', 'string', 'regex:/^\d{4}-(0[1-9]|1[0-2])$/'],
            'bulan' => ['nullable', 'integer', 'between:1,12'],
            'tahun' => ['nullable', 'integer', 'min:2000', 'max:2100'],
        ], [
            'id_employee.exists' => 'Karyawan tidak ditemukan.',
            'id_summary.exists' => 'Data rekapitulasi presensi tidak ditemukan.',
            'periode.regex' => 'Format periode harus YYYY-MM (contoh: 2026-10).',
        ]);

        $bulan = isset($validated['bulan']) ? (int) $validated['bulan'] : null;
        $tahun = isset($validated['tahun']) ? (int) $validated['tahun'] : null;

        if (!empty($validated['periode'])) {
            [$pTahun, $pBulan] = array_map('intval', explode('-', $validated['periode']));

            if (($tahun !== null && $tahun !== $pTahun) || ($bulan !== null && $bulan !== $pBulan)) {
                return response()->json([
                    'message' => 'Parameter periode tidak konsisten dengan parameter bulan/tahun.',
                ], 422);
            }

            $tahun = $pTahun;
            $bulan = $pBulan;
        } elseif (($bulan !== null) xor ($tahun !== null)) {
            return response()->json([
                'message' => 'Parameter bulan dan tahun harus diisi bersamaan, atau gunakan parameter periode (YYYY-MM).',
            ], 422);
        }

        $hasSummaryId = !empty($validated['id_summary']);
        $hasEmployeeId = !empty($validated['id_employee']);
        $hasPeriod = ($bulan !== null && $tahun !== null);

        if (!$hasSummaryId && !$hasPeriod) {
            return response()->json([
                'message' => 'Parameter periode (YYYY-MM) atau bulan & tahun wajib diisi apabila id_summary tidak diberikan.',
            ], 422);
        }

        try {
            $model = $gnbService->loadModel();

            if ($hasSummaryId) {
                $summary = AttendanceSummary::with(['employee'])->find($validated['id_summary']);

                return $this->processSingleSummary($summary, $gnbService, $activityLog, $request);
            }

            $startOfMonth = Carbon::createFromDate($tahun, $bulan, 1, 'Asia/Jakarta')->startOfMonth();
            $endOfMonth = Carbon::createFromDate($tahun, $bulan, 1, 'Asia/Jakarta')->endOfMonth();
            $todayWib = Carbon::now('Asia/Jakarta')->startOfDay();
            $periodeStr = sprintf('%04d-%02d', $tahun, $bulan);

            if (!$endOfMonth->copy()->startOfDay()->lessThan($todayWib)) {
                return response()->json([
                    'message' => 'Klasifikasi ditolak karena periode presensi (' . $startOfMonth->toDateString() . ' s.d. ' . $endOfMonth->toDateString() . ') belum selesai. Hanya periode yang sudah berakhir yang dapat diklasifikasikan.',
                    'periode' => $periodeStr,
                ], 422);
            }

            $startDate = $startOfMonth->toDateString();
            $endDate = $endOfMonth->toDateString();

            if ($hasEmployeeId) {
                $summary = AttendanceSummary::with(['employee'])
                    ->where('id_employee', (int) $validated['id_employee'])
                    ->where('tanggal_mulai', $startDate)
                    ->where('tanggal_selesai', $endDate)
                    ->first();

                if (!$summary) {
                    return response()->json([
                        'message' => "Data rekapitulasi presensi untuk karyawan ID {$validated['id_employee']} pada periode {$periodeStr} tidak ditemukan.",
                    ], 404);
                }

                return $this->processSingleSummary($summary, $gnbService, $activityLog, $request);
            }

            $summaries = AttendanceSummary::with(['employee'])
                ->where('tanggal_mulai', $startDate)
                ->where('tanggal_selesai', $endDate)
                ->orderBy('id_employee')
                ->get();

            if ($summaries->isEmpty()) {
                return response()->json([
                    'message' => "Tidak ada data rekapitulasi presensi untuk periode {$periodeStr}.",
                    'periode' => $periodeStr,
                    'total_diproses' => 0,
                    'total_ditolak' => 0,
                    'data' => [],
                    'rejected' => [],
                ], 404);
            }

            $results = [];
            $rejected = [];

            foreach ($summaries as $summary) {
                $featureCheck = $gnbService->extractFeaturesFromSummary($summary);
                if (!$featureCheck['valid']) {
                    $rejected[] = [
                        'id_summary' => $summary->id_summary,
                        'id_employee' => $summary->id_employee,
                        'missing_features' => $featureCheck['missing_features'],
                        'message' => $featureCheck['message'],
                    ];
                    continue;
                }

                $classified = $gnbService->classifySummary($summary);
                $results[] = $classified['result']->fresh(['attendanceSummary.employee']);
            }

            if (empty($results) && !empty($rejected)) {
                return response()->json([
                    'message' => 'Seluruh data rekapitulasi pada periode ini ditolak karena fitur input tidak lengkap atau bernilai NULL.',
                    'periode' => $periodeStr,
                    'total_diproses' => 0,
                    'total_ditolak' => count($rejected),
                    'data' => [],
                    'rejected' => $rejected,
                ], 422);
            }

            $activityLog->record(
                $user,
                'classification.executed_batch',
                'classifications',
                "HR menjalankan batch klasifikasi Gaussian Naive Bayes periode {$periodeStr} (" . count($results) . ' diproses, ' . count($rejected) . ' ditolak).',
                null,
                null,
                ['periode' => $periodeStr, 'total_diproses' => count($results), 'total_ditolak' => count($rejected)],
                $request
            );

            return response()->json([
                'message' => 'Batch klasifikasi Gaussian Naive Bayes berhasil dijalankan.',
                'periode' => $periodeStr,
                'model_version' => $model['model_version'] ?? 'prototype-1.0',
                'warning' => $model['warning'] ?? null,
                'total_diproses' => count($results),
                'total_ditolak' => count($rejected),
                'data' => $results,
                'rejected' => $rejected,
            ], 200);
        } catch (InvalidArgumentException $e) {
            return response()->json(['message' => $e->getMessage()], 422);
        } catch (RuntimeException $e) {
            Log::error('Gagal memuat model Gaussian Naive Bayes', ['error' => $e->getMessage()]);

            return response()->json([
                'message' => 'Parameter model Gaussian Naive Bayes tidak tersedia atau tidak valid.',
            ], 500);
        } catch (\Throwable $e) {
            Log::error('Gagal menjalankan klasifikasi Gaussian Naive Bayes', ['error' => $e->getMessage()]);

            return response()->json([
                'message' => 'Terjadi kesalahan saat menjalankan klasifikasi Gaussian Naive Bayes.',
            ], 500);
        }
    }

    protected function processSingleSummary(
        AttendanceSummary $summary,
        GaussianNaiveBayesService $gnbService,
        ActivityLogService $activityLog,
        Request $request
    ): JsonResponse {
        $periodCheck = $gnbService->validateCompletedPeriod($summary);
        if (!$periodCheck['completed']) {
            return response()->json([
                'message' => $periodCheck['message'],
                'id_summary' => $summary->id_summary,
                'periode' => Carbon::parse($summary->tanggal_mulai)->format('Y-m'),
            ], 422);
        }

        $featureCheck = $gnbService->extractFeaturesFromSummary($summary);
        if (!$featureCheck['valid']) {
            return response()->json([
                'message' => $featureCheck['message'],
                'id_summary' => $summary->id_summary,
                'missing_features' => $featureCheck['missing_features'],
            ], 422);
        }

        $classified = $gnbService->classifySummary($summary);
        $savedResult = $classified['result']->fresh(['attendanceSummary.employee']);
        $prediction = $classified['prediction'];
        $periode = Carbon::parse($summary->tanggal_mulai)->format('Y-m');

        $activityLog->record(
            $request->user(),
            'classification.executed',
            'classifications',
            "HR mengklasifikasikan karyawan ID {$summary->id_employee} periode {$periode}: {$prediction['kelas_prediksi']} ({$prediction['model_version']}).",
            ClassificationResult::class,
            $savedResult->id_classification,
            ['periode' => $periode, 'kelas_prediksi' => $prediction['kelas_prediksi'], 'model_version' => $prediction['model_version']],
            $request
        );

        return response()->json([
            'message' => 'Klasifikasi kedisiplinan karyawan berhasil dilakukan.',
            'id_employee' => $summary->id_employee,
            'periode' => $periode,
            'kelas_prediksi' => $prediction['kelas_prediksi'],
            'skor_log_posterior' => $prediction['skor_log_posterior'],
            'probabilitas_posterior' => $prediction['probabilitas_posterior'],
            'model_version' => $prediction['model_version'],
            'tanggal_klasifikasi' => $savedResult->tanggal_klasifikasi?->toIso8601String(),
            'features_used' => $classified['features_used'],
            'warning' => $prediction['warning'],
            'data' => $savedResult,
        ], 200);
    }

    /**
     * Menampilkan daftar hasil klasifikasi.
     * Admin & HR dapat melihat seluruh data dan memfilter; Karyawan hanya melihat miliknya.
     */
    public function index(Request $request): JsonResponse
    {
        $request->validate([
            'id_employee' => ['nullable', 'integer'],
            'id_department' => ['nullable', 'integer'],
            'kelas_prediksi' => ['nullable', Rule::in(['Disiplin', 'Cukup Disiplin', 'Tidak Disiplin'])],
            'bulan' => ['nullable', 'integer', 'between:1,12'],
            'tahun' => ['nullable', 'integer', 'min:2000', 'max:2100'],
            'per_page' => ['nullable', 'integer', 'between:1,100'],
        ]);

        $user = $request->user();

        if (!$user) {
            return response()->json(['message' => 'Unauthenticated.'], 401);
        }

        $query = ClassificationResult::with(['attendanceSummary.employee.department']);

        if ($user->hasRole('admin', 'hr')) {
            if ($request->filled('id_employee')) {
                $query->whereHas('attendanceSummary', function ($q) use ($request) {
                    $q->where('id_employee', (int) $request->input('id_employee'));
                });
            }
            if ($request->filled('id_department')) {
                $deptId = (int) $request->input('id_department');
                $query->whereHas('attendanceSummary.employee', fn ($q) => $q->where('id_department', $deptId));
            }
        } else {
            if (!$user->id_employee) {
                return response()->json([
                    'message' => 'Akun pengguna ini tidak tertaut dengan data karyawan.',
                ], 403);
            }

            $query->whereHas('attendanceSummary', function ($q) use ($user) {
                $q->where('id_employee', $user->id_employee);
            });
        }

        if ($request->filled('kelas_prediksi')) {
            $query->where('kelas_prediksi', $request->input('kelas_prediksi'));
        }

        if ($request->filled('bulan') && $request->filled('tahun')) {
            $m = (int) $request->input('bulan');
            $y = (int) $request->input('tahun');
            $start = Carbon::createFromDate($y, $m, 1, 'Asia/Jakarta')->startOfMonth()->toDateString();
            $end = Carbon::createFromDate($y, $m, 1, 'Asia/Jakarta')->endOfMonth()->toDateString();
            $query->whereHas('attendanceSummary', function ($q) use ($start, $end) {
                $q->where('tanggal_mulai', $start)->where('tanggal_selesai', $end);
            });
        }

        $perPage = (int) $request->input('per_page', 15);
        $results = $query->orderByDesc('id_classification')->paginate($perPage);

        return response()->json([
            'message' => 'Daftar hasil klasifikasi berhasil diambil.',
            'data' => $results,
        ], 200);
    }

    /**
     * Menampilkan detail satu hasil klasifikasi.
     */
    public function show(Request $request, int $id): JsonResponse
    {
        $user = $request->user();

        if (!$user) {
            return response()->json(['message' => 'Unauthenticated.'], 401);
        }

        $result = ClassificationResult::with(['attendanceSummary.employee.department'])->find($id);

        if (!$result) {
            return response()->json(['message' => 'Hasil klasifikasi tidak ditemukan.'], 404);
        }

        if (!$user->hasRole('admin', 'hr')) {
            if (!$user->id_employee || !$result->attendanceSummary || $result->attendanceSummary->id_employee !== $user->id_employee) {
                return response()->json([
                    'message' => 'Anda tidak memiliki izin untuk mengakses hasil klasifikasi ini.',
                ], 403);
            }
        }

        return response()->json([
            'message' => 'Detail hasil klasifikasi berhasil diambil.',
            'data' => $result,
        ], 200);
    }

    /**
     * Menampilkan status model prototipe Gaussian Naive Bayes dan audit ketersediaan dataset.
     * Read-only untuk Admin dan HR.
     */
    public function evaluation(Request $request, GaussianNaiveBayesService $gnbService): JsonResponse
    {
        $user = $request->user();

        if (!$user || !$user->hasRole('admin', 'hr')) {
            return response()->json([
                'message' => 'Akses ditolak. Endpoint ini hanya untuk role: admin, hr.',
            ], 403);
        }

        try {
            $model = $gnbService->loadModel();
        } catch (RuntimeException $e) {
            Log::error('Gagal memuat parameter model pada endpoint evaluasi', ['error' => $e->getMessage()]);

            return response()->json([
                'message' => 'Parameter model Gaussian Naive Bayes tidak tersedia atau tidak valid.',
            ], 500);
        }

        $totalSummaries = AttendanceSummary::count();
        $labeledSummariesCount = AttendanceSummary::whereNotNull('kelas_aktual')->count();
        $unlabeledCount = AttendanceSummary::whereNull('kelas_aktual')->count();

        $distribution = AttendanceSummary::select('kelas_aktual', DB::raw('count(*) as total'))
            ->whereNotNull('kelas_aktual')
            ->groupBy('kelas_aktual')
            ->pluck('total', 'kelas_aktual')
            ->toArray();

        return response()->json([
            'status' => 'PROTOTIPE - EVALUASI HOLDOUT BELUM VALID',
            'message' => 'Model Gaussian Naive Bayes yang terintegrasi masih berstatus prototipe teknis. Evaluasi holdout belum dapat disimpulkan secara valid karena distribusi kelas sangat timpang dan label training masih bersifat sementara/usulan.',
            'model_info' => [
                'model_name' => $model['model_name'] ?? 'Gaussian Naive Bayes',
                'model_version' => $model['model_version'] ?? 'prototype-1.0',
                'trained_at_note' => $model['trained_at_note'] ?? null,
                'feature_order' => $model['feature_order'] ?? [],
                'classes' => $model['classes'] ?? [],
                'training_class_count' => $model['class_count'] ?? [],
                'decision_rule' => $model['decision_rule'] ?? null,
                'warning' => $model['warning'] ?? null,
                'catatan_metodologis' => [
                    'Model dilatih menggunakan 125 baris berlabel kerja (Disiplin: 121, Cukup Disiplin: 3, Tidak Disiplin: 1).',
                    'Evaluasi holdout tidak dilakukan karena kelas minoritas tidak mencukupi (Tidak Disiplin = 1 sampel, Cukup Disiplin = 3 sampel).',
                    'Hasil klasifikasi merupakan informasi pendukung evaluasi, bukan keputusan final perusahaan.',
                ],
            ],
            'audit_data' => [
                'total_summaries' => $totalSummaries,
                'labeled_summaries' => $labeledSummariesCount,
                'unlabeled_summaries' => $unlabeledCount,
                'class_distribution' => $distribution,
            ],
            'evaluation' => null,
        ], 200);
    }
}
