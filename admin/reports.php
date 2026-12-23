<?php
declare(strict_types=1);
require_once __DIR__ . '/config.php';
require_once __DIR__ . '/includes/layout.php';

admin_require_login();

$page = max(1, (int) ($_GET['page'] ?? 1));
$res = api_get('/admin/analytics/reports?page=' . $page);
$data = $res['ok'] && is_array($res['data']) ? $res['data'] : [];
$items = is_array($data['items'] ?? null) ? $data['items'] : [];
$total = (int) ($data['total'] ?? 0);
$pageSize = (int) ($data['page_size'] ?? 30);
$totalPages = max(1, (int) ceil($total / max(1, $pageSize)));

admin_render_header(
    'Score reports',
    'reports.php',
    null,
    'Each row is one finished coaching report. For charts and trends, use Analytics.'
);
?>
<?php if (!$res['ok']): ?>
  <div class="alert err"><?= h($res['error'] ?? 'Failed to load reports') ?></div>
<?php endif; ?>

<div class="toolbar">
  <span class="badge neutral"><?= $total ?> reports</span>
  <a class="btn soft" href="<?= h(admin_url('analytics.php')) ?>">Open analytics</a>
</div>

<div class="table-wrap">
<table class="compact">
  <thead>
    <tr>
      <th>Created</th>
      <th>Athlete</th>
      <th>Sport / Skill</th>
      <th>Score</th>
      <th>Sim</th>
      <th>Tech</th>
    </tr>
  </thead>
  <tbody>
  <?php if (!$items): ?>
    <tr><td colspan="6" class="muted" style="text-align:center;padding:28px">No coaching reports yet</td></tr>
  <?php else: foreach ($items as $r): ?>
    <tr>
      <td style="white-space:nowrap">
        <?php
        $created = $r['created_at'] ?? null;
        echo $created ? h(date('Y-m-d H:i', strtotime((string) $created))) : '—';
        ?>
      </td>
      <td>
        <div style="font-weight:600"><?= h((string) ($r['user_name'] ?? '—')) ?></div>
        <div class="muted" style="font-size:11px"><?= h((string) ($r['user_email'] ?? '')) ?></div>
      </td>
      <td>
        <div><?= h((string) ($r['sport'] ?? '—')) ?></div>
        <div class="muted" style="font-size:11px"><?= h((string) ($r['skill'] ?? '')) ?> · <?= h((string) ($r['mode'] ?? '')) ?></div>
      </td>
      <td><?= admin_score_pill(isset($r['overall_score']) ? (float) $r['overall_score'] : null) ?></td>
      <td><?= admin_score_pill(isset($r['similarity_score']) ? (float) $r['similarity_score'] : null) ?></td>
      <td><?= admin_score_pill(isset($r['technique_score']) ? (float) $r['technique_score'] : null) ?></td>
    </tr>
  <?php endforeach; endif; ?>
  </tbody>
</table>
</div>

<?php if ($totalPages > 1): ?>
  <div class="toolbar" style="margin-top:16px">
    <?php if ($page > 1): ?>
      <a class="btn soft" href="<?= h(admin_url('reports.php?page=' . ($page - 1))) ?>">Previous</a>
    <?php endif; ?>
    <span class="muted">Page <?= $page ?> of <?= $totalPages ?></span>
    <?php if ($page < $totalPages): ?>
      <a class="btn soft" href="<?= h(admin_url('reports.php?page=' . ($page + 1))) ?>">Next</a>
    <?php endif; ?>
  </div>
<?php endif; ?>
<?php admin_render_footer(); ?>
