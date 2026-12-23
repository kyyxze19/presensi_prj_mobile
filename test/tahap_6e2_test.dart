import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/models/department_model.dart';
import 'package:presensi_prj_mobile/models/position_model.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/screens/admin/admin_departments_screen.dart';
import 'package:presensi_prj_mobile/screens/admin/admin_positions_screen.dart';
import 'package:presensi_prj_mobile/screens/admin/department_form_screen.dart';
import 'package:presensi_prj_mobile/screens/admin/position_form_screen.dart';
import 'package:presensi_prj_mobile/screens/shells/admin_shell.dart';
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

Map<String, dynamic> _deptJson({
  int id = 1,
  String kode = 'DEPT-OPS',
  String nama = 'Operasional',
  String? deskripsi = 'Unit operasional harian',
  String status = 'Aktif',
  int employeesCount = 12,
}) {
  return {
    'id_department': id,
    'kode_departemen': kode,
    'nama_departemen': nama,
    'deskripsi': deskripsi,
    'status_departemen': status,
    'employees_count': employeesCount,
  };
}

Map<String, dynamic> _posJson({
  int id = 1,
  String kode = 'JAB-SPV',
  String nama = 'Supervisor',
  String? level = 'Supervisor',
  String? deskripsi = 'Penanggung jawab shift',
  String status = 'Aktif',
  int employeesCount = 5,
}) {
  return {
    'id_position': id,
    'kode_jabatan': kode,
    'nama_jabatan': nama,
    'level_jabatan': level,
    'deskripsi': deskripsi,
    'status_jabatan': status,
    'employees_count': employeesCount,
  };
}

void main() {
  group('Tahap 6E.2 — Parsing Model & Validasi Form', () {
    test(
      'Parsing DepartmentModel & PositionModel lengkap beserta isActive',
      () {
        final dept = DepartmentModel.fromJson(_deptJson());
        expect(dept.idDepartment, 1);
        expect(dept.kodeDepartemen, 'DEPT-OPS');
        expect(dept.namaDepartemen, 'Operasional');
        expect(dept.deskripsi, 'Unit operasional harian');
        expect(dept.statusDepartemen, 'Aktif');
        expect(dept.employeesCount, 12);
        expect(dept.isActive, isTrue);

        final pos = PositionModel.fromJson(_posJson(status: 'Tidak Aktif'));
        expect(pos.idPosition, 1);
        expect(pos.kodeJabatan, 'JAB-SPV');
        expect(pos.namaJabatan, 'Supervisor');
        expect(pos.levelJabatan, 'Supervisor');
        expect(pos.statusJabatan, 'Tidak Aktif');
        expect(pos.employeesCount, 5);
        expect(pos.isActive, isFalse);
      },
    );

    test(
      'Validator Department & Position menolak kosong dan melebihi batas',
      () {
        expect(DepartmentValidator.validateKode(''), isNotNull);
        expect(DepartmentValidator.validateKode('A' * 31), isNotNull);
        expect(DepartmentValidator.validateKode('DEPT-01'), isNull);

        expect(DepartmentValidator.validateNama(''), isNotNull);
        expect(DepartmentValidator.validateNama('A' * 101), isNotNull);
        expect(DepartmentValidator.validateNama('Produksi'), isNull);

        expect(PositionValidator.validateKode(''), isNotNull);
        expect(PositionValidator.validateNama(''), isNotNull);
        expect(PositionValidator.validateLevel('L' * 51), isNotNull);
        expect(PositionValidator.validateLevel('Manager'), isNull);
        expect(PositionValidator.validateStatus('Invalid'), isNotNull);
        expect(PositionValidator.validateStatus('Aktif'), isNull);
      },
    );
  });

  group(
    'Tahap 6E.2 — AdminOrganizationService CRUD, Paginator & HTTP Errors',
    () {
      test('Fetch wrapped paginator, filter status, create, update, & delete Departments dan Positions', () async {
        final recorded = <String>[];
        final mockClient = MockClient((req) async {
          recorded.add('${req.method} ${req.url.path}?${req.url.query}');
          if (req.method == 'GET' && req.url.path.endsWith('/departments')) {
            return http.Response(
              jsonEncode({
                'message': 'Daftar departemen berhasil diambil.',
                'data': {
                  'current_page': 2,
                  'last_page': 3,
                  'per_page': 15,
                  'total': 34,
                  'data': [_deptJson()],
                },
              }),
              200,
            );
          }
          if (req.method == 'POST' && req.url.path.endsWith('/departments')) {
            final body = jsonDecode(req.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'message': 'Departemen berhasil ditambahkan.',
                'data': _deptJson(
                  id: 9,
                  kode: body['kode_departemen'] as String,
                  nama: body['nama_departemen'] as String,
                ),
              }),
              201,
            );
          }
          if (req.method == 'PUT' && req.url.path.endsWith('/departments/9')) {
            return http.Response(
              jsonEncode({
                'message': 'Departemen berhasil diperbarui.',
                'data': _deptJson(id: 9, status: 'Tidak Aktif'),
              }),
              200,
            );
          }
          if (req.method == 'DELETE' &&
              req.url.path.endsWith('/departments/9')) {
            return http.Response(
              jsonEncode({'message': 'Departemen berhasil dihapus.'}),
              200,
            );
          }
          if (req.method == 'GET' && req.url.path.endsWith('/positions')) {
            return http.Response(
              jsonEncode({
                'message': 'Daftar jabatan berhasil diambil.',
                'data': {
                  'current_page': 1,
                  'last_page': 2,
                  'per_page': 15,
                  'total': 18,
                  'data': [_posJson()],
                },
              }),
              200,
            );
          }
          if (req.method == 'POST' && req.url.path.endsWith('/positions')) {
            return http.Response(
              jsonEncode({
                'message': 'Jabatan berhasil ditambahkan.',
                'data': _posJson(id: 7),
              }),
              201,
            );
          }
          if (req.method == 'PUT' && req.url.path.endsWith('/positions/7')) {
            return http.Response(
              jsonEncode({
                'message': 'Jabatan berhasil diperbarui.',
                'data': _posJson(id: 7, status: 'Tidak Aktif'),
              }),
              200,
            );
          }
          if (req.method == 'DELETE' && req.url.path.endsWith('/positions/7')) {
            return http.Response(
              jsonEncode({'message': 'Jabatan berhasil dihapus.'}),
              200,
            );
          }
          return http.Response(jsonEncode({'message': 'Not found'}), 404);
        });

        final service = AdminOrganizationService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-admin'),
            httpClient: mockClient,
          ),
        );

        final deptList = await service.fetchDepartments(
          statusDepartemen: 'Aktif',
          page: 2,
        );
        expect(deptList.isSuccess, isTrue);
        expect(deptList.items.length, 1);
        expect(deptList.meta?.currentPage, 2);
        expect(deptList.meta?.lastPage, 3);
        expect(deptList.meta?.total, 34);
        expect(deptList.meta?.hasPreviousPage, isTrue);
        expect(deptList.meta?.hasNextPage, isTrue);
        expect(recorded.last, contains('status_departemen=Aktif'));

        final deptCreated = await service.createDepartment(
          kodeDepartemen: 'DEPT-IT',
          namaDepartemen: 'Teknologi Informasi',
        );
        expect(deptCreated.isSuccess, isTrue);
        expect(deptCreated.data?.idDepartment, 9);

        final deptUpdated = await service.updateDepartment(
          9,
          statusDepartemen: 'Tidak Aktif',
        );
        expect(deptUpdated.isSuccess, isTrue);
        expect(deptUpdated.data?.isActive, isFalse);

        final deptDeleted = await service.deleteDepartment(9);
        expect(deptDeleted.isSuccess, isTrue);

        final posList = await service.fetchPositions(statusJabatan: 'Aktif');
        expect(posList.isSuccess, isTrue);
        expect(posList.meta?.total, 18);
        expect(recorded.last, contains('status_jabatan=Aktif'));

        expect(
          (await service.createPosition(
            kodeJabatan: 'JAB-IT',
            namaJabatan: 'Programmer',
            levelJabatan: 'Staff',
          )).isSuccess,
          isTrue,
        );
        expect(
          (await service.updatePosition(
            7,
            statusJabatan: 'Tidak Aktif',
          )).isSuccess,
          isTrue,
        );
        expect((await service.deletePosition(7)).isSuccess, isTrue);
      });

      test('Penanganan HTTP 401, 403, 422 (fieldErrors), dan 500', () async {
        var nextStatus = 401;
        var unauthorizedTriggered = false;

        final mockClient = MockClient((req) async {
          if (nextStatus == 401) {
            return http.Response(
              jsonEncode({'message': 'Unauthenticated.'}),
              401,
            );
          }
          if (nextStatus == 403) {
            return http.Response(
              jsonEncode({'message': 'Akses khusus admin.'}),
              403,
            );
          }
          if (nextStatus == 422) {
            return http.Response(
              jsonEncode({
                'message': 'Validasi gagal.',
                'errors': {
                  'kode_departemen': ['Kode departemen sudah digunakan.'],
                },
              }),
              422,
            );
          }
          return http.Response(jsonEncode({'message': 'Server error.'}), 500);
        });

        final service = AdminOrganizationService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
            httpClient: mockClient,
            onUnauthorized: (_) async {
              unauthorizedTriggered = true;
            },
          ),
        );

        nextStatus = 401;
        final r401 = await service.fetchDepartments();
        expect(r401.isSuccess, isFalse);
        expect(r401.statusCode, 401);
        expect(unauthorizedTriggered, isTrue);

        nextStatus = 403;
        final r403 = await service.deleteDepartment(1);
        expect(r403.isForbidden, isTrue);

        nextStatus = 422;
        final r422 = await service.createDepartment(
          kodeDepartemen: 'DUP',
          namaDepartemen: 'Duplikat',
        );
        expect(r422.isValidationError, isTrue);
        expect(
          r422.firstFieldError('kode_departemen'),
          'Kode departemen sudah digunakan.',
        );

        nextStatus = 500;
        final r500 = await service.fetchPositions();
        expect(r500.isSuccess, isFalse);
        expect(r500.statusCode, 500);
      });
    },
  );

  group(
    'Tahap 6E.2 — Widget Tests CRUD, Guard RBAC, Pagination & AdminShell',
    () {
      testWidgets(
        'Admin-only guard menolak HR & Karyawan pada layar Departemen dan Jabatan',
        (tester) async {
          await tester.pumpWidget(
            const MaterialApp(
              home: AdminDepartmentsScreen(
                key: ValueKey('dept_hr'),
                user: _hrUser,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Akses Khusus Administrator'), findsOneWidget);
          expect(find.text('Tambah Departemen'), findsNothing);

          await tester.pumpWidget(
            const MaterialApp(
              home: AdminPositionsScreen(
                key: ValueKey('pos_karyawan'),
                user: _karyawanUser,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Akses Khusus Administrator'), findsOneWidget);
          expect(find.text('Tambah Jabatan'), findsNothing);
        },
      );

      testWidgets(
        'AdminDepartmentsScreen: filter status, pagination, detail, hapus 422 -> tawarkan Nonaktifkan',
        (tester) async {
          final requests = <String>[];
          var deactivated = false;

          final mockClient = MockClient((req) async {
            requests.add('${req.method} ${req.url.path}?${req.url.query}');
            if (req.method == 'GET' && req.url.path.endsWith('/departments')) {
              final page =
                  int.tryParse(req.url.queryParameters['page'] ?? '1') ?? 1;
              final list = page == 1
                  ? [
                      _deptJson(
                        id: 1,
                        kode: 'DEPT-OPS',
                        nama: 'Operasional',
                        status: deactivated ? 'Tidak Aktif' : 'Aktif',
                        employeesCount: 14,
                      ),
                    ]
                  : [
                      _deptJson(
                        id: 2,
                        kode: 'DEPT-FIN',
                        nama: 'Keuangan',
                        employeesCount: 4,
                      ),
                    ];
              return http.Response(
                jsonEncode({
                  'message': 'OK',
                  'data': {
                    'current_page': page,
                    'last_page': 2,
                    'per_page': 1,
                    'total': 2,
                    'data': list,
                  },
                }),
                200,
              );
            }
            if (req.method == 'DELETE' &&
                req.url.path.endsWith('/departments/1')) {
              return http.Response(
                jsonEncode({
                  'message': 'Departemen tidak dapat dihapus karena masih digunakan data lain.',
                }),
                422,
              );
            }
            if (req.method == 'PUT' &&
                req.url.path.endsWith('/departments/1')) {
              deactivated = true;
              return http.Response(
                jsonEncode({
                  'message': 'Departemen berhasil diperbarui.',
                  'data': _deptJson(id: 1, status: 'Tidak Aktif'),
                }),
                200,
              );
            }
            return http.Response(jsonEncode({'data': _deptJson()}), 200);
          });

          final service = AdminOrganizationService(
            apiClient: ApiClient(
              tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-admin'),
              httpClient: mockClient,
            ),
          );

          await tester.pumpWidget(
            MaterialApp(
              home: AdminDepartmentsScreen(user: _adminUser, service: service),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Operasional'), findsOneWidget);
          expect(find.text('14 karyawan'), findsOneWidget);
          expect(find.text('Hal. 1 / 2'), findsOneWidget);

          // Uji Pagination -> halaman 2
          await tester.tap(find.text('Berikutnya'));
          await tester.pumpAndSettle();
          expect(find.text('Keuangan'), findsOneWidget);
          expect(find.text('Hal. 2 / 2'), findsOneWidget);

          // Kembali ke halaman 1
          await tester.tap(find.text('Sebelumnya'));
          await tester.pumpAndSettle();
          expect(find.text('Operasional'), findsOneWidget);

          // Filter status Aktif -> reset ke page 1
          await tester.tap(find.widgetWithText(ChoiceChip, 'Aktif'));
          await tester.pumpAndSettle();
          expect(requests.last, contains('status_departemen=Aktif'));

          // Hapus ditolak 422 -> dialog blokir menawarkan "Nonaktifkan Departemen"
          await tester.tap(find.text('Hapus'));
          await tester.pumpAndSettle();
          expect(find.text('Hapus Departemen?'), findsOneWidget);

          await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
          await tester.pumpAndSettle();
          expect(find.text('Departemen Tidak Dapat Dihapus'), findsOneWidget);
          expect(find.text('Nonaktifkan Departemen'), findsOneWidget);

          await tester.tap(find.text('Nonaktifkan Departemen'));
          await tester.pumpAndSettle();
          expect(deactivated, isTrue);
        },
      );

      testWidgets(
        'Form validation Departemen & Jabatan + error 422 inline + navigasi AdminShell Tab Master',
        (tester) async {
          final mockClient = MockClient((req) async {
            if (req.url.path.endsWith('/work-locations')) {
              return http.Response(jsonEncode({'data': []}), 200);
            }
            if (req.method == 'POST' && req.url.path.endsWith('/departments')) {
              return http.Response(
                jsonEncode({
                  'message': 'Validasi gagal.',
                  'errors': {
                    'kode_departemen': ['Kode departemen sudah digunakan.'],
                  },
                }),
                422,
              );
            }
            if (req.method == 'GET' && req.url.path.endsWith('/positions')) {
              return http.Response(
                jsonEncode({
                  'message': 'OK',
                  'data': {
                    'current_page': 1,
                    'last_page': 1,
                    'per_page': 15,
                    'total': 1,
                    'data': [_posJson()],
                  },
                }),
                200,
              );
            }
            return http.Response(
              jsonEncode({
                'message': 'OK',
                'data': {
                  'current_page': 1,
                  'last_page': 1,
                  'per_page': 15,
                  'total': 1,
                  'data': [_deptJson()],
                },
              }),
              200,
            );
          });

          final apiClient = ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-admin'),
            httpClient: mockClient,
          );
          final orgService = AdminOrganizationService(apiClient: apiClient);

          // 1. Validasi form kosong + 422 inline pada DepartmentFormScreen
          await tester.pumpWidget(
            MaterialApp(
              home: DepartmentFormScreen(user: _adminUser, service: orgService),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('Simpan Departemen'));
          await tester.pumpAndSettle();
          expect(find.text('Kode departemen wajib diisi.'), findsOneWidget);
          expect(find.text('Nama departemen wajib diisi.'), findsOneWidget);

          await tester.enterText(find.byType(TextFormField).at(0), 'DEPT-DUP');
          await tester.enterText(
            find.byType(TextFormField).at(1),
            'Operasional',
          );
          await tester.tap(find.text('Simpan Departemen'));
          await tester.pumpAndSettle();
          expect(find.text('Kode departemen sudah digunakan.'), findsOneWidget);

          // 2. Validasi form kosong pada PositionFormScreen
          await tester.pumpWidget(
            MaterialApp(
              home: PositionFormScreen(user: _adminUser, service: orgService),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Simpan Jabatan'));
          await tester.pumpAndSettle();
          expect(find.text('Kode jabatan wajib diisi.'), findsOneWidget);
          expect(find.text('Nama jabatan wajib diisi.'), findsOneWidget);

          // 3. Navigasi AdminShell -> Tab Master -> buka menu Jabatan
          await tester.pumpWidget(
            MaterialApp(
              home: AdminShell(
                user: _adminUser,
                onLogout: () {},
                attendanceService: AttendanceService(apiClient: apiClient),
                organizationService: orgService,
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('Master'));
          await tester.pumpAndSettle();
          expect(find.text('Departemen'), findsOneWidget);
          expect(find.text('Jabatan'), findsOneWidget);

          await tester.tap(find.text('Jabatan'));
          await tester.pumpAndSettle();
          expect(find.text('Kelola Jabatan'), findsOneWidget);
          expect(find.text('Supervisor'), findsOneWidget);
        },
      );
    },
  );
}
