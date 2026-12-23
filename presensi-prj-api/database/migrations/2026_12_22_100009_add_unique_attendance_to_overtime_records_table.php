<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasTable('overtime_records')) {
            return;
        }

        Schema::table('overtime_records', function (Blueprint $table) {
            if (!Schema::hasIndex('overtime_records', 'uq_overtime_attendance')) {
                $table->unique('id_attendance', 'uq_overtime_attendance');
            }
        });
    }

    public function down(): void
    {
        if (!Schema::hasTable('overtime_records')) {
            return;
        }

        Schema::table('overtime_records', function (Blueprint $table) {
            if (Schema::hasIndex('overtime_records', 'uq_overtime_attendance')) {
                $table->dropUnique('uq_overtime_attendance');
            }
        });
    }
};
