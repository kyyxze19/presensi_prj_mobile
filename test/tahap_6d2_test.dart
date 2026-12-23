import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/models/leave_request_model.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/screens/hr/hr_leave_verification_screen.dart';
import 'package:presensi_prj_mobile/screens/shells/hr_shell.dart';
import 'package:presensi_prj_mobile/services/leave_request_service.dart';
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

Map<String, dynamic> _sampleLeaveJson({
  int id = 31,
  int empId = 12,
  String empName = 'Budi Santoso',
  String empCode = 'PRJ-012',
  String deptName = 'Produksi',
  String jenis = 'Sakit',
  String status = 'Menunggu',
  String? catatanHr,
  String? lampiranPath = 'leave_attachments/surat_dokter_31.pdf',
}) {
  return {
    'id_leave_request': id,
    'id_employee': empId,
    'jenis_pengajuan': jenis,
    'tanggal_mulai': '2026-06-15',
    'tanggal_selesai': '2026-06-16',
    'alasan': 'Demam tinggi sesuai surat keterangan dokter',
    'lampiran_path': lampiranPath,
    'status_pengajuan': status,
    'catatan_hr': catatanHr,
    'created_at': '2026-06-15T07:30:00+07:00',
    if (status != 'Menunggu') 'verified_at': '2026-06-15T10:00:00+07:00',
    if (status != 'Menunggu')
      'verifier': {'id_user': 2, 'username': 'hr_sari', 'role': 'hr'},
    'employee': {
      'id_employee': empId,
      'employee_code': empCode,
      'nama_karyawan': empName,
      'department': {'id_department': 1, 'nama_departemen': deptName},
    },
  };
}

void main() {
  group('Tahap 6D.2 — Parsing Model & Service Approve/Reject', () {
    test(
      '1. Parsing LeaveRequestModel dengan employee_code dan departmentName',
      () {
        final item = LeaveRequestModel.fromJson(
          _sampleLeaveJson(
            status: 'Disetujui',
            catatanHr: 'Surat dokter valid',
          ),
        );

        expect(item.idLeaveRequest, 31);
        expect(item.displayEmployeeName, 'Budi Santoso');
        expect(item.employeeCode, 'PRJ-012');
        expect(item.departmentName, 'Produksi');
        expect(item.jenisPengajuan, 'Sakit');
        expect(item.hasAttachment, isTrue);
        expect(item.attachmentFileName, 'surat_dokter_31.pdf');
        expect(item.isApproved, isTrue);
        expect(item.catatanHr, 'Surat dokter valid');
      },
    );

    test('2, 8, 9. Service GET list, POST approve & POST reject sesuai payload backend', () async {
      final capturedRequests = <http.Request>[];

      final mockClient = MockClient((request) async {
        capturedRequests.add(request);
        if (request.url.path.endsWith('/leave-requests/31/approve')) {
          return http.Response(
            jsonEncode({
              'message': 'Pengajuan Sakit berhasil disetujui dan disinkronkan ke data presensi.',
              'synced_attendance_dates': ['2026-06-15', '2026-06-16'],
              'data': _sampleLeaveJson(
                id: 31,
                status: 'Disetujui',
                catatanHr: 'Disetujui HR',
              ),
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/leave-requests/32/reject')) {
          return http.Response(
            jsonEncode({
              'message': 'Pengajuan Izin berhasil ditolak.',
              'data': _sampleLeaveJson(
                id: 32,
                jenis: 'Izin',
                status: 'Ditolak',
                catatanHr: 'Jadwal produksi padat',
              ),
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'message': 'OK',
            'data': {
              'current_page': 1,
              'last_page': 2,
              'per_page': 15,
              'total': 16,
              'data': [_sampleLeaveJson()],
            },
          }),
          200,
        );
      });

      final service = LeaveRequestService(
        apiClient: ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
          httpClient: mockClient,
        ),
      );

      final listRes = await service.fetchLeaveRequests(
        jenisPengajuan: 'Sakit',
        statusPengajuan: 'Menunggu',
        tanggalMulai: '2026-06-01',
        tanggalSelesai: '2026-06-30',
        page: 1,
      );
      expect(listRes.isSuccess, isTrue);
      expect(listRes.meta?.total, 16);
      expect(
        capturedRequests.last.url.queryParameters['jenis_pengajuan'],
        'Sakit',
      );
      expect(
        capturedRequests.last.url.queryParameters['status_pengajuan'],
        'Menunggu',
      );
      expect(
        capturedRequests.last.url.queryParameters['tanggal_mulai'],
        '2026-06-01',
      );

      final approveRes = await service.approveLeaveRequest(
        31,
        catatanHr: 'Disetujui HR',
      );
      expect(approveRes.isSuccess, isTrue);
      expect(approveRes.syncedAttendanceDates, ['2026-06-15', '2026-06-16']);
      expect(approveRes.item?.isApproved, isTrue);
      expect(jsonDecode(capturedRequests.last.body), {
        'catatan_hr': 'Disetujui HR',
      });

      final rejectRes = await service.rejectLeaveRequest(
        32,
        catatanHr: 'Jadwal produksi padat',
      );
      expect(rejectRes.isSuccess, isTrue);
      expect(rejectRes.item?.isRejected, isTrue);
      expect(jsonDecode(capturedRequests.last.body), {
        'catatan_hr': 'Jadwal produksi padat',
      });
    });
  });

  group('Tahap 6D.2 — Widget Tests (Filter, Pagination, Detail, Lampiran, Approve/Reject, Refresh, RBAC)', () {
    testWidgets(
      '3, 4, 5, 6, 7, 8, 10, 14. Loading -> list -> filter -> pagination -> detail & lampiran -> approve -> auto refresh',
      (tester) async {
        tester.view.physicalSize = const Size(430, 920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final firstCompleter = Completer<http.Response>();
        var isFirstLoad = true;
        var item31Status = 'Menunggu';
        String? item31Note;
        var listFetchCount = 0;
        final queries = <Map<String, String>>[];

        final mockClient = MockClient((request) async {
          if (request.url.path.endsWith('/leave-requests/31/approve')) {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            item31Status = 'Disetujui';
            item31Note = body['catatan_hr']?.toString();
            return http.Response(
              jsonEncode({
                'message': 'Pengajuan Sakit berhasil disetujui dan disinkronkan ke data presensi.',
                'synced_attendance_dates': ['2026-06-15', '2026-06-16'],
                'data': _sampleLeaveJson(
                  id: 31,
                  status: item31Status,
                  catatanHr: item31Note,
                ),
              }),
              200,
            );
          }

          if (request.url.path.endsWith('/leave-requests/31')) {
            return http.Response(
              jsonEncode({
                'message': 'Detail pengajuan izin/sakit berhasil diambil.',
                'data': _sampleLeaveJson(
                  id: 31,
                  status: item31Status,
                  catatanHr: item31Note,
                ),
              }),
              200,
            );
          }

          listFetchCount++;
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
              'data': {
                'current_page': page,
                'last_page': 2,
                'per_page': 15,
                'total': 16,
                'data': [
                  _sampleLeaveJson(
                    id: page == 1 ? 31 : 32,
                    empName: page == 1 ? 'Budi Santoso' : 'Ani Wijaya',
                    status: page == 1 ? item31Status : 'Disetujui',
                    catatanHr: page == 1 ? item31Note : 'Sudah diverifikasi',
                  ),
                ],
              },
            }),
            200,
          );
        });

        final service = LeaveRequestService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
            httpClient: mockClient,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: HrLeaveVerificationScreen(
              user: _hrUser,
              leaveRequestService: service,
            ),
          ),
        );

        // 10. Loading state
        expect(find.text('Memuat daftar pengajuan...'), findsOneWidget);

        firstCompleter.complete(
          http.Response(
            jsonEncode({
              'message': 'OK',
              'data': {
                'current_page': 1,
                'last_page': 2,
                'per_page': 15,
                'total': 16,
                'data': [_sampleLeaveJson(id: 31, status: 'Menunggu')],
              },
            }),
            200,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Budi Santoso'), findsOneWidget);
        expect(find.text('surat_dokter_31.pdf'), findsOneWidget);
        expect(find.text('Setujui'), findsOneWidget);
        expect(find.text('Tolak'), findsOneWidget);

        // 3. Filter jenis pengajuan -> Sakit
        await tester.tap(find.widgetWithText(ChoiceChip, 'Sakit'));
        await tester.pumpAndSettle();
        expect(queries.last['jenis_pengajuan'], 'Sakit');
        expect(queries.last['page'], '1');

        // 4. Filter status -> Menunggu
        await tester.tap(find.widgetWithText(ChoiceChip, 'Menunggu'));
        await tester.pumpAndSettle();
        expect(queries.last['status_pengajuan'], 'Menunggu');
        expect(queries.last['page'], '1');

        // 5. Pagination halaman 2 (status Disetujui -> tidak boleh ada tombol Setujui/Tolak)
        await tester.ensureVisible(find.text('Berikutnya'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Berikutnya'));
        await tester.pumpAndSettle();
        expect(find.text('Hal. 2 / 2'), findsOneWidget);
        expect(find.text('Ani Wijaya'), findsOneWidget);
        expect(find.text('Setujui'), findsNothing);
        expect(find.text('Tolak'), findsNothing);

        // Kembali ke halaman 1
        await tester.ensureVisible(find.text('Sebelumnya'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sebelumnya'));
        await tester.pumpAndSettle();

        // 6 & 7. Buka Detail Pengajuan & verifikasi Lampiran Pendukung interaktif (tanpa ekspos path internal)
        await tester.tap(find.text('Budi Santoso'));
        await tester.pumpAndSettle();
        expect(find.text('Detail Pengajuan Karyawan'), findsOneWidget);
        expect(find.text('Lampiran Pendukung'), findsOneWidget);
        expect(find.text('surat_dokter_31.pdf'), findsWidgets);
        expect(find.text('Dokumen PDF'), findsOneWidget);
        expect(find.text('Lihat Lampiran'), findsOneWidget);
        expect(find.text('Unduh Lampiran'), findsOneWidget);
        expect(
          find.text('leave_attachments/surat_dokter_31.pdf'),
          findsNothing,
        );

        // 8 & 14. Setujui dari detail sheet -> konfirmasi dialog -> refresh otomatis
        final countBeforeApprove = listFetchCount;
        final approveInSheet = find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Setujui'),
        );
        await tester.ensureVisible(approveInSheet);
        await tester.pumpAndSettle();
        await tester.tap(approveInSheet);
        await tester.pumpAndSettle();

        expect(find.text('Setujui Pengajuan'), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('field_catatan_hr')),
          'Surat dokter terverifikasi',
        );
        await tester.tap(find.text('Konfirmasi Setujui'));
        await tester.pumpAndSettle();

        // Detail & daftar otomatis refresh dengan status Disetujui & catatan HR baru
        expect(listFetchCount, greaterThan(countBeforeApprove));
        expect(find.text('Surat dokter terverifikasi'), findsWidgets);
      },
    );

    testWidgets(
      '9. Dialog Penolakan mengirim POST /reject dengan catatan HR dan refresh daftar',
      (tester) async {
        var itemStatus = 'Menunggu';
        String? capturedRejectNote;

        final mockClient = MockClient((request) async {
          if (request.url.path.endsWith('/leave-requests/40/reject')) {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            capturedRejectNote = body['catatan_hr']?.toString();
            itemStatus = 'Ditolak';
            return http.Response(
              jsonEncode({
                'message': 'Pengajuan Izin berhasil ditolak.',
                'data': _sampleLeaveJson(
                  id: 40,
                  jenis: 'Izin',
                  status: 'Ditolak',
                  catatanHr: capturedRejectNote,
                ),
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
                'data': [
                  _sampleLeaveJson(
                    id: 40,
                    jenis: 'Izin',
                    status: itemStatus,
                    catatanHr: capturedRejectNote,
                    lampiranPath: null,
                  ),
                ],
              },
            }),
            200,
          );
        });

        final service = LeaveRequestService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
            httpClient: mockClient,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: HrLeaveVerificationScreen(
              user: _hrUser,
              leaveRequestService: service,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Tolak'));
        await tester.pumpAndSettle();
        expect(find.text('Tolak Pengajuan'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('field_catatan_hr')),
          'Kuota izin divisi penuh',
        );
        await tester.tap(find.text('Konfirmasi Tolak'));
        await tester.pumpAndSettle();

        expect(capturedRejectNote, 'Kuota izin divisi penuh');
        expect(
          find.text('Catatan HR: Kuota izin divisi penuh'),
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
      final mockClient = MockClient((_) async {
        if (failFirst) {
          failFirst = false;
          return http.Response(
            jsonEncode({'message': 'Gagal terhubung ke layanan verifikasi'}),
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

      final service = LeaveRequestService(
        apiClient: ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
          httpClient: mockClient,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: HrLeaveVerificationScreen(
            user: _hrUser,
            leaveRequestService: service,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Gagal Memuat Pengajuan'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);

      await tester.tap(find.text('Coba Lagi'));
      await tester.pumpAndSettle();

      expect(find.text('Tidak Ada Pengajuan'), findsOneWidget);
      expect(find.text('Reset Filter'), findsOneWidget);
    });

    testWidgets(
      '13. RBAC: Admin & Karyawan ditolak, sedangkan HrShell membuka HrLeaveVerificationScreen',
      (tester) async {
        tester.view.physicalSize = const Size(430, 920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(home: HrLeaveVerificationScreen(user: _adminUser)),
        );
        await tester.pumpAndSettle();
        expect(find.text('Akses Khusus Role HR'), findsOneWidget);

        await tester.pumpWidget(
          const MaterialApp(
            home: HrLeaveVerificationScreen(user: _karyawanUser),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Akses Khusus Role HR'), findsOneWidget);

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
              leaveRequestService: LeaveRequestService(apiClient: apiClient),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Verifikasi'));
        await tester.pumpAndSettle();
        expect(find.text('Verifikasi Izin & Sakit'), findsOneWidget);

        await tester.tap(find.text('Verifikasi Izin & Sakit'));
        await tester.pumpAndSettle();
        expect(find.byType(HrLeaveVerificationScreen), findsOneWidget);
      },
    );
  });
}
