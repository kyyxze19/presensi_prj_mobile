<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class RoleMiddleware
{
    public function handle(Request $request, Closure $next, string ...$roles): Response
    {
        $user = $request->user();

        if (!$user) {
            return response()->json([
                'message' => 'Unauthenticated.',
            ], 401);
        }

        if ($user->status_user !== 'Aktif') {
            return response()->json([
                'message' => 'Akun Anda tidak aktif. Silakan hubungi admin.',
            ], 403);
        }

        if (!in_array($user->role, $roles, true)) {
            $allowed = implode(', ', $roles);

            return response()->json([
                'message' => "Akses ditolak. Endpoint ini hanya untuk role: {$allowed}.",
            ], 403);
        }

        return $next($request);
    }
}
