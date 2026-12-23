<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasTable('work_schedules')) {
            return;
        }

        Schema::table('work_schedules', function (Blueprint $table) {
            if (!Schema::hasColumn('work_schedules', 'tipe_jadwal')) {
                $table->enum('tipe_jadwal', ['reguler', 'shift'])
                    ->default('reguler')
                    ->after('nama_jadwal');
            }
        });
    }

    public function down(): void
    {
        if (!Schema::hasTable('work_schedules')) {
            return;
        }

        Schema::table('work_schedules', function (Blueprint $table) {
            if (Schema::hasColumn('work_schedules', 'tipe_jadwal')) {
                $table->dropColumn('tipe_jadwal');
            }
        });
    }
};
