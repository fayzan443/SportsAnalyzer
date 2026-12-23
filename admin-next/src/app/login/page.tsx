'use client';

import { FormEvent, useState } from 'react';
import { useRouter } from 'next/navigation';
import { login, fetchMe } from '@/lib/api';
import { isAdminUser } from '@/lib/auth';

export default function LoginPage() {
  const router = useRouter();
  const [email, setEmail] = useState('admin@ekkou.com');
  const [password, setPassword] = useState('');
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(false);

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    setError('');
    setLoading(true);
    try {
      await login(email, password);
      const user = await fetchMe();
      if (!isAdminUser(user)) {
        setError('This account does not have admin access.');
        return;
      }
      router.replace('/dashboard');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Login failed');
    } finally {
      setLoading(false);
    }
  }

  return (
    <div style={{ minHeight: '100vh', display: 'flex', alignItems: 'center', justifyContent: 'center', background: '#0A0A0B' }}>
      <form onSubmit={onSubmit} style={{ width: 400, background: '#141416', borderRadius: 16, padding: 32, border: '1px solid #2A2A2E' }}>
        <div style={{ fontSize: 28, fontWeight: 800, color: '#CCFF00', marginBottom: 8 }}>⚡ EkkoU</div>
        <div style={{ color: '#9CA3AF', marginBottom: 24 }}>Admin sign in</div>
        {error && <div style={{ color: '#FF5252', marginBottom: 16, fontSize: 14 }}>{error}</div>}
        <label style={labelStyle}>Email</label>
        <input type="email" value={email} onChange={(e) => setEmail(e.target.value)} style={inputStyle} required />
        <label style={labelStyle}>Password</label>
        <input type="password" value={password} onChange={(e) => setPassword(e.target.value)} style={inputStyle} required />
        <button type="submit" disabled={loading} style={{ ...inputStyle, marginTop: 8, background: '#CCFF00', color: '#0A0A0B', border: 'none', fontWeight: 700, cursor: 'pointer' }}>
          {loading ? 'Signing in...' : 'Sign In'}
        </button>
      </form>
    </div>
  );
}

const labelStyle: React.CSSProperties = { display: 'block', color: '#CCFF00', fontSize: 12, fontWeight: 600, marginBottom: 6, marginTop: 12 };
const inputStyle: React.CSSProperties = { width: '100%', padding: '12px 14px', borderRadius: 8, border: '1px solid #2A2A2E', background: '#0A0A0B', color: '#fff', fontSize: 14, boxSizing: 'border-box' };
