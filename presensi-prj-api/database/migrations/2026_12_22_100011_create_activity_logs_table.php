<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('activity_logs')) {
            return;
        }

        Schema::create('activity_logs', function (Blueprint $table) {
            $table->id('id_log');
            $table->unsignedBigInteger('id_user')->nullable();
            $table->string('role', 20)->nullable();
            $table->string('aksi', 100);
            $table->string('modul', 50);
            $table->string('target_type', 100)->nullable();
            $table->unsignedBigInteger('target_id')->nullable();
            $table->text('deskripsi');
            $table->json('metadata')->nullable();
            $table->string('ip_address', 45)->nullable();
            $table->string('user_agent', 255)->nullable();
            $table->timestamp('created_at')->useCurrent();

            $table->foreign('id_user', 'fk_activity_logs_user')
                ->references('id_user')
                ->on('users')
                ->cascadeOnUpdate()
                ->nullOnDelete();

            $table->index(['modul', 'created_at'], 'idx_activity_modul_created');
            $table->index(['id_user', 'created_at'], 'idx_activity_user_created');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('activity_logs');
    }
};
