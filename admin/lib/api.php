<?php
declare(strict_types=1);

function api_request(string $method, string $path, $body = null, bool $auth = true): array
{
    $url = API_URL . $path;
    $headers = ['Accept: application/json'];
    $ch = curl_init($url);
    $opts = [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_CUSTOMREQUEST => strtoupper($method),
        CURLOPT_TIMEOUT => 60,
    ];

    if ($auth) {
        $token = $_SESSION['access_token'] ?? null;
        if ($token) {
            $headers[] = 'Authorization: Bearer ' . $token;
        }
    }

    if ($body !== null) {
        if (is_array($body) || is_object($body)) {
            $headers[] = 'Content-Type: application/json';
            $opts[CURLOPT_POSTFIELDS] = json_encode($body);
        } else {
            $opts[CURLOPT_POSTFIELDS] = $body;
        }
    }

    $opts[CURLOPT_HTTPHEADER] = $headers;
    curl_setopt_array($ch, $opts);
    $raw = curl_exec($ch);
    $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
    $err = curl_error($ch);
    curl_close($ch);

    if ($raw === false) {
        return ['ok' => false, 'status' => 0, 'data' => null, 'error' => $err ?: 'API unreachable. Is FastAPI running on port 8000?'];
    }

    $data = json_decode($raw, true);
    if ($code === 401 && $auth && !empty($_SESSION['refresh_token'])) {
        if (api_try_refresh()) {
            return api_request($method, $path, $body, true);
        }
        admin_clear_session();
    }

    $error = null;
    if ($code < 200 || $code >= 300) {
        if (is_array($data)) {
            $detail = $data['detail'] ?? $data['error'] ?? null;
            if (is_array($detail)) {
                $error = json_encode($detail);
            } else {
                $error = (string) ($detail ?? ('HTTP ' . $code));
            }
        } else {
            $error = 'HTTP ' . $code;
        }
    }

    return ['ok' => $code >= 200 && $code < 300, 'status' => $code, 'data' => $data, 'error' => $error, 'raw' => $raw];
}

function api_try_refresh(): bool
{
    $refresh = $_SESSION['refresh_token'] ?? null;
    if (!$refresh) {
        return false;
    }
    $res = api_request('POST', '/auth/refresh', ['refresh_token' => $refresh], false);
    if (!$res['ok'] || empty($res['data']['access_token'])) {
        return false;
    }
    $_SESSION['access_token'] = $res['data']['access_token'];
    $_SESSION['refresh_token'] = $res['data']['refresh_token'] ?? $refresh;
    return true;
}

function api_get(string $path, bool $auth = true): array
{
    return api_request('GET', $path, null, $auth);
}

function api_post(string $path, array $body, bool $auth = true): array
{
    return api_request('POST', $path, $body, $auth);
}

function api_patch(string $path, array $body, bool $auth = true): array
{
    return api_request('PATCH', $path, $body, $auth);
}

function h(?string $s): string
{
    return htmlspecialchars((string) $s, ENT_QUOTES, 'UTF-8');
}
