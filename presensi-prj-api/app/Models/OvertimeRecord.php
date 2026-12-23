<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class OvertimeRecord extends Model
{
    protected $table = 'overtime_records';

    protected $primaryKey = 'id_overtime';

    protected $fillable = [
        'id_attendance',
        'waktu_mulai_potensi',
        'waktu_selesai_potensi',
        'durasi_potensi_menit',
        'durasi_disetujui_menit',
        'status_overtime',
        'id_approver',
        'catatan_admin',
    ];

    protected $casts = [
        'waktu_mulai_potensi' => 'datetime',
        'waktu_selesai_potensi' => 'datetime',
        'durasi_potensi_menit' => 'integer',
        'durasi_disetujui_menit' => 'integer',
    ];

    public function attendance()
    {
        return $this->belongsTo(
            Attendance::class,
            'id_attendance',
            'id_attendance'
        );
    }

    public function approver()
    {
        return $this->belongsTo(
            User::class,
            'id_approver',
            'id_user'
        );
    }
}
