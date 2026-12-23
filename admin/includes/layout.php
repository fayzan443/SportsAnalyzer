<?php
declare(strict_types=1);

function admin_render_header(string $title, string $active, ?int $refreshSeconds = null, string $lede = ''): void
{
    $groups = [
        'Overview' => [
            'dashboard.php' => 'Dashboard',
            'analytics.php' => 'Analytics',
            'reports.php' => 'Score reports',
        ],
        'Operations' => [
            'ai-queue.php' => 'AI Queue',
            'users.php' => 'Users',
            'support.php' => 'Support',
        ],
        'Content' => [
            'library.php' => 'Video library',
            'pricing.php' => 'Pricing',
            'prompts.php' => 'Prompts',
        ],
    ];
    $email = (string) (($_SESSION['admin_user']['email'] ?? null) ?: 'Admin');
    ?>
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <base href="<?= h(admin_url()) ?>">
  <title><?= h($title) ?> · EkkoU Admin</title>
  <link rel="stylesheet" href="<?= h(admin_url('assets/admin.css')) ?>">
  <?php if ($refreshSeconds !== null && $refreshSeconds > 0): ?>
  <meta http-equiv="refresh" content="<?= (int) $refreshSeconds ?>">
  <?php endif; ?>
</head>
<body>
<div class="layout">
  <aside class="sidebar">
    <div class="brand">
      <div class="brand-mark">EkkoU</div>
      <div class="brand-sub">Admin console</div>
    </div>
    <nav class="nav">
      <?php foreach ($groups as $group => $items): ?>
        <div class="nav-group"><?= h($group) ?></div>
        <?php foreach ($items as $href => $label): ?>
          <a href="<?= h(admin_url($href)) ?>" class="<?= $active === $href ? 'active' : '' ?>"><?= h($label) ?></a>
        <?php endforeach; ?>
      <?php endforeach; ?>
    </nav>
    <a class="logout" href="<?= h(admin_url('logout.php')) ?>">Log out · <?= h($email) ?></a>
  </aside>
  <main class="main">
    <div class="page-head">
      <div>
        <h1><?= h($title) ?></h1>
        <?php if ($lede !== ''): ?>
          <p class="lede"><?= h($lede) ?></p>
        <?php endif; ?>
      </div>
      <div class="page-actions">
        <?php if ($refreshSeconds !== null && $refreshSeconds > 0): ?>
          <span class="badge info">Auto-refresh <?= (int) $refreshSeconds ?>s</span>
        <?php endif; ?>
      </div>
    </div>
<?php
}

function admin_render_footer(): void
{
    ?>
  </main>
</div>
</body>
</html>
<?php
}

function admin_badge_status(string $status): string
{
    $s = strtolower($status);
    $class = 'neutral';
    if (in_array($s, ['completed', 'active', 'resolved', 'ready', 'succeeded'], true)) {
        $class = 'ok';
    } elseif (in_array($s, ['failed', 'suspended', 'closed'], true)) {
        $class = 'err';
    } elseif (in_array($s, ['queued', 'processing', 'in_progress', 'open', 'pending'], true)) {
        $class = 'warn';
    }
    return '<span class="badge ' . $class . '">' . h(str_replace('_', ' ', $status)) . '</span>';
}

function admin_score_pill(?float $score): string
{
    if ($score === null) {
        return '<span class="muted">—</span>';
    }
    $class = 'low';
    if ($score >= 70) {
        $class = 'high';
    } elseif ($score >= 45) {
        $class = 'mid';
    }
    return '<span class="score-pill ' . $class . '">' . h((string) (int) round($score)) . '</span>';
}

function admin_format_bytes(int|float $bytes): string
{
    $bytes = (float) $bytes;
    if ($bytes < 1024) {
        return ((int) $bytes) . ' B';
    }
    if ($bytes < 1024 ** 2) {
        return number_format($bytes / 1024, 1) . ' KB';
    }
    if ($bytes < 1024 ** 3) {
        return number_format($bytes / (1024 ** 2), 1) . ' MB';
    }
    return number_format($bytes / (1024 ** 3), 2) . ' GB';
}

function admin_bar_height(int $value, int $max, int $floor = 4): int
{
    if ($max <= 0) {
        return $floor;
    }
    return max($floor, (int) round(($value / $max) * 100));
}
