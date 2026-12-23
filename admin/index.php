<?php
declare(strict_types=1);
require_once __DIR__ . '/config.php';
require_once __DIR__ . '/includes/layout.php';

if (admin_is_logged_in()) {
    admin_redirect('dashboard.php');
}
admin_redirect('login.php');
