<?php
declare(strict_types=1);

function admin_clear_session(): void
{
    unset($_SESSION['access_token'], $_SESSION['refresh_token'], $_SESSION['admin_user']);
}

function admin_is_logged_in(): bool
{
    return !empty($_SESSION['access_token']);
}

function admin_is_admin_user(?array $user): bool
{
    $roles = $user['roles'] ?? [];
    foreach ($roles as $r) {
        if (in_array($r, ['admin', 'super_admin', 'moderator'], true)) {
            return true;
        }
    }
    return false;
}

function admin_require_login(): void
{
    if (!admin_is_logged_in()) {
        admin_redirect('login.php');
    }
    if (empty($_SESSION['admin_user'])) {
        $me = api_get('/users/me');
        if (!$me['ok'] || !admin_is_admin_user($me['data'] ?? null)) {
            admin_clear_session();
            header('Location: ' . admin_url('login.php') . '?error=' . urlencode('Admin access required'));
            exit;
        }
        $_SESSION['admin_user'] = $me['data'];
    }
}

function admin_login(string $email, string $password): array
{
    $res = api_post('/auth/login', ['email' => $email, 'password' => $password], false);
    if (!$res['ok']) {
        return ['ok' => false, 'error' => $res['error'] ?? 'Login failed'];
    }
    $_SESSION['access_token'] = $res['data']['access_token'] ?? '';
    $_SESSION['refresh_token'] = $res['data']['refresh_token'] ?? '';
    $me = api_get('/users/me');
    if (!$me['ok'] || !admin_is_admin_user($me['data'] ?? null)) {
        admin_clear_session();
        return ['ok' => false, 'error' => 'This account does not have admin access.'];
    }
    $_SESSION['admin_user'] = $me['data'];
    return ['ok' => true];
}

function admin_logout(): void
{
    $refresh = $_SESSION['refresh_token'] ?? null;
    if ($refresh) {
        api_post('/auth/logout', ['refresh_token' => $refresh], false);
    }
    admin_clear_session();
}
