import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/screens/auth/change_password_screen.dart';
import 'package:presensi_prj_mobile/screens/shells/karyawan_shell.dart';
import 'package:presensi_prj_mobile/services/attendance_service.dart';
import 'package:presensi_prj_mobile/services/auth_service.dart';
import 'package:presensi_prj_mobile/services/token_storage_service.dart';
import 'package:presensi_prj_mobile/state/auth_controller.dart';
import 'package:presensi_prj_mobile/widgets/profile_panel_view.dart';

class _InMemoryTokenStorage extends TokenStorageService {
  String? _token;
  _InMemoryTokenStorage({String? initialToken}) : _token = initialToken;

  @override
  Future<String?> getToken() async => _token;

  @override
  Future<bool> hasToken() async => _token != null && _token!.isNotEmpty;

  @override
  Future<void> saveToken(String token) async => _token = token;

  @override
  Future<void> deleteToken() async => _token = null;
}

void main() {
  group('Tahap 6C.4 — Parsing Profil & Validasi Password', () {
    test('1. Parsing data profil lengkap dari respons GET /api/profile & mergeProfile', () {
      final baseUser = UserModel.fromJson({
        'id_user': 5,
        'id_employee': 12,
        'username': 'budi_karyawan',
        'role': 'karyawan',
        'status_user': 'Aktif',
      });

      final detailed = UserModel.fromProfileResponse({
        'message': 'Profil pengguna berhasil diambil.',
        'data': {
          'id_user': 5,
          'id_employee': 12,
          'username': 'budi_karyawan',
          'role': 'karyawan',
          'status_user': 'Aktif',
          'employee': {
            'id_employee': 12,
            'nik': '3201011205980001',
            'employee_code': 'PRJ-012',
            'nama_karyawan': 'Budi Santoso',
            'email': 'budi@primaramajaya.co.id',
            'no_telepon': '081234567890',
            'unit_kerja': 'Operasional Lapangan',
            'status_karyawan': 'Aktif',
            'department': {'id_department': 2, 'nama_departemen': 'Produksi'},
            'position': {'id_position': 4, 'nama_jabatan': 'Operator Senior'},
          },
          'active_schedule': {
            'nama_jadwal': 'Jadwal Reguler',
            'jam_masuk': '08:00:00',
            'jam_pulang': '17:00:00',
            'toleransi_menit': 15,
          },
        },
      });

      final merged = baseUser.mergeProfile(detailed);
      expect(merged.namaLengkap, 'Budi Santoso');
      expect(merged.nik, '3201011205980001');
      expect(merged.employeeCode, 'PRJ-012');
      expect(merged.email, 'budi@primaramajaya.co.id');
      expect(merged.noTelepon, '081234567890');
      expect(merged.departmentName, 'Produksi');
      expect(merged.positionName, 'Operator Senior');
      expect(merged.unitKerja, 'Operasional Lapangan');
      expect(merged.statusKaryawan, 'Aktif');
      expect(merged.scheduleName, 'Jadwal Reguler');
      expect(merged.formattedOperationalHours, '08:00 - 17:00 WIB');
      expect(merged.hasEmployeeProfileData, isTrue);
    });

    test('3, 4, 5. Validasi field password, panjang minimal 6 (backend), berbeda dari lama, & konfirmasi', () {
      expect(
        PasswordChangeValidator.validateCurrentPassword(''),
        contains('wajib diisi'),
      );
      expect(
        PasswordChangeValidator.validateCurrentPassword('lama123'),
        isNull,
      );

      expect(
        PasswordChangeValidator.validateNewPassword(''),
        contains('wajib diisi'),
      );
      expect(
        PasswordChangeValidator.validateNewPassword('12345'),
        contains('minimal 6'),
      );
      expect(
        PasswordChangeValidator.validateNewPassword(
          'lama123',
          currentPassword: 'lama123',
        ),
        contains('berbeda'),
      );
      expect(
        PasswordChangeValidator.validateNewPassword(
          'baru123',
          currentPassword: 'lama123',
        ),
        isNull,
      );

      expect(
        PasswordChangeValidator.validateConfirmPassword(
          '',
          newPassword: 'baru123',
        ),
        contains('wajib diisi'),
      );
      expect(
        PasswordChangeValidator.validateConfirmPassword(
          'tidak_sama',
          newPassword: 'baru123',
        ),
        contains('tidak cocok'),
      );
      expect(
        PasswordChangeValidator.validateConfirmPassword(
          'baru123',
          newPassword: 'baru123',
        ),
        isNull,
      );
    });
  });

  group('Tahap 6C.4 — Service PUT /api/profile/password (Sukses, 422, 401, Offline)', () {
    test('6 & 7. Request PUT /api/profile/password sukses mempertahankan token lokal', () async {
      String? capturedMethod;
      String? capturedPath;
      String? capturedAuth;
      Map<String, dynamic>? capturedBody;

      final storage = _InMemoryTokenStorage(initialToken: 'tok-active-123');
      final mockClient = MockClient((request) async {
        capturedMethod = request.method;
        capturedPath = request.url.path;
        capturedAuth = request.headers['Authorization'];
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({'message': 'Password berhasil diperbarui.'}),
          200,
        );
      });

      final service = AuthService(
        tokenStorage: storage,
        apiClient: ApiClient(tokenStorage: storage, httpClient: mockClient),
      );

      final result = await service.updatePassword(
        currentPassword: 'passwordLama',
        newPassword: 'passwordBaru123',
        newPasswordConfirmation: 'passwordBaru123',
      );

      expect(result.isSuccess, isTrue);
      expect(result.statusCode, 200);
      expect(result.message, 'Password berhasil diperbarui.');
      expect(capturedMethod, 'PUT');
      expect(capturedPath, endsWith('/profile/password'));
      expect(capturedAuth, 'Bearer tok-active-123');
      expect(capturedBody, {
        'current_password': 'passwordLama',
        'new_password': 'passwordBaru123',
        'new_password_confirmation': 'passwordBaru123',
      });
      // Token lokal TIDAK dihapus karena sesi saat ini dipertahankan backend
      expect(await storage.getToken(), 'tok-active-123');
    });

    test('8. Respons HTTP 422 mem-parsing pesan dan fieldErrors password lama salah', () async {
      final storage = _InMemoryTokenStorage(initialToken: 'tok-valid');
      final mockClient = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'message': 'Password saat ini tidak sesuai.',
            'errors': {
              'current_password': ['Password saat ini tidak sesuai.'],
            },
          }),
          422,
        );
      });

      final service = AuthService(
        tokenStorage: storage,
        apiClient: ApiClient(tokenStorage: storage, httpClient: mockClient),
      );

      final result = await service.updatePassword(
        currentPassword: 'salahPassword',
        newPassword: 'passwordBaru123',
        newPasswordConfirmation: 'passwordBaru123',
      );

      expect(result.isSuccess, isFalse);
      expect(result.statusCode, 422);
      expect(result.errorType, ApiErrorType.validation);
      expect(result.message, 'Password saat ini tidak sesuai.');
      expect(
        result.fieldErrors['current_password']?.first,
        'Password saat ini tidak sesuai.',
      );
    });

    test('9. Respons HTTP 401 memicu force logout pada AuthController dan menghapus token', () async {
      final storage = _InMemoryTokenStorage(initialToken: 'tok-expired');
      final mockClient = MockClient((_) async {
        return http.Response(jsonEncode({'message': 'Unauthenticated.'}), 401);
      });

      final apiClient = ApiClient(
        tokenStorage: storage,
        httpClient: mockClient,
      );
      final controller = AuthController(
        tokenStorage: storage,
        apiClient: apiClient,
      );
      controller.setAuthenticatedUser(
        const UserModel(
          idUser: 5,
          idEmployee: 12,
          username: 'budi_karyawan',
          role: 'karyawan',
        ),
      );

      final res = await controller.changePassword(
        currentPassword: 'passwordLama',
        newPassword: 'passwordBaru123',
        newPasswordConfirmation: 'passwordBaru123',
      );

      expect(res.isSuccess, isFalse);
      expect(res.statusCode, 401);
      expect(res.errorType, ApiErrorType.unauthorized);
      expect(controller.status, AuthStatus.unauthenticated);
      expect(await storage.getToken(), isNull);
    });

    test('10. Respons offline (SocketException) ditangani aman tanpa menghapus token', () async {
      final storage = _InMemoryTokenStorage(initialToken: 'tok-keep');
      final mockClient = MockClient(
        (_) async => throw const SocketException('Network unreachable'),
      );

      final service = AuthService(
        tokenStorage: storage,
        apiClient: ApiClient(tokenStorage: storage, httpClient: mockClient),
      );

      final res = await service.updatePassword(
        currentPassword: 'passwordLama',
        newPassword: 'passwordBaru123',
        newPasswordConfirmation: 'passwordBaru123',
      );

      expect(res.isSuccess, isFalse);
      expect(res.errorType, ApiErrorType.networkOffline);
      expect(res.message, contains('Tidak dapat terhubung'));
      expect(await storage.getToken(), 'tok-keep');
    });
  });

  group('Tahap 6C.4 — Widget Tests (Profil, ChangePasswordScreen, Navigasi, Logout)', () {
    testWidgets(
      '2. ProfilePanelView menampilkan seluruh data profil aktual dan tidak menampilkan field kosong',
      (tester) async {
        const fullUser = UserModel(
          idUser: 5,
          idEmployee: 12,
          username: 'budi_karyawan',
          role: 'karyawan',
          statusUser: 'Aktif',
          namaLengkap: 'Budi Santoso',
          nik: '3201011205980001',
          employeeCode: 'PRJ-012',
          email: 'budi@primaramajaya.co.id',
          noTelepon: '081234567890',
          departmentName: 'Produksi',
          positionName: 'Operator Senior',
          unitKerja: 'Operasional Lapangan',
          statusKaryawan: 'Aktif',
          scheduleName: 'Jadwal Reguler',
          jamMasuk: '08:00:00',
          jamPulang: '17:00:00',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ProfilePanelView(
                user: fullUser,
                onLogout: () {},
                onChangePassword: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Profil Karyawan'), findsOneWidget);
        expect(find.text('Budi Santoso'), findsWidgets);
        expect(find.text('3201011205980001'), findsOneWidget);
        expect(find.text('PRJ-012'), findsOneWidget);
        expect(find.text('budi@primaramajaya.co.id'), findsOneWidget);
        expect(find.text('081234567890'), findsOneWidget);
        expect(find.text('Produksi'), findsOneWidget);
        expect(find.text('Operator Senior'), findsOneWidget);
        expect(find.text('Operasional Lapangan'), findsOneWidget);

        // Uji akun tanpa data kepegawaian -> bagian Profil Karyawan tidak ditampilkan (tanpa dummy)
        const adminOnlyUser = UserModel(
          idUser: 1,
          username: 'admin_prj',
          role: 'admin',
          statusUser: 'Aktif',
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ProfilePanelView(user: adminOnlyUser, onLogout: () {}),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Profil Karyawan'), findsNothing);
        expect(find.text('Informasi Akun'), findsOneWidget);
        expect(find.text('admin_prj'), findsOneWidget);
      },
    );

    testWidgets(
      'ChangePasswordScreen memvalidasi input, toggle visibility, kirim PUT, dan bersihkan input saat sukses',
      (tester) async {
        final storage = _InMemoryTokenStorage(initialToken: 'tok-ok');
        final mockClient = MockClient((_) async {
          return http.Response(
            jsonEncode({'message': 'Password berhasil diperbarui.'}),
            200,
          );
        });
        final authService = AuthService(
          tokenStorage: storage,
          apiClient: ApiClient(tokenStorage: storage, httpClient: mockClient),
        );

        await tester.pumpWidget(
          MaterialApp(home: ChangePasswordScreen(authService: authService)),
        );
        await tester.pumpAndSettle();

        // Submit kosong -> tampil pesan validasi wajib diisi
        await tester.tap(find.text('Simpan Password Baru'));
        await tester.pumpAndSettle();
        expect(find.text('Password lama wajib diisi.'), findsOneWidget);
        expect(find.text('Password baru wajib diisi.'), findsOneWidget);
        expect(
          find.text('Konfirmasi password baru wajib diisi.'),
          findsOneWidget,
        );

        // Uji visibility toggle
        await tester.tap(find.byTooltip('Tampilkan password lama'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Sembunyikan password lama'), findsOneWidget);

        // Isi password valid dan submit
        await tester.enterText(
          find.byKey(const Key('field_current_password')),
          'lama123',
        );
        await tester.enterText(
          find.byKey(const Key('field_new_password')),
          'baru1234',
        );
        await tester.enterText(
          find.byKey(const Key('field_confirm_password')),
          'baru1234',
        );
        await tester.tap(find.text('Simpan Password Baru'));
        await tester.pumpAndSettle();

        // Banner sukses tampil, input dibersihkan, dan token tetap aktif
        expect(
          find.textContaining('Password berhasil diperbarui.'),
          findsWidgets,
        );
        final currentField = tester.widget<TextFormField>(
          find.byKey(const Key('field_current_password')),
        );
        expect(currentField.controller?.text, isEmpty);
        expect(await storage.getToken(), 'tok-ok');
      },
    );

    testWidgets(
      '11 & 12. KaryawanShell tab Profil membuka ChangePasswordScreen dan Logout tetap berfungsi',
      (tester) async {
        tester.view.physicalSize = const Size(420, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var logoutCalled = false;
        final storage = _InMemoryTokenStorage(initialToken: 'tok');
        final apiClient = ApiClient(
          tokenStorage: storage,
          httpClient: MockClient(
            (_) async => http.Response(jsonEncode({'data': []}), 200),
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: KaryawanShell(
              user: const UserModel(
                idUser: 5,
                idEmployee: 12,
                username: 'budi_karyawan',
                role: 'karyawan',
                statusUser: 'Aktif',
                namaLengkap: 'Budi Santoso',
                departmentName: 'Produksi',
              ),
              onLogout: () => logoutCalled = true,
              attendanceService: AttendanceService(apiClient: apiClient),
              authService: AuthService(
                tokenStorage: storage,
                apiClient: apiClient,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Buka tab Profil
        await tester.tap(find.text('Profil'));
        await tester.pumpAndSettle();
        expect(find.text('Profil Karyawan'), findsWidgets);
        expect(find.text('Ubah Password'), findsOneWidget);

        // Navigasi ke halaman Ubah Password
        await tester.scrollUntilVisible(
          find.text('Ubah Password'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('Ubah Password'));
        await tester.pumpAndSettle();
        expect(find.byType(ChangePasswordScreen), findsOneWidget);

        // Kembali ke tab Profil lalu uji tombol Logout
        await tester.pageBack();
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Keluar dari Akun (Logout)'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('Keluar dari Akun (Logout)'));
        await tester.pumpAndSettle();
        expect(find.text('Keluar Akun'), findsOneWidget);

        await tester.tap(find.text('Keluar'));
        await tester.pumpAndSettle();
        expect(logoutCalled, isTrue);
      },
    );
  });
}
