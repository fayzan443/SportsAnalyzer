'use client';

import { useEffect, useState } from 'react';
import AdminShell from '@/components/AdminShell';
import RequireAuth from '@/components/RequireAuth';
import { fetchUsers, suspendUser, unsuspendUser } from '@/lib/api';

export default function UsersPage() {
  const [users, setUsers] = useState<any[]>([]);
  const [search, setSearch] = useState('');

  async function load() {
    setUsers(await fetchUsers(search || undefined));
  }

  useEffect(() => {
    load();
  }, [search]);

  return (
    <RequireAuth>
      <AdminShell title="User Management">
        <input
          placeholder="Search users..."
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          style={{ padding: '10px 16px', borderRadius: 8, border: '1px solid #E5E7EB', width: 300, marginBottom: 20 }}
        />
        <table style={{ width: '100%', background: '#fff', borderRadius: 12, borderCollapse: 'collapse' }}>
          <thead>
            <tr style={{ borderBottom: '1px solid #E5E7EB', textAlign: 'left' }}>
              <th style={{ padding: 12 }}>Email</th>
              <th style={{ padding: 12 }}>Name</th>
              <th style={{ padding: 12 }}>Status</th>
              <th style={{ padding: 12 }}>Verified</th>
              <th style={{ padding: 12 }}>Actions</th>
            </tr>
          </thead>
          <tbody>
            {users.map((u) => (
              <tr key={u.id} style={{ borderBottom: '1px solid #F3F4F6' }}>
                <td style={{ padding: 12 }}>{u.email}</td>
                <td style={{ padding: 12 }}>{u.name || '—'}</td>
                <td style={{ padding: 12 }}>
                  <span style={{ color: u.is_suspended ? '#FF3D00' : '#00C853' }}>{u.is_suspended ? 'Suspended' : 'Active'}</span>
                </td>
                <td style={{ padding: 12 }}>{u.email_verified ? '✓' : '—'}</td>
                <td style={{ padding: 12 }}>
                  {u.is_suspended ? (
                    <button
                      onClick={async () => {
                        if (await unsuspendUser(u.id)) load();
                      }}
                      style={{ color: '#00C853', border: 'none', background: 'none', cursor: 'pointer' }}
                    >
                      Unsuspend
                    </button>
                  ) : (
                    <button
                      onClick={async () => {
                        if (await suspendUser(u.id)) load();
                      }}
                      style={{ color: '#FF3D00', border: 'none', background: 'none', cursor: 'pointer' }}
                    >
                      Suspend
                    </button>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </AdminShell>
    </RequireAuth>
  );
}
