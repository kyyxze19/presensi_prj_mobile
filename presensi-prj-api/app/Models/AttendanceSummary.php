<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasOne;

class AttendanceSummary extends Model
{
    use HasFactory;

    protected $table = 'attendance_summaries';

    protected $primaryKey = 'id_summary';

    protected $fillable = [
        'id_employee',
        'tanggal_mulai',
        'tanggal_selesai',
        'jumlah_kehadiran',
        'jumlah_keterlambatan',
        'jumlah_izin',
        'jumlah_sakit',
        'durasi_jam_kerja',
        'jumlah_alpha',
        'hari_kerja_terverifikasi',
        'persentase_kehadiran',
        'kelas_aktual',
    ];

    protected function casts(): array
    {
        return [
            'tanggal_mulai' => 'date:Y-m-d',
            'tanggal_selesai' => 'date:Y-m-d',
            'jumlah_kehadiran' => 'integer',
            'jumlah_keterlambatan' => 'integer',
            'jumlah_izin' => 'integer',
            'jumlah_sakit' => 'integer',
            'durasi_jam_kerja' => 'float',
            'jumlah_alpha' => 'integer',
            'hari_kerja_terverifikasi' => 'integer',
            'persentase_kehadiran' => 'float',
        ];
    }

    public function employee(): BelongsTo
    {
        return $this->belongsTo(Employee::class, 'id_employee', 'id_employee');
    }

    public function classificationResult(): HasOne
    {
        return $this->hasOne(ClassificationResult::class, 'id_summary', 'id_summary');
    }
}
