import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/config/api_config.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/main.dart';
import 'package:presensi_prj_mobile/models/attendance_model.dart';
import 'package:presensi_prj_mobile/models/attendance_summary_model.dart';
import 'package:presensi_prj_mobile/models/classification_model.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/models/work_location_model.dart';
import 'package:presensi_prj_mobile/screens/attendance_summary_screen.dart';
import 'package:presensi_prj_mobile/screens/auth/access_denied_screen.dart';
import 'package:presensi_prj_mobile/screens/auth/offline_session_screen.dart';
import 'package:presensi_prj_mobile/screens/classification_screen.dart';
import 'package:presensi_prj_mobile/screens/dashboard_screen.dart';
import 'package:presensi_prj_mobile/screens/login_screen.dart';
import 'package:presensi_prj_mobile/screens/model_evaluation_screen.dart';
import 'package:presensi_prj_mobile/screens/shells/admin_shell.dart';
import 'package:presensi_prj_mobile/screens/shells/hr_shell.dart';
import 'package:presensi_prj_mobile/screens/shells/karyawan_shell.dart';
import 'package:presensi_prj_mobile/services/attendance_service.dart';
import 'package:presensi_prj_mobile/services/attendance_summary_service.dart';
import 'package:presensi_prj_mobile/services/auth_service.dart';
import 'package:presensi_prj_mobile/services/classification_service.dart';
import 'package:presensi_prj_mobile/services/location_service.dart';
import 'package:presensi_prj_mobile/services/token_storage_service.dart';
import 'package:presensi_prj_mobile/state/auth_controller.dart';

void main() {
  testWidgets('Verifikasi tampilan Halaman Login', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(onLoginSuccess: (_) {})),
    );

    // Verifikasi branding judul
    expect(find.text('Sistem Presensi Karyawan'), findsOneWidget);
    expect(find.text('Masuk Akun'), findsOneWidget);

    // Verifikasi kolom input username dan password
    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);

    // Verifikasi tombol Masuk ke Sistem
    expect(find.text('Masuk ke Sistem'), findsOneWidget);

    // Verifikasi indikator konfigurasi server
    expect(find.byIcon(Icons.settings_ethernet_rounded), findsOneWidget);
  });

  testWidgets('Verifikasi tampilan Dashboard setelah autentikasi berhasil', (
    WidgetTester tester,
  ) async {
    const testUser = UserModel(
      idUser: 1,
      idEmployee: 10,
      username: 'ahmad_fauzi',
      role: 'karyawan',
      statusUser: 'Aktif',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(user: testUser, onLogout: () {}),
      ),
    );

    // Verifikasi nama pengguna dan role muncul di dashboard
    expect(find.text('Ahmad_fauzi'), findsOneWidget);
    expect(find.text('ID: #1 • Role: KARYAWAN'), findsOneWidget);

    // Verifikasi tombol Presensi Masuk dan Pulang muncul
    expect(find.text('Presensi Masuk'), findsOneWidget);
    expect(find.text('Presensi Pulang'), findsOneWidget);

    // Verifikasi modul LBS dan Naive Bayes
    expect(find.text('Informasi Lokasi (LBS)'), findsOneWidget);
    expect(find.text('Model Klasifikasi Naïve Bayes'), findsOneWidget);

    // Verifikasi tombol logout di AppBar
    expect(find.byTooltip('Keluar Akun (Logout)'), findsOneWidget);
  });

  test('UserModel deserialisasi JSON dengan benar', () {
    final json = {
      'id_user': 2,
      'id_employee': 5,
      'username': 'budi',
      'role': 'karyawan',
      'status_user': 'Aktif',
    };

    final user = UserModel.fromJson(json);
    expect(user.idUser, 2);
    expect(user.idEmployee, 5);
    expect(user.username, 'budi');
    expect(user.role, 'karyawan');
    expect(user.displayName, 'Budi');
  });

  test('WorkLocationModel deserialisasi JSON dengan benar', () {
    final json = {
      'id_location': 1,
      'nama_lokasi': 'Kampus - Lokasi Uji',
      'alamat': 'Area kampus - titik pengujian LBS',
      'latitude': -6.554403,
      'longitude': 107.418562,
      'radius_meter': 100,
      'status_lokasi': 'Aktif',
    };

    final location = WorkLocationModel.fromJson(json);
    expect(location.idLocation, 1);
    expect(location.namaLokasi, 'Kampus - Lokasi Uji');
    expect(location.latitude, -6.554403);
    expect(location.longitude, 107.418562);
    expect(location.radiusMeter, 100);
    expect(location.statusLokasi, 'Aktif');
  });

  test('AttendanceModel deserialisasi JSON dengan benar termasuk waktu pulang dan durasi kerja', () {
    final json = {
      'id_attendance': 1,
      'id_employee': 1,
      'id_location': 1,
      'tanggal_presensi': '2026-10-20',
      'waktu_masuk': '2026-10-20T04:17:14.000000Z',
      'latitude_masuk': -6.554403,
      'longitude_masuk': 107.418562,
      'jarak_masuk_meter': 0.0,
      'waktu_pulang': '2026-10-20T12:05:18.000000Z',
      'latitude_pulang': -6.554403,
      'longitude_pulang': 107.418562,
      'durasi_jam_kerja': 7.80,
      'status_kehadiran': 'Hadir',
      'location': {
        'id_location': 1,
        'nama_lokasi': 'Kampus - Lokasi Uji',
        'latitude': -6.554403,
        'longitude': 107.418562,
        'radius_meter': 100,
        'status_lokasi': 'Aktif',
      },
    };

    final attendance = AttendanceModel.fromJson(json);
    expect(attendance.idAttendance, 1);
    expect(attendance.statusKehadiran, 'Hadir');
    expect(attendance.jarakMasukMeter, 0.0);
    expect(attendance.waktuPulang, isNotNull);
    expect(attendance.durasiJamKerja, 7.80);
    expect(attendance.formattedDurasiKerja, '7 jam 48 menit');
    expect(attendance.location?.namaLokasi, 'Kampus - Lokasi Uji');
  });

  testWidgets(
    'Verifikasi alur Presensi Pulang: belum presensi masuk, aktif setelah masuk, dan selesai pulang',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const testUser = UserModel(
        idUser: 1,
        idEmployee: 1,
        username: 'karyawan_test',
        role: 'karyawan',
        statusUser: 'Aktif',
      );

      const testLocation = WorkLocationModel(
        idLocation: 1,
        namaLokasi: 'Kampus - Lokasi Uji',
        alamat: 'Area kampus - titik pengujian LBS',
        latitude: -6.554403,
        longitude: 107.418562,
        radiusMeter: 100,
        statusLokasi: 'Aktif',
      );

      // KASUS 1: Belum presensi masuk sama sekali
      final fakeServiceNoAttendance = FakeAttendanceService(
        attendance: null,
        location: testLocation,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(
            key: const Key('dashboard_kasus1'),
            user: testUser,
            onLogout: () {},
            attendanceService: fakeServiceNoAttendance,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Belum Presensi'), findsOneWidget);
      expect(find.text('Menunggu Masuk'), findsOneWidget);

      // Klik tombol Presensi Pulang saat belum presensi masuk -> muncul dialog penolakan
      await tester.tap(find.text('Presensi Pulang'));
      await tester.pumpAndSettle();

      expect(find.text('Belum Presensi Masuk'), findsOneWidget);
      expect(
        find.textContaining('Silakan lakukan presensi masuk terlebih dahulu'),
        findsOneWidget,
      );
      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();

      // KASUS 2: Sudah Presensi Masuk, Belum Presensi Pulang
      final checkedInAttendance = AttendanceModel(
        idAttendance: 1,
        idEmployee: 1,
        idLocation: 1,
        tanggalPresensi: '2026-10-20',
        waktuMasuk: DateTime(2026, 10, 20, 11, 17, 14),
        statusKehadiran: 'Hadir',
        jarakMasukMeter: 0.0,
        location: testLocation,
      );

      final fakeServiceCheckedIn = FakeAttendanceService(
        attendance: checkedInAttendance,
        location: testLocation,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(
            key: const Key('dashboard_kasus2'),
            user: testUser,
            onLogout: () {},
            attendanceService: fakeServiceCheckedIn,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sudah Presensi (Hadir)'), findsOneWidget);
      expect(find.text('11:17:14 WIB'), findsOneWidget);
      expect(find.text('Sudah Masuk'), findsOneWidget);
      expect(find.text('Presensi Pulang'), findsOneWidget);

      // KASUS 3: Sudah Selesai Presensi Pulang
      final checkedOutAttendance = AttendanceModel(
        idAttendance: 1,
        idEmployee: 1,
        idLocation: 1,
        tanggalPresensi: '2026-10-20',
        waktuMasuk: DateTime(2026, 10, 20, 11, 17, 14),
        waktuPulang: DateTime(2026, 10, 20, 17, 05, 18),
        durasiJamKerja: 5.80,
        statusKehadiran: 'Hadir',
        jarakMasukMeter: 0.0,
        location: testLocation,
      );

      final fakeServiceCheckedOut = FakeAttendanceService(
        attendance: checkedOutAttendance,
        location: testLocation,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(
            key: const Key('dashboard_kasus3'),
            user: testUser,
            onLogout: () {},
            attendanceService: fakeServiceCheckedOut,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifikasi tampilan selesai presensi pulang
      expect(find.textContaining('Presensi Selesai'), findsOneWidget);
      expect(find.text('17:05:18 WIB'), findsOneWidget);
      expect(find.text('Sudah Pulang'), findsOneWidget);
      expect(find.textContaining('5 jam 48 menit'), findsWidgets);

      // Klik tombol Sudah Pulang -> menampilkan dialog "Presensi Pulang Sudah Tercatat"
      await tester.tap(find.text('Sudah Pulang'));
      await tester.pumpAndSettle();

      expect(find.text('Presensi Pulang Sudah Tercatat'), findsOneWidget);
      expect(find.textContaining('17:05:18 WIB'), findsWidgets);
      expect(find.textContaining('5 jam 48 menit'), findsWidgets);
      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();

      // Uji layar 320x640 bebas overflow saat sudah pulang
      tester.view.physicalSize = const Size(320, 640);
      await tester.pumpAndSettle();
      expect(find.textContaining('Presensi Selesai'), findsOneWidget);
    },
  );

  // =========================================================================
  // PENGUJIAN INTEGRASI GAUSSIAN NAIVE BAYES (prototype-1.0)
  // =========================================================================

  test(
    'AttendanceSummaryModel mempertahankan nilai null tanpa mengubah ke 0',
    () {
      final jsonNull = {
        'id_summary': 12,
        'id_employee': 3,
        'periode': '2026-10',
        'jumlah_kehadiran': null,
        'jumlah_izin': null,
        'jumlah_sakit': null,
        'hari_kerja_terverifikasi': null,
        'persentase_kehadiran': null,
      };

      final summaryNull = AttendanceSummaryModel.fromJson(jsonNull);
      expect(summaryNull.idSummary, 12);
      expect(summaryNull.idEmployee, 3);
      expect(summaryNull.jumlahKehadiran, isNull);
      expect(summaryNull.jumlahIzin, isNull);
      expect(summaryNull.jumlahSakit, isNull);
      expect(summaryNull.hariKerjaTerverifikasi, isNull);
      expect(summaryNull.persentaseKehadiran, isNull);
      expect(
        AttendanceSummaryModel.formatNullableInt(summaryNull.jumlahKehadiran),
        '-',
      );
      expect(summaryNull.formattedPersentaseKehadiran, '-');
      expect(summaryNull.hasIncompleteFeatures, isTrue);
      expect(summaryNull.missingNullFeatures.length, 5);

      final jsonFilled = {
        'id_summary': 13,
        'id_employee': 1,
        'periode': '2026-10',
        'jumlah_kehadiran': 24,
        'jumlah_izin': 1,
        'jumlah_sakit': 0,
        'hari_kerja_terverifikasi': 25,
        'persentase_kehadiran': '96.0',
      };

      final summaryFilled = AttendanceSummaryModel.fromJson(jsonFilled);
      expect(summaryFilled.jumlahKehadiran, 24);
      expect(summaryFilled.jumlahIzin, 1);
      expect(summaryFilled.jumlahSakit, 0);
      expect(summaryFilled.hariKerjaTerverifikasi, 25);
      expect(summaryFilled.persentaseKehadiran, 96.0);
      expect(summaryFilled.formattedPersentaseKehadiran, '96%');
      expect(summaryFilled.hasIncompleteFeatures, isFalse);
    },
  );

  test('ClassificationResultModel & ClassifyResponseModel parsing skor_log_posterior dan batch rejected', () {
    final singleJson = {
      'message': 'Klasifikasi kedisiplinan karyawan berhasil dilakukan.',
      'id_employee': 1,
      'periode': '2026-10',
      'kelas_prediksi': 'Disiplin',
      'skor_log_posterior': {
        'Disiplin': -9.95385890095626,
        'Cukup Disiplin': -2562838.2450142126,
        'Tidak Disiplin': -459886667.18602103,
      },
      'probabilitas_posterior': {
        'Disiplin': 1.0,
        'Cukup Disiplin': 0.0,
        'Tidak Disiplin': 0.0,
      },
      'model_version': 'prototype-1.0',
      'tanggal_klasifikasi': '2026-12-22T02:15:00+00:00',
      'features_used': {
        'Jumlah Kehadiran': 24,
        'Jumlah Izin': 1,
        'Jumlah Sakit': 0,
        'Hari Kerja Terverifikasi': 25,
        'Persentase Kehadiran': 96,
      },
      'warning': 'Label kerja berasal dari label usulan/sementara.',
      'data': {
        'id_classification': 10,
        'id_summary': 1,
        'kelas_prediksi': 'Disiplin',
        'metode': 'Gaussian Naive Bayes',
        'model_version': 'prototype-1.0',
        'skor_log_posterior': {
          'Disiplin': -9.95,
          'Cukup Disiplin': -2562838.24,
          'Tidak Disiplin': -459886667.18,
        },
        'attendance_summary': {
          'id_summary': 1,
          'id_employee': 1,
          'periode': '2026-10',
          'jumlah_kehadiran': 24,
          'jumlah_izin': 1,
          'jumlah_sakit': 0,
          'hari_kerja_terverifikasi': 25,
          'persentase_kehadiran': 96,
        },
      },
    };

    final singleResp = ClassifyResponseModel.fromJson(singleJson);
    expect(singleResp.isBatch, isFalse);
    expect(singleResp.kelasPrediksi, 'Disiplin');
    expect(singleResp.modelVersion, 'prototype-1.0');
    expect(singleResp.skorLogPosterior?['Disiplin'], closeTo(-9.9538, 0.001));
    expect(
      singleResp.skorLogPosterior?['Tidak Disiplin'],
      lessThan(-400000000),
    );
    expect(singleResp.data?.metode, 'Gaussian Naive Bayes');
    expect(singleResp.warning, contains('label usulan'));

    final batchJson = {
      'message': 'Klasifikasi batch selesai.',
      'periode': '2026-10',
      'model_version': 'prototype-1.0',
      'warning': 'Status prototipe.',
      'total_diproses': 1,
      'total_ditolak': 1,
      'data': [singleJson['data']],
      'rejected': [
        {
          'id_summary': 2,
          'id_employee': 2,
          'missing_features': [
            'hari_kerja_terverifikasi',
            'persentase_kehadiran',
          ],
          'message': 'Fitur bernilai NULL.',
        },
      ],
    };

    final batchResp = ClassifyResponseModel.fromJson(batchJson);
    expect(batchResp.isBatch, isTrue);
    expect(batchResp.totalDiproses, 1);
    expect(batchResp.totalDitolak, 1);
    expect(batchResp.batchData.length, 1);
    expect(batchResp.rejected.length, 1);
    expect(batchResp.rejected.first.missingFeatures, [
      'hari_kerja_terverifikasi',
      'persentase_kehadiran',
    ]);
  });

  test('EvaluationResponseModel aman saat evaluation == null', () {
    final evalJson = {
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
        'warning': 'Label kerja berasal dari label usulan/sementara.',
        'catatan_metodologis': [
          'Model dilatih menggunakan 125 baris berlabel kerja.',
        ],
      },
      'audit_data': {
        'total_summaries': 0,
        'labeled_summaries': 0,
        'unlabeled_summaries': 0,
        'class_distribution': [],
      },
      'evaluation': null,
    };

    final parsed = EvaluationResponseModel.fromJson(evalJson);
    expect(parsed.status, 'PROTOTIPE - EVALUASI HOLDOUT BELUM VALID');
    expect(parsed.evaluation, isNull);
    expect(parsed.hasValidEvaluation, isFalse);
    expect(parsed.modelInfo?.modelVersion, 'prototype-1.0');
    expect(parsed.modelInfo?.featureOrder.length, 5);
    expect(parsed.modelInfo?.trainingClassCount['Disiplin'], 121);
    expect(parsed.auditData?.totalSummaries, 0);
  });

  test('ClassificationService memvalidasi kontrak payload dan menangani error 422 & 404', () async {
    expect(ClassificationService.buildClassifyPayload(), isNull);
    expect(ClassificationService.buildClassifyPayload(idEmployee: 1), isNull);
    expect(
      ClassificationService.buildClassifyPayload(
        idEmployee: 1,
        periode: '2026-10',
      ),
      {'id_employee': 1, 'periode': '2026-10'},
    );
    expect(ClassificationService.buildClassifyPayload(idSummary: 5), {
      'id_summary': 5,
    });
    expect(ClassificationService.buildClassifyPayload(periode: '2026-10'), {
      'periode': '2026-10',
    });

    final mockClient422 = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'message':
              'Tidak dapat mengklasifikasi karena ada fitur bernilai NULL.',
          'missing_features': ['jumlah_izin', 'hari_kerja_terverifikasi'],
        }),
        422,
      );
    });

    final service422 = ClassificationService(
      tokenStorage: _FakeTokenStorage('dummy-token'),
      client: mockClient422,
    );
    final res422 = await service422.classify(idEmployee: 1, periode: '2026-10');
    expect(res422.isSuccess, isFalse);
    expect(res422.isUnprocessable, isTrue);
    expect(res422.missingFeatures, ['jumlah_izin', 'hari_kerja_terverifikasi']);

    final mockClient404 = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'message': 'Rekapitulasi belum tersedia untuk periode tersebut.',
        }),
        404,
      );
    });

    final service404 = ClassificationService(
      tokenStorage: _FakeTokenStorage('dummy-token'),
      client: mockClient404,
    );
    final res404 = await service404.classify(idEmployee: 1, periode: '2026-10');
    expect(res404.isSuccess, isFalse);
    expect(res404.isNotFound, isTrue);
    expect(res404.message, contains('Rekapitulasi belum tersedia'));
  });

  testWidgets(
    'AttendanceSummaryScreen menampilkan "-" untuk fitur bernilai null',
    (WidgetTester tester) async {
      const adminUser = UserModel(
        idUser: 1,
        idEmployee: null,
        username: 'admin',
        role: 'admin',
        statusUser: 'Aktif',
      );

      final fakeSummaryService = _FakeAttendanceSummaryService([
        const AttendanceSummaryModel(
          idSummary: 99,
          idEmployee: 4,
          periode: '2026-10',
          jumlahKehadiran: null,
          jumlahIzin: null,
          jumlahSakit: null,
          hariKerjaTerverifikasi: null,
          persentaseKehadiran: null,
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: AttendanceSummaryScreen(
            user: adminUser,
            summaryService: fakeSummaryService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Karyawan #4'), findsOneWidget);
      expect(find.text('-'), findsAtLeastNWidgets(5));
      expect(find.text('0%'), findsNothing);
    },
  );

  testWidgets('ModelEvaluationScreen tampil aman ketika evaluation == null', (
    WidgetTester tester,
  ) async {
    final fakeClassService = _FakeClassificationService(
      evaluation: const EvaluationResponseModel(
        status: 'PROTOTIPE - EVALUASI HOLDOUT BELUM VALID',
        message: 'Model Gaussian Naive Bayes masih berstatus prototipe teknis.',
        modelInfo: ModelInfoModel(
          modelName: 'Gaussian Naive Bayes',
          modelVersion: 'prototype-1.0',
          trainedAtNote: '125 baris berlabel kerja.',
          featureOrder: [
            'Jumlah Kehadiran',
            'Jumlah Izin',
            'Jumlah Sakit',
            'Hari Kerja Terverifikasi',
            'Persentase Kehadiran',
          ],
          classes: ['Cukup Disiplin', 'Disiplin', 'Tidak Disiplin'],
          trainingClassCount: {
            'Cukup Disiplin': 3,
            'Disiplin': 121,
            'Tidak Disiplin': 1,
          },
          decisionRule: 'Pilih kelas dengan nilai log-posterior terbesar.',
          warning: 'Label kerja berasal dari label usulan/sementara.',
          catatanMetodologis: [
            'Evaluasi holdout tidak dilakukan karena kelas minoritas tidak mencukupi.',
          ],
        ),
        auditData: AuditDataModel(
          totalSummaries: 0,
          labeledSummaries: 0,
          unlabeledSummaries: 0,
          classDistribution: [],
        ),
        evaluation: null,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ModelEvaluationScreen(classificationService: fakeClassService),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('PROTOTIPE - EVALUASI HOLDOUT BELUM VALID'),
      findsOneWidget,
    );
    expect(find.text('prototype-1.0'), findsOneWidget);
    expect(find.text('Jumlah Kehadiran'), findsOneWidget);
    expect(find.textContaining('121 sampel'), findsOneWidget);
  });

  testWidgets(
    'ClassificationScreen menampilkan metode Gaussian Naive Bayes dan detail log-posterior',
    (WidgetTester tester) async {
      const adminUser = UserModel(
        idUser: 1,
        idEmployee: null,
        username: 'admin',
        role: 'admin',
        statusUser: 'Aktif',
      );

      final fakeClassService = _FakeClassificationService(
        classifications: const [
          ClassificationResultModel(
            idClassification: 7,
            idSummary: 1,
            idEmployee: 1,
            periode: '2026-10',
            kelasPrediksi: 'Disiplin',
            metode: 'Gaussian Naive Bayes',
            modelVersion: 'prototype-1.0',
            skorLogPosterior: {
              'Disiplin': -9.95,
              'Cukup Disiplin': -2562838.24,
              'Tidak Disiplin': -459886667.18,
            },
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ClassificationScreen(
            user: adminUser,
            classificationService: fakeClassService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Gaussian Naive Bayes'), findsOneWidget);
      expect(find.text('v: prototype-1.0'), findsOneWidget);
      expect(find.text('Disiplin'), findsOneWidget);

      await tester.tap(find.text('Gaussian Naive Bayes'));
      await tester.pumpAndSettle();

      expect(find.text('Skor Log-Posterior per Kelas'), findsOneWidget);
      expect(find.text('-9.95'), findsOneWidget);
    },
  );

  test('AttendanceSummaryModel menurunkan periode dari tanggal_mulai dan mem-parse field Laravel aktual', () {
    final laravelRow = {
      'id_summary': 5,
      'id_employee': 1,
      'tanggal_mulai': '2026-12-01',
      'tanggal_selesai': '2026-12-31',
      'jumlah_kehadiran': 1,
      'jumlah_keterlambatan': 2,
      'jumlah_izin': 0,
      'jumlah_sakit': 0,
      'durasi_jam_kerja': 0.83,
      'jumlah_alpha': 15,
      'hari_kerja_terverifikasi': 23,
      'persentase_kehadiran': 4.35,
      'kelas_aktual': 'Tidak Disiplin',
    };

    final model = AttendanceSummaryModel.fromJson(laravelRow);
    expect(model.displayPeriode, '2026-12');
    expect(model.bulan, 12);
    expect(model.tahun, 2026);
    expect(model.jumlahKeterlambatan, 2);
    expect(model.durasiJamKerja, 0.83);
    expect(model.kelasAktual, 'Tidak Disiplin');
  });

  test('AttendanceSummaryService mengirim bulan & tahun integer pada recalculate dan query filter', () async {
    Uri? capturedGetUri;
    Map<String, dynamic>? capturedPostBody;

    final mockClient = MockClient((request) async {
      if (request.method == 'GET') {
        capturedGetUri = request.url;
        return http.Response(
          jsonEncode({
            'message': 'OK',
            'data': {'data': []},
          }),
          200,
        );
      }
      capturedPostBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(jsonEncode({'message': 'OK', 'data': []}), 200);
    });

    final service = AttendanceSummaryService(
      tokenStorage: _FakeTokenStorage('dummy-token'),
      client: mockClient,
    );

    await service.fetchSummaries(periode: '2026-12');
    expect(capturedGetUri?.queryParameters['bulan'], '12');
    expect(capturedGetUri?.queryParameters['tahun'], '2026');

    await service.recalculateSummaries(periode: '2026-12');
    expect(capturedPostBody?['bulan'], 12);
    expect(capturedPostBody?['tahun'], 2026);
  });

  test(
    'ClassificationService mem-parse rejected list pada HTTP 422 mode batch',
    () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'message': 'Seluruh data rekapitulasi ditolak karena fitur NULL.',
            'rejected': [
              {
                'id_summary': 11,
                'id_employee': 1,
                'missing_features': ['hari_kerja_terverifikasi'],
                'message': 'Fitur belum lengkap.',
              },
            ],
          }),
          422,
        );
      });

      final service = ClassificationService(
        tokenStorage: _FakeTokenStorage('dummy-token'),
        client: mockClient,
      );

      final res = await service.classify(periode: '2026-10');
      expect(res.isSuccess, isFalse);
      expect(res.isUnprocessable, isTrue);
      expect(res.hasRejectedItems, isTrue);
      expect(res.rejected.first.idSummary, 11);
      expect(res.rejected.first.missingFeatures, ['hari_kerja_terverifikasi']);
    },
  );

  testWidgets(
    'DashboardScreen untuk Admin menampilkan Panel Administrator tanpa tombol Presensi Masuk/Pulang',
    (WidgetTester tester) async {
      const adminUser = UserModel(
        idUser: 1,
        idEmployee: null,
        username: 'admin',
        role: 'admin',
        statusUser: 'Aktif',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(user: adminUser, onLogout: () {}),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PANEL ADMINISTRATOR'), findsOneWidget);
      expect(find.text('Monitoring Rekap'), findsOneWidget);
      expect(find.text('Rekap & Hitung Ulang'), findsNothing);
      expect(find.text('Presensi Masuk'), findsNothing);
      expect(find.text('Presensi Pulang'), findsNothing);
    },
  );

  // =========================================================================
  // PENGUJIAN TAHAP 6B — CORE ARCHITECTURE, AUTHENTICATION & RBAC 3 ROLE
  // =========================================================================

  test(
    'UserModel menyediakan helper RBAC eksplisit tanpa fallback else=karyawan',
    () {
      const admin = UserModel(idUser: 1, username: 'admin', role: 'admin');
      const hr = UserModel(idUser: 2, username: 'hr_staff', role: 'hr');
      const emp = UserModel(
        idUser: 3,
        idEmployee: 1,
        username: 'budi',
        role: 'karyawan',
      );
      const unknown = UserModel(
        idUser: 4,
        username: 'tamu',
        role: 'supervisor',
      );
      const empty = UserModel(idUser: 5, username: 'anon', role: '');

      expect(admin.isAdmin, isTrue);
      expect(admin.isHr, isFalse);
      expect(admin.isKaryawan, isFalse);
      expect(admin.appRole, AppRole.admin);

      expect(hr.isHr, isTrue);
      expect(hr.isAdmin, isFalse);
      expect(hr.isKaryawan, isFalse);
      expect(hr.appRole, AppRole.hr);

      expect(emp.isKaryawan, isTrue);
      expect(emp.appRole, AppRole.karyawan);

      expect(unknown.hasKnownRole, isFalse);
      expect(unknown.isKaryawan, isFalse);
      expect(unknown.appRole, AppRole.unknown);

      expect(empty.hasKnownRole, isFalse);
      expect(empty.appRole, AppRole.unknown);
    },
  );

  testWidgets(
    'Routing AuthGate untuk role Admin membuka AdminShell (tanpa tombol Presensi & Recalculate)',
    (WidgetTester tester) async {
      final storage = _InMemoryTokenStorage(token: 'admin-token');
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/user')) {
          return http.Response(
            jsonEncode({
              'id_user': 1,
              'id_employee': null,
              'username': 'admin',
              'role': 'admin',
              'status_user': 'Aktif',
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/profile')) {
          return http.Response(
            jsonEncode({
              'data': {
                'id_user': 1,
                'id_employee': null,
                'username': 'admin',
                'role': 'admin',
                'status_user': 'Aktif',
              },
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'data': []}), 200);
      });

      final apiClient = ApiClient(
        tokenStorage: storage,
        httpClient: mockClient,
      );
      final authController = AuthController(
        tokenStorage: storage,
        apiClient: apiClient,
        authService: AuthService(tokenStorage: storage, apiClient: apiClient),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: AuthGate(
            authController: authController,
            attendanceService: FakeAttendanceService(
              attendance: null,
              location: const WorkLocationModel(
                idLocation: 1,
                namaLokasi: 'Kantor Pusat',
                latitude: -6.554403,
                longitude: 107.418562,
                radiusMeter: 100,
                statusLokasi: 'Aktif',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AdminShell), findsOneWidget);
      expect(find.text('PANEL ADMINISTRATOR'), findsOneWidget);
      expect(find.text('Master'), findsOneWidget);
      expect(find.text('Monitoring'), findsOneWidget);
      expect(find.text('Presensi Masuk'), findsNothing);
      expect(find.text('Rekap & Hitung Ulang'), findsNothing);
    },
  );

  testWidgets(
    'Routing AuthGate untuk role HR membuka HrShell dengan akses Naïve Bayes (tanpa tombol Presensi)',
    (WidgetTester tester) async {
      final storage = _InMemoryTokenStorage(token: 'hr-token');
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/user')) {
          return http.Response(
            jsonEncode({
              'id_user': 2,
              'id_employee': null,
              'username': 'hr_user',
              'role': 'hr',
              'status_user': 'Aktif',
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/profile')) {
          return http.Response(
            jsonEncode({
              'data': {
                'id_user': 2,
                'id_employee': null,
                'username': 'hr_user',
                'role': 'hr',
                'status_user': 'Aktif',
              },
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'data': []}), 200);
      });

      final apiClient = ApiClient(
        tokenStorage: storage,
        httpClient: mockClient,
      );
      final authController = AuthController(
        tokenStorage: storage,
        apiClient: apiClient,
        authService: AuthService(tokenStorage: storage, apiClient: apiClient),
      );

      await tester.pumpWidget(
        MaterialApp(home: AuthGate(authController: authController)),
      );
      await tester.pumpAndSettle();

      expect(find.byType(HrShell), findsOneWidget);
      expect(find.text('PANEL HUMAN RESOURCES (HR)'), findsOneWidget);
      expect(find.text('Verifikasi'), findsOneWidget);
      expect(find.text('Naïve Bayes'), findsOneWidget);
      expect(find.text('Laporan'), findsOneWidget);
      expect(find.text('Rekap & Hitung Ulang'), findsOneWidget);
      expect(find.text('Klasifikasi Naïve Bayes'), findsOneWidget);
      expect(find.text('Evaluasi Model'), findsOneWidget);
      expect(find.text('Presensi Masuk'), findsNothing);
      expect(find.text('Presensi Pulang'), findsNothing);
    },
  );

  testWidgets(
    'Routing AuthGate untuk role Karyawan membuka KaryawanShell dengan Presensi GPS',
    (WidgetTester tester) async {
      final storage = _InMemoryTokenStorage(token: 'emp-token');
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/user')) {
          return http.Response(
            jsonEncode({
              'id_user': 3,
              'id_employee': 1,
              'username': 'karyawan_test',
              'role': 'karyawan',
              'status_user': 'Aktif',
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/profile')) {
          return http.Response(
            jsonEncode({
              'data': {
                'id_user': 3,
                'id_employee': 1,
                'username': 'karyawan_test',
                'role': 'karyawan',
                'status_user': 'Aktif',
              },
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'data': []}), 200);
      });

      final apiClient = ApiClient(
        tokenStorage: storage,
        httpClient: mockClient,
      );
      final authController = AuthController(
        tokenStorage: storage,
        apiClient: apiClient,
        authService: AuthService(tokenStorage: storage, apiClient: apiClient),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: AuthGate(
            authController: authController,
            attendanceService: FakeAttendanceService(
              attendance: null,
              location: const WorkLocationModel(
                idLocation: 1,
                namaLokasi: 'Kantor Pusat',
                latitude: -6.554403,
                longitude: 107.418562,
                radiusMeter: 100,
                statusLokasi: 'Aktif',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(KaryawanShell), findsOneWidget);
      expect(find.text('Presensi Masuk'), findsOneWidget);
      expect(find.text('Presensi Pulang'), findsOneWidget);
      expect(find.text('Pengajuan'), findsOneWidget);
    },
  );

  testWidgets(
    'Routing AuthGate menolak role tidak dikenal dengan AccessDeniedScreen',
    (WidgetTester tester) async {
      final storage = _InMemoryTokenStorage(token: 'unknown-role-token');
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/user')) {
          return http.Response(
            jsonEncode({
              'id_user': 9,
              'id_employee': null,
              'username': 'tamu',
              'role': 'supervisor',
              'status_user': 'Aktif',
            }),
            200,
          );
        }
        return http.Response(jsonEncode({}), 404);
      });

      final apiClient = ApiClient(
        tokenStorage: storage,
        httpClient: mockClient,
      );
      final authController = AuthController(
        tokenStorage: storage,
        apiClient: apiClient,
        authService: AuthService(tokenStorage: storage, apiClient: apiClient),
      );

      await tester.pumpWidget(
        MaterialApp(home: AuthGate(authController: authController)),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AccessDeniedScreen), findsOneWidget);
      expect(find.text('Role Tidak Dikenal'), findsOneWidget);
      expect(find.byType(AdminShell), findsNothing);
      expect(find.byType(HrShell), findsNothing);
      expect(find.byType(KaryawanShell), findsNothing);
    },
  );

  testWidgets(
    'RBAC tombol: Recalculate & Classify hanya tampil untuk HR, bukan Admin',
    (WidgetTester tester) async {
      const adminUser = UserModel(
        idUser: 1,
        username: 'admin',
        role: 'admin',
        statusUser: 'Aktif',
      );
      const hrUser = UserModel(
        idUser: 2,
        username: 'hr',
        role: 'hr',
        statusUser: 'Aktif',
      );

      final fakeSummary = _FakeAttendanceSummaryService(const []);
      final fakeClass = _FakeClassificationService(classifications: const []);

      // Admin pada AttendanceSummaryScreen -> TIDAK ada tombol Hitung Ulang
      await tester.pumpWidget(
        MaterialApp(
          home: AttendanceSummaryScreen(
            user: adminUser,
            summaryService: fakeSummary,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hitung Ulang'), findsNothing);

      // HR pada AttendanceSummaryScreen -> ADA tombol Hitung Ulang
      await tester.pumpWidget(
        MaterialApp(
          home: AttendanceSummaryScreen(
            user: hrUser,
            summaryService: fakeSummary,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hitung Ulang'), findsOneWidget);

      // Admin pada ClassificationScreen -> TIDAK ada tombol Jalankan Klasifikasi, ADA Evaluasi Model
      await tester.pumpWidget(
        MaterialApp(
          home: ClassificationScreen(
            user: adminUser,
            classificationService: fakeClass,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Jalankan Klasifikasi'), findsNothing);
      expect(find.text('Evaluasi Model'), findsOneWidget);

      // HR pada ClassificationScreen -> ADA tombol Jalankan Klasifikasi & Evaluasi Model
      await tester.pumpWidget(
        MaterialApp(
          home: ClassificationScreen(
            user: hrUser,
            classificationService: fakeClass,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Jalankan Klasifikasi'), findsOneWidget);
      expect(find.text('Evaluasi Model'), findsOneWidget);
    },
  );

  test('Logout memanggil POST /api/logout dan menghapus token lokal', () async {
    bool logoutEndpointCalled = false;
    String? sentAuthHeader;

    final storage = _InMemoryTokenStorage(token: 'valid-sanctum-token');
    final mockClient = MockClient((request) async {
      if (request.method == 'POST' && request.url.path.endsWith('/logout')) {
        logoutEndpointCalled = true;
        sentAuthHeader = request.headers['Authorization'];
        return http.Response(jsonEncode({'message': 'Logout berhasil.'}), 200);
      }
      return http.Response(jsonEncode({}), 404);
    });

    final apiClient = ApiClient(tokenStorage: storage, httpClient: mockClient);
    final authController = AuthController(
      tokenStorage: storage,
      apiClient: apiClient,
      authService: AuthService(tokenStorage: storage, apiClient: apiClient),
    );

    final result = await authController.logout();
    expect(logoutEndpointCalled, isTrue);
    expect(sentAuthHeader, 'Bearer valid-sanctum-token');
    expect(result.serverRevoked, isTrue);
    expect(await storage.getToken(), isNull);
    expect(authController.status, AuthStatus.unauthenticated);
  });

  test('ApiClient menangani HTTP 401 (force logout), 403, 422, dan 429 dengan benar', () async {
    // 1. HTTP 401 -> memicu onUnauthorized & hapus token lokal
    final storage401 = _InMemoryTokenStorage(token: 'expired-token');
    final client401 = MockClient(
      (_) async =>
          http.Response(jsonEncode({'message': 'Unauthenticated.'}), 401),
    );
    final api401 = ApiClient(tokenStorage: storage401, httpClient: client401);
    final auth401 = AuthController(
      tokenStorage: storage401,
      apiClient: api401,
      authService: AuthService(tokenStorage: storage401, apiClient: api401),
    );
    auth401.setAuthenticatedUser(
      const UserModel(idUser: 1, username: 'admin', role: 'admin'),
    );

    final res401 = await api401.get(ApiConfig.attendanceSummariesUrl);
    expect(res401.isUnauthorized, isTrue);
    expect(auth401.status, AuthStatus.unauthenticated);
    expect(await storage401.getToken(), isNull);

    // 2. HTTP 403 -> isForbidden == true & pesan backend dipertahankan
    final storage403 = _InMemoryTokenStorage(token: 'admin-token');
    final client403 = MockClient(
      (_) async => http.Response(
        jsonEncode({'message': 'Akses ditolak. Khusus role HR.'}),
        403,
      ),
    );
    final api403 = ApiClient(tokenStorage: storage403, httpClient: client403);
    final res403 = await api403.post(
      ApiConfig.classifyUrl,
      body: {'periode': '2026-10'},
    );
    expect(res403.isForbidden, isTrue);
    expect(res403.message, contains('Khusus role HR'));

    // 3. HTTP 422 -> isValidationError == true, fieldErrors & missingFeatures ter-parse
    final client422 = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'message': 'The given data was invalid.',
          'errors': {
            'bulan': ['Bulan wajib diisi.'],
          },
          'missing_features': ['Jumlah Izin'],
        }),
        422,
      ),
    );
    final api422 = ApiClient(tokenStorage: storage403, httpClient: client422);
    final res422 = await api422.post(
      ApiConfig.recalculateAttendanceSummariesUrl,
      body: {},
    );
    expect(res422.isValidationError, isTrue);
    expect(res422.message, 'Bulan wajib diisi.');
    expect(res422.missingFeatures, ['Jumlah Izin']);

    // 4. HTTP 429 -> isRateLimited == true & pesan ramah dengan Retry-After
    final client429 = MockClient(
      (_) async => http.Response(
        jsonEncode({'message': 'Too Many Attempts.'}),
        429,
        headers: {'retry-after': '45'},
      ),
    );
    final authService429 = AuthService(
      tokenStorage: storage403,
      apiClient: ApiClient(tokenStorage: storage403, httpClient: client429),
    );
    final res429 = await authService429.login(
      username: 'admin',
      password: 'wrong',
    );
    expect(res429.isSuccess, isFalse);
    expect(res429.statusCode, 429);
    expect(res429.errorType, ApiErrorType.rateLimited);
    expect(res429.message, contains('45 detik'));
  });

  test('Custom Base URL 192.168.x.x milik pengguna TIDAK tertimpa oleh defaultBaseUrl', () async {
    const customIpUrl = 'http://192.168.1.99:8000/api';
    final storage = _InMemoryTokenStorage(customBaseUrl: customIpUrl);

    final authController = AuthController(tokenStorage: storage);
    await authController.loadSavedBaseUrl();

    expect(ApiConfig.baseUrl, customIpUrl);
    expect(await storage.getCustomBaseUrl(), customIpUrl);

    // Kembalikan ke default agar tidak memengaruhi test lain
    ApiConfig.baseUrl = ApiConfig.defaultBaseUrl;
  });

  testWidgets(
    'Offline saat startup TIDAK menghapus token lokal dan menampilkan OfflineSessionScreen',
    (WidgetTester tester) async {
      final storage = _InMemoryTokenStorage(token: 'persistent-sanctum-token');
      final offlineClient = MockClient((_) async {
        throw const SocketException('Network unreachable');
      });

      final apiClient = ApiClient(
        tokenStorage: storage,
        httpClient: offlineClient,
      );
      final authController = AuthController(
        tokenStorage: storage,
        apiClient: apiClient,
        authService: AuthService(tokenStorage: storage, apiClient: apiClient),
      );

      await tester.pumpWidget(
        MaterialApp(home: AuthGate(authController: authController)),
      );
      await tester.pumpAndSettle();

      expect(authController.status, AuthStatus.offlineWithToken);
      expect(await storage.getToken(), 'persistent-sanctum-token');
      expect(find.byType(OfflineSessionScreen), findsOneWidget);
      expect(find.text('Server Tidak Dapat Dijangkau'), findsOneWidget);
    },
  );

  // =========================================================================
  // PENGUJIAN TAHAP 6C.1 — GPS, KEAMANAN PRESENSI & MULTI-LOKASI KANTOR
  // =========================================================================

  test('LocationService menolak Fake GPS (isMocked), akurasi rendah, dan fallback stale', () {
    const locationService = LocationService(
      maxAcceptableAccuracyMeters: 100.0,
      maxLastKnownAge: Duration(minutes: 2),
    );
    final now = DateTime.utc(2026, 12, 22, 5, 0, 0);

    Position makePos({
      bool isMocked = false,
      double accuracy = 12.0,
      DateTime? timestamp,
    }) {
      return Position(
        longitude: 107.418562,
        latitude: -6.554403,
        timestamp: timestamp ?? now,
        accuracy: accuracy,
        altitude: 0.0,
        altitudeAccuracy: 0.0,
        heading: 0.0,
        headingAccuracy: 0.0,
        speed: 0.0,
        speedAccuracy: 0.0,
        isMocked: isMocked,
      );
    }

    // 1. Mock location -> DITOLAK
    final mockRes = locationService.validatePosition(
      makePos(isMocked: true),
      isFromFallback: false,
      now: now,
    );
    expect(mockRes.isSuccess, isFalse);
    expect(mockRes.isMockDetected, isTrue);
    expect(mockRes.failureType, GpsFailureType.mockLocationDetected);

    // 2. Akurasi rendah (> 100m) -> DITOLAK
    final lowAccRes = locationService.validatePosition(
      makePos(accuracy: 185.5),
      isFromFallback: false,
      now: now,
    );
    expect(lowAccRes.isSuccess, isFalse);
    expect(lowAccRes.failureType, GpsFailureType.lowAccuracy);
    expect(lowAccRes.errorMessage, contains('185.5'));

    // 3. Fallback terlalu tua (5 menit > batas 2 menit) -> DITOLAK
    final staleRes = locationService.validatePosition(
      makePos(timestamp: now.subtract(const Duration(minutes: 5))),
      isFromFallback: true,
      now: now,
    );
    expect(staleRes.isSuccess, isFalse);
    expect(staleRes.failureType, GpsFailureType.staleLocation);

    // 4. Fallback segar (30 detik) & akurat & bukan mock -> DITERIMA
    final freshFallbackRes = locationService.validatePosition(
      makePos(
        accuracy: 18.0,
        timestamp: now.subtract(const Duration(seconds: 30)),
      ),
      isFromFallback: true,
      now: now,
    );
    expect(freshFallbackRes.isSuccess, isTrue);
    expect(freshFallbackRes.isFromFallback, isTrue);
    expect(freshFallbackRes.ageSeconds, 30);

    // 5. GPS live akurat & bukan mock -> DITERIMA
    final validLiveRes = locationService.validatePosition(
      makePos(accuracy: 11.2),
      isFromFallback: false,
      now: now,
    );
    expect(validLiveRes.isSuccess, isTrue);
    expect(validLiveRes.isFromFallback, isFalse);
    expect(validLiveRes.accuracyMeters, 11.2);
  });

  test('AttendanceService.fetchActiveWorkLocations memfilter hanya lokasi berstatus Aktif', () async {
    final storage = _InMemoryTokenStorage(token: 'emp-token');
    final mockClient = MockClient((_) async {
      return http.Response(
        jsonEncode({
          'data': [
            {
              'id_location': 1,
              'nama_lokasi': 'Kantor Pusat',
              'latitude': -6.554403,
              'longitude': 107.418562,
              'radius_meter': 100,
              'status_lokasi': 'Aktif',
            },
            {
              'id_location': 2,
              'nama_lokasi': 'Gudang Lama',
              'latitude': -6.560000,
              'longitude': 107.420000,
              'radius_meter': 150,
              'status_lokasi': 'Tidak Aktif',
            },
            {
              'id_location': 3,
              'nama_lokasi': 'Cabang Purwakarta',
              'latitude': -6.555000,
              'longitude': 107.419000,
              'radius_meter': 120,
              'status_lokasi': 'Aktif',
            },
          ],
        }),
        200,
      );
    });

    final service = AttendanceService(
      apiClient: ApiClient(tokenStorage: storage, httpClient: mockClient),
    );
    final activeList = await service.fetchActiveWorkLocations();
    expect(activeList.length, 2);
    expect(activeList.map((e) => e.idLocation).toList(), [1, 3]);
    expect(service.activeWorkLocations.length, 2);
  });

  testWidgets(
    'DashboardScreen memanggil openAppSettings saat permissionDeniedForever dan menampilkan dialog Fake GPS',
    (WidgetTester tester) async {
      const empUser = UserModel(
        idUser: 3,
        idEmployee: 1,
        username: 'karyawan_gps',
        role: 'karyawan',
        statusUser: 'Aktif',
      );
      const office = WorkLocationModel(
        idLocation: 1,
        namaLokasi: 'Kantor Pusat',
        latitude: -6.554403,
        longitude: 107.418562,
        radiusMeter: 100,
        statusLokasi: 'Aktif',
      );

      final fakeLocDeniedForever = _FakeLocationService(
        GpsResult.failure(
          'Izin akses lokasi ditolak secara permanen.',
          failureType: GpsFailureType.permissionDeniedForever,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(
            key: const Key('gps_denied_forever'),
            user: empUser,
            onLogout: () {},
            attendanceService: FakeAttendanceService(
              attendance: null,
              location: office,
            ),
            locationService: fakeLocDeniedForever,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Presensi Masuk'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Presensi Masuk'));
      await tester.pumpAndSettle();

      expect(find.text('Izin Lokasi Ditolak Permanen'), findsOneWidget);
      expect(find.text('Buka Pengaturan Aplikasi'), findsOneWidget);

      await tester.tap(find.text('Buka Pengaturan Aplikasi'));
      await tester.pumpAndSettle();

      expect(fakeLocDeniedForever.openAppSettingsCalled, isTrue);
      expect(fakeLocDeniedForever.openLocationSettingsCalled, isFalse);

      // Uji dialog Fake GPS
      final fakeLocMock = _FakeLocationService(
        GpsResult.failure(
          'Terdeteksi Fake GPS.',
          failureType: GpsFailureType.mockLocationDetected,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(
            key: const Key('gps_mock'),
            user: empUser,
            onLogout: () {},
            attendanceService: FakeAttendanceService(
              attendance: null,
              location: office,
            ),
            locationService: fakeLocMock,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Presensi Masuk'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Presensi Masuk'));
      await tester.pumpAndSettle();

      expect(find.text('Fake GPS Terdeteksi'), findsOneWidget);
      expect(find.text('Buka Pengaturan GPS'), findsNothing);
      expect(find.text('Buka Pengaturan Aplikasi'), findsNothing);
    },
  );

  testWidgets(
    'DashboardScreen mendukung pemilihan multi-lokasi kantor dan mengirim id_location terpilih',
    (WidgetTester tester) async {
      const empUser = UserModel(
        idUser: 3,
        idEmployee: 1,
        username: 'karyawan_multi',
        role: 'karyawan',
        statusUser: 'Aktif',
      );

      int? validatedLocationId;
      int? checkedInLocationId;

      final storage = _InMemoryTokenStorage(token: 'emp-token');
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/work-locations')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id_location': 1,
                  'nama_lokasi': 'Kantor Pusat',
                  'latitude': -6.554403,
                  'longitude': 107.418562,
                  'radius_meter': 100,
                  'status_lokasi': 'Aktif',
                },
                {
                  'id_location': 2,
                  'nama_lokasi': 'Cabang Bandung',
                  'latitude': -6.917464,
                  'longitude': 107.619123,
                  'radius_meter': 150,
                  'status_lokasi': 'Aktif',
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/attendances/today')) {
          return http.Response(
            jsonEncode({'has_attendance': false, 'data': null}),
            200,
          );
        }
        if (request.url.path.endsWith('/locations/validate')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          validatedLocationId = body['id_location'] as int;
          return http.Response(
            jsonEncode({
              'dalam_radius': true,
              'jarak_meter': 12.0,
              'radius_meter': 150,
              'nama_lokasi': 'Cabang Bandung',
              'message': 'Dalam radius.',
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/attendances/check-in')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          checkedInLocationId = body['id_location'] as int;
          return http.Response(
            jsonEncode({
              'message': 'Presensi masuk berhasil dicatat.',
              'jarak_meter': 12.0,
              'radius_meter': 150,
              'data': {
                'id_attendance': 50,
                'id_employee': 1,
                'id_location': 2,
                'tanggal_presensi': '2026-12-22',
                'waktu_masuk': '2026-12-22T01:05:00.000000Z',
                'jarak_masuk_meter': 12.0,
                'status_kehadiran': 'Hadir',
              },
            }),
            201,
          );
        }
        return http.Response(jsonEncode({}), 404);
      });

      final attendanceService = AttendanceService(
        apiClient: ApiClient(tokenStorage: storage, httpClient: mockClient),
      );

      final validPos = Position(
        longitude: 107.619123,
        latitude: -6.917464,
        timestamp: DateTime.now(),
        accuracy: 10.0,
        altitude: 0.0,
        altitudeAccuracy: 0.0,
        heading: 0.0,
        headingAccuracy: 0.0,
        speed: 0.0,
        speedAccuracy: 0.0,
        isMocked: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(
            user: empUser,
            onLogout: () {},
            attendanceService: attendanceService,
            locationService: _FakeLocationService(GpsResult.success(validPos)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Dropdown multi-lokasi harus tampil
      expect(
        find.text('Pilih Lokasi Kantor Aktif (2 tersedia)'),
        findsOneWidget,
      );

      // Pilih Cabang Bandung (id_location = 2)
      await tester.ensureVisible(find.text('Kantor Pusat (Radius 100m)'));
      await tester.tap(find.text('Kantor Pusat (Radius 100m)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cabang Bandung (Radius 150m)').last);
      await tester.pumpAndSettle();

      // Lakukan Presensi Masuk -> pastikan id_location = 2 dikirim ke validate & check-in
      await tester.ensureVisible(find.text('Presensi Masuk'));
      await tester.tap(find.text('Presensi Masuk'));
      await tester.pumpAndSettle();

      expect(validatedLocationId, 2);
      expect(checkedInLocationId, 2);
      expect(find.text('Presensi Berhasil!'), findsOneWidget);
    },
  );

  testWidgets(
    'ModelEvaluationScreen merender status prototipe panjang tanpa overflow atau teks vertikal pada layar kecil & normal',
    (WidgetTester tester) async {
      const longStatus = 'PROTOTIPE - EVALUASI HOLDOUT BELUM TERSEDIA';
      final fakeService = _FakeClassificationService(
        evaluation: EvaluationResponseModel.fromJson({
          'status': longStatus,
          'message': 'Model Gaussian Naive Bayes prototype-1.0 siap digunakan untuk dukungan evaluasi.',
          'evaluation': null,
          'model_info': {
            'model_name': 'Gaussian Naive Bayes',
            'model_version': 'prototype-1.0',
            'warning': 'Label kerja berasal dari label sementara dengan distribusi kelas timpang.',
            'feature_order': [
              'Jumlah Kehadiran',
              'Jumlah Izin',
              'Jumlah Sakit',
              'Hari Kerja Terverifikasi',
              'Persentase Kehadiran',
            ],
            'training_class_count': {
              'Disiplin': 31,
              'Cukup Disiplin': 8,
              'Tidak Disiplin': 3,
            },
          },
          'audit_data': {
            'total_summaries': 42,
            'labeled_summaries': 18,
            'unlabeled_summaries': 24,
          },
        }),
      );

      for (final size in const [
        Size(320, 640),
        Size(360, 740),
        Size(412, 915),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            home: ModelEvaluationScreen(
              user: const UserModel(
                idUser: 1,
                username: 'admin',
                role: 'admin',
                statusUser: 'Aktif',
              ),
              classificationService: fakeService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Pastikan tidak ada RenderFlex overflow / exception
        expect(tester.takeException(), isNull);

        // Pastikan judul tampil horizontal (bukan vertikal 1 huruf per baris)
        final titleFinder = find.text('Status Model Evaluasi');
        expect(titleFinder, findsOneWidget);
        final titleRect = tester.getRect(titleFinder);
        expect(titleRect.width, greaterThan(120));
        expect(titleRect.height, lessThan(48));

        // Pastikan badge status prototipe panjang tetap tampil utuh di dalam layar
        final badgeFinder = find.text(longStatus);
        expect(badgeFinder, findsOneWidget);
        final badgeRect = tester.getRect(badgeFinder);
        expect(badgeRect.right, lessThanOrEqualTo(size.width));
      }
    },
  );
}

class FakeAttendanceService extends AttendanceService {
  final AttendanceModel? attendance;
  final WorkLocationModel location;

  FakeAttendanceService({required this.attendance, required this.location});

  @override
  Future<WorkLocationModel?> fetchActiveWorkLocation() async => location;

  @override
  Future<AttendanceModel?> fetchTodayAttendance() async => attendance;
}

class _FakeTokenStorage extends TokenStorageService {
  final String? _token;
  _FakeTokenStorage(this._token);

  @override
  Future<String?> getToken() async => _token;
}

class _InMemoryTokenStorage extends TokenStorageService {
  String? token;
  String? customBaseUrl;

  _InMemoryTokenStorage({this.token, this.customBaseUrl});

  @override
  Future<void> saveToken(String token) async => this.token = token;

  @override
  Future<String?> getToken() async => token;

  @override
  Future<void> deleteToken() async => token = null;

  @override
  Future<bool> hasToken() async => token != null && token!.isNotEmpty;

  @override
  Future<void> saveCustomBaseUrl(String url) async => customBaseUrl = url;

  @override
  Future<String?> getCustomBaseUrl() async => customBaseUrl;
}

class _FakeLocationService extends LocationService {
  final GpsResult result;
  bool openAppSettingsCalled = false;
  bool openLocationSettingsCalled = false;

  _FakeLocationService(this.result);

  @override
  Future<GpsResult> getCurrentLocation() async => result;

  @override
  Future<bool> openAppSettings() async {
    openAppSettingsCalled = true;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    openLocationSettingsCalled = true;
    return true;
  }
}

class _FakeAttendanceSummaryService extends AttendanceSummaryService {
  final List<AttendanceSummaryModel> _items;
  _FakeAttendanceSummaryService(this._items);

  @override
  Future<AttendanceSummaryResult<List<AttendanceSummaryModel>>> fetchSummaries({
    String? periode,
    int? bulan,
    int? tahun,
    int? idEmployee,
    int? idDepartment,
    int? page,
  }) async {
    return AttendanceSummaryResult.success(_items);
  }
}

class _FakeClassificationService extends ClassificationService {
  final List<ClassificationResultModel> classifications;
  final EvaluationResponseModel? evaluation;

  _FakeClassificationService({
    this.classifications = const [],
    this.evaluation,
  });

  @override
  Future<ClassificationApiResult<List<ClassificationResultModel>>>
  fetchClassifications({
    String? periode,
    int? bulan,
    int? tahun,
    int? idEmployee,
    int? idDepartment,
    String? kelasPrediksi,
    int? page,
  }) async {
    return ClassificationApiResult.success(classifications);
  }

  @override
  Future<ClassificationApiResult<ClassificationResultModel>>
  fetchClassificationDetail(int idClassification) async {
    final found = classifications.firstWhere(
      (c) => c.idClassification == idClassification,
      orElse: () => classifications.first,
    );
    return ClassificationApiResult.success(found);
  }

  @override
  Future<ClassificationApiResult<EvaluationResponseModel>>
  fetchEvaluation() async {
    if (evaluation == null) {
      return ClassificationApiResult.failure('Not found', statusCode: 404);
    }
    return ClassificationApiResult.success(evaluation!);
  }
}
