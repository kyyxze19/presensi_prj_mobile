import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/models/attendance_model.dart';
import 'package:presensi_prj_mobile/models/holiday_model.dart';
import 'package:presensi_prj_mobile/models/overtime_model.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/models/work_schedule_model.dart';
import 'package:presensi_prj_mobile/screens/karyawan/attendance_history_screen.dart';
import 'package:presensi_prj_mobile/screens/karyawan/my_schedule_holidays_screen.dart';
import 'package:presensi_prj_mobile/screens/karyawan/overtime_history_screen.dart';
import 'package:presensi_prj_mobile/screens/shells/karyawan_shell.dart';
import 'package:presensi_prj_mobile/services/attendance_service.dart';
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
  group('Tahap 6C.2 — Parsing Model', () {
    test(
      'AttendanceModel parsing keterangan, overtime_record, dan format tanggal',
      () {
        final model = AttendanceModel.fromJson({
          'id_attendance': 44,
          'id_employee': 12,
          'id_location': 1,
          'tanggal_presensi': '2026-05-12',
          'waktu_masuk': '2026-05-12T08:02:10+07:00',
          'waktu_pulang': '2026-05-12T17:15:00+07:00',
          'durasi_jam_kerja': 9.2,
          'status_kehadiran': 'Hadir',
          'keterangan': 'Hadir tepat waktu',
          'overtime_record': {'status_overtime': 'Disetujui'},
          'location': {
            'id_location': 1,
            'nama_lokasi': 'Kantor Pusat PRJ',
            'latitude': -6.2,
            'longitude': 106.8,
            'radius_meter': 100,
            'status_lokasi': 'Aktif',
          },
        });

        expect(model.idAttendance, 44);
        expect(model.keterangan, 'Hadir tepat waktu');
        expect(model.overtimeStatus, 'Disetujui');
        expect(model.location?.namaLokasi, 'Kantor Pusat PRJ');
        expect(model.formattedTanggal, contains('Mei 2026'));
        expect(model.formattedDurasiKerja, '9 jam 12 menit');
      },
    );

    test('MyScheduleModel parsing jadwal kerja, libur mingguan dinamis, dan day-offs', () {
      final mySchedule = MyScheduleModel.fromJson({
        'message': 'Jadwal berhasil dimuat.',
        'data': {
          'schedule': {
            'id_schedule': 3,
            'nama_jadwal': 'Shift Pagi Operasional',
            'tipe_jadwal': 'shift',
            'jam_masuk': '07:30:00',
            'jam_pulang': '16:30:00',
            'toleransi_menit': 15,
            'hari_kerja': '["Senin","Selasa","Rabu","Kamis","Jumat","Sabtu"]',
            'status_jadwal': 'Aktif',
          },
          'assignment': {
            'berlaku_mulai': '2026-01-01',
            'berlaku_sampai': '2026-12-31',
          },
          'today': {
            'tanggal': '2026-05-12',
            'is_working_day': true,
            'reason': 'Hari kerja sesuai jadwal shift pagi.',
          },
          'day_offs': [
            {
              'id_day_off': 9,
              'tanggal': '2026-05-20',
              'alasan': 'Tukar libur shift operasional',
            },
          ],
        },
      });

      expect(mySchedule.hasSchedule, isTrue);
      expect(mySchedule.schedule!.namaJadwal, 'Shift Pagi Operasional');
      expect(mySchedule.schedule!.tipeJadwalLabel, 'Shift');
      expect(mySchedule.schedule!.formattedJamKerja, '07:30 - 16:30 WIB');
      expect(mySchedule.schedule!.weeklyOffDays, ['Minggu']);
      expect(mySchedule.todayStatus?.isWorkingDay, isTrue);
      expect(mySchedule.dayOffs.length, 1);
      expect(mySchedule.dayOffs.first.alasan, 'Tukar libur shift operasional');
    });

    test('HolidayModel parsing lengkap dari JSON Laravel', () {
      final holiday = HolidayModel.fromJson({
        'id_holiday': 7,
        'tanggal': '2026-08-17',
        'nama_libur': 'Hari Kemerdekaan RI',
        'jenis_libur': 'Nasional',
        'berlaku_untuk': 'semua',
        'status_libur': 'Aktif',
        'keterangan': 'Libur nasional resmi perusahaan',
      });

      expect(holiday.idHoliday, 7);
      expect(holiday.namaLibur, 'Hari Kemerdekaan RI');
      expect(holiday.berlakuUntukLabel, 'Semua Karyawan');
      expect(holiday.formattedShortTanggal, '17 Agustus 2026');
      expect(holiday.keterangan, 'Libur nasional resmi perusahaan');
    });

    test(
      'OvertimeModel & OvertimeSummaryModel parsing catatan_admin / catatan_hr',
      () {
        final summary = OvertimeSummaryModel.fromJson({
          'total_records': 2,
          'total_potensi_menit': 150,
          'total_disetujui_menit': 120,
        });
        expect(summary.totalRecords, 2);
        expect(summary.formattedTotalPotensi, '2 jam 30 menit');
        expect(summary.formattedTotalDisetujui, '2 jam');

        final overtime = OvertimeModel.fromJson({
          'id_overtime': 10,
          'id_attendance': 44,
          'waktu_mulai_potensi': '17:00:00',
          'waktu_selesai_potensi': '19:15:00',
          'durasi_potensi_menit': 135,
          'durasi_disetujui_menit': 120,
          'status_overtime': 'Disetujui',
          'catatan_admin': 'Disetujui sesuai laporan produksi',
          'approver': {'id_user': 2, 'username': 'hr_sari', 'role': 'hr'},
          'attendance': {
            'id_attendance': 44,
            'tanggal_presensi': '2026-05-12',
            'location': {'nama_lokasi': 'Kantor Pusat PRJ'},
          },
        });

        expect(overtime.idOvertime, 10);
        expect(overtime.formattedDurasiPotensi, '2 jam 15 menit');
        expect(overtime.formattedDurasiDisetujui, '2 jam');
        expect(overtime.catatanHr, 'Disetujui sesuai laporan produksi');
        expect(overtime.approverName, 'hr_sari');
        expect(overtime.locationName, 'Kantor Pusat PRJ');
        expect(overtime.isApproved, isTrue);
      },
    );
  });

  group('Tahap 6C.2 — Service API & Pagination', () {
    test('AttendanceService.fetchAttendanceHistory mengirim filter bulan/tahun, status, dan pagination', () async {
      Uri? capturedUri;
      final mockClient = MockClient((request) async {
        capturedUri = request.url;
        return http.Response(
          jsonEncode({
            'message': 'Daftar presensi berhasil diambil.',
            'data': {
              'current_page': 2,
              'last_page': 3,
              'per_page': 15,
              'total': 35,
              'data': [
                {
                  'id_attendance': 101,
                  'id_employee': 12,
                  'id_location': 1,
                  'tanggal_presensi': '2026-02-14',
                  'waktu_masuk': '2026-02-14T08:05:00+07:00',
                  'waktu_pulang': '2026-02-14T17:00:00+07:00',
                  'durasi_jam_kerja': 8.92,
                  'status_kehadiran': 'Hadir',
                },
              ],
            },
          }),
          200,
        );
      });

      final apiClient = ApiClient(
        tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-valid'),
        httpClient: mockClient,
      );
      final service = AttendanceService(apiClient: apiClient);

      final result = await service.fetchAttendanceHistory(
        bulan: 2,
        tahun: 2026,
        statusKehadiran: 'Hadir',
        page: 2,
      );

      expect(result.isSuccess, isTrue);
      expect(capturedUri?.queryParameters['tanggal_mulai'], '2026-02-01');
      expect(capturedUri?.queryParameters['tanggal_selesai'], '2026-02-28');
      expect(capturedUri?.queryParameters['status_kehadiran'], 'Hadir');
      expect(capturedUri?.queryParameters['page'], '2');
      expect(result.meta?.currentPage, 2);
      expect(result.meta?.lastPage, 3);
      expect(result.meta?.total, 35);
      expect(result.items.length, 1);
      expect(result.items.first.idAttendance, 101);
    });

    test('ScheduleHolidayService.fetchHolidays mengirim query bulan & tahun dan menangani offline', () async {
      Uri? capturedUri;
      final mockClient = MockClient((request) async {
        capturedUri = request.url;
        return http.Response(
          jsonEncode({
            'message': 'Daftar hari libur.',
            'data': {
              'current_page': 1,
              'last_page': 1,
              'per_page': 31,
              'total': 1,
              'data': [
                {
                  'id_holiday': 1,
                  'tanggal': '2026-05-01',
                  'nama_libur': 'Hari Buruh Internasional',
                  'jenis_libur': 'Nasional',
                  'berlaku_untuk': 'semua',
                  'status_libur': 'Aktif',
                },
              ],
            },
          }),
          200,
        );
      });

      final service = ScheduleHolidayService(
        apiClient: ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
          httpClient: mockClient,
        ),
      );

      final res = await service.fetchHolidays(bulan: 5, tahun: 2026);
      expect(res.isSuccess, isTrue);
      expect(capturedUri?.queryParameters['bulan'], '5');
      expect(capturedUri?.queryParameters['tahun'], '2026');
      expect(res.items.length, 1);
      expect(res.items.first.namaLibur, 'Hari Buruh Internasional');

      // Uji kondisi offline
      final offlineService = ScheduleHolidayService(
        apiClient: ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
          httpClient: MockClient(
            (_) async => throw const SocketException('Offline'),
          ),
        ),
      );
      final errRes = await offlineService.fetchMySchedule();
      expect(errRes.isSuccess, isFalse);
      expect(errRes.errorType, ApiErrorType.networkOffline);
    });

    test('OvertimeService.fetchOvertimes mem-parsing summary, daftar lembur, dan filter status', () async {
      Uri? capturedUri;
      final mockClient = MockClient((request) async {
        capturedUri = request.url;
        return http.Response(
          jsonEncode({
            'message': 'Daftar lembur pribadi.',
            'summary': {
              'total_records': 1,
              'total_potensi_menit': 90,
              'total_disetujui_menit': 60,
            },
            'data': [
              {
                'id_overtime': 22,
                'id_attendance': 88,
                'waktu_mulai_potensi': '17:00:00',
                'waktu_selesai_potensi': '18:30:00',
                'durasi_potensi_menit': 90,
                'durasi_disetujui_menit': 60,
                'status_overtime': 'Disetujui',
                'catatan_hr': 'Lembur akhir bulan terverifikasi',
                'attendance': {'tanggal_presensi': '2026-05-10'},
              },
            ],
          }),
          200,
        );
      });

      final service = OvertimeService(
        apiClient: ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
          httpClient: mockClient,
        ),
      );

      final res = await service.fetchOvertimes(status: 'Disetujui');
      expect(res.isSuccess, isTrue);
      expect(capturedUri?.queryParameters['status'], 'Disetujui');
      expect(res.summary?.totalDisetujuiMenit, 60);
      expect(res.items.length, 1);
      expect(res.items.first.catatanHr, 'Lembur akhir bulan terverifikasi');
    });
  });

  group('Tahap 6C.2 — Widget Tests (Loading, Data, Pagination, Error, Empty, RBAC)', () {
    testWidgets(
      'AttendanceHistoryScreen menampilkan loading, data pribadi, pagination, dan detail',
      (tester) async {
        final completer = Completer<http.Response>();
        var callCount = 0;

        final mockClient = MockClient((request) async {
          callCount++;
          if (request.url.path.endsWith('/attendances/101')) {
            return http.Response(
              jsonEncode({
                'message': 'Detail presensi.',
                'data': {
                  'id_attendance': 101,
                  'id_employee': 12,
                  'id_location': 1,
                  'tanggal_presensi': '2026-05-12',
                  'waktu_masuk': '2026-05-12T08:00:00+07:00',
                  'waktu_pulang': '2026-05-12T17:00:00+07:00',
                  'jarak_masuk_meter': 14.5,
                  'durasi_jam_kerja': 9.0,
                  'status_kehadiran': 'Hadir',
                  'keterangan': 'Presensi valid di lokasi',
                  'location': {
                    'id_location': 1,
                    'nama_lokasi': 'Kantor Pusat PRJ',
                    'latitude': -6.2,
                    'longitude': 106.8,
                    'radius_meter': 100,
                    'status_lokasi': 'Aktif',
                  },
                },
              }),
              200,
            );
          }

          if (callCount == 1) {
            return completer.future;
          }

          final page = request.url.queryParameters['page'] ?? '1';
          return http.Response(
            jsonEncode({
              'message': 'OK',
              'data': {
                'current_page': int.parse(page),
                'last_page': 2,
                'per_page': 15,
                'total': 16,
                'data': [
                  {
                    'id_attendance': page == '1' ? 101 : 102,
                    'id_employee': 12,
                    'id_location': 1,
                    'tanggal_presensi': page == '1'
                        ? '2026-05-12'
                        : '2026-05-11',
                    'waktu_masuk': '2026-05-12T08:00:00+07:00',
                    'waktu_pulang': '2026-05-12T17:00:00+07:00',
                    'durasi_jam_kerja': 9.0,
                    'status_kehadiran': 'Hadir',
                    'location': {
                      'id_location': 1,
                      'nama_lokasi': 'Kantor Pusat PRJ',
                      'latitude': -6.2,
                      'longitude': 106.8,
                      'radius_meter': 100,
                      'status_lokasi': 'Aktif',
                    },
                  },
                ],
              },
            }),
            200,
          );
        });

        final service = AttendanceService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
            httpClient: mockClient,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: AttendanceHistoryScreen(
              user: _karyawanUser,
              attendanceService: service,
              initialMonth: 5,
              initialYear: 2026,
            ),
          ),
        );

        // Verifikasi state loading
        expect(find.text('Memuat riwayat presensi harian...'), findsOneWidget);

        // Selesaikan respons halaman 1
        completer.complete(
          http.Response(
            jsonEncode({
              'message': 'OK',
              'data': {
                'current_page': 1,
                'last_page': 2,
                'per_page': 15,
                'total': 16,
                'data': [
                  {
                    'id_attendance': 101,
                    'id_employee': 12,
                    'id_location': 1,
                    'tanggal_presensi': '2026-05-12',
                    'waktu_masuk': '2026-05-12T08:00:00+07:00',
                    'waktu_pulang': '2026-05-12T17:00:00+07:00',
                    'durasi_jam_kerja': 9.0,
                    'status_kehadiran': 'Hadir',
                    'location': {
                      'id_location': 1,
                      'nama_lokasi': 'Kantor Pusat PRJ',
                      'latitude': -6.2,
                      'longitude': 106.8,
                      'radius_meter': 100,
                      'status_lokasi': 'Aktif',
                    },
                  },
                ],
              },
            }),
            200,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Kantor Pusat PRJ'), findsOneWidget);
        expect(find.text('Hal. 1 / 2'), findsOneWidget);

        // Buka detail bottom sheet
        await tester.tap(find.text('Kantor Pusat PRJ'));
        await tester.pumpAndSettle();
        expect(find.text('Detail Presensi Harian'), findsOneWidget);
        expect(find.text('Presensi valid di lokasi'), findsOneWidget);

        await tester.tap(find.text('Tutup'));
        await tester.pumpAndSettle();

        // Pindah ke halaman 2
        await tester.ensureVisible(find.text('Berikutnya'));
        await tester.tap(find.text('Berikutnya'));
        await tester.pumpAndSettle();
        expect(find.text('Hal. 2 / 2'), findsOneWidget);
      },
    );

    testWidgets(
      'AttendanceHistoryScreen menangani state error + Coba Lagi & empty state',
      (tester) async {
        var failFirst = true;
        final mockClient = MockClient((_) async {
          if (failFirst) {
            failFirst = false;
            return http.Response(
              jsonEncode({'message': 'Server sedang sibuk'}),
              500,
            );
          }
          return http.Response(
            jsonEncode({
              'message': 'Kosong',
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

        final service = AttendanceService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
            httpClient: mockClient,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: AttendanceHistoryScreen(
              user: _karyawanUser,
              attendanceService: service,
              initialMonth: 5,
              initialYear: 2026,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Gagal Memuat Riwayat Presensi'), findsOneWidget);
        expect(find.text('Coba Lagi'), findsOneWidget);

        await tester.tap(find.text('Coba Lagi'));
        await tester.pumpAndSettle();

        expect(find.text('Belum Ada Riwayat Presensi'), findsOneWidget);
      },
    );

    testWidgets(
      'MyScheduleHolidaysScreen menampilkan jadwal dinamis, hari libur backend, dan empty state libur',
      (tester) async {
        final mockClient = MockClient((request) async {
          if (request.url.path.endsWith('/my-schedule')) {
            return http.Response(
              jsonEncode({
                'message': 'OK',
                'data': {
                  'schedule': {
                    'id_schedule': 1,
                    'nama_jadwal': 'Jadwal Reguler Kantor',
                    'tipe_jadwal': 'reguler',
                    'jam_masuk': '08:30:00',
                    'jam_pulang': '17:30:00',
                    'toleransi_menit': 10,
                    'hari_kerja': ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat'],
                    'status_jadwal': 'Aktif',
                  },
                  'today': {
                    'is_working_day': true,
                    'reason': 'Hari kerja normal',
                  },
                },
              }),
              200,
            );
          }

          // Bulan 5 ada libur, bulan 6 kosong
          final bulan = request.url.queryParameters['bulan'];
          if (bulan == '5') {
            return http.Response(
              jsonEncode({
                'message': 'OK',
                'data': {
                  'current_page': 1,
                  'last_page': 1,
                  'per_page': 31,
                  'total': 1,
                  'data': [
                    {
                      'id_holiday': 3,
                      'tanggal': '2026-05-01',
                      'nama_libur': 'Hari Buruh Internasional',
                      'jenis_libur': 'Nasional',
                      'berlaku_untuk': 'semua',
                      'status_libur': 'Aktif',
                      'keterangan': 'Libur nasional',
                    },
                  ],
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
                'per_page': 31,
                'total': 0,
                'data': [],
              },
            }),
            200,
          );
        });

        final service = ScheduleHolidayService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
            httpClient: mockClient,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: MyScheduleHolidaysScreen(
              user: _karyawanUser,
              service: service,
              initialFocusedMonth: DateTime(2026, 5, 1),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Jadwal Reguler Kantor'), findsOneWidget);
        expect(find.text('08:30 WIB'), findsOneWidget);
        expect(find.text('17:30 WIB'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Hari Buruh Internasional'),
          250,
        );
        expect(find.text('Hari Buruh Internasional'), findsOneWidget);

        // Geser ke bulan berikutnya (Juni 2026 — kosong)
        await tester.drag(find.byType(ListView), const Offset(0, 260));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byTooltip('Bulan berikutnya'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Bulan berikutnya'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(find.text('Belum Ada Hari Libur'), 250);
        expect(find.text('Belum Ada Hari Libur'), findsOneWidget);
      },
    );

    testWidgets(
      'OvertimeHistoryScreen read-only tanpa tombol persetujuan HR & menampilkan catatan HR',
      (tester) async {
        final mockClient = MockClient((request) async {
          if (request.url.path.endsWith('/overtimes/5')) {
            return http.Response(
              jsonEncode({
                'message': 'Detail lembur',
                'data': {
                  'id_overtime': 5,
                  'id_attendance': 90,
                  'waktu_mulai_potensi': '17:00:00',
                  'waktu_selesai_potensi': '18:45:00',
                  'durasi_potensi_menit': 105,
                  'durasi_disetujui_menit': 90,
                  'status_overtime': 'Disetujui',
                  'catatan_hr': 'Sesuai surat tugas lembur',
                  'approver': {'username': 'hr_budi'},
                  'attendance': {'tanggal_presensi': '2026-05-14'},
                },
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'message': 'OK',
              'summary': {
                'total_records': 1,
                'total_potensi_menit': 105,
                'total_disetujui_menit': 90,
              },
              'data': [
                {
                  'id_overtime': 5,
                  'id_attendance': 90,
                  'waktu_mulai_potensi': '17:00:00',
                  'waktu_selesai_potensi': '18:45:00',
                  'durasi_potensi_menit': 105,
                  'durasi_disetujui_menit': 90,
                  'status_overtime': 'Disetujui',
                  'catatan_hr': 'Sesuai surat tugas lembur',
                  'attendance': {'tanggal_presensi': '2026-05-14'},
                },
              ],
            }),
            200,
          );
        });

        final service = OvertimeService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
            httpClient: mockClient,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: OvertimeHistoryScreen(
              user: _karyawanUser,
              overtimeService: service,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('1 jam 45 menit'), findsWidgets);
        expect(
          find.text('Catatan HR: Sesuai surat tugas lembur'),
          findsOneWidget,
        );

        // Pastikan TIDAK ADA tombol aksi persetujuan/penolakan di sisi Karyawan
        expect(find.text('Setujui'), findsNothing);
        expect(find.text('Tolak'), findsNothing);

        // Buka detail lembur
        await tester.tap(find.text('Lihat Detail'));
        await tester.pumpAndSettle();
        expect(find.text('Detail Lembur Pribadi'), findsOneWidget);
        expect(find.text('hr_budi'), findsOneWidget);
      },
    );

    testWidgets(
      'KaryawanShell menavigasi menu Riwayat & Jadwal secara aktif (bukan placeholder)',
      (tester) async {
        tester.view.physicalSize = const Size(420, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final emptyOkClient = MockClient((request) async {
          if (request.url.path.endsWith('/my-schedule')) {
            return http.Response(
              jsonEncode({'message': 'OK', 'data': {}}),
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
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Pindah ke tab Riwayat
        await tester.tap(find.text('Riwayat'));
        await tester.pumpAndSettle();
        expect(find.text('Riwayat Presensi Harian'), findsOneWidget);
        expect(find.text('Catatan Lembur Pribadi'), findsOneWidget);

        // Tap Riwayat Presensi Harian -> membuka AttendanceHistoryScreen
        await tester.tap(find.text('Riwayat Presensi Harian'));
        await tester.pumpAndSettle();
        expect(find.byType(AttendanceHistoryScreen), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Tap Pengajuan -> membuka menu Jadwal Kerja & Hari Libur Pribadi
        await tester.tap(find.text('Pengajuan'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Jadwal Kerja & Hari Libur Pribadi'));
        await tester.pumpAndSettle();
        expect(find.byType(MyScheduleHolidaysScreen), findsOneWidget);
      },
    );
  });
}
