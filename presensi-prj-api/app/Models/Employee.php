<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class Employee extends Model
{
    use HasFactory;

    protected $table = 'employees';

    protected $primaryKey = 'id_employee';

    protected $fillable = [
        'employee_code',
        'nama_karyawan',
        'jenis_kelamin',
        'alamat',
        'no_telepon',
        'unit_kerja',
        'id_department',
        'id_position',
        'tanggal_masuk',
        'status_karyawan',
    ];

    protected function casts(): array
    {
        return [
            'tanggal_masuk' => 'date:Y-m-d',
            'id_department' => 'integer',
            'id_position' => 'integer',
        ];
    }

    public function department()
    {
        return $this->belongsTo(Department::class, 'id_department', 'id_department');
    }

    public function position()
    {
        return $this->belongsTo(Position::class, 'id_position', 'id_position');
    }

    public function dayOffs()
    {
        return $this->hasMany(EmployeeDayOff::class, 'id_employee', 'id_employee');
    }

    public function leaveRequests()
    {
        return $this->hasMany(LeaveRequest::class, 'id_employee', 'id_employee');
    }

    public function user()
    {
        return $this->hasOne(User::class, 'id_employee', 'id_employee');
    }

    public function attendances()
    {
        return $this->hasMany(Attendance::class, 'id_employee', 'id_employee');
    }

    public function employeeWorkSchedules()
    {
        return $this->hasMany(EmployeeWorkSchedule::class, 'id_employee', 'id_employee');
    }

    public function workSchedules()
    {
        return $this->belongsToMany(
            WorkSchedule::class,
            'employee_work_schedules',
            'id_employee',
            'id_schedule'
        )->withPivot(['berlaku_mulai', 'berlaku_sampai'])->withTimestamps();
    }

    /**
     * Mendapatkan jadwal kerja aktif pada tanggal tertentu (default: hari ini WIB).
     */
    public function getActiveSchedule(?string $date = null): ?WorkSchedule
    {
        $date = $date ?? \Carbon\Carbon::now('Asia/Jakarta')->toDateString();

        $assignment = $this->employeeWorkSchedules()
            ->where('berlaku_mulai', '<=', $date)
            ->where(function ($query) use ($date) {
                $query->whereNull('berlaku_sampai')
                      ->orWhere('berlaku_sampai', '>=', $date);
            })
            ->first();

        return $assignment?->workSchedule;
    }

    public function overtimeRecords()
    {
        return $this->hasManyThrough(
            OvertimeRecord::class,
            Attendance::class,
            'id_employee',
            'id_attendance',
            'id_employee',
            'id_attendance'
        );
    }

    public function attendanceSummaries()
    {
        return $this->hasMany(AttendanceSummary::class, 'id_employee', 'id_employee');
    }
}
