'use client';

import { useEffect, useState } from 'react';
import AdminShell from '@/components/AdminShell';
import RequireAuth from '@/components/RequireAuth';
import { fetchAdminDashboard } from '@/lib/api';

export default function DashboardPage() {
  const [stats, setStats] = useState({ total_users: 0, active_subscriptions: 0, total_analyses: 0, revenue_cents: 0, storage_usage_gb: 0 });

  useEffect(() => {
    fetchAdminDashboard().then((data) => {
      if (data) setStats(data);
    });
  }, []);

  const cards = [
    { label: 'Total Users', value: stats.total_users, color: '#CCFF00' },
    { label: 'Active Subscriptions', value: stats.active_subscriptions, color: '#00C853' },
    { label: 'AI Analyses', value: stats.total_analyses, color: '#FF6B35' },
    { label: 'Revenue', value: `$${(stats.revenue_cents / 100).toFixed(2)}`, color: '#1A1A2E' },
    { label: 'Storage', value: `${Number(stats.storage_usage_gb || 0).toFixed(2)} GB`, color: '#6366F1' },
  ];

  return (
    <RequireAuth>
      <AdminShell title="Dashboard">
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(220px, 1fr))', gap: 20 }}>
          {cards.map((c) => (
            <div key={c.label} style={{ background: '#fff', borderRadius: 16, padding: 24, boxShadow: '0 2px 12px rgba(0,0,0,0.06)' }}>
              <div style={{ fontSize: 13, color: '#6B7280', marginBottom: 8 }}>{c.label}</div>
              <div style={{ fontSize: 32, fontWeight: 800, color: c.color }}>{c.value}</div>
            </div>
          ))}
        </div>
      </AdminShell>
    </RequireAuth>
  );
}
