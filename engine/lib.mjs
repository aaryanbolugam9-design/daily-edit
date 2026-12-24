// The Pulse: rules that turn raw feeds into stories. No network and no clock of its own, so every rule can be tested.
// Everything that comes from a feed is treated as plain text, never as code or instructions.

/* ---------------- text ---------------- */
const ENT = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ', rsquo: '’', lsquo: '‘', rdquo: '”', ldquo: '“', ndash: '–', mdash: '—', hellip: '…', eacute: 'é', pound: '£', euro: '€' };
export function decode(s) {
  return String(s ?? '').replace(/&(#x?[0-9a-f]+|[a-z]+);/gi, (m, e) => {
    if (e[0] === '#') { const n = /^#x/i.test(e) ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10); return n > 0 && n < 0x110000 ? String.fromCodePoint(n) : ''; }
    return ENT[e.toLowerCase()] ?? m;
  });
}
export function clean(s, max = 320) {
  let t = String(s ?? '').replace(/<!\[CDATA\[|\]\]>/g, '');
  t = decode(t).replace(/<(script|style|figure|figcaption)\b[\s\S]*?<\/\1>/gi, ' ').replace(/<[^>]*>/g, ' ');
  t = decode(t).replace(/<[^>]*>/g, ' ').replace(/[\u0000-\u001f\u200b-\u200f\u202a-\u202e]/g, ' ').replace(/\s+/g, ' ').trim();
  t = t.replace(/\s*(The post .{0,200} appeared first on .*|Continue reading\s*\.{0,3}|Read more\s*\.{0,3})$/i, '').trim();
  if (t.length > max) { const c = t.slice(0, max); t = c.slice(0, Math.max(c.lastIndexOf(' '), max - 40)).replace(/[,;:\s]+$/, '') + '…'; }
  return t;
}
export const safeUrl = u => { try { const x = new URL(decode(String(u ?? '').trim())); return /^https?:$/.test(x.protocol) ? x.href : ''; } catch { return ''; } };
export function normUrl(u) {
  try {
    const x = new URL(u); x.hash = ''; x.protocol = 'https:'; x.hostname = x.hostname.replace(/^(www|m|amp)\./, '');
    for (const k of [...x.searchParams.keys()]) if (/^(utm_|at_|fbclid|gclid|cmp|ref|src|source|ns_|traffic|mod|partner|smid|taid|cmpid|ftag)/i.test(k)) x.searchParams.delete(k);
    return x.href.replace(/\/amp\/?$/, '/').replace(/\/$/, '');
  } catch { return ''; }
}
export const hash = s => { let h = 5381; for (const c of String(s)) h = (h * 33 ^ c.codePointAt(0)) >>> 0; return h.toString(36); };
// private details never reach the app: phone numbers, e-mail and street addresses
export function redact(s) {
  return String(s ?? '')
    .replace(/[\w.+-]+@[\w-]+\.[\w.]+/g, '[contact removed]')
    .replace(/(?:\+\d{1,3}[\s-]?)?(?:\(\d{2,5}\)[\s-]?)?\b\d{3,5}[\s-]\d{3,4}[\s-]?\d{3,4}\b/g, m => m.replace(/\D/g, '').length >= 9 ? '[number removed]' : m)
    .replace(/\b\d{1,5}[A-Z]?,?\s+(?:[A-Z][a-z]+\s){1,3}(?:Street|St|Road|Rd|Avenue|Ave|Lane|Ln|Drive|Dr|Close|Court|Crescent|Boulevard|Blvd)\b\.?/g, '[address removed]');
}

/* ---------------- dates ---------------- */
export function parseDate(s, now = Date.now()) {
  if (!s) return null;
  let t = String(s).trim().replace(/\bIST\b/, '+0530').replace(/\bBST\b/, '+0100').replace(/\bCEST\b/, '+0200').replace(/\bCET\b/, '+0100').replace(/\bSGT\b/, '+0800').replace(/\bJST\b|\bKST\b/, '+0900').replace(/\bAEDT\b/, '+1100').replace(/\bAEST\b/, '+1000').replace(/\bUT\b/, 'GMT');
  if (/^\d{4}-\d\d-\d\d[T ]\d\d:\d\d(:\d\d)?(\.\d+)?$/.test(t)) t = t.replace(' ', 'T') + 'Z';
  const d = Date.parse(t);
  if (!Number.isFinite(d)) return null;
  if (d > now + 15 * 6e4) return null;           // a date in the future is wrong, so it is not trusted
  return new Date(Math.min(d, now)).toISOString();
}
export const ist = t => { const d = new Date(new Date(t).getTime() + 330 * 6e4); return { day: d.toISOString().slice(0, 10), hour: d.getUTCHours(), min: d.getUTCMinutes() }; };

/* ---------------- feeds ---------------- */
const tag = (x, names) => { for (const n of names) { const m = x.match(new RegExp(`<(?:[\\w-]+:)?${n}(?:\\s[^>]*)?>([\\s\\S]*?)</(?:[\\w-]+:)?${n}>`, 'i')); if (m && m[1].trim()) return m[1]; } return ''; };
export function goodImg(u) {
  const x = safeUrl(u); if (!x) return '';
  return /gravatar|pixel|1x1|spacer|\/emoji\/|share-button|\.svg(\?|$)|doubleclick|feedburner|stats\.wp|logo|placeholder|default[-_]?image/i.test(x) ? '' : x;
}
export function parseFeed(xml, now = Date.now()) {
  const out = [];
  for (const m of String(xml).matchAll(/<(item|entry)(?:\s[^>]*)?>([\s\S]*?)<\/\1>/gi)) {
    if (out.length >= 40) break;
    const x = m[2], title = clean(tag(x, ['title']), 220);
    let link = '';
    for (const l of x.matchAll(/<link\b([^>]*)\/?>/gi)) { const h = l[1].match(/href=["']([^"']+)/i), r = l[1].match(/rel=["']([^"']+)/i); if (h && (!r || r[1] === 'alternate')) { link = safeUrl(h[1]); break; } }
    if (!link) link = safeUrl(clean(tag(x, ['link']), 2000)) || safeUrl(clean(tag(x, ['guid', 'id']), 2000));
    if (!title || !link) continue;
    const desc = tag(x, ['description', 'summary']), body = tag(x, ['encoded', 'content']);
    let img = '';
    for (const e of x.matchAll(/<(?:media:content|media:thumbnail|enclosure)\b([^>]*)>/gi)) {
      const u = e[1].match(/url=["']([^"']+)/i); if (!u || /(type|medium)=["'](video|audio)/i.test(e[1])) continue;
      img = goodImg(u[1]); if (img) break;
    }
    if (!img) { const i = decode(desc + ' ' + body).match(/<img[^>]+src=["']([^"']+)/i); if (i) img = goodImg(i[1]); }
    let summary = clean(desc, 320); if (summary.length < 50) summary = clean(body, 320) || summary;
    if (summary === title) summary = '';
    out.push({ title, url: link, summary, image: img, by: clean(tag(x, ['creator', 'author']), 80), published: parseDate(clean(tag(x, ['pubDate', 'published', 'date', 'updated']), 80), now), traffic: clean(tag(x, ['approx_traffic']), 20) });
  }
  return out;
}

/* ---------------- places ---------------- */
// code: [name, continent, words that name it]
export const PLACES = {
  IN: ['India', 'Asia', 'India|Indian|Modi'], US: ['United States', 'North America', 'United States|U\\.S\\.|\\bUS\\b|USA|American|Americans|FBI|White House|Pentagon|Trump|Texas|Florida|California|Ohio|Georgia man|Michigan|Pennsylvania|Illinois|Arizona|Nevada|Colorado|Virginia|Louisiana|Alabama|Tennessee|Oregon|Utah|Idaho|Hawaii|Alaska'],
  GB: ['United Kingdom', 'Europe', 'United Kingdom|\\bUK\\b|U\\.K\\.|Britain|British|England|Scotland|Scottish|Wales|Welsh|Northern Ireland|Scotland Yard|Met Police'], CA: ['Canada', 'North America', 'Canada|Canadian|Ontario|Quebec|Alberta|British Columbia'],
  AU: ['Australia', 'Oceania', 'Australia|Australian|Queensland|New South Wales|Tasmania'], NZ: ['New Zealand', 'Oceania', 'New Zealand|Kiwi'], CN: ['China', 'Asia', 'China|Chinese|Xi Jinping'], HK: ['Hong Kong', 'Asia', 'Hong Kong'], TW: ['Taiwan', 'Asia', 'Taiwan|Taiwanese'],
  JP: ['Japan', 'Asia', 'Japan|Japanese'], KR: ['South Korea', 'Asia', 'South Korea|South Korean|Korean'], KP: ['North Korea', 'Asia', 'North Korea|North Korean|Kim Jong'], RU: ['Russia', 'Europe', 'Russia|Russian|Putin|Kremlin|Siberia|Siberian'], UA: ['Ukraine', 'Europe', 'Ukraine|Ukrainian|Zelenskyy?'],
  DE: ['Germany', 'Europe', 'Germany|German|Bavaria'], FR: ['France', 'Europe', 'France|French|Macron'], IT: ['Italy', 'Europe', 'Italy|Italian|Sicily|Vatican'], ES: ['Spain', 'Europe', 'Spain|Spanish|Catalonia|Majorca|Tenerife'], PT: ['Portugal', 'Europe', 'Portugal|Portuguese'], IE: ['Ireland', 'Europe', 'Republic of Ireland|\\bIrish|Garda'],
  NL: ['Netherlands', 'Europe', 'Netherlands|Dutch'], BE: ['Belgium', 'Europe', 'Belgium|Belgian'], CH: ['Switzerland', 'Europe', 'Switzerland|Swiss'], AT: ['Austria', 'Europe', 'Austria|Austrian'], SE: ['Sweden', 'Europe', 'Sweden|Swedish'], NO: ['Norway', 'Europe', 'Norway|Norwegian|Svalbard'], DK: ['Denmark', 'Europe', 'Denmark|Danish|Greenland'], FI: ['Finland', 'Europe', 'Finland|Finnish'], IS: ['Iceland', 'Europe', 'Iceland|Icelandic'],
  PL: ['Poland', 'Europe', 'Poland|Polish'], CZ: ['Czechia', 'Europe', 'Czech'], HU: ['Hungary', 'Europe', 'Hungary|Hungarian'], RO: ['Romania', 'Europe', 'Romania|Romanian'], GR: ['Greece', 'Europe', 'Greece|Greek|Crete'], RS: ['Serbia', 'Europe', 'Serbia|Serbian'], BG: ['Bulgaria', 'Europe', 'Bulgaria|Bulgarian'], TR: ['Turkey', 'Asia', 'Türkiye|Turkey|Turkish|Erdogan'],
  AE: ['United Arab Emirates', 'Asia', 'United Arab Emirates|\\bUAE\\b|Emirati'], SA: ['Saudi Arabia', 'Asia', 'Saudi'], QA: ['Qatar', 'Asia', 'Qatar|Qatari'], IL: ['Israel', 'Asia', 'Israel|Israeli|Netanyahu'], PS: ['Palestinian territories', 'Asia', 'Gaza|Palestinian|West Bank|Hamas'], LB: ['Lebanon', 'Asia', 'Lebanon|Lebanese|Hezbollah'], SY: ['Syria', 'Asia', 'Syria|Syrian'], IQ: ['Iraq', 'Asia', 'Iraq|Iraqi'], IR: ['Iran', 'Asia', 'Iran|Iranian'], YE: ['Yemen', 'Asia', 'Yemen|Yemeni|Houthi'], AF: ['Afghanistan', 'Asia', 'Afghanistan|Afghan|Taliban'],
  PK: ['Pakistan', 'Asia', 'Pakistan|Pakistani'], BD: ['Bangladesh', 'Asia', 'Bangladesh|Bangladeshi'], LK: ['Sri Lanka', 'Asia', 'Sri Lanka|Sri Lankan'], NP: ['Nepal', 'Asia', 'Nepal|Nepali|Nepalese|Everest'], SG: ['Singapore', 'Asia', 'Singapore|Singaporean'], MY: ['Malaysia', 'Asia', 'Malaysia|Malaysian'], ID: ['Indonesia', 'Asia', 'Indonesia|Indonesian|Java island|Sumatra'], TH: ['Thailand', 'Asia', 'Thailand|\\bThai\\b'], VN: ['Vietnam', 'Asia', 'Vietnam|Vietnamese'], PH: ['Philippines', 'Asia', 'Philippines|Philippine|Filipino'], MM: ['Myanmar', 'Asia', 'Myanmar|Burma'], KH: ['Cambodia', 'Asia', 'Cambodia|Cambodian'],
  BR: ['Brazil', 'South America', 'Brazil|Brazilian|Lula'], AR: ['Argentina', 'South America', 'Argentina|Argentine|Milei'], CL: ['Chile', 'South America', '\\bChile\\b|Chilean'], CO: ['Colombia', 'South America', 'Colombia|Colombian'], PE: ['Peru', 'South America', '\\bPeru\\b|Peruvian'], VE: ['Venezuela', 'South America', 'Venezuela|Venezuelan'], EC: ['Ecuador', 'South America', 'Ecuador'], UY: ['Uruguay', 'South America', 'Uruguay'], BO: ['Bolivia', 'South America', 'Bolivia'], MX: ['Mexico', 'North America', '\\bMexico\\b|Mexican'], CU: ['Cuba', 'North America', '\\bCuba\\b|Cuban'], HT: ['Haiti', 'North America', 'Haiti'],
  ZA: ['South Africa', 'Africa', 'South Africa|South African'], NG: ['Nigeria', 'Africa', 'Nigeria|Nigerian'], KE: ['Kenya', 'Africa', 'Kenya|Kenyan'], EG: ['Egypt', 'Africa', 'Egypt|Egyptian'], ET: ['Ethiopia', 'Africa', 'Ethiopia|Ethiopian'], GH: ['Ghana', 'Africa', 'Ghana|Ghanaian'], UG: ['Uganda', 'Africa', 'Uganda|Ugandan'], TZ: ['Tanzania', 'Africa', 'Tanzania'], SD: ['Sudan', 'Africa', 'Sudan|Sudanese|Darfur'], CD: ['DR Congo', 'Africa', 'Congo|Congolese'], MA: ['Morocco', 'Africa', 'Morocco|Moroccan'], DZ: ['Algeria', 'Africa', 'Algeria|Algerian'], TN: ['Tunisia', 'Africa', 'Tunisia|Tunisian'], LY: ['Libya', 'Africa', 'Libya|Libyan'], SO: ['Somalia', 'Africa', 'Somalia|Somali'], ZW: ['Zimbabwe', 'Africa', 'Zimbabwe'], ML: ['Mali', 'Africa', '\\bMali\\b|Malian']
};
const CITY = `IN|Telangana|Hyderabad,Secunderabad,Warangal,Karimnagar,Nizamabad,Cyberabad
IN|Andhra Pradesh|Vijayawada,Visakhapatnam,Tirupati,Guntur,Amaravati
IN|Maharashtra|Mumbai,Pune,Nagpur,Thane
IN|Delhi|New Delhi,Delhi
IN|Karnataka|Bengaluru,Bangalore,Mysuru
IN|Tamil Nadu|Chennai,Coimbatore,Madurai
IN|West Bengal|Kolkata,Howrah
IN|Uttar Pradesh|Lucknow,Noida,Kanpur,Varanasi,Agra,Prayagraj,Ghaziabad
IN|Gujarat|Ahmedabad,Surat,Vadodara
IN|Rajasthan|Jaipur,Udaipur,Kota
IN|Kerala|Kochi,Thiruvananthapuram,Kozhikode,Wayanad
IN|Haryana|Gurugram,Gurgaon,Faridabad
IN|Punjab|Ludhiana,Amritsar,Chandigarh
IN|Bihar|Patna
IN|Madhya Pradesh|Bhopal,Indore
IN|Assam|Guwahati
IN|Jammu and Kashmir|Srinagar,Pahalgam
IN|Goa|Panaji
IN|Odisha|Bhubaneswar
IN|Uttarakhand|Dehradun,Rishikesh
IN|Himachal Pradesh|Shimla,Manali
IN|Manipur|Imphal
IN|Jharkhand|Ranchi
US|New York|New York City,Brooklyn,Manhattan
US|California|Los Angeles,San Francisco,San Diego,Oakland,Sacramento
US|Illinois|Chicago
US|Texas|Houston,Dallas,Austin,San Antonio
US|Florida|Miami,Orlando,Tampa
US|Massachusetts|Boston
US|Washington|Seattle
US|Georgia|Atlanta
US|Pennsylvania|Philadelphia,Pittsburgh
US|Nevada|Las Vegas
US|Colorado|Denver
US|Michigan|Detroit
US|Arizona|Phoenix
US|Louisiana|New Orleans
US|Minnesota|Minneapolis
US|Oregon|Portland
GB|England|London,Manchester,Birmingham,Liverpool,Leeds,Bristol,Newcastle,Nottingham,Sheffield
GB|Scotland|Edinburgh,Glasgow
GB|Wales|Cardiff
GB|Northern Ireland|Belfast
CA||Toronto,Vancouver,Montreal,Ottawa,Calgary
AU||Sydney,Melbourne,Brisbane,Perth,Adelaide,Canberra,Bondi
NZ||Auckland,Wellington,Christchurch
JP||Tokyo,Osaka,Kyoto,Hokkaido,Fukushima
KR||Seoul,Busan
CN||Beijing,Shanghai,Shenzhen,Guangzhou,Wuhan
TW||Taipei
RU||Moscow,St Petersburg
UA||Kyiv,Kharkiv,Odesa
DE||Berlin,Munich,Hamburg,Frankfurt,Cologne
FR||Paris,Marseille,Lyon,Nice
IT||Rome,Milan,Naples,Venice,Pompeii
ES||Madrid,Barcelona,Valencia
PT||Lisbon
IE||Dublin
NL||Amsterdam,Rotterdam,The Hague
BE||Brussels
AT||Vienna
SE||Stockholm
DK||Copenhagen
GR||Athens
TR||Istanbul,Ankara
AE||Dubai,Abu Dhabi,Sharjah
SA||Riyadh,Jeddah
QA||Doha
IL||Tel Aviv,Jerusalem
LB||Beirut
SY||Damascus,Aleppo
IQ||Baghdad
IR||Tehran
AF||Kabul
PK||Karachi,Lahore,Islamabad,Peshawar
BD||Dhaka
LK||Colombo
NP||Kathmandu
ID||Jakarta,Bali
TH||Bangkok,Phuket,Pattaya
VN||Hanoi,Ho Chi Minh City
PH||Manila
MY||Kuala Lumpur
BR||Sao Paulo,São Paulo,Rio de Janeiro
AR||Buenos Aires
CO||Bogota,Bogotá,Medellin
PE||Lima
MX||Mexico City,Tijuana,Cancun
ZA||Johannesburg,Cape Town,Durban,Pretoria
NG||Lagos,Abuja
KE||Nairobi
EG||Cairo,Luxor`.split('\n').flatMap(l => { const [c, st, cs] = l.split('|'); return cs.split(',').map(ci => ({ c, st, ci, re: new RegExp(`\\b${ci}\\b`) })); });
const IN_STATES = ['Telangana', 'Andhra Pradesh', 'Maharashtra', 'Karnataka', 'Tamil Nadu', 'West Bengal', 'Uttar Pradesh', 'Gujarat', 'Rajasthan', 'Kerala', 'Haryana', 'Punjab', 'Bihar', 'Madhya Pradesh', 'Assam', 'Odisha', 'Uttarakhand', 'Himachal Pradesh', 'Manipur', 'Jharkhand', 'Chhattisgarh', 'Goa'];
const PRE = Object.entries(PLACES).map(([c, v]) => [c, new RegExp(`(?:^|[^\\w])(?:${v[2]})(?![\\w])`)]);
export function locate(title, summary = '', srcTags = []) {
  if (srcTags.includes('hyderabad')) return { c: 'IN', st: 'Telangana', ci: 'Hyderabad' };
  if (srcTags.includes('telangana')) return { c: 'IN', st: 'Telangana' };
  for (const t of [title, summary]) {
    const ci = CITY.find(x => x.re.test(t)); if (ci) return { c: ci.c, ...(ci.st ? { st: ci.st } : {}), ci: ci.ci };
    const st = IN_STATES.find(x => t.includes(x)); if (st) return { c: 'IN', st };
    const co = PRE.find(([, re]) => re.test(t)); if (co) return { c: co[0] };
  }
  return null;   // not stated in the headline or summary: left blank instead of guessed
}

/* ---------------- topics ---------------- */
export const CATS = {
  breaking: 'Breaking News', crime: 'Crime and Investigations', murder: 'Murder Cases', threats: 'Death Threats', unsolved: 'Unsolved Mysteries', missing: 'Missing Persons', strange: 'Strange Events', viral: 'Viral Internet Stories', exclusive: 'Exclusive Reports', developing: 'Developing Stories', incidents: 'Global Incidents', celebrity: 'Celebrity Controversies', corporate: 'Corporate Scandals', internet: 'Internet Discoveries', safety: 'Public Safety Alerts', disaster: 'Natural Disasters', unexpected: 'Unexpected Events', history: 'Historical Discoveries', science: 'Scientific Discoveries', india: 'India Spotlight', world: 'Around the World'
};
const R = {
  murder: /\b(murder(s|ed|er|ers|ing)?|homicides?|manslaughter|serial killers?|stabbed to death|shot dead(?! by (police|officers|security|troops|army))|beaten to death|strangled|suspicious death|killings? of|honou?r killing|femicide)\b/i,
  crime: /\b(arrest(s|ed)?|police (say|said|probe|investigat\w+|hunt|appeal)|charged with|crimes?|criminals?|suspects?|kidnap(s|ped|ping|pers?)?|abduct(ed|ion)|robber(y|ies)|heist|burglar\w*|fraud(sters?)?|scam(mers?|s)?|smuggl\w+|traffick\w+|cartel|gang(s|ster|sters)?|money laundering|extortion|stabbing|shooting|gunman|sentenced|convicted|found guilty|acquitted|jailed|prosecutors?|indicted|manhunt|FIR (filed|registered)|forensics?|cold case|hostages?|found dead (at|in) (home|flat|apartment|hotel|house)|body found)\b/i,
  threats: /\b(death threats?|threat(s|ened|ening)? to kill|bomb threats?|threatening (letters?|calls?|e-?mails?|messages?)|assassination (plot|attempt))\b/i,
  missing: /\b(missing (person|people|man|woman|girl|boy|teen(ager)?|child(ren)?|student|hiker|toddler|sailors?|climbers?|\d+-year-old)|went missing|goes missing|disappear(ed|ance|ances)|search for (the )?missing|last seen|vanished)\b/i,
  unsolved: /\b(unsolved|cold case|mystery|mysteries|mysterious(ly)?|unexplained|baffl(ed|es|ing)|unidentified|decades-old|remains? (a )?(mystery|unknown)|UFOs?|UAPs?)\b/i,
  strange: /\b(bizarre|weird|strange(st)?|odd(est)?|unusual|peculiar|eerie|surreal)\b/i,
  exclusive: /\b(exclusive|investigation (finds?|reveals?|found)|leaked (documents?|files?|memo)|whistle-?blowers?|revealed:|documents (show|reveal))\b/i,
  incidents: /\b(explosions?|blasts?|crash(es|ed)?|collision|derail(ed|ment)|collapse(s|d)?|capsiz(ed|es)|evacuat(ed|ion|e)|hijack\w*|stampede|outage|blackout|attack(s|ed)?|airstrikes?|missiles?|drones?|coup|protests?|riots?|wildfires?|fire (kills|breaks|rips|engulfs))\b/i,
  celebrity: /\b(celebrit(y|ies)|actor|actress|singer|rapper|influencer|YouTuber|pop star|reality star|Bollywood star|Hollywood star|royal family)\b/i,
  controversy: /\b(controvers\w+|backlash|lawsuit|sued|sues|suing|accus(ed|es|ations?)|alleg(es|ed|ations?)|scandal|slammed|row over|feud|apologi[sz](es|ed)|divorce|arrested|boycott|fired|cancelled)\b/i,
  company: /\b(compan(y|ies)|CEO|firm|corporat\w+|bank|startup|chairman|shareholders?|billionaire|Boeing|Tesla|Google|Meta|Apple|Amazon|Microsoft|Adani|Reliance|Tata|Volkswagen|Nestl[eé]|Goldman|Deloitte|insurer|airline)\b/i,
  corpbad: /\b(scandal|fraud|bribe\w*|probe[ds]?|investigat\w+|fined|penalt(y|ies)|lawsuit|sued|sues|recall(s|ed)?|cover-?up|insider trading|whistle-?blower|bankrupt\w*|collapse|embezzle\w*|misconduct|data breach|antitrust|price-?fixing)\b/i,
  safety: /\b(alerts?|warnings?|recall(s|ed)?|outbreak|epidemic|evacuate|curfew|shelter in place|boil water|contaminat\w+|health emergency|virus|advisory|red alert|orange alert|heatwave|air quality)\b/i,
  disaster: /\b(earthquakes?|quakes?|aftershocks?|tsunamis?|cyclones?|hurricanes?|typhoons?|tornado(es)?|floods?|flooding|landslides?|mudslides?|volcan(o|ic|oes)|erupt(s|ed|ion)|wildfires?|bushfires?|avalanches?|drought|storm(s)?|blizzard|magnitude \d)\b/i,
  unexpected: /\b(unexpected(ly)?|surprise[ds]?|surprising|shock(ed|ing|s)?|stunn(ed|ing)|sudden(ly)?|unprecedented|first time ever|never before|out of nowhere|resigns|steps down)\b/i,
  history: /\b(archaeolog\w+|ancient|excavat\w+|unearth(ed|s)?|tomb|Bronze Age|Iron Age|medieval|Roman(-era)?|Viking|pharaoh|shipwreck|artefacts?|artifacts?|fossils?|prehistoric|ruins|century-old|lost city|mummy|mummies|hoard|manuscript)\b/i,
  science: /\b(scientists?|researchers?|astronomers?|physicists?|new study|study (finds|suggests|reveals)|telescope|NASA|asteroid|comet|exoplanet|black hole|species|genome|quantum|breakthrough|deep[- ]sea|ocean floor|neutrino|radio signal|fast radio burst)\b/i,
  internet: /\b(viral|TikTok|Instagram|Reddit|internet (sleuths?|users?|reacts?)|netizens|social media|meme|memes|livestream\w*|online (debate|mystery)|went viral|goes viral|trend(ing)?)\b/i
};
const NOTCRIME = /\b(movie|film|trailer|season \d|episode|series finale|novel|review:|box office|video game|crossword|recipe|horoscope)\b/i;
export function categorise(title, summary = '', tags = [], geo = null) {
  const c = new Set(), t = title, both = title + '. ' + summary;
  for (const x of tags) if (CATS[x]) c.add(x); if (tags.includes('unknown')) c.add('unsolved');
  const fiction = NOTCRIME.test(t);
  if (!fiction) {
    if (R.murder.test(t)) { c.add('murder'); c.add('crime'); }
    if (R.crime.test(t) && !/\b(no arrests?|decriminali|war crimes?)\b/i.test(t)) c.add('crime');
    if (R.threats.test(t)) { c.add('threats'); c.add('crime'); }
    if (R.missing.test(t)) c.add('missing');
    if (R.unsolved.test(t)) c.add('unsolved');
    if (R.strange.test(t)) c.add('strange');
    if (R.incidents.test(t)) c.add('incidents');
    if (R.disaster.test(t)) { c.add('disaster'); c.add('incidents'); }
    if (R.safety.test(t)) c.add('safety');
    if (R.history.test(t)) c.add('history');
    if (R.science.test(t)) c.add('science');
    if (R.unexpected.test(t)) c.add('unexpected');
  }
  if ((R.celebrity.test(both) || tags.includes('celebrity')) && R.controversy.test(t)) c.add('celebrity'); else c.delete('celebrity');
  if (R.company.test(t) && R.corpbad.test(t)) c.add('corporate'); else if (!tags.includes('corporate') || !R.corpbad.test(both)) c.delete('corporate');
  if (R.exclusive.test(t)) c.add('exclusive');
  if (R.internet.test(t)) c.add('internet');
  if (geo?.c === 'IN') c.add('india');
  c.add('world');
  return [...c];
}
// THE UNKNOWN: which kind of mystery, and whether it is still open
export function mystery(title, summary = '', cats = []) {
  const b = title + '. ' + summary;
  const isM = cats.includes('unsolved') || (cats.includes('missing') && /\b(years?|decades?) (ago|after|later)|cold case|vanished\b/i.test(b)) || (cats.includes('strange') && /\b(mysterious|unexplained|unidentified|unknown origin|strange signal|phenomenon|baffl\w+)\b/i.test(b)) || (cats.includes('history') && /\b(discover\w+|unearth\w*|lost|secret|hidden|reveal\w*|found)\b/i.test(title));
  if (!isM) return null;
  const kind = /\b(TikTok|Reddit|internet|online|website|viral)\b/i.test(b) && !cats.includes('history') ? 'internet' : cats.includes('crime') || cats.includes('murder') || cats.includes('missing') ? 'criminal' : cats.includes('history') ? 'historical' : 'scientific';
  const solved = /\b((finally )?solved|mystery (is )?over|identified (after|as|by)|explained|cracked|DNA (identifies|solves|links)|answer to|found alive)\b/i.test(title) && !/\b(un(solved|identified|explained)|not (been )?(solved|identified|explained))\b/i.test(title);
  return { kind, solved };
}

/* ---------------- crime status: only when the reporting says so ---------------- */
export function crimeStatus(title, summary = '') {
  const t = title, b = title + '. ' + summary;
  if (/\b(wrongl?y(ful)?(ly)? convict|conviction (is |was )?(overturned|quashed|vacated)|exonerat)/i.test(b)) return 'COURT PROCEEDINGS';
  if (/\b(acquitted|found not guilty|not guilty verdict|cleared of)\b/i.test(b)) return 'ACQUITTED';
  if (/\b(could|may|might|would|if|faces?|facing|seeks?|likely to|asks?|wants?)\b[^.]{0,40}\b(convicted|sentenced|jailed|life in prison|death penalty|prison)\b/i.test(t)) return 'COURT PROCEEDINGS';
  if (/\b(convicted (of|for|in|over)|found guilty|pleads guilty|pleaded guilty|sentenced to|jailed for|gets (life|\d+ years)|guilty verdict)\b/i.test(b) && !/\b(denies|denied|appeal)\b/i.test(t)) return 'CONVICTED';
  if (/\b(case closed|closes? (the )?(case|investigation|probe)|investigation (is )?closed)\b/i.test(b)) return 'CASE CLOSED';
  if (/\b(on trial|trial (begins|opens|starts|hears|continues)|in court|court (hears|told|rules|orders|grants|denies|rejects)|jury|appears? in court|bail (plea|granted|denied|hearing)|appeal|hearing|judge)\b/i.test(b)) return 'COURT PROCEEDINGS';
  if (/\b(charged (with|over|in)|charges (filed|against)|indicted|faces charges|charge-?sheet(ed)?|FIR (filed|registered))\b/i.test(b)) return 'CHARGES FILED';
  if (/\b(arrest(s|ed)|in custody|detained|held (over|after|in connection)|nabbed|apprehended)\b/i.test(b) && !/\b(no arrests?|not (been )?arrested|without arrest)\b/i.test(b)) return 'ARREST REPORTED';
  if (/\b(unsolved|cold case|still no answers|never (been )?(solved|found|caught))\b/i.test(b)) return 'UNSOLVED';
  if (/\b(investigat\w+|probe|police (hunt|appeal|search|seek)|manhunt|inquiry|detectives)\b/i.test(b)) return 'UNDER INVESTIGATION';
  return 'DEVELOPING';
}
// pictures are left out where they could be graphic or could expose a victim
export const noPicture = (t, s = '') => /\b(rape[ds]?|sexual(ly)? (assault|abus\w+)|molest\w*|child abuse|minor girl|minor boy|beheaded|dismember\w*|mutilat\w*|gore|graphic|corpse|suicide|charred)\b/i.test(t + ' ' + s);

/* ---------------- same story, many outlets ---------------- */
const STOP = new Set('a an the of to in on at for from by with and or as is are was were be been being it its that this these those his her their our your my he she they we you i who what when where why how which not no new after before over into out up down off about more most than then said says say will would could should can may might has have had do does did just now amid live updates update latest news breaking watch video photos report reports first year years day days week man men woman women people one two three us uk'.split(' '));
export function tokens(title) {
  return [...new Set(String(title).toLowerCase().replace(/[’']s\b/g, '').normalize('NFKD').replace(/[\u0300-\u036f]/g, '').replace(/[^\p{L}\p{N}]+/gu, ' ').split(' ')
    .filter(w => w && !STOP.has(w) && (w.length > 2 || /\d/.test(w)))
    .map(w => /^[a-z]{5,}$/.test(w) ? w.replace(/(ings?|ed|es|s)$/, '') : w).filter(w => w.length > 1))];
}
export function makeIdf(lists) { const df = new Map(); for (const l of lists) for (const w of l) df.set(w, (df.get(w) || 0) + 1); const n = Math.max(lists.length, 1); return { df, w: x => Math.log(1 + n / (df.get(x) || 1)) }; }
export function similar(a, b, idf) {
  if (!a.length || !b.length) return 0; const B = new Set(b); let s = 0, na = 0, nb = 0, hit = 0;
  for (const w of a) { const v = idf.w(w); na += v * v; if (B.has(w)) { s += v * v; hit++; } } for (const w of b) { const v = idf.w(w); nb += v * v; }
  return hit < 2 ? 0 : (hit < 3 ? .85 : 1) * s / Math.sqrt(na * nb);
}
export const SAME = .44;
export function clusterInto(events, items, now, idf) {
  // events: [{id, arts:[{tok,...}], last}]; items are added to the best matching event or start a new one
  const idx = new Map(); const add = (e, tok) => { for (const w of tok) { if ((idf.df.get(w) || 0) > 220) continue; let s = idx.get(w); if (!s) idx.set(w, s = new Set()); s.add(e); } };
  const byUrl = new Map(); for (const e of events) for (const a of e.arts) { byUrl.set(a.nu, e); add(e, a.tok); }
  const made = [];
  for (const it of [...items].sort((a, b) => (a.published || '').localeCompare(b.published || ''))) {
    const known = byUrl.get(it.nu); if (known) { const o = known.arts.find(a => a.nu === it.nu); if (o && o.title !== it.title) { o.was = o.was || o.title; o.title = it.title; o.tok = it.tok; } if (o) { o.image = o.image || it.image; o.summary = o.summary || it.summary; for (const g of it.cats || []) if (!o.cats.includes(g)) o.cats.push(g); } continue; }
    const cand = new Map(); for (const w of it.tok) for (const e of idx.get(w) || []) cand.set(e, (cand.get(e) || 0) + 1);
    let best = null, bs = SAME;
    for (const [e, n] of cand) {
      if (n < 2) continue;
      const near = Math.abs(Date.parse(it.published) - Date.parse(e.last)) < 96 * 36e5; if (!near) continue;
      let s = 0; for (const a of e.arts.slice(-10)) if (a.lang === it.lang) s = Math.max(s, similar(it.tok, a.tok, idf)); if (s > bs) { bs = s; best = e; }
    }
    if (!best) { best = { id: 'e' + hash(it.nu), arts: [], first: it.found, last: it.published, snaps: [] }; events.push(best); made.push(best); }
    best.arts.push(it); if (it.published > best.last) best.last = it.published; byUrl.set(it.nu, best); add(best, it.tok);
  }
  return made;
}
// outlets repeating one agency report count once
const WIRE = [[/\b(Reuters)\b/, 'Reuters'], [/\((AP)\)|\bAssociated Press\b/, 'AP'], [/\bAFP\b|Agence France/, 'AFP'], [/\bPTI\b/, 'PTI'], [/\bANI\b/, 'ANI'], [/\bIANS\b/, 'IANS'], [/\bBloomberg News\b/, 'Bloomberg']];
export function origins(arts, idf) {
  const keys = []; const seen = [];
  for (const a of arts) {
    if (a.kind === 'social') continue;
    const cite = `${a.summary || ''} ${a.by || ''}`; const w = WIRE.find(([re]) => re.test(cite)); let k = w && w[1] !== a.source ? w[1] : a.source;
    const dup = seen.find(s => s.source !== a.source && similar(s.tok, a.tok, idf) > .93); if (dup) k = dup.key;
    seen.push({ source: a.source, tok: a.tok, key: k }); if (!keys.includes(k)) keys.push(k);
  }
  return keys;
}
export function verify(arts, ind) {
  const T = arts.map(a => a.title).join(' | '), news = arts.filter(a => a.kind !== 'social');
  if (arts.some(a => a.trust === 'F' && /\b(false|fake|misleading|no(?=,)|debunk\w*|not true|hoax|doctored|old video|unrelated|AI-generated|fact[- ]check)\b/i.test(a.title))) return 'FALSE OR DEBUNKED';
  if (!news.length) return 'UNVERIFIED CLAIM';
  if (/\b(correction|corrected|retract(s|ed|ion))\b/i.test(T)) return 'CORRECTED';
  if (news.some(a => a.trust === 'O')) return 'OFFICIAL ANNOUNCEMENT';
  if (/\b(rumou?r(s|ed)?|reportedly|leak(s|ed)? (suggest|point|show|hint)|tipped to|said to be|expected to launch)\b/i.test(news[0].title) && ind < 3) return 'RUMOUR';
  if (/\b(disputes? (claim|report|account)|denies (report|claim|rumou?r)|contradict\w*|conflicting (reports|accounts))\b/i.test(T)) return 'DISPUTED';
  if (ind >= 3 && news.some(a => a.trust === 'W')) return 'VERIFIED REPORT';
  if (ind >= 2) return 'MULTIPLE INDEPENDENT SOURCES';
  return 'SINGLE-SOURCE REPORT';
}

/* ---------------- viral score: popularity only, never a sign that something is true ---------------- */
export const WEIGHTS = { velocity: 30, sources: 20, platforms: 15, recency: 15, abnormal: 10, spread: 10 };
const cap = x => Math.max(0, Math.min(1, x));
export function viral(e, now, w = WEIGHTS) {
  const h = t => (now - Date.parse(t)) / 36e5; const p = {}; const sn = e.snaps || [];
  // engagement velocity: likes, reposts, comments and votes gained per hour between two real measurements
  const m = sn.filter(s => s.g != null); p.velocity = null;
  if (m.length >= 2) { const b = m[m.length - 1], a = m.find(s => b.t - s.t <= 6 * 36e5 && b.t - s.t >= 5 * 6e4) || null; if (a) { const dh = (b.t - a.t) / 36e5; p.velocity = cap(Math.log10(1 + Math.max(0, b.g - a.g) / dh) / 3.5); } }
  const news = e.arts.filter(a => a.kind !== 'social'); const fresh = new Set(news.filter(a => h(a.published) <= 4).map(a => a.source)).size;
  p.sources = cap(fresh / 8);
  p.platforms = cap(((e.platforms || 1) - 1) / 3);
  p.recency = Math.exp(-Math.max(0, h(e.last)) / 8);
  // growth above normal: reports in the last 3 hours against this story's own earlier pace
  const age = Math.max(h(e.arts.reduce((x, a) => a.published < x ? a.published : x, e.last)), .5), now3 = e.arts.filter(a => h(a.published) <= 3).length;
  p.abnormal = e.arts.length >= 3 && age >= 4 ? cap((now3 / 3) / (Math.max(e.arts.length - now3, 1) / Math.max(age - 3, 1)) / 4) : null;
  p.spread = cap((new Set(e.arts.map(a => a.sc).filter(Boolean)).size - 1) / 5);
  let s = 0, tot = 0; for (const k in w) if (p[k] != null) { s += w[k] * p[k]; tot += w[k]; }
  const score = Math.round(100 * s / (tot || 1) * (e.arts.length < 2 && p.velocity == null ? .6 : 1));
  return { score, parts: Object.fromEntries(Object.entries(p).map(([k, v]) => [k, v == null ? null : Math.round(v * 100)])) };
}
export function trendLabel(e, v, now) {
  const sn = e.snaps || [], prev = [...sn].reverse().find(s => now - s.t > 50 * 6e4 && now - s.t < 4 * 36e5), peak = Math.max(0, ...sn.map(s => s.v || 0));
  const d = prev && prev.v != null ? v.score - prev.v : 0, countries = new Set(e.arts.map(a => a.sc).filter(Boolean)).size;
  if (now - Date.parse(e.first) < 45 * 6e4 && v.score < 55) return 'JUST DETECTED';
  if (d <= -8) return 'COOLING DOWN';
  if (v.score >= 70 && countries >= 5) return 'TRENDING GLOBALLY';
  if (v.score >= 60 && Math.abs(d) < 5 && prev && v.score >= peak - 3) return 'PEAKING';
  if (v.score >= 62) return 'GOING VIRAL';
  if (d >= 8 || v.score >= 48) return 'RAPIDLY RISING';
  if (v.score >= 30) return 'EMERGING';
  return '';
}

/* ---------------- alerts ---------------- */
export function alertFor(e, now) {
  const age = (now - Date.parse(e.first)) / 36e5; if (age > 24) return null;
  const c = e.cats, t = e.title, multi = e.ind >= 2 || e.ver === 'OFFICIAL ANNOUNCEMENT', strong = e.ind >= 3 || e.ver === 'OFFICIAL ANNOUNCEMENT'; let cat = '', p = 'REGULAR';
  if (/UNVERIFIED|RUMOUR|FALSE|DISPUTED/.test(e.ver)) return null;               // those go to the early-signals feed only
  if (c.includes('disaster') && e.mag >= 6) { cat = 'Breaking World News'; p = e.mag >= 7 ? 'URGENT' : 'HIGH PRIORITY'; }
  else if (c.includes('ai') && e.official && /\b(introduc\w+|launch\w*|releas\w+|announc\w+|unveil\w*|meet|now available)\b/i.test(t)) { cat = /\b(model|GPT|Claude|Gemini|Llama|Grok|Qwen|Mistral|DeepSeek|Sora|Opus|Sonnet|Nemotron)\b/i.test(t) ? 'New AI Models' : 'Major AI Breakthroughs'; p = 'HIGH PRIORITY'; }
  else if (c.includes('ai') && multi && /\b(launch\w*|releas\w+|unveil\w*|acqui\w+|raises)\b/i.test(t)) { cat = 'Major AI Breakthroughs'; p = 'IMPORTANT'; }
  else if (c.includes('breaking')) { cat = c.includes('crime') ? 'Major Crime Developments' : 'Breaking World News'; p = strong && e.ind >= 6 ? 'URGENT' : 'HIGH PRIORITY'; }
  else if (c.includes('sneakers') && /\b(release date|releas\w+|drops?|launch\w*)\b/i.test(t)) cat = 'Sneaker Releases';
  else if (c.includes('fragrance') && /\b(launch\w*|new fragrance|new perfume|introduc\w+|releas\w+|unveil\w*)\b/i.test(t)) cat = 'Fragrance Launches';
  else if (c.includes('watches') && /\b(introducing|unveil\w*|launch\w*|new|releas\w+|limited edition)\b/i.test(t)) cat = 'Watch Releases';
  else if (c.includes('fashion') && /\b(collaborat\w+|collab| x )\b/i.test(t)) cat = 'Major Collaborations';
  else if (c.includes('fashion') && /\b(creative director|appoint\w*|names|collection|steps down|joins)\b/i.test(t)) cat = 'Designer Brand Announcements';
  else if (c.includes('unknown') && multi) { cat = 'Unsolved Mystery Updates'; p = 'IMPORTANT'; }
  else if (c.includes('crime') && strong) { cat = 'Major Crime Developments'; p = 'IMPORTANT'; }
  else if (c.includes('exclusive') && c.includes('world')) { cat = 'Exclusive Reports'; }
  else if (e.v >= 60) { cat = 'Viral Stories'; p = 'IMPORTANT'; }
  else if (c.includes('unexpected') && multi) cat = 'Unexpected Announcements';
  // serious allegations and safety incidents never become urgent on one report
  if (cat && p === 'URGENT' && !strong) p = 'IMPORTANT';
  return cat ? { cat, p } : null;
}

/* ---------------- release details: only what the report itself states ---------------- */
const MON = 'jan feb mar apr may jun jul aug sep oct nov dec'.split(' ');
export function futureDate(text, now) {
  const mk = (m, d, y) => { const N = new Date(now); let Y = y ? +y : N.getUTCFullYear(); let t = Date.UTC(Y, MON.indexOf(m.slice(0, 3).toLowerCase()), +d, 12); if (!y && t < now - 20 * 864e5) t = Date.UTC(++Y, MON.indexOf(m.slice(0, 3).toLowerCase()), +d, 12); return t; };
  const M = '(Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|June?|July?|Aug(?:ust)?|Sept?(?:ember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)\\.?';
  const W = '(?:releas\\w+|launch\\w*|drop(?:s|ping)?|available|arriv\\w+|on sale|out)\\b[^.!?]{0,60}?\\b';
  let m = text.match(new RegExp(`${W}${M}\\s+(\\d{1,2})(?:st|nd|rd|th)?\\b(?:,?\\s+(20\\d\\d))?`, 'i')), r;
  if (m) r = mk(m[1], m[2], m[3]); else if ((m = text.match(new RegExp(`${W}(\\d{1,2})(?:st|nd|rd|th)?\\s+(?:of\\s+)?${M}(?:,?\\s+(20\\d\\d))?`, 'i')))) r = mk(m[2], m[1], m[3]);
  if (!r || r < now - 864e5 || r > now + 330 * 864e5) return null; return new Date(r).toISOString().slice(0, 10);
}
export function details(desk, title, text) {
  const b = title + '. ' + text, o = {}; const g = (re, i = 0) => { const m = b.match(re); return m ? m[i].trim() : ''; };
  const price = g(/(?:US\s?)?[$£€₹]\s?\d[\d,]*(?:\.\d\d)?|\b(?:CHF|USD|EUR|GBP|INR|AED|Rs\.?)\s?\d[\d,]*(?:\.\d\d)?/); if (price) o.price = price;
  if (desk === 'watches') { const mm = g(/\b\d{2}(?:\.\d+)?\s?mm\b/i); if (mm) o.size = mm; const wr = g(/\b\d{2,4}\s?m(?:etres|eters)?\b(?= (?:of )?water)/i); if (wr) o.water = wr; const lim = g(/\blimited (?:edition )?(?:to|of) \d[\d,]*\b[^.,]{0,18}/i); if (lim) o.limited = lim; const mv = g(/\b(?:calibre|caliber|cal\.)\s?[\w.-]+/i); if (mv) o.movement = mv; const mat = g(/\b(titanium|steel|ceramic|platinum|bronze|rose gold|yellow gold|white gold|carbon)\b/i); if (mat) o.material = mat; }
  if (desk === 'fragrance') {
    const c = g(/\b(extrait de parfum|eau de parfum|eau de toilette|eau de cologne|parfum|cologne)\b/i); if (c) o.concentration = c;
    for (const [k, re] of [['top', /top notes?(?: of| include| are|:)\s*([^.;]{4,110}?)(?=[.;]|,? (?:middle|heart|base)|$)/i], ['heart', /(?:middle|heart) notes?(?: of| include| are|:)\s*([^.;]{4,110}?)(?=[.;]|,? base|$)/i], ['base', /base notes?(?: of| include| are|:)\s*([^.;]{4,110}?)(?=[.;]|$)/i], ['notes', /\bnotes? (?:include|of|are|:)\s*([^.;]{4,120})/i], ['perfumer', /\b(?:perfumer|developed by|created by|composed by)\s+([A-Z][\w'’-]+ [A-Z][\w'’-]+)/]]) { const m = b.match(re); if (m) o[k] = m[1].trim(); }
    if (o.top || o.heart || o.base) delete o.notes; const ml = g(/\b\d{2,3}(?:\s?(?:and|\/|,)\s?\d{2,3})*\s?ml\b/i); if (ml) o.size = ml;
  }
  if (desk === 'sneakers') { const s = g(/\b[A-Z]{2}\d{4}-\d{3}\b|\b[A-Z]{1,2}\d{4,5}\b/); if (s) o.style = s; }
  const win = g(/\b(?:spring|summer|fall|autumn|winter|holiday|early|late|mid)[ -](?:season )?20\d\d\b/i); if (win) o.window = win;
  if (/\bIndia\b/.test(b)) o.india = 'Mentioned in the report';
  return o;
}

/* ---------------- briefings: 7:00, 13:00 and 20:00 India time ---------------- */
export const SLOTS = [['morning', 7], ['afternoon', 13], ['evening', 20]];
export function dueSlots(now, have) { const t = ist(now); return SLOTS.filter(([n, h]) => t.hour >= h && !have.includes(t.day + ':' + n)).map(([n]) => ({ day: t.day, slot: n })); }
