<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasOne;

class Attendance extends Model
{
    use HasFactory;

    protected $table = 'attendances';

    protected $primaryKey = 'id_attendance';

    protected $fillable = [
        'id_employee',
        'id_location',
        'tanggal_presensi',
        'waktu_masuk',
        'latitude_masuk',
        'longitude_masuk',
        'jarak_masuk_meter',
        'waktu_pulang',
        'latitude_pulang',
        'longitude_pulang',
        'status_kehadiran',
        'durasi_jam_kerja',
        'keterangan',
    ];

    protected function casts(): array
    {
        return [
            'tanggal_presensi' => 'date:Y-m-d',
            'waktu_masuk' => 'datetime',
            'waktu_pulang' => 'datetime',
            'latitude_masuk' => 'float',
            'longitude_masuk' => 'float',
            'jarak_masuk_meter' => 'float',
            'latitude_pulang' => 'float',
            'longitude_pulang' => 'float',
            'durasi_jam_kerja' => 'float',
        ];
    }

    public function employee(): BelongsTo
    {
        return $this->belongsTo(Employee::class, 'id_employee', 'id_employee');
    }

    public function location(): BelongsTo
    {
        return $this->belongsTo(WorkLocation::class, 'id_location', 'id_location');
    }

    public function overtimeRecord(): HasOne
    {
        return $this->hasOne(OvertimeRecord::class, 'id_attendance', 'id_attendance');
    }
}
