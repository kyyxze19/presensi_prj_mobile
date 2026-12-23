<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('leave_requests')) {
            return;
        }

        Schema::create('leave_requests', function (Blueprint $table) {
            $table->id('id_leave_request');
            $table->unsignedBigInteger('id_employee');
            $table->enum('jenis_pengajuan', ['Izin', 'Sakit']);
            $table->date('tanggal_mulai');
            $table->date('tanggal_selesai');
            $table->unsignedInteger('jumlah_hari')->default(1);
            $table->text('alasan');
            $table->string('lampiran_path', 255)->nullable();
            $table->enum('status_pengajuan', ['Menunggu', 'Disetujui', 'Ditolak'])->default('Menunggu');
            $table->unsignedBigInteger('id_verifier')->nullable();
            $table->dateTime('verified_at')->nullable();
            $table->text('catatan_hr')->nullable();
            $table->timestamps();

            $table->foreign('id_employee', 'fk_leave_requests_employee')
                ->references('id_employee')
                ->on('employees')
                ->cascadeOnUpdate()
                ->restrictOnDelete();

            $table->foreign('id_verifier', 'fk_leave_requests_verifier')
                ->references('id_user')
                ->on('users')
                ->cascadeOnUpdate()
                ->nullOnDelete();

            $table->index(['id_employee', 'status_pengajuan'], 'idx_leave_emp_status');
            $table->index(['tanggal_mulai', 'tanggal_selesai'], 'idx_leave_dates');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('leave_requests');
    }
};
