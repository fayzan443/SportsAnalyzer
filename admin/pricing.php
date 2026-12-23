<?php
declare(strict_types=1);
require_once __DIR__ . '/config.php';
require_once __DIR__ . '/includes/layout.php';

admin_require_login();

$message = '';
$error = '';

$plansRes = api_get('/admin/plans');
$plans = $plansRes['ok'] && is_array($plansRes['data']) ? $plansRes['data'] : [];
$proPlan = null;
foreach ($plans as $p) {
    if (($p['slug'] ?? '') === 'ekkou_pro') {
        $proPlan = $p;
        break;
    }
}
if (!$proPlan && $plans) {
    $proPlan = $plans[0];
}

$monthly = number_format(((int) ($proPlan['price_monthly_cents'] ?? 500)) / 100, 2, '.', '');
$yearly = number_format(((int) ($proPlan['price_yearly_cents'] ?? 5000)) / 100, 2, '.', '');
$analysesLimit = (string) (($proPlan['limits']['analyses_per_month'] ?? 30));

if ($_SERVER['REQUEST_METHOD'] === 'POST' && $proPlan) {
    $monthly = (string) ($_POST['monthly'] ?? $monthly);
    $yearly = (string) ($_POST['yearly'] ?? $yearly);
    $analysesLimit = (string) ($_POST['analyses_limit'] ?? $analysesLimit);
    $res = api_patch('/admin/plans/' . rawurlencode((string) $proPlan['id']), [
        'price_monthly_cents' => (int) round((float) $monthly * 100),
        'price_yearly_cents' => (int) round((float) $yearly * 100),
        'limits' => [
            'analyses_per_month' => (int) $analysesLimit,
            'max_video_seconds' => 120,
        ],
    ]);
    if ($res['ok']) {
        $message = 'Pricing saved. Mobile app will show the new price.';
        $proPlan = $res['data'] ?? $proPlan;
    } else {
        $error = $res['error'] ?? 'Failed to save pricing.';
    }
}

admin_render_header('Subscription Pricing', 'pricing.php', null, 'Adjust Pro plan pricing and monthly analysis limits.');
?>
<div class="panel" style="background:#1A1A2E;border:1px solid #374151;color:#fff">
  <h2 style="margin:0 0 8px;color:#fff">EkkoU Pro</h2>
  <p class="muted" style="margin-bottom:24px">Default is $5/month. Users see this price in the mobile app Profile → Subscription.</p>
  <?php if (!$proPlan): ?>
    <div class="alert err">No plans found from API.</div>
  <?php else: ?>
    <?php if ($message): ?><div class="alert ok"><?= h($message) ?></div><?php endif; ?>
    <?php if ($error): ?><div class="alert err"><?= h($error) ?></div><?php endif; ?>
    <form method="post">
      <label style="display:block;color:#9CA3AF;margin-bottom:6px">Monthly price (USD)</label>
      <input class="input" style="background:#0f0f1a;border-color:#374151;color:#fff" type="number" step="0.01" min="0" name="monthly" value="<?= h($monthly) ?>" required>
      <label style="display:block;color:#9CA3AF;margin:16px 0 6px">Yearly price (USD)</label>
      <input class="input" style="background:#0f0f1a;border-color:#374151;color:#fff" type="number" step="0.01" min="0" name="yearly" value="<?= h($yearly) ?>" required>
      <label style="display:block;color:#9CA3AF;margin:16px 0 6px">Analyses per month</label>
      <input class="input" style="background:#0f0f1a;border-color:#374151;color:#fff" type="number" min="1" name="analyses_limit" value="<?= h($analysesLimit) ?>" required>
      <button class="btn" type="submit" style="width:100%;margin-top:24px">Save Pricing</button>
    </form>
  <?php endif; ?>
</div>
<?php admin_render_footer(); ?>
