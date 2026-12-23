<?php
/**
 * EkkoU PHP Admin — talks to FastAPI at /v1
 */
declare(strict_types=1);

session_start();

define('ADMIN_ROOT', __DIR__);

// FastAPI base (no trailing slash). Override via env or edit here for WAMP.
$apiFromEnv = getenv('EKKOU_API_URL') ?: getenv('NEXT_PUBLIC_API_URL');
define('API_URL', rtrim($apiFromEnv ?: 'http://149.102.159.253/sportsanalyzer/api/v1', '/'));

/**
 * Web path to this admin folder, e.g. /sportsanalyzer/admin
 * Never use filesystem paths (D:/wamp/...) in URLs.
 */
function admin_detect_web_base(): string
{
    $fallback = '/sportsanalyzer/admin';
    $candidates = [
        $_SERVER['SCRIPT_NAME'] ?? '',
        $_SERVER['PHP_SELF'] ?? '',
        $_SERVER['REQUEST_URI'] ?? '',
    ];

    foreach ($candidates as $raw) {
        $path = str_replace('\\', '/', (string) $raw);
        $path = explode('?', $path, 2)[0];
        // Reject Windows drive paths accidentally used as URLs
        if ($path === '' || preg_match('#^[A-Za-z]:/#', $path) || preg_match('#^/[A-Za-z]:/#', $path)) {
            continue;
        }
        if ($path[0] !== '/') {
            continue;
        }
        // Strip trailing file name
        if (preg_match('#\.php$#i', $path)) {
            $path = dirname($path);
        }
        // If URI ends with /users etc (extensionless), strip last segment when it is not "admin"
        $base = rtrim(str_replace('\\', '/', $path), '/');
        if ($base !== '' && !preg_match('#/admin$#', $base)) {
            // e.g. /sportsanalyzer/admin/users → /sportsanalyzer/admin
            if (preg_match('#^(.*?/admin)(?:/|$)#', $base, $m)) {
                $base = $m[1];
            }
        }
        if (preg_match('#/admin$#', $base)) {
            return $base;
        }
    }

    return $fallback;
}

define('ADMIN_WEB', admin_detect_web_base());

function admin_url(string $page = ''): string
{
    $page = ltrim($page, '/');
    if ($page === '') {
        return ADMIN_WEB . '/';
    }
    return ADMIN_WEB . '/' . $page;
}

function admin_redirect(string $page): void
{
    header('Location: ' . admin_url($page));
    exit;
}

// If browser landed on a broken localhost/D:/... URL, bounce to the real one.
$reqPath = str_replace('\\', '/', (string) ($_SERVER['REQUEST_URI'] ?? ''));
$reqPath = explode('?', $reqPath, 2)[0];
if (preg_match('#^/[A-Za-z]:/#', $reqPath)) {
    $leaf = basename($reqPath);
    if ($leaf === '' || $leaf === 'admin') {
        $leaf = 'index.php';
    } elseif (!preg_match('#\.php$#i', $leaf)) {
        $leaf .= '.php';
    }
    $qs = $_SERVER['QUERY_STRING'] ?? '';
    header('Location: ' . admin_url($leaf) . ($qs !== '' ? ('?' . $qs) : ''), true, 302);
    exit;
}

require_once ADMIN_ROOT . '/lib/api.php';
require_once ADMIN_ROOT . '/lib/auth.php';
