<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('employee_day_offs')) {
            return;
        }

        Schema::create('employee_day_offs', function (Blueprint $table) {
            $table->id('id_day_off');
            $table->unsignedBigInteger('id_employee');
            $table->date('tanggal');
            $table->enum('tipe_override', ['OFF', 'KERJA'])->default('OFF');
            $table->string('alasan', 255)->nullable();
            $table->unsignedBigInteger('created_by')->nullable();
            $table->timestamps();

            $table->foreign('id_employee', 'fk_day_offs_employee')
                ->references('id_employee')
                ->on('employees')
                ->cascadeOnUpdate()
                ->cascadeOnDelete();

            $table->foreign('created_by', 'fk_day_offs_creator')
                ->references('id_user')
                ->on('users')
                ->cascadeOnUpdate()
                ->nullOnDelete();

            $table->unique(['id_employee', 'tanggal'], 'uq_employee_day_off');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('employee_day_offs');
    }
};
