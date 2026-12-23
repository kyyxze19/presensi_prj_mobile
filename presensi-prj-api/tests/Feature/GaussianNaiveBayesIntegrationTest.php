<?php

namespace Tests\Feature;

use App\Models\Attendance;
use App\Models\AttendanceSummary;
use App\Models\Employee;
use App\Models\OvertimeRecord;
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

class GaussianNaiveBayesIntegrationTest extends TestCase
{
    protected User $admin;
    protected User $hr;
    protected User $employeeUser;
    protected User $otherEmployeeUser;
    protected Employee $employee;
    protected Employee $otherEmployee;
    protected WorkLocation $location;
    protected WorkSchedule $schedule;

    protected function setUp(): void
    {
        parent::setUp();

        // Pengaman keras: pengujian ini HANYA boleh berjalan pada SQLite in-memory agar tidak menyentuh MySQL produksi.
        $this->assertSame('sqlite', DB::getDriverName(), 'Pengujian wajib berjalan pada koneksi SQLite in-memory.');

        $this->createIsolatedTestSchema();
        $this->seedMinimalFixtures();
    }

    protected function tearDown(): void
    {
        Carbon::setTestNow();
        parent::tearDown();
    }

    public function test_classify_endpoint_enforces_three_actor_rbac(): void
    {
        // 1. Tanpa token -> 401
        $this->postJson('/api/classifications/classify', [
            'id_employee' => $this->employee->id_employee,
            'periode' => '2026-10',
        ])->assertStatus(401);

        // 2. Role karyawan -> 403
        Sanctum::actingAs($this->employeeUser);
        $this->postJson('/api/classifications/classify', [
            'id_employee' => $this->employee->id_employee,
            'periode' => '2026-10',
        ])->assertStatus(403);
        $this->getJson('/api/classifications/evaluation')->assertStatus(403);

        // 3. Role admin (read-only operasional HR) -> 403 pada classify, 200 pada evaluation & index
        Sanctum::actingAs($this->admin);
        $this->postJson('/api/classifications/classify', [
            'id_employee' => $this->employee->id_employee,
            'periode' => '2026-10',
        ])->assertStatus(403);
        $this->getJson('/api/classifications/evaluation')->assertStatus(200);
        $this->getJson('/api/classifications')->assertStatus(200);
    }

    public function test_classify_rejects_unknown_employee(): void
    {
        Sanctum::actingAs($this->hr);

        $response = $this->postJson('/api/classifications/classify', [
            'id_employee' => 999999,
            'periode' => '2026-10',
        ]);

        $response->assertStatus(422)
            ->assertJsonValidationErrors(['id_employee']);
    }

    public function test_classify_rejects_unfinished_current_and_future_period(): void
    {
        Carbon::setTestNow(Carbon::create(2026, 12, 22, 10, 0, 0, 'Asia/Jakarta'));
        Sanctum::actingAs($this->hr);

        $currentSummary = AttendanceSummary::create([
            'id_employee' => $this->employee->id_employee,
            'tanggal_mulai' => '2026-12-01',
            'tanggal_selesai' => '2026-12-31',
            'jumlah_kehadiran' => 15,
            'jumlah_keterlambatan' => 0,
            'jumlah_izin' => 0,
            'jumlah_sakit' => 0,
            'durasi_jam_kerja' => 120.0,
            'jumlah_alpha' => 0,
            'hari_kerja_terverifikasi' => 23,
            'persentase_kehadiran' => 65.22,
        ]);

        $this->postJson('/api/classifications/classify', [
            'id_employee' => $this->employee->id_employee,
            'periode' => '2026-12',
        ])->assertStatus(422)
            ->assertJsonFragment(['periode' => '2026-12']);

        $this->postJson('/api/classifications/classify', [
            'id_summary' => $currentSummary->id_summary,
        ])->assertStatus(422);

        $this->postJson('/api/classifications/classify', [
            'id_employee' => $this->employee->id_employee,
            'bulan' => 1,
            'tahun' => 2027,
        ])->assertStatus(422);

        $this->assertDatabaseCount('classification_results', 0);
    }

    public function test_classify_rejects_summary_with_null_features_without_coercing_to_zero(): void
    {
        Carbon::setTestNow(Carbon::create(2026, 12, 22, 10, 0, 0, 'Asia/Jakarta'));
        Sanctum::actingAs($this->hr);

        $incompleteSummary = AttendanceSummary::create([
            'id_employee' => $this->employee->id_employee,
            'tanggal_mulai' => '2026-11-01',
            'tanggal_selesai' => '2026-11-30',
            'jumlah_kehadiran' => 22,
            'jumlah_keterlambatan' => 0,
            'jumlah_izin' => null,
            'jumlah_sakit' => null,
            'durasi_jam_kerja' => 176.0,
            'jumlah_alpha' => 0,
            'hari_kerja_terverifikasi' => 24,
            'persentase_kehadiran' => 91.67,
        ]);

        $response = $this->postJson('/api/classifications/classify', [
            'id_employee' => $this->employee->id_employee,
            'periode' => '2026-11',
        ]);

        $response->assertStatus(422)
            ->assertJsonPath('id_summary', $incompleteSummary->id_summary)
            ->assertJsonPath('missing_features', ['Jumlah Izin', 'Jumlah Sakit']);

        $this->assertDatabaseCount('classification_results', 0);
    }

    public function test_classify_persists_result_and_updates_without_duplication_on_reclassification(): void
    {
        Carbon::setTestNow(Carbon::create(2026, 12, 22, 10, 0, 0, 'Asia/Jakarta'));
        Sanctum::actingAs($this->hr);

        $summary = AttendanceSummary::create([
            'id_employee' => $this->employee->id_employee,
            'tanggal_mulai' => '2026-10-01',
            'tanggal_selesai' => '2026-10-31',
            'jumlah_kehadiran' => 24,
            'jumlah_keterlambatan' => 2,
            'jumlah_izin' => 1,
            'jumlah_sakit' => 0,
            'durasi_jam_kerja' => 192.0,
            'jumlah_alpha' => 0,
            'hari_kerja_terverifikasi' => 25,
            'persentase_kehadiran' => 96.0,
        ]);

        // Klasifikasi pertama oleh HR: pastikan jumlah_keterlambatan (2) TIDAK ditambahkan ke Jumlah Kehadiran (tetap 24)
        $response1 = $this->postJson('/api/classifications/classify', [
            'id_employee' => $this->employee->id_employee,
            'periode' => '2026-10',
        ]);

        $response1->assertStatus(200)
            ->assertJsonPath('kelas_prediksi', 'Disiplin')
            ->assertJsonPath('model_version', 'prototype-1.0')
            ->assertJsonPath('periode', '2026-10')
            ->assertJsonPath('features_used.Jumlah Kehadiran', 24)
            ->assertJsonPath('features_used.Jumlah Izin', 1)
            ->assertJsonPath('features_used.Jumlah Sakit', 0)
            ->assertJsonPath('features_used.Hari Kerja Terverifikasi', 25)
            ->assertJsonPath('features_used.Persentase Kehadiran', 96);

        $this->assertDatabaseCount('classification_results', 1);
        $firstId = $response1->json('data.id_classification');

        // Klasifikasi ulang karyawan & periode yang sama -> memperbarui tanpa duplikasi
        $summary->update([
            'jumlah_kehadiran' => 20,
            'jumlah_keterlambatan' => 0,
            'jumlah_izin' => 0,
            'jumlah_sakit' => 1,
            'hari_kerja_terverifikasi' => 24,
            'persentase_kehadiran' => 83.33,
        ]);

        $response2 = $this->postJson('/api/classifications/classify', [
            'id_employee' => $this->employee->id_employee,
            'bulan' => 10,
            'tahun' => 2026,
        ]);

        $response2->assertStatus(200)
            ->assertJsonPath('kelas_prediksi', 'Tidak Disiplin')
            ->assertJsonPath('data.id_classification', $firstId);

        $this->assertDatabaseCount('classification_results', 1);

        // Karyawan pemilik dapat melihat hasilnya, karyawan lain ditolak (403)
        Sanctum::actingAs($this->employeeUser);
        $this->getJson('/api/classifications/' . $firstId)
            ->assertStatus(200)
            ->assertJsonPath('data.model_version', 'prototype-1.0');

        Sanctum::actingAs($this->otherEmployeeUser);
        $this->getJson('/api/classifications/' . $firstId)->assertStatus(403);

        // Admin & HR dapat melihat evaluasi prototipe
        Sanctum::actingAs($this->admin);
        $this->getJson('/api/classifications/evaluation')
            ->assertStatus(200)
            ->assertJsonPath('status', 'PROTOTIPE - EVALUASI HOLDOUT BELUM VALID')
            ->assertJsonPath('model_info.model_version', 'prototype-1.0')
            ->assertJsonPath('evaluation', null);
    }

    public function test_existing_login_gps_attendance_overtime_and_summary_features_remain_functional(): void
    {
        // 1. Login
        $loginRes = $this->postJson('/api/login', [
            'username' => 'karyawan01',
            'password' => 'secret123',
        ]);
        $loginRes->assertStatus(200)->assertJsonStructure(['token', 'user']);

        // 2. GPS Locations & Validation
        Sanctum::actingAs($this->employeeUser);
        $this->getJson('/api/work-locations')
            ->assertStatus(200)
            ->assertJsonCount(1, 'data');

        $this->postJson('/api/locations/validate', [
            'id_location' => $this->location->id_location,
            'latitude' => -6.554403,
            'longitude' => 107.418562,
        ])->assertStatus(200)->assertJsonPath('dalam_radius', true);

        // 3. Check-in (Senin, 19 Oktober 2026 08:05 WIB -> Hadir, dalam toleransi 15 menit)
        Carbon::setTestNow(Carbon::create(2026, 10, 19, 8, 5, 0, 'Asia/Jakarta'));
        $this->postJson('/api/attendances/check-in', [
            'id_location' => $this->location->id_location,
            'latitude' => -6.554403,
            'longitude' => 107.418562,
        ])->assertStatus(201)->assertJsonPath('data.status_kehadiran', 'Hadir');

        $this->getJson('/api/attendances/today')
            ->assertStatus(200)
            ->assertJsonPath('has_attendance', true);

        // 4. Check-out (18:00 WIB -> melewati jam pulang 17:00 WIB -> memicu potensi lembur 60 menit)
        Carbon::setTestNow(Carbon::create(2026, 10, 19, 18, 0, 0, 'Asia/Jakarta'));
        $this->postJson('/api/attendances/check-out', [
            'id_location' => $this->location->id_location,
            'latitude' => -6.554403,
            'longitude' => 107.418562,
        ])->assertStatus(200);

        $overtime = OvertimeRecord::first();
        $this->assertNotNull($overtime);
        $this->assertSame(60, $overtime->durasi_potensi_menit);

        // 5. Overtime: Admin hanya read-only (403 saat approve), HR dapat approve
        Sanctum::actingAs($this->admin);
        $this->getJson('/api/overtimes')->assertStatus(200)->assertJsonPath('summary.total_records', 1);
        $this->postJson('/api/overtimes/' . $overtime->id_overtime . '/approve', [
            'durasi_disetujui_menit' => 60,
        ])->assertStatus(403);

        Sanctum::actingAs($this->hr);
        $this->postJson('/api/overtimes/' . $overtime->id_overtime . '/approve', [
            'durasi_disetujui_menit' => 60,
            'catatan_admin' => 'Disetujui HR',
        ])->assertStatus(200)->assertJsonPath('data.status_overtime', 'Disetujui');

        // Tambahkan 1 presensi Terlambat pada 20 Oktober 2026 (jumlah_keterlambatan TIDAK ditambahkan ke persentase_kehadiran)
        Attendance::create([
            'id_employee' => $this->employee->id_employee,
            'id_location' => $this->location->id_location,
            'tanggal_presensi' => '2026-10-20',
            'waktu_masuk' => Carbon::create(2026, 10, 20, 8, 30, 0, 'Asia/Jakarta')->setTimezone('UTC'),
            'waktu_pulang' => Carbon::create(2026, 10, 20, 17, 0, 0, 'Asia/Jakarta')->setTimezone('UTC'),
            'status_kehadiran' => 'Terlambat',
            'durasi_jam_kerja' => 8.5,
        ]);

        // 6. Attendance summary recalculate oleh HR (Admin 403)
        Carbon::setTestNow(Carbon::create(2026, 12, 22, 10, 0, 0, 'Asia/Jakarta'));
        Sanctum::actingAs($this->admin);
        $this->postJson('/api/attendance-summaries/recalculate', [
            'bulan' => 10,
            'tahun' => 2026,
            'id_employee' => $this->employee->id_employee,
        ])->assertStatus(403);

        Sanctum::actingAs($this->hr);
        $summaryRes = $this->postJson('/api/attendance-summaries/recalculate', [
            'bulan' => 10,
            'tahun' => 2026,
            'id_employee' => $this->employee->id_employee,
        ]);

        // 1 Hadir + 1 Terlambat dari 22 hari kerja -> persentase_kehadiran wajib (1/22)*100 = 4.55 (BUKAN 2/22 = 9.09)
        $summaryRes->assertStatus(200)
            ->assertJsonPath('data.jumlah_kehadiran', 1)
            ->assertJsonPath('data.jumlah_keterlambatan', 1)
            ->assertJsonPath('data.hari_kerja_terverifikasi', 22);

        $this->assertEqualsWithDelta(4.55, (float) $summaryRes->json('data.persentase_kehadiran'), 0.01);

        // Karyawan tanpa jadwal kerja -> hari_kerja_terverifikasi & persentase_kehadiran tetap NULL (bukan 0)
        $noScheduleSummaryRes = $this->postJson('/api/attendance-summaries/recalculate', [
            'bulan' => 10,
            'tahun' => 2026,
            'id_employee' => $this->otherEmployee->id_employee,
        ]);

        $noScheduleSummaryRes->assertStatus(200)
            ->assertJsonPath('data.hari_kerja_terverifikasi', null)
            ->assertJsonPath('data.persentase_kehadiran', null);
    }

    protected function createIsolatedTestSchema(): void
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

    protected function seedMinimalFixtures(): void
    {
        $this->employee = Employee::create([
            'employee_code' => 'EMP-TEST-01',
            'nama_karyawan' => 'Karyawan Uji Satu',
            'status_karyawan' => 'Aktif',
        ]);

        $this->otherEmployee = Employee::create([
            'employee_code' => 'EMP-TEST-02',
            'nama_karyawan' => 'Karyawan Uji Dua',
            'status_karyawan' => 'Aktif',
        ]);

        $this->admin = User::create([
            'id_employee' => null,
            'username' => 'admin_test',
            'password' => Hash::make('secret123'),
            'role' => 'admin',
            'status_user' => 'Aktif',
        ]);

        $this->hr = User::create([
            'id_employee' => null,
            'username' => 'hr_test',
            'password' => Hash::make('secret123'),
            'role' => 'hr',
            'status_user' => 'Aktif',
        ]);

        $this->employeeUser = User::create([
            'id_employee' => $this->employee->id_employee,
            'username' => 'karyawan01',
            'password' => Hash::make('secret123'),
            'role' => 'karyawan',
            'status_user' => 'Aktif',
        ]);

        $this->otherEmployeeUser = User::create([
            'id_employee' => $this->otherEmployee->id_employee,
            'username' => 'karyawan02',
            'password' => Hash::make('secret123'),
            'role' => 'karyawan',
            'status_user' => 'Aktif',
        ]);

        $this->location = WorkLocation::create([
            'nama_lokasi' => 'Kantor Uji',
            'latitude' => -6.554403,
            'longitude' => 107.418562,
            'radius_meter' => 100,
            'status_lokasi' => 'Aktif',
        ]);

        $this->schedule = WorkSchedule::create([
            'nama_jadwal' => 'Reguler',
            'tipe_jadwal' => 'reguler',
            'jam_masuk' => '08:00:00',
            'jam_pulang' => '17:00:00',
            'toleransi_menit' => 15,
            'hari_kerja' => ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat'],
            'status_jadwal' => 'Aktif',
        ]);

        DB::table('employee_work_schedules')->insert([
            'id_employee' => $this->employee->id_employee,
            'id_schedule' => $this->schedule->id_schedule,
            'berlaku_mulai' => '2026-10-01',
            'berlaku_sampai' => null,
            'created_at' => now(),
            'updated_at' => now(),
        ]);
    }
}
