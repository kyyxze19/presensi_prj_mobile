<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\ActivityLogService;
use App\Services\ReportExportService;
use App\Services\ReportService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;
use Symfony\Component\HttpFoundation\Response;

class ReportController extends Controller
{
    public function attendances(Request $request, ReportService $reportService): JsonResponse
    {
        $validated = $request->validate([
            'bulan' => ['required', 'integer', 'between:1,12'],
            'tahun' => ['required', 'integer', 'min:2000', 'max:2100'],
            'id_department' => ['nullable', 'integer'],
            'id_employee' => ['nullable', 'integer'],
        ]);

        $report = $reportService->getAttendanceReport(
            (int) $validated['bulan'],
            (int) $validated['tahun'],
            isset($validated['id_department']) ? (int) $validated['id_department'] : null,
            isset($validated['id_employee']) ? (int) $validated['id_employee'] : null
        );

        return response()->json([
            'message' => 'Laporan presensi bulanan berhasil diambil.',
            'periode' => $report['periode'],
            'tanggal_mulai' => $report['tanggal_mulai'],
            'tanggal_selesai' => $report['tanggal_selesai'],
            'summary' => $report['summary'],
            'data' => $report['rows'],
        ]);
    }

    public function exportAttendances(
        Request $request,
        ReportService $reportService,
        ReportExportService $exportService,
        ActivityLogService $activityLog
    ): Response {
        $validated = $request->validate([
            'format' => ['required', Rule::in(['csv', 'pdf'])],
            'bulan' => ['required', 'integer', 'between:1,12'],
            'tahun' => ['required', 'integer', 'min:2000', 'max:2100'],
            'id_department' => ['nullable', 'integer'],
            'id_employee' => ['nullable', 'integer'],
        ]);

        $report = $reportService->getAttendanceReport(
            (int) $validated['bulan'],
            (int) $validated['tahun'],
            isset($validated['id_department']) ? (int) $validated['id_department'] : null,
            isset($validated['id_employee']) ? (int) $validated['id_employee'] : null
        );

        $format = $validated['format'];

        $activityLog->record(
            $request->user(),
            'report.attendances_exported_' . $format,
            'reports',
            "HR mengekspor laporan presensi periode {$report['periode']} dalam format " . strtoupper($format) . '.',
            null,
            null,
            ['periode' => $report['periode'], 'format' => $format, 'total_rows' => $report['summary']['total_karyawan']],
            $request
        );

        return $format === 'pdf'
            ? $exportService->exportAttendancePdf($report)
            : $exportService->exportAttendanceCsv($report);
    }

    public function classifications(Request $request, ReportService $reportService): JsonResponse
    {
        $validated = $request->validate([
            'bulan' => ['required', 'integer', 'between:1,12'],
            'tahun' => ['required', 'integer', 'min:2000', 'max:2100'],
            'id_department' => ['nullable', 'integer'],
            'id_employee' => ['nullable', 'integer'],
            'kelas_prediksi' => ['nullable', Rule::in(['Disiplin', 'Cukup Disiplin', 'Tidak Disiplin'])],
        ]);

        $report = $reportService->getClassificationReport(
            (int) $validated['bulan'],
            (int) $validated['tahun'],
            isset($validated['id_department']) ? (int) $validated['id_department'] : null,
            isset($validated['id_employee']) ? (int) $validated['id_employee'] : null,
            $validated['kelas_prediksi'] ?? null
        );

        return response()->json([
            'message' => 'Laporan klasifikasi kedisiplinan berhasil diambil.',
            'periode' => $report['periode'],
            'tanggal_mulai' => $report['tanggal_mulai'],
            'tanggal_selesai' => $report['tanggal_selesai'],
            'summary' => $report['summary'],
            'disclaimer' => $report['disclaimer'],
            'data' => $report['rows'],
        ]);
    }

    public function exportClassifications(
        Request $request,
        ReportService $reportService,
        ReportExportService $exportService,
        ActivityLogService $activityLog
    ): Response {
        $validated = $request->validate([
            'format' => ['required', Rule::in(['csv', 'pdf'])],
            'bulan' => ['required', 'integer', 'between:1,12'],
            'tahun' => ['required', 'integer', 'min:2000', 'max:2100'],
            'id_department' => ['nullable', 'integer'],
            'id_employee' => ['nullable', 'integer'],
            'kelas_prediksi' => ['nullable', Rule::in(['Disiplin', 'Cukup Disiplin', 'Tidak Disiplin'])],
        ]);

        $report = $reportService->getClassificationReport(
            (int) $validated['bulan'],
            (int) $validated['tahun'],
            isset($validated['id_department']) ? (int) $validated['id_department'] : null,
            isset($validated['id_employee']) ? (int) $validated['id_employee'] : null,
            $validated['kelas_prediksi'] ?? null
        );

        $format = $validated['format'];

        $activityLog->record(
            $request->user(),
            'report.classifications_exported_' . $format,
            'reports',
            "HR mengekspor laporan klasifikasi periode {$report['periode']} dalam format " . strtoupper($format) . '.',
            null,
            null,
            ['periode' => $report['periode'], 'format' => $format, 'total_rows' => $report['summary']['total_karyawan_diklasifikasi']],
            $request
        );

        return $format === 'pdf'
            ? $exportService->exportClassificationPdf($report)
            : $exportService->exportClassificationCsv($report);
    }
}
