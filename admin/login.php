<?php
declare(strict_types=1);
require_once __DIR__ . '/config.php';

if (admin_is_logged_in()) {
    admin_redirect('dashboard.php');
}

$error = $_GET['error'] ?? '';
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $email = trim((string) ($_POST['email'] ?? ''));
    $password = (string) ($_POST['password'] ?? '');
    $result = admin_login($email, $password);
    if ($result['ok']) {
        admin_redirect('dashboard.php');
    }
    $error = $result['error'] ?? 'Login failed';
}
?>
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <base href="<?= h(admin_url()) ?>">
  <title>Login · EkkoU Admin</title>
  <link rel="stylesheet" href="<?= h(admin_url('assets/admin.css')) ?>">
</head>
<body>
<div class="login-page">
  <form class="login-box" method="post">
    <h1>EkkoU</h1>
    <p>Admin sign in</p>
    <?php if ($error): ?><div class="alert err"><?= h($error) ?></div><?php endif; ?>
    <label>Email</label>
    <input class="input" type="email" name="email" value="admin@ekkou.com" required>
    <label>Password</label>
    <input class="input" type="password" name="password" required>
    <button class="btn" type="submit" style="width:100%;margin-top:16px;">Sign In</button>
    <p class="muted" style="margin-top:16px;font-size:12px;">API: <?= h(API_URL) ?></p>
  </form>
</div>
</body>
</html>
