<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasTable('classification_results')) {
            return;
        }

        Schema::table('classification_results', function (Blueprint $table) {
            if (!Schema::hasColumn('classification_results', 'skor_log_posterior')) {
                $table->json('skor_log_posterior')
                    ->nullable()
                    ->after('probabilitas_tertinggi');
            }

            if (!Schema::hasColumn('classification_results', 'model_version')) {
                $table->string('model_version', 50)
                    ->nullable()
                    ->after('metode');
            }

            if (!Schema::hasIndex('classification_results', 'uq_classification_summary')) {
                $table->unique('id_summary', 'uq_classification_summary');
            }
        });
    }

    public function down(): void
    {
        if (!Schema::hasTable('classification_results')) {
            return;
        }

        Schema::table('classification_results', function (Blueprint $table) {
            if (Schema::hasIndex('classification_results', 'uq_classification_summary')) {
                $table->dropUnique('uq_classification_summary');
            }

            if (Schema::hasColumn('classification_results', 'model_version')) {
                $table->dropColumn('model_version');
            }

            if (Schema::hasColumn('classification_results', 'skor_log_posterior')) {
                $table->dropColumn('skor_log_posterior');
            }
        });
    }
};
