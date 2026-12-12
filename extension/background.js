// Raccourcis clavier globaux (chrome://extensions/shortcuts).
import { getConfig, getSessions, pickSession, playstate } from './jellyfin.js';

const COMMANDS = { 'play-pause': 'PlayPause', next: 'NextTrack', previous: 'PreviousTrack' };

chrome.commands.onCommand.addListener(async (name) => {
  const cfg = await getConfig();
  if (!cfg || !COMMANDS[name]) return;
  const { sessionId } = await chrome.storage.local.get('sessionId');
  const session = pickSession(await getSessions(cfg), sessionId);
  if (session) await playstate(cfg, session.Id, COMMANDS[name]);
});
