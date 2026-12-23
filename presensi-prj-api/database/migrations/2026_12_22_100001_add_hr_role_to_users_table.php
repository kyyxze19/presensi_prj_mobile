<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasTable('users')) {
            return;
        }

        if (DB::getDriverName() === 'mysql') {
            DB::statement("ALTER TABLE `users` MODIFY COLUMN `role` ENUM('admin','hr','karyawan') COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'karyawan'");
        }
    }

    public function down(): void
    {
        // Tidak menghapus nilai 'hr' pada rollback otomatis agar data akun HR tidak rusak.
    }
};
