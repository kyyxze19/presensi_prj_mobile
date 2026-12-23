<?php

namespace App\Services;

use App\Models\AttendanceSummary;
use App\Models\ClassificationResult;
use Carbon\Carbon;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;
use RuntimeException;

class GaussianNaiveBayesService
{
    public const DEFAULT_MODEL_RELATIVE_PATH = 'app/models/gaussian_nb_parameters.json';

    protected ?array $cachedModel = null;

    protected string $modelPath;

    public function __construct(?string $modelPath = null)
    {
        $this->modelPath = $modelPath ?? storage_path(self::DEFAULT_MODEL_RELATIVE_PATH);
    }

    /**
     * Memuat parameter model Gaussian Naive Bayes dari file JSON.
     *
     * @throws RuntimeException
     */
    public function loadModel(?string $path = null): array
    {
        $targetPath = $path ?? $this->modelPath;

        if ($path === null && $this->cachedModel !== null) {
            return $this->cachedModel;
        }

        if (!is_file($targetPath) || !is_readable($targetPath)) {
            throw new RuntimeException('File parameter model Gaussian Naive Bayes tidak ditemukan: ' . $targetPath);
        }

        $raw = file_get_contents($targetPath);
        if ($raw === false) {
            throw new RuntimeException('Gagal membaca file parameter model Gaussian Naive Bayes.');
        }

        $decoded = json_decode($raw, true);
        if (!is_array($decoded) || json_last_error() !== JSON_ERROR_NONE) {
            throw new RuntimeException('Format JSON parameter model Gaussian Naive Bayes tidak valid: ' . json_last_error_msg());
        }

        $requiredKeys = ['feature_order', 'classes', 'class_prior', 'theta', 'var'];
        foreach ($requiredKeys as $key) {
            if (!isset($decoded[$key]) || !is_array($decoded[$key]) || empty($decoded[$key])) {
                throw new RuntimeException("Struktur parameter model tidak lengkap: kunci '{$key}' wajib tersedia.");
            }
        }

        $classCount = count($decoded['classes']);
        $featureCount = count($decoded['feature_order']);

        if (
            count($decoded['class_prior']) !== $classCount ||
            count($decoded['theta']) !== $classCount ||
            count($decoded['var']) !== $classCount
        ) {
            throw new RuntimeException('Dimensi parameter kelas (class_prior/theta/var) pada model JSON tidak konsisten.');
        }

        for ($i = 0; $i < $classCount; $i++) {
            if (
                !is_array($decoded['theta'][$i]) || count($decoded['theta'][$i]) !== $featureCount ||
                !is_array($decoded['var'][$i]) || count($decoded['var'][$i]) !== $featureCount
            ) {
                throw new RuntimeException("Dimensi parameter fitur untuk kelas indeks {$i} tidak konsisten dengan feature_order.");
            }
        }

        if ($path === null) {
            $this->cachedModel = $decoded;
        }

        return $decoded;
    }

    /**
     * Menjalankan inferensi Gaussian Naive Bayes berdasarkan parameter model JSON.
     *
     * Rumus log-posterior (konsisten dengan scikit-learn GaussianNB._joint_log_likelihood):
     * log P(C_i) + sum_j [ -0.5 * ln(2 * pi * var_ij) - (x_j - theta_ij)^2 / (2 * var_ij) ]
     *
     * @param array<string, mixed> $input
     * @param array<string, mixed>|null $model
     * @return array<string, mixed>
     * @throws InvalidArgumentException
     */
    public function predict(array $input, ?array $model = null): array
    {
        $model = $model ?? $this->loadModel();
        $features = $model['feature_order'];

        $x = [];
        $missingOrInvalid = [];

        foreach ($features as $feature) {
            if (
                !array_key_exists($feature, $input) ||
                $input[$feature] === null ||
                is_bool($input[$feature]) ||
                !is_numeric($input[$feature])
            ) {
                $missingOrInvalid[] = $feature;
                continue;
            }

            $val = (float) $input[$feature];
            if (!is_finite($val)) {
                $missingOrInvalid[] = $feature;
                continue;
            }

            $x[] = $val;
        }

        if (!empty($missingOrInvalid)) {
            throw new InvalidArgumentException(
                'Fitur tidak lengkap atau tidak valid: ' . implode(', ', $missingOrInvalid)
            );
        }

        $scores = [];
        foreach ($model['classes'] as $i => $class) {
            $score = log(max((float) $model['class_prior'][$i], 1e-300));

            foreach ($x as $j => $value) {
                $variance = max((float) $model['var'][$i][$j], 1e-12);
                $mean = (float) $model['theta'][$i][$j];

                $score += -0.5 * log(2 * M_PI * $variance)
                    - (($value - $mean) ** 2) / (2 * $variance);
            }

            $scores[$class] = $score;
        }

        arsort($scores);
        $predictedClass = array_key_first($scores);

        // Normalisasi probabilitas posterior dengan Log-Sum-Exp untuk stabilitas numerik
        $maxLog = max($scores);
        $expTerms = [];
        $sumExp = 0.0;

        foreach ($scores as $class => $logScore) {
            $expVal = exp($logScore - $maxLog);
            $expTerms[$class] = $expVal;
            $sumExp += $expVal;
        }

        $posteriorProbabilities = [];
        foreach ($scores as $class => $logScore) {
            $posteriorProbabilities[$class] = $sumExp > 0.0
                ? round($expTerms[$class] / $sumExp, 8)
                : 0.0;
        }

        return [
            'kelas_prediksi' => $predictedClass,
            'skor_log_posterior' => $scores,
            'probabilitas_posterior' => $posteriorProbabilities,
            'probabilitas_tertinggi' => $posteriorProbabilities[$predictedClass] ?? 0.0,
            'model_version' => $model['model_version'] ?? 'prototype-1.0',
            'model_name' => $model['model_name'] ?? 'Gaussian Naive Bayes',
            'warning' => $model['warning'] ?? null,
        ];
    }

    /**
     * Mengekstrak 5 fitur wajib dari AttendanceSummary sesuai urutan parameter JSON.
     * Menolak fitur yang bernilai NULL tanpa mengubah NULL menjadi 0.
     *
     * Definisi fitur (sama persis dengan dataset training Python):
     * - Jumlah Kehadiran = jumlah_kehadiran (jumlah_keterlambatan TIDAK ditambahkan)
     * - Jumlah Izin = jumlah_izin
     * - Jumlah Sakit = jumlah_sakit
     * - Hari Kerja Terverifikasi = hari_kerja_terverifikasi (wajib > 0)
     * - Persentase Kehadiran = persentase_kehadiran
     *
     * @return array{valid: bool, features: array<string, float>|null, missing_features: array<int, string>, message: string|null}
     */
    public function extractFeaturesFromSummary(AttendanceSummary $summary): array
    {
        $rawJumlahKehadiran = $summary->getRawOriginal('jumlah_kehadiran');
        $rawJumlahIzin = $summary->getRawOriginal('jumlah_izin');
        $rawJumlahSakit = $summary->getRawOriginal('jumlah_sakit');
        $rawHariKerja = $summary->getRawOriginal('hari_kerja_terverifikasi');
        $rawPersentase = $summary->getRawOriginal('persentase_kehadiran');

        $missing = [];

        if ($rawJumlahKehadiran === null) {
            $missing[] = 'Jumlah Kehadiran';
        }
        if ($rawJumlahIzin === null) {
            $missing[] = 'Jumlah Izin';
        }
        if ($rawJumlahSakit === null) {
            $missing[] = 'Jumlah Sakit';
        }
        if ($rawHariKerja === null || (int) $rawHariKerja <= 0) {
            $missing[] = 'Hari Kerja Terverifikasi';
        }
        if ($rawPersentase === null) {
            $missing[] = 'Persentase Kehadiran';
        }

        if (!empty($missing)) {
            return [
                'valid' => false,
                'features' => null,
                'missing_features' => $missing,
                'message' => 'Klasifikasi ditolak karena fitur rekapitulasi presensi tidak lengkap atau bernilai kosong (NULL): ' . implode(', ', $missing) . '.',
            ];
        }

        return [
            'valid' => true,
            'features' => [
                'Jumlah Kehadiran' => (float) $rawJumlahKehadiran,
                'Jumlah Izin' => (float) $rawJumlahIzin,
                'Jumlah Sakit' => (float) $rawJumlahSakit,
                'Hari Kerja Terverifikasi' => (float) $rawHariKerja,
                'Persentase Kehadiran' => (float) $rawPersentase,
            ],
            'missing_features' => [],
            'message' => null,
        ];
    }

    /**
     * Memeriksa apakah periode rekapitulasi sudah selesai berdasarkan tanggal lokal Asia/Jakarta.
     *
     * @return array{completed: bool, message: string|null}
     */
    public function validateCompletedPeriod(AttendanceSummary $summary, ?Carbon $referenceDateWib = null): array
    {
        $todayWib = ($referenceDateWib ?? Carbon::now('Asia/Jakarta'))->copy()->setTimezone('Asia/Jakarta')->startOfDay();
        $tanggalMulai = Carbon::parse($summary->tanggal_mulai, 'Asia/Jakarta')->startOfDay();
        $tanggalSelesai = Carbon::parse($summary->tanggal_selesai, 'Asia/Jakarta')->startOfDay();

        if (!$tanggalSelesai->lessThan($todayWib)) {
            return [
                'completed' => false,
                'message' => 'Klasifikasi ditolak karena periode presensi (' . $tanggalMulai->toDateString() . ' s.d. ' . $tanggalSelesai->toDateString() . ') belum selesai. Hanya periode yang sudah berakhir yang dapat diklasifikasikan.',
            ];
        }

        return [
            'completed' => true,
            'message' => null,
        ];
    }

    /**
     * Menjalankan klasifikasi pada satu AttendanceSummary dan menyimpan hasilnya ke classification_results.
     * Mekanisme updateOrCreate mencegah duplikasi pada id_summary yang sama.
     *
     * @return array{result: ClassificationResult, prediction: array<string, mixed>, features_used: array<string, float>}
     * @throws InvalidArgumentException
     */
    public function classifySummary(AttendanceSummary $summary): array
    {
        $featureCheck = $this->extractFeaturesFromSummary($summary);
        if (!$featureCheck['valid']) {
            throw new InvalidArgumentException($featureCheck['message']);
        }

        $features = $featureCheck['features'];
        $prediction = $this->predict($features);

        $result = DB::transaction(function () use ($summary, $prediction) {
            return ClassificationResult::updateOrCreate(
                [
                    'id_summary' => $summary->id_summary,
                ],
                [
                    'kelas_prediksi' => $prediction['kelas_prediksi'],
                    'probabilitas_tertinggi' => $prediction['probabilitas_tertinggi'],
                    'skor_log_posterior' => $prediction['skor_log_posterior'],
                    'metode' => $prediction['model_name'],
                    'model_version' => $prediction['model_version'],
                    'tanggal_klasifikasi' => Carbon::now(),
                ]
            );
        });

        return [
            'result' => $result,
            'prediction' => $prediction,
            'features_used' => $features,
        ];
    }
}
