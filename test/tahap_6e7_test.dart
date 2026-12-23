import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/models/holiday_model.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/models/work_schedule_model.dart';
import 'package:presensi_prj_mobile/screens/admin/admin_employee_day_offs_screen.dart';
import 'package:presensi_prj_mobile/screens/admin/admin_holidays_screen.dart';
import 'package:presensi_prj_mobile/screens/admin/employee_day_off_form_screen.dart';
import 'package:presensi_prj_mobile/screens/admin/holiday_form_screen.dart';
import 'package:presensi_prj_mobile/screens/shells/admin_shell.dart';
import 'package:presensi_prj_mobile/services/admin/admin_calendar_service.dart';
import 'package:presensi_prj_mobile/services/admin/admin_employee_service.dart';
import 'package:presensi_prj_mobile/services/admin/admin_organization_service.dart';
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

Map<String, dynamic> _departmentJson({
  int id = 3,
  String kode = 'PROD',
  String nama = 'Produksi',
}) {
  return {
    'id_department': id,
    'kode_departemen': kode,
    'nama_departemen': nama,
    'status_departemen': 'Aktif',
    'employees_count': 12,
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

Map<String, dynamic> _holidayJson({
  int id = 1,
  String tanggal = '2026-08-17',
  String nama = 'Hari Kemerdekaan RI',
  String jenis = 'Nasional',
  String berlakuUntuk = 'semua',
  int? idDepartment,
  Map<String, dynamic>? department,
  String status = 'Aktif',
  String? keterangan = 'Libur Nasional',
}) {
  return {
    'id_holiday': id,
    'tanggal': tanggal,
    'nama_libur': nama,
    'jenis_libur': jenis,
    'berlaku_untuk': berlakuUntuk,
    'id_department': idDepartment,
    'department': department,
    'status_libur': status,
    'keterangan': keterangan,
  };
}

Map<String, dynamic> _dayOffJson({
  int id = 50,
  int idEmployee = 10,
  String tanggal = '2026-08-20',
  String tipe = 'OFF',
  String? alasan = 'Tukar jadwal shift',
  Map<String, dynamic>? employee,
  Map<String, dynamic>? creator,
}) {
  return {
    'id_day_off': id,
    'id_employee': idEmployee,
    'tanggal': tanggal,
    'tipe_override': tipe,
    'alasan': alasan,
    'created_by': 1,
    'employee': employee ?? _employeeJson(id: idEmployee),
    'creator':
        creator ?? {'id_user': 1, 'username': 'admin_prj', 'role': 'admin'},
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
  group(
    'Tahap 6E.7 — Parsing Model & Validasi Holidays & Employee Day-Offs',
    () {
      test('Parsing HolidayModel dengan relasi department, ISO date, & validasi scope', () {
        final model = HolidayModel.fromJson(
          _holidayJson(
            id: 8,
            tanggal: '2026-09-01T00:00:00.000000Z',
            nama: 'Maintenance Pabrik',
            jenis: 'Perusahaan',
            berlakuUntuk: 'departemen',
            idDepartment: 3,
            department: _departmentJson(id: 3, nama: 'Produksi'),
            status: 'Tidak Aktif',
          ),
        );

        expect(model.idHoliday, 8);
        expect(model.tanggal, '2026-09-01');
        expect(model.namaLibur, 'Maintenance Pabrik');
        expect(model.jenisLibur, 'Perusahaan');
        expect(model.idDepartment, 3);
        expect(model.departmentName, 'Produksi');
        expect(model.berlakuUntukLabel, 'Departemen Produksi');
        expect(model.isActive, isFalse);

        expect(HolidayValidator.validateTanggal('2026-09-01'), isNull);
        expect(HolidayValidator.validateTanggal('01-09-2026'), isNotNull);
        expect(HolidayValidator.validateNamaLibur('A' * 151), isNotNull);
        expect(
          HolidayValidator.validateDepartmentForScope(
            berlakuUntuk: 'departemen',
            idDepartment: null,
          ),
          isNotNull,
        );
        expect(
          HolidayValidator.validateDepartmentForScope(
            berlakuUntuk: 'departemen',
            idDepartment: 3,
          ),
          isNull,
        );
        expect(
          HolidayValidator.validateDepartmentForScope(
            berlakuUntuk: 'reguler',
            idDepartment: null,
          ),
          isNull,
        );
      });

      test('Parsing EmployeeDayOffModel lengkap (employee, creator, KERJA/OFF) & backward compatibility', () {
        final full = EmployeeDayOffModel.fromJson(
          _dayOffJson(
            id: 77,
            idEmployee: 10,
            tanggal: '2026-08-22T00:00:00.000000Z',
            tipe: 'KERJA',
            alasan: 'Masuk lembur akhir pekan',
          ),
        );

        expect(full.idDayOff, 77);
        expect(full.idEmployee, 10);
        expect(full.tanggal, '2026-08-22');
        expect(full.tipeOverride, 'KERJA');
        expect(full.isWorkOverride, isTrue);
        expect(full.employeeDisplayLabel, 'Budi Santoso (EMP010)');
        expect(full.creatorDisplayLabel, 'admin_prj (admin)');

        // Backward compatibility untuk payload minimal MyScheduleModel Karyawan
        final minimal = EmployeeDayOffModel.fromJson({
          'id_day_off': 5,
          'tanggal': '2026-05-05',
          'alasan': 'Libur khusus',
        });
        expect(minimal.idDayOff, 5);
        expect(minimal.tipeOverride, 'OFF');
        expect(minimal.isWorkOverride, isFalse);

        expect(EmployeeDayOffValidator.validateEmployeeId(null), isNotNull);
        expect(EmployeeDayOffValidator.validateTanggal('2026-08-22'), isNull);
        expect(EmployeeDayOffValidator.validateTipeOverride('KERJA'), isNull);
        expect(
          EmployeeDayOffValidator.validateTipeOverride('INVALID'),
          isNotNull,
        );
        expect(EmployeeDayOffValidator.validateAlasan('X' * 256), isNotNull);
      });
    },
  );

  group('Tahap 6E.7 — AdminCalendarService (Holidays & Employee Day-Offs)', () {
    test('Fetch Holidays wrapped paginator hanya mengirim filter tahun/bulan/status_libur', () async {
      Uri? capturedUri;
      final client = MockClient((req) async {
        capturedUri = req.url;
        return http.Response(
          jsonEncode(
            _wrappedPage(
              [_holidayJson(id: 2, nama: 'Tahun Baru')],
              currentPage: 1,
              lastPage: 2,
              perPage: 31,
              total: 40,
            ),
          ),
          200,
        );
      });

      final service = AdminCalendarService(
        tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
        client: client,
      );

      final res = await service.fetchHolidays(
        tahun: 2026,
        bulan: 8,
        statusLibur: 'Aktif',
        page: 1,
      );

      expect(res.isSuccess, isTrue);
      expect(res.items, hasLength(1));
      expect(res.meta?.total, 40);
      expect(capturedUri?.queryParameters['tahun'], '2026');
      expect(capturedUri?.queryParameters['bulan'], '8');
      expect(capturedUri?.queryParameters['status_libur'], 'Aktif');
      expect(capturedUri?.queryParameters.containsKey('jenis_libur'), isFalse);
      expect(
        capturedUri?.queryParameters.containsKey('berlaku_untuk'),
        isFalse,
      );
      expect(
        capturedUri?.queryParameters.containsKey('id_department'),
        isFalse,
      );
    });

    test('Create, Update (clear id_department saat non-departemen), & Delete Holiday', () async {
      Map<String, dynamic>? postBody;
      Map<String, dynamic>? putBody;
      var deleted = false;

      final client = MockClient((req) async {
        if (req.method == 'POST' && req.url.path.endsWith('/holidays')) {
          postBody = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'message': 'Hari libur berhasil ditambahkan.',
              'data': _holidayJson(
                id: 9,
                berlakuUntuk: 'departemen',
                idDepartment: 3,
              ),
            }),
            201,
          );
        }
        if (req.method == 'PUT' && req.url.path.endsWith('/holidays/9')) {
          putBody = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'message': 'Hari libur berhasil diperbarui.',
              'data': _holidayJson(id: 9, berlakuUntuk: 'semua'),
            }),
            200,
          );
        }
        if (req.method == 'DELETE' && req.url.path.endsWith('/holidays/9')) {
          deleted = true;
          return http.Response(
            jsonEncode({'message': 'Hari libur berhasil dihapus.'}),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final service = AdminCalendarService(
        tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
        client: client,
      );

      final createRes = await service.createHoliday(
        tanggal: '2026-09-01',
        namaLibur: 'Maintenance Pabrik',
        jenisLibur: 'Perusahaan',
        berlakuUntuk: 'departemen',
        idDepartment: 3,
      );
      expect(createRes.isSuccess, isTrue);
      expect(postBody?['id_department'], 3);

      final updateRes = await service.updateHoliday(
        9,
        berlakuUntuk: 'semua',
        idDepartment: 3,
        includeIdDepartment: true,
      );
      expect(updateRes.isSuccess, isTrue);
      expect(putBody?['berlaku_untuk'], 'semua');
      expect(putBody?['id_department'], isNull);

      final delRes = await service.deleteHoliday(9);
      expect(delRes.isSuccess, isTrue);
      expect(deleted, isTrue);
    });

    test('EmployeeDayOff filter, duplikasi 422, & UPDATE tidak pernah mengirim id_employee', () async {
      Uri? listUri;
      Map<String, dynamic>? putBody;

      final client = MockClient((req) async {
        if (req.method == 'GET' &&
            req.url.path.endsWith('/employee-day-offs')) {
          listUri = req.url;
          return http.Response(
            jsonEncode(_wrappedPage([_dayOffJson(id: 50)])),
            200,
          );
        }
        if (req.method == 'POST' &&
            req.url.path.endsWith('/employee-day-offs')) {
          return http.Response(
            jsonEncode({
              'message': 'Jadwal override untuk karyawan pada tanggal tersebut sudah terdaftar.',
            }),
            422,
          );
        }
        if (req.method == 'PUT' &&
            req.url.path.endsWith('/employee-day-offs/50')) {
          putBody = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'message': 'Jadwal override berhasil diperbarui.',
              'data': _dayOffJson(id: 50, tipe: 'KERJA'),
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final service = AdminCalendarService(
        tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
        client: client,
      );

      final listRes = await service.fetchEmployeeDayOffs(
        idEmployee: 10,
        tipeOverride: 'OFF',
        tanggalMulai: '2026-08-01',
        tanggalSelesai: '2026-08-31',
      );
      expect(listRes.isSuccess, isTrue);
      expect(listUri?.queryParameters['id_employee'], '10');
      expect(listUri?.queryParameters['tipe_override'], 'OFF');
      expect(listUri?.queryParameters['tanggal_mulai'], '2026-08-01');
      expect(listUri?.queryParameters['tanggal_selesai'], '2026-08-31');

      final dupRes = await service.createEmployeeDayOff(
        idEmployee: 10,
        tanggal: '2026-08-20',
      );
      expect(dupRes.isSuccess, isFalse);
      expect(dupRes.isValidationError, isTrue);
      expect(dupRes.message, contains('sudah terdaftar'));

      final updRes = await service.updateEmployeeDayOff(
        50,
        tanggal: '2026-08-21',
        tipeOverride: 'KERJA',
        alasan: 'Masuk khusus',
        includeAlasan: true,
      );
      expect(updRes.isSuccess, isTrue);
      expect(putBody?.containsKey('id_employee'), isFalse);
      expect(putBody?['tanggal'], '2026-08-21');
      expect(putBody?['tipe_override'], 'KERJA');
    });

    test(
      'Penanganan HTTP 401, 403, 404, 500 pada AdminCalendarService',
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
          final service = AdminCalendarService(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
            client: client,
          );
          final res = await service.fetchHolidays();
          expect(res.isSuccess, isFalse);
          expect(res.statusCode, entry.key);
          expect(res.errorType, entry.value);
        }
      },
    );
  });

  group('Tahap 6E.7 — Widget Tests Holidays, Employee Day-Offs, RBAC & AdminShell', () {
    testWidgets(
      'HolidayFormScreen: validasi departemen wajib saat scope departemen & kirim integer id_department',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        Map<String, dynamic>? postedBody;
        final client = MockClient((req) async {
          if (req.method == 'GET' && req.url.path.endsWith('/departments')) {
            return http.Response(
              jsonEncode(
                _wrappedPage([_departmentJson(id: 3, nama: 'Produksi')]),
              ),
              200,
            );
          }
          if (req.method == 'POST' && req.url.path.endsWith('/holidays')) {
            postedBody = jsonDecode(req.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'message': 'Hari libur berhasil ditambahkan.',
                'data': _holidayJson(
                  id: 11,
                  berlakuUntuk: 'departemen',
                  idDepartment: 3,
                ),
              }),
              201,
            );
          }
          return http.Response('{}', 404);
        });

        final tokenStorage = _InMemoryTokenStorage(initialToken: 'tok');
        final calendarService = AdminCalendarService(
          tokenStorage: tokenStorage,
          client: client,
        );
        final orgService = AdminOrganizationService(
          tokenStorage: tokenStorage,
          client: client,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: HolidayFormScreen(
              user: _adminUser,
              calendarService: calendarService,
              organizationService: orgService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('holiday_tanggal_field')),
          '2026-09-10',
        );
        await tester.enterText(
          find.byKey(const ValueKey('holiday_nama_field')),
          'Libur Produksi',
        );

        // Pilih cakupan departemen tanpa memilih departemen -> harus gagal validasi
        await tester.tap(find.byKey(const ValueKey('holiday_scope_field')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Departemen Tertentu (departemen)').last);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('holiday_submit_button')));
        await tester.pumpAndSettle();
        expect(
          find.text('Departemen wajib dipilih jika berlaku untuk departemen.'),
          findsOneWidget,
        );
        expect(postedBody, isNull);

        // Pilih departemen Produksi -> kirim integer id_department = 3
        await tester.tap(
          find.byKey(const ValueKey('holiday_department_field')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Produksi').last);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('holiday_submit_button')));
        await tester.pumpAndSettle();
        expect(postedBody?['berlaku_untuk'], 'departemen');
        expect(postedBody?['id_department'], 3);
      },
    );

    testWidgets(
      'AdminHolidaysScreen: filter status, pagination, detail, & hapus',
      (tester) async {
        final requests = <String>[];
        var deleted = false;

        final client = MockClient((req) async {
          requests.add('${req.method} ${req.url.path}?${req.url.query}');
          if (req.method == 'GET' && req.url.path.endsWith('/holidays')) {
            final page =
                int.tryParse(req.url.queryParameters['page'] ?? '1') ?? 1;
            return http.Response(
              jsonEncode(
                _wrappedPage(
                  deleted
                      ? []
                      : [
                          _holidayJson(
                            id: page == 1 ? 1 : 2,
                            nama: page == 1
                                ? 'Hari Kemerdekaan RI'
                                : 'Tahun Baru',
                          ),
                        ],
                  currentPage: page,
                  lastPage: 2,
                  perPage: 31,
                  total: deleted ? 0 : 40,
                ),
              ),
              200,
            );
          }
          if (req.method == 'GET' && req.url.path.endsWith('/holidays/1')) {
            return http.Response(
              jsonEncode({'data': _holidayJson(id: 1)}),
              200,
            );
          }
          if (req.method == 'DELETE' && req.url.path.endsWith('/holidays/1')) {
            deleted = true;
            return http.Response(
              jsonEncode({'message': 'Hari libur berhasil dihapus.'}),
              200,
            );
          }
          return http.Response('{}', 404);
        });

        final tokenStorage = _InMemoryTokenStorage(initialToken: 'tok');
        final service = AdminCalendarService(
          tokenStorage: tokenStorage,
          client: client,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: AdminHolidaysScreen(
              user: _adminUser,
              calendarService: service,
              organizationService: AdminOrganizationService(
                tokenStorage: tokenStorage,
                client: client,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Hari Kemerdekaan RI'), findsOneWidget);
        expect(find.text('Hal. 1 / 2'), findsOneWidget);

        // Pindah halaman 2
        await tester.tap(find.text('Berikutnya'));
        await tester.pumpAndSettle();
        expect(find.text('Tahun Baru'), findsOneWidget);

        // Filter status Aktif (reset ke page 1)
        await tester.tap(find.widgetWithText(ChoiceChip, 'Aktif'));
        await tester.pumpAndSettle();
        expect(
          requests.any(
            (r) => r.contains('status_libur=Aktif') && r.contains('page=1'),
          ),
          isTrue,
        );

        // Hapus item
        await tester.tap(find.text('Hapus'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
        await tester.pumpAndSettle();
        expect(deleted, isTrue);
        expect(find.text('Belum Ada Data Hari Libur'), findsOneWidget);
      },
    );

    testWidgets(
      'EmployeeDayOffFormScreen: mode edit karyawan read-only & tampilkan 422 duplikat',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        Map<String, dynamic>? putBody;
        final client = MockClient((req) async {
          if (req.method == 'PUT' &&
              req.url.path.endsWith('/employee-day-offs/50')) {
            putBody = jsonDecode(req.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'message': 'Jadwal override untuk karyawan pada tanggal tersebut sudah terdaftar.',
              }),
              422,
            );
          }
          return http.Response('{}', 404);
        });

        final tokenStorage = _InMemoryTokenStorage(initialToken: 'tok');
        final existing = EmployeeDayOffModel.fromJson(_dayOffJson(id: 50));

        await tester.pumpWidget(
          MaterialApp(
            home: EmployeeDayOffFormScreen(
              user: _adminUser,
              existing: existing,
              calendarService: AdminCalendarService(
                tokenStorage: tokenStorage,
                client: client,
              ),
              employeeService: AdminEmployeeService(
                tokenStorage: tokenStorage,
                client: client,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final readonlyField = tester.widget<TextFormField>(
          find.byKey(const ValueKey('day_off_employee_readonly_field')),
        );
        expect(readonlyField.enabled, isFalse);
        expect(find.text('Budi Santoso (EMP010)'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('day_off_submit_button')));
        await tester.pumpAndSettle();

        expect(putBody?.containsKey('id_employee'), isFalse);
        expect(find.textContaining('sudah terdaftar'), findsOneWidget);
      },
    );

    testWidgets(
      'AdminEmployeeDayOffsScreen: filter tipe, creator, pagination, & hapus',
      (tester) async {
        final requests = <String>[];
        var deleted = false;

        final client = MockClient((req) async {
          requests.add('${req.method} ${req.url.path}?${req.url.query}');
          if (req.method == 'GET' && req.url.path.endsWith('/employees')) {
            return http.Response(
              jsonEncode(_rootEmployeesPage([_employeeJson(id: 10)])),
              200,
            );
          }
          if (req.method == 'GET' &&
              req.url.path.endsWith('/employee-day-offs')) {
            final page =
                int.tryParse(req.url.queryParameters['page'] ?? '1') ?? 1;
            return http.Response(
              jsonEncode(
                _wrappedPage(
                  deleted
                      ? []
                      : [
                          _dayOffJson(
                            id: page == 1 ? 50 : 51,
                            tanggal: page == 1 ? '2026-08-20' : '2026-08-25',
                            tipe: page == 1 ? 'OFF' : 'KERJA',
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
          if (req.method == 'DELETE' &&
              req.url.path.endsWith('/employee-day-offs/50')) {
            deleted = true;
            return http.Response(
              jsonEncode({'message': 'Jadwal override berhasil dihapus.'}),
              200,
            );
          }
          return http.Response('{}', 404);
        });

        final tokenStorage = _InMemoryTokenStorage(initialToken: 'tok');

        await tester.pumpWidget(
          MaterialApp(
            home: AdminEmployeeDayOffsScreen(
              user: _adminUser,
              calendarService: AdminCalendarService(
                tokenStorage: tokenStorage,
                client: client,
              ),
              employeeService: AdminEmployeeService(
                tokenStorage: tokenStorage,
                client: client,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Budi Santoso (EMP010)'), findsOneWidget);
        expect(find.textContaining('admin_prj (admin)'), findsOneWidget);
        expect(find.text('Hal. 1 / 2'), findsOneWidget);

        // Pindah halaman 2
        await tester.tap(find.text('Berikutnya'));
        await tester.pumpAndSettle();
        expect(find.textContaining('2026-08-25'), findsOneWidget);

        // Filter KERJA (reset ke page 1)
        await tester.tap(find.widgetWithText(ChoiceChip, 'KERJA'));
        await tester.pumpAndSettle();
        expect(
          requests.any(
            (r) => r.contains('tipe_override=KERJA') && r.contains('page=1'),
          ),
          isTrue,
        );

        // Hapus item
        await tester.tap(find.text('Hapus'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
        await tester.pumpAndSettle();
        expect(deleted, isTrue);
        expect(find.text('Belum Ada Override Karyawan'), findsOneWidget);
      },
    );

    testWidgets(
      'Admin-only guard menolak HR & Karyawan pada layar Holidays & Day-Offs',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            key: ValueKey('guard_hr_holidays'),
            home: AdminHolidaysScreen(user: _hrUser),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Akses Khusus Administrator'), findsOneWidget);

        await tester.pumpWidget(
          const MaterialApp(
            key: ValueKey('guard_emp_day_offs'),
            home: AdminEmployeeDayOffsScreen(user: _karyawanUser),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Akses Khusus Administrator'), findsOneWidget);
      },
    );

    testWidgets(
      'AdminShell navigasi ke menu Hari Libur & Hari Libur / Override Karyawan',
      (tester) async {
        final client = MockClient((req) async {
          if (req.url.path.endsWith('/work-locations')) {
            return http.Response(jsonEncode({'data': []}), 200);
          }
          if (req.url.path.endsWith('/holidays')) {
            return http.Response(
              jsonEncode(_wrappedPage([_holidayJson(id: 1)])),
              200,
            );
          }
          if (req.url.path.endsWith('/employee-day-offs')) {
            return http.Response(
              jsonEncode(_wrappedPage([_dayOffJson(id: 50)])),
              200,
            );
          }
          if (req.url.path.endsWith('/employees')) {
            return http.Response(
              jsonEncode(_rootEmployeesPage([_employeeJson(id: 10)])),
              200,
            );
          }
          if (req.url.path.endsWith('/departments')) {
            return http.Response(
              jsonEncode(_wrappedPage([_departmentJson(id: 3)])),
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
              organizationService: AdminOrganizationService(
                apiClient: apiClient,
              ),
              employeeService: AdminEmployeeService(apiClient: apiClient),
              calendarService: AdminCalendarService(apiClient: apiClient),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Buka tab Operasional (finalisasi AdminShell Tahap 6E.8)
        await tester.tap(find.text('Operasional'));
        await tester.pumpAndSettle();

        // Scroll ke Hari Libur & buka
        await tester.scrollUntilVisible(
          find.text('Hari Libur'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Hari Libur'));
        await tester.pumpAndSettle();
        expect(find.text('Kelola Hari Libur'), findsOneWidget);
        expect(find.text('Hari Kemerdekaan RI'), findsOneWidget);

        // Kembali ke Master tab & buka Hari Libur / Override Karyawan
        await tester.pageBack();
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Hari Libur / Override Karyawan'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Hari Libur / Override Karyawan'));
        await tester.pumpAndSettle();
        expect(find.text('Hari Libur / Override Karyawan'), findsOneWidget);
        expect(find.text('Budi Santoso (EMP010)'), findsOneWidget);
      },
    );
  });
}
