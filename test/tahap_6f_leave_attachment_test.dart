import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/models/leave_request_model.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/screens/hr/hr_leave_verification_screen.dart';
import 'package:presensi_prj_mobile/services/leave_request_service.dart';
import 'package:presensi_prj_mobile/services/pdf_preview_renderer.dart';
import 'package:presensi_prj_mobile/services/token_storage_service.dart';
import 'package:presensi_prj_mobile/widgets/leave_attachment_preview_dialog.dart';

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

// Valid 1x1 transparent PNG bytes agar Image.memory dapat mendekode dengan sukses pada widget test.
final Uint8List _validPngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==',
);

// Valid 1x1 JPEG bytes agar Image.memory dapat mendekode JPG dengan sukses pada widget test.
final Uint8List _validJpegBytes = base64Decode(
  '/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////wgALCAABAAEBAREA/8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQABPxA=',
);

// Sample PDF header bytes untuk simulasi respons application/pdf.
final Uint8List _samplePdfBytes = Uint8List.fromList(
  utf8.encode('%PDF-1.4\n%Sample Dokumen Surat Dokter\n%%EOF'),
);

Map<String, dynamic> _leaveJson({
  int id = 31,
  String jenis = 'Sakit',
  String status = 'Menunggu',
  String? lampiranPath = 'leave_attachments/surat_dokter_31.jpg',
  String? catatanHr,
}) {
  return {
    'id_leave_request': id,
    'id_employee': 12,
    'jenis_pengajuan': jenis,
    'tanggal_mulai': '2026-06-15',
    'tanggal_selesai': '2026-06-16',
    'alasan': 'Demam tinggi sesuai surat keterangan dokter',
    'lampiran_path': lampiranPath,
    'status_pengajuan': status,
    'catatan_hr': catatanHr,
    'created_at': '2026-06-15T07:30:00+07:00',
    'employee': {
      'id_employee': 12,
      'employee_code': 'PRJ-012',
      'nama_karyawan': 'Budi Santoso',
      'department': {'id_department': 1, 'nama_departemen': 'Produksi'},
    },
  };
}

http.Response _listResponse(List<Map<String, dynamic>> rows) {
  return http.Response(
    jsonEncode({
      'message': 'OK',
      'data': {
        'current_page': 1,
        'last_page': 1,
        'per_page': 15,
        'total': rows.length,
        'data': rows,
      },
    }),
    200,
  );
}

void main() {
  group('Tahap 6F — Service & Kontrak API Lampiran Izin/Sakit', () {
    test('1. HR preview JPG mengirim Bearer Token ke /api/leave-requests/{id}/attachment tanpa download=1', () async {
      http.Request? captured;
      final mockClient = MockClient((request) async {
        captured = request;
        return http.Response.bytes(
          _validJpegBytes,
          200,
          headers: {
            'content-type': 'image/jpeg',
            'content-disposition': 'inline; filename="surat_dokter_31.jpg"',
            'x-content-type-options': 'nosniff',
          },
        );
      });

      final service = LeaveRequestService(
        apiClient: ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr-secret'),
          httpClient: mockClient,
        ),
      );

      final res = await service.fetchAttachment(31, download: false);

      expect(res.isSuccess, isTrue);
      expect(res.file, isNotNull);
      expect(res.file!.isImage, isTrue);
      expect(res.file!.isJpeg, isTrue);
      expect(res.file!.filename, 'surat_dokter_31.jpg');
      expect(res.file!.fileTypeLabel, 'Gambar JPG');
      expect(res.file!.bytes, _validJpegBytes);
      expect(captured, isNotNull);
      expect(captured!.url.path, endsWith('/leave-requests/31/attachment'));
      expect(captured!.url.queryParameters.containsKey('download'), isFalse);
      expect(captured!.headers['Authorization'], 'Bearer tok-hr-secret');
      expect(captured!.url.toString(), isNot(contains('/storage/')));
    });

    test('2. HR preview PNG mengembalikan LeaveAttachmentFile image/png yang valid', () async {
      final mockClient = MockClient((request) async {
        return http.Response.bytes(
          _validPngBytes,
          200,
          headers: {
            'content-type': 'image/png',
            'content-disposition': 'inline; filename="bukti_izin_32.png"',
          },
        );
      });

      final service = LeaveRequestService(
        apiClient: ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
          httpClient: mockClient,
        ),
      );

      final res = await service.fetchAttachment(32, download: false);

      expect(res.isSuccess, isTrue);
      expect(res.file!.isImage, isTrue);
      expect(res.file!.isPng, isTrue);
      expect(res.file!.fileTypeLabel, 'Gambar PNG');
      expect(res.file!.filename, 'bukti_izin_32.png');
    });

    test(
      '3. HR preview PDF mengembalikan LeaveAttachmentFile application/pdf',
      () async {
        final mockClient = MockClient((request) async {
          return http.Response.bytes(
            _samplePdfBytes,
            200,
            headers: {
              'content-type': 'application/pdf',
              'content-disposition': 'inline; filename="surat_sakit_33.pdf"',
            },
          );
        });

        final service = LeaveRequestService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
            httpClient: mockClient,
          ),
        );

        final res = await service.fetchAttachment(33, download: false);

        expect(res.isSuccess, isTrue);
        expect(res.file!.isPdf, isTrue);
        expect(res.file!.fileTypeLabel, 'Dokumen PDF');
        expect(res.file!.filename, 'surat_sakit_33.pdf');
        expect(res.file!.bytes, _samplePdfBytes);
      },
    );

    test('4. HR download attachment mengirim ?download=1 dengan Bearer Token dan parsing Content-Disposition', () async {
      http.Request? captured;
      final mockClient = MockClient((request) async {
        captured = request;
        return http.Response.bytes(
          _samplePdfBytes,
          200,
          headers: {
            'content-type': 'application/pdf',
            'content-disposition':
                'attachment; filename="surat_dokter_resmi_31.pdf"',
          },
        );
      });

      final service = LeaveRequestService(
        apiClient: ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr-dl'),
          httpClient: mockClient,
        ),
      );

      final res = await service.fetchAttachment(31, download: true);

      expect(res.isSuccess, isTrue);
      expect(captured!.url.path, endsWith('/leave-requests/31/attachment'));
      expect(captured!.url.queryParameters['download'], '1');
      expect(captured!.headers['Authorization'], 'Bearer tok-hr-dl');
      expect(res.file!.filename, 'surat_dokter_resmi_31.pdf');
    });

    test('5, 6, 7, 8. Penanganan error HTTP 401, 403, 404, dan 415', () async {
      final cases = <int, (String, ApiErrorType)>{
        401: ('Unauthenticated.', ApiErrorType.unauthorized),
        403: (
          'Anda tidak memiliki izin mengakses lampiran pengajuan ini.',
          ApiErrorType.forbidden,
        ),
        404: (
          'File lampiran tidak ditemukan di server.',
          ApiErrorType.notFound,
        ),
        415: (
          'Format file lampiran tidak didukung.',
          ApiErrorType.unsupportedMediaType,
        ),
      };

      for (final entry in cases.entries) {
        final code = entry.key;
        final expectedMsg = entry.value.$1;
        final expectedType = entry.value.$2;

        final service = LeaveRequestService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
            httpClient: MockClient(
              (_) async =>
                  http.Response(jsonEncode({'message': expectedMsg}), code),
            ),
          ),
        );

        final res = await service.fetchAttachment(31);
        expect(res.isSuccess, isFalse, reason: 'HTTP $code harus gagal');
        expect(res.statusCode, code);
        expect(res.errorType, expectedType);
        expect(res.message, expectedMsg);
      }
    });
  });

  group('Tahap 6F — Widget Tests Preview, Download, Error & Approve/Reject HR', () {
    testWidgets(
      '1 & 2. Preview JPG dan PNG membuka Image.memory dalam InteractiveViewer + tombol Unduh & Tutup',
      (tester) async {
        tester.view.physicalSize = const Size(430, 920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final capturedUrls = <Uri>[];
        final mockClient = MockClient((request) async {
          capturedUrls.add(request.url);
          if (request.url.path.endsWith('/leave-requests/31/attachment')) {
            return http.Response.bytes(
              _validJpegBytes,
              200,
              headers: {
                'content-type': 'image/jpeg',
                'content-disposition': 'inline; filename="surat_sakit.jpg"',
              },
            );
          }
          if (request.url.path.endsWith('/leave-requests/32/attachment')) {
            return http.Response.bytes(
              _validPngBytes,
              200,
              headers: {
                'content-type': 'image/png',
                'content-disposition': 'inline; filename="bukti_izin.png"',
              },
            );
          }
          if (request.url.path.endsWith('/leave-requests/31')) {
            return http.Response(
              jsonEncode({
                'message': 'OK',
                'data': _leaveJson(
                  id: 31,
                  lampiranPath: 'leave_attachments/surat_sakit.jpg',
                ),
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/leave-requests/32')) {
            return http.Response(
              jsonEncode({
                'message': 'OK',
                'data': _leaveJson(
                  id: 32,
                  jenis: 'Izin',
                  lampiranPath: 'leave_attachments/bukti_izin.png',
                ),
              }),
              200,
            );
          }
          return _listResponse([
            _leaveJson(
              id: 31,
              lampiranPath: 'leave_attachments/surat_sakit.jpg',
            ),
            _leaveJson(
              id: 32,
              jenis: 'Izin',
              lampiranPath: 'leave_attachments/bukti_izin.png',
            ),
          ]);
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

        // Buka detail item JPG (#31)
        await tester.tap(find.text('surat_sakit.jpg'));
        await tester.pumpAndSettle();
        expect(find.text('Gambar JPG'), findsOneWidget);
        expect(find.text('leave_attachments/surat_sakit.jpg'), findsNothing);

        // Tap Lihat Lampiran -> masuk halaman preview JPG
        await tester.ensureVisible(
          find.byKey(const Key('btn_preview_attachment')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_preview_attachment')));
        await tester.pumpAndSettle();

        expect(find.byType(LeaveAttachmentPreviewPage), findsOneWidget);
        expect(
          find.byKey(const Key('attachment_image_viewer')),
          findsOneWidget,
        );
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(find.byType(Image), findsOneWidget);
        expect(
          find.byKey(const Key('btn_download_in_preview')),
          findsOneWidget,
        );

        // Tutup preview & tutup detail sheet
        await tester.tap(find.byKey(const Key('btn_close_attachment_preview')));
        await tester.pumpAndSettle();
        expect(find.byType(LeaveAttachmentPreviewPage), findsNothing);
        expect(find.text('Detail Pengajuan Karyawan'), findsOneWidget);

        await tester.tap(find.text('Tutup'));
        await tester.pumpAndSettle();

        // Buka detail item PNG (#32) & preview PNG
        await tester.tap(find.text('bukti_izin.png'));
        await tester.pumpAndSettle();
        expect(find.text('Gambar PNG'), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(const Key('btn_preview_attachment')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_preview_attachment')));
        await tester.pumpAndSettle();

        expect(find.byType(LeaveAttachmentPreviewPage), findsOneWidget);
        expect(
          find.byKey(const Key('attachment_image_viewer')),
          findsOneWidget,
        );
        expect(find.text('bukti_izin.png'), findsOneWidget);
        expect(
          capturedUrls.any(
            (u) => u.path.endsWith('/leave-requests/32/attachment'),
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      '3 & 4. Preview PDF merender halaman in-app dan Unduh Lampiran memanggil ?download=1 + saver',
      (tester) async {
        tester.view.physicalSize = const Size(430, 920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var pdfRendererCalled = false;
        LeaveAttachmentFile? savedFile;
        final downloadQueries = <String?>[];

        final mockClient = MockClient((request) async {
          if (request.url.path.endsWith('/leave-requests/35/attachment')) {
            final dl = request.url.queryParameters['download'];
            downloadQueries.add(dl);
            return http.Response.bytes(
              _samplePdfBytes,
              200,
              headers: {
                'content-type': 'application/pdf',
                'content-disposition': dl == '1'
                    ? 'attachment; filename="surat_dokter_final.pdf"'
                    : 'inline; filename="surat_dokter_35.pdf"',
              },
            );
          }
          if (request.url.path.endsWith('/leave-requests/35')) {
            return http.Response(
              jsonEncode({
                'message': 'OK',
                'data': _leaveJson(
                  id: 35,
                  lampiranPath: 'leave_attachments/surat_dokter_35.pdf',
                ),
              }),
              200,
            );
          }
          return _listResponse([
            _leaveJson(
              id: 35,
              lampiranPath: 'leave_attachments/surat_dokter_35.pdf',
            ),
          ]);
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
              pdfPagesRenderer: (bytes) async {
                pdfRendererCalled = true;
                expect(bytes, _samplePdfBytes);
                return PdfRenderOutput(
                  pages: [_validPngBytes, _validPngBytes],
                  totalPages: 2,
                );
              },
              attachmentSaver: (file) async {
                savedFile = file;
                return '/storage/emulated/0/Download/${file.filename}';
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Budi Santoso'));
        await tester.pumpAndSettle();

        // 4. Unduh langsung dari detail sheet
        await tester.ensureVisible(
          find.byKey(const Key('btn_download_attachment')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_download_attachment')));
        await tester.pumpAndSettle();

        expect(downloadQueries, contains('1'));
        expect(savedFile, isNotNull);
        expect(savedFile!.filename, 'surat_dokter_final.pdf');
        expect(
          find.text('Lampiran "surat_dokter_final.pdf" berhasil disimpan.'),
          findsWidgets,
        );

        // 3. Preview PDF in-app
        await tester.tap(find.byKey(const Key('btn_preview_attachment')));
        await tester.pumpAndSettle();

        expect(pdfRendererCalled, isTrue);
        expect(
          find.byKey(const Key('attachment_pdf_pages_list')),
          findsOneWidget,
        );
        expect(find.text('Halaman 1 / 2'), findsOneWidget);
        expect(find.text('Dokumen PDF'), findsOneWidget);

        // Tombol Unduh di dalam halaman preview juga bekerja
        savedFile = null;
        await tester.tap(find.byKey(const Key('btn_download_in_preview')));
        await tester.pumpAndSettle();
        expect(savedFile?.filename, 'surat_dokter_final.pdf');
      },
    );

    testWidgets(
      '5, 6, 7, 8. Halaman preview menampilkan pesan error jelas untuk HTTP 401, 403, 404, 415',
      (tester) async {
        final scenarios = <int, (String, String)>{
          401: ('Unauthenticated.', 'Sesi Tidak Valid (401)'),
          403: (
            'Anda tidak memiliki izin mengakses lampiran pengajuan ini.',
            'Akses Ditolak (403)',
          ),
          404: (
            'File lampiran tidak ditemukan di server.',
            'Lampiran Tidak Ditemukan (404)',
          ),
          415: (
            'Format file lampiran tidak didukung.',
            'Format Tidak Didukung (415)',
          ),
        };

        final item = LeaveRequestModel.fromJson(
          _leaveJson(id: 50, lampiranPath: 'leave_attachments/doc_50.jpg'),
        );

        for (final entry in scenarios.entries) {
          final code = entry.key;
          final backendMsg = entry.value.$1;
          final expectedTitle = entry.value.$2;

          final service = LeaveRequestService(
            apiClient: ApiClient(
              tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
              httpClient: MockClient(
                (_) async =>
                    http.Response(jsonEncode({'message': backendMsg}), code),
              ),
            ),
          );

          await tester.pumpWidget(
            MaterialApp(
              home: LeaveAttachmentPreviewPage(
                key: ValueKey('preview_$code'),
                item: item,
                service: service,
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text(expectedTitle), findsOneWidget);
          expect(find.text(backendMsg), findsOneWidget);
          expect(find.text('Coba Lagi'), findsOneWidget);
          expect(find.text('Tutup'), findsOneWidget);
        }
      },
    );

    testWidgets(
      '9. Pengajuan tanpa lampiran menampilkan info tidak memiliki dokumen pendukung & menyembunyikan tombol Lihat/Unduh',
      (tester) async {
        tester.view.physicalSize = const Size(430, 920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var attachmentEndpointCalled = false;
        final mockClient = MockClient((request) async {
          if (request.url.path.contains('/attachment')) {
            attachmentEndpointCalled = true;
          }
          if (request.url.path.endsWith('/leave-requests/41')) {
            return http.Response(
              jsonEncode({
                'message': 'OK',
                'data': _leaveJson(id: 41, jenis: 'Izin', lampiranPath: null),
              }),
              200,
            );
          }
          return _listResponse([
            _leaveJson(id: 41, jenis: 'Izin', lampiranPath: null),
          ]);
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

        await tester.tap(find.text('Budi Santoso'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('section_no_attachment')), findsOneWidget);
        expect(
          find.text('Pengajuan ini tidak memiliki dokumen pendukung.'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('btn_preview_attachment')), findsNothing);
        expect(find.byKey(const Key('btn_download_attachment')), findsNothing);
        expect(attachmentEndpointCalled, isFalse);
      },
    );

    testWidgets(
      '10. HR tetap dapat Menyetujui dan Menolak pengajuan setelah membuka & menutup preview lampiran',
      (tester) async {
        tester.view.physicalSize = const Size(430, 920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var statusItem61 = 'Menunggu';
        var statusItem62 = 'Menunggu';
        var approveCalled = false;
        var rejectCalled = false;

        final mockClient = MockClient((request) async {
          if (request.url.path.endsWith('/attachment')) {
            return http.Response.bytes(
              _validJpegBytes,
              200,
              headers: {
                'content-type': 'image/jpeg',
                'content-disposition': 'inline; filename="surat.jpg"',
              },
            );
          }
          if (request.url.path.endsWith('/leave-requests/61/approve')) {
            approveCalled = true;
            statusItem61 = 'Disetujui';
            return http.Response(
              jsonEncode({
                'message': 'Pengajuan berhasil disetujui.',
                'synced_attendance_dates': ['2026-06-15'],
                'data': _leaveJson(
                  id: 61,
                  status: statusItem61,
                  catatanHr: 'Lampiran valid',
                ),
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/leave-requests/62/reject')) {
            rejectCalled = true;
            statusItem62 = 'Ditolak';
            return http.Response(
              jsonEncode({
                'message': 'Pengajuan berhasil ditolak.',
                'data': _leaveJson(
                  id: 62,
                  jenis: 'Izin',
                  status: statusItem62,
                  catatanHr: 'Dokumen buram',
                ),
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/leave-requests/61')) {
            return http.Response(
              jsonEncode({
                'message': 'OK',
                'data': _leaveJson(
                  id: 61,
                  status: statusItem61,
                  lampiranPath: 'leave_attachments/surat_61.jpg',
                ),
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/leave-requests/62')) {
            return http.Response(
              jsonEncode({
                'message': 'OK',
                'data': _leaveJson(
                  id: 62,
                  jenis: 'Izin',
                  status: statusItem62,
                  lampiranPath: 'leave_attachments/surat_62.jpg',
                ),
              }),
              200,
            );
          }
          return _listResponse([
            _leaveJson(
              id: 61,
              status: statusItem61,
              lampiranPath: 'leave_attachments/surat_61.jpg',
            ),
            _leaveJson(
              id: 62,
              jenis: 'Izin',
              status: statusItem62,
              lampiranPath: 'leave_attachments/surat_62.jpg',
            ),
          ]);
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

        // Alur 10A: Buka detail #61 -> Lihat Lampiran -> Tutup Preview -> Setujui
        await tester.tap(find.text('surat_61.jpg'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('btn_preview_attachment')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_preview_attachment')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('attachment_image_viewer')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('btn_close_attachment_preview')));
        await tester.pumpAndSettle();

        final approveBtn = find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Setujui'),
        );
        await tester.ensureVisible(approveBtn);
        await tester.pumpAndSettle();
        await tester.tap(approveBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Konfirmasi Setujui'));
        await tester.pumpAndSettle();

        expect(approveCalled, isTrue);

        // Tutup detail sheet #61
        await tester.ensureVisible(find.text('Tutup'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tutup'));
        await tester.pumpAndSettle();

        // Alur 10B: Buka detail #62 -> Lihat Lampiran -> Tutup Preview -> Tolak
        await tester.tap(find.text('surat_62.jpg'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('btn_preview_attachment')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_preview_attachment')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_close_attachment_preview')));
        await tester.pumpAndSettle();

        final rejectBtn = find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Tolak'),
        );
        await tester.ensureVisible(rejectBtn);
        await tester.pumpAndSettle();
        await tester.tap(rejectBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Konfirmasi Tolak'));
        await tester.pumpAndSettle();

        expect(rejectCalled, isTrue);
      },
    );
  });
}
