import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/models/activity_log_model.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/screens/admin/admin_activity_logs_screen.dart';
import 'package:presensi_prj_mobile/screens/shells/admin_shell.dart';
import 'package:presensi_prj_mobile/services/admin/admin_activity_log_service.dart';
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

Map<String, dynamic> _activityLogJson({
  int idLog = 101,
  int? idUser = 1,
  String? role = 'admin',
  String aksi = 'holiday.created',
  String modul = 'holidays',
  String? targetType = r'App\Models\Holiday',
  int? targetId = 8,
  String? deskripsi = 'Admin menambahkan hari libur Hari Kemerdekaan RI.',
  Map<String, dynamic>? metadata = const {'tanggal': '2026-08-17'},
  String? ipAddress = '192.168.1.157',
  String? userAgent = 'Dart/3.0 (dart:io)',
  String createdAt = '2026-12-22T09:15:30.000000Z',
  Map<String, dynamic>? user,
}) {
  return {
    'id_log': idLog,
    'id_user': idUser,
    'role': role,
    'aksi': aksi,
    'modul': modul,
    'target_type': targetType,
    'target_id': targetId,
    'deskripsi': deskripsi,
    'metadata': metadata,
    'ip_address': ipAddress,
    'user_agent': userAgent,
    'created_at': createdAt,
    'user':
        user ??
        (idUser != null
            ? {
                'id_user': idUser,
                'username': 'admin_prj',
                'role': role ?? 'admin',
              }
            : null),
  };
}

Map<String, dynamic> _wrappedPage(
  List<Map<String, dynamic>> rows, {
  int currentPage = 1,
  int lastPage = 1,
  int perPage = 20,
  int? total,
}) {
  return {
    'message': 'Daftar activity log berhasil diambil.',
    'data': {
      'current_page': currentPage,
      'last_page': lastPage,
      'per_page': perPage,
      'total': total ?? rows.length,
      'data': rows,
    },
  };
}

void main() {
  group('Tahap 6E.8 — Parsing ActivityLogModel', () {
    test('Parsing lengkap seluruh field aktual App\\Models\\ActivityLog & relasi user', () {
      final model = ActivityLogModel.fromJson(_activityLogJson());

      expect(model.idLog, 101);
      expect(model.idUser, 1);
      expect(model.role, 'admin');
      expect(model.roleLabel, 'Admin');
      expect(model.aksi, 'holiday.created');
      expect(model.modul, 'holidays');
      expect(model.shortTargetType, 'Holiday');
      expect(model.targetId, '8');
      expect(model.deskripsi, contains('Hari Kemerdekaan RI'));
      expect(model.hasMetadata, isTrue);
      expect(model.ipAddress, '192.168.1.157');
      expect(model.userAgent, 'Dart/3.0 (dart:io)');
      expect(model.actorDisplayLabel, 'admin_prj');
      expect(model.formattedCreatedAt, isNot('-'));
    });

    test('Fallback aman ketika user & metadata bernilai null', () {
      final model = ActivityLogModel.fromJson(
        _activityLogJson(
          idLog: 200,
          idUser: null,
          role: 'hr',
          metadata: null,
          targetType: null,
          targetId: null,
          user: null,
        ),
      );

      expect(model.actorDisplayLabel, 'Sistem');
      expect(model.roleLabel, 'HR');
      expect(model.hasMetadata, isFalse);
      expect(model.shortTargetType, isNull);
    });
  });

  group('Tahap 6E.8 — AdminActivityLogService (Read-Only, Filter, Pagination & Error)', () {
    test('GET list mengirim seluruh filter yang didukung & parsing wrapped pagination', () async {
      Uri? capturedUri;
      String? capturedMethod;

      final client = MockClient((req) async {
        capturedUri = req.url;
        capturedMethod = req.method;
        return http.Response(
          jsonEncode(
            _wrappedPage(
              [_activityLogJson(idLog: 101)],
              currentPage: 2,
              lastPage: 4,
              perPage: 20,
              total: 75,
            ),
          ),
          200,
        );
      });

      final service = AdminActivityLogService(
        tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
        client: client,
      );

      final res = await service.fetchActivityLogs(
        modul: 'holidays',
        aksi: 'holiday.created',
        idUser: 1,
        role: 'admin',
        tanggalMulai: '2026-12-01',
        tanggalSelesai: '2026-12-31',
        page: 2,
        perPage: 20,
      );

      expect(capturedMethod, 'GET');
      expect(res.isSuccess, isTrue);
      expect(res.items, hasLength(1));
      expect(res.meta?.currentPage, 2);
      expect(res.meta?.lastPage, 4);
      expect(res.meta?.total, 75);
      expect(capturedUri?.queryParameters['modul'], 'holidays');
      expect(capturedUri?.queryParameters['aksi'], 'holiday.created');
      expect(capturedUri?.queryParameters['id_user'], '1');
      expect(capturedUri?.queryParameters['role'], 'admin');
      expect(capturedUri?.queryParameters['tanggal_mulai'], '2026-12-01');
      expect(capturedUri?.queryParameters['tanggal_selesai'], '2026-12-31');
      expect(capturedUri?.queryParameters['page'], '2');
      expect(capturedUri?.queryParameters['per_page'], '20');
    });

    test(
      'GET detail mengambil 1 entri activity log beserta metadata',
      () async {
        final client = MockClient((req) async {
          if (req.method == 'GET' &&
              req.url.path.endsWith('/activity-logs/101')) {
            return http.Response(
              jsonEncode({
                'message': 'Detail activity log berhasil diambil.',
                'data': _activityLogJson(
                  idLog: 101,
                  metadata: {'before': 'Aktif', 'after': 'Tidak Aktif'},
                ),
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        });

        final service = AdminActivityLogService(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
          client: client,
        );

        final res = await service.fetchActivityLogDetail(101);
        expect(res.isSuccess, isTrue);
        expect(res.data?.idLog, 101);
        expect((res.data?.metadata as Map)['after'], 'Tidak Aktif');
      },
    );

    test(
      'Penanganan HTTP 401, 403, 404, 422, 500 pada AdminActivityLogService',
      () async {
        for (final entry in {
          401: ApiErrorType.unauthorized,
          403: ApiErrorType.forbidden,
          404: ApiErrorType.notFound,
          422: ApiErrorType.validation,
          500: ApiErrorType.serverError,
        }.entries) {
          final client = MockClient(
            (_) async => http.Response(
              jsonEncode({'message': 'Error ${entry.key}'}),
              entry.key,
            ),
          );
          final service = AdminActivityLogService(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
            client: client,
          );
          final res = await service.fetchActivityLogs();
          expect(res.isSuccess, isFalse);
          expect(res.statusCode, entry.key);
          expect(res.errorType, entry.value);
        }
      },
    );
  });

  group('Tahap 6E.8 — Widget Tests Activity Logs (Read-Only), RBAC & Finalisasi AdminShell', () {
    testWidgets(
      'AdminActivityLogsScreen: read-only, filter role/modul/aksi, pagination, & detail bottom sheet',
      (tester) async {
        final requests = <String>[];

        final client = MockClient((req) async {
          requests.add('${req.method} ${req.url.path}?${req.url.query}');
          if (req.method == 'GET' && req.url.path.endsWith('/users')) {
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
                      'id_user': 1,
                      'username': 'admin_prj',
                      'role': 'admin',
                      'status_user': 'Aktif',
                    },
                  ],
                },
              }),
              200,
            );
          }
          if (req.method == 'GET' && req.url.path.endsWith('/activity-logs')) {
            final page =
                int.tryParse(req.url.queryParameters['page'] ?? '1') ?? 1;
            return http.Response(
              jsonEncode(
                _wrappedPage(
                  [
                    _activityLogJson(
                      idLog: page == 1 ? 101 : 102,
                      aksi: page == 1 ? 'holiday.created' : 'auth.login',
                      modul: page == 1 ? 'holidays' : 'auth',
                    ),
                  ],
                  currentPage: page,
                  lastPage: 2,
                  total: 35,
                ),
              ),
              200,
            );
          }
          if (req.method == 'GET' &&
              req.url.path.endsWith('/activity-logs/101')) {
            return http.Response(
              jsonEncode({'data': _activityLogJson(idLog: 101)}),
              200,
            );
          }
          return http.Response('{}', 404);
        });

        final tokenStorage = _InMemoryTokenStorage(initialToken: 'tok');
        final apiClient = ApiClient(
          tokenStorage: tokenStorage,
          httpClient: client,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: AdminActivityLogsScreen(
              user: _adminUser,
              activityLogService: AdminActivityLogService(apiClient: apiClient),
              userService: AdminUserService(apiClient: apiClient),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Pastikan STRICTLY READ-ONLY (tidak ada FAB, Tambah, Edit, Hapus, Ekspor)
        expect(find.byType(FloatingActionButton), findsNothing);
        expect(find.text('Tambah'), findsNothing);
        expect(find.text('Edit'), findsNothing);
        expect(find.text('Hapus'), findsNothing);
        expect(find.text('Ekspor'), findsNothing);

        expect(find.text('holiday.created'), findsOneWidget);
        expect(find.text('Hal. 1 / 2'), findsOneWidget);

        // Buka detail bottom sheet
        await tester.tap(find.text('holiday.created'));
        await tester.pumpAndSettle();
        expect(find.text('Log #101 • Modul: holidays'), findsOneWidget);
        expect(find.text('Metadata'), findsOneWidget);
        expect(find.text('Edit'), findsNothing);
        expect(find.text('Hapus'), findsNothing);
        await tester.ensureVisible(find.text('Tutup'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tutup'));
        await tester.pumpAndSettle();

        // Pagination -> halaman 2
        await tester.tap(find.text('Berikutnya'));
        await tester.pumpAndSettle();
        expect(find.text('auth.login'), findsOneWidget);

        // Filter role HR -> reset page=1
        await tester.tap(find.widgetWithText(ChoiceChip, 'HR'));
        await tester.pumpAndSettle();
        expect(
          requests.any((r) => r.contains('role=hr') && r.contains('page=1')),
          isTrue,
        );

        // Buka filter lanjutan & terapkan modul + aksi
        await tester.tap(
          find.byKey(const ValueKey('activity_log_toggle_advanced')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('activity_log_filter_modul')),
          'auth',
        );
        await tester.enterText(
          find.byKey(const ValueKey('activity_log_filter_aksi')),
          'auth.login',
        );
        await tester.tap(
          find.byKey(const ValueKey('activity_log_apply_filter')),
        );
        await tester.pumpAndSettle();

        expect(
          requests.any(
            (r) =>
                r.contains('modul=auth') &&
                r.contains('aksi=auth.login') &&
                r.contains('page=1'),
          ),
          isTrue,
        );
      },
    );

    testWidgets('AdminActivityLogsScreen: error state + retry & empty state', (
      tester,
    ) async {
      var attempt = 0;
      final client = MockClient((req) async {
        if (req.url.path.endsWith('/users')) {
          return http.Response(jsonEncode(_wrappedPage([])), 200);
        }
        attempt++;
        if (attempt == 1) {
          return http.Response(
            jsonEncode({'message': 'Server error sementara'}),
            500,
          );
        }
        return http.Response(jsonEncode(_wrappedPage([])), 200);
      });

      final apiClient = ApiClient(
        tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
        httpClient: client,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: AdminActivityLogsScreen(
            user: _adminUser,
            activityLogService: AdminActivityLogService(apiClient: apiClient),
            userService: AdminUserService(apiClient: apiClient),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Gagal Memuat Activity Logs'), findsOneWidget);

      await tester.tap(find.text('Coba Lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Belum Ada Activity Log'), findsOneWidget);
    });

    testWidgets('Guard Admin-only menolak HR & Karyawan pada Activity Logs', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          key: ValueKey('guard_hr_logs'),
          home: AdminActivityLogsScreen(user: _hrUser),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Akses Khusus Administrator'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          key: ValueKey('guard_emp_logs'),
          home: AdminActivityLogsScreen(user: _karyawanUser),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Akses Khusus Administrator'), findsOneWidget);
    });

    testWidgets(
      'Finalisasi AdminShell: 5 tab lengkap (Beranda, Master, Operasional, Monitoring, Profil) & navigasi Activity Logs',
      (tester) async {
        final client = MockClient((req) async {
          if (req.url.path.endsWith('/work-locations')) {
            return http.Response(jsonEncode({'data': []}), 200);
          }
          if (req.url.path.endsWith('/users')) {
            return http.Response(jsonEncode(_wrappedPage([])), 200);
          }
          if (req.url.path.endsWith('/activity-logs')) {
            return http.Response(
              jsonEncode(_wrappedPage([_activityLogJson(idLog: 101)])),
              200,
            );
          }
          return http.Response('{}', 200);
        });

        final apiClient = ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
          httpClient: client,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: AdminShell(
              user: _adminUser,
              onLogout: () {},
              attendanceService: AttendanceService(apiClient: apiClient),
              userService: AdminUserService(apiClient: apiClient),
              activityLogService: AdminActivityLogService(apiClient: apiClient),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verifikasi seluruh 5 tab bottom navigation hadir
        expect(find.text('Beranda'), findsOneWidget);
        expect(find.text('Master'), findsOneWidget);
        expect(find.text('Operasional'), findsOneWidget);
        expect(find.text('Monitoring'), findsOneWidget);
        expect(find.text('Profil'), findsOneWidget);

        // Tab Master: tidak ada lagi badge placeholder Tahap 6E
        await tester.tap(find.text('Master'));
        await tester.pumpAndSettle();
        expect(find.text('Departemen'), findsOneWidget);
        expect(find.text('Tahap 6E'), findsNothing);

        // Tab Operasional: seluruh 4 modul aktif tanpa placeholder
        await tester.tap(find.text('Operasional'));
        await tester.pumpAndSettle();
        expect(find.text('Jadwal Kerja'), findsOneWidget);
        expect(find.text('Hari Libur'), findsOneWidget);
        expect(find.text('Tahap 6E'), findsNothing);

        // Tab Monitoring: buka Activity Logs (Audit Trail) tanpa placeholder
        await tester.tap(find.text('Monitoring'));
        await tester.pumpAndSettle();
        expect(find.text('Tahap 6E'), findsNothing);

        await tester.scrollUntilVisible(
          find.text('Activity Logs (Audit Trail)'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Activity Logs (Audit Trail)'));
        await tester.pumpAndSettle();

        expect(find.text('Activity Logs'), findsOneWidget);
        expect(find.text('holiday.created'), findsOneWidget);
      },
    );
  });
}
