<?php
declare(strict_types=1);
require_once __DIR__ . '/config.php';
require_once __DIR__ . '/includes/layout.php';

admin_require_login();

$message = '';
$error = '';

$res = api_get('/admin/prompts');
$prompts = $res['ok'] && is_array($res['data']) ? $res['data'] : [
    'system_prompt' => '',
    'user_template' => '',
];

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $prompts = [
        'system_prompt' => (string) ($_POST['system_prompt'] ?? ''),
        'user_template' => (string) ($_POST['user_template'] ?? ''),
    ];
    $save = api_patch('/admin/prompts', $prompts);
    if ($save['ok']) {
        $message = 'Saved';
        if (is_array($save['data'])) {
            $prompts = $save['data'];
        }
    } else {
        $error = $save['error'] ?? 'Save failed';
    }
}

admin_render_header('Coaching Prompts', 'prompts.php', null, 'Edit the system prompt and user template used for AI coaching narratives.');
?>
<div class="panel">
  <?php if ($message): ?><div class="alert ok"><?= h($message) ?></div><?php endif; ?>
  <?php if ($error): ?><div class="alert err"><?= h($error) ?></div><?php endif; ?>
  <?php if (!$res['ok'] && $_SERVER['REQUEST_METHOD'] !== 'POST'): ?>
    <div class="alert err"><?= h($res['error'] ?? 'Failed to load prompts') ?></div>
  <?php endif; ?>
  <form method="post">
    <label style="display:block;margin-bottom:8px">System prompt</label>
    <textarea class="input" name="system_prompt" rows="6" style="margin-bottom:16px"><?= h($prompts['system_prompt'] ?? '') ?></textarea>
    <label style="display:block;margin-bottom:8px">User template</label>
    <textarea class="input" name="user_template" rows="4" style="margin-bottom:16px"><?= h($prompts['user_template'] ?? '') ?></textarea>
    <button class="btn" type="submit">Save prompts</button>
  </form>
</div>
<?php admin_render_footer(); ?>
