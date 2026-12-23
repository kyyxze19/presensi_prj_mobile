<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class ClassificationResult extends Model
{
    use HasFactory;

    protected $table = 'classification_results';

    protected $primaryKey = 'id_classification';

    protected $fillable = [
        'id_summary',
        'kelas_prediksi',
        'probabilitas_tertinggi',
        'skor_log_posterior',
        'metode',
        'model_version',
        'tanggal_klasifikasi',
    ];

    protected function casts(): array
    {
        return [
            'probabilitas_tertinggi' => 'float',
            'skor_log_posterior' => 'array',
            'tanggal_klasifikasi' => 'datetime',
        ];
    }

    public function attendanceSummary(): BelongsTo
    {
        return $this->belongsTo(AttendanceSummary::class, 'id_summary', 'id_summary');
    }
}
