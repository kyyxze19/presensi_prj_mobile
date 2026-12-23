import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/models/employee_work_schedule_model.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/models/work_schedule_model.dart';
import 'package:presensi_prj_mobile/screens/admin/admin_employee_work_schedules_screen.dart';
import 'package:presensi_prj_mobile/screens/admin/admin_work_schedules_screen.dart';
import 'package:presensi_prj_mobile/screens/admin/employee_work_schedule_form_screen.dart';
import 'package:presensi_prj_mobile/screens/admin/work_schedule_form_screen.dart';
import 'package:presensi_prj_mobile/screens/shells/admin_shell.dart';
import 'package:presensi_prj_mobile/services/admin/admin_employee_service.dart';
import 'package:presensi_prj_mobile/services/admin/admin_schedule_service.dart';
import 'package:presensi_prj_mobile/services/attendance_service.dart';
import 'package:presensi_prj_mobile/services/token_storage_service.dart';

class _InMemoryTokenStorage extends TokenStorageService {
  String? _token;
  _InMemoryTokenStorage({String? initialToken}) : _token = initialToken;

  @override
  Future<String?> getToken() async => _token;

  @override
  Future<void> saveToken(String token) async => _token = token;

  @override
  Future<void> deleteToken() async => _token = null;
}

const _adminUser = UserModel(
  idUser: 1,
  username: 'admin_prj',
  role: 'admin',
  statusUser: 'Aktif',
);

const _hrUser = UserModel(
  idUser: 2,
  username: 'hr_sari',
  role: 'hr',
  statusUser: 'Aktif',
);

const _karyawanUser = UserModel(
  idUser: 5,
  idEmployee: 12,
  username: 'budi_karyawan',
  role: 'karyawan',
  statusUser: 'Aktif',
);

Map<String, dynamic> _scheduleJson({
  int id = 1,
  String nama = 'Reguler Kantor',
  String tipe = 'reguler',
  String jamMasuk = '08:00:00',
  String jamPulang = '17:00:00',
  int toleransi = 15,
  List<String> hariKerja = const ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat'],
  String status = 'Aktif',
}) {
  return {
    'id_schedule': id,
    'nama_jadwal': nama,
    'tipe_jadwal': tipe,
    'jam_masuk': jamMasuk,
    'jam_pulang': jamPulang,
    'toleransi_menit': toleransi,
    'hari_kerja': hariKerja,
    'status_jadwal': status,
  };
}

Map<String, dynamic> _employeeJson({
  int id = 10,
  String code = 'EMP010',
  String nama = 'Budi Santoso',
}) {
  return {
    'id_employee': id,
    'employee_code': code,
    'nama_karyawan': nama,
    'status_karyawan': 'Aktif',
  };
}

Map<String, dynamic> _assignmentJson({
  int id = 101,
  int idEmployee = 10,
  int idSchedule = 1,
  String berlakuMulai = '2026-01-01',
  String? berlakuSampai = '2026-12-31',
  Map<String, dynamic>? employee,
  Map<String, dynamic>? workSchedule,
}) {
  return {
    'id': id,
    'id_employee': idEmployee,
    'id_schedule': idSchedule,
    'berlaku_mulai': berlakuMulai,
    'berlaku_sampai': berlakuSampai,
    'employee': employee ?? _employeeJson(id: idEmployee),
    'work_schedule': workSchedule ?? _scheduleJson(id: idSchedule),
  };
}

Map<String, dynamic> _wrappedPage(
  List<Map<String, dynamic>> rows, {
  int currentPage = 1,
  int lastPage = 1,
  int perPage = 15,
  int? total,
}) {
  return {
    'message': 'Data berhasil diambil.',
    'data': {
      'current_page': currentPage,
      'last_page': lastPage,
      'per_page': perPage,
      'total': total ?? rows.length,
      'data': rows,
    },
  };
}

Map<String, dynamic> _rootEmployeesPage(List<Map<String, dynamic>> rows) {
  return {
    'current_page': 1,
    'last_page': 1,
    'per_page': 100,
    'total': rows.length,
    'data': rows,
  };
}

void main() {
  group('Tahap 6E.6 — Parsing Model & Validasi Jadwal Kerja', () {
    test(
      'Parsing WorkScheduleModel lengkap beserta isActive & weeklyOffDays',
      () {
        final model = WorkScheduleModel.fromJson(
          _scheduleJson(
            id: 3,
            nama: 'Shift Malam',
            tipe: 'shift',
            jamMasuk: '22:00:00',
            jamPulang: '06:00:00',
            toleransi: 10,
            hariKerja: ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat'],
            status: 'Tidak Aktif',
          ),
        );

        expect(model.idSchedule, 3);
        expect(model.namaJadwal, 'Shift Malam');
        expect(model.tipeJadwal, 'shift');
        expect(model.tipeJadwalLabel, 'Shift');
        expect(model.jamMasuk, '22:00:00');
        expect(model.jamPulang, '06:00:00');
        expect(model.formattedJamKerja, '22:00 - 06:00 WIB');
        expect(model.toleransiMenit, 10);
        expect(model.hariKerja, ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat']);
        expect(model.weeklyOffDays, ['Sabtu', 'Minggu']);
        expect(model.isActive, isFalse);
      },
    );

    test(
      'WorkScheduleValidator: konversi TimeOfDay ke HH:mm:ss & batas validasi',
      () {
        expect(
          WorkScheduleValidator.formatTimeOfDayToHms(
            const TimeOfDay(hour: 8, minute: 5),
          ),
          '08:05:00',
        );
        expect(
          WorkScheduleValidator.formatTimeOfDayToHms(
            const TimeOfDay(hour: 22, minute: 30),
          ),
          '22:30:00',
        );

        expect(
          WorkScheduleValidator.validateHmsTime(
            '08:00:00',
            fieldLabel: 'Jam masuk',
          ),
          isNull,
        );
        expect(
          WorkScheduleValidator.validateHmsTime(
            '08:00',
            fieldLabel: 'Jam masuk',
          ),
          isNotNull,
        );
        expect(WorkScheduleValidator.validateToleransiMenit('0'), isNull);
        expect(WorkScheduleValidator.validateToleransiMenit('180'), isNull);
        expect(WorkScheduleValidator.validateToleransiMenit('181'), isNotNull);
        expect(WorkScheduleValidator.validateToleransiMenit('-1'), isNotNull);
        expect(WorkScheduleValidator.validateHariKerja(const []), isNotNull);
        expect(WorkScheduleValidator.validateHariKerja(['Senin']), isNull);
        expect(WorkScheduleValidator.validateNamaJadwal('A' * 101), isNotNull);
      },
    );

    test('Parsing EmployeeWorkScheduleModel & validasi rentang tanggal', () {
      final model = EmployeeWorkScheduleModel.fromJson(
        _assignmentJson(
          id: 55,
          idEmployee: 10,
          idSchedule: 2,
          berlakuMulai: '2026-02-01',
          berlakuSampai: null,
          workSchedule: _scheduleJson(id: 2, nama: 'Shift Pagi'),
        ),
      );

      expect(model.id, 55);
      expect(model.idEmployee, 10);
      expect(model.idSchedule, 2);
      expect(model.employeeDisplayLabel, 'Budi Santoso (EMP010)');
      expect(model.scheduleDisplayName, 'Shift Pagi');
      expect(model.formattedRange, '2026-02-01 s.d. Seterusnya');

      expect(EmployeeWorkScheduleValidator.validateEmployeeId(null), isNotNull);
      expect(EmployeeWorkScheduleValidator.validateScheduleId(null), isNotNull);
      expect(
        EmployeeWorkScheduleValidator.validateBerlakuMulai('2026-03-01'),
        isNull,
      );
      expect(
        EmployeeWorkScheduleValidator.validateBerlakuSampai(
          berlakuMulai: '2026-03-10',
          berlakuSampai: '2026-03-09',
        ),
        isNotNull,
      );
      expect(
        EmployeeWorkScheduleValidator.validateBerlakuSampai(
          berlakuMulai: '2026-03-10',
          berlakuSampai: '2026-03-10',
        ),
        isNull,
      );
      expect(
        EmployeeWorkScheduleValidator.validateBerlakuSampai(
          berlakuMulai: '2026-03-10',
          berlakuSampai: '',
        ),
        isNull,
      );
    });
  });

  group('Tahap 6E.6 — AdminScheduleService (Work Schedules & Assignments)', () {
    test(
      'Fetch wrapped paginator work-schedules dengan filter tipe & status',
      () async {
        Uri? capturedUri;
        final client = MockClient((req) async {
          capturedUri = req.url;
          return http.Response(
            jsonEncode(
              _wrappedPage(
                [_scheduleJson(id: 2, nama: 'Shift Pagi', tipe: 'shift')],
                currentPage: 2,
                lastPage: 3,
                total: 35,
              ),
            ),
            200,
          );
        });

        final service = AdminScheduleService(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
          client: client,
        );

        final res = await service.fetchWorkSchedules(
          tipeJadwal: 'shift',
          statusJadwal: 'Aktif',
          page: 2,
        );

        expect(res.isSuccess, isTrue);
        expect(res.items, hasLength(1));
        expect(res.items.first.namaJadwal, 'Shift Pagi');
        expect(res.meta?.currentPage, 2);
        expect(res.meta?.lastPage, 3);
        expect(res.meta?.total, 35);
        expect(capturedUri?.queryParameters['tipe_jadwal'], 'shift');
        expect(capturedUri?.queryParameters['status_jadwal'], 'Aktif');
        expect(capturedUri?.queryParameters['page'], '2');
      },
    );

    test(
      'Create, Update, Delete WorkSchedule & deteksi constraint 422',
      () async {
        Map<String, dynamic>? createdBody;
        final client = MockClient((req) async {
          if (req.method == 'POST' &&
              req.url.path.endsWith('/work-schedules')) {
            createdBody = jsonDecode(req.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'message': 'Jadwal kerja berhasil ditambahkan.',
                'data': _scheduleJson(id: 9, nama: createdBody!['nama_jadwal']),
              }),
              201,
            );
          }
          if (req.method == 'DELETE' &&
              req.url.path.endsWith('/work-schedules/9')) {
            return http.Response(
              jsonEncode({
                'message': 'Jadwal kerja tidak dapat dihapus karena masih ditugaskan kepada karyawan.',
              }),
              422,
            );
          }
          if (req.method == 'PUT' &&
              req.url.path.endsWith('/work-schedules/9')) {
            return http.Response(
              jsonEncode({
                'message': 'Jadwal kerja berhasil diperbarui.',
                'data': _scheduleJson(id: 9, status: 'Tidak Aktif'),
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        });

        final service = AdminScheduleService(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
          client: client,
        );

        final createRes = await service.createWorkSchedule(
          namaJadwal: 'Shift Malam',
          tipeJadwal: 'shift',
          jamMasuk: '22:00:00',
          jamPulang: '06:00:00',
          toleransiMenit: 15,
          hariKerja: ['Senin', 'Selasa'],
        );
        expect(createRes.isSuccess, isTrue);
        expect(createdBody?['jam_masuk'], '22:00:00');
        expect(createdBody?['jam_pulang'], '06:00:00');
        expect(createdBody?['hari_kerja'], ['Senin', 'Selasa']);

        final delRes = await service.deleteWorkSchedule(9);
        expect(delRes.isSuccess, isFalse);
        expect(delRes.isValidationError, isTrue);
        expect(AdminScheduleService.isScheduleDeleteConstraint(delRes), isTrue);

        final updRes = await service.updateWorkSchedule(
          9,
          statusJadwal: 'Tidak Aktif',
        );
        expect(updRes.isSuccess, isTrue);
        expect(updRes.data?.isActive, isFalse);
      },
    );

    test('EmployeeWorkSchedule UPDATE tidak pernah mengirim id_employee & tangani 422 anti-overlap', () async {
      Map<String, dynamic>? putBody;
      final client = MockClient((req) async {
        if (req.method == 'PUT' &&
            req.url.path.endsWith('/employee-work-schedules/101')) {
          putBody = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'message': 'Rentang tanggal penugasan jadwal bertumpang tindih dengan jadwal karyawan yang sudah ada.',
              'errors': {
                'berlaku_mulai': [
                  'Rentang tanggal bertumpang tindih dengan jadwal aktif.',
                ],
              },
            }),
            422,
          );
        }
        if (req.method == 'GET' &&
            req.url.path.endsWith('/employee-work-schedules')) {
          return http.Response(
            jsonEncode(_wrappedPage([_assignmentJson(id: 101)])),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final service = AdminScheduleService(
        tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
        client: client,
      );

      final listRes = await service.fetchEmployeeWorkSchedules(
        idEmployee: 10,
        idSchedule: 1,
      );
      expect(listRes.isSuccess, isTrue);
      expect(listRes.items.first.employeeDisplayLabel, 'Budi Santoso (EMP010)');

      final updRes = await service.updateEmployeeWorkSchedule(
        101,
        idSchedule: 2,
        berlakuMulai: '2026-02-01',
        berlakuSampai: null,
        includeBerlakuSampai: true,
      );
      expect(updRes.isSuccess, isFalse);
      expect(updRes.isValidationError, isTrue);
      expect(updRes.message, contains('bertumpang tindih'));
      expect(putBody?.containsKey('id_employee'), isFalse);
      expect(putBody?['id_schedule'], 2);
      expect(putBody?['berlaku_mulai'], '2026-02-01');
      expect(putBody?.containsKey('berlaku_sampai'), isTrue);
      expect(putBody?['berlaku_sampai'], isNull);
    });

    test(
      'Penanganan HTTP 401, 403, 404, 500 pada AdminScheduleService',
      () async {
        for (final entry in {
          401: ApiErrorType.unauthorized,
          403: ApiErrorType.forbidden,
          404: ApiErrorType.notFound,
          500: ApiErrorType.serverError,
        }.entries) {
          final client = MockClient(
            (_) async => http.Response(
              jsonEncode({'message': 'Error ${entry.key}'}),
              entry.key,
            ),
          );
          final service = AdminScheduleService(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
            client: client,
          );
          final res = await service.fetchWorkSchedules();
          expect(res.isSuccess, isFalse);
          expect(res.statusCode, entry.key);
          expect(res.errorType, entry.value);
        }
      },
    );
  });

  group('Tahap 6E.6 — Widget Tests Work Schedules & Employee Work Schedules', () {
    testWidgets(
      'WorkScheduleFormScreen: validasi hari kerja, toleransi, & submit HH:mm:ss',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        Map<String, dynamic>? submittedBody;
        final client = MockClient((req) async {
          submittedBody = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'message': 'Jadwal berhasil dibuat.',
              'data': _scheduleJson(id: 7, nama: 'Shift Malam'),
            }),
            201,
          );
        });

        final service = AdminScheduleService(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
          client: client,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: WorkScheduleFormScreen(user: _adminUser, service: service),
          ),
        );
        await tester.pumpAndSettle();

        // Kosongkan semua hari kerja default (Senin..Jumat) untuk uji validasi
        for (final day in ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat']) {
          await tester.tap(find.byKey(ValueKey('work_schedule_day_$day')));
        }
        await tester.enterText(
          find.byKey(const ValueKey('work_schedule_toleransi_field')),
          '200',
        );
        await tester.tap(
          find.byKey(const ValueKey('work_schedule_submit_button')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Nama jadwal wajib diisi.'), findsOneWidget);
        expect(find.text('Pilih minimal 1 hari kerja.'), findsOneWidget);
        expect(
          find.text('Toleransi harus antara 0 sampai 180 menit.'),
          findsOneWidget,
        );
        expect(submittedBody, isNull);

        // Isi valid termasuk shift lintas malam
        await tester.enterText(
          find.byKey(const ValueKey('work_schedule_nama_field')),
          'Shift Malam',
        );
        await tester.enterText(
          find.byKey(const ValueKey('work_schedule_jam_masuk_field')),
          '22:00:00',
        );
        await tester.enterText(
          find.byKey(const ValueKey('work_schedule_jam_pulang_field')),
          '06:00:00',
        );
        await tester.enterText(
          find.byKey(const ValueKey('work_schedule_toleransi_field')),
          '15',
        );
        await tester.tap(find.byKey(const ValueKey('work_schedule_day_Senin')));
        await tester.tap(
          find.byKey(const ValueKey('work_schedule_submit_button')),
        );
        await tester.pumpAndSettle();

        expect(submittedBody?['nama_jadwal'], 'Shift Malam');
        expect(submittedBody?['jam_masuk'], '22:00:00');
        expect(submittedBody?['jam_pulang'], '06:00:00');
        expect(submittedBody?['toleransi_menit'], 15);
        expect(submittedBody?['hari_kerja'], ['Senin']);
      },
    );

    testWidgets(
      'AdminWorkSchedulesScreen: filter, pagination, & delete 422 -> nonaktifkan',
      (tester) async {
        final requests = <String>[];
        var deactivated = false;

        final client = MockClient((req) async {
          requests.add('${req.method} ${req.url.path}?${req.url.query}');
          if (req.method == 'GET' && req.url.path.endsWith('/work-schedules')) {
            final page =
                int.tryParse(req.url.queryParameters['page'] ?? '1') ?? 1;
            return http.Response(
              jsonEncode(
                _wrappedPage(
                  [
                    _scheduleJson(
                      id: page == 1 ? 1 : 2,
                      nama: page == 1 ? 'Reguler Pagi' : 'Shift Malam',
                      tipe: page == 1 ? 'reguler' : 'shift',
                      status: deactivated ? 'Tidak Aktif' : 'Aktif',
                    ),
                  ],
                  currentPage: page,
                  lastPage: 2,
                  total: 20,
                ),
              ),
              200,
            );
          }
          if (req.method == 'DELETE' &&
              req.url.path.endsWith('/work-schedules/1')) {
            return http.Response(
              jsonEncode({
                'message': 'Jadwal kerja tidak dapat dihapus karena masih ditugaskan kepada karyawan.',
              }),
              422,
            );
          }
          if (req.method == 'PUT' &&
              req.url.path.endsWith('/work-schedules/1')) {
            deactivated = true;
            return http.Response(
              jsonEncode({
                'message': 'Berhasil dinonaktifkan.',
                'data': _scheduleJson(id: 1, status: 'Tidak Aktif'),
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        });

        final service = AdminScheduleService(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
          client: client,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: AdminWorkSchedulesScreen(user: _adminUser, service: service),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Reguler Pagi'), findsOneWidget);
        expect(find.text('Hal. 1 / 2'), findsOneWidget);
        expect(find.text('Total 20 data'), findsOneWidget);

        // Pindah halaman 2 via pagination bar
        await tester.tap(find.text('Berikutnya'));
        await tester.pumpAndSettle();
        expect(find.text('Shift Malam'), findsOneWidget);

        // Filter Shift (reset ke page 1)
        await tester.tap(find.widgetWithText(ChoiceChip, 'Shift'));
        await tester.pumpAndSettle();
        expect(
          requests.any(
            (r) => r.contains('tipe_jadwal=shift') && r.contains('page=1'),
          ),
          isTrue,
        );

        // Hapus -> ditolak 422 -> pilih Nonaktifkan
        await tester.tap(find.text('Hapus'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('masih ditugaskan kepada karyawan'),
          findsOneWidget,
        );
        await tester.tap(find.text('Nonaktifkan Jadwal Kerja'));
        await tester.pumpAndSettle();
        expect(deactivated, isTrue);
      },
    );

    testWidgets(
      'EmployeeWorkScheduleFormScreen: edit mode id_employee read-only & error anti-overlap 422',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        Map<String, dynamic>? putBody;
        final client = MockClient((req) async {
          if (req.method == 'GET' && req.url.path.endsWith('/work-schedules')) {
            return http.Response(
              jsonEncode(
                _wrappedPage([
                  _scheduleJson(id: 1),
                  _scheduleJson(id: 2, nama: 'Shift Sore'),
                ]),
              ),
              200,
            );
          }
          if (req.method == 'PUT' &&
              req.url.path.endsWith('/employee-work-schedules/101')) {
            putBody = jsonDecode(req.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'message': 'Rentang tanggal penugasan jadwal bertumpang tindih dengan jadwal karyawan yang sudah ada.',
              }),
              422,
            );
          }
          return http.Response('{}', 404);
        });

        final tokenStorage = _InMemoryTokenStorage(initialToken: 'tok');
        final scheduleService = AdminScheduleService(
          tokenStorage: tokenStorage,
          client: client,
        );
        final employeeService = AdminEmployeeService(
          tokenStorage: tokenStorage,
          client: client,
        );

        final existing = EmployeeWorkScheduleModel.fromJson(
          _assignmentJson(id: 101, idEmployee: 10, idSchedule: 1),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: EmployeeWorkScheduleFormScreen(
              user: _adminUser,
              existing: existing,
              scheduleService: scheduleService,
              employeeService: employeeService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final readonlyField = tester.widget<TextFormField>(
          find.byKey(const ValueKey('ews_employee_readonly_field')),
        );
        expect(readonlyField.enabled, isFalse);
        expect(find.text('Budi Santoso (EMP010)'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('ews_submit_button')));
        await tester.pumpAndSettle();

        expect(putBody?.containsKey('id_employee'), isFalse);
        expect(
          find.textContaining('bertumpang tindih dengan jadwal karyawan'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Admin-only guard menolak HR & Karyawan pada layar Jadwal & Penempatan',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            key: ValueKey('guard_hr_ws'),
            home: AdminWorkSchedulesScreen(user: _hrUser),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Akses Khusus Administrator'), findsOneWidget);

        await tester.pumpWidget(
          const MaterialApp(
            key: ValueKey('guard_emp_ews'),
            home: AdminEmployeeWorkSchedulesScreen(user: _karyawanUser),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Akses Khusus Administrator'), findsOneWidget);
      },
    );

    testWidgets(
      'AdminShell navigasi ke menu Jadwal Kerja & Penempatan Jadwal Karyawan',
      (tester) async {
        final client = MockClient((req) async {
          if (req.url.path.endsWith('/work-locations')) {
            return http.Response(jsonEncode({'data': []}), 200);
          }
          if (req.url.path.endsWith('/work-schedules')) {
            return http.Response(
              jsonEncode(
                _wrappedPage([_scheduleJson(id: 1, nama: 'Reguler Kantor')]),
              ),
              200,
            );
          }
          if (req.url.path.endsWith('/employee-work-schedules')) {
            return http.Response(
              jsonEncode(_wrappedPage([_assignmentJson(id: 101)])),
              200,
            );
          }
          if (req.url.path.endsWith('/employees')) {
            return http.Response(
              jsonEncode(_rootEmployeesPage([_employeeJson(id: 10)])),
              200,
            );
          }
          return http.Response('{}', 200);
        });

        final tokenStorage = _InMemoryTokenStorage(initialToken: 'tok');
        final apiClient = ApiClient(
          tokenStorage: tokenStorage,
          httpClient: client,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: AdminShell(
              user: _adminUser,
              onLogout: () {},
              attendanceService: AttendanceService(apiClient: apiClient),
              employeeService: AdminEmployeeService(apiClient: apiClient),
              scheduleService: AdminScheduleService(apiClient: apiClient),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Buka tab Operasional (finalisasi AdminShell Tahap 6E.8)
        await tester.tap(find.text('Operasional'));
        await tester.pumpAndSettle();

        // Scroll ke menu Jadwal Kerja dan buka
        await tester.scrollUntilVisible(
          find.text('Jadwal Kerja'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Jadwal Kerja'));
        await tester.pumpAndSettle();
        expect(find.text('Kelola Jadwal Kerja'), findsOneWidget);
        expect(find.text('Reguler Kantor'), findsOneWidget);

        // Kembali ke Master tab dan buka Penempatan Jadwal Karyawan
        await tester.pageBack();
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Penempatan Jadwal Karyawan'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Penempatan Jadwal Karyawan'));
        await tester.pumpAndSettle();
        expect(find.text('Penempatan Jadwal Karyawan'), findsOneWidget);
        expect(find.text('Budi Santoso (EMP010)'), findsOneWidget);
      },
    );

    testWidgets(
      'AdminEmployeeWorkSchedulesScreen: filter, pagination, detail, & hapus',
      (tester) async {
        var deleted = false;

        final client = MockClient((req) async {
          if (req.method == 'GET' && req.url.path.endsWith('/employees')) {
            return http.Response(
              jsonEncode(_rootEmployeesPage([_employeeJson(id: 10)])),
              200,
            );
          }
          if (req.method == 'GET' && req.url.path.endsWith('/work-schedules')) {
            return http.Response(
              jsonEncode(_wrappedPage([_scheduleJson(id: 1)])),
              200,
            );
          }
          if (req.method == 'GET' &&
              req.url.path.endsWith('/employee-work-schedules')) {
            final page =
                int.tryParse(req.url.queryParameters['page'] ?? '1') ?? 1;
            return http.Response(
              jsonEncode(
                _wrappedPage(
                  deleted
                      ? []
                      : [
                          _assignmentJson(
                            id: page == 1 ? 101 : 102,
                            berlakuMulai: page == 1
                                ? '2026-01-01'
                                : '2026-06-01',
                          ),
                        ],
                  currentPage: page,
                  lastPage: 2,
                  total: deleted ? 0 : 20,
                ),
              ),
              200,
            );
          }
          if (req.method == 'GET' &&
              req.url.path.endsWith('/employee-work-schedules/101')) {
            return http.Response(
              jsonEncode({'data': _assignmentJson(id: 101)}),
              200,
            );
          }
          if (req.method == 'DELETE' &&
              req.url.path.endsWith('/employee-work-schedules/101')) {
            deleted = true;
            return http.Response(
              jsonEncode({'message': 'Penempatan jadwal berhasil dihapus.'}),
              200,
            );
          }
          return http.Response('{}', 404);
        });

        final tokenStorage = _InMemoryTokenStorage(initialToken: 'tok');
        final scheduleService = AdminScheduleService(
          tokenStorage: tokenStorage,
          client: client,
        );
        final employeeService = AdminEmployeeService(
          tokenStorage: tokenStorage,
          client: client,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: AdminEmployeeWorkSchedulesScreen(
              user: _adminUser,
              scheduleService: scheduleService,
              employeeService: employeeService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Budi Santoso (EMP010)'), findsOneWidget);
        expect(find.text('2026-01-01 s.d. 2026-12-31'), findsOneWidget);
        expect(find.text('Hal. 1 / 2'), findsOneWidget);

        // Buka halaman 2
        await tester.tap(find.text('Berikutnya'));
        await tester.pumpAndSettle();
        expect(find.text('2026-06-01 s.d. 2026-12-31'), findsOneWidget);

        // Kembali ke halaman 1
        await tester.tap(find.text('Sebelumnya'));
        await tester.pumpAndSettle();

        // Buka detail bottom sheet
        await tester.tap(find.text('Budi Santoso (EMP010)'));
        await tester.pumpAndSettle();
        expect(find.text('Penempatan #101'), findsOneWidget);

        // Hapus dari detail sheet
        await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
        await tester.pumpAndSettle();

        expect(deleted, isTrue);
        expect(find.text('Belum Ada Penempatan Jadwal'), findsOneWidget);
      },
    );
  });
}
