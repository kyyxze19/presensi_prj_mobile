<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Services\ActivityLogService;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class UserController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $request->validate([
            'role' => ['nullable', Rule::in(['admin', 'hr', 'karyawan'])],
            'status_user' => ['nullable', Rule::in(['Aktif', 'Tidak Aktif'])],
            'search' => ['nullable', 'string', 'max:100'],
            'per_page' => ['nullable', 'integer', 'between:1,100'],
        ]);

        $query = User::with(['employee.department', 'employee.position']);

        if ($request->filled('role')) {
            $query->where('role', $request->input('role'));
        }

        if ($request->filled('status_user')) {
            $query->where('status_user', $request->input('status_user'));
        }

        if ($request->filled('search')) {
            $search = $request->input('search');
            $query->where('username', 'like', "%{$search}%");
        }

        $perPage = (int) $request->input('per_page', 15);
        $users = $query->orderByDesc('id_user')->paginate($perPage);

        return response()->json([
            'message' => 'Daftar akun pengguna berhasil diambil.',
            'data' => $users,
        ]);
    }

    public function store(Request $request, ActivityLogService $activityLog): JsonResponse
    {
        $validated = $request->validate([
            'username' => ['required', 'string', 'max:50', 'unique:users,username'],
            'password' => ['required', 'string', 'min:6'],
            'role' => ['required', Rule::in(['admin', 'hr', 'karyawan'])],
            'id_employee' => [
                'nullable',
                'integer',
                'exists:employees,id_employee',
                'unique:users,id_employee',
            ],
            'status_user' => ['sometimes', Rule::in(['Aktif', 'Tidak Aktif'])],
        ]);

        if ($validated['role'] === 'karyawan' && empty($validated['id_employee'])) {
            return response()->json([
                'message' => 'Akun dengan role karyawan wajib ditautkan dengan id_employee yang valid.',
            ], 422);
        }

        $user = User::create([
            'username' => $validated['username'],
            'password' => $validated['password'],
            'role' => $validated['role'],
            'id_employee' => $validated['id_employee'] ?? null,
            'status_user' => $validated['status_user'] ?? 'Aktif',
        ]);

        $activityLog->record(
            $request->user(),
            'user.created',
            'users',
            "Admin membuat akun {$user->username} dengan role {$user->role}.",
            User::class,
            $user->id_user,
            ['role' => $user->role, 'id_employee' => $user->id_employee],
            $request
        );

        return response()->json([
            'message' => 'Akun pengguna berhasil dibuat.',
            'data' => $user->load(['employee']),
        ], 201);
    }

    public function show(int $id): JsonResponse
    {
        $user = User::with(['employee.department', 'employee.position'])->find($id);

        if (!$user) {
            return response()->json(['message' => 'Akun pengguna tidak ditemukan.'], 404);
        }

        return response()->json([
            'message' => 'Detail akun pengguna berhasil diambil.',
            'data' => $user,
        ]);
    }

    public function update(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $user = User::find($id);

        if (!$user) {
            return response()->json(['message' => 'Akun pengguna tidak ditemukan.'], 404);
        }

        $validated = $request->validate([
            'username' => ['sometimes', 'required', 'string', 'max:50', Rule::unique('users', 'username')->ignore($user->id_user, 'id_user')],
            'password' => ['sometimes', 'nullable', 'string', 'min:6'],
            'role' => ['sometimes', 'required', Rule::in(['admin', 'hr', 'karyawan'])],
            'id_employee' => [
                'sometimes',
                'nullable',
                'integer',
                'exists:employees,id_employee',
                Rule::unique('users', 'id_employee')->ignore($user->id_user, 'id_user'),
            ],
            'status_user' => ['sometimes', Rule::in(['Aktif', 'Tidak Aktif'])],
        ]);

        $nextRole = $validated['role'] ?? $user->role;
        $nextEmployeeId = array_key_exists('id_employee', $validated) ? $validated['id_employee'] : $user->id_employee;

        if ($nextRole === 'karyawan' && empty($nextEmployeeId)) {
            return response()->json([
                'message' => 'Akun dengan role karyawan wajib memiliki id_employee yang valid.',
            ], 422);
        }

        if ($user->id_user === $request->user()->id_user && isset($validated['status_user']) && $validated['status_user'] !== 'Aktif') {
            return response()->json([
                'message' => 'Anda tidak dapat menonaktifkan akun Anda sendiri.',
            ], 422);
        }

        if ($user->id_user === $request->user()->id_user && isset($validated['role']) && $validated['role'] !== 'admin') {
            return response()->json([
                'message' => 'Anda tidak dapat menurunkan role admin pada akun Anda sendiri.',
            ], 422);
        }

        if (array_key_exists('password', $validated) && empty($validated['password'])) {
            unset($validated['password']);
        }

        $user->update($validated);

        if ($user->status_user !== 'Aktif') {
            $user->tokens()->delete();
        }

        $activityLog->record(
            $request->user(),
            'user.updated',
            'users',
            "Admin memperbarui akun {$user->username}.",
            User::class,
            $user->id_user,
            ['role' => $user->role, 'status_user' => $user->status_user],
            $request
        );

        return response()->json([
            'message' => 'Akun pengguna berhasil diperbarui.',
            'data' => $user->fresh(['employee']),
        ]);
    }

    public function updateStatus(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $user = User::find($id);

        if (!$user) {
            return response()->json(['message' => 'Akun pengguna tidak ditemukan.'], 404);
        }

        $validated = $request->validate([
            'status_user' => ['required', Rule::in(['Aktif', 'Tidak Aktif'])],
        ]);

        if ($user->id_user === $request->user()->id_user && $validated['status_user'] !== 'Aktif') {
            return response()->json([
                'message' => 'Anda tidak dapat menonaktifkan akun Anda sendiri.',
            ], 422);
        }

        $user->update(['status_user' => $validated['status_user']]);

        if ($validated['status_user'] !== 'Aktif') {
            $user->tokens()->delete();
        }

        $activityLog->record(
            $request->user(),
            'user.status_updated',
            'users',
            "Admin mengubah status akun {$user->username} menjadi {$user->status_user}.",
            User::class,
            $user->id_user,
            ['status_user' => $user->status_user],
            $request
        );

        return response()->json([
            'message' => 'Status akun pengguna berhasil diperbarui.',
            'data' => $user->fresh(),
        ]);
    }

    public function destroy(Request $request, int $id, ActivityLogService $activityLog): JsonResponse
    {
        $user = User::find($id);

        if (!$user) {
            return response()->json(['message' => 'Akun pengguna tidak ditemukan.'], 404);
        }

        if ($user->id_user === $request->user()->id_user) {
            return response()->json([
                'message' => 'Anda tidak dapat menghapus akun Anda sendiri.',
            ], 422);
        }

        try {
            $username = $user->username;
            $targetId = $user->id_user;
            $user->tokens()->delete();
            $user->delete();

            $activityLog->record(
                $request->user(),
                'user.deleted',
                'users',
                "Admin menghapus akun {$username}.",
                User::class,
                $targetId,
                null,
                $request
            );

            return response()->json([
                'message' => 'Akun pengguna berhasil dihapus.',
            ]);
        } catch (QueryException $e) {
            return response()->json([
                'message' => 'Akun pengguna tidak dapat dihapus karena masih direferensikan data lain. Nonaktifkan akun sebagai gantinya.',
            ], 422);
        }
    }
}
