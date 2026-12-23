<?php
declare(strict_types=1);
require_once __DIR__ . '/config.php';
require_once __DIR__ . '/includes/layout.php';

admin_require_login();

$message = '';
$error = '';

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $userId = (string) ($_POST['user_id'] ?? '');
    $action = (string) ($_POST['action'] ?? '');
    if ($userId !== '' && in_array($action, ['suspend', 'unsuspend'], true)) {
        $res = api_request('PATCH', '/admin/users/' . rawurlencode($userId) . '/' . $action, null, true);
        if ($res['ok']) {
            $message = $action === 'suspend' ? 'User suspended.' : 'User unsuspended.';
        } else {
            $error = $res['error'] ?? 'Action failed';
        }
    }
}

$search = trim((string) ($_GET['search'] ?? ''));
$path = '/admin/users' . ($search !== '' ? ('?search=' . rawurlencode($search)) : '');
$res = api_get($path);
$users = $res['ok'] && is_array($res['data']) ? $res['data'] : [];
if (isset($users['items']) && is_array($users['items'])) {
    $users = $users['items'];
}

admin_render_header('User Management', 'users.php', null, 'Search athletes and suspend accounts that abuse the platform.');
?>
<?php if ($message): ?><div class="alert ok"><?= h($message) ?></div><?php endif; ?>
<?php if ($error): ?><div class="alert err"><?= h($error) ?></div><?php endif; ?>
<?php if (!$res['ok']): ?><div class="alert err"><?= h($res['error'] ?? 'Failed to load users') ?></div><?php endif; ?>

<form class="toolbar" method="get">
  <input class="input" style="max-width:300px" type="search" name="search" value="<?= h($search) ?>" placeholder="Search users...">
  <button class="btn dark" type="submit">Search</button>
</form>

<table>
  <thead>
    <tr>
      <th>Email</th>
      <th>Name</th>
      <th>Status</th>
      <th>Verified</th>
      <th>Actions</th>
    </tr>
  </thead>
  <tbody>
  <?php if (!$users): ?>
    <tr><td colspan="5" class="muted" style="text-align:center;padding:24px">No users found</td></tr>
  <?php else: foreach ($users as $u): ?>
    <tr>
      <td><?= h($u['email'] ?? '') ?></td>
      <td><?= h($u['name'] ?? '—') ?></td>
      <td>
        <?php if (!empty($u['is_suspended'])): ?>
          <?= admin_badge_status('suspended') ?>
        <?php else: ?>
          <?= admin_badge_status('active') ?>
        <?php endif; ?>
      </td>
      <td><?= !empty($u['email_verified']) ? '<span class="badge ok">Verified</span>' : '<span class="badge neutral">Unverified</span>' ?></td>
      <td>
        <form method="post" style="display:inline">
          <input type="hidden" name="user_id" value="<?= h((string) ($u['id'] ?? '')) ?>">
          <?php if (!empty($u['is_suspended'])): ?>
            <button class="btn ok" type="submit" name="action" value="unsuspend">Unsuspend</button>
          <?php else: ?>
            <button class="btn ghost" type="submit" name="action" value="suspend">Suspend</button>
          <?php endif; ?>
        </form>
      </td>
    </tr>
  <?php endforeach; endif; ?>
  </tbody>
</table>
<?php admin_render_footer(); ?>
