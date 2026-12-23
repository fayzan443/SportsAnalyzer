'use client';

import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import { logout } from '@/lib/api';

const nav = [
  { href: '/dashboard', label: 'Dashboard' },
  { href: '/users', label: 'Users' },
  { href: '/support', label: 'Support' },
  { href: '/library', label: 'Video Library' },
  { href: '/pricing', label: 'Pricing' },
  { href: '/ai-queue', label: 'AI Queue' },
  { href: '/analytics', label: 'Analytics' },
  { href: '/prompts', label: 'Prompts' },
];

export default function AdminShell({ children, title }: { children: React.ReactNode; title: string }) {
  const pathname = usePathname();
  const router = useRouter();

  async function handleLogout() {
    await logout();
    router.replace('/login');
  }

  return (
    <div style={{ display: 'flex', minHeight: '100vh' }}>
      <aside style={{ width: 240, background: '#1A1A2E', color: '#fff', padding: '24px 0', display: 'flex', flexDirection: 'column' }}>
        <div style={{ padding: '0 24px 24px', fontWeight: 800, fontSize: 20 }}>⚡ EkkoU</div>
        {nav.map((item) => (
          <Link
            key={item.href}
            href={item.href}
            style={{
              display: 'block',
              padding: '12px 24px',
              color: pathname === item.href ? '#CCFF00' : '#9CA3AF',
              textDecoration: 'none',
              fontWeight: pathname === item.href ? 600 : 400,
              background: pathname === item.href ? 'rgba(204,255,0,0.08)' : 'transparent',
            }}
          >
            {item.label}
          </Link>
        ))}
        <button
          onClick={handleLogout}
          style={{ marginTop: 'auto', margin: '24px', padding: '10px 16px', borderRadius: 8, border: '1px solid #374151', background: 'transparent', color: '#9CA3AF', cursor: 'pointer' }}
        >
          Log out
        </button>
      </aside>
      <main style={{ flex: 1, padding: 32 }}>
        <h1 style={{ margin: '0 0 24px', fontSize: 28, fontWeight: 800 }}>{title}</h1>
        {children}
      </main>
    </div>
  );
}
