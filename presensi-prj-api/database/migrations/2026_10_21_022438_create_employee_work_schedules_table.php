
<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('employee_work_schedules', function (Blueprint $table) {
            $table->id();

            $table->unsignedBigInteger('id_employee');
            $table->unsignedBigInteger('id_schedule');

            $table->date('berlaku_mulai');
            $table->date('berlaku_sampai')->nullable();

            $table->timestamps();

            $table->foreign('id_employee')
                ->references('id_employee')
                ->on('employees')
                ->cascadeOnUpdate()
                ->cascadeOnDelete();

            $table->foreign('id_schedule')
                ->references('id_schedule')
                ->on('work_schedules')
                ->cascadeOnUpdate()
                ->restrictOnDelete();

            $table->index(['id_employee', 'berlaku_mulai']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('employee_work_schedules');
    }
};
