<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Holiday extends Model
{
    use HasFactory;

    protected $table = 'holidays';

    protected $primaryKey = 'id_holiday';

    protected $fillable = [
        'tanggal',
        'nama_libur',
        'jenis_libur',
        'berlaku_untuk',
        'id_department',
        'status_libur',
        'keterangan',
    ];

    protected function casts(): array
    {
        return [
            'tanggal' => 'date:Y-m-d',
        ];
    }

    public function department(): BelongsTo
    {
        return $this->belongsTo(Department::class, 'id_department', 'id_department');
    }

    public function scopeActive($query)
    {
        return $query->where('status_libur', 'Aktif');
    }
}
