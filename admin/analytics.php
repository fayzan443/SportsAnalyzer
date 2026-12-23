<?php
declare(strict_types=1);
require_once __DIR__ . '/config.php';
require_once __DIR__ . '/includes/layout.php';

admin_require_login();

$funnelRes = api_get('/admin/analytics/funnel');
$overviewRes = api_get('/admin/analytics/overview');
$funnel = $funnelRes['ok'] && is_array($funnelRes['data']) ? $funnelRes['data'] : null;
$overview = $overviewRes['ok'] && is_array($overviewRes['data']) ? $overviewRes['data'] : null;

admin_render_header(
    'Analytics',
    'analytics.php',
    null,
    'High-level trends only (funnel, volume, sports). For each athlete’s scores, open Score reports.'
);

$series = is_array($overview['analyses_daily'] ?? null) ? $overview['analyses_daily'] : [];
$maxDay = 1;
foreach ($series as $row) {
    $maxDay = max($maxDay, (int) ($row['total'] ?? 0));
}
$sports = is_array($overview['top_sports'] ?? null) ? $overview['top_sports'] : [];
$skills = is_array($overview['top_skills'] ?? null) ? $overview['top_skills'] : [];
$maxSport = 1;
foreach ($sports as $s) {
    $maxSport = max($maxSport, (int) ($s['count'] ?? 0));
}
$maxSkill = 1;
foreach ($skills as $s) {
    $maxSkill = max($maxSkill, (int) ($s['count'] ?? 0));
}
$buckets = is_array($overview['score_buckets'] ?? null) ? $overview['score_buckets'] : [];
$failures = is_array($overview['recent_failures'] ?? null) ? $overview['recent_failures'] : [];
$byMode = is_array($overview['by_mode'] ?? null) ? $overview['by_mode'] : [];
$tickets = is_array($overview['tickets_by_status'] ?? null) ? $overview['tickets_by_status'] : [];
$storage = is_array($overview['storage'] ?? null) ? $overview['storage'] : [];
?>
<?php if (!$funnel && !$overview): ?>
  <div class="alert err"><?= h($funnelRes['error'] ?? $overviewRes['error'] ?? 'Failed to load analytics') ?></div>
<?php endif; ?>

<?php if ($overview): ?>
<div class="cards">
  <div class="card">
    <div class="label">Reports</div>
    <div class="value volt"><?= (int) ($overview['total_reports'] ?? 0) ?></div>
  </div>
  <div class="card">
    <div class="label">Completed</div>
    <div class="value ok"><?= (int) ($overview['completed_analyses'] ?? 0) ?></div>
  </div>
  <div class="card">
    <div class="label">Failed</div>
    <div class="value err"><?= (int) ($overview['failed_analyses'] ?? 0) ?></div>
  </div>
  <div class="card">
    <div class="label">In flight</div>
    <div class="value warn"><?= (int) ($overview['queued_analyses'] ?? 0) + (int) ($overview['processing_analyses'] ?? 0) ?></div>
    <div class="hint">Queued <?= (int) ($overview['queued_analyses'] ?? 0) ?> · Processing <?= (int) ($overview['processing_analyses'] ?? 0) ?></div>
  </div>
  <div class="card">
    <div class="label">Avg score</div>
    <div class="value"><?= number_format((float) ($overview['avg_overall_score'] ?? 0), 1) ?></div>
    <div class="hint">Median <?= number_format((float) ($overview['median_overall_score'] ?? 0), 1) ?></div>
  </div>
  <div class="card">
    <div class="label">Storage</div>
    <div class="value"><?= number_format((float) ($storage['total_gb'] ?? 0), 2) ?> GB</div>
    <div class="hint">User <?= number_format((float) ($storage['user_videos_gb'] ?? 0), 2) ?> · Ref <?= number_format((float) ($storage['comparison_videos_gb'] ?? 0), 2) ?></div>
  </div>
</div>
<?php endif; ?>

<div class="grid-2">
  <div class="panel">
    <h2>User funnel</h2>
    <?php if (!$funnel): ?>
      <div class="alert err"><?= h($funnelRes['error'] ?? 'Funnel unavailable') ?></div>
    <?php else:
      $reg = max(1, (int) ($funnel['registered'] ?? 0));
      $steps = [
        ['Registered', (int) ($funnel['registered'] ?? 0)],
        ['Verified', (int) ($funnel['email_verified'] ?? 0)],
        ['First analysis', (int) ($funnel['completed_analysis'] ?? 0)],
        ['Subscribers', (int) ($funnel['active_subscribers'] ?? 0)],
      ];
      ?>
      <div class="funnel">
        <?php foreach ($steps as [$label, $count]):
          $pct = min(100, (int) round($count / $reg * 100));
          ?>
          <div class="funnel-step">
            <div><?= h($label) ?></div>
            <div class="funnel-track">
              <div class="funnel-fill" style="width:<?= $pct ?>%"><?= $count ?></div>
            </div>
            <div class="muted"><?= $pct ?>%</div>
          </div>
        <?php endforeach; ?>
      </div>
      <p class="muted" style="margin:14px 0 0;font-size:13px">
        Verify <?= h((string) ($funnel['conversion_rates']['verify_rate'] ?? '0')) ?>% ·
        Analysis <?= h((string) ($funnel['conversion_rates']['analysis_rate'] ?? '0')) ?>% ·
        Subscribe <?= h((string) ($funnel['conversion_rates']['subscribe_rate'] ?? '0')) ?>%
      </p>
    <?php endif; ?>
  </div>

  <div class="panel">
    <h2>Score distribution</h2>
    <?php if (!$buckets): ?>
      <p class="muted">No scored reports yet.</p>
    <?php else:
      $maxBucket = max(1, ...array_map('intval', array_values($buckets)));
      foreach ($buckets as $label => $count):
        $w = (int) round(((int) $count / $maxBucket) * 100);
        ?>
        <div class="hbar">
          <div><?= h((string) $label) ?></div>
          <div class="hbar-track"><div class="hbar-fill" style="width:<?= $w ?>%"></div></div>
          <div class="muted"><?= (int) $count ?></div>
        </div>
      <?php endforeach; endif; ?>

    <?php if ($byMode): ?>
      <h3 style="margin-top:18px">Mode mix</h3>
      <?php foreach ($byMode as $mode => $count): ?>
        <div class="hbar">
          <div><?= h((string) $mode) ?></div>
          <div class="hbar-track"><div class="hbar-fill" style="width:<?= min(100, (int) $count * 8) ?>%"></div></div>
          <div class="muted"><?= (int) $count ?></div>
        </div>
      <?php endforeach; ?>
    <?php endif; ?>
  </div>
</div>

<div class="panel">
  <h2>Analyses · last 14 days</h2>
  <?php if (!$series): ?>
    <p class="muted">No recent analysis activity.</p>
  <?php else: ?>
    <div class="bar-chart">
      <?php foreach ($series as $row):
        $total = (int) ($row['total'] ?? 0);
        $ok = (int) ($row['completed'] ?? 0);
        $fail = (int) ($row['failed'] ?? 0);
        $other = max(0, $total - $ok - $fail);
        $date = (string) ($row['date'] ?? '');
        $label = $date !== '' ? date('m/d', strtotime($date)) : '';
        ?>
        <div class="bar-col" title="<?= h($date . ' · total ' . $total) ?>">
          <div class="bar-stack">
            <?php if ($fail > 0): ?><div class="bar err" style="height:<?= admin_bar_height($fail, $maxDay) ?>%"></div><?php endif; ?>
            <?php if ($other > 0): ?><div class="bar neutral" style="height:<?= admin_bar_height($other, $maxDay) ?>%"></div><?php endif; ?>
            <?php if ($ok > 0 || $total === 0): ?><div class="bar ok" style="height:<?= admin_bar_height($ok, $maxDay) ?>%"></div><?php endif; ?>
          </div>
          <div class="bar-label"><?= h($label) ?></div>
        </div>
      <?php endforeach; ?>
    </div>
    <p class="muted" style="margin:10px 0 0;font-size:12px">Green = completed · Red = failed · Gray = other statuses</p>
  <?php endif; ?>
</div>

<div class="grid-2">
  <div class="panel">
    <h2>Top sports</h2>
    <?php if (!$sports): ?>
      <p class="muted">No sport usage yet.</p>
    <?php else: foreach ($sports as $s):
      $w = (int) round(((int) ($s['count'] ?? 0) / $maxSport) * 100);
      ?>
      <div class="hbar">
        <div><?= h((string) ($s['name'] ?? '')) ?></div>
        <div class="hbar-track"><div class="hbar-fill" style="width:<?= $w ?>%"></div></div>
        <div class="muted"><?= (int) ($s['count'] ?? 0) ?></div>
      </div>
    <?php endforeach; endif; ?>
  </div>
  <div class="panel">
    <h2>Top skills</h2>
    <?php if (!$skills): ?>
      <p class="muted">No skill usage yet.</p>
    <?php else: foreach ($skills as $s):
      $w = (int) round(((int) ($s['count'] ?? 0) / $maxSkill) * 100);
      ?>
      <div class="hbar">
        <div><?= h((string) ($s['name'] ?? '')) ?></div>
        <div class="hbar-track"><div class="hbar-fill" style="width:<?= $w ?>%"></div></div>
        <div class="muted"><?= (int) ($s['count'] ?? 0) ?></div>
      </div>
    <?php endforeach; endif; ?>
  </div>
</div>

<div class="grid-2">
  <div class="panel">
    <h2>Support tickets</h2>
    <?php if (!$tickets): ?>
      <p class="muted">No tickets yet.</p>
    <?php else: foreach ($tickets as $status => $count): ?>
      <div class="hbar">
        <div><?= admin_badge_status((string) $status) ?></div>
        <div class="hbar-track"><div class="hbar-fill" style="width:<?= min(100, (int) $count * 10) ?>%"></div></div>
        <div class="muted"><?= (int) $count ?></div>
      </div>
    <?php endforeach; endif; ?>
  </div>
  <div class="panel">
    <h2>Recent failures</h2>
    <?php if (!$failures): ?>
      <p class="muted">No failed analyses recorded.</p>
    <?php else: ?>
      <table>
        <thead>
          <tr><th>When</th><th>Mode</th><th>Error</th></tr>
        </thead>
        <tbody>
        <?php foreach ($failures as $f): ?>
          <tr>
            <td style="white-space:nowrap;font-size:12px">
              <?php
              $created = $f['created_at'] ?? null;
              echo $created ? h(date('Y-m-d H:i', strtotime((string) $created))) : '—';
              ?>
            </td>
            <td><?= h((string) ($f['mode'] ?? '')) ?></td>
            <td class="status-bad" style="font-size:12px"><?= h((string) ($f['error_message'] ?? '—')) ?></td>
          </tr>
        <?php endforeach; ?>
        </tbody>
      </table>
    <?php endif; ?>
  </div>
</div>
<?php admin_render_footer(); ?>
