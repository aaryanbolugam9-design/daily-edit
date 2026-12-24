// The Pulse: runs on GitHub after fetch.ps1 in every update. Collects world, crime, mystery, official and social
// sources, joins them with the existing sections, and writes data/pulse.json. No packages needed (Node 20+).
import fs from 'node:fs';
import path from 'node:path';
import * as L from './lib.mjs';

const ROOT = process.argv[2] || process.cwd(), DATA = path.join(ROOT, 'data'), HERE = path.dirname(new URL(import.meta.url).pathname.replace(/^\/(\w:)/, '$1'));
const NOW = process.env.DE_NOW ? Date.parse(process.env.DE_NOW) : Date.now(), ISO = new Date(NOW).toISOString();
const env = process.env, read = (f, d) => { try { return JSON.parse(fs.readFileSync(path.join(DATA, f), 'utf8').replace(/^\uFEFF/, '')); } catch { return d; } };
const write = (f, o) => { const p = path.join(DATA, f); fs.writeFileSync(p + '.tmp', JSON.stringify(o)); fs.renameSync(p + '.tmp', p); };
const st = Object.assign({ events: [], src: {}, urls: {}, tr: {}, trDay: {}, briefs: [], alerts: [], sent: {}, rel: {}, vid: {}, turn: 0 }, read('pulse-state.json', {}));
const boot = !Object.keys(st.urls).length;     // very first run: nothing may be called "new"
const ago = h => new Date(NOW - h * 36e5).toISOString();
const DESKS = ['ai', 'fashion', 'sneakers', 'fragrance', 'watches', 'screen', 'anime', 'f1'];

/* ---------------- network: limited, polite, and one failure never stops the rest ---------------- */
const UA = 'TheDailyEdit/1.0 (personal news reader)', UA2 = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36';
async function get(url, { headers = {}, ms = 20000, method = 'GET', body } = {}) {
  const r = await fetch(url, { method, body, headers: { 'user-agent': UA, 'accept-language': 'en-US,en;q=0.9', ...headers }, signal: AbortSignal.timeout(ms) });
  return r;
}
async function pool(list, n, fn) { const q = [...list]; await Promise.all(Array.from({ length: n }, async () => { while (q.length) { const x = q.shift(); try { await fn(x); } catch (e) { console.log('step failed', String(e).slice(0, 160)); } } })); }
const health = [];
function note(id, h, ok, count, err = '', status = '') {
  const s = st.src[id] = st.src[id] || {}; if (ok) { s.last = ISO; s.fails = 0; if (count != null) s.count = count; s.err = ''; } else { s.fails = (s.fails || 0) + 1; s.err = String(err).slice(0, 120); }
  s.st = status || (ok ? (s.count > 0 ? 'CONNECTED' : 'LIMITED') : /429/.test(err) ? 'RATE LIMITED' : 'TEMPORARILY UNAVAILABLE');
  health.push({ n: h.n, type: h.type, cat: h.cat, c: h.c || '', st: s.st, last: s.last || null, count: s.count || 0, every: h.every || 10, err: s.err || '' });
}
const items = [], posts = [];   // items = articles; posts = public posts with real engagement numbers
const mk = (o) => {
  const title = L.redact(o.title), summary = L.redact(o.summary || ''), nu = L.normUrl(o.url); if (!title || !nu || !o.published) return null;
  return { nu, url: o.url, title, summary, image: o.image || '', source: o.source, trust: o.trust || 'N', sc: o.sc || '', lang: o.lang || 'en', published: o.published, found: ISO, kind: o.kind || 'news', cats: o.cats || [], by: o.by || '', approx: o.approx, tags: o.tags || [], tok: L.tokens(title) };
};
const NOISE = /\b(horoscope|zodiac|crossword|wordle|lottery (results?|numbers|ticket)|how to watch|vs\.? [A-Z].*(score|live|prediction|odds)|dream11|playing XI|coupon|promo code|best deals|recipe|quote of the day|panchang|weekly quiz)\b/i;
const SPORT = /\b(cricket|IPL|test match|premier league|la liga|bundesliga|serie a|NFL|NBA|MLB|NHL|UFC|WWE|touchdown|quarterback|wickets?|batter|midfielder|striker|grand slam|ATP|WTA|playoffs?|innings|goalkeeper|semi-?finals?|Champions League|World Cup|Olympics?|coach)\b/i;

/* ---------------- 1. news feeds ---------------- */
const feeds = [];
for (const f of ['sources.txt', 'my-feeds.txt']) {
  const p = path.join(HERE, f); if (!fs.existsSync(p)) continue;
  for (const l of fs.readFileSync(p, 'utf8').split(/\r?\n/)) { if (!l.trim() || l[0] === '#') continue; const [t, n, c, lang, tags, u] = l.split('|').map(x => x.trim()); if (L.safeUrl(u)) feeds.push({ t: 'WNLSOFT'.includes(t) ? t : 'N', n, c, lang, tags: tags === '-' ? [] : tags.split(','), u, mine: f[0] === 'm' }); }
}
const TT = { W: 'News: wire, public broadcaster or paper of record', N: 'News outlet', L: 'Local news', S: 'Specialist publication', O: 'Official body', F: 'Fact checker', T: 'Tabloid and gossip' };
await pool(feeds, 28, async f => {
  const id = 'f:' + f.u, s = st.src[id] = st.src[id] || {}, h = { n: f.n, type: f.mine ? 'Your own feed' : TT[f.t], cat: f.tags[0] ? (L.CATS[f.tags[0]] || f.tags[0]) : 'World news', c: f.c };
  // a source that keeps failing is asked less and less often (up to every 6 hours)
  if (s.fails >= 3 && s.tried && NOW - s.tried < Math.min(6 * 36e5, 10 * 6e4 * 2 ** (s.fails - 2))) { health.push({ n: h.n, type: h.type, cat: h.cat, c: h.c, st: s.st || 'TEMPORARILY UNAVAILABLE', last: s.last || null, count: s.count || 0, every: 10, err: s.err || '' }); return; }
  s.tried = NOW;
  let r, err = '';
  for (let i = 0; i < 2; i++) {
    try { r = await get(f.u, { headers: { ...((i ? !s.b : s.b) ? { 'user-agent': UA2 } : {}), ...(s.et ? { 'if-none-match': s.et } : {}), ...(s.lm ? { 'if-modified-since': s.lm } : {}) } }); if (r.status < 400) { if (i) s.b = s.b ? 0 : 1; break; } if (r.status === 404 || r.status === 410 || r.status === 429) break; err = 'HTTP ' + r.status; } catch (e) { r = null; err = e.name === 'TimeoutError' ? 'Took too long to answer' : 'Could not connect'; }
    await new Promise(q => setTimeout(q, 1200));
  }
  if (r?.status === 304) { note(id, h, true, null); return; }
  if (!r || !r.ok) { note(id, h, false, 0, r ? 'HTTP ' + r.status : err); return; }
  const buf = Buffer.from(await r.arrayBuffer()); let xml = buf.toString('utf8'); const enc = xml.slice(0, 200).match(/encoding=["']([\w-]+)/i); if (enc && !/utf-?8/i.test(enc[1])) try { xml = new TextDecoder(enc[1]).decode(buf); } catch { }
  const got = L.parseFeed(xml, NOW); s.et = r.headers.get('etag') || ''; s.lm = r.headers.get('last-modified') || '';
  let n = 0;
  for (const a of got) {
    if (!a.published || a.published < ago(24 * 4) || NOISE.test(a.title)) continue;
    const yr = a.url.match(/\/(20\d\d)\/(\d\d)\//); if (yr && Date.UTC(+yr[1], +yr[2] - 1, 28) < NOW - 60 * 864e5) continue;   // an old story republished
    if (SPORT.test(a.title) && !/\b(murder|arrest|dies|dead|killed|death|charged|police)\b/i.test(a.title)) continue;
    const it = mk({ ...a, source: f.n, trust: f.t, sc: f.c, lang: f.lang, tags: f.tags }); if (it) { items.push(it); n++; }
  }
  note(id, h, true, got.length ? Math.max(n, 0) : 0, got.length ? '' : 'The feed was empty'); s.count = n; health[health.length - 1].count = n; if (got.length && !n) health[health.length - 1].st = s.st = 'CONNECTED', health[health.length - 1].err = 'Working, but nothing new in the last 4 days';
  if (!got.length) { s.et = s.lm = ''; health[health.length - 1].err = 'No stories could be read from it'; }
});

/* ---------------- 2. open services and official data ---------------- */
const jget = async (u, o) => { const r = await get(u, o); if (!r.ok) throw new Error('HTTP ' + r.status); return r.json(); };
async function service(id, h, fn) { try { const n = await fn(); note('s:' + id, h, true, n); return true; } catch (e) { note('s:' + id, h, false, 0, String(e.message || e)); return false; } }
const locked = (n, type, cat, status, why) => health.push({ n, type, cat, c: '', st: status, last: null, count: 0, every: 0, err: why });
const post = (p, title, link, n, time, extra = {}) => { const t = L.parseDate(time, NOW), u = L.safeUrl(link); if (!t || !u || !title) return; posts.push({ id: p + ':' + (extra.id || L.hash(extra.home || u)), p, title: L.redact(L.clean(title, 220)), url: u, home: L.safeUrl(extra.home) || u, n: Math.round(n), t, by: L.clean(extra.by || '', 60), image: extra.image || '', summary: L.redact(L.clean(extra.summary || '', 320)), cats: extra.cats || [], lang: extra.lang || 'en' }); };
const AIW = /\b(A\.?I|artificial intelligence|LLMs?|GPT[\w.-]*|OpenAI|Claude|Anthropic|Gemini|DeepSeek|Mistral|Qwen|Llama|Grok|DeepMind|neural|transformer|diffusion|agents?)\b/;
const topic = t => AIW.test(t) ? ['ai'] : ['internet'];
const wiki = { otd: [], read: [] }, trends = [], cases = [], models = [], repos = [];

await Promise.all([
  service('hn', { n: 'Hacker News', type: 'Community', cat: 'Technology' }, async () => {
    const j = await jget('https://hn.algolia.com/api/v1/search?tags=front_page&hitsPerPage=60'); for (const x of j.hits) post('Hacker News', x.title, x.url || 'https://news.ycombinator.com/item?id=' + x.objectID, (x.points || 0) + (x.num_comments || 0), x.created_at, { id: x.objectID, home: 'https://news.ycombinator.com/item?id=' + x.objectID, by: x.author, cats: topic(x.title) }); return j.hits.length;
  }),
  service('masto', { n: 'Mastodon', type: 'Social network', cat: 'All topics' }, async () => {
    const j = await jget('https://mastodon.social/api/v1/trends/links?limit=20'); for (const x of j) if (/^en|^$/.test(x.language || '')) post('Mastodon', x.title, x.url, (x.history || []).slice(0, 2).reduce((a, d) => a + +d.uses, 0), x.published_at || ISO, { by: x.provider_name, image: L.goodImg(x.image), summary: x.description, cats: AIW.test(x.title) ? ['ai'] : [] });
    const s = await jget('https://mastodon.social/api/v1/trends/statuses?limit=20'); let n = 0; for (const x of s) if (x.language === 'en' && !x.sensitive) { const t = L.clean(x.content, 200); if (t.length > 40) { post('Mastodon', t, x.url, x.reblogs_count + x.favourites_count + x.replies_count, x.created_at, { id: x.id, by: x.account?.acct, cats: topic(t) }); n++; } } return j.length + n;
  }),
  service('bsky', { n: 'Bluesky', type: 'Social network', cat: 'All topics' }, async () => {
    const who = ['nytimes.com', 'washingtonpost.com', 'npr.org', 'reuters.com', 'apnews.com', 'cnn.com', 'bloomberg.com', 'theguardian.com', 'aljazeera.com', 'bbcnewsnight.bsky.social', 'financialtimes.com', 'propublica.org', 'bellingcat.com', 'wired.com', '404media.co', 'theverge.com', 'arstechnica.com', 'deadline.com', 'crunchyroll.com', 'nasa.gov', 'newscientist.com', 'smithsonianmag.bsky.social', 'thehindu.com', 'scroll.in']; let n = 0, bad = 0;
    await pool(who, 8, async w => {
      let j; try { j = await jget(`https://public.api.bsky.app/xrpc/app.bsky.feed.getAuthorFeed?actor=${w}&limit=20&filter=posts_no_replies`); } catch { bad++; return; }
      for (const f of j.feed || []) { const p = f.post; if (f.reason || !p?.record?.text || p.labels?.length) continue; const x = p.embed?.external; if (p.record.createdAt < ago(48)) continue; const home = `https://bsky.app/profile/${p.author.handle}/post/${p.uri.split('/').pop()}`; post('Bluesky', x?.title || L.clean(p.record.text, 200), x?.uri || home, (p.likeCount || 0) + (p.repostCount || 0) + (p.replyCount || 0) + (p.quoteCount || 0), p.record.createdAt, { id: p.cid, home, by: p.author.displayName || p.author.handle, image: L.goodImg(x?.thumb), summary: p.record.text }); n++; }
    }); if (!n) throw new Error('No posts could be read'); return n;
  }),
  service('lemmy', { n: 'Lemmy', type: 'Community', cat: 'All topics' }, async () => {
    let n = 0; for (const c of ['world@lemmy.world', 'news@lemmy.world', 'technology@lemmy.world', 'nottheonion@lemmy.world', 'science@lemmy.world']) { const j = await jget(`https://lemmy.world/api/v3/post/list?sort=Hot&limit=20&community_name=${c}`); for (const x of j.posts || []) { if (x.post.nsfw || x.post.removed) continue; const [k] = c.split('@'); post('Lemmy', x.post.name, x.post.url || x.post.ap_id, x.counts.upvotes + x.counts.comments, x.post.published, { id: String(x.post.id), home: 'https://lemmy.world/post/' + x.post.id, by: 'c/' + k, cats: k === 'technology' ? topic(x.post.name) : k === 'nottheonion' ? ['strange'] : [] }); n++; } } return n;
  }),
  service('trends', { n: 'Google Trends', type: 'Search interest', cat: 'All topics' }, async () => {
    let n = 0; for (const g of ['IN', 'US', 'GB', 'AU', 'CA']) { const r = await get('https://trends.google.com/trending/rss?geo=' + g); if (!r.ok) throw new Error('HTTP ' + r.status); const x = await r.text(); for (const a of x.matchAll(/<item>([\s\S]*?)<\/item>/g)) { const q = L.clean((a[1].match(/<title>([\s\S]*?)<\/title>/) || [])[1], 80), tr = L.clean((a[1].match(/<ht:approx_traffic>([\s\S]*?)<\//) || [])[1], 20); if (q && !NOISE.test(q)) { trends.push({ q, g, tr, tok: L.tokens(q) }); n++; } } } return n;
  }),
  service('wiki', { n: 'Wikipedia', type: 'Reference', cat: 'History and most read' }, async () => {
    const d = L.ist(NOW).day.replace(/-/g, '/'); const h = { headers: { 'user-agent': 'TheDailyEdit/1.0 (personal news reader)' } }; const j = await jget('https://en.wikipedia.org/api/rest_v1/feed/featured/' + d, h);
    wiki.otd = (j.onthisday || []).slice(0, 12).map(x => ({ y: x.year, t: L.clean(x.text, 260), u: L.safeUrl(x.pages?.[0]?.content_urls?.desktop?.page), i: L.safeUrl(x.pages?.[0]?.thumbnail?.source) })).filter(x => x.u);
    wiki.read = (j.mostread?.articles || []).filter(x => !/^(Main_Page|Special:|Wikipedia:)/.test(x.title)).slice(0, 12).map(x => ({ t: L.clean(x.titles?.normalized || x.title, 90), d: L.clean(x.description, 120), v: x.views, u: L.safeUrl(x.content_urls?.desktop?.page) })).filter(x => x.u); return wiki.otd.length + wiki.read.length;
  }),
  service('usgs', { n: 'USGS Earthquakes', type: 'Official body', cat: 'Natural Disasters', c: 'US' }, async () => {
    const j = await jget('https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/4.5_week.geojson'); let n = 0; for (const f of j.features) { const p = f.properties; if (p.mag < 5.3) continue; const it = mk({ title: `Magnitude ${p.mag.toFixed(1)} earthquake: ${p.place}`, summary: `Recorded by the US Geological Survey at a depth of ${Math.round(f.geometry.coordinates[2])} km.${p.tsunami ? ' A tsunami information page was issued.' : ''}${p.felt ? ` ${p.felt} people reported feeling it.` : ''}`, url: p.url, published: new Date(p.time).toISOString(), source: 'USGS', trust: 'O', sc: 'US', tags: ['disaster'] }); if (it) { it.mag = p.mag; items.push(it); n++; } } return n;
  }),
  service('hf', { n: 'Hugging Face', type: 'Official API', cat: 'AI models' }, async () => {
    const j = await jget('https://huggingface.co/api/models?sort=trendingScore&direction=-1&limit=30&full=true'); for (const x of j) models.push({ id: x.id, by: x.id.split('/')[0], made: x.createdAt, likes: x.likes, dl: x.downloads, task: x.pipeline_tag || '', lic: (x.tags || []).find(t => t.startsWith('license:'))?.slice(8) || '', u: 'https://huggingface.co/' + x.id }); return j.length;
  }),
  service('gh', { n: 'GitHub', type: 'Official API', cat: 'New open-source projects' }, async () => {
    const j = await jget(`https://api.github.com/search/repositories?q=created:%3E${ago(24 * 7).slice(0, 10)}&sort=stars&order=desc&per_page=25`, { headers: { accept: 'application/vnd.github+json', ...(env.GITHUB_TOKEN ? { authorization: 'Bearer ' + env.GITHUB_TOKEN } : {}) } }); for (const x of j.items) repos.push({ n: x.full_name, d: L.clean(x.description, 160), s: x.stargazers_count, l: x.language || '', u: x.html_url, made: x.created_at }); return j.items.length;
  }),
  service('fbi', { n: 'FBI public appeals', type: 'Official body', cat: 'Missing and unsolved cases', c: 'US' }, async () => {
    const j = await jget('https://api.fbi.gov/wanted/v1/list?pageSize=50&sort_on=modified&sort_order=desc'); for (const x of j.items || []) { const s = (x.subjects || []).join(', '); if (/missing|seeking|ViCAP|unidentified|kidnap/i.test(s + (x.poster_classification || ''))) cases.push({ t: L.redact(L.clean(x.title, 120)), k: L.clean(s, 80) || 'Public appeal', d: L.redact(L.clean(x.description, 180)), m: L.parseDate(x.modified, NOW) || L.parseDate(x.publication, NOW), u: L.safeUrl(x.url) }); } return cases.length;
  }),
  // GDELT watches local outlets in dozens of languages; its limit is one request every five seconds, so two questions a run, in turn
  service('gdelt', { n: 'GDELT', type: 'Global news index', cat: 'Local news worldwide', every: 10 }, async () => {
    const Q = ['(murder OR homicide) sourcelang:english', '("cold case" OR "unsolved murder" OR "mystery solved")', '("death threat" OR "death threats") sourcelang:english', '("missing person" OR "went missing" OR disappearance) sourcelang:english', '(mysterious OR unexplained) discovery sourcelang:english', '(archaeologists OR excavation) discovery sourcelang:english', '(earthquake OR flood OR landslide OR cyclone) sourcecountry:india', 'hyderabad sourcecountry:india', '(asesinato OR homicidio) sourcelang:spanish', '(assassinato OR homicidio) sourcelang:portuguese', '(meurtre OR assassinat) sourcelang:french', '(Mord OR Ermittlungen) sourcelang:german', '(bizarre OR "never seen before") sourcelang:english', '(scandal OR whistleblower) company sourcelang:english'];
    const LG = { English: 'en', Spanish: 'es', Portuguese: 'pt', French: 'fr', German: 'de', Italian: 'it', Hindi: 'hi', Telugu: 'te', Arabic: 'ar', Russian: 'ru', Japanese: 'ja', Chinese: 'zh', Korean: 'ko', Turkish: 'tr', Indonesian: 'id' }, CC = Object.fromEntries(Object.entries(L.PLACES).map(([k, v]) => [v[0], k])); let n = 0, done = 0, last = '';
    for (let i = 0; i < 2 && !done; i++) { const q = Q[i ? (st.turn - 1) % Q.length : st.turn++ % Q.length]; if (i) await new Promise(r => setTimeout(r, 12000)); try { const r = await get(`https://api.gdeltproject.org/api/v2/doc/doc?query=${encodeURIComponent(q)}&mode=artlist&maxrecords=40&timespan=12h&sort=datedesc&format=json`, { ms: 25000 }); const t = await r.text(); if (!r.ok || t[0] !== '{') throw new Error('HTTP ' + (r.ok ? 429 : r.status)); done++; for (const a of JSON.parse(t).articles || []) { const d = a.seendate?.replace(/(\d{4})(\d\d)(\d\d)T(\d\d)(\d\d)(\d\d)Z/, '$1-$2-$3T$4:$5:$6Z'); if (NOISE.test(a.title) || SPORT.test(a.title)) continue; const it = mk({ title: L.clean(a.title, 220).replace(/\s+([,.:;?!'’])/g, '$1').replace(/\s*[|–-]\s*[^|–-]{2,30}$/, ''), url: L.safeUrl(a.url), image: L.goodImg(a.socialimage), published: L.parseDate(d, NOW), source: a.domain, trust: 'L', sc: CC[a.sourcecountry] || '', lang: LG[a.language] || 'xx', approx: 1 }); if (it) { items.push(it); n++; } } } catch (e) { last = e.message; } } if (!done) throw new Error(last); return n;
  }),
  env.REDDIT_CLIENT_ID && env.REDDIT_CLIENT_SECRET ? service('reddit', { n: 'Reddit', type: 'Community', cat: 'All topics' }, async () => {
    const ua = 'web:the-daily-edit:v1 (personal news reader)', a = await jget('https://www.reddit.com/api/v1/access_token', { method: 'POST', body: 'grant_type=client_credentials', headers: { 'user-agent': ua, 'content-type': 'application/x-www-form-urlencoded', authorization: 'Basic ' + Buffer.from(env.REDDIT_CLIENT_ID + ':' + env.REDDIT_CLIENT_SECRET).toString('base64') } });
    const SUB = { worldnews: [], news: [], india: ['india'], hyderabad: ['india'], TrueCrime: ['crime'], UnresolvedMysteries: ['unsolved'], InternetMysteries: ['unsolved', 'internet'], interestingasfuck: ['internet'], OutOfTheLoop: ['internet'], technology: ['ai'], artificial: ['ai'], LocalLLaMA: ['ai'], OpenAI: ['ai'], ChatGPT: ['ai'], ClaudeAI: ['ai'], MachineLearning: ['ai'], fashion: ['fashion'], streetwear: ['sneakers'], Sneakers: ['sneakers'], fragrance: ['fragrance'], Perfumes: ['fragrance'], Watches: ['watches'], rolex: ['watches'] }; let n = 0;
    await pool(Object.keys(SUB), 4, async s => { const j = await jget(`https://oauth.reddit.com/r/${s}/rising?limit=15`, { headers: { 'user-agent': ua, authorization: 'Bearer ' + a.access_token } }); for (const { data: x } of j.data.children) { if (x.over_18 || x.stickied) continue; post('Reddit', x.title, x.is_self ? 'https://www.reddit.com' + x.permalink : x.url, x.score + x.num_comments, new Date(x.created_utc * 1000).toISOString(), { id: x.id, home: 'https://www.reddit.com' + x.permalink, by: 'r/' + s, cats: SUB[s], summary: x.selftext }); n++; } }); return n;
  }) : locked('Reddit', 'Community', 'All topics', 'API KEY REQUIRED', 'Reddit blocks servers without a key. Add REDDIT_CLIENT_ID and REDDIT_CLIENT_SECRET to switch it on.'),
  env.X_BEARER_TOKEN ? service('x', { n: 'X / Twitter', type: 'Social network', cat: 'Breaking news' }, async () => {
    const j = await jget('https://api.x.com/2/tweets/search/recent?max_results=50&tweet.fields=created_at,public_metrics,entities&expansions=author_id&user.fields=username,name&query=' + encodeURIComponent('(breaking OR "just in" OR announcing) is:verified has:links lang:en -is:retweet -is:reply'), { headers: { authorization: 'Bearer ' + env.X_BEARER_TOKEN } }); const U = Object.fromEntries((j.includes?.users || []).map(u => [u.id, u])); for (const x of j.data || []) { const m = x.public_metrics, u = U[x.author_id] || {}; const home = `https://x.com/${u.username}/status/${x.id}`; post('X', L.clean(x.text.replace(/https?:\/\/\S+/g, ''), 200), x.entities?.urls?.[0]?.expanded_url || home, m.like_count + m.retweet_count + m.reply_count, x.created_at, { id: x.id, home, by: u.name, cats: topic(x.text) }); } return (j.data || []).length;
  }) : locked('X / Twitter', 'Social network', 'Breaking news', 'API KEY REQUIRED', 'X charges for reading posts. Add X_BEARER_TOKEN to switch it on.'),
  ...[['GUARDIAN_API_KEY', 'The Guardian Open Platform', k => `https://content.guardianapis.com/search?api-key=${k}&page-size=50&order-by=newest&show-fields=trailText,thumbnail`, j => j.response.results.map(x => ({ title: x.webTitle, url: x.webUrl, published: x.webPublicationDate, summary: x.fields?.trailText, image: x.fields?.thumbnail, source: 'The Guardian', trust: 'W', sc: 'GB' }))],
  ['NEWSAPI_KEY', 'NewsAPI', k => `https://newsapi.org/v2/top-headlines?language=en&pageSize=100&apiKey=${k}`, j => j.articles.map(x => ({ title: x.title, url: x.url, published: x.publishedAt, summary: x.description, image: x.urlToImage, source: x.source?.name || 'NewsAPI' }))],
  ['NEWSDATA_KEY', 'NewsData.io', k => `https://newsdata.io/api/1/latest?language=en&apikey=${k}`, j => j.results.map(x => ({ title: x.title, url: x.link, published: x.pubDate, summary: x.description, image: x.image_url, source: x.source_name || x.source_id }))],
  ['MEDIASTACK_KEY', 'Mediastack', k => `http://api.mediastack.com/v1/news?languages=en&limit=100&sort=published_desc&access_key=${k}`, j => j.data.map(x => ({ title: x.title, url: x.url, published: x.published_at, summary: x.description, image: x.image, source: x.source }))]
  ].map(([k, n, u, f]) => env[k] ? service(k, { n, type: 'News API', cat: 'World news' }, async () => { const l = f(await jget(u(env[k]))); let c = 0; for (const x of l) { const it = mk({ ...x, title: L.clean(x.title, 220), summary: L.clean(x.summary, 320), url: L.safeUrl(x.url), image: L.goodImg(x.image), published: L.parseDate(x.published, NOW) }); if (it) { items.push(it); c++; } } return c; }) : locked(n, 'News API', 'World news', 'API KEY REQUIRED', `Optional. Add ${k} to switch it on.`))
]);
for (const [n, c, w] of [['Instagram', 'Social network', 'Only shows posts to signed-in users'], ['Facebook', 'Social network', 'Needs approval from Meta'], ['Threads', 'Social network', 'Needs approval from Meta'], ['TikTok', 'Social network', 'Needs approval from TikTok'], ['LinkedIn', 'Social network', 'Needs approval from LinkedIn'], ['Telegram channels', 'Social network', 'Needs a Telegram account and permission'], ['Event Registry', 'News API', 'Paid service, not connected']]) locked(n, c, 'All topics', 'AUTHORISATION REQUIRED', w);
for (const n of ['Reuters', 'Associated Press']) locked(n, 'News: wire', 'World news', 'AUTHORISATION REQUIRED', 'Has no free public feed. Its reports still arrive through other outlets, which are credited to it.');

/* ---------------- 3. the existing sections join the same engine ---------------- */
const ed = read('edition.json', null); const seen = (u, pub) => { const k = L.hash(L.normUrl(u)); if (!st.urls[k]) st.urls[k] = boot ? (pub || ISO) : ISO; return st.urls[k]; };
if (ed) for (const d of DESKS) {
  for (const a of ed.news?.[d] || []) { a.first = seen(a.url, a.published); const it = mk({ ...a, summary: L.clean(a.summary, 320), cats: [d], trust: a.official ? 'O' : 'S', kind: a.via ? 'social' : 'news', source: String(a.source || '') }); if (it) { it.found = a.first; it.desk = d; it.off = !!a.official; items.push(it); } }
  for (const v of ed.videos?.[d] || []) v.first = seen('https://youtu.be/' + v.id, v.published);
}

/* ---------------- 4. topics, grouping ---------------- */
for (const it of items) { if (it.desk) continue; it.geo = L.locate(it.title, it.summary, it.tags); it.cats = it.tags.includes('ai') ? ['ai'] : L.categorise(it.title, it.summary, it.tags, it.geo); it.found = seen(it.url, it.published); if (it.trust === 'T') it.cats = it.cats.filter(c => c !== 'world' || it.cats.length === 1); }
for (const e of st.events) for (const a of e.arts) a.tok = L.tokens(a.title);
const drop = new Set(); for (const p of posts) if (NOISE.test(p.title) || SPORT.test(p.title)) drop.add(p);
const live = posts.filter(p => !drop.has(p));
// a post that links to an article counts for that article; other posts start as unverified leads
const byNu = new Set([...items.map(i => i.nu), ...st.events.flatMap(e => e.arts.map(a => a.nu))]);
for (const p of live) if (!byNu.has(L.normUrl(p.url)) && p.t > ago(48)) { const it = mk({ title: p.title, summary: p.summary, url: p.url, image: p.image, published: p.t, source: `${p.by ? p.by + ' on ' : ''}${p.p}`, trust: 'P', kind: 'social', cats: p.cats.length ? p.cats : L.categorise(p.title, p.summary, [], L.locate(p.title, p.summary)) }); if (it) { it.found = seen(it.url, p.t); it.geo = L.locate(it.title, it.summary); items.push(it); byNu.add(it.nu); } }
const idf = L.makeIdf([...items.map(i => i.tok), ...st.events.flatMap(e => e.arts.map(a => a.tok))]);
L.clusterInto(st.events, items, NOW, idf);
const byUrl = new Map(); for (const e of st.events) for (const a of e.arts) byUrl.set(a.nu, e);
for (const p of live) { const e = byUrl.get(L.normUrl(p.url)); if (!e) continue; e.posts = e.posts || {}; const o = e.posts[p.id]; if (o) { o.d = Math.max(0, p.n - o.n); o.n = p.n; o.at = NOW; } else e.posts[p.id] = { p: p.p, u: p.home, n: p.n, by: p.by, d: null, at: NOW }; }

/* ---------------- 5. facts, verification and scores for every story ---------------- */
const RANK = { W: 5, O: 5, N: 4, S: 4, L: 3, F: 4, T: 2, P: 1 };
const keepH = e => (e.unk || e.cats?.includes('unsolved')) ? 24 * 14 : 24 * 5;
st.events = st.events.filter(e => e.arts.length && e.last > ago(keepH(e)));
for (const e of st.events) {
  if (e.arts.length > 40) e.arts = [...e.arts.slice(0, 6), ...e.arts.slice(-34)];
  const news = e.arts.filter(a => a.kind !== 'social'), main = [...(news.length ? news : e.arts)].sort((a, b) => (b.lang === 'en') - (a.lang === 'en') || RANK[b.trust] - RANK[a.trust] || (b.summary.length > 60) - (a.summary.length > 60) || b.published.localeCompare(a.published))[0];
  const newest = [...(news.length ? news : e.arts)].sort((a, b) => b.published.localeCompare(a.published))[0];
  e.title = main.title; e.main = main.nu; e.lang = main.lang; e.summary = main.summary || e.arts.find(a => a.lang === main.lang && a.summary)?.summary || '';
  e.org = L.origins(e.arts, idf); e.ind = e.org.length; const count = {}; for (const a of news.length ? news : e.arts) for (const c of new Set(a.cats)) count[c] = (count[c] || 0) + 1; const N = (news.length || e.arts.length);
  e.cats = Object.keys(count).filter(c => count[c] >= Math.max(1, N * .25) && !['breaking', 'developing', 'viral', 'unknown'].includes(c));
  e.official = news.some(a => a.trust === 'O' || a.off); e.ver2 = L.verify(e.arts, e.ind); e.geo = news.map(a => a.geo).find(g => g?.ci) || news.map(a => a.geo).find(Boolean) || e.arts.map(a => a.geo).find(Boolean) || null; if (e.geo?.c === 'IN' && !e.cats.includes('india') && e.cats.includes('world')) e.cats.push('india');
  e.mag = Math.max(0, ...e.arts.map(a => a.mag || 0));
  const crime = e.cats.some(c => ['crime', 'murder', 'threats', 'missing'].includes(c)); const stat = crime && news.length ? L.crimeStatus(newest.title, newest.summary) : '';
  const my = L.mystery(e.title, e.summary, e.cats); e.unk = my && news.length ? my : null; if (e.unk) e.cats.push('unknown');
  const age = (NOW - Date.parse(e.arts.reduce((x, a) => a.published < x ? a.published : x, ISO))) / 36e5; const hard = e.cats.some(c => ['crime', 'murder', 'incidents', 'disaster', 'safety', 'unexpected', 'threats', 'missing'].includes(c));
  if (e.cats.includes('world') && news.some(a => a.trust === 'W' || a.trust === 'O') && ((e.ind >= 3 && hard && age < 10) || (e.ind >= 7 && age < 12) || e.mag >= 6.5)) e.cats.push('breaking');
  if (news.length && e.ind >= 2 && age > 2 && e.last > ago(6) && hard) e.cats.push('developing');
  // engagement gained since the last measurement, on posts that were already known then
  const ps = Object.values(e.posts || {}), pl = new Set(ps.map(p => p.p)); e.tr = trends.filter(t => t.tok.length && t.tok.length === t.tok.filter(w => main.tok.includes(w)).length && (t.tok.length > 1 || t.tok[0].length > 4)).map(t => ({ g: t.g, n: t.tr })).slice(0, 4); if (e.tr.length) pl.add('Google Trends');
  e.platforms = pl.size + (news.length ? 1 : 0); e.eng = ps.reduce((a, p) => a + p.n, 0); const measured = ps.filter(p => p.at === NOW); const lastG = [...e.snaps].reverse().find(s => s.g != null)?.g || 0;
  const snap = { t: NOW, g: measured.length ? lastG + measured.reduce((a, p) => a + (p.d || 0), 0) : null }; e.snaps.push(snap); const v = L.viral(e, NOW); snap.v = v.score; e.v = v.score; e.vp = v.parts; e.snaps = e.snaps.filter(s => NOW - s.t < 48 * 36e5).filter((s, i, a) => i > a.length - 30 || i % 3 === 0).slice(-90); e.vl = L.trendLabel(e, v, NOW); if (['GOING VIRAL', 'TRENDING GLOBALLY', 'RAPIDLY RISING'].includes(e.vl) && (e.cats.includes('internet') || e.platforms >= 3)) e.cats.push('viral');
  // "updated" means something changed in the facts, not that it was fetched again
  const step = [2, 4, 8, 16, 32].filter(x => e.ind >= x).length; e.log = e.log || []; const chg = (w) => { e.log.push({ t: ISO, w }); e.upd = ISO; };
  if (e.known) { if (step > (e.step || 0)) chg(`Now reported by ${e.ind} independent outlets`); if (e.official && !e.wasOff) chg('An official source has now published on this'); if (stat && e.stat && stat !== e.stat) chg('Status changed to ' + stat.toLowerCase()); if (e.ver && e.ver2 !== e.ver && /FALSE|CORRECTED|DISPUTED/.test(e.ver2)) chg('Now marked ' + e.ver2.toLowerCase()); }
  e.known = 1; e.step = step; e.wasOff = e.official; e.stat = stat; e.ver = e.ver2; delete e.ver2; e.log = e.log.slice(-8); e.nopic = L.noPicture(e.title, e.summary);
  e.alert = L.alertFor(e, NOW); e.rank = Math.log2(1 + e.ind) * (e.cats.includes('breaking') ? 1.4 : 1) * Math.exp(-Math.max(0, (NOW - Date.parse(e.last)) / 36e5) / 14) * (news.length ? 1 : .35) * (e.image === '' ? .9 : 1) * (e.arts.every(a => a.trust === 'T') ? .5 : 1);
}

/* ---------------- 6. English headlines for foreign stories (free service, small daily allowance) ---------------- */
const today = L.ist(NOW).day; st.trDay = { [today]: st.trDay[today] || 0 };
{ const need = st.events.filter(e => e.lang !== 'en' && /^(es|pt|fr|de|it|ja|hi|te|ar|ru|ko|zh|tr|id)$/.test(e.lang) && !st.tr[e.main]).sort((a, b) => b.rank - a.rank).slice(0, 10); let n = 0, bad = '';
  for (const e of need) { if (st.trDay[today] > 4200 || bad) break; try { const j = await jget(`https://api.mymemory.translated.net/get?q=${encodeURIComponent(e.title.slice(0, 240))}&langpair=${e.lang === 'zh' ? 'zh-CN' : e.lang}|en`); if (j.responseStatus != 200 || /MYMEMORY WARNING|INVALID/i.test(j.responseData.translatedText)) throw new Error('HTTP 429'); st.tr[e.main] = { t: L.redact(L.clean(j.responseData.translatedText, 220)), at: NOW }; st.trDay[today] += e.title.length; n++; } catch (x) { bad = x.message; } }
  note('s:tr', { n: 'MyMemory translation', type: 'Translation', cat: 'Foreign headlines' }, !bad || n > 0, n || Object.keys(st.tr).length, bad); }
for (const k in st.tr) if (NOW - st.tr[k].at > 15 * 864e5) delete st.tr[k];
for (const e of st.events) if (st.tr[e.main]) { e.en = st.tr[e.main].t; if (e.cats.length <= 1) { const g = L.locate(e.en) || e.geo; e.cats = L.categorise(e.en, '', [], g); e.geo = e.geo || g; } }

/* ---------------- 7. pick what the app shows ---------------- */
const picked = new Map(), good = st.events.filter(e => e.lang === 'en' || e.en), take = (list, n) => { for (const e of list.slice(0, n)) picked.set(e.id, e); };
const best = [...good].sort((a, b) => b.rank - a.rank);
for (const c of [...Object.keys(L.CATS), 'unknown']) take(best.filter(e => e.cats.includes(c) && e.ver !== 'UNVERIFIED CLAIM'), c === 'breaking' ? 40 : 36);
for (const d of DESKS) take(best.filter(e => e.cats.includes(d)), 30);
take([...good].sort((a, b) => b.v - a.v), 80); take([...good].filter(e => e.alert).sort((a, b) => b.first.localeCompare(a.first)), 80); take(best.filter(e => e.ver === 'UNVERIFIED CLAIM'), 40);
for (const c of Object.keys(L.PLACES)) take(best.filter(e => e.geo?.c === c), 8); take(best.filter(e => e.geo?.st === 'Telangana'), 30);
const out = [...picked.values()].sort((a, b) => b.rank - a.rank).map(e => {
  const arts = [...e.arts].sort((a, b) => a.published.localeCompare(b.published)), main = arts.find(a => a.nu === e.main) || arts[0], news = arts.filter(a => a.kind !== 'social'), uniq = []; for (const a of [...arts].reverse()) if (!uniq.some(x => x.n === a.source) && uniq.length < 14) uniq.push({ n: a.source, t: a.title, u: a.url, p: a.published, ty: a.trust, c: a.sc, ...(a.lang !== 'en' ? { l: a.lang } : {}) });
  if (!uniq.some(x => x.u === arts[0].url)) uniq.push({ n: arts[0].source, t: arts[0].title, u: arts[0].url, p: arts[0].published, ty: arts[0].trust, c: arts[0].sc });
  return { id: e.id, t: e.en || e.title, ...(e.en ? { ot: e.title } : {}), l: e.lang, s: e.summary, i: e.nopic ? '' : (main.image || arts.find(a => a.image)?.image || ''), np: e.nopic ? 1 : 0, src: main.source, u: main.url, ty: main.trust, by: main.by, p: arts[0].published, last: e.last, f: e.first, up: e.upd || null, ax: main.approx ? 1 : 0, c: e.cats, g: e.geo, ver: e.ver, st: e.stat, my: e.unk, ind: e.ind, org: e.org.slice(0, 12), n: new Set(arts.map(a => a.source)).size, off: e.official ? 1 : 0, mag: e.mag || 0, live: /\blive\b/i.test(e.title) && e.last > ago(1.5) ? 1 : 0, v: e.v, vp: e.vp, vl: e.vl, eng: e.eng, pf: [...new Set(Object.values(e.posts || {}).map(p => p.p))], tr: e.tr, sp: e.snaps.slice(-24).map(s => s.v), ps: Object.values(e.posts || {}).sort((a, b) => b.n - a.n).slice(0, 5).map(p => ({ p: p.p, u: p.u, n: p.n, by: p.by })), al: e.alert, so: uniq, lg: e.log, r: Math.round(e.rank * 100) / 100 };
});

/* ---------------- 8. alerts, release trackers, briefings ---------------- */
const PR = ['DAILY DIGEST', 'REGULAR', 'IMPORTANT', 'HIGH PRIORITY', 'URGENT'];
for (const e of out) if (e.al) { const old = st.alerts.find(a => a.id === e.id); if (!old) st.alerts.push({ id: e.id, at: boot ? e.f : ISO, ...e.al, t: e.t, src: e.src, u: e.u, ver: e.ver, c: e.c }); else if (PR.indexOf(e.al.p) > PR.indexOf(old.p)) Object.assign(old, { p: e.al.p, at: ISO, more: 1, ver: e.ver }); }
st.alerts = st.alerts.filter(a => a.at > ago(48)).sort((a, b) => b.at.localeCompare(a.at)).slice(0, 250);
const TOPIC = String(env.NTFY_TOPIC || '').trim(), SITE = 'https://aaryanbolugam9-design.github.io/daily-edit/';
if (TOPIC) {
  let bad = '', n = 0; const hr = L.ist(NOW).hour, night = hr >= 23 || hr < 7, min = Math.max(1, PR.indexOf(String(env.NTFY_LEVEL || '').trim().toUpperCase() || 'HIGH PRIORITY'));
  const send = async (key, title, message, click, priority) => { try { const r = await get('https://ntfy.sh/', { method: 'POST', body: JSON.stringify({ topic: TOPIC, title, message, click, priority }) }); if (!r.ok) throw new Error('HTTP ' + r.status); st.sent[key] = NOW; n++; return true; } catch (e) { bad = String(e.message || e); return false; } };
  // the first time a topic is used, say hello, so you know the setup worked
  const hi = 'hello' + L.hash(TOPIC); if (!st.hello || st.hello !== hi) { if (await send(hi, 'Alerts are connected', 'The Daily Edit will now tell you about important news, even when the app is closed.', SITE + '#alerts', 4)) st.hello = hi; }
  const held = st.alerts.filter(a => PR.indexOf(a.p) >= min && !st.sent[a.id + a.p]);
  // 11 PM to 7 AM in India: only urgent alerts; the rest arrive as one summary in the morning
  if (hr === 7 && !st.sent['am' + today]) { const l = held.filter(a => a.at > ago(9)); st.sent['am' + today] = NOW; if (l.length && await send('am' + today, `${l.length} ${l.length === 1 ? 'alert' : 'alerts'} from the night`, l.slice(0, 5).map(a => '• ' + a.t).join('\n'), SITE + '#alerts', 3)) for (const a of l) st.sent[a.id + a.p] = NOW; }
  for (const a of held) { if (n >= 6 || bad) break; if (st.sent[a.id + a.p] || a.at < ago(1) || (night && a.p !== 'URGENT')) continue; await send(a.id + a.p, `${a.p === 'URGENT' ? 'Urgent' : a.cat}`, `${a.t}\n${a.src} · ${a.ver.toLowerCase()}`, `${SITE}#event/${a.id}`, a.p === 'URGENT' ? 5 : 4); }
  note('s:ntfy', { n: 'Phone alerts (ntfy)', type: 'Notifications', cat: 'First to Know' }, !bad && !!st.hello, Object.keys(st.sent).filter(k => !/^(am|hello)/.test(k)).length + 1, bad || 'No message delivered yet');
} else locked('Phone alerts (ntfy)', 'Notifications', 'First to Know', 'API KEY REQUIRED', 'Optional. Add NTFY_TOPIC to get alerts while the app is closed.');for (const k in st.sent) if (NOW - st.sent[k] > 5 * 864e5) delete st.sent[k];
const REL = { sneakers: /\b(releas\w+|drops?|launch\w*|unveil\w*|surfaces|first look|official images|arriv\w+)\b/i, fragrance: /\b(new fragrance|new perfume|launch\w*|introduc\w+|unveil\w*|releas\w+|debut\w*|discontinu\w+|reformulat\w+)\b/i, watches: /\b(introducing|unveil\w*|launch\w*|releas\w+|new|limited edition|first look|hands-on)\b/i, ai: /\b(introduc\w+|releas\w+|launch\w*|now available|unveil\w*|announc\w+|open-?sourc\w+)\b/i };
const NOTREL = /\b(best|top \d+|guide|how to|review of the year|gift|deal|sale|ranking|ranked|worst|every|week in|roundup|should you|why|vs\.?)\b/i, MODEL = /\b(GPT-?[\d.]+[\w-]*|Claude [\w.]+(?: [\d.]+)?|(?:Opus|Sonnet|Haiku|Fable) [\d.]+|Gemini [\d.]+[\w ]{0,8}|Gemma ?[\d.]+|Llama ?[\d.]+|Grok ?[\d.]+|Qwen ?[\d.]+[\w-]*|DeepSeek[- ]?[VR]?[\d.]+|Mistral (?:Large|Medium|Small|[\d.]+)[\w. ]{0,6}|Sora ?[\d.]*|Veo ?[\d.]+|Nemotron[\w .-]{0,8}|Kimi ?[\w.]+|GLM-?[\d.]+|Phi-?[\d.]+)\b/;
if (ed) for (const d of Object.keys(REL)) for (const a of ed.news?.[d] || []) { if (!REL[d].test(a.title) || NOTREL.test(a.title) || a.via) continue; const text = L.clean(`${a.summary || ''} ${String(a.body || '').slice(0, 2500)}`, 2800); const model = d === 'ai' ? (a.title.match(MODEL) || [])[0] : ''; if (d === 'ai' && !model) continue; const k = L.hash(L.normUrl(a.url)); st.rel[k] = { chk: st.rel[k]?.chk, d, t: L.redact(L.clean(a.title, 200)), src: a.source, u: L.safeUrl(a.url), i: L.goodImg(a.image), p: a.published, off: a.official ? 1 : 0, ...(model ? { model: model.trim() } : {}), date: L.futureDate(`${a.title}. ${text}`, NOW) || st.rel[k]?.date || null, x: { ...(st.rel[k]?.x || {}), ...L.details(d, a.title, text) } }; }
// each new product report is opened once, only to read stated facts (date, price, size, notes); no article text is kept
{ const todo = Object.values(st.rel).filter(r => r.d !== 'ai' && !r.chk && r.u).sort((a, b) => b.p.localeCompare(a.p)).slice(0, 24); let n = 0;
  await pool(todo, 6, async r => { r.chk = 1; const q = await get(r.u, { ms: 15000 }); if (!q.ok) return; let h = (await q.text()).replace(/<(script|style|nav|header|footer|aside|noscript)\b[\s\S]*?<\/\1>/gi, ' '); const a = h.match(/<article\b[^>]*>([\s\S]*?)<\/article>/i) || h.match(/<main\b[^>]*>([\s\S]*?)<\/main>/i); if (a) h = a[1]; const t = [...h.matchAll(/<(?:p|li|td|h[1-4])(?:\s[^>]*)?>([\s\S]*?)<\/(?:p|li|td|h[1-4])>/gi)].map(x => L.clean(x[1], 600)).filter(x => x.length > 3).join('. ').slice(0, 4500); if (!t) return; r.date = r.date || L.futureDate(`${r.t}. ${t}`, NOW); r.x = { ...L.details(r.d, r.t, t), ...r.x }; n++; }); console.log(`release pages read ${n}/${todo.length}, with a coming date ${Object.values(st.rel).filter(r => r.date >= today).length}`); }for (const k in st.rel) { const r = st.rel[k]; if (!(r.date && r.date >= today) && r.p < ago(24 * 45)) delete st.rel[k]; }
const releases = Object.values(st.rel).sort((a, b) => b.p.localeCompare(a.p)); const per = {}; const relOut = releases.filter(r => (r.date && r.date >= today) || (per[r.d] = (per[r.d] || 0) + 1) <= 60);
const have = st.briefs.map(b => b.day + ':' + b.slot);
for (const { day, slot } of L.dueSlots(NOW, have)) { const since = slot === 'morning' ? ago(12) : ago(7), pick = (f, n) => out.filter(e => e.last > since && !/UNVERIFIED|RUMOUR|FALSE|DISPUTED/.test(e.ver) && f(e)).slice(0, n).map(e => ({ id: e.id, t: e.t, s: L.clean(e.s, 200), src: e.src, u: e.u, i: e.i, p: e.p, ver: e.ver, ind: e.ind })); st.briefs.push({ day, slot, at: ISO, parts: [['Top stories', pick(e => e.c.includes('world') && e.ind >= 2, 6)], ['India', pick(e => e.c.includes('india'), 4)], ['Crime and investigations', pick(e => e.c.includes('crime') && e.ind >= 2, 3)], ['The Unknown', pick(e => e.c.includes('unknown'), 3)], ['AI', pick(e => e.c.includes('ai'), 4)], ['Fashion', pick(e => e.c.includes('fashion'), 2)], ['Sneakers', pick(e => e.c.includes('sneakers'), 2)], ['Fragrance', pick(e => e.c.includes('fragrance'), 2)], ['Watches', pick(e => e.c.includes('watches'), 2)]].filter(x => x[1].length) }); }
st.briefs = st.briefs.slice(-24);

/* ---------------- 9. source list for the existing sections, and video growth ---------------- */
if (ed) {
  const ps = fs.readFileSync(path.join(ROOT, 'fetch.ps1'), 'utf8'), fail = new Set(ed.sourcesFailed || []), cn = {}, cv = {}; for (const d of [...DESKS, 'world', 'unknown']) { for (const a of ed.news?.[d] || []) cn[d + a.source] = (cn[d + a.source] || 0) + 1; for (const v of ed.videos?.[d] || []) cv[d + v.channel] = (cv[d + v.channel] || 0) + 1; }
  const DN = { ai: 'AI & Tech', fashion: 'Fashion', sneakers: 'Sneakers', fragrance: 'Fragrance', watches: 'Watches', screen: 'Movies & Series', anime: 'Anime', f1: 'Formula 1', world: 'World', unknown: 'The Unknown' };
  for (const m of ps.matchAll(/^\s*@\{ d='(\w+)'; n=(?:'((?:[^']|'')*)'|"([^"]*)"); (u|id|h)='([^']+)'([^\n]*)/gm)) { const n = (m[2] ?? m[3]).replace(/''/g, "'"), d = m[1], yt = m[4] === 'id', bs = m[4] === 'h', page = /; l='/.test(m[6]), key = 'e:' + m[4] + d + m[5], bad = fail.has(yt ? 'YouTube: ' + n : bs ? 'Bluesky: ' + n : page ? n + ' website' : n), c = yt ? cv[d + n] || 0 : bs ? cn[d + n + ' on Bluesky'] || 0 : cn[d + n] || 0, s = st.src[key] = st.src[key] || {}; if (!bad) { s.last = ed.updated; } health.push({ n, type: yt ? 'YouTube channel' : bs ? 'Bluesky account' : page || /o=1/.test(m[6]) ? 'Official website' : 'News feed', cat: DN[d] || d, c: '', st: bad ? 'TEMPORARILY UNAVAILABLE' : c ? 'CONNECTED' : 'LIMITED', last: s.last || null, count: yt ? 0 : c, vids: yt ? c : 0, every: 10, err: bad ? 'Did not answer in the last update' : c ? '' : 'Working, but nothing of its made the latest edition' }); }
  // views gained per hour, from two real readings
  const vv = []; for (const d in ed.videos || {}) for (const v of ed.videos[d]) { if (!(v.views > 0)) continue; const o = st.vid[v.id]; if (o && NOW - o.t > 50 * 6e4 && v.views > o.n) { vv.push({ id: v.id, h: Math.round((v.views - o.n) / ((NOW - o.t) / 36e5)) }); if (NOW - o.t > 5 * 36e5) st.vid[v.id] = { n: v.views, t: NOW }; } else if (!o) st.vid[v.id] = { n: v.views, t: NOW }; } for (const k in st.vid) if (NOW - st.vid[k].t > 4 * 864e5) delete st.vid[k]; wiki.vv = vv.sort((a, b) => b.h - a.h).slice(0, 60);
  // world and mystery stories also join search, Latest, Saved and the daily archive
  const asItem = e => ({ title: e.t, url: e.u, source: e.src, published: e.p, image: e.i || null, summary: e.s, first: e.f, ev: e.id }); const own = new Set(DESKS.flatMap(d => (ed.news[d] || []).map(a => L.normUrl(a.url))));
  ed.news.world = out.filter(e => e.c.includes('world') && !e.c.includes('unknown') && e.ver !== 'UNVERIFIED CLAIM' && !own.has(L.normUrl(e.u))).slice(0, 80).map(asItem); ed.news.unknown = out.filter(e => e.c.includes('unknown') && !own.has(L.normUrl(e.u))).slice(0, 60).map(asItem);
  if (ed.news.world.length < 5) delete ed.news.world; if (ed.news.unknown?.length < 3) delete ed.news.unknown;
  write('edition.json', ed); if (fs.existsSync(path.join(DATA, 'archive')) && ed.date) write(`archive/${ed.date}.json`, ed);
}
const order = { CONNECTED: 0, LIMITED: 1 }; health.sort((a, b) => (order[a.st] ?? 2) - (order[b.st] ?? 2));
write('pulse.json', { v: 1, updated: ISO, weights: L.WEIGHTS, events: out, alerts: st.alerts, releases: relOut, briefs: st.briefs, trends: trends.slice(0, 60).map(({ q, g, tr }) => ({ q, g, tr })), wiki, cases: cases.slice(0, 30), models, repos, on: health.filter(h => h.st === 'CONNECTED').length });
write('sources.json', { updated: ISO, health }); write('alerts.json', { updated: ISO, alerts: st.alerts.slice(0, 60) });
// keep the memory small
for (const k in st.urls) if (st.urls[k] < ago(24 * 20)) delete st.urls[k];
for (const e of st.events) for (const a of e.arts) { delete a.tok; delete a.tags; if (a.nu !== e.main && e.arts.length > 3) a.summary = a.summary.slice(0, 120); }
write('pulse-state.json', st);
const by = {}; for (const h of health) by[h.st] = (by[h.st] || 0) + 1;
console.log(`Pulse: ${items.length} items, ${posts.length} posts, ${st.events.length} stories kept, ${out.length} shown, alerts ${st.alerts.length}, briefs ${st.briefs.length}, sources ${JSON.stringify(by)}, ${Math.round((Date.now() - (process.env.DE_NOW ? Date.now() : NOW)) / 1000)}s`);
