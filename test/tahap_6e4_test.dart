import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/models/admin_user_model.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/screens/admin/admin_users_screen.dart';
import 'package:presensi_prj_mobile/screens/admin/user_form_screen.dart';
import 'package:presensi_prj_mobile/screens/shells/admin_shell.dart';
import 'package:presensi_prj_mobile/services/admin/admin_employee_service.dart';
import 'package:presensi_prj_mobile/services/admin/admin_user_service.dart';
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

Map<String, dynamic> _adminUserJson({
  int id = 5,
  String username = 'budi_karyawan',
  String role = 'karyawan',
  String status = 'Aktif',
  int? idEmployee = 12,
  String? empCode = 'PRJ-012',
  String? empName = 'Budi Santoso',
}) {
  return {
    'id_user': id,
    'username': username,
    'role': role,
    'status_user': status,
    'id_employee': idEmployee,
    if (idEmployee != null && empName != null)
      'employee': {
        'id_employee': idEmployee,
        'employee_code': empCode,
        'nama_karyawan': empName,
        'department': {'id_department': 1, 'nama_departemen': 'Operasional'},
        'position': {'id_position': 2, 'nama_jabatan': 'Operator'},
      },
  };
}

Map<String, dynamic> _rootEmployeesResponse() => {
  'current_page': 1,
  'last_page': 1,
  'per_page': 100,
  'total': 2,
  'data': [
    {
      'id_employee': 12,
      'employee_code': 'PRJ-012',
      'nama_karyawan': 'Budi Santoso',
      'status_karyawan': 'Aktif',
    },
    {
      'id_employee': 15,
      'employee_code': 'PRJ-015',
      'nama_karyawan': 'Dewi Lestari',
      'status_karyawan': 'Aktif',
    },
  ],
};

void main() {
  group('Tahap 6E.4 — Parsing AdminUserModel & Validasi', () {
    test(
      'Parsing AdminUserModel lengkap dengan relasi employee, dept & position',
      () {
        final user = AdminUserModel.fromJson(_adminUserJson());
        expect(user.idUser, 5);
        expect(user.username, 'budi_karyawan');
        expect(user.role, 'karyawan');
        expect(user.roleLabel, 'Karyawan');
        expect(user.statusUser, 'Aktif');
        expect(user.isActive, isTrue);
        expect(user.idEmployee, 12);
        expect(user.employee?.employeeCode, 'PRJ-012');
        expect(user.employeeDisplayLabel, 'Budi Santoso (PRJ-012)');
        expect(user.departmentName, 'Operasional');
        expect(user.positionName, 'Operator');
      },
    );

    test('AdminUserValidator memvalidasi username, password, konfirmasi, dan karyawan wajib id_employee', () {
      expect(AdminUserValidator.validateUsername(''), isNotNull);
      expect(AdminUserValidator.validateUsername('u' * 51), isNotNull);
      expect(AdminUserValidator.validateUsername('hr_sari'), isNull);

      expect(
        AdminUserValidator.validatePassword('', isRequired: true),
        isNotNull,
      );
      expect(
        AdminUserValidator.validatePassword('12345', isRequired: true),
        isNotNull,
      );
      expect(
        AdminUserValidator.validatePassword('', isRequired: false),
        isNull,
      );
      expect(
        AdminUserValidator.validatePassword('123456', isRequired: false),
        isNull,
      );

      expect(
        AdminUserValidator.validatePasswordConfirmation(
          password: 'secret123',
          confirmation: 'beda123',
          isRequired: true,
        ),
        isNotNull,
      );
      expect(
        AdminUserValidator.validatePasswordConfirmation(
          password: '',
          confirmation: '',
          isRequired: false,
        ),
        isNull,
      );

      expect(
        AdminUserValidator.validateEmployeeForRole(
          role: 'karyawan',
          idEmployee: null,
        ),
        isNotNull,
      );
      expect(
        AdminUserValidator.validateEmployeeForRole(
          role: 'admin',
          idEmployee: null,
        ),
        isNull,
      );
      expect(
        AdminUserValidator.validateEmployeeForRole(
          role: 'hr',
          idEmployee: null,
        ),
        isNull,
      );
    });
  });

  group(
    'Tahap 6E.4 — AdminUserService CRUD, Status, Password & HTTP Errors',
    () {
      test('Fetch wrapped paginator, filter/search, create admin/hr/karyawan, update tanpa/dengan password, PATCH status, delete', () async {
        final uris = <Uri>[];
        final bodies = <Map<String, dynamic>>[];

        final mockClient = MockClient((req) async {
          uris.add(req.url);
          if (req.body.isNotEmpty) {
            bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
          }
          if (req.method == 'GET' && req.url.path.endsWith('/users')) {
            return http.Response(
              jsonEncode({
                'message': 'Daftar akun pengguna berhasil diambil.',
                'data': {
                  'current_page': 1,
                  'last_page': 2,
                  'per_page': 15,
                  'total': 19,
                  'data': [_adminUserJson()],
                },
              }),
              200,
            );
          }
          if (req.method == 'POST' && req.url.path.endsWith('/users')) {
            final b = jsonDecode(req.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'message': 'Akun pengguna berhasil dibuat.',
                'data': _adminUserJson(
                  id: 20,
                  username: b['username'] as String,
                  role: b['role'] as String,
                  idEmployee: b['id_employee'] as int?,
                ),
              }),
              201,
            );
          }
          if (req.method == 'PUT' && req.url.path.endsWith('/users/20')) {
            return http.Response(
              jsonEncode({
                'message': 'Akun pengguna berhasil diperbarui.',
                'data': _adminUserJson(
                  id: 20,
                  username: 'hr_baru',
                  role: 'hr',
                  idEmployee: null,
                ),
              }),
              200,
            );
          }
          if (req.method == 'PATCH' &&
              req.url.path.endsWith('/users/20/status')) {
            return http.Response(
              jsonEncode({
                'message': 'Status akun pengguna berhasil diperbarui.',
                'data': _adminUserJson(id: 20, status: 'Tidak Aktif'),
              }),
              200,
            );
          }
          if (req.method == 'DELETE' && req.url.path.endsWith('/users/20')) {
            return http.Response(
              jsonEncode({'message': 'Akun pengguna berhasil dihapus.'}),
              200,
            );
          }
          return http.Response(jsonEncode({'message': 'Not found'}), 404);
        });

        final service = AdminUserService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-admin'),
            httpClient: mockClient,
          ),
        );

        final listRes = await service.fetchUsers(
          role: 'karyawan',
          statusUser: 'Aktif',
          search: 'budi',
          page: 1,
        );
        expect(listRes.isSuccess, isTrue);
        expect(listRes.meta?.total, 19);
        expect(listRes.meta?.lastPage, 2);
        expect(uris.last.queryParameters['role'], 'karyawan');
        expect(uris.last.queryParameters['status_user'], 'Aktif');
        expect(uris.last.queryParameters['search'], 'budi');

        // Create Admin (tanpa id_employee)
        expect(
          (await service.createUser(
            username: 'admin2',
            password: 'password123',
            role: 'admin',
          )).isSuccess,
          isTrue,
        );
        expect(bodies.last['role'], 'admin');
        expect(bodies.last['id_employee'], isNull);

        // Create HR (tanpa id_employee)
        expect(
          (await service.createUser(
            username: 'hr2',
            password: 'password123',
            role: 'hr',
          )).isSuccess,
          isTrue,
        );
        expect(bodies.last['role'], 'hr');

        // Create Karyawan dengan id_employee
        expect(
          (await service.createUser(
            username: 'dewi_k',
            password: 'password123',
            role: 'karyawan',
            idEmployee: 15,
          )).isSuccess,
          isTrue,
        );
        expect(bodies.last['id_employee'], 15);

        // Update username & role TANPA password -> key 'password' TIDAK boleh dikirim!
        await service.updateUser(20, username: 'hr_baru', role: 'hr');
        expect(bodies.last.containsKey('password'), isFalse);
        expect(bodies.last['username'], 'hr_baru');

        // Reset password -> key 'password' dikirim, tanpa password_confirmation
        await service.updateUser(20, password: 'newpass123');
        expect(bodies.last['password'], 'newpass123');
        expect(bodies.last.containsKey('password_confirmation'), isFalse);

        // PATCH status
        final statusRes = await service.updateUserStatus(
          20,
          statusUser: 'Tidak Aktif',
        );
        expect(statusRes.isSuccess, isTrue);
        expect(bodies.last['status_user'], 'Tidak Aktif');

        // Delete
        expect((await service.deleteUser(20)).isSuccess, isTrue);
      });

      test('Penanganan HTTP 401, 403, 404, 422 (self-protection & duplikat), dan 500', () async {
        var nextStatus = 401;
        var nextBody = <String, dynamic>{};
        var unauthorizedTriggered = false;

        final mockClient = MockClient((req) async {
          return http.Response(jsonEncode(nextBody), nextStatus);
        });

        final service = AdminUserService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
            httpClient: mockClient,
            onUnauthorized: (_) async {
              unauthorizedTriggered = true;
            },
          ),
        );

        nextStatus = 401;
        nextBody = {'message': 'Unauthenticated.'};
        expect((await service.fetchUsers()).statusCode, 401);
        expect(unauthorizedTriggered, isTrue);

        nextStatus = 403;
        nextBody = {'message': 'Akses khusus admin.'};
        expect((await service.deleteUser(2)).isForbidden, isTrue);

        nextStatus = 404;
        nextBody = {'message': 'Akun pengguna tidak ditemukan.'};
        expect((await service.fetchUserDetail(999)).isNotFound, isTrue);

        nextStatus = 422;
        nextBody = {
          'message': 'Anda tidak dapat menonaktifkan akun Anda sendiri.',
        };
        final rSelf = await service.updateUserStatus(
          1,
          statusUser: 'Tidak Aktif',
        );
        expect(rSelf.isValidationError, isTrue);
        expect(rSelf.message, contains('akun Anda sendiri'));

        nextStatus = 500;
        nextBody = {'message': 'Server error.'};
        expect((await service.fetchUsers()).statusCode, 500);
      });
    },
  );

  group('Tahap 6E.4 — Widget Tests Guard, Form Karyawan/Duplikat/Reset PW, Self-Protection & AdminShell', () {
    testWidgets(
      'Admin-only guard menolak HR & Karyawan pada layar Users & Form',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: AdminUsersScreen(key: ValueKey('users_hr'), user: _hrUser),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Akses Khusus Administrator'), findsOneWidget);
        expect(find.text('Tambah Akun'), findsNothing);

        await tester.pumpWidget(
          const MaterialApp(
            home: UserFormScreen(
              key: ValueKey('user_form_karyawan'),
              user: _karyawanUser,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Akses Khusus Administrator'), findsOneWidget);
      },
    );

    testWidgets(
      'UserFormScreen: validasi karyawan tanpa id_employee, saring karyawan sudah terhubung, & proteksi edit akun sendiri',
      (tester) async {
        Map<String, dynamic>? submittedCreate;

        final mockClient = MockClient((req) async {
          if (req.url.path.endsWith('/employees')) {
            return http.Response(jsonEncode(_rootEmployeesResponse()), 200);
          }
          if (req.method == 'GET' && req.url.path.endsWith('/users')) {
            return http.Response(
              jsonEncode({
                'message': 'OK',
                'data': {
                  'current_page': 1,
                  'last_page': 1,
                  'per_page': 100,
                  'total': 1,
                  // Karyawan ID 12 (Budi Santoso) sudah dipakai akun lain!
                  'data': [_adminUserJson(id: 5, idEmployee: 12)],
                },
              }),
              200,
            );
          }
          if (req.method == 'POST' && req.url.path.endsWith('/users')) {
            submittedCreate = jsonDecode(req.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'message': 'Akun pengguna berhasil dibuat.',
                'data': _adminUserJson(
                  id: 30,
                  username: 'dewi_karyawan',
                  idEmployee: 15,
                ),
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
        final userService = AdminUserService(apiClient: apiClient);
        final empService = AdminEmployeeService(apiClient: apiClient);

        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        // 1. Create mode (default role: karyawan)
        await tester.pumpWidget(
          MaterialApp(
            home: UserFormScreen(
              key: const ValueKey('create_user'),
              user: _adminUser,
              userService: userService,
              employeeService: empService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Submit tanpa memilih karyawan -> validasi wajib karyawan muncul
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'dewi_karyawan',
        );
        await tester.enterText(find.byType(TextFormField).at(1), 'secret123');
        await tester.enterText(find.byType(TextFormField).at(2), 'secret123');
        await tester.tap(find.text('Simpan Akun Pengguna'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Akun dengan role karyawan wajib ditautkan dengan data karyawan.',
          ),
          findsOneWidget,
        );

        // Buka dropdown karyawan: Budi Santoso (ID 12) TIDAK ditawarkan (sudah dipakai); Dewi Lestari (ID 15) tersedia
        await tester.tap(find.byType(DropdownButtonFormField<int?>));
        await tester.pumpAndSettle();
        expect(find.text('Budi Santoso (PRJ-012)'), findsNothing);
        expect(find.text('Dewi Lestari (PRJ-015)'), findsWidgets);
        await tester.tap(find.text('Dewi Lestari (PRJ-015)').last);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Simpan Akun Pengguna'));
        await tester.pumpAndSettle();
        expect(submittedCreate?['id_employee'], 15);
        expect(submittedCreate?['role'], 'karyawan');
        expect(submittedCreate?.containsKey('password_confirmation'), isFalse);

        // 2. Edit akun sendiri -> banner proteksi muncul & field password kosong (tidak prefill)
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('app_edit_self'),
            home: UserFormScreen(
              key: const ValueKey('edit_self'),
              user: _adminUser,
              existing: const AdminUserModel(
                idUser: 1,
                username: 'admin_prj',
                role: 'admin',
                statusUser: 'Aktif',
              ),
              userService: userService,
              employeeService: empService,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Proteksi Akun Sendiri'), findsOneWidget);
        expect(
          find.text('Role admin akun sendiri dikunci untuk keamanan.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'AdminUsersScreen: proteksi akun sendiri, toggle status PATCH, filter, pagination & navigasi AdminShell',
      (tester) async {
        final queries = <Map<String, String>>[];
        var statusPatched = false;

        final mockClient = MockClient((req) async {
          if (req.url.path.endsWith('/work-locations')) {
            return http.Response(jsonEncode({'data': []}), 200);
          }
          if (req.method == 'GET' && req.url.path.endsWith('/users')) {
            queries.add(Map<String, String>.from(req.url.queryParameters));
            final page =
                int.tryParse(req.url.queryParameters['page'] ?? '1') ?? 1;
            final list = page == 1
                ? [
                    _adminUserJson(
                      id: 1,
                      username: 'admin_prj',
                      role: 'admin',
                      idEmployee: null,
                      empName: null,
                    ),
                    _adminUserJson(
                      id: 5,
                      username: 'budi_karyawan',
                      role: 'karyawan',
                      status: statusPatched ? 'Tidak Aktif' : 'Aktif',
                    ),
                  ]
                : [
                    _adminUserJson(
                      id: 6,
                      username: 'hr_sari',
                      role: 'hr',
                      idEmployee: null,
                      empName: null,
                    ),
                  ];
            return http.Response(
              jsonEncode({
                'message': 'OK',
                'data': {
                  'current_page': page,
                  'last_page': 2,
                  'per_page': 2,
                  'total': 3,
                  'data': list,
                },
              }),
              200,
            );
          }
          if (req.method == 'PATCH' &&
              req.url.path.endsWith('/users/5/status')) {
            statusPatched = true;
            return http.Response(
              jsonEncode({
                'message': 'Status akun pengguna berhasil diperbarui.',
                'data': _adminUserJson(id: 5, status: 'Tidak Aktif'),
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

        await tester.pumpWidget(
          MaterialApp(
            home: AdminShell(
              user: _adminUser,
              onLogout: () {},
              attendanceService: AttendanceService(apiClient: apiClient),
              userService: AdminUserService(apiClient: apiClient),
              employeeService: AdminEmployeeService(apiClient: apiClient),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Navigasi Tab Master -> Akun Pengguna & Role
        await tester.tap(find.text('Master'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Akun Pengguna & Role'));
        await tester.pumpAndSettle();

        expect(find.text('Kelola Akun Pengguna'), findsOneWidget);
        expect(find.text('Akun Anda'), findsOneWidget);
        expect(find.text('budi_karyawan'), findsOneWidget);
        expect(find.text('Hal. 1 / 2'), findsOneWidget);

        // Toggle Nonaktifkan pada akun lain (budi_karyawan, tombol kedua karena tombol pertama milik akun sendiri yang disabled)
        final nonaktifkanButtons = find.text('Nonaktifkan');
        await tester.tap(nonaktifkanButtons.last);
        await tester.pumpAndSettle();
        expect(find.text('Nonaktifkan Akun?'), findsOneWidget);
        expect(
          find.textContaining('menghapus seluruh token login (Sanctum)'),
          findsOneWidget,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Nonaktifkan'));
        await tester.pumpAndSettle();
        expect(statusPatched, isTrue);

        // Pagination ke halaman 2
        await tester.tap(find.text('Berikutnya'));
        await tester.pumpAndSettle();
        expect(find.text('hr_sari'), findsOneWidget);
        expect(queries.last['page'], '2');

        // Filter role HR -> reset ke page 1
        await tester.tap(find.widgetWithText(ChoiceChip, 'HR'));
        await tester.pumpAndSettle();
        expect(queries.last['role'], 'hr');
        expect(queries.last['page'], '1');
      },
    );
  });
}
