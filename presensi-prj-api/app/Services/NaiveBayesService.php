<?php

namespace App\Services;

use App\Models\AttendanceSummary;
use App\Models\ClassificationResult;
use Carbon\Carbon;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;
use RuntimeException;

class NaiveBayesService
{
    /**
     * Tiga kelas target kedisiplinan karyawan.
     */
    public const CLASSES = ['Disiplin', 'Cukup Disiplin', 'Tidak Disiplin'];

    /**
     * Enam fitur input dari attendance_summaries.
     */
    public const FEATURES = [
        'jumlah_kehadiran',
        'jumlah_keterlambatan',
        'jumlah_izin',
        'jumlah_sakit',
        'durasi_jam_kerja',
        'jumlah_alpha',
    ];

    /**
     * Parameter model terlatih:
     * - priors: [class => float]
     * - means: [class => [feature => float]]
     * - variances: [class => [feature => float]]
     * - sample_counts: [class => int]
     * - total_samples: int
     */
    protected array $model = [];

    protected bool $isTrained = false;

    /**
     * Konstanta variance smoothing default (mencegah varians nol / division by zero).
     */
    protected float $epsilon = 1e-9;

    /**
     * Melatih model Gaussian Naive Bayes dengan dataset berlabel.
     *
     * @param array|Collection $data Kumpulan array atau objek AttendanceSummary yang memiliki kelas_aktual
     */
    public function train(array|Collection $data): void
    {
        $items = $data instanceof Collection ? $data->all() : $data;

        // Filter hanya data yang memiliki kelas_aktual valid
        $validItems = [];
        foreach ($items as $item) {
            $class = $this->extractClass($item);
            if ($class !== null && in_array($class, self::CLASSES, true)) {
                $features = $this->extractFeatures($item);
                if ($features !== null) {
                    $validItems[] = [
                        'class' => $class,
                        'features' => $features,
                    ];
                }
            }
        }

        if (count($validItems) < 2) {
            throw new InvalidArgumentException("Data training tidak mencukupi untuk melatih model Naive Bayes (minimal dibutuhkan 2 sampel berlabel).");
        }

        $totalSamples = count($validItems);
        $groupedByClass = [];
        foreach (self::CLASSES as $c) {
            $groupedByClass[$c] = [];
        }

        foreach ($validItems as $row) {
            $groupedByClass[$row['class']][] = $row['features'];
        }

        $priors = [];
        $means = [];
        $variances = [];
        $sampleCounts = [];

        // Hitung nilai varians global untuk adaptive variance smoothing
        $allFeatureValues = [];
        foreach (self::FEATURES as $f) {
            $allFeatureValues[$f] = array_column(array_column($validItems, 'features'), $f);
        }

        $maxGlobalVariance = 0.0;
        foreach (self::FEATURES as $f) {
            $vals = $allFeatureValues[$f];
            $countVals = count($vals);
            if ($countVals > 1) {
                $meanVal = array_sum($vals) / $countVals;
                $varVal = array_sum(array_map(fn($v) => pow($v - $meanVal, 2), $vals)) / $countVals;
                if ($varVal > $maxGlobalVariance) {
                    $maxGlobalVariance = $varVal;
                }
            }
        }

        $smoothing = max($this->epsilon, 1e-9 * $maxGlobalVariance);

        foreach (self::CLASSES as $c) {
            $classSamples = $groupedByClass[$c];
            $countClass = count($classSamples);
            $sampleCounts[$c] = $countClass;

            // Prior probability dengan Laplace smoothing
            $priors[$c] = ($countClass + 1.0) / ($totalSamples + count(self::CLASSES));

            $means[$c] = [];
            $variances[$c] = [];

            if ($countClass === 0) {
                // Kelas tidak ada dalam data training
                foreach (self::FEATURES as $f) {
                    $means[$c][$f] = 0.0;
                    $variances[$c][$f] = $smoothing;
                }
            } else {
                foreach (self::FEATURES as $f) {
                    $featureValues = array_column($classSamples, $f);
                    $mean = array_sum($featureValues) / $countClass;
                    $means[$c][$f] = (float) $mean;

                    $variance = 0.0;
                    foreach ($featureValues as $val) {
                        $variance += pow($val - $mean, 2);
                    }
                    $variance = ($countClass > 1) ? ($variance / ($countClass - 1)) : 0.0;

                    // Terapkan variance smoothing untuk mengatasi varians nol
                    $variances[$c][$f] = (float) max($variance, $smoothing);
                }
            }
        }

        $this->model = [
            'priors' => $priors,
            'means' => $means,
            'variances' => $variances,
            'sample_counts' => $sampleCounts,
            'total_samples' => $totalSamples,
            'smoothing' => $smoothing,
        ];

        $this->isTrained = true;
    }

    /**
     * Memprediksi kelas kedisiplinan dan menghitung probabilitas posterior numerik.
     *
     * @param array|AttendanceSummary $input
     * @return array [
     *     'kelas_prediksi' => string,
     *     'probabilitas_tertinggi' => float,
     *     'posterior_probabilities' => array<string, float>,
     *     'log_posteriors' => array<string, float>
     * ]
     */
    public function predict(array|AttendanceSummary $input): array
    {
        if (!$this->isTrained) {
            throw new RuntimeException("Model Naive Bayes belum dilatih. Silakan jalankan train() terlebih dahulu.");
        }

        $features = $this->extractFeatures($input);
        if ($features === null) {
            throw new InvalidArgumentException("Fitur input tidak lengkap atau tidak valid.");
        }

        $logPosteriors = [];

        foreach (self::CLASSES as $c) {
            // Prior term: ln P(C)
            $logPrior = log($this->model['priors'][$c]);
            $logLikelihood = 0.0;

            foreach (self::FEATURES as $f) {
                $x = (float) $features[$f];
                $mean = $this->model['means'][$c][$f];
                $var = $this->model['variances'][$c][$f];

                // Gaussian log-likelihood: -0.5 * ln(2 * pi * var) - ((x - mean)^2) / (2 * var)
                $logNormConst = -0.5 * log(2.0 * M_PI * $var);
                $logExpTerm = -pow($x - $mean, 2) / (2.0 * $var);

                $logLikelihood += ($logNormConst + $logExpTerm);
            }

            $logPosteriors[$c] = $logPrior + $logLikelihood;
        }

        // Normalisasi probabilitas menggunakan Log-Sum-Exp trick untuk stabilitas numerik
        $maxLog = max($logPosteriors);
        $expTerms = [];
        $sumExp = 0.0;

        foreach (self::CLASSES as $c) {
            $expVal = exp($logPosteriors[$c] - $maxLog);
            $expTerms[$c] = $expVal;
            $sumExp += $expVal;
        }

        $posteriorProbabilities = [];
        $bestClass = self::CLASSES[0];
        $highestProb = -1.0;

        foreach (self::CLASSES as $c) {
            $prob = ($sumExp > 0) ? ($expTerms[$c] / $sumExp) : 0.0;
            $posteriorProbabilities[$c] = round($prob, 8);

            if ($prob > $highestProb) {
                $highestProb = $prob;
                $bestClass = $c;
            }
        }

        return [
            'kelas_prediksi' => $bestClass,
            'probabilitas_tertinggi' => round($highestProb, 8),
            'posterior_probabilities' => $posteriorProbabilities,
            'log_posteriors' => $logPosteriors,
        ];
    }

    /**
     * Mengklasifikasikan rekaman AttendanceSummary dan menyimpan hasilnya ke classification_results.
     * Sesuai batasan: kelas_aktual TIDAK diubah atau ditimpa oleh prediksi.
     *
     * @param AttendanceSummary $summary
     * @return ClassificationResult
     */
    public function classifySummary(AttendanceSummary $summary): ClassificationResult
    {
        $prediction = $this->predict($summary);

        return DB::transaction(function () use ($summary, $prediction) {
            return ClassificationResult::updateOrCreate(
                [
                    'id_summary' => $summary->id_summary,
                ],
                [
                    'kelas_prediksi' => $prediction['kelas_prediksi'],
                    'probabilitas_tertinggi' => $prediction['probabilitas_tertinggi'],
                    'metode' => 'Naive Bayes',
                    'tanggal_klasifikasi' => Carbon::now(),
                ]
            );
        });
    }

    /**
     * Membagi dataset menjadi training set (80%) dan testing set (20%) secara reproducible dengan random seed.
     * Menggunakan Stratified Sampling berdasarkan kelas_aktual agar distribusi kelas seimbang.
     *
     * @param array|Collection $dataset
     * @param float $trainRatio Default: 0.8 (80:20)
     * @param int $seed Default: 42
     * @return array ['train' => array, 'test' => array]
     */
    public function splitTrainTest(array|Collection $dataset, float $trainRatio = 0.8, int $seed = 42): array
    {
        $items = $dataset instanceof Collection ? $dataset->all() : $dataset;

        // Kelompokkan data per kelas aktual
        $grouped = [];
        foreach (self::CLASSES as $c) {
            $grouped[$c] = [];
        }

        foreach ($items as $item) {
            $class = $this->extractClass($item);
            if ($class !== null && in_array($class, self::CLASSES, true)) {
                $grouped[$class][] = $item;
            }
        }

        mt_srand($seed);

        $trainSet = [];
        $testSet = [];

        foreach (self::CLASSES as $c) {
            $classItems = $grouped[$c];
            shuffle($classItems);

            $countClass = count($classItems);
            $trainCount = (int) round($countClass * $trainRatio);

            $trainSet = array_merge($trainSet, array_slice($classItems, 0, $trainCount));
            $testSet = array_merge($testSet, array_slice($classItems, $trainCount));
        }

        return [
            'train' => $trainSet,
            'test' => $testSet,
            'train_count' => count($trainSet),
            'test_count' => count($testSet),
            'seed' => $seed,
        ];
    }

    /**
     * Mengevaluasi model pada testing set: Confusion Matrix, Accuracy, Precision, Recall, Macro metrics.
     *
     * @param array|Collection $testData
     * @return array
     */
    public function evaluate(array|Collection $testData): array
    {
        $items = $testData instanceof Collection ? $testData->all() : $testData;

        if (empty($items)) {
            return [
                'status' => 'empty',
                'message' => 'Testing set kosong, evaluasi tidak dapat dilakukan.',
                'accuracy' => 0.0,
                'confusion_matrix' => [],
                'class_metrics' => [],
                'macro_precision' => 0.0,
                'macro_recall' => 0.0,
            ];
        }

        // Inisialisasi confusion matrix 3x3: [actual][predicted]
        $matrix = [];
        foreach (self::CLASSES as $actual) {
            foreach (self::CLASSES as $predicted) {
                $matrix[$actual][$predicted] = 0;
            }
        }

        $totalTests = 0;
        $totalCorrect = 0;

        foreach ($items as $item) {
            $actual = $this->extractClass($item);
            if ($actual === null || !in_array($actual, self::CLASSES, true)) {
                continue;
            }

            $predResult = $this->predict($item);
            $predicted = $predResult['kelas_prediksi'];

            $matrix[$actual][$predicted]++;
            $totalTests++;

            if ($actual === $predicted) {
                $totalCorrect++;
            }
        }

        if ($totalTests === 0) {
            return [
                'status' => 'empty',
                'message' => 'Tidak ada data uji berlabel yang valid.',
                'accuracy' => 0.0,
                'confusion_matrix' => $matrix,
                'class_metrics' => [],
                'macro_precision' => 0.0,
                'macro_recall' => 0.0,
            ];
        }

        $accuracy = round($totalCorrect / $totalTests, 4);
        $classMetrics = [];
        $precisionSum = 0.0;
        $recallSum = 0.0;

        foreach (self::CLASSES as $c) {
            $tp = $matrix[$c][$c];

            // Total diprediksi kelas c (kolom c)
            $predSum = 0;
            foreach (self::CLASSES as $act) {
                $predSum += $matrix[$act][$c];
            }

            // Total aktual kelas c (baris c)
            $actualSum = 0;
            foreach (self::CLASSES as $pred) {
                $actualSum += $matrix[$c][$pred];
            }

            $precision = ($predSum > 0) ? round($tp / $predSum, 4) : 0.0;
            $recall = ($actualSum > 0) ? round($tp / $actualSum, 4) : 0.0;
            $f1 = ($precision + $recall > 0) ? round((2.0 * $precision * $recall) / ($precision + $recall), 4) : 0.0;

            $classMetrics[$c] = [
                'true_positive' => $tp,
                'actual_count' => $actualSum,
                'predicted_count' => $predSum,
                'precision' => $precision,
                'recall' => $recall,
                'f1_score' => $f1,
            ];

            $precisionSum += $precision;
            $recallSum += $recall;
        }

        $macroPrecision = round($precisionSum / count(self::CLASSES), 4);
        $macroRecall = round($recallSum / count(self::CLASSES), 4);
        $macroF1 = ($macroPrecision + $macroRecall > 0)
            ? round((2.0 * $macroPrecision * $macroRecall) / ($macroPrecision + $macroRecall), 4)
            : 0.0;

        return [
            'status' => 'evaluated',
            'total_test_samples' => $totalTests,
            'total_correct' => $totalCorrect,
            'accuracy' => $accuracy,
            'macro_precision' => $macroPrecision,
            'macro_recall' => $macroRecall,
            'macro_f1_score' => $macroF1,
            'class_metrics' => $classMetrics,
            'confusion_matrix' => $matrix,
        ];
    }

    public function isTrained(): bool
    {
        return $this->isTrained;
    }

    public function getModelParameters(): array
    {
        return $this->model;
    }

    /**
     * Ekstraksi 6 fitur dari model atau array.
     */
    protected function extractFeatures(mixed $item): ?array
    {
        $features = [];

        if ($item instanceof AttendanceSummary) {
            foreach (self::FEATURES as $f) {
                $features[$f] = (float) $item->{$f};
            }
            return $features;
        }

        if (is_array($item)) {
            foreach (self::FEATURES as $f) {
                if (!array_key_exists($f, $item)) {
                    return null;
                }
                $features[$f] = (float) $item[$f];
            }
            return $features;
        }

        return null;
    }

    /**
     * Ekstraksi label kelas_aktual dari model atau array.
     */
    protected function extractClass(mixed $item): ?string
    {
        if ($item instanceof AttendanceSummary) {
            return $item->kelas_aktual;
        }

        if (is_array($item)) {
            return $item['kelas_aktual'] ?? null;
        }

        return null;
    }
}
