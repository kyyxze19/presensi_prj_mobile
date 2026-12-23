import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/models/employee_model.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/screens/admin/admin_employees_screen.dart';
import 'package:presensi_prj_mobile/screens/admin/employee_form_screen.dart';
import 'package:presensi_prj_mobile/screens/shells/admin_shell.dart';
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

Map<String, dynamic> _employeeJson({
  int id = 12,
  String code = 'PRJ-012',
  String nama = 'Budi Santoso',
  String? gender = 'L',
  String? alamat = 'Jl. Industri No. 10',
  String? phone = '081234567890',
  int? idDepartment = 1,
  String? deptName = 'Operasional',
  int? idPosition = 2,
  String? posName = 'Operator Senior',
  String? tanggalMasuk = '2024-01-15',
  String status = 'Aktif',
  bool includeUser = false,
}) {
  return {
    'id_employee': id,
    'employee_code': code,
    'nama_karyawan': nama,
    'jenis_kelamin': gender,
    'alamat': alamat,
    'no_telepon': phone,
    'unit_kerja': deptName,
    'id_department': idDepartment,
    'id_position': idPosition,
    'tanggal_masuk': tanggalMasuk,
    'status_karyawan': status,
    if (idDepartment != null && deptName != null)
      'department': {
        'id_department': idDepartment,
        'kode_departemen': 'DEPT-OPS',
        'nama_departemen': deptName,
      },
    if (idPosition != null && posName != null)
      'position': {
        'id_position': idPosition,
        'kode_jabatan': 'JAB-OPR',
        'nama_jabatan': posName,
      },
    if (includeUser)
      'user': {
        'id_user': 5,
        'id_employee': id,
        'username': 'budi_karyawan',
        'role': 'karyawan',
        'status_user': 'Aktif',
      },
  };
}

Map<String, dynamic> _wrappedDeptsResponse() => {
  'message': 'OK',
  'data': {
    'current_page': 1,
    'last_page': 1,
    'per_page': 100,
    'total': 2,
    'data': [
      {
        'id_department': 1,
        'kode_departemen': 'DEPT-OPS',
        'nama_departemen': 'Operasional',
        'status_departemen': 'Aktif',
      },
      {
        'id_department': 2,
        'kode_departemen': 'DEPT-FIN',
        'nama_departemen': 'Keuangan',
        'status_departemen': 'Aktif',
      },
    ],
  },
};

Map<String, dynamic> _wrappedPositionsResponse() => {
  'message': 'OK',
  'data': {
    'current_page': 1,
    'last_page': 1,
    'per_page': 100,
    'total': 2,
    'data': [
      {
        'id_position': 2,
        'kode_jabatan': 'JAB-OPR',
        'nama_jabatan': 'Operator Senior',
        'status_jabatan': 'Aktif',
      },
      {
        'id_position': 3,
        'kode_jabatan': 'JAB-SPV',
        'nama_jabatan': 'Supervisor',
        'status_jabatan': 'Aktif',
      },
    ],
  },
};

void main() {
  group(
    'Tahap 6E.3 — Parsing EmployeeModel, Relasi, linkedUser & Validator',
    () {
      test('Parsing EmployeeModel lengkap beserta department, position, dan linkedUser', () {
        final emp = EmployeeModel.fromJson(_employeeJson(includeUser: true));
        expect(emp.idEmployee, 12);
        expect(emp.employeeCode, 'PRJ-012');
        expect(emp.namaKaryawan, 'Budi Santoso');
        expect(emp.jenisKelamin, 'L');
        expect(emp.jenisKelaminLabel, 'Laki-laki');
        expect(emp.alamat, 'Jl. Industri No. 10');
        expect(emp.noTelepon, '081234567890');
        expect(emp.idDepartment, 1);
        expect(emp.departmentName, 'Operasional');
        expect(emp.idPosition, 2);
        expect(emp.positionName, 'Operator Senior');
        expect(emp.tanggalMasuk, '2024-01-15');
        expect(emp.statusKaryawan, 'Aktif');
        expect(emp.isActive, isTrue);
        expect(emp.linkedUser, isNotNull);
        expect(emp.linkedUser!.username, 'budi_karyawan');
        expect(emp.linkedUser!.role, 'karyawan');
        expect(emp.linkedUser!.statusUser, 'Aktif');
      });

      test(
        'EmployeeValidator memvalidasi field wajib, panjang maks, dan format',
        () {
          expect(EmployeeValidator.validateEmployeeCode(''), isNotNull);
          expect(EmployeeValidator.validateEmployeeCode('X' * 31), isNotNull);
          expect(EmployeeValidator.validateEmployeeCode('PRJ-001'), isNull);

          expect(EmployeeValidator.validateNamaKaryawan(''), isNotNull);
          expect(EmployeeValidator.validateNamaKaryawan('A' * 101), isNotNull);
          expect(EmployeeValidator.validateNamaKaryawan('Budi'), isNull);

          expect(EmployeeValidator.validateJenisKelamin(null), isNull);
          expect(EmployeeValidator.validateJenisKelamin('X'), isNotNull);
          expect(EmployeeValidator.validateJenisKelamin('P'), isNull);

          expect(EmployeeValidator.validateNoTelepon('0' * 21), isNotNull);
          expect(EmployeeValidator.validateNoTelepon('0812345678'), isNull);

          expect(
            EmployeeValidator.validateTanggalMasuk('15-01-2024'),
            isNotNull,
          );
          expect(EmployeeValidator.validateTanggalMasuk('2024-01-15'), isNull);

          expect(EmployeeValidator.validateStatus('Lainnya'), isNotNull);
          expect(EmployeeValidator.validateStatus('Tidak Aktif'), isNull);
        },
      );
    },
  );

  group('Tahap 6E.3 — AdminEmployeeService Root Paginator, Filter, CRUD & HTTP Errors', () {
    test('Fetch root paginator (tanpa wrapper message.data), search, filter, create, update, & delete', () async {
      final requests = <Uri>[];
      Map<String, dynamic>? capturedCreateBody;
      Map<String, dynamic>? capturedUpdateBody;

      final mockClient = MockClient((req) async {
        requests.add(req.url);
        if (req.method == 'GET' && req.url.path.endsWith('/employees')) {
          // ROOT PAGINATOR Laravel (tanpa wrapper message)
          return http.Response(
            jsonEncode({
              'current_page': 2,
              'last_page': 4,
              'per_page': 10,
              'total': 35,
              'data': [_employeeJson()],
            }),
            200,
          );
        }
        if (req.method == 'GET' && req.url.path.endsWith('/employees/12')) {
          return http.Response(
            jsonEncode({'data': _employeeJson(includeUser: true)}),
            200,
          );
        }
        if (req.method == 'POST' && req.url.path.endsWith('/employees')) {
          capturedCreateBody = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'message': 'Data karyawan berhasil ditambahkan.',
              'data': _employeeJson(id: 99, code: 'PRJ-099'),
            }),
            201,
          );
        }
        if (req.method == 'PUT' && req.url.path.endsWith('/employees/99')) {
          capturedUpdateBody = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'message': 'Data karyawan berhasil diperbarui.',
              'data': _employeeJson(id: 99, status: 'Tidak Aktif'),
            }),
            200,
          );
        }
        if (req.method == 'DELETE' && req.url.path.endsWith('/employees/99')) {
          return http.Response(
            jsonEncode({'message': 'Data karyawan berhasil dihapus.'}),
            200,
          );
        }
        return http.Response(jsonEncode({'message': 'Not found'}), 404);
      });

      final service = AdminEmployeeService(
        apiClient: ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-admin'),
          httpClient: mockClient,
        ),
      );

      final listRes = await service.fetchEmployees(
        idDepartment: 1,
        idPosition: 2,
        statusKaryawan: 'Aktif',
        search: 'Budi',
        page: 2,
      );
      expect(listRes.isSuccess, isTrue);
      expect(listRes.items.length, 1);
      expect(listRes.meta?.currentPage, 2);
      expect(listRes.meta?.lastPage, 4);
      expect(listRes.meta?.total, 35);
      expect(requests.last.queryParameters['id_department'], '1');
      expect(requests.last.queryParameters['id_position'], '2');
      expect(requests.last.queryParameters['status_karyawan'], 'Aktif');
      expect(requests.last.queryParameters['search'], 'Budi');
      expect(requests.last.queryParameters['page'], '2');

      final detailRes = await service.fetchEmployeeDetail(12);
      expect(detailRes.isSuccess, isTrue);
      expect(detailRes.data?.linkedUser?.username, 'budi_karyawan');

      final created = await service.createEmployee(
        employeeCode: 'PRJ-099',
        namaKaryawan: 'Siti Rahma',
        jenisKelamin: 'P',
        idDepartment: 1,
        idPosition: 2,
        unitKerja: 'Manual Konflik Harus Diabaikan',
        tanggalMasuk: '2025-02-01',
      );
      expect(created.isSuccess, isTrue);
      expect(capturedCreateBody?['id_department'], 1);
      expect(capturedCreateBody?['id_position'], 2);
      // Pastikan unit_kerja tidak bertentangan saat id_department dipilih
      expect(capturedCreateBody?['unit_kerja'], isNull);

      final updated = await service.updateEmployee(
        99,
        statusKaryawan: 'Tidak Aktif',
      );
      expect(updated.isSuccess, isTrue);
      expect(capturedUpdateBody?['status_karyawan'], 'Tidak Aktif');

      final deleted = await service.deleteEmployee(99);
      expect(deleted.isSuccess, isTrue);
    });

    test(
      'Penanganan HTTP 401, 403, 404, 422 (validasi vs relasi), dan 500',
      () async {
        var nextStatus = 401;
        var nextBody = <String, dynamic>{};
        var unauthorizedCalled = false;

        final mockClient = MockClient((req) async {
          return http.Response(jsonEncode(nextBody), nextStatus);
        });

        final service = AdminEmployeeService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
            httpClient: mockClient,
            onUnauthorized: (_) async {
              unauthorizedCalled = true;
            },
          ),
        );

        nextStatus = 401;
        nextBody = {'message': 'Unauthenticated.'};
        final r401 = await service.fetchEmployees();
        expect(r401.statusCode, 401);
        expect(unauthorizedCalled, isTrue);

        nextStatus = 403;
        nextBody = {'message': 'Akses ditolak.'};
        final r403 = await service.deleteEmployee(12);
        expect(r403.isForbidden, isTrue);

        nextStatus = 404;
        nextBody = {'message': 'Data karyawan tidak ditemukan.'};
        final r404 = await service.fetchEmployeeDetail(999);
        expect(r404.isNotFound, isTrue);

        nextStatus = 422;
        nextBody = {
          'message': 'Validasi gagal.',
          'errors': {
            'employee_code': ['Kode karyawan sudah digunakan.'],
          },
        };
        final r422Field = await service.createEmployee(
          employeeCode: 'PRJ-012',
          namaKaryawan: 'Duplikat',
        );
        expect(r422Field.isValidationError, isTrue);
        expect(
          r422Field.firstFieldError('employee_code'),
          'Kode karyawan sudah digunakan.',
        );

        // HTTP 422 non-relasi pada delete TIDAK dianggap kendala relasi
        nextStatus = 422;
        nextBody = {'message': 'Permintaan tidak valid.'};
        final r422GenericDel = await service.deleteEmployee(12);
        expect(
          AdminEmployeeService.isRelationDeleteConstraint(r422GenericDel),
          isFalse,
        );

        // HTTP 422 karena riwayat presensi -> terdeteksi sebagai kendala relasi
        nextBody = {
          'message': 'Data karyawan tidak dapat dihapus karena sudah memiliki riwayat presensi. Ubah status_karyawan menjadi Tidak Aktif sebagai gantinya.',
        };
        final r422RelDel = await service.deleteEmployee(12);
        expect(
          AdminEmployeeService.isRelationDeleteConstraint(r422RelDel),
          isTrue,
        );

        nextStatus = 500;
        nextBody = {'message': 'Server error.'};
        final r500 = await service.fetchEmployees();
        expect(r500.statusCode, 500);
      },
    );
  });

  group('Tahap 6E.3 — Widget Tests Guard, Dropdown, Form, Filter, Pagination & AdminShell', () {
    testWidgets(
      'Admin-only guard menolak HR & Karyawan pada layar Karyawan dan Form',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: AdminEmployeesScreen(key: ValueKey('emp_hr'), user: _hrUser),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Akses Khusus Administrator'), findsOneWidget);
        expect(find.text('Tambah Karyawan'), findsNothing);

        await tester.pumpWidget(
          const MaterialApp(
            home: EmployeeFormScreen(
              key: ValueKey('emp_form_karyawan'),
              user: _karyawanUser,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Akses Khusus Administrator'), findsOneWidget);
      },
    );

    testWidgets(
      'EmployeeFormScreen: validasi kosong, pilih dropdown Departemen & Jabatan, sinkronisasi unit kerja & kirim ID',
      (tester) async {
        Map<String, dynamic>? submittedPayload;

        final mockClient = MockClient((req) async {
          if (req.url.path.endsWith('/departments')) {
            return http.Response(jsonEncode(_wrappedDeptsResponse()), 200);
          }
          if (req.url.path.endsWith('/positions')) {
            return http.Response(jsonEncode(_wrappedPositionsResponse()), 200);
          }
          if (req.method == 'POST' && req.url.path.endsWith('/employees')) {
            submittedPayload = jsonDecode(req.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'message': 'Data karyawan berhasil ditambahkan.',
                'data': _employeeJson(id: 50, code: 'PRJ-050'),
              }),
              201,
            );
          }
          return http.Response(jsonEncode({'data': []}), 200);
        });

        final apiClient = ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-admin'),
          httpClient: mockClient,
        );

        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            home: EmployeeFormScreen(
              user: _adminUser,
              employeeService: AdminEmployeeService(apiClient: apiClient),
              organizationService: AdminOrganizationService(
                apiClient: apiClient,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Submit kosong -> validasi form tampil
        await tester.ensureVisible(find.text('Simpan Karyawan'));
        await tester.tap(find.text('Simpan Karyawan'));
        await tester.pumpAndSettle();
        expect(find.text('Kode karyawan wajib diisi.'), findsOneWidget);
        expect(find.text('Nama karyawan wajib diisi.'), findsOneWidget);

        // Isi kode & nama
        await tester.enterText(find.byType(TextFormField).at(0), 'PRJ-050');
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'Andi Pratama',
        );

        // Pilih dropdown Departemen -> 'Keuangan' (id_department: 2)
        final deptDropdown = find.byType(DropdownButtonFormField<int?>).at(0);
        await tester.ensureVisible(deptDropdown);
        await tester.tap(deptDropdown);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Keuangan').last);
        await tester.pumpAndSettle();

        // Info sinkronisasi unit kerja muncul otomatis
        expect(
          find.textContaining(
            'Unit Kerja otomatis disinkronkan dengan departemen terpilih: Keuangan',
          ),
          findsOneWidget,
        );

        // Pilih dropdown Jabatan -> 'Supervisor' (id_position: 3)
        final posDropdown = find.byType(DropdownButtonFormField<int?>).at(1);
        await tester.ensureVisible(posDropdown);
        await tester.tap(posDropdown);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Supervisor').last);
        await tester.pumpAndSettle();

        // Submit form
        await tester.ensureVisible(find.text('Simpan Karyawan'));
        await tester.tap(find.text('Simpan Karyawan'));
        await tester.pumpAndSettle();

        expect(submittedPayload, isNotNull);
        expect(submittedPayload!['employee_code'], 'PRJ-050');
        expect(submittedPayload!['nama_karyawan'], 'Andi Pratama');
        expect(submittedPayload!['id_department'], 2);
        expect(submittedPayload!['id_position'], 3);
        expect(submittedPayload!['unit_kerja'], isNull);
      },
    );

    testWidgets(
      'AdminEmployeesScreen: search, filter dept/jabatan/status, pagination, detail linkedUser, delete 422 -> Nonaktifkan & navigasi AdminShell',
      (tester) async {
        final queries = <Map<String, String>>[];
        var deactivated = false;

        final mockClient = MockClient((req) async {
          if (req.url.path.endsWith('/work-locations')) {
            return http.Response(jsonEncode({'data': []}), 200);
          }
          if (req.url.path.endsWith('/departments')) {
            return http.Response(jsonEncode(_wrappedDeptsResponse()), 200);
          }
          if (req.url.path.endsWith('/positions')) {
            return http.Response(jsonEncode(_wrappedPositionsResponse()), 200);
          }
          if (req.method == 'GET' && req.url.path.endsWith('/employees')) {
            queries.add(Map<String, String>.from(req.url.queryParameters));
            final page =
                int.tryParse(req.url.queryParameters['page'] ?? '1') ?? 1;
            final list = page == 1
                ? [
                    _employeeJson(
                      id: 12,
                      code: 'PRJ-012',
                      nama: 'Budi Santoso',
                      status: deactivated ? 'Tidak Aktif' : 'Aktif',
                    ),
                  ]
                : [
                    _employeeJson(
                      id: 13,
                      code: 'PRJ-013',
                      nama: 'Siti Aminah',
                      deptName: 'Keuangan',
                      posName: 'Supervisor',
                    ),
                  ];
            return http.Response(
              jsonEncode({
                'current_page': page,
                'last_page': 2,
                'per_page': 1,
                'total': 2,
                'data': list,
              }),
              200,
            );
          }
          if (req.method == 'GET' && req.url.path.endsWith('/employees/12')) {
            return http.Response(
              jsonEncode({'data': _employeeJson(id: 12, includeUser: true)}),
              200,
            );
          }
          if (req.method == 'DELETE' &&
              req.url.path.endsWith('/employees/12')) {
            return http.Response(
              jsonEncode({
                'message': 'Data karyawan tidak dapat dihapus karena sudah memiliki riwayat presensi. Ubah status_karyawan menjadi Tidak Aktif sebagai gantinya.',
              }),
              422,
            );
          }
          if (req.method == 'PUT' && req.url.path.endsWith('/employees/12')) {
            deactivated = true;
            return http.Response(
              jsonEncode({
                'message': 'Data karyawan berhasil diperbarui.',
                'data': _employeeJson(id: 12, status: 'Tidak Aktif'),
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'data': []}), 200);
        });

        final apiClient = ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-admin'),
          httpClient: mockClient,
        );
        final empService = AdminEmployeeService(apiClient: apiClient);
        final orgService = AdminOrganizationService(apiClient: apiClient);

        // Buka melalui AdminShell -> Tab Master -> Data Karyawan
        await tester.pumpWidget(
          MaterialApp(
            home: AdminShell(
              user: _adminUser,
              onLogout: () {},
              attendanceService: AttendanceService(apiClient: apiClient),
              organizationService: orgService,
              employeeService: empService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Master'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Data Karyawan'));
        await tester.pumpAndSettle();

        expect(find.text('Kelola Data Karyawan'), findsOneWidget);
        expect(find.text('Budi Santoso'), findsOneWidget);
        expect(find.text('Hal. 1 / 2'), findsOneWidget);

        // Pagination -> Halaman 2
        await tester.tap(find.text('Berikutnya'));
        await tester.pumpAndSettle();
        expect(find.text('Siti Aminah'), findsOneWidget);
        expect(queries.last['page'], '2');

        // Kembali ke halaman 1
        await tester.tap(find.text('Sebelumnya'));
        await tester.pumpAndSettle();
        expect(find.text('Budi Santoso'), findsOneWidget);

        // Search -> mengirim query search & reset page=1
        await tester.enterText(find.byType(TextField).first, 'Budi');
        await tester.tap(find.text('Cari'));
        await tester.pumpAndSettle();
        expect(queries.last['search'], 'Budi');
        expect(queries.last['page'], '1');

        // Buka detail -> tampil akun tertaut (linkedUser)
        await tester.tap(find.text('Budi Santoso'));
        await tester.pumpAndSettle();
        expect(find.text('Akun Pengguna Tertaut'), findsOneWidget);
        expect(find.text('budi_karyawan'), findsOneWidget);
        Navigator.of(tester.element(find.text('Akun Pengguna Tertaut'))).pop();
        await tester.pumpAndSettle();

        // Filter status Aktif
        await tester.tap(find.widgetWithText(ChoiceChip, 'Aktif'));
        await tester.pumpAndSettle();
        expect(queries.last['status_karyawan'], 'Aktif');

        // Hapus ditolak 422 karena riwayat -> tawarkan Nonaktifkan Karyawan
        await tester.tap(find.text('Hapus'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
        await tester.pumpAndSettle();
        expect(find.text('Karyawan Tidak Dapat Dihapus'), findsOneWidget);
        expect(find.text('Nonaktifkan Karyawan'), findsOneWidget);

        await tester.tap(find.text('Nonaktifkan Karyawan'));
        await tester.pumpAndSettle();
        expect(deactivated, isTrue);
      },
    );
  });
}
