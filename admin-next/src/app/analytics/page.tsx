'use client';

import { useEffect, useState } from 'react';
import AdminShell from '@/components/AdminShell';
import RequireAuth from '@/components/RequireAuth';
import { apiFetch } from '@/lib/api';

export default function AnalyticsPage() {
  const [funnel, setFunnel] = useState<any>(null);

  useEffect(() => {
    apiFetch('/admin/analytics/funnel').then(async (r) => {
      if (r.ok) setFunnel(await r.json());
    });
  }, []);

  return (
    <RequireAuth>
      <AdminShell title="User Funnel">
        {!funnel ? (
          <p>Loading...</p>
        ) : (
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)', gap: 16 }}>
            {[
              ['Registered', funnel.registered],
              ['Verified', funnel.email_verified],
              ['First analysis', funnel.completed_analysis],
              ['Subscribers', funnel.active_subscribers],
            ].map(([label, value]) => (
              <div key={label as string} style={{ background: '#fff', padding: 20, borderRadius: 12 }}>
                <div style={{ color: '#6B7280' }}>{label}</div>
                <div style={{ fontSize: 28, fontWeight: 800 }}>{value}</div>
              </div>
            ))}
            <div style={{ gridColumn: '1 / -1', background: '#fff', padding: 20, borderRadius: 12 }}>
              <h3>Conversion rates</h3>
              <ul>
                <li>Verify rate: {funnel.conversion_rates?.verify_rate}%</li>
                <li>Analysis rate: {funnel.conversion_rates?.analysis_rate}%</li>
                <li>Subscribe rate: {funnel.conversion_rates?.subscribe_rate}%</li>
              </ul>
            </div>
          </div>
        )}
      </AdminShell>
    </RequireAuth>
  );
}
