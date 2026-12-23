<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="UTF-8">
    <title>Laporan Presensi Bulanan {{ $report['periode'] }}</title>
    <style>
        body { font-family: Helvetica, Arial, sans-serif; font-size: 10px; color: #1f2937; }
        h1 { font-size: 16px; margin-bottom: 2px; }
        .subtitle { font-size: 11px; color: #4b5563; margin-bottom: 12px; }
        .summary { margin-bottom: 12px; padding: 8px; background: #f3f4f6; border: 1px solid #d1d5db; }
        table { width: 100%; border-collapse: collapse; margin-top: 8px; }
        th, td { border: 1px solid #d1d5db; padding: 5px; text-align: left; }
        th { background: #1f2937; color: #ffffff; font-size: 9px; }
        .num { text-align: right; }
    </style>
</head>
<body>
    <h1>Laporan Rekapitulasi Presensi Karyawan — PT Prima Rama Jaya</h1>
    <div class="subtitle">Periode: {{ $report['periode'] }} ({{ $report['tanggal_mulai'] }} s.d. {{ $report['tanggal_selesai'] }})</div>

    <div class="summary">
        Total Karyawan: <strong>{{ $report['summary']['total_karyawan'] }}</strong> |
        Hadir: <strong>{{ $report['summary']['total_hadir'] }}</strong> |
        Terlambat: <strong>{{ $report['summary']['total_terlambat'] }}</strong> |
        Izin: <strong>{{ $report['summary']['total_izin'] }}</strong> |
        Sakit: <strong>{{ $report['summary']['total_sakit'] }}</strong> |
        Alpha: <strong>{{ $report['summary']['total_alpha'] }}</strong> |
        Total Jam Kerja: <strong>{{ $report['summary']['total_durasi_jam_kerja'] }} jam</strong>
    </div>

    <table>
        <thead>
            <tr>
                <th>Kode</th>
                <th>Nama Karyawan</th>
                <th>Departemen</th>
                <th>Jabatan</th>
                <th class="num">Hadir</th>
                <th class="num">Terlambat</th>
                <th class="num">Izin</th>
                <th class="num">Sakit</th>
                <th class="num">Alpha</th>
                <th class="num">Hari Kerja</th>
                <th class="num">Persentase (%)</th>
                <th class="num">Jam Kerja</th>
            </tr>
        </thead>
        <tbody>
            @forelse($report['rows'] as $row)
                <tr>
                    <td>{{ $row->employee?->employee_code ?? '-' }}</td>
                    <td>{{ $row->employee?->nama_karyawan ?? '-' }}</td>
                    <td>{{ $row->employee?->department?->nama_departemen ?? $row->employee?->unit_kerja ?? '-' }}</td>
                    <td>{{ $row->employee?->position?->nama_jabatan ?? '-' }}</td>
                    <td class="num">{{ $row->jumlah_kehadiran ?? '-' }}</td>
                    <td class="num">{{ $row->jumlah_keterlambatan }}</td>
                    <td class="num">{{ $row->jumlah_izin ?? '-' }}</td>
                    <td class="num">{{ $row->jumlah_sakit ?? '-' }}</td>
                    <td class="num">{{ $row->jumlah_alpha }}</td>
                    <td class="num">{{ $row->hari_kerja_terverifikasi ?? '-' }}</td>
                    <td class="num">{{ $row->persentase_kehadiran !== null ? number_format($row->persentase_kehadiran, 2) : '-' }}</td>
                    <td class="num">{{ number_format((float) $row->durasi_jam_kerja, 2) }}</td>
                </tr>
            @empty
                <tr>
                    <td colspan="12" style="text-align:center;">Tidak ada data rekapitulasi presensi untuk periode ini.</td>
                </tr>
            @endforelse
        </tbody>
    </table>
</body>
</html>
