<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('positions')) {
            return;
        }

        Schema::create('positions', function (Blueprint $table) {
            $table->id('id_position');
            $table->string('kode_jabatan', 30)->unique();
            $table->string('nama_jabatan', 100)->unique();
            $table->string('level_jabatan', 50)->nullable();
            $table->text('deskripsi')->nullable();
            $table->enum('status_jabatan', ['Aktif', 'Tidak Aktif'])->default('Aktif');
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('positions');
    }
};
