<?php
/**
 * WAMP-friendly API gateway: forwards /sportsanalyzer/api/* → http://127.0.0.1:8000/*
 * Streams media (local-download) so phones can progressive-load videos.
 */
declare(strict_types=1);

$upstream = getenv('EKKOU_UPSTREAM') ?: 'http://127.0.0.1:8000';
$prefix = '/sportsanalyzer/api';

$requestUri = $_SERVER['REQUEST_URI'] ?? '/';
$path = parse_url($requestUri, PHP_URL_PATH) ?: '/';
$query = parse_url($requestUri, PHP_URL_QUERY);

if (str_starts_with($path, $prefix)) {
    $path = substr($path, strlen($prefix)) ?: '/';
}
if ($path === '' || $path[0] !== '/') {
    $path = '/' . ltrim($path, '/');
}

$target = rtrim($upstream, '/') . $path;
if ($query) {
    $target .= '?' . $query;
}

$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
$body = file_get_contents('php://input');
if ($body === false) {
    $body = '';
}

function ekkou_authorization_header(): ?string
{
    foreach ([
        'HTTP_AUTHORIZATION',
        'REDIRECT_HTTP_AUTHORIZATION',
        'AUTHORIZATION',
    ] as $key) {
        $value = $_SERVER[$key] ?? null;
        if (is_string($value) && $value !== '') {
            return $value;
        }
    }
    if (function_exists('apache_request_headers')) {
        $reqHeaders = apache_request_headers();
        if (is_array($reqHeaders)) {
            foreach ($reqHeaders as $name => $value) {
                if (strcasecmp((string) $name, 'Authorization') === 0 && is_string($value) && $value !== '') {
                    return $value;
                }
            }
        }
    }
    return null;
}

$headers = [];
foreach ($_SERVER as $key => $value) {
    if (!str_starts_with($key, 'HTTP_')) {
        continue;
    }
    $name = str_replace(' ', '-', ucwords(strtolower(str_replace('_', ' ', substr($key, 5)))));
    if (in_array(strtolower($name), ['host', 'content-length', 'connection', 'expect', 'authorization'], true)) {
        continue;
    }
    if (!is_string($value)) {
        continue;
    }
    $headers[] = $name . ': ' . $value;
}
if (isset($_SERVER['CONTENT_TYPE']) && is_string($_SERVER['CONTENT_TYPE'])) {
    $headers[] = 'Content-Type: ' . $_SERVER['CONTENT_TYPE'];
}

$authorization = ekkou_authorization_header();
if ($authorization !== null) {
    $headers[] = 'Authorization: ' . $authorization;
}

$headers[] = 'Expect:';
$headers[] = 'Connection: close';

$isBodyMethod = in_array($method, ['POST', 'PUT', 'PATCH'], true);
// Stream video/image downloads instead of buffering entire file in PHP memory.
$streamMedia = ($method === 'GET' || $method === 'HEAD') && str_contains($path, '/local-download/');

$ch = curl_init($target);

if ($streamMedia) {
    // Disable output buffering so video chunks reach the phone immediately.
    while (ob_get_level() > 0) {
        ob_end_clean();
    }

    curl_setopt_array($ch, [
        CURLOPT_CUSTOMREQUEST => $method,
        CURLOPT_RETURNTRANSFER => false,
        CURLOPT_HEADER => false,
        CURLOPT_FOLLOWLOCATION => false,
        CURLOPT_CONNECTTIMEOUT => 5,
        CURLOPT_TIMEOUT => 600,
        CURLOPT_HTTP_VERSION => CURL_HTTP_VERSION_1_1,
        CURLOPT_HTTPHEADER => $headers,
        CURLOPT_HEADERFUNCTION => static function ($ch, string $headerLine): int {
            $len = strlen($headerLine);
            if (preg_match('#^HTTP/\S+\s+(\d{3})#i', $headerLine, $m)) {
                http_response_code((int) $m[1]);
                return $len;
            }
            $trim = trim($headerLine);
            if ($trim === '') {
                return $len;
            }
            $lower = strtolower($trim);
            if (str_starts_with($lower, 'transfer-encoding:') ||
                str_starts_with($lower, 'connection:')) {
                return $len;
            }
            header($trim, false);
            return $len;
        },
        CURLOPT_WRITEFUNCTION => static function ($ch, string $data): int {
            echo $data;
            flush();
            return strlen($data);
        },
    ]);

    $ok = curl_exec($ch);
    if ($ok === false) {
        http_response_code(502);
        header('Content-Type: application/json');
        echo json_encode([
            'detail' => 'API gateway cannot stream media from FastAPI.',
            'curl_error' => curl_error($ch),
        ]);
    }
    curl_close($ch);
    exit;
}

curl_setopt_array($ch, [
    CURLOPT_CUSTOMREQUEST => $method,
    CURLOPT_RETURNTRANSFER => true,
    CURLOPT_HEADER => true,
    CURLOPT_FOLLOWLOCATION => false,
    CURLOPT_CONNECTTIMEOUT => 5,
    CURLOPT_TIMEOUT => 120,
    CURLOPT_HTTP_VERSION => CURL_HTTP_VERSION_1_1,
    CURLOPT_HTTPHEADER => $headers,
    CURLOPT_POSTFIELDS => $isBodyMethod ? $body : null,
]);

$response = curl_exec($ch);
if ($response === false) {
    http_response_code(502);
    header('Content-Type: application/json');
    echo json_encode([
        'detail' => 'API gateway cannot reach FastAPI at ' . $upstream . '. Start the API on the VPS (START-API-HERE.cmd).',
        'upstream' => $upstream,
        'curl_error' => curl_error($ch),
    ]);
    curl_close($ch);
    exit;
}

$status = curl_getinfo($ch, CURLINFO_HTTP_CODE);
$headerSize = curl_getinfo($ch, CURLINFO_HEADER_SIZE);
curl_close($ch);

$rawHeaders = substr($response, 0, $headerSize);
$rawBody = substr($response, $headerSize);

http_response_code($status > 0 ? $status : 502);

foreach (explode("\r\n", $rawHeaders) as $line) {
    if ($line === '' || str_starts_with(strtoupper($line), 'HTTP/')) {
        continue;
    }
    $lower = strtolower($line);
    if (str_starts_with($lower, 'transfer-encoding:') ||
        str_starts_with($lower, 'connection:') ||
        str_starts_with($lower, 'content-length:')) {
        continue;
    }
    header($line, false);
}

echo $rawBody;
