<?php

namespace App\Services;

use Barryvdh\DomPDF\Facade\Pdf;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpFoundation\StreamedResponse;

class ReportExportService
{
    public function exportAttendanceCsv(array $report): StreamedResponse
    {
        $filename = 'laporan_presensi_' . $report['periode'] . '.csv';

        return response()->streamDownload(function () use ($report) {
            $handle = fopen('php://output', 'w');
            // UTF-8 BOM agar karakter dan kolom terbaca rapi di Microsoft Excel
            fwrite($handle, "\xEF\xBB\xBF");

            fputcsv($handle, [
                'Kode Karyawan',
                'Nama Karyawan',
                'Departemen / Unit Kerja',
                'Jabatan',
                'Periode',
                'Jumlah Kehadiran',
                'Jumlah Keterlambatan',
                'Jumlah Izin',
                'Jumlah Sakit',
                'Jumlah Alpha',
                'Hari Kerja Terverifikasi',
                'Persentase Kehadiran (%)',
                'Durasi Jam Kerja',
            ]);

            foreach ($report['rows'] as $row) {
                $emp = $row->employee;
                fputcsv($handle, [
                    $emp?->employee_code ?? '-',
                    $emp?->nama_karyawan ?? '-',
                    $emp?->department?->nama_departemen ?? $emp?->unit_kerja ?? '-',
                    $emp?->position?->nama_jabatan ?? '-',
                    $report['periode'],
                    $row->jumlah_kehadiran ?? '',
                    $row->jumlah_keterlambatan,
                    $row->jumlah_izin ?? '',
                    $row->jumlah_sakit ?? '',
                    $row->jumlah_alpha,
                    $row->hari_kerja_terverifikasi ?? '',
                    $row->persentase_kehadiran ?? '',
                    $row->durasi_jam_kerja,
                ]);
            }

            fclose($handle);
        }, $filename, [
            'Content-Type' => 'text/csv; charset=UTF-8',
        ]);
    }

    public function exportAttendancePdf(array $report): Response
    {
        $filename = 'laporan_presensi_' . $report['periode'] . '.pdf';
        $pdf = Pdf::loadView('reports.attendance_report', ['report' => $report])
            ->setPaper('a4', 'landscape');

        return $pdf->download($filename);
    }

    public function exportClassificationCsv(array $report): StreamedResponse
    {
        $filename = 'laporan_klasifikasi_' . $report['periode'] . '.csv';

        return response()->streamDownload(function () use ($report) {
            $handle = fopen('php://output', 'w');
            fwrite($handle, "\xEF\xBB\xBF");

            fputcsv($handle, [
                'Kode Karyawan',
                'Nama Karyawan',
                'Departemen / Unit Kerja',
                'Periode',
                'Jumlah Kehadiran',
                'Jumlah Izin',
                'Jumlah Sakit',
                'Hari Kerja Terverifikasi',
                'Persentase Kehadiran (%)',
                'Kelas Prediksi',
                'Model Version',
                'Tanggal Klasifikasi',
            ]);

            foreach ($report['rows'] as $row) {
                $sum = $row->attendanceSummary;
                $emp = $sum?->employee;
                fputcsv($handle, [
                    $emp?->employee_code ?? '-',
                    $emp?->nama_karyawan ?? '-',
                    $emp?->department?->nama_departemen ?? $emp?->unit_kerja ?? '-',
                    $report['periode'],
                    $sum?->jumlah_kehadiran ?? '',
                    $sum?->jumlah_izin ?? '',
                    $sum?->jumlah_sakit ?? '',
                    $sum?->hari_kerja_terverifikasi ?? '',
                    $sum?->persentase_kehadiran ?? '',
                    $row->kelas_prediksi,
                    $row->model_version ?? '-',
                    $row->tanggal_klasifikasi?->format('Y-m-d H:i:s') ?? '-',
                ]);
            }

            fclose($handle);
        }, $filename, [
            'Content-Type' => 'text/csv; charset=UTF-8',
        ]);
    }

    public function exportClassificationPdf(array $report): Response
    {
        $filename = 'laporan_klasifikasi_' . $report['periode'] . '.pdf';
        $pdf = Pdf::loadView('reports.classification_report', ['report' => $report])
            ->setPaper('a4', 'landscape');

        return $pdf->download($filename);
    }
}
