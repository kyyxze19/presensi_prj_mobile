<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class WorkSchedule extends Model
{
    protected $table = 'work_schedules';

    protected $primaryKey = 'id_schedule';

    protected $fillable = [
        'nama_jadwal',
        'tipe_jadwal',
        'jam_masuk',
        'jam_pulang',
        'toleransi_menit',
        'hari_kerja',
        'status_jadwal',
    ];

    protected $casts = [
        'hari_kerja' => 'array',
        'toleransi_menit' => 'integer',
    ];

    public function employeeWorkSchedules()
    {
        return $this->hasMany(
            EmployeeWorkSchedule::class,
            'id_schedule',
            'id_schedule'
        );
    }

    public function employees()
    {
        return $this->belongsToMany(
            Employee::class,
            'employee_work_schedules',
            'id_schedule',
            'id_employee'
        )->withPivot(['berlaku_mulai', 'berlaku_sampai'])->withTimestamps();
    }
}
