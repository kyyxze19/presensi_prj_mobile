<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Position extends Model
{
    use HasFactory;

    protected $table = 'positions';

    protected $primaryKey = 'id_position';

    protected $fillable = [
        'kode_jabatan',
        'nama_jabatan',
        'level_jabatan',
        'deskripsi',
        'status_jabatan',
    ];

    public function employees(): HasMany
    {
        return $this->hasMany(Employee::class, 'id_position', 'id_position');
    }

    public function scopeActive($query)
    {
        return $query->where('status_jabatan', 'Aktif');
    }
}
