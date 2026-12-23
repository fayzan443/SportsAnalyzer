<?php
declare(strict_types=1);
require_once __DIR__ . '/config.php';
require_once __DIR__ . '/includes/layout.php';

admin_require_login();

$message = '';
$error = '';
$tab = (string) ($_GET['tab'] ?? 'pro');
if (!in_array($tab, ['pro', 'uploads'], true)) {
    $tab = 'pro';
}

$sportsRes = api_get('/library/sports');
$sports = $sportsRes['ok'] && is_array($sportsRes['data']) ? $sportsRes['data'] : [];

$sportId = (string) ($_POST['sport_id'] ?? $_GET['sport_id'] ?? ($sports[0]['id'] ?? ''));

$skills = [];
if ($sportId !== '') {
    $skillsRes = api_get('/library/skills?sport_id=' . rawurlencode($sportId));
    $skills = $skillsRes['ok'] && is_array($skillsRes['data']) ? $skillsRes['data'] : [];
}

if ($_SERVER['REQUEST_METHOD'] === 'POST' && ($_POST['action'] ?? '') === 'upload') {
    $tab = 'pro';
    $title = trim((string) ($_POST['title'] ?? ''));
    $playerName = trim((string) ($_POST['player_name'] ?? ''));
    $skillId = (string) ($_POST['skill_id'] ?? '');
    $file = $_FILES['video'] ?? null;

    if ($title === '' || $sportId === '' || $skillId === '' || !$file || ($file['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK) {
        $error = 'Title, sport, skill, and video file are required.';
    } else {
        $filename = basename((string) $file['name']);
        $presign = api_post('/admin/library/videos/presign', [
            'sport_id' => $sportId,
            'filename' => $filename,
            'content_type' => $file['type'] ?: 'video/mp4',
        ]);
        if (!$presign['ok']) {
            $error = $presign['error'] ?? 'Presign failed';
        } else {
            $uploadUrl = $presign['data']['upload_url'] ?? '';
            $s3Key = $presign['data']['s3_key'] ?? '';
            $put = curl_init($uploadUrl);
            $fh = fopen($file['tmp_name'], 'rb');
            curl_setopt_array($put, [
                CURLOPT_PUT => true,
                CURLOPT_INFILE => $fh,
                CURLOPT_INFILESIZE => (int) $file['size'],
                CURLOPT_RETURNTRANSFER => true,
                CURLOPT_HTTPHEADER => ['Content-Type: ' . ($file['type'] ?: 'video/mp4')],
                CURLOPT_TIMEOUT => 300,
            ]);
            curl_exec($put);
            $putCode = (int) curl_getinfo($put, CURLINFO_HTTP_CODE);
            curl_close($put);
            fclose($fh);

            if ($putCode < 200 || $putCode >= 300) {
                $error = 'Video upload failed (HTTP ' . $putCode . ')';
            } else {
                $reg = api_post('/admin/library/videos', [
                    's3_key' => $s3Key,
                    'title' => $title,
                    'sport_id' => $sportId,
                    'skill_id' => $skillId,
                    'player_name' => $playerName !== '' ? $playerName : null,
                    'duration_seconds' => 30,
                    'is_featured' => true,
                ]);
                if ($reg['ok']) {
                    $message = 'Video uploaded to EkkoU Pro Library.';
                } else {
                    $error = $reg['error'] ?? 'Upload registration failed';
                }
            }
        }
    }
}

$videos = [];
$uploads = [];
if ($tab === 'pro') {
    $videosRes = api_get('/library/videos?page_size=50');
    if ($videosRes['ok'] && is_array($videosRes['data'])) {
        $videos = $videosRes['data']['items'] ?? $videosRes['data'];
        if (!is_array($videos)) {
            $videos = [];
        }
    }
} else {
    $uploadsRes = api_get('/admin/videos?kind=all');
    if ($uploadsRes['ok'] && is_array($uploadsRes['data'])) {
        $uploads = $uploadsRes['data']['items'] ?? [];
        if (!is_array($uploads)) {
            $uploads = [];
        }
    } elseif (!$uploadsRes['ok']) {
        $error = $error !== '' ? $error : ($uploadsRes['error'] ?? 'Could not load athlete uploads');
    }
}

admin_render_header(
    'Video library',
    'library.php',
    null,
    'Pro clips are reference content for “library” analyses. Athlete uploads power custom comparisons and account for most storage.'
);
?>
<div class="toolbar">
  <a class="btn <?= $tab === 'pro' ? 'dark' : 'soft' ?>" href="<?= h(admin_url('library.php?tab=pro')) ?>">Pro library</a>
  <a class="btn <?= $tab === 'uploads' ? 'dark' : 'soft' ?>" href="<?= h(admin_url('library.php?tab=uploads')) ?>">Athlete uploads</a>
</div>

<?php if ($error): ?><div class="alert err"><?= h($error) ?></div><?php endif; ?>
<?php if ($message): ?><div class="alert ok"><?= h($message) ?></div><?php endif; ?>

<?php if ($tab === 'pro'): ?>
<div class="panel">
  <h2>Upload pro video</h2>
  <p class="muted" style="margin-top:-6px;margin-bottom:14px;font-size:13px">
    These are official reference clips athletes pick instead of uploading their own player video.
  </p>
  <form method="post" enctype="multipart/form-data" style="display:grid;gap:12px;max-width:480px">
    <input type="hidden" name="action" value="upload">
    <input class="input" name="title" placeholder="Video Title" required>
    <input class="input" name="player_name" placeholder="Player Name (optional)">
    <select class="input" name="sport_id" required onchange="location='<?= h(admin_url('library.php')) ?>?tab=pro&sport_id='+encodeURIComponent(this.value)">
      <?php foreach ($sports as $s): ?>
        <option value="<?= h((string) $s['id']) ?>" <?= $sportId === (string) $s['id'] ? 'selected' : '' ?>><?= h($s['name'] ?? '') ?></option>
      <?php endforeach; ?>
    </select>
    <select class="input" name="skill_id" required>
      <?php foreach ($skills as $sk): ?>
        <option value="<?= h((string) $sk['id']) ?>"><?= h($sk['name'] ?? '') ?></option>
      <?php endforeach; ?>
    </select>
    <input class="input" type="file" name="video" accept="video/*" required>
    <button class="btn" type="submit">Upload to library</button>
  </form>
</div>

<div class="panel">
  <h2>Pro videos (<?= count($videos) ?>)</h2>
  <?php if (!$videos): ?>
    <p class="muted">No pro videos yet. Upload one above or run seed_reference_videos.py. Storage on the dashboard mostly comes from athlete uploads, not this list.</p>
  <?php else: ?>
    <div class="table-wrap">
      <table class="compact">
        <thead>
          <tr>
            <th>Title</th>
            <th>Player</th>
            <th>Duration</th>
          </tr>
        </thead>
        <tbody>
        <?php foreach ($videos as $v): ?>
          <tr>
            <td><?= h($v['title'] ?? '') ?></td>
            <td><?= h($v['player_name'] ?? 'EkkoU Pro') ?></td>
            <td><?= (int) ($v['duration_seconds'] ?? 0) ?>s</td>
          </tr>
        <?php endforeach; ?>
        </tbody>
      </table>
    </div>
  <?php endif; ?>
</div>

<?php else: ?>
<div class="panel">
  <h2>Athlete uploads (<?= count($uploads) ?>)</h2>
  <p class="muted" style="margin-top:-6px;margin-bottom:14px;font-size:13px">
    Performance clips and player-reference clips users upload for custom comparisons. This is what fills most of the Storage number.
  </p>
  <?php if (!$uploads): ?>
    <p class="muted">No athlete uploads found.</p>
  <?php else: ?>
    <div class="table-wrap">
      <table class="compact">
        <thead>
          <tr>
            <th>When</th>
            <th>Type</th>
            <th>File</th>
            <th>User</th>
            <th>Status</th>
            <th>Size</th>
          </tr>
        </thead>
        <tbody>
        <?php foreach ($uploads as $v): ?>
          <tr>
            <td style="white-space:nowrap">
              <?php
              $created = $v['created_at'] ?? null;
              echo $created ? h(date('Y-m-d H:i', strtotime((string) $created))) : '—';
              ?>
            </td>
            <td><?= admin_badge_status((string) ($v['kind'] ?? 'user')) ?></td>
            <td><?= h((string) ($v['filename'] ?? '—')) ?></td>
            <td><?= h((string) ($v['user_email'] ?? '—')) ?></td>
            <td><?= admin_badge_status((string) ($v['status'] ?? '')) ?></td>
            <td><?= admin_format_bytes((int) ($v['file_size_bytes'] ?? 0)) ?></td>
          </tr>
        <?php endforeach; ?>
        </tbody>
      </table>
    </div>
  <?php endif; ?>
</div>
<?php endif; ?>
<?php admin_render_footer(); ?>
