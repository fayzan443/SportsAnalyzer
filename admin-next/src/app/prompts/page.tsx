'use client';

import { useEffect, useState } from 'react';
import AdminShell from '@/components/AdminShell';
import RequireAuth from '@/components/RequireAuth';
import { apiFetch } from '@/lib/api';

export default function PromptsPage() {
  const [prompts, setPrompts] = useState({ system_prompt: '', user_template: '' });
  const [saved, setSaved] = useState(false);

  useEffect(() => {
    apiFetch('/admin/prompts').then(async (r) => {
      if (r.ok) setPrompts(await r.json());
    });
  }, []);

  async function save() {
    const r = await apiFetch('/admin/prompts', { method: 'PATCH', body: JSON.stringify(prompts) });
    setSaved(r.ok);
  }

  return (
    <RequireAuth>
      <AdminShell title="Coaching Prompts">
        <div style={{ background: '#fff', padding: 24, borderRadius: 12, maxWidth: 800 }}>
          <label style={{ display: 'block', marginBottom: 8 }}>System prompt</label>
          <textarea
            value={prompts.system_prompt}
            onChange={(e) => setPrompts({ ...prompts, system_prompt: e.target.value })}
            rows={6}
            style={{ width: '100%', marginBottom: 16, padding: 12, borderRadius: 8, border: '1px solid #E5E7EB' }}
          />
          <label style={{ display: 'block', marginBottom: 8 }}>User template</label>
          <textarea
            value={prompts.user_template}
            onChange={(e) => setPrompts({ ...prompts, user_template: e.target.value })}
            rows={4}
            style={{ width: '100%', marginBottom: 16, padding: 12, borderRadius: 8, border: '1px solid #E5E7EB' }}
          />
          <button onClick={save} style={{ padding: '10px 20px', borderRadius: 8, background: '#CCFF00', border: 'none', fontWeight: 700 }}>
            Save prompts
          </button>
          {saved && <span style={{ marginLeft: 12, color: '#059669' }}>Saved</span>}
        </div>
      </AdminShell>
    </RequireAuth>
  );
}
