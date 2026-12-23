<?php

namespace Tests\Unit;

use App\Services\GaussianNaiveBayesService;
use InvalidArgumentException;
use Tests\TestCase;

class GaussianNaiveBayesServiceTest extends TestCase
{
    protected GaussianNaiveBayesService $service;

    protected function setUp(): void
    {
        parent::setUp();
        $this->service = new GaussianNaiveBayesService();
    }

    public function test_json_model_parameters_can_be_loaded_and_match_expected_schema(): void
    {
        $model = $this->service->loadModel();

        $this->assertSame('Gaussian Naive Bayes', $model['model_name']);
        $this->assertSame('prototype-1.0', $model['model_version']);
        $this->assertSame([
            'Jumlah Kehadiran',
            'Jumlah Izin',
            'Jumlah Sakit',
            'Hari Kerja Terverifikasi',
            'Persentase Kehadiran',
        ], $model['feature_order']);
        $this->assertSame([
            'Cukup Disiplin',
            'Disiplin',
            'Tidak Disiplin',
        ], $model['classes']);
        $this->assertCount(3, $model['class_prior']);
        $this->assertCount(3, $model['theta']);
        $this->assertCount(3, $model['var']);
    }

    public function test_prediction_returns_one_of_three_valid_classes_and_matches_python_gaussian_nb_formula(): void
    {
        $model = $this->service->loadModel();

        // Kasus 1: Observasi tepat pada centroid kelas "Tidak Disiplin"
        $inputTidakDisiplin = [
            'Jumlah Kehadiran' => 20,
            'Jumlah Izin' => 0,
            'Jumlah Sakit' => 1,
            'Hari Kerja Terverifikasi' => 24,
            'Persentase Kehadiran' => 83.33333333333333,
        ];

        $result1 = $this->service->predict($inputTidakDisiplin, $model);
        $this->assertContains($result1['kelas_prediksi'], $model['classes']);
        $this->assertSame('Tidak Disiplin', $result1['kelas_prediksi']);
        $this->assertSame('prototype-1.0', $result1['model_version']);
        $this->assertCount(3, $result1['skor_log_posterior']);

        // Verifikasi kesesuaian matematis eksak terhadap output Python GaussianNB
        $pythonExpected1 = [
            'Cukup Disiplin' => -10.694239609173142,
            'Disiplin' => -10.62436618917779,
            'Tidak Disiplin' => 29.201424164538793,
        ];
        foreach ($pythonExpected1 as $class => $expectedScore) {
            $this->assertEqualsWithDelta($expectedScore, $result1['skor_log_posterior'][$class], 1e-9);
        }

        // Kasus 2: Observasi karyawan hadir dengan izin = 1 (pada kelas Cukup Disiplin var izin sangat kecil sehingga Disiplin menang)
        $inputDisiplin = [
            'Jumlah Kehadiran' => 24,
            'Jumlah Izin' => 1,
            'Jumlah Sakit' => 0,
            'Hari Kerja Terverifikasi' => 25,
            'Persentase Kehadiran' => 96.0,
        ];

        $result2 = $this->service->predict($inputDisiplin, $model);
        $this->assertSame('Disiplin', $result2['kelas_prediksi']);

        $pythonExpected2 = [
            'Cukup Disiplin' => -2562838.2450142126,
            'Disiplin' => -9.953858900956257,
            'Tidak Disiplin' => -459886667.186021,
        ];
        foreach ($pythonExpected2 as $class => $expectedScore) {
            $this->assertEqualsWithDelta($expectedScore, $result2['skor_log_posterior'][$class], 1e-6);
        }

        // Kasus 3: Observasi tepat pada centroid kelas "Cukup Disiplin"
        $inputCukup = [
            'Jumlah Kehadiran' => 23.333333333333332,
            'Jumlah Izin' => 0,
            'Jumlah Sakit' => 0.3333333333333333,
            'Hari Kerja Terverifikasi' => 24.333333333333332,
            'Persentase Kehadiran' => 95.76811594202898,
        ];

        $result3 = $this->service->predict($inputCukup, $model);
        $this->assertSame('Cukup Disiplin', $result3['kelas_prediksi']);

        $pythonExpected3 = [
            'Cukup Disiplin' => -1.5870233019192694,
            'Disiplin' => -9.1831352803677,
            'Tidak Disiplin' => -426175225.83343655,
        ];
        foreach ($pythonExpected3 as $class => $expectedScore) {
            $this->assertEqualsWithDelta($expectedScore, $result3['skor_log_posterior'][$class], 1e-6);
        }

        // Verifikasi paritas probabilitas posterior (Log-Sum-Exp) terhadap Python
        $this->assertEqualsWithDelta(0.99949785, $result3['probabilitas_posterior']['Cukup Disiplin'], 1e-6);
        $this->assertEqualsWithDelta(0.00050215, $result3['probabilitas_posterior']['Disiplin'], 1e-6);
        $this->assertEqualsWithDelta(0.0, $result3['probabilitas_posterior']['Tidak Disiplin'], 1e-6);

        // Kasus 4: Kehadiran 26/26 (100%, izin=0, sakit=0) — verifikasi paritas log & probabilitas posterior terhadap Python
        $inputSempurna = [
            'Jumlah Kehadiran' => 26,
            'Jumlah Izin' => 0,
            'Jumlah Sakit' => 0,
            'Hari Kerja Terverifikasi' => 26,
            'Persentase Kehadiran' => 100.0,
        ];
        $result4 = $this->service->predict($inputSempurna, $model);
        $this->assertSame('Cukup Disiplin', $result4['kelas_prediksi']);
        $this->assertEqualsWithDelta(-5.33931263191278, $result4['skor_log_posterior']['Cukup Disiplin'], 1e-6);
        $this->assertEqualsWithDelta(-8.886621187158442, $result4['skor_log_posterior']['Disiplin'], 1e-6);
        $this->assertEqualsWithDelta(-816975160.8515667, $result4['skor_log_posterior']['Tidak Disiplin'], 1e-3);
        $this->assertEqualsWithDelta(0.97200428, $result4['probabilitas_posterior']['Cukup Disiplin'], 1e-6);
        $this->assertEqualsWithDelta(0.02799572, $result4['probabilitas_posterior']['Disiplin'], 1e-6);
        $this->assertEqualsWithDelta(0.0, $result4['probabilitas_posterior']['Tidak Disiplin'], 1e-6);
    }

    public function test_feature_order_is_respected_regardless_of_associative_array_key_order(): void
    {
        $model = $this->service->loadModel();

        $ordered = [
            'Jumlah Kehadiran' => 24,
            'Jumlah Izin' => 1,
            'Jumlah Sakit' => 0,
            'Hari Kerja Terverifikasi' => 25,
            'Persentase Kehadiran' => 96.0,
        ];

        $shuffled = [
            'Persentase Kehadiran' => 96.0,
            'Jumlah Sakit' => 0,
            'Jumlah Kehadiran' => 24,
            'Hari Kerja Terverifikasi' => 25,
            'Jumlah Izin' => 1,
        ];

        $resOrdered = $this->service->predict($ordered, $model);
        $resShuffled = $this->service->predict($shuffled, $model);

        $this->assertSame($resOrdered['kelas_prediksi'], $resShuffled['kelas_prediksi']);
        foreach ($model['classes'] as $class) {
            $this->assertEqualsWithDelta(
                $resOrdered['skor_log_posterior'][$class],
                $resShuffled['skor_log_posterior'][$class],
                1e-12
            );
        }
    }

    public function test_null_or_missing_features_are_rejected_and_not_coerced_to_zero(): void
    {
        $this->expectException(InvalidArgumentException::class);
        $this->expectExceptionMessage('Jumlah Izin');

        $this->service->predict([
            'Jumlah Kehadiran' => 24,
            'Jumlah Izin' => null,
            'Jumlah Sakit' => 0,
            'Hari Kerja Terverifikasi' => 25,
            'Persentase Kehadiran' => 96.0,
        ]);
    }

    public function test_missing_feature_key_is_rejected(): void
    {
        $this->expectException(InvalidArgumentException::class);
        $this->expectExceptionMessage('Persentase Kehadiran');

        $this->service->predict([
            'Jumlah Kehadiran' => 24,
            'Jumlah Izin' => 0,
            'Jumlah Sakit' => 0,
            'Hari Kerja Terverifikasi' => 25,
        ]);
    }
}
