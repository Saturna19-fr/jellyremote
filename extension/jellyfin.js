// Client minimal de l'API Jellyfin (auth + contrôle à distance des sessions).
const VERSION = chrome.runtime.getManifest().version;
export const TICKS = 1e7; // ticks Jellyfin par seconde

export async function getConfig() {
  return (await chrome.storage.local.get('config')).config ?? null;
}

async function deviceId() {
  let { deviceId } = await chrome.storage.local.get('deviceId');
  if (!deviceId) {
    deviceId = crypto.randomUUID();
    await chrome.storage.local.set({ deviceId });
  }
  return deviceId;
}

async function call(server, token, method, path, { query, body } = {}) {
  const url = new URL(server + path);
  for (const [k, v] of Object.entries(query ?? {})) url.searchParams.set(k, v);
  let auth = `MediaBrowser Client="JellyRemote", Device="Chrome", DeviceId="${await deviceId()}", Version="${VERSION}"`;
  if (token) auth += `, Token="${token}"`;
  const res = await fetch(url, {
    method,
    headers: { Authorization: auth, ...(body ? { 'Content-Type': 'application/json' } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  if (!res.ok) {
    const err = new Error(res.status === 401 ? 'Identifiants invalides ou session expirée' : `Erreur serveur (${res.status})`);
    err.status = res.status;
    throw err;
  }
  return res.status === 204 ? null : res.json().catch(() => null);
}

export async function login(server, username, password) {
  server = server.trim().replace(/\/+$/, '');
  if (!/^https?:\/\//.test(server)) server = 'http://' + server;
  const r = await call(server, null, 'POST', '/Users/AuthenticateByName', {
    body: { Username: username, Pw: password },
  });
  const config = { server, token: r.AccessToken, userId: r.User.Id };
  await chrome.storage.local.set({ config });
  return config;
}

export async function logout() {
  const cfg = await getConfig();
  if (cfg) await call(cfg.server, cfg.token, 'POST', '/Sessions/Logout').catch(() => {});
  await chrome.storage.local.remove(['config', 'sessionId']);
}

// Sessions pilotables (hors cette télécommande).
export async function getSessions(cfg) {
  const all = await call(cfg.server, cfg.token, 'GET', '/Sessions', {
    query: { ControllableByUserId: cfg.userId },
  });
  const me = await deviceId();
  return all.filter((s) => s.SupportsRemoteControl && s.DeviceId !== me);
}

// Session choisie par l'utilisateur, sinon celle qui lit quelque chose, sinon la première.
export function pickSession(sessions, preferredId) {
  return (
    sessions.find((s) => s.Id === preferredId) ??
    sessions.find((s) => s.NowPlayingItem) ??
    sessions[0] ??
    null
  );
}

// cmd: PlayPause | Stop | NextTrack | PreviousTrack | Seek (query: seekPositionTicks)
export function playstate(cfg, sessionId, cmd, query) {
  return call(cfg.server, cfg.token, 'POST', `/Sessions/${sessionId}/Playing/${cmd}`, { query });
}

// name: SetVolume (args: {Volume}) | ToggleMute ...
export function command(cfg, sessionId, name, args) {
  return call(cfg.server, cfg.token, 'POST', `/Sessions/${sessionId}/Command`, {
    body: { Name: name, Arguments: args ?? {} },
  });
}

export function imageUrl(cfg, item) {
  const id =
    (item.Type === 'Episode' && item.SeriesId) || (item.Type === 'Audio' && item.AlbumId) || item.Id;
  return `${cfg.server}/Items/${id}/Images/Primary?maxHeight=300`;
}
