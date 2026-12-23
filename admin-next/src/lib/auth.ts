const TOKEN_KEY = 'ekkou_admin_access';
const REFRESH_KEY = 'ekkou_admin_refresh';

export function getToken(): string | null {
  if (typeof window === 'undefined') return null;
  return localStorage.getItem(TOKEN_KEY);
}

export function getRefreshToken(): string | null {
  if (typeof window === 'undefined') return null;
  return localStorage.getItem(REFRESH_KEY);
}

export function setTokens(access: string, refresh: string) {
  localStorage.setItem(TOKEN_KEY, access);
  localStorage.setItem(REFRESH_KEY, refresh);
}

export function clearTokens() {
  localStorage.removeItem(TOKEN_KEY);
  localStorage.removeItem(REFRESH_KEY);
}

export function isAdminUser(user: { roles?: string[] } | null): boolean {
  const roles = user?.roles ?? [];
  return roles.some((r) => r === 'admin' || r === 'super_admin' || r === 'moderator');
}
