<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Department;
use App\Models\Employee;
use App\Services\ActivityLogService;
use Illuminate\Database\QueryException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

class EmployeeController extends Controller
{
    // Menampilkan daftar karyawan (Admin & HR)
    public function index(Request $request): JsonResponse
    {
        $request->validate([
            'id_department' => ['nullable', 'integer'],
            'id_position' => ['nullable', 'integer'],
            'status_karyawan' => ['nullable', Rule::in(['Aktif', 'Tidak Aktif'])],
            'search' => ['nullable', 'string', 'max:100'],
            'per_page' => ['nullable', 'integer', 'between:1,100'],
        ]);

        $query = Employee::with(['department', 'position']);

        if ($request->filled('id_department')) {
            $query->where('id_department', (int) $request->input('id_department'));
        }

        if ($request->filled('id_position')) {
            $query->where('id_position', (int) $request->input('id_position'));
        }

        if ($request->filled('status_karyawan')) {
            $query->where('status_karyawan', $request->input('status_karyawan'));
        }

        if ($request->filled('search')) {
            $search = $request->input('search');
            $query->where(function ($q) use ($search) {
                $q->where('nama_karyawan', 'like', "%{$search}%")
                  ->orWhere('employee_code', 'like', "%{$search}%");
            });
        }

        $perPage = (int) $request->input('per_page', 10);
        $employees = $query->orderBy('id_employee', 'desc')->paginate($perPage);

        // Pertahankan format paginator root agar kompatibel dengan kontrak Flutter lama
        return response()->json($employees);
    }

    // Menambahkan karyawan (Khusus Admin)
    public function store(Request $request, ActivityLogService $activityLog): JsonResponse
    {
        $validated = $request->validate([
            'employee_code' => [
                'required',
                'string',
                'max:30',
                'unique:employees,employee_code',
            ],
            'nama_karyawan' => ['required', 'string', 'max:100'],
            'jenis_kelamin' => ['nullable', Rule::in(['L', 'P'])],
            'alamat' => ['nullable', 'string'],
            'no_telepon' => ['nullable', 'string', 'max:20'],
            'unit_kerja' => ['nullable', 'string', 'max:100'],
            'id_department' => ['nullable', 'integer', 'exists:departments,id_department'],
            'id_position' => ['nullable', 'integer', 'exists:positions,id_position'],
            'tanggal_masuk' => ['nullable', 'date'],
            'status_karyawan' => [
                'sometimes',
                Rule::in(['Aktif', 'Tidak Aktif']),
            ],
        ]);

        // Sinkronkan unit_kerja dari departemen bila id_department diisi agar kompatibel dengan kolom lama
        if (!empty($validated['id_department']) && empty($validated['unit_kerja'])) {
            $dept = Department::find($validated['id_department']);
            if ($dept) {
                $validated['unit_kerja'] = $dept->nama_departemen;
            }
        }

        $employee = Employee::create($validated);

        $activityLog->record(
            $request->user(),
            'employee.created',
            'employees',
            "Admin menambahkan karyawan {$employee->employee_code} ({$employee->nama_karyawan}).",
            Employee::class,
            $employee->id_employee,
            null,
            $request
        );

        return response()->json([
            'message' => 'Data karyawan berhasil ditambahkan.',
            'data' => $employee->load(['department', 'position']),
        ], 201);
    }

    // Menampilkan detail karyawan (Admin & HR)
    public function show(string $id): JsonResponse
    {
        $employee = Employee::with(['department', 'position', 'user:id_user,id_employee,username,role,status_user'])->findOrFail($id);

        return response()->json([
            'data' => $employee,
        ]);
    }

    // Memperbarui data karyawan (Khusus Admin)
    public function update(Request $request, string $id, ActivityLogService $activityLog): JsonResponse
    {
        $employee = Employee::findOrFail($id);

        $validated = $request->validate([
            'employee_code' => [
                'sometimes',
                'required',
                'string',
                'max:30',
                Rule::unique('employees', 'employee_code')
                    ->ignore($employee->id_employee, 'id_employee'),
            ],
            'nama_karyawan' => ['sometimes', 'required', 'string', 'max:100'],
            'jenis_kelamin' => ['sometimes', 'nullable', Rule::in(['L', 'P'])],
            'alamat' => ['sometimes', 'nullable', 'string'],
            'no_telepon' => ['sometimes', 'nullable', 'string', 'max:20'],
            'unit_kerja' => ['sometimes', 'nullable', 'string', 'max:100'],
            'id_department' => ['sometimes', 'nullable', 'integer', 'exists:departments,id_department'],
            'id_position' => ['sometimes', 'nullable', 'integer', 'exists:positions,id_position'],
            'tanggal_masuk' => ['sometimes', 'nullable', 'date'],
            'status_karyawan' => [
                'sometimes',
                Rule::in(['Aktif', 'Tidak Aktif']),
            ],
        ]);

        if (!empty($validated['id_department']) && !array_key_exists('unit_kerja', $validated)) {
            $dept = Department::find($validated['id_department']);
            if ($dept) {
                $validated['unit_kerja'] = $dept->nama_departemen;
            }
        }

        $employee->update($validated);

        $activityLog->record(
            $request->user(),
            'employee.updated',
            'employees',
            "Admin memperbarui data karyawan {$employee->employee_code} ({$employee->nama_karyawan}).",
            Employee::class,
            $employee->id_employee,
            null,
            $request
        );

        return response()->json([
            'message' => 'Data karyawan berhasil diperbarui.',
            'data' => $employee->fresh(['department', 'position']),
        ]);
    }

    // Menghapus karyawan (Khusus Admin)
    public function destroy(Request $request, string $id, ActivityLogService $activityLog): JsonResponse
    {
        $employee = Employee::findOrFail($id);

        try {
            $code = $employee->employee_code;
            $targetId = $employee->id_employee;
            $employee->delete();

            $activityLog->record(
                $request->user(),
                'employee.deleted',
                'employees',
                "Admin menghapus karyawan {$code}.",
                Employee::class,
                $targetId,
                null,
                $request
            );

            return response()->json([
                'message' => 'Data karyawan berhasil dihapus.',
            ]);
        } catch (QueryException $e) {
            return response()->json([
                'message' => 'Data karyawan tidak dapat dihapus karena sudah memiliki riwayat presensi, pengajuan izin/sakit, atau rekapitulasi. Ubah status_karyawan menjadi Tidak Aktif sebagai gantinya.',
            ], 422);
        }
    }
}
