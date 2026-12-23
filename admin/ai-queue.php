<?php
declare(strict_types=1);
require_once __DIR__ . '/config.php';
require_once __DIR__ . '/includes/layout.php';

admin_require_login();

$res = api_get('/admin/analyses/queue');
$data = $res['ok'] && is_array($res['data']) ? $res['data'] : ['queue' => [], 'stats' => []];
$queue = $data['queue'] ?? [];
$stats = $data['stats'] ?? [];

admin_render_header('AI Analysis Queue', 'ai-queue.php', 5, 'Live queue of pending and in-progress pose analyses.');
?>
<?php if (!$res['ok']): ?><div class="alert err"><?= h($res['error'] ?? 'Failed to load queue') ?></div><?php endif; ?>
<div class="cards" style="margin-bottom:16px">
  <div class="card">
    <div class="label">Pending</div>
    <div class="value warn"><?= (int) ($stats['pending'] ?? 0) ?></div>
  </div>
  <div class="card">
    <div class="label">Failed (7d)</div>
    <div class="value err"><?= (int) ($stats['failed_last_7d'] ?? 0) ?></div>
  </div>
  <div class="card">
    <div class="label">Avg progress</div>
    <div class="value"><?= (int) ($stats['avg_progress'] ?? 0) ?>%</div>
  </div>
</div>

<table>
  <thead>
    <tr>
      <th>ID</th>
      <th>Mode</th>
      <th>Status</th>
      <th>Progress</th>
      <th>Wait (min)</th>
      <th>Error</th>
    </tr>
  </thead>
  <tbody>
  <?php if (!$queue): ?>
    <tr><td colspan="6" class="muted" style="text-align:center;padding:24px">Queue is empty</td></tr>
  <?php else: foreach ($queue as $a): ?>
    <tr>
      <td class="mono"><?= h(substr((string) ($a['id'] ?? ''), 0, 8)) ?>…</td>
      <td><?= h((string) ($a['mode'] ?? '')) ?></td>
      <td><?= admin_badge_status((string) ($a['status'] ?? '')) ?></td>
      <td><?= (int) ($a['progress'] ?? 0) ?>%</td>
      <td><?= isset($a['wait_minutes']) ? h((string) $a['wait_minutes']) : '—' ?></td>
      <td class="status-bad" style="font-size:13px"><?= h((string) ($a['error_message'] ?? '—')) ?></td>
    </tr>
  <?php endforeach; endif; ?>
  </tbody>
</table>
<p class="muted" style="margin-top:12px;font-size:12px">Auto-refreshes every 5 seconds.</p>
<?php admin_render_footer(); ?>
