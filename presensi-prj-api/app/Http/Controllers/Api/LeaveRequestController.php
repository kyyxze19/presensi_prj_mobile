<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Employee;
use App\Models\LeaveRequest;
use App\Services\ActivityLogService;
use App\Services\LeaveRequestService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Storage;
use Illuminate\Validation\Rule;
use InvalidArgumentException;
use Symfony\Component\HttpFoundation\Response;

class LeaveRequestController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $request->validate([
            'id_employee' => ['nullable', 'integer'],
            'jenis_pengajuan' => ['nullable', Rule::in(['Izin', 'Sakit'])],
            'status_pengajuan' => ['nullable', Rule::in(['Menunggu', 'Disetujui', 'Ditolak'])],
            'tanggal_mulai' => ['nullable', 'date'],
            'tanggal_selesai' => ['nullable', 'date'],
            'per_page' => ['nullable', 'integer', 'between:1,100'],
        ]);

        $user = $request->user();
        $query = LeaveRequest::with(['employee.department', 'verifier:id_user,username,role']);

        if ($user->role === 'karyawan') {
            if (!$user->id_employee) {
                return response()->json(['message' => 'Akun pengguna tidak tertaut dengan data karyawan.'], 403);
            }
            $query->where('id_employee', $user->id_employee);
        } elseif ($request->filled('id_employee')) {
            $query->where('id_employee', (int) $request->input('id_employee'));
        }

        if ($request->filled('jenis_pengajuan')) {
            $query->where('jenis_pengajuan', $request->input('jenis_pengajuan'));
        }

        if ($request->filled('status_pengajuan')) {
            $query->where('status_pengajuan', $request->input('status_pengajuan'));
        }

        if ($request->filled('tanggal_mulai')) {
            $query->where('tanggal_mulai', '>=', $request->input('tanggal_mulai'));
        }

        if ($request->filled('tanggal_selesai')) {
            $query->where('tanggal_selesai', '<=', $request->input('tanggal_selesai'));
        }

        $perPage = (int) $request->input('per_page', 15);

        return response()->json([
            'message' => 'Daftar pengajuan izin dan sakit berhasil diambil.',
            'data' => $query->orderByDesc('id_leave_request')->paginate($perPage),
        ]);
    }

    public function show(Request $request, int $id): JsonResponse
    {
        $leave = LeaveRequest::with(['employee.department', 'verifier:id_user,username,role'])->find($id);

        if (!$leave) {
            return response()->json(['message' => 'Pengajuan izin/sakit tidak ditemukan.'], 404);
        }

        $user = $request->user();
        if ($user->role === 'karyawan' && (!$user->id_employee || $leave->id_employee !== $user->id_employee)) {
            return response()->json(['message' => 'Anda tidak memiliki izin mengakses pengajuan ini.'], 403);
        }

        return response()->json([
            'message' => 'Detail pengajuan izin/sakit berhasil diambil.',
            'data' => $leave,
        ]);
    }

    /**
     * Mengirimkan file lampiran pengajuan izin/sakit dari private storage (preview inline / download attachment).
     * Admin & HR dapat mengakses semua pengajuan; Karyawan hanya dapat mengakses miliknya sendiri.
     */
    public function attachment(Request $request, int $id): Response
    {
        $validated = $request->validate([
            'download' => ['nullable', 'in:0,1'],
        ]);

        $isDownload = ($validated['download'] ?? null) === '1';

        $leave = LeaveRequest::find($id);

        if (!$leave) {
            return response()->json([
                'message' => 'Pengajuan izin/sakit tidak ditemukan.',
            ], 404);
        }

        $user = $request->user();
        if (!$user) {
            return response()->json([
                'message' => 'Unauthenticated.',
            ], 401);
        }

        if ($user->role === 'karyawan') {
            if (!$user->id_employee || (int) $leave->id_employee !== (int) $user->id_employee) {
                return response()->json([
                    'message' => 'Anda tidak memiliki izin mengakses lampiran pengajuan ini.',
                ], 403);
            }
        } elseif (!$user->hasRole('admin', 'hr')) {
            return response()->json([
                'message' => 'Anda tidak memiliki izin mengakses lampiran pengajuan ini.',
            ], 403);
        }

        $rawPath = $leave->lampiran_path;
        if (!is_string($rawPath) || trim($rawPath) === '') {
            return response()->json([
                'message' => 'Pengajuan ini tidak memiliki lampiran.',
            ], 404);
        }

        // Tolak karakter kontrol / null byte
        if (preg_match('/[\x00-\x1F\x7F]/', $rawPath) === 1) {
            return response()->json([
                'message' => 'File lampiran tidak ditemukan di server.',
            ], 404);
        }

        $normalizedPath = str_replace('\\', '/', trim($rawPath));

        // Pastikan path relatif di bawah leave_attachments/ tanpa segmen traversal
        if (
            str_starts_with($normalizedPath, '/') ||
            !str_starts_with($normalizedPath, 'leave_attachments/')
        ) {
            return response()->json([
                'message' => 'File lampiran tidak ditemukan di server.',
            ], 404);
        }

        foreach (explode('/', $normalizedPath) as $segment) {
            if ($segment === '' || $segment === '.' || $segment === '..') {
                return response()->json([
                    'message' => 'File lampiran tidak ditemukan di server.',
                ], 404);
            }
        }

        try {
            $disk = Storage::disk('local');

            if (!$disk->exists($normalizedPath)) {
                return response()->json([
                    'message' => 'File lampiran tidak ditemukan di server.',
                ], 404);
            }

            // Defense-in-depth: pastikan realpath berada di dalam direktori private leave_attachments
            $baseDir = realpath($disk->path('leave_attachments'));
            $realFilePath = realpath($disk->path($normalizedPath));

            if (
                $baseDir === false ||
                $realFilePath === false ||
                !str_starts_with($realFilePath, $baseDir . DIRECTORY_SEPARATOR) ||
                !is_file($realFilePath)
            ) {
                return response()->json([
                    'message' => 'File lampiran tidak ditemukan di server.',
                ], 404);
            }

            $allowedMimes = [
                'image/jpeg' => 'jpg',
                'image/png' => 'png',
                'application/pdf' => 'pdf',
            ];

            // Deteksi MIME aktual dari konten file di server (bukan ekstensi)
            $finfo = new \finfo(FILEINFO_MIME_TYPE);
            $detectedMime = $finfo->file($realFilePath) ?: $disk->mimeType($normalizedPath);

            if (!is_string($detectedMime) || !array_key_exists($detectedMime, $allowedMimes)) {
                return response()->json([
                    'message' => 'Format file lampiran tidak didukung.',
                ], 415);
            }

            // Sanitasi nama file pada header untuk mencegah header injection
            $safeName = preg_replace('/[^A-Za-z0-9._-]/', '_', basename($normalizedPath)) ?? '';
            $safeName = ltrim($safeName, '.');
            if ($safeName === '') {
                $safeName = 'lampiran_' . $leave->id_leave_request . '.' . $allowedMimes[$detectedMime];
            }

            $disposition = $isDownload ? 'attachment' : 'inline';

            $response = $disk->response($normalizedPath, $safeName, [
                'Content-Type' => $detectedMime,
                'X-Content-Type-Options' => 'nosniff',
            ], $disposition);

            $response->headers->set('Cache-Control', 'private, no-store');

            return $response;
        } catch (\Throwable $e) {
            Log::error('Gagal mengirim file lampiran pengajuan izin/sakit', [
                'id_leave_request' => $leave->id_leave_request,
                'error' => $e->getMessage(),
            ]);

            return response()->json([
                'message' => 'Terjadi kesalahan saat memproses lampiran pengajuan.',
            ], 500);
        }
    }

    public function store(
        Request $request,
        LeaveRequestService $leaveService,
        ActivityLogService $activityLog
    ): JsonResponse {
        $user = $request->user();

        if (!$user || $user->role !== 'karyawan' || !$user->id_employee) {
            return response()->json([
                'message' => 'Pengajuan izin/sakit hanya dapat dilakukan oleh akun karyawan aktif.',
            ], 403);
        }

        $employee = Employee::find($user->id_employee);
        if (!$employee || $employee->status_karyawan !== 'Aktif') {
            return response()->json([
                'message' => 'Status karyawan tidak aktif atau data karyawan tidak ditemukan.',
            ], 403);
        }

        $validated = $request->validate([
            'jenis_pengajuan' => ['required', Rule::in(['Izin', 'Sakit'])],
            'tanggal_mulai' => ['required', 'date'],
            'tanggal_selesai' => ['required', 'date', 'after_or_equal:tanggal_mulai'],
            'alasan' => ['required', 'string', 'max:1000'],
            'lampiran' => ['nullable', 'file', 'mimes:pdf,jpg,jpeg,png', 'max:2048'],
        ]);

        try {
            $leave = $leaveService->submit(
                $employee,
                $validated['jenis_pengajuan'],
                $validated['tanggal_mulai'],
                $validated['tanggal_selesai'],
                $validated['alasan'],
                $request->file('lampiran')
            );

            $activityLog->record(
                $user,
                'leave.submitted',
                'leave_requests',
                "Karyawan ID {$employee->id_employee} mengajukan {$leave->jenis_pengajuan} ({$leave->tanggal_mulai?->format('Y-m-d')} s.d. {$leave->tanggal_selesai?->format('Y-m-d')}).",
                LeaveRequest::class,
                $leave->id_leave_request,
                null,
                $request
            );

            return response()->json([
                'message' => "Pengajuan {$leave->jenis_pengajuan} berhasil dikirim dan menunggu verifikasi HR.",
                'data' => $leave->load(['employee']),
            ], 201);
        } catch (InvalidArgumentException $e) {
            return response()->json(['message' => $e->getMessage()], 422);
        } catch (\Throwable $e) {
            Log::error('Gagal menyimpan pengajuan izin/sakit', ['error' => $e->getMessage()]);

            return response()->json(['message' => 'Terjadi kesalahan saat mengirim pengajuan.'], 500);
        }
    }

    public function approve(
        Request $request,
        int $id,
        LeaveRequestService $leaveService,
        ActivityLogService $activityLog
    ): JsonResponse {
        $validated = $request->validate([
            'catatan_hr' => ['nullable', 'string', 'max:1000'],
        ]);

        try {
            $result = $leaveService->approve($id, $request->user(), $validated['catatan_hr'] ?? null);
            $leave = $result['leave_request'];

            $activityLog->record(
                $request->user(),
                'leave.approved',
                'leave_requests',
                "HR menyetujui pengajuan {$leave->jenis_pengajuan} ID {$leave->id_leave_request} untuk karyawan ID {$leave->id_employee}.",
                LeaveRequest::class,
                $leave->id_leave_request,
                ['synced_dates' => $result['synced_dates']],
                $request
            );

            return response()->json([
                'message' => "Pengajuan {$leave->jenis_pengajuan} berhasil disetujui dan disinkronkan ke data presensi.",
                'synced_attendance_dates' => $result['synced_dates'],
                'data' => $leave,
            ]);
        } catch (InvalidArgumentException $e) {
            if ($e->getMessage() === 'NOT_FOUND') {
                return response()->json(['message' => 'Pengajuan izin/sakit tidak ditemukan.'], 404);
            }

            return response()->json(['message' => $e->getMessage()], 422);
        } catch (\Throwable $e) {
            Log::error('Gagal menyetujui pengajuan izin/sakit', ['error' => $e->getMessage()]);

            return response()->json(['message' => 'Terjadi kesalahan saat menyetujui pengajuan.'], 500);
        }
    }

    public function reject(
        Request $request,
        int $id,
        LeaveRequestService $leaveService,
        ActivityLogService $activityLog
    ): JsonResponse {
        $validated = $request->validate([
            'catatan_hr' => ['nullable', 'string', 'max:1000'],
        ]);

        try {
            $leave = $leaveService->reject($id, $request->user(), $validated['catatan_hr'] ?? null);

            $activityLog->record(
                $request->user(),
                'leave.rejected',
                'leave_requests',
                "HR menolak pengajuan {$leave->jenis_pengajuan} ID {$leave->id_leave_request} untuk karyawan ID {$leave->id_employee}.",
                LeaveRequest::class,
                $leave->id_leave_request,
                ['catatan_hr' => $leave->catatan_hr],
                $request
            );

            return response()->json([
                'message' => "Pengajuan {$leave->jenis_pengajuan} berhasil ditolak.",
                'data' => $leave,
            ]);
        } catch (InvalidArgumentException $e) {
            if ($e->getMessage() === 'NOT_FOUND') {
                return response()->json(['message' => 'Pengajuan izin/sakit tidak ditemukan.'], 404);
            }

            return response()->json(['message' => $e->getMessage()], 422);
        } catch (\Throwable $e) {
            Log::error('Gagal menolak pengajuan izin/sakit', ['error' => $e->getMessage()]);

            return response()->json(['message' => 'Terjadi kesalahan saat menolak pengajuan.'], 500);
        }
    }
}
