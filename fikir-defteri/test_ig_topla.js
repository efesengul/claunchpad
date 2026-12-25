// node test_ig_topla.js  -> ig-topla.js'i sahte tarayıcıyla çalıştırır (ağ yok): yarıda kalan toplama sonraki turda tamamlanmalı
const assert = require('assert'), fs = require('fs');
const kaynak = fs.readFileSync(__dirname + '/ig-topla.js', 'utf8');
const simdi = Math.floor(Date.now() / 1000), depo = new Map();
const localStorage = { getItem: k => depo.get(k) ?? null, setItem: (k, v) => depo.set(k, String(v)), removeItem: k => depo.delete(k) };

// sayfalar: her biri tek gönderi; kirik = o sayfada HTTP 400
async function tur(bilinen, sayfalar, kirik) {
  const window = {}, istek = [];
  let indirilen = [];
  const fetch = async url => {
    const i = Number(new URL(url, 'https://x.test').searchParams.get('max_id') || 0); istek.push(i);
    if (i === kirik) return { ok: false, status: 400 };
    return { ok: true, json: async () => ({ items: [{ media: { code: sayfalar[i], taken_at: simdi, media_type: 1, image_versions2: { candidates: [{ url: 'u' }] } } }],
      more_available: i + 1 < sayfalar.length, next_max_id: String(i + 1) }) };
  };
  const document = { cookie: 'csrftoken=t', createElement: () => ({ click() {} }) };
  class Blob { constructor([v]) { indirilen = JSON.parse(v).map(x => x.id); } }
  new Function('window', 'document', 'fetch', 'localStorage', 'Blob', 'URL', 'setTimeout', kaynak.replace('/*BILINEN*/[]', JSON.stringify(bilinen)))(
    window, document, fetch, localStorage, Blob, Object.assign(function (...a) { return new URL(...a); }, { createObjectURL: () => '' }), f => setImmediate(f));
  while (window.__topla.durum === 'çalışıyor') await new Promise(r => setImmediate(r));
  return { durum: window.__topla.durum, indirilen, istek };
}

(async () => {
  const s = ['C', 'B', 'A'];
  const ilk = await tur([], s, 1);
  assert(ilk.durum.startsWith('hata'), ilk.durum); assert.deepStrictEqual(ilk.indirilen, ['C']);
  const ikinci = await tur(['instagram-C'], s);
  assert.deepStrictEqual(ikinci.indirilen, ['B', 'A'], 'yarım kalan turun gerisi alınmadı');
  // tamamlanan turdan sonra yine ilk bilinen sayfada durur
  const ucuncu = await tur(['instagram-C', 'instagram-B', 'instagram-A'], s);
  assert.deepStrictEqual(ucuncu.istek, [0]);
  // site localStorage'ı kapatmış/silmiş olsa da toplama çalışır
  localStorage.getItem = localStorage.setItem = localStorage.removeItem = () => { throw new Error('localStorage yok'); };
  const dorduncu = await tur([], s);
  assert.strictEqual(dorduncu.durum, 'bitti'); assert.deepStrictEqual(dorduncu.indirilen, s);
  console.log('ok');
})().catch(e => { console.error(e.message); process.exit(1); });
