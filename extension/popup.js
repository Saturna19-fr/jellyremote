import * as jf from './jellyfin.js';

const $ = (id) => document.getElementById(id);
let cfg = null;
let session = null;
let seeking = false;
let volumeHeldUntil = 0;
// Le client web ne remonte sa position que toutes les ~10 s : on interpole entre deux rapports.
let base = { key: '', pos: 0, at: 0 };

const fmt = (s) => {
  s = Math.max(0, Math.floor(s));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const sec = String(s % 60).padStart(2, '0');
  return h ? `${h}:${String(m).padStart(2, '0')}:${sec}` : `${m}:${sec}`;
};

const duration = () => (session?.NowPlayingItem?.RunTimeTicks ?? 0) / jf.TICKS;
function position() {
  if (!session?.NowPlayingItem) return 0;
  const elapsed = session.PlayState?.IsPaused ? 0 : (Date.now() - base.at) / 1000;
  return Math.min(base.pos + elapsed, duration() || Infinity);
}

function showError(e) {
  $('error').textContent = e?.message ?? '';
  $('error').hidden = !e;
}

function show(loggedIn) {
  $('login').hidden = loggedIn;
  $('remote').hidden = !loggedIn;
}

function subtitle(item) {
  if (item.Type === 'Episode') {
    const ep = item.ParentIndexNumber != null && item.IndexNumber != null ? ` · S${item.ParentIndexNumber}E${item.IndexNumber}` : '';
    return (item.SeriesName ?? '') + ep;
  }
  if (item.Artists?.length) return item.Artists.join(', ');
  return item.ProductionYear ?? '';
}

function renderSessions(sessions) {
  const sel = $('sessions');
  sel.replaceChildren(
    ...sessions.map((s) => new Option(`${s.DeviceName} (${s.Client})`, s.Id, false, s.Id === session?.Id)),
  );
  if (!sessions.length) sel.add(new Option('Aucun appareil'));
}

function render() {
  const item = session?.NowPlayingItem;
  $('player').hidden = !item;
  $('empty').hidden = !!item;
  if (!item) return;
  const ps = session.PlayState ?? {};
  const art = jf.imageUrl(cfg, item);
  if ($('art').src !== art) $('art').src = art;
  $('title').textContent = item.Name ?? '';
  $('subtitle').textContent = subtitle(item);
  $('playpause').textContent = ps.IsPaused ? '▶' : '⏸';
  $('mute').textContent = ps.IsMuted ? '🔇' : '🔊';
  if (Date.now() > volumeHeldUntil) $('volume').value = ps.VolumeLevel ?? 100;
  $('seek').max = Math.floor(duration());
  $('dur').textContent = fmt(duration());
  tick();
}

function tick() {
  if (!session?.NowPlayingItem) return;
  if (!seeking) $('seek').value = position();
  $('pos').textContent = fmt(seeking ? +$('seek').value : position());
}

async function refresh() {
  try {
    const sessions = await jf.getSessions(cfg);
    const { sessionId } = await chrome.storage.local.get('sessionId');
    session = jf.pickSession(sessions, sessionId);
    const ps = session?.PlayState ?? {};
    const pos = (ps.PositionTicks ?? 0) / jf.TICKS;
    const key = `${session?.Id}|${session?.NowPlayingItem?.Id}|${ps.IsPaused}|${ps.PositionTicks}`;
    if (key !== base.key) base = { key, pos, at: Date.now() };
    renderSessions(sessions);
    render();
    showError(null);
  } catch (e) {
    if (e.status === 401) {
      await jf.logout();
      cfg = null;
      show(false);
    }
    showError(e);
  }
}

async function send(fn) {
  if (!session) return;
  try {
    await fn(session.Id);
    setTimeout(refresh, 300);
  } catch (e) {
    showError(e);
  }
}

function seekTo(seconds) {
  seconds = Math.max(0, Math.min(seconds, duration() || seconds));
  base = { ...base, pos: seconds, at: Date.now() };
  tick();
  send((id) => jf.playstate(cfg, id, 'Seek', { seekPositionTicks: Math.round(seconds * jf.TICKS) }));
}

$('login').addEventListener('submit', async (e) => {
  e.preventDefault();
  try {
    cfg = await jf.login($('server').value, $('username').value, $('password').value);
    $('password').value = '';
    show(true);
    await refresh();
  } catch (err) {
    showError(err);
  }
});

$('logout').onclick = async () => {
  await jf.logout();
  cfg = session = null;
  show(false);
};

$('sessions').onchange = async (e) => {
  await chrome.storage.local.set({ sessionId: e.target.value });
  refresh();
};

for (const b of document.querySelectorAll('[data-cmd]')) {
  b.onclick = () => send((id) => jf.playstate(cfg, id, b.dataset.cmd));
}
$('playpause').onclick = () => send((id) => jf.playstate(cfg, id, 'PlayPause'));
$('back').onclick = () => seekTo(position() - 10);
$('fwd').onclick = () => seekTo(position() + 30);
$('seek').oninput = () => { seeking = true; tick(); };
$('seek').onchange = (e) => { seeking = false; seekTo(+e.target.value); };
$('mute').onclick = () => send((id) => jf.command(cfg, id, 'ToggleMute'));
$('volume').oninput = () => { volumeHeldUntil = Date.now() + 2000; };
$('volume').onchange = (e) => send((id) => jf.command(cfg, id, 'SetVolume', { Volume: String(e.target.value) }));

cfg = await jf.getConfig();
show(!!cfg);
if (cfg) refresh();
setInterval(() => cfg && refresh(), 1000);
setInterval(tick, 500);
