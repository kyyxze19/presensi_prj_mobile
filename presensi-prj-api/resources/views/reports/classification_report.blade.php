<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="UTF-8">
    <title>Laporan Klasifikasi Kedisiplinan {{ $report['periode'] }}</title>
    <style>
        body { font-family: Helvetica, Arial, sans-serif; font-size: 10px; color: #1f2937; }
        h1 { font-size: 16px; margin-bottom: 2px; }
        .subtitle { font-size: 11px; color: #4b5563; margin-bottom: 10px; }
        .disclaimer { margin-bottom: 12px; padding: 8px; background: #fef3c7; border: 1px solid #f59e0b; color: #92400e; }
        .summary { margin-bottom: 12px; padding: 8px; background: #f3f4f6; border: 1px solid #d1d5db; }
        table { width: 100%; border-collapse: collapse; margin-top: 8px; }
        th, td { border: 1px solid #d1d5db; padding: 5px; text-align: left; }
        th { background: #1f2937; color: #ffffff; font-size: 9px; }
        .num { text-align: right; }
    </style>
</head>
<body>
    <h1>Laporan Klasifikasi Kedisiplinan Karyawan (Gaussian Naïve Bayes) — PT Prima Rama Jaya</h1>
    <div class="subtitle">Periode: {{ $report['periode'] }} ({{ $report['tanggal_mulai'] }} s.d. {{ $report['tanggal_selesai'] }})</div>

    <div class="disclaimer">
        <strong>Catatan Penting:</strong> {{ $report['disclaimer'] }}
    </div>

    <div class="summary">
        Total Diklasifikasi: <strong>{{ $report['summary']['total_karyawan_diklasifikasi'] }}</strong> |
        Disiplin: <strong>{{ $report['summary']['distribusi_kelas']['Disiplin'] }}</strong> |
        Cukup Disiplin: <strong>{{ $report['summary']['distribusi_kelas']['Cukup Disiplin'] }}</strong> |
        Tidak Disiplin: <strong>{{ $report['summary']['distribusi_kelas']['Tidak Disiplin'] }}</strong>
    </div>

    <table>
        <thead>
            <tr>
                <th>Kode</th>
                <th>Nama Karyawan</th>
                <th>Departemen</th>
                <th class="num">Hadir</th>
                <th class="num">Izin</th>
                <th class="num">Sakit</th>
                <th class="num">Hari Kerja</th>
                <th class="num">Persentase (%)</th>
                <th>Kelas Prediksi</th>
                <th>Versi Model</th>
                <th>Waktu Klasifikasi</th>
            </tr>
        </thead>
        <tbody>
            @forelse($report['rows'] as $row)
                @php
                    $sum = $row->attendanceSummary;
                    $emp = $sum?->employee;
                @endphp
                <tr>
                    <td>{{ $emp?->employee_code ?? '-' }}</td>
                    <td>{{ $emp?->nama_karyawan ?? '-' }}</td>
                    <td>{{ $emp?->department?->nama_departemen ?? $emp?->unit_kerja ?? '-' }}</td>
                    <td class="num">{{ $sum?->jumlah_kehadiran ?? '-' }}</td>
                    <td class="num">{{ $sum?->jumlah_izin ?? '-' }}</td>
                    <td class="num">{{ $sum?->jumlah_sakit ?? '-' }}</td>
                    <td class="num">{{ $sum?->hari_kerja_terverifikasi ?? '-' }}</td>
                    <td class="num">{{ $sum?->persentase_kehadiran !== null ? number_format($sum->persentase_kehadiran, 2) : '-' }}</td>
                    <td><strong>{{ $row->kelas_prediksi }}</strong></td>
                    <td>{{ $row->model_version ?? '-' }}</td>
                    <td>{{ $row->tanggal_klasifikasi?->format('Y-m-d H:i') ?? '-' }}</td>
                </tr>
            @empty
                <tr>
                    <td colspan="11" style="text-align:center;">Tidak ada data hasil klasifikasi untuk periode ini.</td>
                </tr>
            @endforelse
        </tbody>
    </table>
</body>
</html>
