<?php
declare(strict_types=1);
require_once __DIR__ . '/config.php';
require_once __DIR__ . '/includes/layout.php';

admin_require_login();

$error = '';
$message = '';
$statusFilter = trim((string) ($_GET['status'] ?? ''));

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $ticketId = (string) ($_POST['ticket_id'] ?? '');
    $newStatus = (string) ($_POST['status'] ?? '');
    if ($ticketId !== '' && $newStatus !== '') {
        $res = api_patch('/admin/support/tickets/' . rawurlencode($ticketId), ['status' => $newStatus]);
        if ($res['ok']) {
            $message = 'Ticket updated.';
        } else {
            $error = $res['error'] ?? 'Update failed';
        }
    }
}

$path = '/admin/support/tickets' . ($statusFilter !== '' ? ('?status=' . rawurlencode($statusFilter)) : '');
$res = api_get($path);
$tickets = $res['ok'] && is_array($res['data']) ? $res['data'] : [];
if (isset($tickets['items']) && is_array($tickets['items'])) {
    $tickets = $tickets['items'];
}

admin_render_header('Support Tickets', 'support.php', null, 'Triage athlete support requests and update ticket status.');
?>
<?php if ($message): ?><div class="alert ok"><?= h($message) ?></div><?php endif; ?>
<?php if ($error): ?><div class="alert err"><?= h($error) ?></div><?php endif; ?>
<?php if (!$res['ok']): ?><div class="alert err"><?= h($res['error'] ?? 'Failed to load tickets') ?></div><?php endif; ?>

<form class="toolbar" method="get">
  <select class="input" style="max-width:220px" name="status" onchange="this.form.submit()">
    <option value="">All statuses</option>
    <?php foreach (['open', 'in_progress', 'resolved', 'closed'] as $s): ?>
      <option value="<?= $s ?>" <?= $statusFilter === $s ? 'selected' : '' ?>><?= h(str_replace('_', ' ', $s)) ?></option>
    <?php endforeach; ?>
  </select>
  <a class="btn soft" href="<?= h(admin_url('support.php')) ?><?= $statusFilter !== '' ? ('?status=' . urlencode($statusFilter)) : '' ?>">Refresh</a>
</form>

<table>
  <thead>
    <tr>
      <th>Subject</th>
      <th>User</th>
      <th>Priority</th>
      <th>Status</th>
      <th>Created</th>
      <th>Actions</th>
    </tr>
  </thead>
  <tbody>
  <?php if (!$tickets): ?>
    <tr><td colspan="6" class="muted" style="text-align:center;padding:24px">No support tickets</td></tr>
  <?php else: foreach ($tickets as $t): ?>
    <tr>
      <td>
        <div style="font-weight:600"><?= h($t['subject'] ?? '') ?></div>
        <div class="muted" style="font-size:13px;margin-top:4px;max-width:360px"><?= h($t['description'] ?? '') ?></div>
      </td>
      <td><?= h($t['user']['email'] ?? '—') ?></td>
      <td><?= admin_badge_status((string) ($t['priority'] ?? 'normal')) ?></td>
      <td><?= admin_badge_status((string) ($t['status'] ?? '')) ?></td>
      <td style="font-size:13px">
        <?php
        $created = $t['created_at'] ?? null;
        echo $created ? h(date('Y-m-d H:i', strtotime((string) $created))) : '—';
        ?>
      </td>
      <td>
        <div style="display:flex;flex-direction:column;gap:6px">
          <?php foreach (['in_progress', 'resolved', 'closed', 'open'] as $s): ?>
            <form method="post">
              <input type="hidden" name="ticket_id" value="<?= h((string) ($t['id'] ?? '')) ?>">
              <input type="hidden" name="status" value="<?= $s ?>">
              <button class="btn soft" type="submit" style="font-size:12px;padding:6px 8px;width:100%"
                <?= (($t['status'] ?? '') === $s) ? 'disabled' : '' ?>><?= h(str_replace('_', ' ', $s)) ?></button>
            </form>
          <?php endforeach; ?>
        </div>
      </td>
    </tr>
  <?php endforeach; endif; ?>
  </tbody>
</table>
<?php admin_render_footer(); ?>
