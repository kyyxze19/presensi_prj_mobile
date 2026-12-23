<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Services\ActivityLogService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\ValidationException;

class AuthController extends Controller
{
    public function login(Request $request, ActivityLogService $activityLog): JsonResponse
    {
        $credentials = $request->validate([
            'username' => ['required', 'string'],
            'password' => ['required', 'string'],
        ]);

        $user = User::where('username', $credentials['username'])->first();

        if (!$user || !Hash::check($credentials['password'], $user->password)) {
            throw ValidationException::withMessages([
                'username' => ['Username atau password salah.'],
            ]);
        }

        if ($user->status_user !== 'Aktif') {
            return response()->json([
                'message' => 'Akun tidak aktif.',
            ], 403);
        }

        $token = $user->createToken('flutter-app')->plainTextToken;

        $activityLog->record(
            $user,
            'auth.login',
            'auth',
            "Pengguna {$user->username} ({$user->role}) berhasil login.",
            User::class,
            $user->id_user,
            null,
            $request
        );

        return response()->json([
            'message' => 'Login berhasil.',
            'token' => $token,
            'user' => [
                'id_user' => $user->id_user,
                'id_employee' => $user->id_employee,
                'username' => $user->username,
                'role' => $user->role,
            ],
        ]);
    }

    public function logout(Request $request, ActivityLogService $activityLog): JsonResponse
    {
        $user = $request->user();
        $token = $user?->currentAccessToken();

        if ($token && method_exists($token, 'delete')) {
            $token->delete();
        }

        $activityLog->record(
            $user,
            'auth.logout',
            'auth',
            "Pengguna {$user?->username} melakukan logout.",
            User::class,
            $user?->id_user,
            null,
            $request
        );

        return response()->json([
            'message' => 'Logout berhasil.',
        ]);
    }

    public function profile(Request $request): JsonResponse
    {
        $user = $request->user()->load(['employee.department', 'employee.position']);
        $activeSchedule = $user->employee?->getActiveSchedule();

        return response()->json([
            'message' => 'Profil pengguna berhasil diambil.',
            'data' => [
                'id_user' => $user->id_user,
                'id_employee' => $user->id_employee,
                'username' => $user->username,
                'role' => $user->role,
                'status_user' => $user->status_user,
                'employee' => $user->employee,
                'active_schedule' => $activeSchedule,
            ],
        ]);
    }

    public function updatePassword(Request $request, ActivityLogService $activityLog): JsonResponse
    {
        $user = $request->user();

        $validated = $request->validate([
            'current_password' => ['required', 'string'],
            'new_password' => ['required', 'string', 'min:6', 'confirmed'],
        ]);

        if (!Hash::check($validated['current_password'], $user->password)) {
            throw ValidationException::withMessages([
                'current_password' => ['Password saat ini tidak sesuai.'],
            ]);
        }

        $user->update(['password' => $validated['new_password']]);

        // Cabut token lain agar sesi perangkat lama wajib login ulang
        $currentTokenId = $user->currentAccessToken()?->id;
        if ($currentTokenId) {
            $user->tokens()->where('id', '!=', $currentTokenId)->delete();
        }

        $activityLog->record(
            $user,
            'auth.password_updated',
            'auth',
            "Pengguna {$user->username} memperbarui password.",
            User::class,
            $user->id_user,
            null,
            $request
        );

        return response()->json([
            'message' => 'Password berhasil diperbarui.',
        ]);
    }
}
