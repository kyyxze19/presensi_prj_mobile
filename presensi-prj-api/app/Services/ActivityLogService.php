<?php

namespace App\Services;

use App\Models\ActivityLog;
use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Schema;

class ActivityLogService
{
    public function record(
        ?User $user,
        string $aksi,
        string $modul,
        string $deskripsi,
        ?string $targetType = null,
        ?int $targetId = null,
        ?array $metadata = null,
        ?Request $request = null
    ): void {
        try {
            if (!Schema::hasTable('activity_logs')) {
                return;
            }

            $req = $request ?? (app()->bound('request') ? app('request') : null);

            ActivityLog::create([
                'id_user' => $user?->id_user,
                'role' => $user?->role,
                'aksi' => $aksi,
                'modul' => $modul,
                'target_type' => $targetType,
                'target_id' => $targetId,
                'deskripsi' => $deskripsi,
                'metadata' => $metadata,
                'ip_address' => $req instanceof Request ? $req->ip() : null,
                'user_agent' => $req instanceof Request ? substr((string) $req->userAgent(), 0, 255) : null,
                'created_at' => now(),
            ]);
        } catch (\Throwable $e) {
            Log::warning('Gagal mencatat activity log', [
                'aksi' => $aksi,
                'modul' => $modul,
                'error' => $e->getMessage(),
            ]);
        }
    }
}
