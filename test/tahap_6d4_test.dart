import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/models/classification_model.dart';
import 'package:presensi_prj_mobile/models/report_model.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/screens/classification_screen.dart';
import 'package:presensi_prj_mobile/screens/hr/hr_attendance_report_screen.dart';
import 'package:presensi_prj_mobile/screens/hr/hr_classification_report_screen.dart';
import 'package:presensi_prj_mobile/screens/model_evaluation_screen.dart';
import 'package:presensi_prj_mobile/screens/shells/hr_shell.dart';
import 'package:presensi_prj_mobile/services/classification_service.dart';
import 'package:presensi_prj_mobile/services/hr_directory_service.dart';
import 'package:presensi_prj_mobile/services/report_service.dart';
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

Map<String, dynamic> _sampleAttendanceRow({
  int idSummary = 10,
  int idEmployee = 12,
  String name = 'Budi Santoso',
  String code = 'PRJ-012',
  String dept = 'Produksi',
  String pos = 'Operator',
  int? kehadiran = 24,
  int terlambat = 2,
  int? izin = 1,
  int? sakit = 0,
  int alpha = 0,
  int? hariKerja = 25,
  double? persentase = 96.0,
}) {
  return {
    'id_summary': idSummary,
    'id_employee': idEmployee,
    'tanggal_mulai': '2026-10-01',
    'tanggal_selesai': '2026-10-31',
    'jumlah_kehadiran': kehadiran,
    'jumlah_keterlambatan': terlambat,
    'jumlah_izin': izin,
    'jumlah_sakit': sakit,
    'jumlah_alpha': alpha,
    'hari_kerja_terverifikasi': hariKerja,
    'persentase_kehadiran': persentase,
    'durasi_jam_kerja': 192.5,
    'total_jam_lembur': 4.0,
    'employee': {
      'id_employee': idEmployee,
      'employee_code': code,
      'nama_karyawan': name,
      'unit_kerja': dept,
      'department': {'id_department': 1, 'nama_departemen': dept},
      'position': {'id_position': 2, 'nama_jabatan': pos},
    },
  };
}

Map<String, dynamic> _sampleClassificationRow({
  int id = 101,
  int idEmployee = 12,
  String name = 'Budi Santoso',
  String kelas = 'Disiplin',
  int? kehadiran = 24,
  int? hariKerja = 25,
  double? persentase = 96.0,
}) {
  return {
    'id_classification': id,
    'id_summary': 10,
    'kelas_prediksi': kelas,
    'metode': 'Gaussian Naive Bayes',
    'model_version': 'prototype-1.0',
    'probabilitas_tertinggi': 1.0,
    'skor_log_posterior': {
      'Disiplin': -9.95,
      'Cukup Disiplin': -2562838.24,
      'Tidak Disiplin': -459886667.18,
    },
    'probabilitas_posterior': {
      'Disiplin': 1.0,
      'Cukup Disiplin': 0.0,
      'Tidak Disiplin': 0.0,
    },
    'tanggal_klasifikasi': '2026-11-02T09:00:00+07:00',
    'attendance_summary': _sampleAttendanceRow(
      idSummary: 10,
      idEmployee: idEmployee,
      name: name,
      kehadiran: kehadiran,
      hariKerja: hariKerja,
      persentase: persentase,
    ),
  };
}

Map<String, dynamic> _sampleEvaluationJson({Map<String, dynamic>? evaluation}) {
  return {
    'status': 'PROTOTIPE - EVALUASI HOLDOUT BELUM VALID',
    'message': 'Model Gaussian Naive Bayes yang terintegrasi masih berstatus prototipe teknis.',
    'model_info': {
      'model_name': 'Gaussian Naive Bayes',
      'model_version': 'prototype-1.0',
      'trained_at_note': 'Dibangun dari dataset historis Mei-Desember 2025; 125 baris berlabel kerja.',
      'feature_order': [
        'Jumlah Kehadiran',
        'Jumlah Izin',
        'Jumlah Sakit',
        'Hari Kerja Terverifikasi',
        'Persentase Kehadiran',
      ],
      'classes': ['Cukup Disiplin', 'Disiplin', 'Tidak Disiplin'],
      'training_class_count': {
        'Cukup Disiplin': 3,
        'Disiplin': 121,
        'Tidak Disiplin': 1,
      },
      'decision_rule': 'Pilih kelas dengan nilai log-posterior terbesar.',
      'warning': 'Label kerja berasal dari label usulan/sementara; distribusi kelas sangat timpang.',
      'catatan_metodologis': [
        'Model dilatih menggunakan 125 baris berlabel kerja.',
        'Evaluasi holdout tidak dilakukan karena kelas minoritas tidak mencukupi.',
      ],
    },
    'audit_data': {
      'total_summaries': 20,
      'labeled_summaries': 0,
      'unlabeled_summaries': 20,
      'class_distribution': [],
    },
    'evaluation': evaluation,
  };
}

void main() {
  group('Tahap 6D.4 — Parsing Laporan, Validasi Periode/NULL, & Ekspor', () {
    test('1, 4, 6, 8: Parsing AttendanceReportModel & ClassificationReportModel mempertahankan NULL dan statistik', () {
      final attJson = {
        'message': 'Laporan presensi bulanan berhasil diambil.',
        'periode': '2026-10',
        'tanggal_mulai': '2026-10-01',
        'tanggal_selesai': '2026-10-31',
        'summary': {
          'total_karyawan': 2,
          'total_hadir': 24,
          'total_terlambat': 2,
          'total_izin': 1,
          'total_sakit': 0,
          'total_alpha': 1,
          'total_durasi_jam_kerja': 192.5,
        },
        'data': [
          _sampleAttendanceRow(),
          _sampleAttendanceRow(
            idSummary: 11,
            idEmployee: 13,
            name: 'Siti Aminah',
            code: 'PRJ-013',
            kehadiran: null,
            izin: null,
            sakit: null,
            hariKerja: null,
            persentase: null,
          ),
        ],
      };

      final attReport = AttendanceReportModel.fromJson(attJson);
      expect(attReport.periode, '2026-10');
      expect(attReport.summary.totalKaryawan, 2);
      expect(attReport.summary.totalHadir, 24);
      expect(attReport.summary.totalTerlambat, 2);
      expect(attReport.summary.totalIzin, 1);
      expect(attReport.summary.totalSakit, 0);
      expect(attReport.summary.totalAlpha, 1);
      expect(attReport.rows.length, 2);
      expect(attReport.rows.first.employee?.employeeCode, 'PRJ-012');
      expect(attReport.rows.first.employee?.departemen, 'Produksi');
      expect(attReport.rows.first.employee?.jabatan, 'Operator');
      // Nilai NULL wajib tetap null (tidak pernah diubah menjadi 0)
      expect(attReport.rows[1].jumlahKehadiran, isNull);
      expect(attReport.rows[1].hariKerjaTerverifikasi, isNull);
      expect(attReport.rows[1].persentaseKehadiran, isNull);
      expect(attReport.rows[1].formattedPersentaseKehadiran, '-');

      final clsJson = {
        'message': 'Laporan klasifikasi kedisiplinan berhasil diambil.',
        'periode': '2026-10',
        'tanggal_mulai': '2026-10-01',
        'tanggal_selesai': '2026-10-31',
        'summary': {
          'total_karyawan_diklasifikasi': 3,
          'distribusi_kelas': {
            'Disiplin': 1,
            'Cukup Disiplin': 1,
            'Tidak Disiplin': 1,
          },
        },
        'disclaimer': 'Hasil klasifikasi Gaussian Naive Bayes (prototype-1.0) merupakan informasi pendukung evaluasi, bukan keputusan final perusahaan.',
        'data': [
          _sampleClassificationRow(id: 1, kelas: 'Disiplin'),
          _sampleClassificationRow(id: 2, kelas: 'Cukup Disiplin'),
          _sampleClassificationRow(id: 3, kelas: 'Tidak Disiplin'),
        ],
      };

      final clsReport = ClassificationReportModel.fromJson(clsJson);
      expect(clsReport.summary.totalKaryawanDiklasifikasi, 3);
      expect(clsReport.summary.countFor('Disiplin'), 1);
      expect(clsReport.summary.countFor('Cukup Disiplin'), 1);
      expect(clsReport.summary.countFor('Tidak Disiplin'), 1);
      expect(clsReport.disclaimer, contains('bukan keputusan final'));
      expect(clsReport.rows.length, 3);
      expect(clsReport.rows.first.modelVersion, 'prototype-1.0');
    });

    test('7: ClassificationPeriodValidator menolak periode berjalan/mendatang & menerima periode selesai', () {
      final refDate = DateTime(2026, 12, 22);
      // Oktober 2026 sudah selesai (2026-10-31 < 2026-12-22)
      expect(
        ClassificationPeriodValidator.isCompletedPeriod(
          2026,
          10,
          referenceDate: refDate,
        ),
        isTrue,
      );
      expect(
        ClassificationPeriodValidator.validatePeriod(
          2026,
          10,
          referenceDate: refDate,
        ),
        isNull,
      );

      // Desember 2026 belum selesai (2026-12-31 >= 2026-12-22)
      expect(
        ClassificationPeriodValidator.isCompletedPeriod(
          2026,
          12,
          referenceDate: refDate,
        ),
        isFalse,
      );
      expect(
        ClassificationPeriodValidator.validatePeriod(
          2026,
          12,
          referenceDate: refDate,
        ),
        contains('belum berakhir'),
      );

      // Januari 2027 di masa depan
      expect(
        ClassificationPeriodValidator.isCompletedPeriod(
          2027,
          1,
          referenceDate: refDate,
        ),
        isFalse,
      );
    });

    test('2 & 5: ReportService mengirim filter query aktual & mengunduh CSV/PDF via ApiClient.downloadBytes', () async {
      final requests = <Uri>[];
      final mockClient = MockClient((req) async {
        requests.add(req.url);
        if (req.url.path.endsWith('/reports/attendances/export')) {
          return http.Response.bytes(
            utf8.encode('\uFEFFKode,Nama\nPRJ-012,Budi'),
            200,
            headers: {
              'content-type': 'text/csv; charset=UTF-8',
              'content-disposition':
                  'attachment; filename="laporan_presensi_2026-10.csv"',
            },
          );
        }
        if (req.url.path.endsWith('/reports/classifications/export')) {
          return http.Response.bytes(
            Uint8List.fromList([0x25, 0x50, 0x44, 0x46]),
            200,
            headers: {
              'content-type': 'application/pdf',
              'content-disposition':
                  'attachment; filename="laporan_klasifikasi_2026-10.pdf"',
            },
          );
        }
        if (req.url.path.endsWith('/reports/attendances')) {
          return http.Response(
            jsonEncode({
              'message': 'OK',
              'periode': '2026-10',
              'tanggal_mulai': '2026-10-01',
              'tanggal_selesai': '2026-10-31',
              'summary': {
                'total_karyawan': 1,
                'total_hadir': 24,
                'total_terlambat': 1,
                'total_izin': 0,
                'total_sakit': 0,
                'total_alpha': 0,
                'total_durasi_jam_kerja': 180.0,
              },
              'data': [_sampleAttendanceRow()],
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'message': 'Forbidden'}), 403);
      });

      final apiClient = ApiClient(
        tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
        httpClient: mockClient,
      );
      final service = ReportService(apiClient: apiClient);

      final attRes = await service.fetchAttendanceReport(
        bulan: 10,
        tahun: 2026,
        idDepartment: 1,
        idEmployee: 12,
      );
      expect(attRes.isSuccess, isTrue);
      expect(requests.last.queryParameters['bulan'], '10');
      expect(requests.last.queryParameters['tahun'], '2026');
      expect(requests.last.queryParameters['id_department'], '1');
      expect(requests.last.queryParameters['id_employee'], '12');

      final csvRes = await service.exportAttendanceReport(
        format: 'csv',
        bulan: 10,
        tahun: 2026,
        idDepartment: 1,
      );
      expect(csvRes.isSuccess, isTrue);
      expect(csvRes.data!.filename, 'laporan_presensi_2026-10.csv');
      expect(csvRes.data!.format, 'csv');
      expect(csvRes.data!.sizeBytes, greaterThan(0));
      expect(requests.last.queryParameters['format'], 'csv');

      final pdfRes = await service.exportClassificationReport(
        format: 'pdf',
        bulan: 10,
        tahun: 2026,
        kelasPrediksi: 'Disiplin',
      );
      expect(pdfRes.isSuccess, isTrue);
      expect(pdfRes.data!.filename, 'laporan_klasifikasi_2026-10.pdf');
      expect(pdfRes.data!.format, 'pdf');
      expect(requests.last.queryParameters['kelas_prediksi'], 'Disiplin');
    });
  });

  group(
    'Tahap 6D.4 — Widget Laporan Presensi, Klasifikasi, Evaluasi & RBAC',
    () {
      testWidgets(
        '3, 4, 5, 11, 12, 13: HrAttendanceReportScreen loading, summary, pagination, ekspor CSV, empty, error & retry',
        (tester) async {
          final loadingCompleter = Completer<http.Response>();
          var failMode = false;
          var emptyMode = false;
          ReportExportFile? savedFile;

          final mockClient = MockClient((req) async {
            if (req.url.path.endsWith('/departments')) {
              return http.Response(
                jsonEncode({
                  'data': [
                    {'id_department': 1, 'nama_departemen': 'Produksi'},
                  ],
                }),
                200,
              );
            }
            if (req.url.path.endsWith('/employees')) {
              return http.Response(
                jsonEncode({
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
            if (req.url.path.endsWith('/reports/attendances/export')) {
              return http.Response.bytes(
                utf8.encode('Kode,Nama\nPRJ-012,Budi'),
                200,
                headers: {
                  'content-type': 'text/csv; charset=UTF-8',
                  'content-disposition':
                      'attachment; filename="laporan_presensi_2026-10.csv"',
                },
              );
            }
            if (!loadingCompleter.isCompleted) {
              return loadingCompleter.future;
            }
            if (failMode) {
              return http.Response(
                jsonEncode({'message': 'Server laporan gangguan'}),
                500,
              );
            }
            final rows = emptyMode
                ? <Map<String, dynamic>>[]
                : [
                    _sampleAttendanceRow(
                      idSummary: 10,
                      idEmployee: 12,
                      name: 'Budi Santoso',
                    ),
                    _sampleAttendanceRow(
                      idSummary: 11,
                      idEmployee: 13,
                      name: 'Siti Aminah',
                    ),
                    _sampleAttendanceRow(
                      idSummary: 12,
                      idEmployee: 14,
                      name: 'Andi Wijaya',
                    ),
                  ];
            return http.Response(
              jsonEncode({
                'message': 'OK',
                'periode': '2026-10',
                'tanggal_mulai': '2026-10-01',
                'tanggal_selesai': '2026-10-31',
                'summary': {
                  'total_karyawan': rows.length,
                  'total_hadir': rows.isEmpty ? 0 : 72,
                  'total_terlambat': rows.isEmpty ? 0 : 4,
                  'total_izin': rows.isEmpty ? 0 : 2,
                  'total_sakit': rows.isEmpty ? 0 : 1,
                  'total_alpha': 0,
                  'total_durasi_jam_kerja': rows.isEmpty ? 0.0 : 576.0,
                },
                'data': rows,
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
              home: HrAttendanceReportScreen(
                user: _hrUser,
                reportService: ReportService(apiClient: apiClient),
                directoryService: HrDirectoryService(apiClient: apiClient),
                fileSaver: (file) async {
                  savedFile = file;
                  return '/downloads/${file.filename}';
                },
                initialMonth: 10,
                initialYear: 2026,
                pageSize: 2,
              ),
            ),
          );
          await tester.pump();

          // Loading state (11)
          expect(find.byType(CircularProgressIndicator), findsOneWidget);

          loadingCompleter.complete(
            http.Response(
              jsonEncode({
                'message': 'OK',
                'periode': '2026-10',
                'tanggal_mulai': '2026-10-01',
                'tanggal_selesai': '2026-10-31',
                'summary': {
                  'total_karyawan': 3,
                  'total_hadir': 72,
                  'total_terlambat': 4,
                  'total_izin': 2,
                  'total_sakit': 1,
                  'total_alpha': 0,
                  'total_durasi_jam_kerja': 576.0,
                },
                'data': [
                  _sampleAttendanceRow(
                    idSummary: 10,
                    idEmployee: 12,
                    name: 'Budi Santoso',
                  ),
                  _sampleAttendanceRow(
                    idSummary: 11,
                    idEmployee: 13,
                    name: 'Siti Aminah',
                  ),
                  _sampleAttendanceRow(
                    idSummary: 12,
                    idEmployee: 14,
                    name: 'Andi Wijaya',
                  ),
                ],
              }),
              200,
            ),
          );
          await tester.pumpAndSettle();

          // Ringkasan statistik & halaman 1 (4)
          expect(find.text('Ringkasan Periode 2026-10'), findsOneWidget);
          expect(find.text('72'), findsOneWidget);
          expect(find.text('Budi Santoso'), findsOneWidget);
          expect(find.text('Siti Aminah'), findsOneWidget);
          expect(find.text('Andi Wijaya'), findsNothing);

          // Ekspor CSV (5)
          await tester.tap(find.text('Ekspor CSV'));
          await tester.pumpAndSettle();
          expect(savedFile, isNotNull);
          expect(savedFile!.filename, 'laporan_presensi_2026-10.csv');
          // Tunggu SnackBar selesai agar tidak menutupi tombol pagination di bawah
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();

          // Pagination ke halaman 2 (3)
          await tester.ensureVisible(find.text('Berikutnya'));
          await tester.pumpAndSettle();
          expect(find.textContaining('Hal. 1 / 2'), findsOneWidget);
          await tester.tap(find.text('Berikutnya'));
          await tester.pumpAndSettle();
          expect(find.text('Andi Wijaya'), findsOneWidget);
          expect(find.textContaining('Hal. 2 / 2'), findsOneWidget);

          // Error & retry (13)
          failMode = true;
          await tester.tap(find.byTooltip('Segarkan'));
          await tester.pumpAndSettle();
          expect(find.text('Server laporan gangguan'), findsOneWidget);
          expect(find.text('Coba Lagi'), findsOneWidget);

          // Retry -> Empty state (12)
          failMode = false;
          emptyMode = true;
          await tester.tap(find.text('Coba Lagi'));
          await tester.pumpAndSettle();
          expect(find.text('Belum ada data laporan presensi'), findsOneWidget);
        },
      );

      testWidgets(
        '3, 7, 8, 9: ClassificationScreen filter kelas, pagination server, label & validasi periode belum berakhir',
        (tester) async {
          final queries = <Map<String, String>>[];
          final mockClient = MockClient((req) async {
            if (req.url.path.endsWith('/classifications')) {
              queries.add(Map<String, String>.from(req.url.queryParameters));
              final page =
                  int.tryParse(req.url.queryParameters['page'] ?? '1') ?? 1;
              final rows = page == 1
                  ? [
                      _sampleClassificationRow(
                        id: 101,
                        name: 'Budi Santoso',
                        kelas: 'Disiplin',
                      ),
                      _sampleClassificationRow(
                        id: 102,
                        name: 'Siti Aminah',
                        kelas: 'Cukup Disiplin',
                      ),
                    ]
                  : [
                      _sampleClassificationRow(
                        id: 103,
                        name: 'Andi Wijaya',
                        kelas: 'Tidak Disiplin',
                        kehadiran: null,
                        hariKerja: null,
                        persentase: null,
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
                    'data': rows,
                  },
                }),
                200,
              );
            }
            if (req.url.path.endsWith('/classifications/103')) {
              return http.Response(
                jsonEncode({
                  'message': 'OK',
                  'data': _sampleClassificationRow(
                    id: 103,
                    name: 'Andi Wijaya',
                    kelas: 'Tidak Disiplin',
                    kehadiran: null,
                    hariKerja: null,
                    persentase: null,
                  ),
                }),
                200,
              );
            }
            return http.Response(jsonEncode({'message': 'OK'}), 200);
          });

          final apiClient = ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
            httpClient: mockClient,
          );

          await tester.pumpWidget(
            MaterialApp(
              home: ClassificationScreen(
                user: _hrUser,
                classificationService: ClassificationService(
                  apiClient: apiClient,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Banner prototipe penelitian & label kelas (9)
          expect(
            find.textContaining('bukan keputusan disiplin resmi perusahaan'),
            findsOneWidget,
          );
          expect(find.text('Disiplin'), findsWidgets);
          expect(find.text('Cukup Disiplin'), findsWidgets);
          expect(find.text('Hal. 1 / 2'), findsOneWidget);

          // Pindah ke halaman 2 (pagination server) (3)
          await tester.tap(find.text('Berikutnya'));
          await tester.pumpAndSettle();
          expect(queries.last['page'], '2');
          expect(find.text('Andi Wijaya'), findsOneWidget);
          expect(find.text('Tidak Disiplin'), findsWidgets);

          // Buka detail item dengan fitur NULL -> tampil '-' bukan '0' (8)
          await tester.tap(find.text('Andi Wijaya'));
          await tester.pumpAndSettle();
          expect(find.text('Fitur Rekapitulasi Presensi'), findsOneWidget);
          expect(find.text('-'), findsWidgets);
          Navigator.of(tester.element(find.text('Fitur Rekapitulasi Presensi')))
              .pop();
          await tester.pumpAndSettle();

          // Filter kelas 'Disiplin' melalui dialog filter -> reset ke page 1 (2 & 3)
          await tester.tap(find.byTooltip('Filter Periode'));
          await tester.pumpAndSettle();
          await tester.tap(find.byType(DropdownButtonFormField<String?>));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Disiplin').last);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Terapkan'));
          await tester.pumpAndSettle();
          expect(queries.last['kelas_prediksi'], 'Disiplin');
          expect(queries.last['page'], '1');

          // Buka dialog Jalankan Klasifikasi -> pilih bulan berjalan (belum selesai) -> ditolak validasi periode (7)
          await tester.tap(find.text('Jalankan Klasifikasi'));
          await tester.pumpAndSettle();

          final now = DateTime.now();
          final currentMonthNames = [
            'Januari',
            'Februari',
            'Maret',
            'April',
            'Mei',
            'Juni',
            'Juli',
            'Agustus',
            'September',
            'Oktober',
            'November',
            'Desember',
          ];
          // Ubah bulan dropdown ke bulan berjalan (yang belum berakhir)
          final monthDropdown = find.byType(DropdownButtonFormField<int>).first;
          await tester.tap(monthDropdown);
          await tester.pumpAndSettle();
          await tester.tap(find.text(currentMonthNames[now.month - 1]).last);
          await tester.pumpAndSettle();

          final yearDropdown = find.byType(DropdownButtonFormField<int>).last;
          await tester.tap(yearDropdown);
          await tester.pumpAndSettle();
          await tester.tap(find.text('${now.year}').last);
          await tester.pumpAndSettle();

          await tester.tap(find.text('Proses'));
          await tester.pumpAndSettle();
          expect(find.textContaining('belum berakhir'), findsOneWidget);
        },
      );

      testWidgets(
        '10 & 14: ModelEvaluationScreen membedakan data latih in-sample vs holdout null & RBAC Karyawan ditolak',
        (tester) async {
          final mockClient = MockClient((req) async {
            return http.Response(jsonEncode(_sampleEvaluationJson()), 200);
          });
          final apiClient = ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-hr'),
            httpClient: mockClient,
          );
          final clsService = ClassificationService(apiClient: apiClient);

          // Karyawan ditolak
          await tester.pumpWidget(
            MaterialApp(
              home: ModelEvaluationScreen(
                key: const ValueKey('eval_karyawan'),
                user: _karyawanUser,
                classificationService: clsService,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Akses Khusus HR / Admin'), findsOneWidget);

          // HR dapat melihat metadata prototipe & info holdout belum tersedia
          await tester.pumpWidget(
            MaterialApp(
              home: ModelEvaluationScreen(
                key: const ValueKey('eval_hr'),
                user: _hrUser,
                classificationService: clsService,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text('PROTOTIPE - EVALUASI HOLDOUT BELUM VALID'),
            findsOneWidget,
          );
          expect(
            find.textContaining(
              'Distribusi Kelas Data Latih (Training / In-Sample)',
            ),
            findsOneWidget,
          );
          await tester.scrollUntilVisible(
            find.textContaining(
              'Evaluasi pengujian independen / holdout belum tersedia',
            ),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(
            find.textContaining(
              'Evaluasi pengujian independen / holdout belum tersedia',
            ),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        '14 & 15: RBAC Laporan (Karyawan ditolak, Admin read-only tanpa ekspor) & Navigasi Tab Laporan HrShell',
        (tester) async {
          final mockClient = MockClient((req) async {
            if (req.url.path.endsWith('/departments') ||
                req.url.path.endsWith('/employees')) {
              return http.Response(jsonEncode({'data': []}), 200);
            }
            if (req.url.path.endsWith('/reports/attendances')) {
              return http.Response(
                jsonEncode({
                  'message': 'OK',
                  'periode': '2026-10',
                  'tanggal_mulai': '2026-10-01',
                  'tanggal_selesai': '2026-10-31',
                  'summary': {
                    'total_karyawan': 1,
                    'total_hadir': 24,
                    'total_terlambat': 0,
                    'total_izin': 1,
                    'total_sakit': 0,
                    'total_alpha': 0,
                    'total_durasi_jam_kerja': 190.0,
                  },
                  'data': [_sampleAttendanceRow()],
                }),
                200,
              );
            }
            if (req.url.path.endsWith('/reports/classifications')) {
              return http.Response(
                jsonEncode({
                  'message': 'OK',
                  'periode': '2026-10',
                  'tanggal_mulai': '2026-10-01',
                  'tanggal_selesai': '2026-10-31',
                  'summary': {
                    'total_karyawan_diklasifikasi': 1,
                    'distribusi_kelas': {
                      'Disiplin': 1,
                      'Cukup Disiplin': 0,
                      'Tidak Disiplin': 0,
                    },
                  },
                  'disclaimer': 'Hasil klasifikasi Gaussian Naive Bayes (prototype-1.0) merupakan informasi pendukung evaluasi, bukan keputusan final perusahaan.',
                  'data': [_sampleClassificationRow()],
                }),
                200,
              );
            }
            return http.Response(jsonEncode({'data': []}), 200);
          });

          final apiClient = ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
            httpClient: mockClient,
          );
          final reportService = ReportService(apiClient: apiClient);
          final dirService = HrDirectoryService(apiClient: apiClient);

          // Karyawan ditolak pada Laporan Presensi & Klasifikasi
          await tester.pumpWidget(
            MaterialApp(
              home: HrAttendanceReportScreen(
                key: const ValueKey('att_rep_karyawan'),
                user: _karyawanUser,
                reportService: reportService,
                directoryService: dirService,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Akses Khusus HR / Admin'), findsOneWidget);

          // Admin hanya read-only tanpa tombol Ekspor CSV / Ekspor PDF
          await tester.pumpWidget(
            MaterialApp(
              home: HrClassificationReportScreen(
                key: const ValueKey('cls_rep_admin'),
                user: _adminUser,
                reportService: reportService,
                directoryService: dirService,
                initialMonth: 10,
                initialYear: 2026,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Budi Santoso'), findsOneWidget);
          expect(
            find.textContaining('Mode Hanya Lihat (Admin)'),
            findsOneWidget,
          );
          expect(find.text('Ekspor CSV'), findsNothing);
          expect(find.text('Ekspor PDF'), findsNothing);

          // HrShell -> Tab Laporan -> Buka Laporan Presensi Bulanan & Laporan Klasifikasi Kedisiplinan (15)
          await tester.pumpWidget(
            MaterialApp(
              home: HrShell(
                user: _hrUser,
                onLogout: () {},
                reportService: reportService,
                directoryService: dirService,
                classificationService: ClassificationService(
                  apiClient: apiClient,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('Laporan'));
          await tester.pumpAndSettle();
          expect(find.text('Laporan Presensi Bulanan'), findsOneWidget);
          expect(find.text('Laporan Klasifikasi Kedisiplinan'), findsOneWidget);
          // Pastikan tidak ada lagi badge placeholder Tahap 6D di Tab Laporan
          expect(find.text('Tahap 6D'), findsNothing);

          await tester.tap(find.text('Laporan Presensi Bulanan'));
          await tester.pumpAndSettle();
          expect(find.text('Ekspor CSV'), findsOneWidget);
          expect(find.text('Ekspor PDF'), findsOneWidget);
          expect(find.text('Budi Santoso'), findsOneWidget);
        },
      );
    },
  );
}
