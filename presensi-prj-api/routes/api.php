<?php

use Illuminate\Http\Request;
use Illuminate\Support\Facades\Route;
use App\Http\Controllers\Api\ActivityLogController;
use App\Http\Controllers\Api\AttendanceController;
use App\Http\Controllers\Api\AttendanceSummaryController;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\ClassificationController;
use App\Http\Controllers\Api\DepartmentController;
use App\Http\Controllers\Api\EmployeeController;
use App\Http\Controllers\Api\EmployeeDayOffController;
use App\Http\Controllers\Api\EmployeeWorkScheduleController;
use App\Http\Controllers\Api\HolidayController;
use App\Http\Controllers\Api\LeaveRequestController;
use App\Http\Controllers\Api\OvertimeController;
use App\Http\Controllers\Api\PositionController;
use App\Http\Controllers\Api\ReportController;
use App\Http\Controllers\Api\UserController;
use App\Http\Controllers\Api\WorkLocationController;
use App\Http\Controllers\Api\WorkScheduleController;

// =========================================================================
// 1. AUTENTIKASI PUBLIK (dengan rate limiting anti brute-force)
// =========================================================================
Route::post('/login', [AuthController::class, 'login'])->middleware('throttle:5,1');

// =========================================================================
// 2. ENDPOINT TERAUTENTIKASI — SEMUA ROLE AKTIF (admin, hr, karyawan)
// =========================================================================
Route::middleware(['auth:sanctum', 'active.user'])->group(function () {
    // Sesi & Profil (pertahankan GET /user agar 100% kompatibel dengan Flutter lama)
    Route::get('/user', function (Request $request) {
        return $request->user();
    });
    Route::post('/logout', [AuthController::class, 'logout']);
    Route::get('/profile', [AuthController::class, 'profile']);
    Route::put('/profile/password', [AuthController::class, 'updatePassword']);

    // Lokasi kerja (read) & validasi GPS/LBS
    Route::get('/work-locations', [WorkLocationController::class, 'index']);
    Route::get('/work-locations/{id}', [WorkLocationController::class, 'show'])->whereNumber('id');
    Route::post('/locations/validate', [WorkLocationController::class, 'validateLocation']);

    // Hari libur & jadwal OFF khusus (read; karyawan hanya melihat OFF miliknya sendiri)
    Route::get('/holidays', [HolidayController::class, 'index']);
    Route::get('/holidays/{id}', [HolidayController::class, 'show'])->whereNumber('id');
    Route::get('/employee-day-offs', [EmployeeDayOffController::class, 'index']);
    Route::get('/employee-day-offs/{id}', [EmployeeDayOffController::class, 'show'])->whereNumber('id');

    // Presensi (read & status hari ini; karyawan hanya miliknya, admin & hr semua)
    Route::get('/attendances/today', [AttendanceController::class, 'todayStatus']);
    Route::get('/attendances', [AttendanceController::class, 'index']);
    Route::get('/attendances/{id}', [AttendanceController::class, 'show'])->whereNumber('id');

    // Pengajuan izin & sakit (read; karyawan hanya miliknya, admin & hr semua)
    Route::get('/leave-requests', [LeaveRequestController::class, 'index']);
    Route::get('/leave-requests/{id}', [LeaveRequestController::class, 'show'])->whereNumber('id');
    Route::get('/leave-requests/{id}/attachment', [LeaveRequestController::class, 'attachment'])->whereNumber('id');

    // Catatan lembur (read; karyawan hanya miliknya, admin & hr semua)
    Route::get('/overtimes', [OvertimeController::class, 'index']);
    Route::get('/overtimes/{id}', [OvertimeController::class, 'show'])->whereNumber('id');

    // Rekapitulasi presensi bulanan (read; karyawan hanya miliknya, admin & hr semua)
    Route::get('/attendance-summaries', [AttendanceSummaryController::class, 'index']);
    Route::get('/attendance-summaries/{id}', [AttendanceSummaryController::class, 'show'])->whereNumber('id');

    // Hasil klasifikasi Gaussian Naive Bayes (read; karyawan hanya miliknya, admin & hr semua)
    Route::get('/classifications', [ClassificationController::class, 'index']);
    Route::get('/classifications/{id}', [ClassificationController::class, 'show'])->whereNumber('id');
});

// =========================================================================
// 3. KHUSUS KARYAWAN (Presensi GPS, Jadwal Pribadi, & Pengajuan Izin/Sakit)
// =========================================================================
Route::middleware(['auth:sanctum', 'active.user', 'role:karyawan'])->group(function () {
    Route::post('/attendances/check-in', [AttendanceController::class, 'checkIn']);
    Route::post('/attendances/check-out', [AttendanceController::class, 'checkOut']);
    Route::get('/my-schedule', [WorkScheduleController::class, 'mySchedule']);
    Route::post('/leave-requests', [LeaveRequestController::class, 'store']);
});

// =========================================================================
// 4. READ-ONLY MASTER & LAPORAN OPERASIONAL — ADMIN & HR
// =========================================================================
Route::middleware(['auth:sanctum', 'active.user', 'role:admin,hr'])->group(function () {
    // Master data (read-only untuk HR; Admin punya CRUD penuh pada grup 6)
    Route::get('/employees', [EmployeeController::class, 'index'])->name('employees.index');
    Route::get('/employees/{employee}', [EmployeeController::class, 'show'])->whereNumber('employee')->name('employees.show');
    Route::get('/departments', [DepartmentController::class, 'index']);
    Route::get('/departments/{id}', [DepartmentController::class, 'show'])->whereNumber('id');
    Route::get('/positions', [PositionController::class, 'index']);
    Route::get('/positions/{id}', [PositionController::class, 'show'])->whereNumber('id');
    Route::get('/work-schedules', [WorkScheduleController::class, 'index']);
    Route::get('/work-schedules/{id}', [WorkScheduleController::class, 'show'])->whereNumber('id');
    Route::get('/employee-work-schedules', [EmployeeWorkScheduleController::class, 'index']);
    Route::get('/employee-work-schedules/{id}', [EmployeeWorkScheduleController::class, 'show'])->whereNumber('id');

    // Evaluasi prototipe model & laporan operasional (read-only untuk Admin & HR)
    Route::get('/classifications/evaluation', [ClassificationController::class, 'evaluation']);
    Route::get('/reports/attendances', [ReportController::class, 'attendances']);
    Route::get('/reports/classifications', [ReportController::class, 'classifications']);
});

// =========================================================================
// 5. OPERASIONAL KHUSUS HR (Verifikasi, Rekap, Klasifikasi NB, Ekspor CSV/PDF)
// =========================================================================
Route::middleware(['auth:sanctum', 'active.user', 'role:hr'])->group(function () {
    // Verifikasi izin & sakit
    Route::post('/leave-requests/{id}/approve', [LeaveRequestController::class, 'approve'])->whereNumber('id');
    Route::post('/leave-requests/{id}/reject', [LeaveRequestController::class, 'reject'])->whereNumber('id');

    // Persetujuan & penolakan lembur
    Route::post('/overtimes/{id}/approve', [OvertimeController::class, 'approve'])->whereNumber('id');
    Route::post('/overtimes/{id}/reject', [OvertimeController::class, 'reject'])->whereNumber('id');

    // Perhitungan ulang rekapitulasi presensi & eksekusi klasifikasi Gaussian NB
    Route::post('/attendance-summaries/recalculate', [AttendanceSummaryController::class, 'recalculate'])
        ->middleware('throttle:30,1');
    Route::post('/classifications/classify', [ClassificationController::class, 'classify'])
        ->middleware('throttle:30,1');

    // Ekspor laporan CSV & PDF
    Route::get('/reports/attendances/export', [ReportController::class, 'exportAttendances'])
        ->middleware('throttle:30,1');
    Route::get('/reports/classifications/export', [ReportController::class, 'exportClassifications'])
        ->middleware('throttle:30,1');
});

// =========================================================================
// 6. KONFIGURASI SISTEM & DATA MASTER — KHUSUS ADMIN
// =========================================================================
Route::middleware(['auth:sanctum', 'active.user', 'role:admin'])->group(function () {
    // Manajemen akun pengguna & role
    Route::get('/users', [UserController::class, 'index']);
    Route::post('/users', [UserController::class, 'store']);
    Route::get('/users/{id}', [UserController::class, 'show'])->whereNumber('id');
    Route::match(['put', 'patch'], '/users/{id}', [UserController::class, 'update'])->whereNumber('id');
    Route::patch('/users/{id}/status', [UserController::class, 'updateStatus'])->whereNumber('id');
    Route::delete('/users/{id}', [UserController::class, 'destroy'])->whereNumber('id');

    // Mutasi data karyawan
    Route::post('/employees', [EmployeeController::class, 'store'])->name('employees.store');
    Route::match(['put', 'patch'], '/employees/{employee}', [EmployeeController::class, 'update'])->whereNumber('employee')->name('employees.update');
    Route::delete('/employees/{employee}', [EmployeeController::class, 'destroy'])->whereNumber('employee')->name('employees.destroy');

    // Mutasi departemen & jabatan
    Route::post('/departments', [DepartmentController::class, 'store']);
    Route::match(['put', 'patch'], '/departments/{id}', [DepartmentController::class, 'update'])->whereNumber('id');
    Route::delete('/departments/{id}', [DepartmentController::class, 'destroy'])->whereNumber('id');

    Route::post('/positions', [PositionController::class, 'store']);
    Route::match(['put', 'patch'], '/positions/{id}', [PositionController::class, 'update'])->whereNumber('id');
    Route::delete('/positions/{id}', [PositionController::class, 'destroy'])->whereNumber('id');

    // Mutasi lokasi kerja
    Route::post('/work-locations', [WorkLocationController::class, 'store']);
    Route::match(['put', 'patch'], '/work-locations/{id}', [WorkLocationController::class, 'update'])->whereNumber('id');
    Route::delete('/work-locations/{id}', [WorkLocationController::class, 'destroy'])->whereNumber('id');

    // Mutasi jadwal kerja, assignment karyawan, hari libur, & jadwal OFF khusus
    Route::post('/work-schedules', [WorkScheduleController::class, 'store']);
    Route::match(['put', 'patch'], '/work-schedules/{id}', [WorkScheduleController::class, 'update'])->whereNumber('id');
    Route::delete('/work-schedules/{id}', [WorkScheduleController::class, 'destroy'])->whereNumber('id');

    Route::post('/employee-work-schedules', [EmployeeWorkScheduleController::class, 'store']);
    Route::match(['put', 'patch'], '/employee-work-schedules/{id}', [EmployeeWorkScheduleController::class, 'update'])->whereNumber('id');
    Route::delete('/employee-work-schedules/{id}', [EmployeeWorkScheduleController::class, 'destroy'])->whereNumber('id');

    Route::post('/holidays', [HolidayController::class, 'store']);
    Route::match(['put', 'patch'], '/holidays/{id}', [HolidayController::class, 'update'])->whereNumber('id');
    Route::delete('/holidays/{id}', [HolidayController::class, 'destroy'])->whereNumber('id');

    Route::post('/employee-day-offs', [EmployeeDayOffController::class, 'store']);
    Route::match(['put', 'patch'], '/employee-day-offs/{id}', [EmployeeDayOffController::class, 'update'])->whereNumber('id');
    Route::delete('/employee-day-offs/{id}', [EmployeeDayOffController::class, 'destroy'])->whereNumber('id');

    // Activity Log (audit trail khusus Admin)
    Route::get('/activity-logs', [ActivityLogController::class, 'index']);
    Route::get('/activity-logs/{id}', [ActivityLogController::class, 'show'])->whereNumber('id');
});
