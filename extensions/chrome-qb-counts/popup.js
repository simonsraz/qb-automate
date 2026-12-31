const button = document.getElementById('refresh');
const dayKey = () => new Intl.DateTimeFormat('en-CA', {timeZone: 'Asia/Dhaka', year: 'numeric', month: '2-digit', day: '2-digit'}).format(new Date());
function draw(state) {
  const current = state?.day === dayKey();
  for (const key of ['email', 'whatsapp']) document.getElementById(key).textContent = current && Number.isInteger(state.counts?.[key]) ? state.counts[key] : '—';
  const errors = Object.values(state?.errors || {});
  document.getElementById('status').textContent = state?.error || (errors.length ? [...new Set(errors)].join(' ') : current
    ? 'Updated ' + new Date(state.checkedAt).toLocaleTimeString([], {hour: '2-digit', minute: '2-digit'})
    : 'Checking today’s totals…');
}
async function refresh() {
  button.disabled = true;
  try {draw(await chrome.runtime.sendMessage({type: 'refresh'}));}
  catch {document.getElementById('status').textContent = 'Could not refresh. Try again.';}
  finally {button.disabled = false;}
}
chrome.storage.local.get('state').then(({state}) => {draw(state); return refresh();});
button.addEventListener('click', refresh);
