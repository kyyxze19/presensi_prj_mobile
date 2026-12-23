<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('holidays')) {
            return;
        }

        Schema::create('holidays', function (Blueprint $table) {
            $table->id('id_holiday');
            $table->date('tanggal');
            $table->string('nama_libur', 150);
            $table->enum('jenis_libur', ['Nasional', 'Cuti Bersama', 'Perusahaan'])->default('Nasional');
            $table->enum('berlaku_untuk', ['reguler', 'semua', 'departemen'])->default('reguler');
            $table->unsignedBigInteger('id_department')->nullable();
            $table->enum('status_libur', ['Aktif', 'Tidak Aktif'])->default('Aktif');
            $table->text('keterangan')->nullable();
            $table->timestamps();

            $table->foreign('id_department', 'fk_holidays_department')
                ->references('id_department')
                ->on('departments')
                ->cascadeOnUpdate()
                ->nullOnDelete();

            $table->index(['tanggal', 'status_libur'], 'idx_holidays_tanggal_status');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('holidays');
    }
};
