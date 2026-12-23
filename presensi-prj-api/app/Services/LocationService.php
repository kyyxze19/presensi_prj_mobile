<?php

namespace App\Services;

class LocationService
{
    /**
     * Radius rata-rata bumi dalam satuan meter.
     */
    public const EARTH_RADIUS_METERS = 6371000;

    /**
     * Menghitung jarak antara dua koordinat GPS menggunakan rumus Haversine.
     *
     * @param float $lat1 Latitude titik 1 (dalam derajat)
     * @param float $lon1 Longitude titik 1 (dalam derajat)
     * @param float $lat2 Latitude titik 2 (dalam derajat)
     * @param float $lon2 Longitude titik 2 (dalam derajat)
     * @return float Jarak dalam meter
     */
    public function calculateDistance(float $lat1, float $lon1, float $lat2, float $lon2): float
    {
        $latFrom = deg2rad($lat1);
        $lonFrom = deg2rad($lon1);
        $latTo = deg2rad($lat2);
        $lonTo = deg2rad($lon2);

        $latDelta = $latTo - $latFrom;
        $lonDelta = $lonTo - $lonFrom;

        $a = sin($latDelta / 2) ** 2 +
            cos($latFrom) * cos($latTo) * (sin($lonDelta / 2) ** 2);

        // Mencegah error presensi float jika $a sedikit melebihi 1.0
        $a = min(1.0, max(0.0, $a));

        $c = 2 * atan2(sqrt($a), sqrt(1 - $a));

        return $c * self::EARTH_RADIUS_METERS;
    }

    /**
     * Memeriksa apakah suatu koordinat berada di dalam radius lokasi tertentu.
     *
     * @param float $userLat
     * @param float $userLon
     * @param float $targetLat
     * @param float $targetLon
     * @param float $radiusMeter
     * @return array [
     *     'jarak_meter' => float,
     *     'dalam_radius' => bool
     * ]
     */
    public function isWithinRadius(float $userLat, float $userLon, float $targetLat, float $targetLon, float $radiusMeter): array
    {
        $distance = $this->calculateDistance($userLat, $userLon, $targetLat, $targetLon);
        $roundedDistance = round($distance, 2);

        return [
            'jarak_meter' => $roundedDistance,
            'dalam_radius' => $roundedDistance <= $radiusMeter,
        ];
    }
}
