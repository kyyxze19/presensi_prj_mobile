import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/models/overtime_model.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/screens/hr/hr_overtime_approval_screen.dart';
import 'package:presensi_prj_mobile/screens/shells/hr_shell.dart';
import 'package:presensi_prj_mobile/services/hr_directory_service.dart';
import 'package:presensi_prj_mobile/services/overtime_service.dart';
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

const _adminUser = UserModel(
  idUser: 1,
  username: 'admin_prj',
  role: 'admin',
  statusUser: 'Aktif',
);

const _karyawanUser = UserModel(
  idUser: 5,
  idEmployee: 12,
  username: 'budi_karyawan',
  role: 'karyawan',
  statusUser: 'Aktif',
);

Map<String, dynamic> _sampleOvertimeJson({
  int id = 61,
  int empId = 12,
  String empName = 'Budi Santoso',
  String empCode = 'PRJ-012',
  String deptName = 'Produksi',
  String posName = 'Operator Senior',
  String tanggal = '2026-06-15',
  int potensiMenit = 120,
  int? disetujuiMenit,
  String status = 'Menunggu',
  String? catatanAdmin,
}) {
  return {
    'id_overtime': id,
    'id_attendance': 501,
    'waktu_mulai_potensi': '17:00:00',
    'waktu_selesai_potensi': '19:00:00',
    'durasi_potensi_menit': potensiMenit,
    'durasi_disetujui_menit': disetujuiMenit,
    'status_overtime': status,
    'catatan_admin': catatanAdmin,
    if (status != 'Menunggu')
      'approver': {'id_user': 2, 'username': 'hr_sari', 'role': 'hr'},
    'attendance': {
      'id_attendance': 501,
      'id_employee': empId,
      'tanggal_presensi': tanggal,
      'waktu_masuk': '${tanggal}T08:00:00+07:00',
      'waktu_pulang': '${tanggal}T19:00:00+07:00',
      'employee': {
        'id_employee': empId,
        'employee_code': empCode,
        'nama_karyawan': empName,
        'unit_kerja': deptName,
        'department': {'id_department': 1, 'nama_departemen': deptName},
        'position': {'id_position': 2, 'nama_jabatan': posName},
      },
      'location': {'id_location': 1, 'nama_lokasi': 'Kantor Pusat PRJ'},
    },
  };
}

void main() {
  group(
    'Tahap 6D.3 — Parsing Model, Validasi Durasi, & Service Approve/Reject',
    () {
      test('1 & 8. Parsing OvertimeModel (employee, presensi, approver) & validasi durasi lembur', () {
        final item = OvertimeModel.fromJson(
          _sampleOvertimeJson(
            status: 'Disetujui',
            disetujuiMenit: 90,
            catatanAdmin: 'Disetujui sesuai laporan produksi',
          ),
        );

        expect(item.idOvertime, 61);
        expect(item.displayEmployeeName, 'Budi Santoso');
        expect(item.employeeCode, 'PRJ-012');
        expect(item.departmentName, 'Produksi');
        expect(item.positionName, 'Operator Senior');
        expect(item.locationName, 'Kantor Pusat PRJ');
        expect(item.formattedDurasiPotensi, '2 jam');
        expect(item.formattedDurasiDisetujui, '1 jam 30 menit');
        expect(item.approverName, 'hr_sari');
        expect(item.approverRole, 'hr');
        expect(item.catatanHr, 'Disetujui sesuai laporan produksi');

        // 8. Validasi durasi lembur sesuai kontrak OvertimeController@approve
        expect(
          OvertimeApprovalValidator.validateApprovedMinutes(
            '',
            maxPotensiMenit: 120,
          ),
          contains('wajib diisi'),
        );
        expect(
          OvertimeApprovalValidator.validateApprovedMinutes(
            'abc',
            maxPotensiMenit: 120,
          ),
          contains('bilangan bulat'),
        );
        expect(
          OvertimeApprovalValidator.validateApprovedMinutes(
            '0',
            maxPotensiMenit: 120,
          ),
          contains('minimal 1 menit'),
        );
        expect(
          OvertimeApprovalValidator.validateApprovedMinutes(
            '121',
            maxPotensiMenit: 120,
          ),
          contains('tidak boleh melebihi durasi potensi'),
        );
        expect(
          OvertimeApprovalValidator.validateApprovedMinutes(
            '90',
            maxPotensiMenit: 120,
          ),
          isNull,
        );
      });

      test('2, 4, 5, 7, 9. OvertimeService GET (meta pagination + filter tanggal/status/karyawan), approve & reject', () async {
        final capturedRequests = <http.Request>[];
        final mockClient = MockClient((request) async {
          capturedRequests.add(request);
          if (request.url.path.endsWith('/overtimes/61/approve')) {
            return http.Response(
              jsonEncode({
                'message': 'Catatan lembur berhasil disetujui.',
                'data': _sampleOvertimeJson(
                  id: 61,
                  disetujuiMenit: 90,
                  status: 'Disetujui',
                  catatanAdmin: 'Disetujui 90 menit',
                ),
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/overtimes/62/reject')) {
            return http.Response(
              jsonEncode({
                'message': 'Catatan lembur berhasil ditolak.',
                'data': _sampleOvertimeJson(
                  id: 62,
                  disetujuiMenit: 0,
                  status: 'Ditolak',
                  catatanAdmin: 'Tanpa instruksi kerja',
                ),
              }),
              200,
            );
          }

          // Format response aktual OvertimeController@index: summary + meta + data[]
          return http.Response(
            jsonEncode({
              'message': 'Daftar catatan lembur berhasil diambil.',
              'summary': {
                'total_records': 18,
                'total_potensi_menit': 1200,
                'total_disetujui_menit': 900,
              },
              'meta': {
                'current_page': 2,
                'last_page': 3,
                'per_page': 15,
                'total': 18,
              },
              'data': [_sampleOvertimeJson(id: 61)],
            }),
            200,
          );
        });

        final service = OvertimeService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
            httpClient: mockClient,
          ),
        );

        final listRes = await service.fetchOvertimes(
          status: 'Menunggu',
          idEmployee: 12,
          tanggalMulai: '2026-06-01',
          tanggalSelesai: '2026-06-30',
          page: 2,
          perPage: 15,
        );
        expect(listRes.isSuccess, isTrue);
        expect(listRes.summary?.totalRecords, 18);
        expect(listRes.meta?.currentPage, 2);
        expect(listRes.meta?.lastPage, 3);
        expect(listRes.meta?.total, 18);
        expect(capturedRequests.last.url.queryParameters['status'], 'Menunggu');
        expect(capturedRequests.last.url.queryParameters['id_employee'], '12');
        expect(
          capturedRequests.last.url.queryParameters['tanggal_mulai'],
          '2026-06-01',
        );
        expect(
          capturedRequests.last.url.queryParameters['tanggal_selesai'],
          '2026-06-30',
        );

        // Validasi durasi melebihi potensi ditolak sebelum memanggil API
        final invalidApprove = await service.approveOvertime(
          61,
          durasiDisetujuiMenit: 150,
          maxPotensiMenit: 120,
        );
        expect(invalidApprove.isSuccess, isFalse);
        expect(invalidApprove.statusCode, 422);

        // Approve valid
        final approveRes = await service.approveOvertime(
          61,
          durasiDisetujuiMenit: 90,
          maxPotensiMenit: 120,
          catatanHr: 'Disetujui 90 menit',
        );
        expect(approveRes.isSuccess, isTrue);
        expect(approveRes.item?.isApproved, isTrue);
        expect(approveRes.item?.durasiDisetujuiMenit, 90);
        expect(jsonDecode(capturedRequests.last.body), {
          'durasi_disetujui_menit': 90,
          'catatan_hr': 'Disetujui 90 menit',
        });

        // Reject valid
        final rejectRes = await service.rejectOvertime(
          62,
          catatanHr: 'Tanpa instruksi kerja',
        );
        expect(rejectRes.isSuccess, isTrue);
        expect(rejectRes.item?.isRejected, isTrue);
        expect(jsonDecode(capturedRequests.last.body), {
          'catatan_hr': 'Tanpa instruksi kerja',
        });
      });
    },
  );

  group('Tahap 6D.3 — Widget Tests (Filter, Pagination, Detail, Approve/Reject, Validasi, RBAC, Refresh)', () {
    testWidgets(
      '3, 5, 6, 7, 8, 10, 14. Loading -> list -> filter -> pagination -> detail -> approve + validasi -> refresh',
      (tester) async {
        tester.view.physicalSize = const Size(430, 920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final firstCompleter = Completer<http.Response>();
        var isFirstLoad = true;
        var status61 = 'Menunggu';
        int? approved61;
        String? note61;
        var fetchCount = 0;
        final queries = <Map<String, String>>[];

        final mockClient = MockClient((request) async {
          if (request.url.path.endsWith('/employees')) {
            return http.Response(jsonEncode({'data': []}), 200);
          }
          if (request.url.path.endsWith('/overtimes/61/approve')) {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            status61 = 'Disetujui';
            approved61 = body['durasi_disetujui_menit'] as int?;
            note61 = body['catatan_hr']?.toString();
            return http.Response(
              jsonEncode({
                'message': 'Catatan lembur berhasil disetujui.',
                'data': _sampleOvertimeJson(
                  id: 61,
                  status: status61,
                  disetujuiMenit: approved61,
                  catatanAdmin: note61,
                ),
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/overtimes/61')) {
            return http.Response(
              jsonEncode({
                'message': 'Detail catatan lembur berhasil diambil.',
                'data': _sampleOvertimeJson(
                  id: 61,
                  status: status61,
                  disetujuiMenit: approved61,
                  catatanAdmin: note61,
                ),
              }),
              200,
            );
          }

          fetchCount++;
          queries.add(request.url.queryParameters);
          if (isFirstLoad) {
            isFirstLoad = false;
            return firstCompleter.future;
          }

          final page =
              int.tryParse(request.url.queryParameters['page'] ?? '1') ?? 1;
          return http.Response(
            jsonEncode({
              'message': 'OK',
              'summary': {
                'total_records': 18,
                'total_potensi_menit': 240,
                'total_disetujui_menit': approved61 ?? 0,
              },
              'meta': {
                'current_page': page,
                'last_page': 2,
                'per_page': 15,
                'total': 18,
              },
              'data': [
                _sampleOvertimeJson(
                  id: page == 1 ? 61 : 62,
                  empName: page == 1 ? 'Budi Santoso' : 'Ani Wijaya',
                  status: page == 1 ? status61 : 'Disetujui',
                  disetujuiMenit: page == 1 ? approved61 : 60,
                  catatanAdmin: page == 1 ? note61 : 'Sudah disetujui',
                ),
              ],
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
            home: HrOvertimeApprovalScreen(
              user: _hrUser,
              overtimeService: OvertimeService(apiClient: apiClient),
              directoryService: HrDirectoryService(apiClient: apiClient),
            ),
          ),
        );

        // 10. Loading state
        expect(find.text('Memuat data lembur karyawan...'), findsOneWidget);

        firstCompleter.complete(
          http.Response(
            jsonEncode({
              'message': 'OK',
              'summary': {
                'total_records': 18,
                'total_potensi_menit': 240,
                'total_disetujui_menit': 0,
              },
              'meta': {
                'current_page': 1,
                'last_page': 2,
                'per_page': 15,
                'total': 18,
              },
              'data': [_sampleOvertimeJson(id: 61)],
            }),
            200,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Budi Santoso'), findsOneWidget);
        expect(find.text('Hal. 1 / 2'), findsOneWidget);

        // 3. Filter status -> Menunggu (reset page=1)
        await tester.tap(find.widgetWithText(ChoiceChip, 'Menunggu'));
        await tester.pumpAndSettle();
        expect(queries.last['status'], 'Menunggu');
        expect(queries.last['page'], '1');

        // 5. Pagination halaman 2 -> status Disetujui (tidak ada tombol Setujui/Tolak)
        await tester.ensureVisible(find.text('Berikutnya'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Berikutnya'));
        await tester.pumpAndSettle();
        expect(find.text('Hal. 2 / 2'), findsOneWidget);
        expect(find.text('Ani Wijaya'), findsOneWidget);
        expect(find.text('Setujui'), findsNothing);

        // Kembali halaman 1
        await tester.ensureVisible(find.text('Sebelumnya'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sebelumnya'));
        await tester.pumpAndSettle();

        // 6. Buka Detail Lembur
        await tester.tap(find.text('Budi Santoso'));
        await tester.pumpAndSettle();
        expect(find.text('Detail Catatan Lembur'), findsOneWidget);
        expect(find.text('Kantor Pusat PRJ'), findsOneWidget);

        // 7 & 8. Buka dialog persetujuan, uji validasi durasi > potensi, lalu approve valid
        final countBeforeApprove = fetchCount;
        final approveInSheet = find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Setujui'),
        );
        await tester.ensureVisible(approveInSheet);
        await tester.pumpAndSettle();
        await tester.tap(approveInSheet);
        await tester.pumpAndSettle();

        expect(find.text('Setujui Lembur'), findsOneWidget);

        // Masukkan durasi melebihi potensi (200 > 120) -> ditolak validasi form
        await tester.enterText(
          find.byKey(const Key('field_durasi_disetujui_menit')),
          '200',
        );
        await tester.tap(find.text('Konfirmasi Setujui'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('tidak boleh melebihi durasi potensi'),
          findsOneWidget,
        );

        // Masukkan durasi valid 90 menit + catatan HR
        await tester.enterText(
          find.byKey(const Key('field_durasi_disetujui_menit')),
          '90',
        );
        await tester.enterText(
          find.byKey(const Key('field_overtime_catatan_hr')),
          'Lembur sesuai jadwal produksi',
        );
        await tester.tap(find.text('Konfirmasi Setujui'));
        await tester.pumpAndSettle();

        // 14. Auto-refresh daftar & detail dengan data baru
        expect(fetchCount, greaterThan(countBeforeApprove));
        expect(approved61, 90);
        expect(find.text('Lembur sesuai jadwal produksi'), findsWidgets);
      },
    );

    testWidgets(
      '9. Dialog Penolakan mengirim POST /reject dan refresh daftar',
      (tester) async {
        var status = 'Menunggu';
        String? capturedNote;

        final mockClient = MockClient((request) async {
          if (request.url.path.endsWith('/employees')) {
            return http.Response(jsonEncode({'data': []}), 200);
          }
          if (request.url.path.endsWith('/overtimes/70/reject')) {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            capturedNote = body['catatan_hr']?.toString();
            status = 'Ditolak';
            return http.Response(
              jsonEncode({
                'message': 'Catatan lembur berhasil ditolak.',
                'data': _sampleOvertimeJson(
                  id: 70,
                  status: 'Ditolak',
                  disetujuiMenit: 0,
                  catatanAdmin: capturedNote,
                ),
              }),
              200,
            );
          }

          return http.Response(
            jsonEncode({
              'message': 'OK',
              'summary': {
                'total_records': 1,
                'total_potensi_menit': 120,
                'total_disetujui_menit': 0,
              },
              'meta': {
                'current_page': 1,
                'last_page': 1,
                'per_page': 15,
                'total': 1,
              },
              'data': [
                _sampleOvertimeJson(
                  id: 70,
                  status: status,
                  disetujuiMenit: status == 'Ditolak' ? 0 : null,
                  catatanAdmin: capturedNote,
                ),
              ],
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
            home: HrOvertimeApprovalScreen(
              user: _hrUser,
              overtimeService: OvertimeService(apiClient: apiClient),
              directoryService: HrDirectoryService(apiClient: apiClient),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Tolak'));
        await tester.pumpAndSettle();
        expect(find.text('Tolak Lembur'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('field_overtime_reject_catatan_hr')),
          'Tidak ada surat tugas lembur',
        );
        await tester.tap(find.text('Konfirmasi Tolak'));
        await tester.pumpAndSettle();

        expect(capturedNote, 'Tidak ada surat tugas lembur');
        expect(
          find.text('Catatan: Tidak ada surat tugas lembur'),
          findsOneWidget,
        );
        expect(find.text('Setujui'), findsNothing);
        expect(find.text('Tolak'), findsNothing);
      },
    );

    testWidgets('11 & 12. Error state + Coba Lagi -> Empty state', (
      tester,
    ) async {
      var failFirst = true;
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/employees')) {
          return http.Response(jsonEncode({'data': []}), 200);
        }
        if (failFirst) {
          failFirst = false;
          return http.Response(
            jsonEncode({'message': 'Layanan lembur sedang bermasalah'}),
            500,
          );
        }
        return http.Response(
          jsonEncode({
            'message': 'OK',
            'summary': {
              'total_records': 0,
              'total_potensi_menit': 0,
              'total_disetujui_menit': 0,
            },
            'meta': {
              'current_page': 1,
              'last_page': 1,
              'per_page': 15,
              'total': 0,
            },
            'data': [],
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
          home: HrOvertimeApprovalScreen(
            user: _hrUser,
            overtimeService: OvertimeService(apiClient: apiClient),
            directoryService: HrDirectoryService(apiClient: apiClient),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Gagal Memuat Data Lembur'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);

      await tester.tap(find.text('Coba Lagi'));
      await tester.pumpAndSettle();

      expect(find.text('Tidak Ada Catatan Lembur'), findsOneWidget);
      expect(find.text('Reset Filter'), findsOneWidget);
    });

    testWidgets(
      '13. RBAC: Karyawan ditolak, Admin read-only tanpa tombol approve/reject, HR aktif via HrShell',
      (tester) async {
        tester.view.physicalSize = const Size(430, 920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // Karyawan ditolak
        await tester.pumpWidget(
          const MaterialApp(
            home: HrOvertimeApprovalScreen(user: _karyawanUser),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Akses Khusus HR / Admin'), findsOneWidget);

        final apiClient = ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
          httpClient: MockClient((request) async {
            if (request.url.path.endsWith('/employees')) {
              return http.Response(jsonEncode({'data': []}), 200);
            }
            return http.Response(
              jsonEncode({
                'message': 'OK',
                'summary': {
                  'total_records': 1,
                  'total_potensi_menit': 120,
                  'total_disetujui_menit': 0,
                },
                'meta': {
                  'current_page': 1,
                  'last_page': 1,
                  'per_page': 15,
                  'total': 1,
                },
                'data': [_sampleOvertimeJson(id: 61, status: 'Menunggu')],
              }),
              200,
            );
          }),
        );

        // Admin dapat melihat data lembur read-only TANPA tombol Setujui/Tolak
        await tester.pumpWidget(
          MaterialApp(
            home: HrOvertimeApprovalScreen(
              key: const ValueKey('admin_overtime_screen'),
              user: _adminUser,
              overtimeService: OvertimeService(apiClient: apiClient),
              directoryService: HrDirectoryService(apiClient: apiClient),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Budi Santoso'), findsOneWidget);
        expect(find.text('Setujui'), findsNothing);
        expect(find.text('Tolak'), findsNothing);

        // HrShell tab Verifikasi -> Persetujuan Lembur membuka HrOvertimeApprovalScreen
        await tester.pumpWidget(
          MaterialApp(
            home: HrShell(
              user: _hrUser,
              onLogout: () {},
              overtimeService: OvertimeService(apiClient: apiClient),
              directoryService: HrDirectoryService(apiClient: apiClient),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Verifikasi'));
        await tester.pumpAndSettle();
        expect(find.text('Persetujuan Lembur'), findsOneWidget);

        await tester.tap(find.text('Persetujuan Lembur'));
        await tester.pumpAndSettle();
        expect(find.byType(HrOvertimeApprovalScreen), findsOneWidget);
        expect(find.text('Setujui'), findsOneWidget);
        expect(find.text('Tolak'), findsOneWidget);
      },
    );
  });
}
