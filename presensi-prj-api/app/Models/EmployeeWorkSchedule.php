<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class EmployeeWorkSchedule extends Model
{
    protected $table = 'employee_work_schedules';

    protected $primaryKey = 'id';

    protected $fillable = [
        'id_employee',
        'id_schedule',
        'berlaku_mulai',
        'berlaku_sampai',
    ];

    protected $casts = [
        'berlaku_mulai' => 'date',
        'berlaku_sampai' => 'date',
    ];

    public function employee()
    {
        return $this->belongsTo(
            Employee::class,
            'id_employee',
            'id_employee'
        );
    }

    public function workSchedule()
    {
        return $this->belongsTo(
            WorkSchedule::class,
            'id_schedule',
            'id_schedule'
        );
    }
}
