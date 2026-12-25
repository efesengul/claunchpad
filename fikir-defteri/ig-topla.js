// instagram.com sekmesinde (giriş yapılmış) çalıştırılır. Instagram web uygulamasının kendi "kaydedilenler" adresini sayfa sayfa
// çeker, bitince ig-kaydedilenler-<zaman>.json olarak İndirilenler'e indirir. Arka planda döner: durum window.__topla'da.
// Başlıklar instaloader'dan (MIT) alındı; adres 07.12.2026'da denendi (sayfa başına ~21 gönderi).
// BILINEN: `python araclar.py bilinen` çıktısı; bir sayfanın tamamı biliniyorsa durur (yalnızca yeniler gelir).
const BILINEN = new Set(/*BILINEN*/[]);
// GUN: bir sayfada son GUN günden hiç gönderi kalmayınca durur (araclar.py SINIR_GUN ile aynı; 0 = hepsi)
const GUN = 90, SINIR = GUN ? Date.now() / 1000 - GUN * 86400 : 0;
window.__topla = { durum: 'çalışıyor', n: 0 };
(async () => {
  const csrf = (document.cookie.match(/csrftoken=([^;]+)/) || [])[1] || '';
  const bas = { 'x-ig-app-id': '936619743392459', 'x-csrftoken': csrf, 'x-requested-with': 'XMLHttpRequest' };
  const uyu = ms => new Promise(r => setTimeout(r, ms)), hepsi = [];
  const medya = m => m.media_type === 2
    ? [{ type: 'video', url: m.video_versions?.[0]?.url }]
    : m.media_type === 8 ? (m.carousel_media || []).flatMap(medya)
    : [{ type: 'photo', url: m.image_versions2?.candidates?.[0]?.url }];
  // önceki tur yarıda kaldıysa bilinen sayfalar taramayı durdurmaz (yoksa gerisi hiç gelmez); tur tamamlanınca işaret kalkar
  const isaret = (is) => { try { return is(localStorage, 'fikirToplaYarim'); } catch { return null; } }; // depo kapalıysa toplama yine çalışır
  const yarim = isaret((d, k) => d.getItem(k));
  try {
    if (!csrf) throw new Error('oturum kapalı (csrftoken yok)');
    isaret((d, k) => d.setItem(k, '1'));
    for (let max = '', sayfa = 0; ; sayfa++) {
      let r;
      for (let dene = 0; ; dene++) { // 429/5xx: biraz bekleyip tekrar
        r = await fetch('/api/v1/feed/saved/posts/' + (max ? '?max_id=' + encodeURIComponent(max) : ''), { credentials: 'include', headers: bas });
        if (r.ok || dene >= 3 || (r.status !== 429 && r.status < 500)) break;
        await uyu(10000 * (dene + 1));
      }
      if (!r.ok) throw new Error('HTTP ' + r.status + ' (sayfa ' + sayfa + ')');
      const j = await r.json();
      let yeni = 0, taze = 0;
      for (const { media: m } of j.items || []) {
        if (m?.taken_at >= SINIR) taze++;
        if (!m?.code || BILINEN.has('instagram-' + m.code) || hepsi.some(x => x.id === m.code)) continue;
        const text = m.caption?.text || '';
        hepsi.push({
          platform: 'instagram', id: m.code, url: `https://www.instagram.com/p/${m.code}/`, author: m.user?.username, text,
          media: medya(m).filter(x => x.url), links: text.match(/https?:\/\/\S+/g) || [], posted: m.taken_at, sira: hepsi.length,
        });
        yeni++;
      }
      window.__topla.n = hepsi.length;
      if ((!yeni && !yarim) || !taze || !j.more_available || !j.next_max_id) break;
      max = j.next_max_id; await uyu(1500);
    }
    isaret((d, k) => d.removeItem(k));
    window.__topla.durum = 'bitti';
  } catch (e) { window.__topla.durum = 'hata: ' + e.message + (hepsi.length ? ` (toplanan ${hepsi.length} kayıt yine de indirildi)` : ''); }
  if (hepsi.length) { // hata olsa da toplananlar kaybolmasın
    // sonuç sayfada da kalır: Chrome aynı siteden art arda indirmeyi engellerse window.__indir() ile yeniden indirilir
    const veri = JSON.stringify(hepsi), ad = `ig-kaydedilenler-${Date.now()}.json`;
    window.__indir = () => { const a = document.createElement('a');
      a.href = URL.createObjectURL(new Blob([veri], { type: 'application/json' })); a.download = ad; a.click(); return ad; };
    window.__indir();
  }
})();
'başladı';
