import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/models/leave_request_model.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/screens/karyawan/leave_request_form_screen.dart';
import 'package:presensi_prj_mobile/screens/karyawan/leave_requests_screen.dart';
import 'package:presensi_prj_mobile/screens/shells/karyawan_shell.dart';
import 'package:presensi_prj_mobile/services/attendance_service.dart';
import 'package:presensi_prj_mobile/services/leave_request_service.dart';
import 'package:presensi_prj_mobile/services/overtime_service.dart';
import 'package:presensi_prj_mobile/services/schedule_holiday_service.dart';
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

const _karyawanUser = UserModel(
  idUser: 5,
  idEmployee: 12,
  username: 'budi_karyawan',
  role: 'karyawan',
  statusUser: 'Aktif',
  namaLengkap: 'Budi Santoso',
);

void main() {
  group('Tahap 6C.3 — Parsing Model & Validasi Input', () {
    test('1. Parsing LeaveRequestModel lengkap (Izin/Sakit, lampiran, verifier, catatan HR)', () {
      final model = LeaveRequestModel.fromJson({
        'id_leave_request': 18,
        'id_employee': 12,
        'jenis_pengajuan': 'Sakit',
        'tanggal_mulai': '2026-06-10',
        'tanggal_selesai': '2026-06-12',
        'alasan': 'Demam dan istirahat sesuai surat dokter',
        'lampiran_path': 'leave_attachments/surat_dokter_12.pdf',
        'status_pengajuan': 'Disetujui',
        'catatan_hr': 'Surat dokter valid, disetujui 3 hari',
        'verified_by': 2,
        'verified_at': '2026-06-10T10:30:00+07:00',
        'created_at': '2026-06-10T07:15:00+07:00',
        'employee': {'nama_karyawan': 'Budi Santoso'},
        'verifier': {'id_user': 2, 'username': 'hr_sari', 'role': 'hr'},
      });

      expect(model.idLeaveRequest, 18);
      expect(model.idEmployee, 12);
      expect(model.jenisPengajuan, 'Sakit');
      expect(model.jumlahHari, 3);
      expect(model.formattedRentangTanggal, '10 Juni 2026 - 12 Juni 2026');
      expect(model.hasAttachment, isTrue);
      expect(model.attachmentFileName, 'surat_dokter_12.pdf');
      expect(model.isApproved, isTrue);
      expect(model.verifierName, 'hr_sari');
      expect(model.catatanHr, 'Surat dokter valid, disetujui 3 hari');
    });

    test('5. Validasi tanggal: tanggal selesai < tanggal mulai ditolak, sama/lebih diterima', () {
      final errInvalid = LeaveRequestValidator.validateDateRange(
        DateTime(2026, 6, 15),
        DateTime(2026, 6, 14),
      );
      expect(errInvalid, isNotNull);
      expect(errInvalid, contains('tidak boleh lebih awal'));

      final errSame = LeaveRequestValidator.validateDateRange(
        DateTime(2026, 6, 15),
        DateTime(2026, 6, 15),
      );
      expect(errSame, isNull);

      final errAfter = LeaveRequestValidator.validateDateRange(
        DateTime(2026, 6, 15),
        DateTime(2026, 6, 18),
      );
      expect(errAfter, isNull);
    });

    test('6. Validasi file: ekstensi tidak didukung & ukuran > 2 MB ditolak; PDF/JPG/PNG valid diterima', () {
      final invalidExt = PickedAttachment(
        fileName: 'dokumen.docx',
        bytes: Uint8List.fromList([1, 2, 3]),
        sizeBytes: 3,
      );
      expect(
        LeaveRequestValidator.validateAttachment(invalidExt),
        contains('tidak didukung'),
      );

      final oversized = PickedAttachment(
        fileName: 'surat_besar.pdf',
        bytes: Uint8List.fromList([1, 2, 3]),
        sizeBytes: LeaveRequestValidator.maxAttachmentBytes + 1,
      );
      expect(
        LeaveRequestValidator.validateAttachment(oversized),
        contains('melebihi batas maksimal 2 MB'),
      );

      final emptyFile = PickedAttachment(
        fileName: 'kosong.png',
        bytes: Uint8List(0),
        sizeBytes: 0,
      );
      expect(
        LeaveRequestValidator.validateAttachment(emptyFile),
        contains('kosong'),
      );

      final validPdf = PickedAttachment(
        fileName: 'surat_dokter.pdf',
        bytes: Uint8List.fromList([0x25, 0x50, 0x44, 0x46]),
        sizeBytes: 1024 * 250,
      );
      expect(LeaveRequestValidator.validateAttachment(validPdf), isNull);
    });
  });

  group('Tahap 6C.3 — Service GET, POST, Multipart, 422, & Offline', () {
    test('2. Service GET /api/leave-requests mengirim filter jenis, status, pagination', () async {
      Uri? capturedUri;
      final mockClient = MockClient((request) async {
        capturedUri = request.url;
        return http.Response(
          jsonEncode({
            'message': 'Daftar pengajuan izin dan sakit berhasil diambil.',
            'data': {
              'current_page': 1,
              'last_page': 2,
              'per_page': 15,
              'total': 18,
              'data': [
                {
                  'id_leave_request': 10,
                  'id_employee': 12,
                  'jenis_pengajuan': 'Izin',
                  'tanggal_mulai': '2026-06-05',
                  'tanggal_selesai': '2026-06-05',
                  'alasan': 'Urusan keluarga',
                  'status_pengajuan': 'Menunggu',
                },
              ],
            },
          }),
          200,
        );
      });

      final service = LeaveRequestService(
        apiClient: ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-valid'),
          httpClient: mockClient,
        ),
      );

      final res = await service.fetchLeaveRequests(
        jenisPengajuan: 'Izin',
        statusPengajuan: 'Menunggu',
        page: 1,
      );

      expect(res.isSuccess, isTrue);
      expect(capturedUri?.queryParameters['jenis_pengajuan'], 'Izin');
      expect(capturedUri?.queryParameters['status_pengajuan'], 'Menunggu');
      expect(capturedUri?.queryParameters['page'], '1');
      expect(res.meta?.total, 18);
      expect(res.meta?.lastPage, 2);
      expect(res.items.length, 1);
      expect(res.items.first.idLeaveRequest, 10);
    });

    test('3 & 4. Service POST /api/leave-requests mengirim multipart fields & file lampiran', () async {
      String? capturedMethod;
      String? capturedAuth;
      String? capturedContentType;
      String? capturedBody;

      final mockClient = MockClient((request) async {
        capturedMethod = request.method;
        capturedAuth = request.headers['Authorization'];
        capturedContentType = request.headers['content-type'];
        capturedBody = request.body;

        return http.Response(
          jsonEncode({
            'message':
                'Pengajuan Sakit berhasil dikirim dan menunggu verifikasi HR.',
            'data': {
              'id_leave_request': 25,
              'id_employee': 12,
              'jenis_pengajuan': 'Sakit',
              'tanggal_mulai': '2026-06-15',
              'tanggal_selesai': '2026-06-16',
              'alasan': 'Demam tinggi sesuai surat dokter',
              'lampiran_path': 'leave_attachments/surat_dokter.pdf',
              'status_pengajuan': 'Menunggu',
            },
          }),
          201,
        );
      });

      final service = LeaveRequestService(
        apiClient: ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-secret'),
          httpClient: mockClient,
        ),
      );

      final attachment = PickedAttachment(
        fileName: 'surat_dokter.pdf',
        bytes: Uint8List.fromList(utf8.encode('%PDF-1.4 dummy-content')),
        sizeBytes: 22,
      );

      final res = await service.submitLeaveRequest(
        jenisPengajuan: 'Sakit',
        tanggalMulai: DateTime(2026, 6, 15),
        tanggalSelesai: DateTime(2026, 6, 16),
        alasan: 'Demam tinggi sesuai surat dokter',
        attachment: attachment,
      );

      expect(res.isSuccess, isTrue);
      expect(res.statusCode, 201);
      expect(capturedMethod, 'POST');
      expect(capturedAuth, 'Bearer tok-secret');
      expect(capturedContentType, contains('multipart/form-data'));
      expect(capturedBody, contains('name="jenis_pengajuan"'));
      expect(capturedBody, contains('Sakit'));
      expect(capturedBody, contains('name="tanggal_mulai"'));
      expect(capturedBody, contains('2026-06-15'));
      expect(capturedBody, contains('name="tanggal_selesai"'));
      expect(capturedBody, contains('2026-06-16'));
      expect(capturedBody, contains('name="alasan"'));
      expect(capturedBody, contains('name="lampiran"'));
      expect(capturedBody, contains('filename="surat_dokter.pdf"'));
      expect(res.item?.idLeaveRequest, 25);
      expect(res.item?.statusPengajuan, 'Menunggu');
    });

    test(
      '7. Respons HTTP 422 mem-parsing message dan fieldErrors Laravel',
      () async {
        final mockClient = MockClient((_) async {
          return http.Response(
            jsonEncode({
              'message':
                  'Terdapat pengajuan yang bertabrakan pada tanggal tersebut.',
              'errors': {
                'tanggal_mulai': [
                  'Tanggal mulai bentrok dengan pengajuan sebelumnya.',
                ],
              },
            }),
            422,
          );
        });

        final service = LeaveRequestService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
            httpClient: mockClient,
          ),
        );

        final res = await service.submitLeaveRequest(
          jenisPengajuan: 'Izin',
          tanggalMulai: DateTime(2026, 6, 15),
          tanggalSelesai: DateTime(2026, 6, 15),
          alasan: 'Keperluan pribadi',
        );

        expect(res.isSuccess, isFalse);
        expect(res.statusCode, 422);
        expect(res.errorType, ApiErrorType.validation);
        expect(res.message, contains('bertabrakan'));
        expect(res.fieldErrors['tanggal_mulai']?.first, contains('bentrok'));
      },
    );

    test('8. Respons offline (SocketException) ditangani sebagai ApiErrorType.networkOffline', () async {
      final mockClient = MockClient(
        (_) async => throw const SocketException('No route to host'),
      );

      final service = LeaveRequestService(
        apiClient: ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
          httpClient: mockClient,
        ),
      );

      final res = await service.submitLeaveRequest(
        jenisPengajuan: 'Izin',
        tanggalMulai: DateTime(2026, 6, 15),
        tanggalSelesai: DateTime(2026, 6, 15),
        alasan: 'Keperluan keluarga',
      );

      expect(res.isSuccess, isFalse);
      expect(res.errorType, ApiErrorType.networkOffline);
      expect(res.message, contains('Tidak dapat terhubung'));
    });
  });

  group('Tahap 6C.3 — Widget Tests (Riwayat, Status, Detail, Form, Lampiran, KaryawanShell)', () {
    testWidgets(
      '9, 10, 11. LeaveRequestsScreen menampilkan 3 status, catatan HR, detail, dan tanpa tombol approve/reject',
      (tester) async {
        final mockClient = MockClient((request) async {
          if (request.url.path.endsWith('/leave-requests/3')) {
            return http.Response(
              jsonEncode({
                'message': 'Detail pengajuan izin/sakit berhasil diambil.',
                'data': {
                  'id_leave_request': 3,
                  'id_employee': 12,
                  'jenis_pengajuan': 'Izin',
                  'tanggal_mulai': '2026-06-01',
                  'tanggal_selesai': '2026-06-02',
                  'alasan': 'Acara keluarga di luar kota',
                  'lampiran_path': 'leave_attachments/undangan.jpg',
                  'status_pengajuan': 'Ditolak',
                  'catatan_hr': 'Pengajuan mendadak saat jadwal audit',
                  'verified_at': '2026-06-01T09:00:00+07:00',
                  'created_at': '2026-05-31T20:00:00+07:00',
                  'verifier': {'username': 'hr_sari'},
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
                'total': 3,
                'data': [
                  {
                    'id_leave_request': 1,
                    'id_employee': 12,
                    'jenis_pengajuan': 'Izin',
                    'tanggal_mulai': '2026-06-20',
                    'tanggal_selesai': '2026-06-20',
                    'alasan': 'Urusan administrasi',
                    'status_pengajuan': 'Menunggu',
                    'created_at': '2026-06-18T08:00:00+07:00',
                  },
                  {
                    'id_leave_request': 2,
                    'id_employee': 12,
                    'jenis_pengajuan': 'Sakit',
                    'tanggal_mulai': '2026-06-10',
                    'tanggal_selesai': '2026-06-11',
                    'alasan': 'Flu berat',
                    'lampiran_path': 'leave_attachments/surat_dokter.pdf',
                    'status_pengajuan': 'Disetujui',
                    'created_at': '2026-06-10T07:00:00+07:00',
                  },
                  {
                    'id_leave_request': 3,
                    'id_employee': 12,
                    'jenis_pengajuan': 'Izin',
                    'tanggal_mulai': '2026-06-01',
                    'tanggal_selesai': '2026-06-02',
                    'alasan': 'Acara keluarga di luar kota',
                    'lampiran_path': 'leave_attachments/undangan.jpg',
                    'status_pengajuan': 'Ditolak',
                    'catatan_hr': 'Pengajuan mendadak saat jadwal audit',
                    'created_at': '2026-05-31T20:00:00+07:00',
                  },
                ],
              },
            }),
            200,
          );
        });

        final service = LeaveRequestService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
            httpClient: mockClient,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: LeaveRequestsScreen(
              user: _karyawanUser,
              leaveRequestService: service,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Status tampil konsisten
        expect(find.text('Menunggu'), findsWidgets);
        expect(find.text('Disetujui'), findsWidgets);
        expect(find.text('Ditolak'), findsWidgets);
        expect(find.text('surat_dokter.pdf'), findsOneWidget);
        expect(
          find.textContaining('Pengajuan telah diverifikasi dan disetujui HR'),
          findsOneWidget,
        );

        // RBAC: tidak ada tombol persetujuan/penolakan di sisi Karyawan
        expect(find.text('Setujui'), findsNothing);
        expect(find.text('Tolak'), findsNothing);

        // Scroll ke kartu pengajuan Ditolak lalu cek catatan HR dan buka detail
        await tester.scrollUntilVisible(
          find.text('Acara keluarga di luar kota'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(
          find.text('Catatan HR: Pengajuan mendadak saat jadwal audit'),
          findsOneWidget,
        );
        await tester.tap(find.text('Acara keluarga di luar kota'));
        await tester.pumpAndSettle();

        expect(find.text('Detail Pengajuan'), findsOneWidget);
        expect(find.text('hr_sari'), findsOneWidget);
        expect(find.text('undangan.jpg'), findsWidgets);
      },
    );

    testWidgets(
      'LeaveRequestFormScreen mendukung pilih, ganti, hapus lampiran, validasi file invalid, & HTTP 422',
      (tester) async {
        var pickIndex = 0;
        final picks = <PickedAttachment>[
          PickedAttachment(
            fileName: 'malware.exe',
            bytes: Uint8List.fromList([1, 2, 3]),
            sizeBytes: 3,
          ),
          PickedAttachment(
            fileName: 'surat_dokter_1.pdf',
            bytes: Uint8List.fromList([1, 2, 3, 4]),
            sizeBytes: 2048,
          ),
          PickedAttachment(
            fileName: 'surat_dokter_2.jpg',
            bytes: Uint8List.fromList([5, 6, 7, 8]),
            sizeBytes: 4096,
          ),
        ];

        final mockClient = MockClient((_) async {
          return http.Response(
            jsonEncode({
              'message': 'Rentang tanggal sudah pernah diajukan sebelumnya.',
            }),
            422,
          );
        });

        final service = LeaveRequestService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
            httpClient: mockClient,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: LeaveRequestFormScreen(
              user: _karyawanUser,
              leaveRequestService: service,
              initialStartDate: DateTime(2026, 6, 15),
              initialEndDate: DateTime(2026, 6, 16),
              onPickAttachment: () async => picks[pickIndex++],
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Pilih jenis Sakit -> muncul info rekomendasi surat dokter
        await tester.tap(find.text('Sakit'));
        await tester.pumpAndSettle();
        expect(find.textContaining('surat keterangan dokter'), findsOneWidget);

        // Pilih file invalid (.exe) -> ditolak
        final listScrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text('Pilih Lampiran'),
          200,
          scrollable: listScrollable,
        );
        await tester.tap(find.text('Pilih Lampiran'));
        await tester.pumpAndSettle();
        expect(find.textContaining('tidak didukung'), findsOneWidget);

        // Pilih file valid (.pdf) -> tampil nama file + Ganti + Hapus
        await tester.tap(find.text('Pilih Lampiran'));
        await tester.pumpAndSettle();
        expect(find.text('surat_dokter_1.pdf'), findsOneWidget);
        expect(find.text('Ganti'), findsOneWidget);
        expect(find.text('Hapus'), findsOneWidget);

        // Ganti lampiran (.jpg)
        await tester.tap(find.text('Ganti'));
        await tester.pumpAndSettle();
        expect(find.text('surat_dokter_2.jpg'), findsOneWidget);

        // Hapus lampiran
        await tester.tap(find.text('Hapus'));
        await tester.pumpAndSettle();
        expect(find.text('surat_dokter_2.jpg'), findsNothing);
        expect(find.text('Pilih Lampiran'), findsOneWidget);

        // Isi alasan lalu submit -> terima error 422 dari server
        await tester.drag(find.byType(ListView), const Offset(0, 400));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField),
          'Demam dan memerlukan istirahat',
        );
        await tester.scrollUntilVisible(
          find.text('Kirim Pengajuan'),
          200,
          scrollable: listScrollable,
        );
        await tester.tap(find.text('Kirim Pengajuan'));
        await tester.pumpAndSettle();

        await tester.drag(find.byType(ListView), const Offset(0, 600));
        await tester.pumpAndSettle();
        expect(
          find.text('Rentang tanggal sudah pernah diajukan sebelumnya.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '12. Integrasi navigasi KaryawanShell tab Pengajuan membuka LeaveRequestsScreen & Form',
      (tester) async {
        tester.view.physicalSize = const Size(420, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final emptyOkClient = MockClient((_) async {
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
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
          httpClient: emptyOkClient,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: KaryawanShell(
              user: _karyawanUser,
              onLogout: () {},
              attendanceService: AttendanceService(apiClient: apiClient),
              scheduleHolidayService: ScheduleHolidayService(
                apiClient: apiClient,
              ),
              overtimeService: OvertimeService(apiClient: apiClient),
              leaveRequestService: LeaveRequestService(apiClient: apiClient),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Pindah ke tab Pengajuan
        await tester.tap(find.text('Pengajuan'));
        await tester.pumpAndSettle();
        expect(find.text('Ajukan Izin / Sakit'), findsOneWidget);
        expect(find.text('Jadwal Kerja & Hari Libur Pribadi'), findsOneWidget);
        expect(find.text('Tahap 6C.3'), findsNothing);

        // Tap Ajukan Izin / Sakit -> membuka LeaveRequestsScreen
        await tester.tap(find.text('Ajukan Izin / Sakit'));
        await tester.pumpAndSettle();
        expect(find.byType(LeaveRequestsScreen), findsOneWidget);

        // Tap FAB Ajukan Baru -> membuka LeaveRequestFormScreen
        await tester.tap(find.text('Ajukan Baru'));
        await tester.pumpAndSettle();
        expect(find.byType(LeaveRequestFormScreen), findsOneWidget);
      },
    );
  });
}
