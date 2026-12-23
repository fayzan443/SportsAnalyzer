'use client';

import { FormEvent, useEffect, useState } from 'react';
import AdminShell from '@/components/AdminShell';
import RequireAuth from '@/components/RequireAuth';
import {
  fetchLibraryVideos,
  fetchSkills,
  fetchSports,
  presignProVideo,
  registerProVideo,
} from '@/lib/api';

type Sport = { id: string; name: string; slug: string };
type Skill = { id: string; name: string };
type LibraryVideo = { id: string; title: string; player_name?: string; duration_seconds?: number };

export default function LibraryPage() {
  const [title, setTitle] = useState('');
  const [sports, setSports] = useState<Sport[]>([]);
  const [skills, setSkills] = useState<Skill[]>([]);
  const [sportId, setSportId] = useState('');
  const [skillId, setSkillId] = useState('');
  const [playerName, setPlayerName] = useState('');
  const [file, setFile] = useState<File | null>(null);
  const [videos, setVideos] = useState<LibraryVideo[]>([]);
  const [loading, setLoading] = useState(false);
  const [message, setMessage] = useState('');
  const [error, setError] = useState('');

  useEffect(() => {
    fetchSports().then((data) => {
      setSports(data);
      if (data.length > 0) setSportId(data[0].id);
    });
    fetchLibraryVideos().then(setVideos);
  }, []);

  useEffect(() => {
    if (!sportId) return;
    fetchSkills(sportId).then((data) => {
      setSkills(data);
      setSkillId(data[0]?.id ?? '');
    });
  }, [sportId]);

  async function onUpload(e: FormEvent) {
    e.preventDefault();
    if (!file || !title || !sportId || !skillId) {
      setError('Title, sport, skill, and video file are required.');
      return;
    }
    setLoading(true);
    setError('');
    setMessage('');
    try {
      const presign = await presignProVideo(sportId, file.name);
      const uploadRes = await fetch(presign.upload_url, {
        method: 'PUT',
        body: file,
        headers: { 'Content-Type': file.type || 'video/mp4' },
      });
      if (!uploadRes.ok) throw new Error('Video upload failed');

      await registerProVideo({
        s3_key: presign.s3_key,
        title,
        sport_id: sportId,
        skill_id: skillId,
        player_name: playerName || undefined,
        duration_seconds: 30,
        is_featured: true,
      });

      setMessage('Video uploaded to EkkoU Pro Library.');
      setTitle('');
      setPlayerName('');
      setFile(null);
      setVideos(await fetchLibraryVideos());
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Upload failed');
    } finally {
      setLoading(false);
    }
  }

  return (
    <RequireAuth>
      <AdminShell title="Professional Video Library">
        <div style={{ background: '#fff', borderRadius: 16, padding: 24, marginBottom: 24 }}>
          <h2 style={{ margin: '0 0 16px', fontSize: 18 }}>Upload Pro Video</h2>
          {error && <div style={{ color: '#FF5252', marginBottom: 12, fontSize: 14 }}>{error}</div>}
          {message && <div style={{ color: '#00C853', marginBottom: 12, fontSize: 14 }}>{message}</div>}
          <form onSubmit={onUpload} style={{ display: 'grid', gap: 12, maxWidth: 480 }}>
            <input placeholder="Video Title" value={title} onChange={(e) => setTitle(e.target.value)} style={inputStyle} required />
            <input placeholder="Player Name (optional)" value={playerName} onChange={(e) => setPlayerName(e.target.value)} style={inputStyle} />
            <select value={sportId} onChange={(e) => setSportId(e.target.value)} style={inputStyle} required>
              {sports.map((s) => (
                <option key={s.id} value={s.id}>{s.name}</option>
              ))}
            </select>
            <select value={skillId} onChange={(e) => setSkillId(e.target.value)} style={inputStyle} required>
              {skills.map((sk) => (
                <option key={sk.id} value={sk.id}>{sk.name}</option>
              ))}
            </select>
            <input type="file" accept="video/*" style={inputStyle} onChange={(e) => setFile(e.target.files?.[0] ?? null)} required />
            <button type="submit" disabled={loading} style={{ ...inputStyle, background: '#CCFF00', color: '#0A0A0B', border: 'none', cursor: 'pointer', fontWeight: 700 }}>
              {loading ? 'Uploading...' : 'Upload to Library'}
            </button>
          </form>
        </div>

        <h2 style={{ fontSize: 18, marginBottom: 12 }}>Library Videos ({videos.length})</h2>
        <div style={{ display: 'grid', gap: 8 }}>
          {videos.map((v) => (
            <div key={v.id} style={{ background: '#fff', borderRadius: 12, padding: 16, display: 'flex', justifyContent: 'space-between' }}>
              <div>
                <div style={{ fontWeight: 600 }}>{v.title}</div>
                <div style={{ color: '#6B7280', fontSize: 13 }}>{v.player_name ?? 'EkkoU Pro'} • {v.duration_seconds ?? 0}s</div>
              </div>
            </div>
          ))}
          {videos.length === 0 && <p style={{ color: '#6B7280' }}>No pro videos yet. Upload one above or run seed_reference_videos.py.</p>}
        </div>
      </AdminShell>
    </RequireAuth>
  );
}

const inputStyle: React.CSSProperties = {
  padding: '10px 16px',
  borderRadius: 8,
  border: '1px solid #E5E7EB',
  fontSize: 14,
};
