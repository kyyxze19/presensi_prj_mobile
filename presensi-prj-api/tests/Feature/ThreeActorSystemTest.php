<?php

namespace Tests\Feature;

use App\Models\ActivityLog;
use App\Models\Attendance;
use App\Models\Department;
use App\Models\Employee;
use App\Models\Position;
use App\Models\User;
use App\Models\WorkLocation;
use App\Models\WorkSchedule;
use Carbon\Carbon;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Schema;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class ThreeActorSystemTest extends TestCase
{
    protected User $admin;
    protected User $hr;
    protected User $regulerUser;
    protected User $shiftUser;
    protected Employee $regulerEmp;
    protected Employee $shiftEmp;
    protected Department $deptRgs;
    protected Department $deptPsf;
    protected Position $posStaff;
    protected WorkLocation $location;
    protected WorkSchedule $regulerSchedule;
    protected WorkSchedule $shiftSchedule;

    protected function setUp(): void
    {
        parent::setUp();

        $this->assertSame('sqlite', DB::getDriverName(), 'Pengujian wajib berjalan pada SQLite in-memory.');

        $this->createFullTestSchema();
        $this->seedFixtures();
    }

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    public function test_logout_revokes_token_and_deactivated_user_is_blocked_immediately(): void
    {
        // Login karyawan dan verifikasi akses /profile
        $login = $this->postJson('/api/login', [
            'username' => 'karyawan_rgs',
            'password' => 'password123',
        ])->assertStatus(200);

        $token = $login->json('token');

        $this->withHeader('Authorization', 'Bearer ' . $token)
            ->getJson('/api/profile')
            ->assertStatus(200)
            ->assertJsonPath('data.role', 'karyawan');

        // Logout mencabut token saat ini
        $this->withHeader('Authorization', 'Bearer ' . $token)
            ->postJson('/api/logout')
            ->assertStatus(200);

        $this->assertDatabaseCount('personal_access_tokens', 0);

        // Login ulang lalu Admin menonaktifkan akun -> token otomatis tercabut & diblokir
        $login2 = $this->postJson('/api/login', [
            'username' => 'karyawan_rgs',
            'password' => 'password123',
        ])->assertStatus(200);

        $this->assertDatabaseCount('personal_access_tokens', 1);

        Sanctum::actingAs($this->admin);
        $this->patchJson('/api/users/' . $this->regulerUser->id_user . '/status', [
            'status_user' => 'Tidak Aktif',
        ])->assertStatus(200);

        $this->assertDatabaseCount('personal_access_tokens', 0);

        // Akses akun nonaktif dengan Sanctum::actingAs tetap diblokir active.user (403)
        Sanctum::actingAs($this->regulerUser->fresh());
        $this->getJson('/api/profile')->assertStatus(403);
    }

    public function test_rbac_matrix_enforces_strict_boundaries_for_admin_hr_and_karyawan(): void
    {
        // 1. ADMIN: dapat kelola master & melihat activity logs, TETAPI 403 untuk check-in/out & aksi operasional HR
        Sanctum::actingAs($this->admin);
        $this->postJson('/api/departments', [
            'kode_departemen' => 'UTIL',
            'nama_departemen' => 'Utility',
        ])->assertStatus(201);

        $this->postJson('/api/positions', [
            'kode_jabatan' => 'OPR',
            'nama_jabatan' => 'Operator Shift',
            'level_jabatan' => 'Staff',
        ])->assertStatus(201);

        $this->postJson('/api/users', [
            'username' => 'hr_baru',
            'password' => 'secret123',
            'role' => 'hr',
        ])->assertStatus(201);

        // Validasi panjang kolom EmployeeController (no_telepon max 20)
        $this->postJson('/api/employees', [
            'employee_code' => 'EMP-LONG-TEL',
            'nama_karyawan' => 'Uji Panjang',
            'no_telepon' => str_repeat('8', 25),
        ])->assertStatus(422)->assertJsonValidationErrors(['no_telepon']);

        // Admin dilarang check-in & check-out
        $this->postJson('/api/attendances/check-in', [
            'id_location' => $this->location->id_location,
            'latitude' => -6.554403,
            'longitude' => 107.418562,
        ])->assertStatus(403);

        // Admin dilarang ekspor laporan (khusus HR), tetapi boleh membaca JSON laporan (read-only)
        $this->getJson('/api/reports/attendances?bulan=10&tahun=2026')->assertStatus(200);
        $this->getJson('/api/reports/attendances/export?format=csv&bulan=10&tahun=2026')->assertStatus(403);
        $this->getJson('/api/activity-logs')->assertStatus(200);

        // 2. HR: boleh baca master & operasional, TETAPI 403 untuk mutasi master Admin, activity log, & check-in
        Sanctum::actingAs($this->hr);
        $this->getJson('/api/employees')->assertStatus(200);
        $this->getJson('/api/departments')->assertStatus(200);
        $this->getJson('/api/positions')->assertStatus(200);
        $this->getJson('/api/work-schedules')->assertStatus(200);
        $this->getJson('/api/holidays')->assertStatus(200);
        $this->getJson('/api/employee-day-offs')->assertStatus(200);

        $this->postJson('/api/users', [
            'username' => 'hr_ilegal',
            'password' => 'secret123',
            'role' => 'hr',
        ])->assertStatus(403);
        $this->postJson('/api/departments', [
            'kode_departemen' => 'X1',
            'nama_departemen' => 'Ilegal',
        ])->assertStatus(403);
        $this->postJson('/api/work-locations', [
            'nama_lokasi' => 'Ilegal',
            'latitude' => -6.5,
            'longitude' => 107.4,
            'radius_meter' => 100,
        ])->assertStatus(403);
        $this->getJson('/api/activity-logs')->assertStatus(403);
        $this->postJson('/api/attendances/check-in', [
            'id_location' => $this->location->id_location,
            'latitude' => -6.554403,
            'longitude' => 107.418562,
        ])->assertStatus(403);

        // 3. KARYAWAN: hanya akses pribadi, 403 untuk endpoint Admin/HR
        Sanctum::actingAs($this->regulerUser);
        $this->getJson('/api/my-schedule')->assertStatus(200);
        $this->getJson('/api/employees')->assertStatus(403);
        $this->getJson('/api/reports/attendances?bulan=10&tahun=2026')->assertStatus(403);
        $this->getJson('/api/activity-logs')->assertStatus(403);
    }

    public function test_holidays_and_shift_day_offs_differentiate_reguler_and_shift_denominators(): void
    {
        Carbon::setTestNow(Carbon::create(2026, 12, 22, 10, 0, 0, 'Asia/Jakarta'));

        // Admin menambahkan 1 Hari Libur Nasional berlaku untuk 'reguler' (bukan shift) pada 2026-10-12 (Senin)
        Sanctum::actingAs($this->admin);
        $this->postJson('/api/holidays', [
            'tanggal' => '2026-10-12',
            'nama_libur' => 'Libur Uji Reguler',
            'jenis_libur' => 'Nasional',
            'berlaku_untuk' => 'reguler',
        ])->assertStatus(201);

        // Admin menambahkan 2 hari OFF khusus untuk karyawan shift (PSF) pada 2026-10-05 dan 2026-10-06
        $this->postJson('/api/employee-day-offs', [
            'id_employee' => $this->shiftEmp->id_employee,
            'tanggal' => '2026-10-05',
            'tipe_override' => 'OFF',
            'alasan' => 'Rotasi Shift PSF',
        ])->assertStatus(201);

        $this->postJson('/api/employee-day-offs', [
            'id_employee' => $this->shiftEmp->id_employee,
            'tanggal' => '2026-10-06',
            'tipe_override' => 'OFF',
            'alasan' => 'Rotasi Shift PSF',
        ])->assertStatus(201);

        // Karyawan reguler dilarang check-in pada tanggal libur nasional reguler 2026-10-12
        Carbon::setTestNow(Carbon::create(2026, 10, 12, 8, 5, 0, 'Asia/Jakarta'));
        Sanctum::actingAs($this->regulerUser);
        $this->postJson('/api/attendances/check-in', [
            'id_location' => $this->location->id_location,
            'latitude' => -6.554403,
            'longitude' => 107.418562,
        ])->assertStatus(422);

        // Karyawan shift TETAP boleh check-in pada 2026-10-12 karena libur hanya untuk reguler
        Sanctum::actingAs($this->shiftUser);
        $this->postJson('/api/attendances/check-in', [
            'id_location' => $this->location->id_location,
            'latitude' => -6.554403,
            'longitude' => 107.418562,
        ])->assertStatus(201);

        // HR menjalankan recalculate batch Oktober 2026
        // Oktober 2026: Senin-Sabtu = 27 hari kerja; Senin-Minggu = 31 hari
        // Reguler (Senin-Sabtu, 27 hari) - 1 libur reguler = 26 hari kerja terverifikasi
        // Shift (7 hari/minggu, 31 hari) - 2 OFF khusus (tidak kena libur reguler) = 29 hari kerja terverifikasi
        Carbon::setTestNow(Carbon::create(2026, 12, 22, 10, 0, 0, 'Asia/Jakarta'));
        Sanctum::actingAs($this->hr);
        $batch = $this->postJson('/api/attendance-summaries/recalculate', [
            'bulan' => 10,
            'tahun' => 2026,
        ])->assertStatus(200);

        $summaries = collect($batch->json('data'))->keyBy('id_employee');
        $this->assertSame(26, $summaries[$this->regulerEmp->id_employee]['hari_kerja_terverifikasi']);
        $this->assertSame(29, $summaries[$this->shiftEmp->id_employee]['hari_kerja_terverifikasi']);
    }

    public function test_end_to_end_leave_sync_summary_classification_csv_pdf_export_and_activity_log(): void
    {
        Carbon::setTestNow(Carbon::create(2026, 12, 22, 10, 0, 0, 'Asia/Jakarta'));

        // 1. Karyawan mengajukan Sakit 1 hari (2026-10-15)
        Sanctum::actingAs($this->regulerUser);
        $leaveRes = $this->postJson('/api/leave-requests', [
            'jenis_pengajuan' => 'Sakit',
            'tanggal_mulai' => '2026-10-15',
            'tanggal_selesai' => '2026-10-15',
            'alasan' => 'Demam tinggi',
        ])->assertStatus(201);

        $leaveId = $leaveRes->json('data.id_leave_request');

        // Karyawan lain tidak boleh melihat pengajuan ini (403)
        Sanctum::actingAs($this->shiftUser);
        $this->getJson('/api/leave-requests/' . $leaveId)->assertStatus(403);

        // Admin hanya read-only (403 pada approve)
        Sanctum::actingAs($this->admin);
        $this->getJson('/api/leave-requests/' . $leaveId)->assertStatus(200);
        $this->postJson('/api/leave-requests/' . $leaveId . '/approve')->assertStatus(403);

        // 2. HR menyetujui pengajuan Sakit -> otomatis sync ke attendances (id_location = null)
        Sanctum::actingAs($this->hr);
        $this->postJson('/api/leave-requests/' . $leaveId . '/approve', [
            'catatan_hr' => 'Surat dokter lengkap.',
        ])->assertStatus(200)
            ->assertJsonPath('synced_attendance_dates', ['2026-10-15']);

        $syncedAtt = Attendance::where('id_employee', $this->regulerEmp->id_employee)
            ->where('tanggal_presensi', '2026-10-15')
            ->first();
        $this->assertNotNull($syncedAtt);
        $this->assertSame('Sakit', $syncedAtt->status_kehadiran);
        $this->assertNull($syncedAtt->id_location);

        // Tambahkan 24 hari Hadir tepat waktu pada Oktober 2026 untuk karyawan reguler
        $cursor = Carbon::create(2026, 10, 1, 0, 0, 0, 'Asia/Jakarta');
        $hadirAdded = 0;
        while ($cursor->month === 10 && $hadirAdded < 24) {
            $dStr = $cursor->toDateString();
            if ($cursor->dayOfWeekIso <= 6 && $dStr !== '2026-10-15') {
                Attendance::create([
                    'id_employee' => $this->regulerEmp->id_employee,
                    'id_location' => $this->location->id_location,
                    'tanggal_presensi' => $dStr,
                    'status_kehadiran' => 'Hadir',
                    'durasi_jam_kerja' => 8.0,
                ]);
                $hadirAdded++;
            }
            $cursor->addDay();
        }

        // 3. HR menjalankan recalculate Oktober 2026
        $recalc = $this->postJson('/api/attendance-summaries/recalculate', [
            'bulan' => 10,
            'tahun' => 2026,
            'id_employee' => $this->regulerEmp->id_employee,
        ])->assertStatus(200)
            ->assertJsonPath('data.jumlah_kehadiran', 24)
            ->assertJsonPath('data.jumlah_sakit', 1)
            ->assertJsonPath('data.hari_kerja_terverifikasi', 27);

        $this->assertEqualsWithDelta(88.89, (float) $recalc->json('data.persentase_kehadiran'), 0.01);

        // 4. HR menjalankan klasifikasi Gaussian Naive Bayes
        $this->postJson('/api/classifications/classify', [
            'id_employee' => $this->regulerEmp->id_employee,
            'periode' => '2026-10',
        ])->assertStatus(200)
            ->assertJsonPath('model_version', 'prototype-1.0');

        // 5. HR melihat laporan JSON & mengekspor CSV + PDF (Attendance & Classification)
        $this->getJson('/api/reports/attendances?bulan=10&tahun=2026')
            ->assertStatus(200)
            ->assertJsonPath('summary.total_karyawan', 1);

        $this->getJson('/api/reports/classifications?bulan=10&tahun=2026')
            ->assertStatus(200)
            ->assertJsonPath('summary.total_karyawan_diklasifikasi', 1);

        $attCsv = $this->get('/api/reports/attendances/export?format=csv&bulan=10&tahun=2026');
        $attCsv->assertStatus(200);
        $this->assertStringContainsString('text/csv', (string) $attCsv->headers->get('Content-Type'));
        $this->assertStringContainsString('RGS001', $attCsv->streamedContent());

        $attPdf = $this->get('/api/reports/attendances/export?format=pdf&bulan=10&tahun=2026');
        $attPdf->assertStatus(200);
        $this->assertStringContainsString('application/pdf', (string) $attPdf->headers->get('Content-Type'));
        $this->assertStringStartsWith('%PDF-', $attPdf->getContent());

        $clsCsv = $this->get('/api/reports/classifications/export?format=csv&bulan=10&tahun=2026');
        $clsCsv->assertStatus(200);
        $this->assertStringContainsString('prototype-1.0', $clsCsv->streamedContent());

        $clsPdf = $this->get('/api/reports/classifications/export?format=pdf&bulan=10&tahun=2026');
        $clsPdf->assertStatus(200);
        $this->assertStringContainsString('application/pdf', (string) $clsPdf->headers->get('Content-Type'));
        $this->assertStringStartsWith('%PDF-', $clsPdf->getContent());

        // 6. Admin memeriksa activity logs mencatat seluruh aksi kritis
        Sanctum::actingAs($this->admin);
        $logsRes = $this->getJson('/api/activity-logs')->assertStatus(200);
        $this->assertGreaterThanOrEqual(5, $logsRes->json('data.total'));
        $this->assertTrue(ActivityLog::where('aksi', 'leave.approved')->exists());
        $this->assertTrue(ActivityLog::where('aksi', 'classification.executed')->exists());
        $this->assertTrue(ActivityLog::where('aksi', 'report.classifications_exported_pdf')->exists());
    }

    public function test_minor_fixes_default_status_date_format_pdf_size_and_overtime_catatan_hr_alias(): void
    {
        // 1. Response 201 create master langsung memuat field status default dari database
        Sanctum::actingAs($this->admin);
        $this->postJson('/api/departments', [
            'kode_departemen' => 'FIN',
            'nama_departemen' => 'Finance',
        ])->assertStatus(201)->assertJsonPath('data.status_departemen', 'Aktif');

        $this->postJson('/api/positions', [
            'kode_jabatan' => 'SPV',
            'nama_jabatan' => 'Supervisor',
        ])->assertStatus(201)->assertJsonPath('data.status_jabatan', 'Aktif');

        $this->postJson('/api/work-locations', [
            'nama_lokasi' => 'Cabang Baru',
            'latitude' => -6.554403,
            'longitude' => 107.418562,
            'radius_meter' => 150,
        ])->assertStatus(201)->assertJsonPath('data.status_lokasi', 'Aktif');

        // 2. Serialisasi tanggal_masuk Employee konsisten format Y-m-d
        $this->postJson('/api/employees', [
            'employee_code' => 'EMP-DATE-01',
            'nama_karyawan' => 'Uji Format Tanggal',
            'tanggal_masuk' => '2025-05-17',
        ])->assertStatus(201)->assertJsonPath('data.tanggal_masuk', '2025-05-17');

        // 3. OvertimeController: catatan_hr, catatan_admin (kompatibilitas), & prioritas catatan_hr saat keduanya dikirim
        $att1 = Attendance::create([
            'id_employee' => $this->regulerEmp->id_employee,
            'id_location' => $this->location->id_location,
            'tanggal_presensi' => '2026-10-01',
            'status_kehadiran' => 'Hadir',
        ]);
        $att2 = Attendance::create([
            'id_employee' => $this->regulerEmp->id_employee,
            'id_location' => $this->location->id_location,
            'tanggal_presensi' => '2026-10-02',
            'status_kehadiran' => 'Hadir',
        ]);
        $att3 = Attendance::create([
            'id_employee' => $this->regulerEmp->id_employee,
            'id_location' => $this->location->id_location,
            'tanggal_presensi' => '2026-10-03',
            'status_kehadiran' => 'Hadir',
        ]);

        $ot1 = \App\Models\OvertimeRecord::create(['id_attendance' => $att1->id_attendance, 'durasi_potensi_menit' => 60, 'status_overtime' => 'Menunggu']);
        $ot2 = \App\Models\OvertimeRecord::create(['id_attendance' => $att2->id_attendance, 'durasi_potensi_menit' => 60, 'status_overtime' => 'Menunggu']);
        $ot3 = \App\Models\OvertimeRecord::create(['id_attendance' => $att3->id_attendance, 'durasi_potensi_menit' => 60, 'status_overtime' => 'Menunggu']);

        Sanctum::actingAs($this->hr);
        // Pakai catatan_hr saja
        $this->postJson("/api/overtimes/{$ot1->id_overtime}/approve", [
            'durasi_disetujui_menit' => 45,
            'catatan_hr' => 'Disetujui via catatan_hr',
        ])->assertStatus(200)->assertJsonPath('data.catatan_admin', 'Disetujui via catatan_hr');

        // Pakai catatan_admin saja (kompatibilitas klien lama)
        $this->postJson("/api/overtimes/{$ot2->id_overtime}/reject", [
            'catatan_admin' => 'Ditolak via catatan_admin lama',
        ])->assertStatus(200)->assertJsonPath('data.catatan_admin', 'Ditolak via catatan_admin lama');

        // Kirim keduanya sekaligus -> catatan_hr diprioritaskan
        $this->postJson("/api/overtimes/{$ot3->id_overtime}/approve", [
            'durasi_disetujui_menit' => 30,
            'catatan_hr' => 'Prioritas HR menang',
            'catatan_admin' => 'Fallback admin',
        ])->assertStatus(200)->assertJsonPath('data.catatan_admin', 'Prioritas HR menang');

        // 4. Ukuran PDF teroptimasi jauh di bawah 100 KB (sebelumnya ~879 KB)
        $attPdf = $this->get('/api/reports/attendances/export?format=pdf&bulan=10&tahun=2026');
        $attPdf->assertStatus(200);
        $this->assertStringStartsWith('%PDF-', $attPdf->getContent());
        $this->assertLessThan(100000, strlen($attPdf->getContent()));
    }

    protected function createFullTestSchema(): void
    {
        Schema::create('departments', function (Blueprint $table) {
            $table->id('id_department');
            $table->string('kode_departemen', 30)->unique();
            $table->string('nama_departemen', 100)->unique();
            $table->text('deskripsi')->nullable();
            $table->string('status_departemen', 20)->default('Aktif');
            $table->timestamps();
        });

        Schema::create('positions', function (Blueprint $table) {
            $table->id('id_position');
            $table->string('kode_jabatan', 30)->unique();
            $table->string('nama_jabatan', 100)->unique();
            $table->string('level_jabatan', 50)->nullable();
            $table->text('deskripsi')->nullable();
            $table->string('status_jabatan', 20)->default('Aktif');
            $table->timestamps();
        });

        Schema::create('employees', function (Blueprint $table) {
            $table->id('id_employee');
            $table->string('employee_code', 30)->unique();
            $table->string('nama_karyawan', 100);
            $table->string('jenis_kelamin', 1)->nullable();
            $table->text('alamat')->nullable();
            $table->string('no_telepon', 20)->nullable();
            $table->string('unit_kerja', 100)->nullable();
            $table->unsignedBigInteger('id_department')->nullable();
            $table->unsignedBigInteger('id_position')->nullable();
            $table->date('tanggal_masuk')->nullable();
            $table->string('status_karyawan', 20)->default('Aktif');
            $table->timestamps();
        });

        Schema::create('users', function (Blueprint $table) {
            $table->id('id_user');
            $table->unsignedBigInteger('id_employee')->nullable()->unique();
            $table->string('username', 50)->unique();
            $table->string('password');
            $table->string('role', 20)->default('karyawan');
            $table->string('status_user', 20)->default('Aktif');
            $table->timestamps();
        });

        Schema::create('personal_access_tokens', function (Blueprint $table) {
            $table->id();
            $table->morphs('tokenable');
            $table->text('name');
            $table->string('token', 64)->unique();
            $table->text('abilities')->nullable();
            $table->timestamp('last_used_at')->nullable();
            $table->timestamp('expires_at')->nullable();
            $table->timestamps();
        });

        Schema::create('work_locations', function (Blueprint $table) {
            $table->id('id_location');
            $table->string('nama_lokasi', 100);
            $table->text('alamat')->nullable();
            $table->decimal('latitude', 10, 7);
            $table->decimal('longitude', 10, 7);
            $table->unsignedInteger('radius_meter')->default(100);
            $table->string('status_lokasi', 20)->default('Aktif');
            $table->timestamps();
        });

        Schema::create('work_schedules', function (Blueprint $table) {
            $table->id('id_schedule');
            $table->string('nama_jadwal', 100);
            $table->string('tipe_jadwal', 20)->default('reguler');
            $table->time('jam_masuk')->default('08:00:00');
            $table->time('jam_pulang')->default('17:00:00');
            $table->unsignedInteger('toleransi_menit')->default(15);
            $table->json('hari_kerja');
            $table->string('status_jadwal', 20)->default('Aktif');
            $table->timestamps();
        });

        Schema::create('employee_work_schedules', function (Blueprint $table) {
            $table->id();
            $table->unsignedBigInteger('id_employee');
            $table->unsignedBigInteger('id_schedule');
            $table->date('berlaku_mulai');
            $table->date('berlaku_sampai')->nullable();
            $table->timestamps();
        });

        Schema::create('holidays', function (Blueprint $table) {
            $table->id('id_holiday');
            $table->date('tanggal');
            $table->string('nama_libur', 150);
            $table->string('jenis_libur', 30)->default('Nasional');
            $table->string('berlaku_untuk', 30)->default('reguler');
            $table->unsignedBigInteger('id_department')->nullable();
            $table->string('status_libur', 20)->default('Aktif');
            $table->text('keterangan')->nullable();
            $table->timestamps();
        });

        Schema::create('employee_day_offs', function (Blueprint $table) {
            $table->id('id_day_off');
            $table->unsignedBigInteger('id_employee');
            $table->date('tanggal');
            $table->string('tipe_override', 20)->default('OFF');
            $table->string('alasan', 255)->nullable();
            $table->unsignedBigInteger('created_by')->nullable();
            $table->timestamps();
            $table->unique(['id_employee', 'tanggal']);
        });

        Schema::create('attendances', function (Blueprint $table) {
            $table->id('id_attendance');
            $table->unsignedBigInteger('id_employee');
            $table->unsignedBigInteger('id_location')->nullable();
            $table->date('tanggal_presensi');
            $table->dateTime('waktu_masuk')->nullable();
            $table->decimal('latitude_masuk', 10, 7)->nullable();
            $table->decimal('longitude_masuk', 10, 7)->nullable();
            $table->decimal('jarak_masuk_meter', 10, 2)->nullable();
            $table->dateTime('waktu_pulang')->nullable();
            $table->decimal('latitude_pulang', 10, 7)->nullable();
            $table->decimal('longitude_pulang', 10, 7)->nullable();
            $table->string('status_kehadiran', 20)->default('Hadir');
            $table->decimal('durasi_jam_kerja', 5, 2)->nullable();
            $table->text('keterangan')->nullable();
            $table->timestamps();
            $table->unique(['id_employee', 'tanggal_presensi']);
        });

        Schema::create('overtime_records', function (Blueprint $table) {
            $table->id('id_overtime');
            $table->unsignedBigInteger('id_attendance')->unique();
            $table->dateTime('waktu_mulai_potensi')->nullable();
            $table->dateTime('waktu_selesai_potensi')->nullable();
            $table->unsignedInteger('durasi_potensi_menit')->default(0);
            $table->unsignedInteger('durasi_disetujui_menit')->default(0);
            $table->string('status_overtime', 20)->default('Menunggu');
            $table->unsignedBigInteger('id_approver')->nullable();
            $table->text('catatan_admin')->nullable();
            $table->timestamps();
        });

        Schema::create('leave_requests', function (Blueprint $table) {
            $table->id('id_leave_request');
            $table->unsignedBigInteger('id_employee');
            $table->string('jenis_pengajuan', 20);
            $table->date('tanggal_mulai');
            $table->date('tanggal_selesai');
            $table->unsignedInteger('jumlah_hari')->default(1);
            $table->text('alasan');
            $table->string('lampiran_path', 255)->nullable();
            $table->string('status_pengajuan', 20)->default('Menunggu');
            $table->unsignedBigInteger('id_verifier')->nullable();
            $table->dateTime('verified_at')->nullable();
            $table->text('catatan_hr')->nullable();
            $table->timestamps();
        });

        Schema::create('attendance_summaries', function (Blueprint $table) {
            $table->id('id_summary');
            $table->unsignedBigInteger('id_employee');
            $table->date('tanggal_mulai');
            $table->date('tanggal_selesai');
            $table->unsignedInteger('jumlah_kehadiran')->nullable();
            $table->unsignedInteger('jumlah_keterlambatan')->default(0);
            $table->unsignedInteger('jumlah_izin')->nullable();
            $table->unsignedInteger('jumlah_sakit')->nullable();
            $table->decimal('durasi_jam_kerja', 10, 2)->default(0.00);
            $table->unsignedInteger('jumlah_alpha')->default(0);
            $table->unsignedInteger('hari_kerja_terverifikasi')->nullable();
            $table->decimal('persentase_kehadiran', 6, 2)->nullable();
            $table->string('kelas_aktual', 30)->nullable();
            $table->timestamps();
            $table->unique(['id_employee', 'tanggal_mulai', 'tanggal_selesai']);
        });

        Schema::create('classification_results', function (Blueprint $table) {
            $table->id('id_classification');
            $table->unsignedBigInteger('id_summary')->unique();
            $table->string('kelas_prediksi', 30);
            $table->decimal('probabilitas_tertinggi', 10, 8)->nullable();
            $table->json('skor_log_posterior')->nullable();
            $table->string('metode', 50)->default('Gaussian Naive Bayes');
            $table->string('model_version', 50)->nullable();
            $table->dateTime('tanggal_klasifikasi')->nullable();
            $table->timestamps();
        });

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
        });
    }

    protected function seedFixtures(): void
    {
        $this->deptRgs = Department::create([
            'kode_departemen' => 'RGS',
            'nama_departemen' => 'Reguler Umum',
            'status_departemen' => 'Aktif',
        ]);

        $this->deptPsf = Department::create([
            'kode_departemen' => 'PSF',
            'nama_departemen' => 'Produksi Shift PSF',
            'status_departemen' => 'Aktif',
        ]);

        $this->posStaff = Position::create([
            'kode_jabatan' => 'STF',
            'nama_jabatan' => 'Staff Operasional',
            'status_jabatan' => 'Aktif',
        ]);

        $this->regulerEmp = Employee::create([
            'employee_code' => 'RGS001',
            'nama_karyawan' => 'Karyawan Reguler',
            'unit_kerja' => 'Reguler Umum',
            'id_department' => $this->deptRgs->id_department,
            'id_position' => $this->posStaff->id_position,
            'status_karyawan' => 'Aktif',
        ]);

        $this->shiftEmp = Employee::create([
            'employee_code' => 'PSF001',
            'nama_karyawan' => 'Karyawan Shift PSF',
            'unit_kerja' => 'Produksi Shift PSF',
            'id_department' => $this->deptPsf->id_department,
            'id_position' => $this->posStaff->id_position,
            'status_karyawan' => 'Aktif',
        ]);

        $this->admin = User::create([
            'username' => 'admin_sys',
            'password' => Hash::make('password123'),
            'role' => 'admin',
            'status_user' => 'Aktif',
        ]);

        $this->hr = User::create([
            'username' => 'hr_sys',
            'password' => Hash::make('password123'),
            'role' => 'hr',
            'status_user' => 'Aktif',
        ]);

        $this->regulerUser = User::create([
            'id_employee' => $this->regulerEmp->id_employee,
            'username' => 'karyawan_rgs',
            'password' => Hash::make('password123'),
            'role' => 'karyawan',
            'status_user' => 'Aktif',
        ]);

        $this->shiftUser = User::create([
            'id_employee' => $this->shiftEmp->id_employee,
            'username' => 'karyawan_psf',
            'password' => Hash::make('password123'),
            'role' => 'karyawan',
            'status_user' => 'Aktif',
        ]);

        $this->location = WorkLocation::create([
            'nama_lokasi' => 'Kantor PT PRJ',
            'latitude' => -6.554403,
            'longitude' => 107.418562,
            'radius_meter' => 100,
            'status_lokasi' => 'Aktif',
        ]);

        $this->regulerSchedule = WorkSchedule::create([
            'nama_jadwal' => 'Reguler 6 Hari (RGS)',
            'tipe_jadwal' => 'reguler',
            'jam_masuk' => '08:00:00',
            'jam_pulang' => '17:00:00',
            'toleransi_menit' => 15,
            'hari_kerja' => ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'],
            'status_jadwal' => 'Aktif',
        ]);

        $this->shiftSchedule = WorkSchedule::create([
            'nama_jadwal' => 'Shift PSF',
            'tipe_jadwal' => 'shift',
            'jam_masuk' => '07:00:00',
            'jam_pulang' => '15:00:00',
            'toleransi_menit' => 15,
            'hari_kerja' => ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'],
            'status_jadwal' => 'Aktif',
        ]);

        DB::table('employee_work_schedules')->insert([
            [
                'id_employee' => $this->regulerEmp->id_employee,
                'id_schedule' => $this->regulerSchedule->id_schedule,
                'berlaku_mulai' => '2026-10-01',
                'berlaku_sampai' => null,
                'created_at' => now(),
                'updated_at' => now(),
            ],
            [
                'id_employee' => $this->shiftEmp->id_employee,
                'id_schedule' => $this->shiftSchedule->id_schedule,
                'berlaku_mulai' => '2026-10-01',
                'berlaku_sampai' => null,
                'created_at' => now(),
                'updated_at' => now(),
            ],
        ]);
    }
}
