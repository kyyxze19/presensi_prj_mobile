import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:presensi_prj_mobile/core/network/api_client.dart';
import 'package:presensi_prj_mobile/models/user_model.dart';
import 'package:presensi_prj_mobile/models/work_location_model.dart';
import 'package:presensi_prj_mobile/screens/admin/admin_work_locations_screen.dart';
import 'package:presensi_prj_mobile/screens/admin/work_location_form_screen.dart';
import 'package:presensi_prj_mobile/screens/shells/admin_shell.dart';
import 'package:presensi_prj_mobile/services/admin/admin_work_location_service.dart';
import 'package:presensi_prj_mobile/services/attendance_service.dart';
import 'package:presensi_prj_mobile/services/location_service.dart';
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

class _FakeLocationService extends LocationService {
  GpsResult nextResult;
  bool openedAppSettings = false;
  bool openedLocationSettings = false;

  _FakeLocationService(this.nextResult);

  @override
  Future<GpsResult> getCurrentLocation() async => nextResult;

  @override
  Future<bool> openAppSettings() async {
    openedAppSettings = true;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    openedLocationSettings = true;
    return true;
  }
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

Map<String, dynamic> _locationJson({
  int id = 1,
  String nama = 'Kantor Pusat PRJ',
  String? alamat = 'Jl. Raya Industri No. 1, Bekasi',
  double lat = -6.208763,
  double lng = 106.845599,
  int radius = 150,
  String status = 'Aktif',
}) {
  return {
    'id_location': id,
    'nama_lokasi': nama,
    'alamat': alamat,
    'latitude': lat,
    'longitude': lng,
    'radius_meter': radius,
    'status_lokasi': status,
  };
}

void main() {
  group('Tahap 6E.5 — Parsing WorkLocationModel & Validasi Geofence', () {
    test('Parsing WorkLocationModel lengkap dengan isActive & formattedCoordinates', () {
      final loc = WorkLocationModel.fromJson(_locationJson());
      expect(loc.idLocation, 1);
      expect(loc.namaLokasi, 'Kantor Pusat PRJ');
      expect(loc.alamat, 'Jl. Raya Industri No. 1, Bekasi');
      expect(loc.latitude, closeTo(-6.208763, 0.000001));
      expect(loc.longitude, closeTo(106.845599, 0.000001));
      expect(loc.radiusMeter, 150);
      expect(loc.statusLokasi, 'Aktif');
      expect(loc.isActive, isTrue);
      expect(loc.formattedCoordinates, '-6.208763, 106.845599');

      final inactive = WorkLocationModel.fromJson(
        _locationJson(status: 'Tidak Aktif'),
      );
      expect(inactive.isActive, isFalse);
    });

    test('WorkLocationValidator memvalidasi nama, latitude (-90..90), longitude (-180..180), & radius (10..10000)', () {
      expect(WorkLocationValidator.validateNamaLokasi(''), isNotNull);
      expect(WorkLocationValidator.validateNamaLokasi('A' * 101), isNotNull);
      expect(WorkLocationValidator.validateNamaLokasi('Gudang Barat'), isNull);

      expect(WorkLocationValidator.validateLatitude(''), isNotNull);
      expect(WorkLocationValidator.validateLatitude('abc'), isNotNull);
      expect(WorkLocationValidator.validateLatitude('-90.1'), isNotNull);
      expect(WorkLocationValidator.validateLatitude('90.1'), isNotNull);
      expect(WorkLocationValidator.validateLatitude('-6.208763'), isNull);

      expect(WorkLocationValidator.validateLongitude(''), isNotNull);
      expect(WorkLocationValidator.validateLongitude('-180.5'), isNotNull);
      expect(WorkLocationValidator.validateLongitude('180.5'), isNotNull);
      expect(WorkLocationValidator.validateLongitude('106.845599'), isNull);

      expect(WorkLocationValidator.validateRadiusMeter(''), isNotNull);
      expect(WorkLocationValidator.validateRadiusMeter('9'), isNotNull);
      expect(WorkLocationValidator.validateRadiusMeter('10001'), isNotNull);
      expect(WorkLocationValidator.validateRadiusMeter('50.5'), isNotNull);
      expect(WorkLocationValidator.validateRadiusMeter('10'), isNull);
      expect(WorkLocationValidator.validateRadiusMeter('10000'), isNull);
    });
  });

  group('Tahap 6E.5 — AdminWorkLocationService CRUD & HTTP Errors', () {
    test('GET daftar mengirim hanya include_inactive=1 (tanpa page/search/status), detail, create, update, status, delete', () async {
      final uris = <Uri>[];
      final bodies = <Map<String, dynamic>>[];

      final mockClient = MockClient((req) async {
        uris.add(req.url);
        if (req.body.isNotEmpty) {
          bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
        }
        if (req.method == 'GET' && req.url.path.endsWith('/work-locations')) {
          return http.Response(
            jsonEncode({
              'data': [
                _locationJson(id: 1, status: 'Aktif'),
                _locationJson(
                  id: 2,
                  nama: 'Gudang Lama',
                  status: 'Tidak Aktif',
                ),
              ],
            }),
            200,
          );
        }
        if (req.method == 'GET' && req.url.path.endsWith('/work-locations/1')) {
          return http.Response(jsonEncode({'data': _locationJson()}), 200);
        }
        if (req.method == 'POST' && req.url.path.endsWith('/work-locations')) {
          return http.Response(
            jsonEncode({
              'message': 'Lokasi kerja berhasil ditambahkan.',
              'data': _locationJson(id: 5, nama: 'Cabang Cikarang'),
            }),
            201,
          );
        }
        if (req.method == 'PUT' && req.url.path.endsWith('/work-locations/5')) {
          return http.Response(
            jsonEncode({
              'message': 'Lokasi kerja berhasil diperbarui.',
              'data': _locationJson(
                id: 5,
                nama: 'Cabang Cikarang',
                status: 'Tidak Aktif',
              ),
            }),
            200,
          );
        }
        if (req.method == 'DELETE' &&
            req.url.path.endsWith('/work-locations/5')) {
          return http.Response(
            jsonEncode({'message': 'Lokasi kerja berhasil dihapus.'}),
            200,
          );
        }
        return http.Response(jsonEncode({'message': 'Not found'}), 404);
      });

      final service = AdminWorkLocationService(
        apiClient: ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-admin'),
          httpClient: mockClient,
        ),
      );

      final listRes = await service.fetchWorkLocations(includeInactive: true);
      expect(listRes.isSuccess, isTrue);
      expect(listRes.items.length, 2);
      expect(uris.last.queryParameters, {'include_inactive': '1'});

      final detailRes = await service.fetchWorkLocationDetail(1);
      expect(detailRes.isSuccess, isTrue);
      expect(detailRes.data?.namaLokasi, 'Kantor Pusat PRJ');

      final createRes = await service.createWorkLocation(
        namaLokasi: 'Cabang Cikarang',
        alamat: 'Kawasan Jababeka',
        latitude: -6.301234,
        longitude: 107.152345,
        radiusMeter: 200,
      );
      expect(createRes.isSuccess, isTrue);
      expect(bodies.last['radius_meter'], 200);

      final statusRes = await service.updateWorkLocationStatus(
        5,
        statusLokasi: 'Tidak Aktif',
      );
      expect(statusRes.isSuccess, isTrue);
      expect(bodies.last, {'status_lokasi': 'Tidak Aktif'});

      final delRes = await service.deleteWorkLocation(5);
      expect(delRes.isSuccess, isTrue);
    });

    test('Penanganan HTTP 401, 403, 404, 422 (validasi & relasi presensi), dan 500', () async {
      var nextStatus = 401;
      var nextBody = <String, dynamic>{};
      var unauthorizedCalled = false;

      final mockClient = MockClient(
        (req) async => http.Response(jsonEncode(nextBody), nextStatus),
      );

      final service = AdminWorkLocationService(
        apiClient: ApiClient(
          tokenStorage: _InMemoryTokenStorage(initialToken: 'tok'),
          httpClient: mockClient,
          onUnauthorized: (_) async {
            unauthorizedCalled = true;
          },
        ),
      );

      nextStatus = 401;
      nextBody = {'message': 'Unauthenticated.'};
      expect((await service.fetchWorkLocations()).statusCode, 401);
      expect(unauthorizedCalled, isTrue);

      nextStatus = 403;
      nextBody = {'message': 'Khusus admin.'};
      expect((await service.deleteWorkLocation(1)).isForbidden, isTrue);

      nextStatus = 404;
      nextBody = {'message': 'Lokasi kerja tidak ditemukan.'};
      expect((await service.fetchWorkLocationDetail(999)).isNotFound, isTrue);

      nextStatus = 422;
      nextBody = {
        'message': 'Validasi gagal.',
        'errors': {
          'radius_meter': ['Radius minimal 10 meter.'],
        },
      };
      final r422Val = await service.createWorkLocation(
        namaLokasi: 'Test',
        latitude: -6.2,
        longitude: 106.8,
        radiusMeter: 5,
      );
      expect(
        r422Val.firstFieldError('radius_meter'),
        'Radius minimal 10 meter.',
      );

      nextBody = {'message': 'Format tidak valid.'};
      final r422GenericDel = await service.deleteWorkLocation(1);
      expect(
        AdminWorkLocationService.isRelationDeleteConstraint(r422GenericDel),
        isFalse,
      );

      nextBody = {
        'message': 'Lokasi kerja tidak dapat dihapus karena masih digunakan oleh data presensi. Ubah status_lokasi menjadi Tidak Aktif sebagai gantinya.',
      };
      final r422RelDel = await service.deleteWorkLocation(1);
      expect(
        AdminWorkLocationService.isRelationDeleteConstraint(r422RelDel),
        isTrue,
      );

      nextStatus = 500;
      nextBody = {'message': 'Server error.'};
      expect((await service.fetchWorkLocations()).statusCode, 500);
    });
  });

  group('Tahap 6E.5 — Widget Tests Guard, GPS Helper, Client Filter/Search & AdminShell', () {
    testWidgets(
      'Admin-only guard menolak HR & Karyawan pada layar Lokasi Kerja & Form',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: AdminWorkLocationsScreen(
              key: ValueKey('loc_hr'),
              user: _hrUser,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Akses Khusus Administrator'), findsOneWidget);
        expect(find.text('Tambah Lokasi'), findsNothing);

        await tester.pumpWidget(
          const MaterialApp(
            home: WorkLocationFormScreen(
              key: ValueKey('loc_form_karyawan'),
              user: _karyawanUser,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Akses Khusus Administrator'), findsOneWidget);
      },
    );

    testWidgets(
      'WorkLocationFormScreen: validasi lat/lng/radius & GPS helper (sukses konfirmasi & deniedForever)',
      (tester) async {
        Map<String, dynamic>? submitted;
        final fakeGps = _FakeLocationService(
          GpsResult.failure(
            'Izin lokasi ditolak permanen.',
            failureType: GpsFailureType.permissionDeniedForever,
          ),
        );

        final mockClient = MockClient((req) async {
          if (req.method == 'POST' &&
              req.url.path.endsWith('/work-locations')) {
            submitted = jsonDecode(req.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'message': 'Lokasi kerja berhasil ditambahkan.',
                'data': _locationJson(id: 9),
              }),
              201,
            );
          }
          return http.Response(jsonEncode({'data': []}), 200);
        });

        final service = AdminWorkLocationService(
          apiClient: ApiClient(
            tokenStorage: _InMemoryTokenStorage(initialToken: 'tok-admin'),
            httpClient: mockClient,
          ),
        );

        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            home: WorkLocationFormScreen(
              user: _adminUser,
              service: service,
              locationService: fakeGps,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Uji GPS deniedForever -> tampil tombol Buka Pengaturan Aplikasi
        await tester.tap(find.text('Ambil Lokasi Perangkat Saya'));
        await tester.pumpAndSettle();
        expect(find.text('Izin lokasi ditolak permanen.'), findsOneWidget);
        await tester.tap(find.text('Buka Pengaturan Aplikasi'));
        await tester.pumpAndSettle();
        expect(fakeGps.openedAppSettings, isTrue);

        // 2. Uji GPS sukses -> dialog konfirmasi muncul, belum submit otomatis
        fakeGps.nextResult = GpsResult.success(
          Position(
            latitude: -6.212345,
            longitude: 106.823456,
            timestamp: DateTime.now(),
            accuracy: 12.5,
            altitude: 0,
            altitudeAccuracy: 0,
            heading: 0,
            headingAccuracy: 0,
            speed: 0,
            speedAccuracy: 0,
          ),
        );
        await tester.tap(find.text('Ambil Lokasi Perangkat Saya'));
        await tester.pumpAndSettle();
        expect(find.text('Gunakan Koordinat Perangkat?'), findsOneWidget);
        expect(submitted, isNull);

        await tester.tap(find.text('Terapkan Koordinat'));
        await tester.pumpAndSettle();
        expect(find.textContaining('-6.212345'), findsWidgets);
        expect(find.textContaining('106.823456'), findsWidgets);

        // 3. Validasi radius di luar rentang (< 10)
        await tester.enterText(find.byType(TextFormField).at(0), 'Kantor Baru');
        await tester.enterText(find.byType(TextFormField).at(4), '5');
        await tester.tap(find.text('Simpan Lokasi Kerja'));
        await tester.pumpAndSettle();
        expect(
          find.text('Radius geofence harus antara 10 sampai 10000 meter.'),
          findsOneWidget,
        );

        // 4. Perbaiki radius -> submit sukses
        await tester.enterText(find.byType(TextFormField).at(4), '150');
        await tester.tap(find.text('Simpan Lokasi Kerja'));
        await tester.pumpAndSettle();
        expect(submitted?['nama_lokasi'], 'Kantor Baru');
        expect(submitted?['latitude'], closeTo(-6.212345, 0.000001));
        expect(submitted?['longitude'], closeTo(106.823456, 0.000001));
        expect(submitted?['radius_meter'], 150);
      },
    );

    testWidgets(
      'AdminWorkLocationsScreen: client search & filter status (tanpa request ulang), delete 422 -> Nonaktifkan & navigasi AdminShell',
      (tester) async {
        var adminListFetchCount = 0;
        var deactivated = false;

        final mockClient = MockClient((req) async {
          if (req.method == 'GET' && req.url.path.endsWith('/work-locations')) {
            if (req.url.queryParameters['include_inactive'] == '1') {
              adminListFetchCount++;
            }
            return http.Response(
              jsonEncode({
                'data': [
                  _locationJson(
                    id: 1,
                    nama: 'Kantor Pusat PRJ',
                    alamat: 'Bekasi Timur',
                    status: deactivated ? 'Tidak Aktif' : 'Aktif',
                  ),
                  _locationJson(
                    id: 2,
                    nama: 'Gudang Cikarang',
                    alamat: 'Jababeka',
                    status: 'Tidak Aktif',
                  ),
                ],
              }),
              200,
            );
          }
          if (req.method == 'DELETE' &&
              req.url.path.endsWith('/work-locations/1')) {
            return http.Response(
              jsonEncode({
                'message': 'Lokasi kerja tidak dapat dihapus karena masih digunakan oleh data presensi. Ubah status_lokasi menjadi Tidak Aktif sebagai gantinya.',
              }),
              422,
            );
          }
          if (req.method == 'PUT' &&
              req.url.path.endsWith('/work-locations/1')) {
            deactivated = true;
            return http.Response(
              jsonEncode({
                'message': 'Lokasi kerja berhasil diperbarui.',
                'data': _locationJson(id: 1, status: 'Tidak Aktif'),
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
              workLocationService: AdminWorkLocationService(
                apiClient: apiClient,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Navigasi Tab Master -> Lokasi Kerja
        await tester.tap(find.text('Master'));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView).first, const Offset(0, -250));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lokasi Kerja'));
        await tester.pumpAndSettle();

        expect(find.text('Kelola Lokasi Kerja'), findsOneWidget);
        expect(find.text('Kantor Pusat PRJ'), findsOneWidget);
        expect(find.text('Gudang Cikarang'), findsOneWidget);
        expect(adminListFetchCount, 1);
        // Pastikan TIDAK ada pagination palsu
        expect(find.text('Berikutnya'), findsNothing);

        // Filter status di sisi klien (TIDAK memanggil network ulang)
        await tester.tap(find.widgetWithText(ChoiceChip, 'Tidak Aktif'));
        await tester.pumpAndSettle();
        expect(find.text('Kantor Pusat PRJ'), findsNothing);
        expect(find.text('Gudang Cikarang'), findsOneWidget);
        expect(adminListFetchCount, 1);

        // Kembalikan filter ke Semua + search alamat di sisi klien
        await tester.tap(find.widgetWithText(ChoiceChip, 'Semua'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, 'Bekasi');
        await tester.pumpAndSettle();
        expect(find.text('Kantor Pusat PRJ'), findsOneWidget);
        expect(find.text('Gudang Cikarang'), findsNothing);
        expect(adminListFetchCount, 1);

        // Hapus lokasi 1 ditolak 422 -> dialog menawarkan Nonaktifkan Lokasi Kerja
        await tester.tap(find.text('Hapus'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
        await tester.pumpAndSettle();
        expect(find.text('Lokasi Kerja Tidak Dapat Dihapus'), findsOneWidget);
        expect(find.text('Nonaktifkan Lokasi Kerja'), findsOneWidget);

        await tester.tap(find.text('Nonaktifkan Lokasi Kerja'));
        await tester.pumpAndSettle();
        expect(deactivated, isTrue);
      },
    );
  });
}
