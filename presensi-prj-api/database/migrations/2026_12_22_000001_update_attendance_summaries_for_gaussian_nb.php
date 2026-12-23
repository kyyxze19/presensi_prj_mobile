<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasTable('attendance_summaries')) {
            return;
        }

        Schema::table('attendance_summaries', function (Blueprint $table) {
            if (!Schema::hasColumn('attendance_summaries', 'hari_kerja_terverifikasi')) {
                $table->unsignedInteger('hari_kerja_terverifikasi')
                    ->nullable()
                    ->after('jumlah_alpha');
            }

            if (!Schema::hasColumn('attendance_summaries', 'persentase_kehadiran')) {
                $table->decimal('persentase_kehadiran', 6, 2)
                    ->nullable()
                    ->after('hari_kerja_terverifikasi');
            }

            // Jadikan fitur input model nullable agar fitur kosong tidak dipaksa menjadi 0 tanpa dasar
            $table->unsignedInteger('jumlah_kehadiran')->nullable()->default(null)->change();
            $table->unsignedInteger('jumlah_izin')->nullable()->default(null)->change();
            $table->unsignedInteger('jumlah_sakit')->nullable()->default(null)->change();
        });
    }

    public function down(): void
    {
        if (!Schema::hasTable('attendance_summaries')) {
            return;
        }

        Schema::table('attendance_summaries', function (Blueprint $table) {
            if (Schema::hasColumn('attendance_summaries', 'persentase_kehadiran')) {
                $table->dropColumn('persentase_kehadiran');
            }

            if (Schema::hasColumn('attendance_summaries', 'hari_kerja_terverifikasi')) {
                $table->dropColumn('hari_kerja_terverifikasi');
            }
        });
    }
};
