<?php
declare(strict_types=1);
require_once __DIR__ . '/config.php';
require_once __DIR__ . '/includes/layout.php';

admin_require_login();

$res = api_get('/admin/dashboard');
$stats = $res['ok'] && is_array($res['data']) ? $res['data'] : [];

admin_render_header(
    'Dashboard',
    'dashboard.php',
    null,
    'Live snapshot of users, analyses, revenue, and ops health.'
);
?>
<?php if (!$res['ok']): ?>
  <div class="alert err"><?= h($res['error'] ?? 'Failed to load dashboard') ?></div>
<?php endif; ?>

<div class="cards">
  <div class="card">
    <div class="label">Total users</div>
    <div class="value volt"><?= (int) ($stats['total_users'] ?? 0) ?></div>
    <div class="hint">+<?= (int) ($stats['new_users_7d'] ?? 0) ?> last 7 days</div>
  </div>
  <div class="card">
    <div class="label">Active subscriptions</div>
    <div class="value ok"><?= (int) ($stats['active_subscriptions'] ?? 0) ?></div>
  </div>
  <div class="card">
    <div class="label">AI analyses</div>
    <div class="value info"><?= (int) ($stats['total_analyses'] ?? 0) ?></div>
    <div class="hint"><?= (int) ($stats['completed_analyses_7d'] ?? 0) ?> completed · 7d</div>
  </div>
  <div class="card">
    <div class="label">Avg Ekko score</div>
    <div class="value"><?= number_format((float) ($stats['avg_overall_score'] ?? 0), 1) ?></div>
    <div class="hint"><?= (int) ($stats['total_reports'] ?? 0) ?> coaching reports</div>
  </div>
  <div class="card">
    <div class="label">Revenue</div>
    <div class="value">$<?= number_format(((int) ($stats['revenue_cents'] ?? 0)) / 100, 2) ?></div>
  </div>
  <div class="card">
    <div class="label">Disk storage</div>
    <div class="value"><?php
      $bytes = (float) ($stats['storage_bytes'] ?? (($stats['storage_usage_gb'] ?? 0) * (1024 ** 3)));
      echo h(admin_format_bytes($bytes));
    ?></div>
    <div class="hint">
      <?= (int) ($stats['user_video_count'] ?? 0) ?> user ·
      <?= (int) ($stats['comparison_video_count'] ?? 0) ?> refs ·
      <?= (int) ($stats['pro_video_count'] ?? 0) ?> pro
    </div>
  </div>
</div>

<div class="cards">
  <div class="card">
    <div class="label">Queue pending</div>
    <div class="value warn"><?= (int) ($stats['pending_analyses'] ?? 0) ?></div>
  </div>
  <div class="card">
    <div class="label">Failed (7d)</div>
    <div class="value err"><?= (int) ($stats['failed_analyses_7d'] ?? 0) ?></div>
  </div>
  <div class="card">
    <div class="label">Open tickets</div>
    <div class="value"><?= (int) ($stats['open_tickets'] ?? 0) ?></div>
  </div>
</div>

<div class="panel">
  <h2>Quick links</h2>
  <div class="quick-links">
    <a class="quick-link" href="<?= h(admin_url('ai-queue.php')) ?>">
      <strong>AI Queue</strong>
      <span>Watch pending and failed jobs</span>
    </a>
    <a class="quick-link" href="<?= h(admin_url('analytics.php')) ?>">
      <strong>Analytics</strong>
      <span>Charts: funnel, volume, sports — not individual reports</span>
    </a>
    <a class="quick-link" href="<?= h(admin_url('reports.php')) ?>">
      <strong>Score reports</strong>
      <span>Row-by-row coaching scores per athlete</span>
    </a>
    <a class="quick-link" href="<?= h(admin_url('support.php')) ?>">
      <strong>Support</strong>
      <span>Triage open athlete tickets</span>
    </a>
    <a class="quick-link" href="<?= h(admin_url('library.php')) ?>">
      <strong>Video library</strong>
      <span>Upload pro reference clips</span>
    </a>
    <a class="quick-link" href="<?= h(admin_url('users.php')) ?>">
      <strong>Users</strong>
      <span>Search, suspend, unsuspend</span>
    </a>
  </div>
</div>
<?php admin_render_footer(); ?>
