// Run with: node --test engine/test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import * as L from './lib.mjs';
const NOW = Date.parse('2026-12-24T12:00:00Z'), at = h => new Date(NOW - h * 36e5).toISOString();
const art = (title, source, h, o = {}) => ({ nu: 'https://x/' + L.hash(title + source), title, source, published: at(h), found: at(h), lang: 'en', trust: 'N', kind: 'news', summary: '', cats: ['world'], sc: 'US', tok: L.tokens(title), ...o });
const BG = Array.from({ length: 200 }, (_, i) => L.tokens(`filler${i} council budget vote number${i} region${i % 9}`));

test('feed text can never carry code', () => {
  const [a] = L.parseFeed('<rss><item><title><![CDATA[Hi <script>alert(1)</script> &lt;img onerror=x&gt; there]]></title><link>https://a.com/x</link><pubDate>Thu, 24 Dec 2026 10:00:00 GMT</pubDate></item><item><title>Bad</title><link>javascript:alert(1)</link></item></rss>', NOW);
  assert.equal(a.title, 'Hi there'); assert.equal(L.safeUrl('javascript:alert(1)'), '');
});
test('dates: real ones kept, future ones refused, India time understood', () => {
  assert.equal(L.parseDate('Thu, 24 Dec 2026 15:30:00 IST', NOW), '2026-12-24T10:00:00.000Z'); assert.equal(L.parseDate('2027-01-05T00:00:00Z', NOW), null); assert.equal(L.parseDate('rubbish', NOW), null);
});
test('tracking tags do not make a second copy of a story', () => assert.equal(L.normUrl('https://www.a.com/s/1?utm_source=x&id=2#top'), L.normUrl('http://a.com/s/1?id=2')));
test('private details are removed', () => {
  const s = L.redact('Call 040-2345-6789 or mail a.b@c.com, he lives at 14 Green Park Road.'); assert.ok(!/2345|a\.b@|Green Park/.test(s), s); assert.equal(L.redact('Killed 2026 people in 1999'), 'Killed 2026 people in 1999');
});
test('an allegation is never shown as a conviction', () => {
  assert.equal(L.crimeStatus('Man arrested over murder of teacher'), 'ARREST REPORTED'); assert.equal(L.crimeStatus('Ex-banker charged with fraud'), 'CHARGES FILED'); assert.equal(L.crimeStatus('Suspect could be jailed for life if found guilty'), 'COURT PROCEEDINGS');
  assert.equal(L.crimeStatus('Actor faces 10 years in prison over assault claims'), 'COURT PROCEEDINGS'); assert.equal(L.crimeStatus('Nurse found not guilty of murder'), 'ACQUITTED'); assert.equal(L.crimeStatus('Driver sentenced to 12 years for killing'), 'CONVICTED');
  assert.equal(L.crimeStatus('Man wrongly convicted of murder is freed'), 'COURT PROCEEDINGS'); assert.equal(L.crimeStatus('Police probe mysterious death'), 'UNDER INVESTIGATION');
});
test('the same event from several outlets becomes one story, others stay apart', () => {
  const a = [art('Magnitude 7.1 earthquake strikes northern Japan, tsunami warning issued', 'A', 3), art('Tsunami warning issued after 7.1 earthquake hits northern Japan', 'B', 2.5), art('Japan earthquake: tsunami warning after magnitude 7.1 quake in north', 'C', 2), art('Prime minister of Canada announces resignation in Ottawa', 'D', 2), art('Canada prime minister resignation: what happens in Ottawa', 'E', 1)];
  const ev = []; L.clusterInto(ev, a, NOW, L.makeIdf([...BG, ...a.map(x => x.tok)])); assert.equal(ev.length, 2, ev.map(e => e.arts.map(x => x.title)).join('\n')); assert.equal(ev[0].arts.length, 3);
  L.clusterInto(ev, a, NOW, L.makeIdf([...BG, ...a.map(x => x.tok)])); assert.equal(ev[0].arts.length, 3, 'seeing the same links again adds nothing');
});
test('copies of one agency report are one source', () => {
  const idf = L.makeIdf(BG), a = [art('Dam collapses in Peru', 'P1', 2, { summary: 'LIMA (Reuters) - ...' }), art('Dam collapse in Peru kills dozens', 'P2', 2, { summary: 'By Reuters' }), art('Peru dam collapse latest', 'P3', 1)];
  assert.deepEqual(L.origins(a, idf), ['Reuters', 'P3']);
});
test('verification follows evidence, not popularity', () => {
  assert.equal(L.verify([art('x', 'someone', 1, { kind: 'social', trust: 'P' })], 0), 'UNVERIFIED CLAIM'); assert.equal(L.verify([art('Apple tipped to launch foldable', 'A', 1)], 1), 'RUMOUR'); assert.equal(L.verify([art('Dam breaks', 'A', 1)], 1), 'SINGLE-SOURCE REPORT');
  assert.equal(L.verify([art('Dam breaks', 'A', 1), art('b', 'B', 1)], 2), 'MULTIPLE INDEPENDENT SOURCES'); assert.equal(L.verify([art('Dam breaks', 'A', 1, { trust: 'W' })], 3), 'VERIFIED REPORT'); assert.equal(L.verify([art('No, this video does not show a dam break', 'Alt News', 1, { trust: 'F' })], 1), 'FALSE OR DEBUNKED');
});
test('viral score uses only real measurements', () => {
  const e = { arts: [art('a', 'A', 1)], last: at(1), first: at(1), platforms: 1, snaps: [{ t: NOW, g: null }] }; assert.equal(L.viral(e, NOW).parts.velocity, null, 'no numbers, no velocity');
  e.snaps = [{ t: NOW - 36e5, g: 0 }, { t: NOW, g: 900 }]; const hot = L.viral(e, NOW); assert.ok(hot.parts.velocity > 80); assert.ok(hot.score <= 100);
  e.snaps = [{ t: NOW - 36e5, g: 900 }, { t: NOW, g: 900 }]; assert.equal(L.viral(e, NOW).parts.velocity, 0);
});
test('unconfirmed claims never become alerts, and one report is never urgent', () => {
  const e = { first: at(.2), last: at(.2), cats: ['world', 'crime', 'breaking'], title: 'Death threat', ind: 1, ver: 'UNVERIFIED CLAIM', v: 90 }; assert.equal(L.alertFor(e, NOW), null); assert.notEqual(L.alertFor({ ...e, ver: 'SINGLE-SOURCE REPORT' }, NOW)?.p, 'URGENT'); assert.equal(L.alertFor({ ...e, ver: 'VERIFIED REPORT', ind: 7 }, NOW).p, 'URGENT');
});
test('release dates and product facts come only from the text', () => {
  assert.equal(L.futureDate('The pair releases on January 17 for $180', NOW), '2027-01-17'); assert.equal(L.futureDate('It released in 2020', NOW), null);
  const w = L.details('watches', 'New diver', '39.5mm titanium case, limited to 500 pieces, CHF 4,200'); assert.equal(w.size, '39.5mm'); assert.equal(w.price, 'CHF 4,200'); assert.equal(w.water, undefined);
  const f = L.details('fragrance', 'New', 'Top notes of bergamot and pear, heart notes of rose, base notes of oud.'); assert.equal(f.top, 'bergamot and pear'); assert.equal(f.base, 'oud');
});
test('places', () => { assert.deepEqual(L.locate('Fire breaks out in Hyderabad market'), { c: 'IN', st: 'Telangana', ci: 'Hyderabad' }); assert.equal(L.locate('Police in Texas arrest two').c, 'US'); assert.equal(L.locate('Something happened'), null); });
test('controlled clock: a new India day brings new briefings at 7:00, 13:00 and 20:00', () => {
  const T = s => Date.parse(s); assert.deepEqual(L.dueSlots(T('2026-12-25T00:30:00Z'), []), [], '6:00 in India: nothing yet'); assert.deepEqual(L.dueSlots(T('2026-12-25T01:31:00Z'), ['2026-12-24:evening']), [{ day: '2026-12-25', slot: 'morning' }]);
  assert.equal(L.ist(T('2026-12-24T18:29:00Z')).day, '2026-12-24'); assert.equal(L.ist(T('2026-12-24T18:31:00Z')).day, '2026-12-25'); assert.deepEqual(L.dueSlots(T('2026-12-25T14:40:00Z'), ['2026-12-25:morning', '2026-12-25:afternoon']).map(x => x.slot), ['evening']);
});
test('mysteries: solved and unsolved are told apart', () => { assert.equal(L.mystery('Mystery of 1948 beach body finally solved by DNA', '', ['unsolved']).solved, true); assert.equal(L.mystery('Mysterious radio signal remains unexplained', '', ['unsolved', 'science']).solved, false); assert.equal(L.mystery('Parliament passes budget', '', ['world']), null); });
