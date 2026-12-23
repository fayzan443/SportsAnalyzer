'use client';

import { useEffect, useState } from 'react';
import AdminShell from '@/components/AdminShell';
import RequireAuth from '@/components/RequireAuth';
import { fetchAnalysisQueue } from '@/lib/api';

export default function AIQueuePage() {
  const [data, setData] = useState<{ queue: any[]; stats: any }>({ queue: [], stats: {} });

  useEffect(() => {
    const load = () => fetchAnalysisQueue().then(setData);
    load();
    const interval = setInterval(load, 5000);
    return () => clearInterval(interval);
  }, []);

  const queue = data.queue ?? [];
  const stats = data.stats ?? {};

  return (
    <RequireAuth>
      <AdminShell title="AI Analysis Queue">
        <div style={{ display: 'flex', gap: 16, marginBottom: 24 }}>
          {[
            ['Pending', stats.pending ?? 0],
            ['Failed (7d)', stats.failed_last_7d ?? 0],
            ['Avg progress', `${stats.avg_progress ?? 0}%`],
          ].map(([label, value]) => (
            <div key={label as string} style={{ background: '#fff', padding: 16, borderRadius: 12, flex: 1 }}>
              <div style={{ color: '#6B7280', fontSize: 13 }}>{label}</div>
              <div style={{ fontSize: 24, fontWeight: 700 }}>{value}</div>
            </div>
          ))}
        </div>
        <table style={{ width: '100%', background: '#fff', borderRadius: 12, borderCollapse: 'collapse' }}>
          <thead>
            <tr style={{ borderBottom: '1px solid #E5E7EB', textAlign: 'left' }}>
              <th style={{ padding: 12 }}>ID</th>
              <th style={{ padding: 12 }}>Mode</th>
              <th style={{ padding: 12 }}>Status</th>
              <th style={{ padding: 12 }}>Progress</th>
              <th style={{ padding: 12 }}>Wait (min)</th>
              <th style={{ padding: 12 }}>Error</th>
            </tr>
          </thead>
          <tbody>
            {queue.length === 0 ? (
              <tr><td colSpan={6} style={{ padding: 24, textAlign: 'center', color: '#6B7280' }}>Queue is empty</td></tr>
            ) : queue.map((a) => (
              <tr key={a.id} style={{ borderBottom: '1px solid #F3F4F6' }}>
                <td style={{ padding: 12, fontFamily: 'monospace', fontSize: 12 }}>{a.id?.slice(0, 8)}...</td>
                <td style={{ padding: 12 }}>{a.mode}</td>
                <td style={{ padding: 12 }}>{a.status}</td>
                <td style={{ padding: 12 }}>{a.progress}%</td>
                <td style={{ padding: 12 }}>{a.wait_minutes ?? '—'}</td>
                <td style={{ padding: 12, color: '#FF3D00', fontSize: 13 }}>{a.error_message || '—'}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </AdminShell>
    </RequireAuth>
  );
}
