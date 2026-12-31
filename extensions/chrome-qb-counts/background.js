const BASE = 'https://n8n.rezzentech.com';
const PAGES = {email: '/webhook/personal-lead-engine', whatsapp: '/webhook/quick-business-leads'};
const dayKey = () => new Intl.DateTimeFormat('en-CA', {timeZone: 'Asia/Dhaka', year: 'numeric', month: '2-digit', day: '2-digit'}).format(new Date());
let pending;

function parseCount(html, channel) {
  const title = html.match(/<title>\((\d+)\) (Emails|WhatsApp) today\s*\|/i);
  if (!title || title[2].toLowerCase() !== channel) throw new Error('Unexpected dashboard response');
  const count = Number(title[1]);
  if (!Number.isSafeInteger(count)) throw new Error('Invalid dashboard count');
  return count;
}

async function readCount(path, channel) {
  const response = await fetch(BASE + path, {credentials: 'include', cache: 'no-store', signal: AbortSignal.timeout(20000)});
  if (response.status === 401 || response.status === 403) throw new Error('Sign in to the dashboard, then refresh.');
  if (!response.ok) throw new Error('Dashboard unavailable (HTTP ' + response.status + ').');
  return parseCount(await response.text(), channel);
}

async function refresh() {
  if (pending) return pending;
  pending = (async () => {
    const startDay = dayKey();
    const results = await Promise.allSettled([readCount(PAGES.email, 'emails'), readCount(PAGES.whatsapp, 'whatsapp')]);
    const state = {day: startDay, checkedAt: Date.now(), counts: {}, errors: {}};
    for (const [i, key] of ['email', 'whatsapp'].entries()) {
      const result = results[i];
      if (result.status === 'fulfilled') state.counts[key] = result.value;
      else state.errors[key] = result.reason?.message || 'Connection failed.';
    }
    // Never display an old day's totals as today's after midnight.
    if (startDay !== dayKey()) {
      state.counts = {};
      state.errors = {email: 'Day changed. Refresh for today’s totals.', whatsapp: 'Day changed. Refresh for today’s totals.'};
    }
    await chrome.storage.local.set({state});
    const complete = Object.keys(state.errors).length === 0;
    const total = complete ? state.counts.email + state.counts.whatsapp : null;
    await chrome.action.setBadgeBackgroundColor({color: complete ? '#2563eb' : '#64748b'});
    await chrome.action.setBadgeText({text: complete ? (total > 999 ? '999+' : String(total)) : '!'});
    await chrome.action.setTitle({title: complete
      ? `QB today: ${state.counts.email} emails + ${state.counts.whatsapp} WhatsApp = ${total} total (Bangladesh time)`
      : 'QB counts unavailable — click to check dashboard login'});
    return state;
  })().finally(() => {pending = null;});
  return pending;
}

async function start() {
  await chrome.alarms.create('qb-counts', {periodInMinutes: 2});
  await refresh();
}
chrome.runtime.onInstalled.addListener(() => {void start();});
chrome.runtime.onStartup.addListener(() => {void start();});
chrome.alarms.onAlarm.addListener(alarm => {if (alarm.name === 'qb-counts') void refresh();});
chrome.runtime.onMessage.addListener((message, sender, respond) => {
  if (sender.id !== chrome.runtime.id || message?.type !== 'refresh') return;
  refresh().then(respond, () => respond({error: 'Could not refresh counts.'}));
  return true;
});
