import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/models/attendance_model.dart';
import 'package:presensi_prj_mobile/models/department_model.dart';
import 'package:presensi_prj_mobile/models/employee_model.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/screens/hr/hr_attendance_monitoring_screen.dart';
import 'package:presensi_prj_mobile/screens/shells/hr_shell.dart';
import 'package:presensi_prj_mobile/services/attendance_service.dart';
import 'package:presensi_prj_mobile/services/hr_directory_service.dart';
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

const _hrUser = UserModel(
  idUser: 2,
  username: 'hr_sari',
  role: 'hr',
  statusUser: 'Aktif',
  namaLengkap: 'Sari HR',
);

const _karyawanUser = UserModel(
  idUser: 5,
  idEmployee: 12,
  username: 'budi_karyawan',
  role: 'karyawan',
  statusUser: 'Aktif',
);

const _adminUser = UserModel(
  idUser: 1,
  username: 'admin_prj',
  role: 'admin',
  statusUser: 'Aktif',
);

Map<String, dynamic> _sampleAttendanceJson({
  int id = 501,
  int empId = 12,
  String empName = 'Budi Santoso',
  String empCode = 'PRJ-012',
  String deptName = 'Produksi',
  String posName = 'Operator Senior',
  String tanggal = '2026-06-15',
  String status = 'Hadir',
  bool withOvertime = false,
}) {
  return {
    'id_attendance': id,
    'id_employee': empId,
    'id_location': 1,
    'tanggal_presensi': tanggal,
    'waktu_masuk': '${tanggal}T08:02:00+07:00',
    'latitude_masuk': -6.5544,
    'longitude_masuk': 107.4185,
    'jarak_masuk_meter': 12.4,
    'waktu_pulang': '${tanggal}T17:10:00+07:00',
    'latitude_pulang': -6.5545,
    'longitude_pulang': 107.4186,
    'durasi_jam_kerja': 9.13,
    'status_kehadiran': status,
    'keterangan': 'Presensi tercatat normal',
    'employee': {
      'id_employee': empId,
      'employee_code': empCode,
      'nama_karyawan': empName,
      'status_karyawan': 'Aktif',
      'department': {'id_department': 1, 'nama_departemen': deptName},
      'position': {'id_position': 2, 'nama_jabatan': posName},
    },
    'location': {
      'id_location': 1,
      'nama_lokasi': 'Kantor Pusat PRJ',
      'latitude': -6.5544,
      'longitude': 107.4185,
      'radius_meter': 100,
      'status_lokasi': 'Aktif',
    },
    if (withOvertime)
      'overtime_record': {
        'status_overtime': 'Disetujui',
        'durasi_potensi_menit': 90,
        'durasi_disetujui_menit': 60,
        'catatan_admin': 'Lembur akhir shift disetujui',
      },
  };
}

void main() {
  group('Tahap 6D.1 — Parsing Model & Service Query Parameters', () {
    test('1. Parsing data monitoring AttendanceModel (employee, dept, pos, location, overtime), DepartmentModel, EmployeeModel', () {
      final att = AttendanceModel.fromJson(
        _sampleAttendanceJson(withOvertime: true),
      );
      expect(att.employee?.namaKaryawan, 'Budi Santoso');
      expect(att.employee?.employeeCode, 'PRJ-012');
      expect(att.employee?.departmentName, 'Produksi');
      expect(att.employee?.positionName, 'Operator Senior');
      expect(att.location?.namaLokasi, 'Kantor Pusat PRJ');
      expect(att.hasOvertime, isTrue);
      expect(att.overtimeStatus, 'Disetujui');
      expect(att.overtimePotensiMenit, 90);
      expect(att.overtimeDisetujuiMenit, 60);
      expect(att.overtimeCatatan, 'Lembur akhir shift disetujui');

      final dept = DepartmentModel.fromJson({
        'id_department': 3,
        'kode_departemen': 'FIN',
        'nama_departemen': 'Keuangan',
        'status_departemen': 'Aktif',
        'employees_count': 8,
      });
      expect(dept.idDepartment, 3);
      expect(dept.namaDepartemen, 'Keuangan');
      expect(dept.employeesCount, 8);

      final emp = EmployeeModel.fromJson({
        'id_employee': 15,
        'employee_code': 'PRJ-015',
        'nama_karyawan': 'Ani Wijaya',
        'department': {'nama_departemen': 'Keuangan'},
        'position': {'nama_jabatan': 'Staf Akuntansi'},
      });
      expect(emp.displayLabel, 'Ani Wijaya (PRJ-015)');
      expect(emp.departmentName, 'Keuangan');
      expect(emp.positionName, 'Staf Akuntansi');
    });

    test('2 & 5. AttendanceService & HrDirectoryService mengirim query parameter lengkap', () async {
      final capturedUris = <Uri>[];
      final mockClient = MockClient((request) async {
        capturedUris.add(request.url);
        if (request.url.path.endsWith('/departments')) {
          return http.Response(
            jsonEncode({
              'message': 'OK',
              'data': {
                'current_page': 1,
                'last_page': 1,
                'per_page': 100,
                'total': 1,
                'data': [
                  {
                    'id_department': 2,
                    'nama_departemen': 'Produksi',
                    'status_departemen': 'Aktif',
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/employees')) {
          // Format root paginator sesuai EmployeeController@index
          return http.Response(
            jsonEncode({
              'current_page': 1,
              'last_page': 1,
              'per_page': 100,
              'total': 1,
              'data': [
                {
                  'id_employee': 12,
                  'employee_code': 'PRJ-012',
                  'nama_karyawan': 'Budi Santoso',
                },
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'message': 'OK',
            'data': {
              'current_page': 2,
              'last_page': 3,
              'per_page': 15,
              'total': 35,
              'data': [_sampleAttendanceJson()],
            },
          }),
          200,
        );
      });

      final apiClient = ApiClient(
        tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
        httpClient: mockClient,
      );
      final attendanceService = AttendanceService(apiClient: apiClient);
      final directoryService = HrDirectoryService(apiClient: apiClient);

      final deptRes = await directoryService.fetchDepartments(
        statusDepartemen: 'Aktif',
      );
      expect(deptRes.isSuccess, isTrue);
      expect(deptRes.items.first.namaDepartemen, 'Produksi');

      final empRes = await directoryService.fetchEmployees(
        idDepartment: 2,
        search: 'Budi',
      );
      expect(empRes.isSuccess, isTrue);
      expect(empRes.items.first.idEmployee, 12);
      expect(capturedUris.last.queryParameters['id_department'], '2');
      expect(capturedUris.last.queryParameters['search'], 'Budi');

      final attRes = await attendanceService.fetchAttendanceHistory(
        tanggalMulai: '2026-06-01',
        tanggalSelesai: '2026-06-30',
        statusKehadiran: 'Terlambat',
        idDepartment: 2,
        idEmployee: 12,
        page: 2,
      );
      expect(attRes.isSuccess, isTrue);
      expect(attRes.meta?.currentPage, 2);
      expect(attRes.meta?.total, 35);
      final attUri = capturedUris.last;
      expect(attUri.queryParameters['tanggal_mulai'], '2026-06-01');
      expect(attUri.queryParameters['tanggal_selesai'], '2026-06-30');
      expect(attUri.queryParameters['status_kehadiran'], 'Terlambat');
      expect(attUri.queryParameters['id_department'], '2');
      expect(attUri.queryParameters['id_employee'], '12');
      expect(attUri.queryParameters['page'], '2');
    });
  });

  group('Tahap 6D.1 — Widget Tests (Monitoring HR, Filter, Pagination, Detail, State, RBAC)', () {
    testWidgets(
      '3, 4, 5, 6, 7, 8. Loading -> data -> filter status/dept/tanggal -> pagination -> detail presensi',
      (tester) async {
        tester.view.physicalSize = const Size(430, 920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final firstLoadCompleter = Completer<http.Response>();
        final recordedAttendanceQueries = <Map<String, String>>[];
        var isFirstAttendanceCall = true;

        final mockClient = MockClient((request) async {
          if (request.url.path.endsWith('/departments')) {
            return http.Response(
              jsonEncode({
                'message': 'OK',
                'data': {
                  'current_page': 1,
                  'last_page': 1,
                  'per_page': 100,
                  'total': 1,
                  'data': [
                    {
                      'id_department': 1,
                      'nama_departemen': 'Produksi',
                      'status_departemen': 'Aktif',
                    },
                  ],
                },
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/employees')) {
            return http.Response(
              jsonEncode({
                'current_page': 1,
                'last_page': 1,
                'per_page': 100,
                'total': 1,
                'data': [
                  {
                    'id_employee': 12,
                    'employee_code': 'PRJ-012',
                    'nama_karyawan': 'Budi Santoso',
                    'department': {'nama_departemen': 'Produksi'},
                  },
                ],
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/attendances/501')) {
            return http.Response(
              jsonEncode({
                'message': 'Detail presensi berhasil diambil.',
                'data': _sampleAttendanceJson(id: 501, withOvertime: true),
              }),
              200,
            );
          }

          recordedAttendanceQueries.add(request.url.queryParameters);
          if (isFirstAttendanceCall) {
            isFirstAttendanceCall = false;
            return firstLoadCompleter.future;
          }

          final page =
              int.tryParse(request.url.queryParameters['page'] ?? '1') ?? 1;
          return http.Response(
            jsonEncode({
              'message': 'OK',
              'data': {
                'current_page': page,
                'last_page': 2,
                'per_page': 15,
                'total': 18,
                'data': [
                  _sampleAttendanceJson(
                    id: page == 1 ? 501 : 502,
                    empName: page == 1 ? 'Budi Santoso' : 'Ani Wijaya',
                    status:
                        request.url.queryParameters['status_kehadiran'] ??
                        'Hadir',
                    withOvertime: page == 1,
                  ),
                ],
              },
            }),
            200,
          );
        });

        final apiClient = ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
          httpClient: mockClient,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: HrAttendanceMonitoringScreen(
              user: _hrUser,
              attendanceService: AttendanceService(apiClient: apiClient),
              directoryService: HrDirectoryService(apiClient: apiClient),
              initialStartDate: DateTime(2026, 6, 15),
              initialEndDate: DateTime(2026, 6, 15),
            ),
          ),
        );

        // 8. Verifikasi loading state
        expect(find.text('Memuat data monitoring presensi...'), findsOneWidget);

        firstLoadCompleter.complete(
          http.Response(
            jsonEncode({
              'message': 'OK',
              'data': {
                'current_page': 1,
                'last_page': 2,
                'per_page': 15,
                'total': 18,
                'data': [_sampleAttendanceJson(id: 501, withOvertime: true)],
              },
            }),
            200,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Total: 18'), findsOneWidget);
        expect(find.text('Budi Santoso'), findsOneWidget);
        expect(find.text('Hal. 1 / 2'), findsOneWidget);

        // 7. Buka Detail Presensi
        await tester.tap(find.text('Budi Santoso'));
        await tester.pumpAndSettle();
        expect(find.text('Detail Presensi Karyawan'), findsOneWidget);
        expect(find.text('12.4 meter'), findsOneWidget);
        expect(find.text('Lembur akhir shift disetujui'), findsOneWidget);
        await tester.ensureVisible(find.text('Tutup'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tutup'));
        await tester.pumpAndSettle();

        // 4. Filter Status -> Terlambat (harus reset ke page=1)
        await tester.ensureVisible(
          find.widgetWithText(ChoiceChip, 'Terlambat'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ChoiceChip, 'Terlambat'));
        await tester.pumpAndSettle();
        expect(recordedAttendanceQueries.last['status_kehadiran'], 'Terlambat');
        expect(recordedAttendanceQueries.last['page'], '1');

        // 6. Pagination halaman 2 mempertahankan filter status Terlambat
        await tester.ensureVisible(find.text('Berikutnya'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Berikutnya'));
        await tester.pumpAndSettle();
        expect(find.text('Hal. 2 / 2'), findsOneWidget);
        expect(recordedAttendanceQueries.last['page'], '2');
        expect(recordedAttendanceQueries.last['status_kehadiran'], 'Terlambat');

        // 3. Preset Bulan Ini memperbarui tanggal_mulai & tanggal_selesai dan reset page=1
        await tester.ensureVisible(find.text('Bulan Ini'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bulan Ini'));
        await tester.pumpAndSettle();
        expect(recordedAttendanceQueries.last['page'], '1');
        expect(
          recordedAttendanceQueries.last['tanggal_mulai'],
          endsWith('-01'),
        );
      },
    );

    testWidgets('9 & 10. Error state + Coba Lagi -> Empty state', (
      tester,
    ) async {
      var failFirst = true;
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/departments') ||
            request.url.path.endsWith('/employees')) {
          return http.Response(jsonEncode({'data': []}), 200);
        }
        if (failFirst) {
          failFirst = false;
          return http.Response(
            jsonEncode({'message': 'Server monitoring tidak merespons'}),
            500,
          );
        }
        return http.Response(
          jsonEncode({
            'message': 'OK',
            'data': {
              'current_page': 1,
              'last_page': 1,
              'per_page': 15,
              'total': 0,
              'data': [],
            },
          }),
          200,
        );
      });

      final apiClient = ApiClient(
        tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
        httpClient: mockClient,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: HrAttendanceMonitoringScreen(
            user: _hrUser,
            attendanceService: AttendanceService(apiClient: apiClient),
            directoryService: HrDirectoryService(apiClient: apiClient),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 10. Error state + Coba Lagi
      expect(find.text('Gagal Memuat Monitoring Presensi'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);

      await tester.tap(find.text('Coba Lagi'));
      await tester.pumpAndSettle();

      // 9. Empty state
      expect(find.text('Tidak Ada Data Presensi'), findsOneWidget);
      expect(find.text('Reset Filter'), findsOneWidget);
    });

    testWidgets(
      '11. RBAC: role Karyawan & Admin ditolak pada HrAttendanceMonitoringScreen',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: HrAttendanceMonitoringScreen(user: _karyawanUser),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Akses Khusus Role HR'), findsOneWidget);

        await tester.pumpWidget(
          const MaterialApp(
            home: HrAttendanceMonitoringScreen(user: _adminUser),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Akses Khusus Role HR'), findsOneWidget);
      },
    );

    testWidgets(
      '12. Navigasi HrShell tab Verifikasi membuka HrAttendanceMonitoringScreen',
      (tester) async {
        tester.view.physicalSize = const Size(430, 920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final apiClient = ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
          httpClient: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'message': 'OK',
                'data': {
                  'current_page': 1,
                  'last_page': 1,
                  'per_page': 15,
                  'total': 0,
                  'data': [],
                },
              }),
              200,
            ),
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: HrShell(
              user: _hrUser,
              onLogout: () {},
              attendanceService: AttendanceService(apiClient: apiClient),
              directoryService: HrDirectoryService(apiClient: apiClient),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Verifikasi'));
        await tester.pumpAndSettle();
        expect(find.text('Monitoring Presensi Harian'), findsOneWidget);

        await tester.tap(find.text('Monitoring Presensi Harian'));
        await tester.pumpAndSettle();
        expect(find.byType(HrAttendanceMonitoringScreen), findsOneWidget);
      },
    );
  });
}
