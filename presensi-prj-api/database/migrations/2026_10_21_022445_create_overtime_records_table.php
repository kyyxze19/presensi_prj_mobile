
<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('overtime_records', function (Blueprint $table) {
            $table->id('id_overtime');

            $table->unsignedBigInteger('id_attendance');
            $table->dateTime('waktu_mulai_potensi')->nullable();
            $table->dateTime('waktu_selesai_potensi')->nullable();

            $table->unsignedInteger('durasi_potensi_menit')->default(0);
            $table->unsignedInteger('durasi_disetujui_menit')->default(0);

            $table->enum('status_overtime', [
                'Menunggu',
                'Disetujui',
                'Ditolak'
            ])->default('Menunggu');

            $table->unsignedBigInteger('id_approver')->nullable();
            $table->text('catatan_admin')->nullable();

            $table->timestamps();

            $table->foreign('id_attendance')
                ->references('id_attendance')
                ->on('attendances')
                ->cascadeOnUpdate()
                ->cascadeOnDelete();

            $table->foreign('id_approver')
                ->references('id_user')
                ->on('users')
                ->cascadeOnUpdate()
                ->nullOnDelete();

            $table->index(['status_overtime']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('overtime_records');
    }
};
