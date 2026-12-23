'use client';

import { useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import { getToken } from '@/lib/auth';
import { fetchMe } from '@/lib/api';
import { isAdminUser } from '@/lib/auth';

export default function RequireAuth({ children }: { children: React.ReactNode }) {
  const router = useRouter();
  const [ready, setReady] = useState(false);

  useEffect(() => {
    async function check() {
      const token = getToken();
      if (!token) {
        router.replace('/login');
        return;
      }
      const user = await fetchMe();
      if (!user || !isAdminUser(user)) {
        router.replace('/login');
        return;
      }
      setReady(true);
    }
    check();
  }, [router]);

  if (!ready) {
    return (
      <div style={{ minHeight: '100vh', display: 'flex', alignItems: 'center', justifyContent: 'center', color: '#6B7280' }}>
        Loading...
      </div>
    );
  }
  return <>{children}</>;
}
