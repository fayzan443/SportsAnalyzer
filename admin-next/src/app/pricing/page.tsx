'use client';

import { useEffect, useState } from 'react';
import AdminShell from '@/components/AdminShell';
import { apiFetch } from '@/lib/api';

type Plan = {
  id: string;
  name: string;
  slug: string;
  price_monthly_cents: number;
  price_yearly_cents: number | null;
  limits: Record<string, number>;
  features: Record<string, unknown>;
  is_active: boolean;
};

export default function PricingPage() {
  const [plans, setPlans] = useState<Plan[]>([]);
  const [monthly, setMonthly] = useState('5.00');
  const [yearly, setYearly] = useState('50.00');
  const [analysesLimit, setAnalysesLimit] = useState('30');
  const [saving, setSaving] = useState(false);
  const [message, setMessage] = useState('');

  const proPlan = plans.find((p) => p.slug === 'ekkou_pro') ?? plans[0];

  useEffect(() => {
    apiFetch('/admin/plans').then(async (res) => {
      if (res.ok) {
        const data = await res.json();
        setPlans(data);
        const plan = data.find((p: Plan) => p.slug === 'ekkou_pro') ?? data[0];
        if (plan) {
          setMonthly(((plan.price_monthly_cents ?? 500) / 100).toFixed(2));
          setYearly(((plan.price_yearly_cents ?? 5000) / 100).toFixed(2));
          setAnalysesLimit(String(plan.limits?.analyses_per_month ?? 30));
        }
      }
    });
  }, []);

  async function save() {
    if (!proPlan) return;
    setSaving(true);
    setMessage('');
    const res = await apiFetch(`/admin/plans/${proPlan.id}`, {
      method: 'PATCH',
      body: JSON.stringify({
        price_monthly_cents: Math.round(parseFloat(monthly) * 100),
        price_yearly_cents: Math.round(parseFloat(yearly) * 100),
        limits: { analyses_per_month: parseInt(analysesLimit, 10), max_video_seconds: 120 },
      }),
    });
    setSaving(false);
    setMessage(res.ok ? 'Pricing saved. Mobile app will show the new price.' : 'Failed to save pricing.');
  }

  return (
    <AdminShell title="Subscription Pricing">
      <div style={{ maxWidth: 480, background: '#1A1A2E', borderRadius: 12, padding: 24, border: '1px solid #374151' }}>
        <h2 style={{ margin: '0 0 8px', color: '#fff' }}>EkkoU Pro</h2>
        <p style={{ color: '#9CA3AF', marginBottom: 24 }}>
          Default is $5/month. Users see this price in the mobile app Profile → Subscription.
        </p>

        <label style={{ display: 'block', color: '#9CA3AF', marginBottom: 6 }}>Monthly price (USD)</label>
        <input
          type="number"
          step="0.01"
          min="0"
          value={monthly}
          onChange={(e) => setMonthly(e.target.value)}
          style={inputStyle}
        />

        <label style={{ display: 'block', color: '#9CA3AF', margin: '16px 0 6px' }}>Yearly price (USD)</label>
        <input
          type="number"
          step="0.01"
          min="0"
          value={yearly}
          onChange={(e) => setYearly(e.target.value)}
          style={inputStyle}
        />

        <label style={{ display: 'block', color: '#9CA3AF', margin: '16px 0 6px' }}>Analyses per month</label>
        <input
          type="number"
          min="1"
          value={analysesLimit}
          onChange={(e) => setAnalysesLimit(e.target.value)}
          style={inputStyle}
        />

        <button onClick={save} disabled={saving} style={btnStyle}>
          {saving ? 'Saving...' : 'Save Pricing'}
        </button>
        {message && <p style={{ marginTop: 12, color: message.includes('Failed') ? '#f87171' : '#CCFF00' }}>{message}</p>}
      </div>
    </AdminShell>
  );
}

const inputStyle: React.CSSProperties = {
  width: '100%',
  padding: '10px 12px',
  borderRadius: 8,
  border: '1px solid #374151',
  background: '#0f0f1a',
  color: '#fff',
  boxSizing: 'border-box',
};

const btnStyle: React.CSSProperties = {
  marginTop: 24,
  width: '100%',
  padding: '12px 16px',
  borderRadius: 8,
  border: 'none',
  background: '#CCFF00',
  color: '#0f0f1a',
  fontWeight: 700,
  cursor: 'pointer',
};
