const job = $('Get Qualified Jobs').item.json;
const raw = String($json.html ?? job.description ?? '');
const text = raw.replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, ' ')
  .replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, ' ')
  .replace(/&#64;|&#x40;|&commat;/gi, '@')
  .replace(/&#46;|&#x2e;/gi, '.')
  .replace(/<a\b[^>]*href\s*=\s*["']mailto:([^"'?]+)[^"']*["'][^>]*>/gi, ' $1 ')
  .replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ');
const positive = /(?:send|submit|email)\s+(?:us\s+)?(?:your\s+)?(?:cv|resume|résumé|application)|apply\s+(?:by|via)\s+email|(?:recruitment|career|job)\s+(?:inquiries|enquiries)/i;
const restricted = /do not (?:send|email)|no unsolicited|accommodation|disability assistance|technical support|privacy|only (?:apply|applications) (?:via|through)|applications? (?:must|should) be (?:submitted|made) (?:via|through)/i;
const candidates = [];
for (const match of text.matchAll(/[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}/gi)) {
  const email = match[0].toLowerCase();
  const context = text.slice(Math.max(0, match.index - 250), match.index + email.length + 250);
  if (/^(support|security|privacy|abuse|legal|billing|press|media|noreply|no-reply|sales|accessibility|accommodation)@/i.test(email)) continue;
  if (!positive.test(context) || restricted.test(context)) continue;
  candidates.push({email, context: context.slice(0, 500)});
}
const unique = [...new Map(candidates.map(x => [x.email, x])).values()];
// Multiple published recipients need a reviewer to choose; never guess one.
const best = unique.length === 1 ? unique[0] : null;
return {json: {...job, job_id: job.id, published_contact_found: !!best,
  contact_email: best?.email || null, contact_source_url: job.url,
  contact_source: 'jd_parsed', contact_status: best ? 'pending_review' : 'pending',
  contact_score: best ? 90 : 0, verification_status: 'unverified',
  contact_kind: best && /^(hr|careers?|jobs?|recruiting|recruitment|talent|hiring)@/i.test(best.email) ? 'role_based' : 'named',
  contact_evidence: best?.context || '', published_candidates: unique}};
