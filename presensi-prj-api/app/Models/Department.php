<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Department extends Model
{
    use HasFactory;

    protected $table = 'departments';

    protected $primaryKey = 'id_department';

    protected $fillable = [
        'kode_departemen',
        'nama_departemen',
        'deskripsi',
        'status_departemen',
    ];

    public function employees(): HasMany
    {
        return $this->hasMany(Employee::class, 'id_department', 'id_department');
    }

    public function holidays(): HasMany
    {
        return $this->hasMany(Holiday::class, 'id_department', 'id_department');
    }

    public function scopeActive($query)
    {
        return $query->where('status_departemen', 'Aktif');
    }
}
