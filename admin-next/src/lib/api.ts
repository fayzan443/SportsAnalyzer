import { clearTokens, getRefreshToken, getToken, setTokens } from './auth';

const API_URL = process.env.NEXT_PUBLIC_API_URL || 'http://149.102.159.253/sportsanalyzer/api/v1';

export async function apiFetch(path: string, options: RequestInit = {}, retry = true): Promise<Response> {
  const token = getToken();
  const headers: Record<string, string> = {
    ...(options.headers as Record<string, string> | undefined),
  };
  if (!(options.body instanceof FormData)) {
    headers['Content-Type'] = headers['Content-Type'] ?? 'application/json';
  }
  if (token) headers.Authorization = `Bearer ${token}`;

  const res = await fetch(`${API_URL}${path}`, { ...options, headers, cache: 'no-store' });

  if (res.status === 401 && retry) {
    const refresh = getRefreshToken();
    if (refresh) {
      const refreshRes = await fetch(`${API_URL}/auth/refresh`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ refresh_token: refresh }),
      });
      if (refreshRes.ok) {
        const data = await refreshRes.json();
        setTokens(data.access_token, data.refresh_token);
        return apiFetch(path, options, false);
      }
    }
    clearTokens();
  }
  return res;
}

export async function login(email: string, password: string) {
  const res = await fetch(`${API_URL}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password }),
  });
  const data = await res.json();
  if (!res.ok) throw new Error(data.detail || data.error || 'Login failed');
  setTokens(data.access_token, data.refresh_token);
  return data;
}

export async function logout() {
  const refresh = getRefreshToken();
  if (refresh) {
    await fetch(`${API_URL}/auth/logout`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ refresh_token: refresh }),
    }).catch(() => {});
  }
  clearTokens();
}

export async function fetchMe() {
  const res = await apiFetch('/users/me');
  if (!res.ok) return null;
  return res.json();
}

export async function fetchAdminDashboard() {
  const res = await apiFetch('/admin/dashboard');
  if (!res.ok) return null;
  return res.json();
}

export async function fetchUsers(search?: string) {
  const q = search ? `?search=${encodeURIComponent(search)}` : '';
  const res = await apiFetch(`/admin/users${q}`);
  if (!res.ok) return [];
  return res.json();
}

export async function suspendUser(userId: string) {
  const res = await apiFetch(`/admin/users/${userId}/suspend`, { method: 'PATCH' });
  return res.ok;
}

export async function unsuspendUser(userId: string) {
  const res = await apiFetch(`/admin/users/${userId}/unsuspend`, { method: 'PATCH' });
  return res.ok;
}

export async function fetchSupportTickets(status?: string) {
  const q = status ? `?status=${encodeURIComponent(status)}` : '';
  const res = await apiFetch(`/admin/support/tickets${q}`);
  if (!res.ok) return [];
  return res.json();
}

export async function updateSupportTicket(ticketId: string, body: { status?: string; priority?: string }) {
  const res = await apiFetch(`/admin/support/tickets/${ticketId}`, {
    method: 'PATCH',
    body: JSON.stringify(body),
  });
  if (!res.ok) {
    const err = await res.json().catch(() => ({}));
    throw new Error(err.detail || 'Failed to update ticket');
  }
  return res.json();
}

export async function fetchAnalysisQueue() {
  const res = await apiFetch('/admin/analyses/queue');
  if (!res.ok) return { queue: [], stats: {} };
  return res.json();
}

export async function fetchSports() {
  const res = await apiFetch('/library/sports', {}, false);
  if (!res.ok) return [];
  return res.json();
}

export async function fetchSkills(sportId: string) {
  const res = await apiFetch(`/library/skills?sport_id=${sportId}`, {}, false);
  if (!res.ok) return [];
  return res.json();
}

export async function fetchLibraryVideos() {
  const res = await apiFetch('/library/videos?page_size=50', {}, false);
  if (!res.ok) return [];
  return res.json();
}

export async function presignProVideo(sportId: string, filename: string) {
  const res = await apiFetch('/admin/library/videos/presign', {
    method: 'POST',
    body: JSON.stringify({ sport_id: sportId, filename, content_type: 'video/mp4' }),
  });
  if (!res.ok) throw new Error('Presign failed');
  return res.json();
}

export async function registerProVideo(body: Record<string, unknown>) {
  const res = await apiFetch('/admin/library/videos', {
    method: 'POST',
    body: JSON.stringify(body),
  });
  if (!res.ok) {
    const err = await res.json().catch(() => ({}));
    throw new Error(err.detail || 'Upload registration failed');
  }
  return res.json();
}

export { API_URL };
