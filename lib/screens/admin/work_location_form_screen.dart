import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/user_model.dart';
import '../../models/work_location_model.dart';
import '../../services/admin/admin_work_location_service.dart';
import '../../services/location_service.dart';
import '../../widgets/admin/admin_crud_dialogs.dart';
import '../../widgets/admin/admin_guard_scaffold.dart';

/// Form Tambah / Edit Lokasi Kerja & Radius Geofence khusus Admin.
///
/// Endpoint:
/// - `POST /api/work-locations`
/// - `PUT /api/work-locations/{id}`
///
/// Menyediakan tombol opsional **Ambil Lokasi Perangkat Saya** menggunakan
/// `LocationService` yang sudah tersedia (validasi permission, service GPS,
/// akurasi, & anti-mock). Koordinat tidak pernah dikirim otomatis tanpa
/// konfirmasi pengguna; Admin tetap dapat mengubah angka secara manual.
class WorkLocationFormScreen extends StatefulWidget {
  final UserModel user;
  final WorkLocationModel? existing;
  final AdminWorkLocationService? service;
  final LocationService? locationService;

  const WorkLocationFormScreen({
    super.key,
    required this.user,
    this.existing,
    this.service,
    this.locationService,
  });

  bool get isEdit => existing != null;

  @override
  State<WorkLocationFormScreen> createState() => _WorkLocationFormScreenState();
}

class _WorkLocationFormScreenState extends State<WorkLocationFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AdminWorkLocationService _service;
  late final LocationService _locationService;

  late final TextEditingController _namaController;
  late final TextEditingController _alamatController;
  late final TextEditingController _latController;
  late final TextEditingController _lngController;
  late final TextEditingController _radiusController;
  late String _statusLokasi;

  bool _isFetchingGps = false;
  GpsResult? _lastGpsError;
  String? _lastGpsAccuracyNote;

  bool _isSubmitting = false;
  String? _submitError;
  Map<String, List<String>> _serverFieldErrors = const {};

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? AdminWorkLocationService();
    _locationService = widget.locationService ?? const LocationService();

    final e = widget.existing;
    _namaController = TextEditingController(text: e?.namaLokasi ?? '');
    _alamatController = TextEditingController(text: e?.alamat ?? '');
    _latController = TextEditingController(
      text: e != null ? e.latitude.toStringAsFixed(6) : '',
    );
    _lngController = TextEditingController(
      text: e != null ? e.longitude.toStringAsFixed(6) : '',
    );
    _radiusController = TextEditingController(
      text: e != null ? e.radiusMeter.toString() : '100',
    );
    _statusLokasi =
        WorkLocationValidator.validStatuses.contains(e?.statusLokasi)
        ? e!.statusLokasi
        : 'Aktif';
  }

  @override
  void dispose() {
    _namaController.dispose();
    _alamatController.dispose();
    _latController.dispose();
    _lngController.dispose();
    _radiusController.dispose();
    super.dispose();
  }

  String? _fieldError(String key) {
    final list = _serverFieldErrors[key];
    return (list != null && list.isNotEmpty) ? list.first : null;
  }

  Future<void> _fetchDeviceGps() async {
    if (_isFetchingGps || _isSubmitting) return;
    setState(() {
      _isFetchingGps = true;
      _lastGpsError = null;
      _lastGpsAccuracyNote = null;
    });

    final gpsResult = await _locationService.getCurrentLocation();
    if (!mounted) return;
    setState(() => _isFetchingGps = false);

    if (!gpsResult.isSuccess || gpsResult.position == null) {
      setState(() => _lastGpsError = gpsResult);
      return;
    }

    final pos = gpsResult.position!;
    final latText = pos.latitude.toStringAsFixed(6);
    final lngText = pos.longitude.toStringAsFixed(6);
    final accText = gpsResult.accuracyMeters != null
        ? '±${gpsResult.accuracyMeters!.toStringAsFixed(1)} meter'
        : '-';

    // Konfirmasi eksplisit sebelum mengisi kolom koordinat (tidak pernah auto-submit)
    final apply = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.my_location_rounded, color: AppTheme.primaryNavy),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Gunakan Koordinat Perangkat?',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryNavy,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Koordinat berikut berhasil dibaca dari GPS perangkat Anda:',
              style: TextStyle(fontSize: 13, color: AppTheme.textDark),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.backgroundLight,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.borderLight),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Latitude : $latText',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Longitude: $lngText',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Akurasi  : $accText',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Anda tetap dapat menyesuaikan angka koordinat secara manual sebelum menyimpan.',
              style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryNavy,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Terapkan Koordinat'),
          ),
        ],
      ),
    );

    if (apply == true && mounted) {
      setState(() {
        _latController.text = latText;
        _lngController.text = lngText;
        _lastGpsAccuracyNote =
            'Koordinat diambil dari GPS perangkat (akurasi $accText).';
      });
    }
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() {
      _submitError = null;
      _serverFieldErrors = const {};
    });

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final latitude = double.parse(_latController.text.trim());
    final longitude = double.parse(_lngController.text.trim());
    final radiusMeter = int.parse(_radiusController.text.trim());

    setState(() => _isSubmitting = true);

    final res = widget.isEdit
        ? await _service.updateWorkLocation(
            widget.existing!.idLocation,
            namaLokasi: _namaController.text,
            alamat: _alamatController.text,
            includeAlamat: true,
            latitude: latitude,
            longitude: longitude,
            radiusMeter: radiusMeter,
            statusLokasi: _statusLokasi,
          )
        : await _service.createWorkLocation(
            namaLokasi: _namaController.text,
            alamat: _alamatController.text,
            latitude: latitude,
            longitude: longitude,
            radiusMeter: radiusMeter,
            statusLokasi: _statusLokasi,
          );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (res.isSuccess) {
      showAdminSuccessSnackBar(context, res.message);
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _submitError = res.message;
        _serverFieldErrors = res.fieldErrors;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminGuardScaffold(
      user: widget.user,
      title: widget.isEdit ? 'Edit Lokasi Kerja' : 'Tambah Lokasi Kerja',
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_submitError != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.errorBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.errorBorder),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: AppTheme.errorRed,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _submitError!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.errorDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            _buildSectionCard(
              title: 'Informasi Lokasi Kerja',
              children: [
                TextFormField(
                  controller: _namaController,
                  maxLength: WorkLocationValidator.maxNameLength,
                  decoration: InputDecoration(
                    labelText: 'Nama Lokasi *',
                    hintText: 'Contoh: Kantor Pusat PT Prima Rama Jaya',
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('nama_lokasi'),
                  ),
                  validator: WorkLocationValidator.validateNamaLokasi,
                  enabled: !_isSubmitting,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _alamatController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: 'Alamat (Opsional)',
                    hintText: 'Alamat lengkap kantor/cabang/area kerja',
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('alamat'),
                  ),
                  enabled: !_isSubmitting,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _statusLokasi,
                  decoration: InputDecoration(
                    labelText: 'Status Lokasi',
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('status_lokasi'),
                  ),
                  items: WorkLocationValidator.validStatuses
                      .map(
                        (s) =>
                            DropdownMenuItem<String>(value: s, child: Text(s)),
                      )
                      .toList(),
                  onChanged: _isSubmitting
                      ? null
                      : (v) {
                          if (v != null) setState(() => _statusLokasi = v);
                        },
                  validator: WorkLocationValidator.validateStatus,
                ),
              ],
            ),
            const SizedBox(height: 14),
            _buildSectionCard(
              title: 'Koordinat GPS & Radius Geofence',
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.primaryNavy,
                    side: const BorderSide(color: AppTheme.primaryNavy),
                    minimumSize: const Size.fromHeight(44),
                  ),
                  onPressed: (_isFetchingGps || _isSubmitting)
                      ? null
                      : _fetchDeviceGps,
                  icon: _isFetchingGps
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location_rounded, size: 18),
                  label: Text(
                    _isFetchingGps
                        ? 'Membaca GPS Perangkat...'
                        : 'Ambil Lokasi Perangkat Saya',
                  ),
                ),
                if (_lastGpsAccuracyNote != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppTheme.successBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.successBorder),
                    ),
                    child: Text(
                      _lastGpsAccuracyNote!,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.successGreen,
                      ),
                    ),
                  ),
                ],
                if (_lastGpsError != null) ...[
                  const SizedBox(height: 8),
                  _buildGpsErrorBanner(_lastGpsError!),
                ],
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _latController,
                        keyboardType: const TextInputType.numberWithOptions(
                          signed: true,
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Latitude *',
                          hintText: '-6.200000',
                          helperText: '-90 s.d. 90',
                          border: const OutlineInputBorder(),
                          errorText: _fieldError('latitude'),
                        ),
                        validator: WorkLocationValidator.validateLatitude,
                        enabled: !_isSubmitting,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _lngController,
                        keyboardType: const TextInputType.numberWithOptions(
                          signed: true,
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Longitude *',
                          hintText: '106.816666',
                          helperText: '-180 s.d. 180',
                          border: const OutlineInputBorder(),
                          errorText: _fieldError('longitude'),
                        ),
                        validator: WorkLocationValidator.validateLongitude,
                        enabled: !_isSubmitting,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _radiusController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Radius Geofence (meter) *',
                    hintText: 'Contoh: 100',
                    helperText: 'Rentang valid: 10 sampai 10000 meter',
                    suffixText: 'meter',
                    border: const OutlineInputBorder(),
                    errorText: _fieldError('radius_meter'),
                  ),
                  validator: WorkLocationValidator.validateRadiusMeter,
                  enabled: !_isSubmitting,
                ),
              ],
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryNavy,
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: _isSubmitting ? null : _submit,
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppTheme.surfaceWhite,
                      ),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(
                widget.isEdit ? 'Simpan Perubahan' : 'Simpan Lokasi Kerja',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGpsErrorBanner(GpsResult err) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.errorBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.errorBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            err.errorMessage ?? 'Gagal membaca koordinat GPS perangkat.',
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.errorDark,
              height: 1.35,
            ),
          ),
          if (err.requiresAppSettings) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: () => _locationService.openAppSettings(),
              icon: const Icon(Icons.settings_outlined, size: 16),
              label: const Text('Buka Pengaturan Aplikasi'),
            ),
          ],
          if (err.requiresLocationSettings) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: () => _locationService.openLocationSettings(),
              icon: const Icon(Icons.location_searching_rounded, size: 16),
              label: const Text('Buka Pengaturan Lokasi'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppTheme.primaryNavy,
            ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}
