<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasTable('attendances')) {
            return;
        }

        if (DB::getDriverName() === 'mysql') {
            DB::statement('ALTER TABLE `attendances` MODIFY COLUMN `id_location` BIGINT UNSIGNED NULL');
        }
    }

    public function down(): void
    {
        // Tidak memaksa NOT NULL pada rollback agar record Izin/Sakit tanpa GPS tidak gagal.
    }
};
