// x.com/i/bookmarks sekmesinde çalıştırılır (X bunu History > Bookmarks'a yönlendiriyor). Sayfayı kaydırır, ekrandaki
// gönderileri okur, bitince x-yerimleri-<zaman>.json olarak İndirilenler'e indirir. Arka planda döner: durum window.__topla'da.
// shortcut: X'in arka uç cevapları okunamıyor (07.12.2026'da /1.1/flow/timeline.json boş görünüyor), bu yüzden DOM okunuyor;
// uzun tweetler "Show more" ile kısalır: o kayıtlarda kesik=true, isleme adımında gönderi açılıp tamamı okunur.
// BILINEN: `python araclar.py bilinen` çıktısı; sayfa sonunda art arda 5 kaydırmada yeni bir şey gelmezse durur.
const BILINEN = new Set(/*BILINEN*/[]);
// GUN: art arda 20 gönderi son GUN günden eskiyse durur (yer imleri eklenme sırasında; araclar.py SINIR_GUN ile aynı; 0 = hepsi)
const GUN = 90, SINIR = GUN ? Date.now() - GUN * 86400000 : 0;
window.__topla = { durum: 'çalışıyor', n: 0 };
(async () => {
  let eski = 0;
  const bm = new Map(), uyu = ms => new Promise(r => setTimeout(r, ms));
  const gonderiVar = () => !!document.querySelector('article a[href*="/status/"]'); // yoksa oturum kapalı ya da sayfa yüklenmedi
  const oku = () => {
    let yeni = 0;
    for (const a of document.querySelectorAll('article')) {
      // gönderinin kendi linki: zaman damgası (<time>) taşıyan ilk /status/ linki; alıntılanan gönderininki ondan sonra gelir
      const st = (a.querySelector('a[href*="/status/"] time')?.closest('a') ?? a.querySelector('a[href*="/status/"]'))?.getAttribute('href');
      if (!st || !/^\/[^/]+\/status\/\d+$/.test(st)) continue;
      const [, author, , id] = st.split('/');
      if (bm.has(id)) continue;
      eski = Number((BigInt(id) >> 22n) + 1288834974657n) < SINIR ? eski + 1 : 0;  // X kimliğinde zaman var
      if (BILINEN.has('x-' + id)) { bm.set(id, null); continue; }
      const imgs = [...a.querySelectorAll('img')].map(i => i.src);
      const video = a.querySelector('video') || imgs.some(s => /video_thumb|tweet_video/.test(s));
      bm.set(id, {
        platform: 'x', id, url: 'https://x.com' + st, author,
        text: [...a.querySelectorAll('div[lang]')].map(e => e.innerText).join('\n\n[Alıntı] '),
        kesik: [...a.querySelectorAll('button, [role=button], a')].some(e => /^(Show more|Daha fazla göster)$/i.test(e.textContent.trim())),
        media: imgs.filter(s => /pbs\.twimg\.com\/media\//.test(s)).map(s => ({ type: 'photo', url: s.replace(/name=\w+/, 'name=orig') }))
          .concat(video ? [{ type: 'video', url: 'https://x.com' + st }] : []),
        links: [...new Set([...a.querySelectorAll('a[href]')].map(x => x.href).filter(h => /^https?:/.test(h) && !/^https:\/\/([\w-]+\.)?(x|twitter)\.com\//.test(h)))],
        sira: bm.size,
      });
      yeni++;
    }
    return yeni;
  };
  try {
    window.scrollTo(0, 0); await uyu(2500);
    if (!gonderiVar()) throw new Error('sayfada gönderi yok: oturum kapalı ya da sayfa yüklenmedi');
    for (let bos = 0; bos < 5 && eski < 20;) {
      // yalnızca sayfa sonunda boş kaydırma sayılır: uzun bir gönderi (ya da küçük pencere) ortada 5 boş kaydırma yaptırabiliyor
      const altta = scrollY + innerHeight >= document.documentElement.scrollHeight - 100;
      bos = oku() ? 0 : altta ? bos + 1 : 0;
      window.__topla.n = [...bm.values()].filter(Boolean).length;
      // sonda X yeni sayfayı bazen 5-10 sn'de getiriyor: orada daha uzun bekle (5 × 4 sn)
      window.scrollBy(0, Math.round(innerHeight * 0.8)); await uyu(altta ? 4000 : 1500);
    }
    window.__topla.durum = 'bitti';
  } catch (e) { window.__topla.durum = 'hata: ' + e.message + (bm.size ? ` (toplanan ${bm.size} kayıt yine de indirildi)` : ''); }
  if ([...bm.values()].some(Boolean)) { // hata olsa da toplananlar kaybolmasın
    // sonuç sayfada da kalır: Chrome aynı siteden art arda indirmeyi engellerse window.__indir() ile yeniden indirilir
    const veri = JSON.stringify([...bm.values()].filter(Boolean)), ad = `x-yerimleri-${Date.now()}.json`;
    window.__indir = () => { const a = document.createElement('a');
      a.href = URL.createObjectURL(new Blob([veri], { type: 'application/json' })); a.download = ad; a.click(); return ad; };
    window.__indir();
  }
})();
'başladı';
