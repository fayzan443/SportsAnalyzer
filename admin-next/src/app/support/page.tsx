'use client';

import { useEffect, useState } from 'react';
import AdminShell from '@/components/AdminShell';
import RequireAuth from '@/components/RequireAuth';
import { fetchSupportTickets, updateSupportTicket } from '@/lib/api';

export default function SupportPage() {
  const [tickets, setTickets] = useState<any[]>([]);
  const [statusFilter, setStatusFilter] = useState('');
  const [busyId, setBusyId] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  async function load() {
    setError(null);
    setTickets(await fetchSupportTickets(statusFilter || undefined));
  }

  useEffect(() => {
    load();
  }, [statusFilter]);

  async function setStatus(id: string, status: string) {
    setBusyId(id);
    setError(null);
    try {
      await updateSupportTicket(id, { status });
      await load();
    } catch (e: any) {
      setError(e?.message || 'Update failed');
    } finally {
      setBusyId(null);
    }
  }

  return (
    <RequireAuth>
      <AdminShell title="Support Tickets">
        <div style={{ display: 'flex', gap: 12, marginBottom: 20, alignItems: 'center' }}>
          <select
            value={statusFilter}
            onChange={(e) => setStatusFilter(e.target.value)}
            style={{ padding: '10px 16px', borderRadius: 8, border: '1px solid #E5E7EB' }}
          >
            <option value="">All statuses</option>
            <option value="open">Open</option>
            <option value="in_progress">In progress</option>
            <option value="resolved">Resolved</option>
            <option value="closed">Closed</option>
          </select>
          <button onClick={load} style={{ padding: '10px 16px', borderRadius: 8, border: 'none', background: '#1A1A2E', color: '#fff', cursor: 'pointer' }}>
            Refresh
          </button>
        </div>
        {error && <div style={{ color: '#FF3D00', marginBottom: 12 }}>{error}</div>}
        <table style={{ width: '100%', background: '#fff', borderRadius: 12, borderCollapse: 'collapse' }}>
          <thead>
            <tr style={{ borderBottom: '1px solid #E5E7EB', textAlign: 'left' }}>
              <th style={{ padding: 12 }}>Subject</th>
              <th style={{ padding: 12 }}>User</th>
              <th style={{ padding: 12 }}>Priority</th>
              <th style={{ padding: 12 }}>Status</th>
              <th style={{ padding: 12 }}>Created</th>
              <th style={{ padding: 12 }}>Actions</th>
            </tr>
          </thead>
          <tbody>
            {tickets.length === 0 ? (
              <tr>
                <td colSpan={6} style={{ padding: 24, textAlign: 'center', color: '#6B7280' }}>
                  No support tickets
                </td>
              </tr>
            ) : (
              tickets.map((t) => (
                <tr key={t.id} style={{ borderBottom: '1px solid #F3F4F6', verticalAlign: 'top' }}>
                  <td style={{ padding: 12 }}>
                    <div style={{ fontWeight: 600 }}>{t.subject}</div>
                    <div style={{ color: '#6B7280', fontSize: 13, marginTop: 4, maxWidth: 360 }}>{t.description}</div>
                  </td>
                  <td style={{ padding: 12 }}>{t.user?.email || '—'}</td>
                  <td style={{ padding: 12 }}>{t.priority}</td>
                  <td style={{ padding: 12 }}>{t.status}</td>
                  <td style={{ padding: 12, fontSize: 13 }}>{t.created_at ? new Date(t.created_at).toLocaleString() : '—'}</td>
                  <td style={{ padding: 12 }}>
                    <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
                      {['in_progress', 'resolved', 'closed', 'open'].map((s) => (
                        <button
                          key={s}
                          disabled={busyId === t.id || t.status === s}
                          onClick={() => setStatus(t.id, s)}
                          style={{
                            border: '1px solid #E5E7EB',
                            borderRadius: 6,
                            padding: '4px 8px',
                            background: t.status === s ? '#F3F4F6' : '#fff',
                            cursor: busyId === t.id || t.status === s ? 'default' : 'pointer',
                            fontSize: 12,
                          }}
                        >
                          {s}
                        </button>
                      ))}
                    </div>
                  </td>
                </tr>
              ))
            )}
          </tbody>
        </table>
      </AdminShell>
    </RequireAuth>
  );
}
