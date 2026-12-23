<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasTable('employees')) {
            return;
        }

        Schema::table('employees', function (Blueprint $table) {
            if (!Schema::hasColumn('employees', 'id_department')) {
                $table->unsignedBigInteger('id_department')->nullable()->after('unit_kerja');
                $table->foreign('id_department', 'fk_employees_department')
                    ->references('id_department')
                    ->on('departments')
                    ->cascadeOnUpdate()
                    ->nullOnDelete();
            }

            if (!Schema::hasColumn('employees', 'id_position')) {
                $table->unsignedBigInteger('id_position')->nullable()->after('id_department');
                $table->foreign('id_position', 'fk_employees_position')
                    ->references('id_position')
                    ->on('positions')
                    ->cascadeOnUpdate()
                    ->nullOnDelete();
            }
        });
    }

    public function down(): void
    {
        if (!Schema::hasTable('employees')) {
            return;
        }

        Schema::table('employees', function (Blueprint $table) {
            if (Schema::hasColumn('employees', 'id_position')) {
                $table->dropForeign('fk_employees_position');
                $table->dropColumn('id_position');
            }

            if (Schema::hasColumn('employees', 'id_department')) {
                $table->dropForeign('fk_employees_department');
                $table->dropColumn('id_department');
            }
        });
    }
};
