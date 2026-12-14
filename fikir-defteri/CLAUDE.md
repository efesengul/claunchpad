# Fikir Defteri

Instagram'da kaydedilen ve X'te yer imine eklenen yapay zeka repoları, skill'ler, tarzlar, fikirler burada **tek bir not** olur:
ne olduğu, kullanıcının neden kaydettiği, nasıl uygulanacağı. Claunchpad'deki **Fikirler** penceresi bu notları listeler ve
seçilen notu bir projenin `from bookmarked ideas\` klasörüne gönderir.

- `yeni/<platform>-<id>.json`: toplanan ham kayıt (metin, medya adresleri, linkler). Kişisel veri, git'e girmez.
- `notlar/<platform>-<id>.md`: defter. Not varsa kayıt işlenmiş sayılır (ayrı durum dosyası yok).
- `atlanan/<platform>-<id>.txt`: fikir olmadığı için elenen kayıt (içinde sebep).
- `medya/<platform>-<id>/`: fotoğraflar, video kareleri, `rapor.json` (konuşma metni, açılmış linkler). Video dosyası saklanmaz.
- `tarzlar/<ad>/`: tarz notlarından kullanıma hazır `STIL.md` + `ref/` kareleri. `kurulum/<repo>/`: denenecek repoların sığ
  klonu (çalıştırılmamış), deneme komutları `kurulum/_*-rehberi.md`. `DEFTER.md`: konuya göre dizin (`araclar.py dizin` üretir).
  Üçü de kişisel, git'e girmez.
- `araclar.py`: `bilinen`, `al`, `ozet`, `atla`, `bekleyen`, `medya <kimlik>`, `dizin`. `x-topla.js` / `ig-topla.js`: tarayıcıda toplama.

Kullanıcı "topla", "bookmarkları çek" ya da "işle" dediğinde aşağıdaki akış. İkisini birden isterse önce topla, sonra işle.

## 1. Topla (Claude in Chrome)

Tarayıcı araçlarıyla, kullanıcının oturum açmış Chrome'unda, yeni bir sekmede:

1. `python araclar.py bilinen` çıktısını al.
2. **X:** sekmede `https://x.com/i/bookmarks` aç (History > Bookmarks'a yönlenir). `x-topla.js` içeriğini oku,
   `/*BILINEN*/[]` yerine 1. adımın dizisini koyup `javascript_tool` ile çalıştır. Betik arka planda kaydırır:
   birkaç saniyede bir `window.__topla` oku; `durum` "bitti" olunca sonuç İndirilenler'e iner.
3. **Instagram:** aynı sekmede `https://www.instagram.com/` aç, `ig-topla.js` için aynı şey.
4. `python araclar.py al` (İndirilenler'deki dosyaları alır ve siler). Kaç yeni kayıt geldiğini kullanıcıya söyle.
   "0 dosya" derse sekmeyi **kapatma**: Chrome aynı siteden art arda otomatik indirmeyi engellemiş olabilir (adres
   çubuğunda engellendi simgesi). Kullanıcıdan o site için "otomatik indirmelere izin ver" demesini iste, sonra
   sekmede `window.__indir()` çalıştırıp `al`'ı tekrarla. Sonuç sekmede durdukça kaybolmaz.
5. Dosya alındıktan sonra açtığın sekmeyi kapat.

`durum` "hata: ..." olursa ya da sayı hiç artmazsa: sayfanın gerçekten yüklendiğine ve oturumun açık olduğuna bak, bir kez
daha dene, olmazsa durup kullanıcıya hatayı söyle. Platform sayfa yapısını değiştirmiş olabilir; betiği ancak kullanıcıyla düzelt.

## 2. İşle

**Önce ele.** Yer imlerinin hepsi fikir değil (haber, siyaset, kişisel paylaşım, şaka, yetişkin içerik...).
`python araclar.py ozet` ile bekleyenlerin tek satırlık listesini oku. Yapay zekâ, yazılım, araç, tasarım/üretim
tarzı, iş ya da proje fikriyle **bariz şekilde ilgisiz** olanları gruplar halinde işaretle:
`python araclar.py atla "<kısa sebep>" <kimlik> <kimlik> ...` (bir daha toplanmaz, işlenmez). Emin değilsen (metni boş,
yalnızca video, belirsiz) eleme, işle. İçerik hakkında yorum yapma; sebep yalnızca kategori olsun ("haber", "kişisel").

Sonra `projeler.md`'yi hazırla (aşağıda 4. adım; alt ajanlardan **önce**, ana oturum yapar) ve `python araclar.py bekleyen`
listesindeki her kayıt için bir not yaz. 5'ten fazla kayıt varsa 5'erli gruplar halinde alt ajanlara (Agent, model sonnet)
dağıt, hepsini tek mesajda başlat. Ajana kimlikleri ve "fikir-defteri/CLAUDE.md'deki 'Her kayıt için' adımlarını uygula"
de; her ajan yalnızca kendi `notlar/<kimlik>.md` dosyalarını yazar, ortak dosyaya dokunmaz, tarayıcı gerektiren
kayıtları not yazmadan geri bildirir (onları ana oturum tarayıcıyla bitirir).

Her kayıt için:
1. `yeni/<kimlik>.json` oku. `kesik: true` ise ya da metin ve medya ikisi de boşsa bu kayıt **tarayıcı ister**
   (metin boş ama fotoğraf/video varsa istemez: medyaya bak):
   tarayıcın varsa gönderiyi açıp oku ve devam et; yoksa (alt ajan) not yazma, `medya` çalıştırma, raporunda
   `<kimlik>: tarayıcı gerekli (<sebep>)` diye bildir. Medyaya baktıktan sonra fikir olmadığı belli olursa (mizah, kişisel...)
   not yazma: `python araclar.py atla "fikir değil (<kategori>)" <kimlik>` (alt ajan da yapar; yanlış kimliği komut reddeder).
2. `python araclar.py medya <kimlik>` çalıştır. Sonuç hem ekrana hem `medya/<kimlik>/rapor.json`'a yazılır: yolları
   ve konuşmayı oradan oku. Kısa videolar saniyeler, 10 dakikalık konuşmalı video birkaç dakika sürer (ilk seferde
   konuşma modeli de iner): zaman aşımını 10 dakika ver; komut arka plana düşerse bitmesini bekle, `rapor.json`
   oluşunca devam et. Fotoğraf ve kareleri Read ile **gerçekten bak**. "(konuşma yok ...)" normaldir (müzikli/sessiz
   video): o zaman kareler ve metin yeter. Fikir çoğu zaman videonun içinde
   anlatılır, açıklama metni yetmez.
3. Linklerde GitHub reposu varsa `gh api repos/<sahip>/<repo>` ve README'nin başını oku. `rapor.json`'da hata varsa
   (video/foto inmedi) 1. adımdaki gibi tarayıcı ister. Link çoğu zaman verilmez ("yorum yaz, DM'den atayım",
   "linki bio'da"; iki platformda da): aracın adını metinden/konuşmadan/karelerden bul, `gh search repos <ad>` ile ara.
4. Projeleri eşleştir: `projeler.md` yoksa ya da 7 günden eskiyse yeniden yaz. Proje listesi:
   `powershell -NoProfile -Command "[Console]::OutputEncoding=[Text.Encoding]::UTF8; . ..\panel.ps1 -NoUI; Get-Items | ? Exists | select Name,Dir | ConvertTo-Csv -NoTypeInformation"`,
   her projenin CLAUDE.md / README başından bir satırlık "ne iş yapar" çıkar (yoksa
   klasörün dosya listesinden tahmin et). Satır biçimi: `- <ad>: <ne iş yapar>`.
5. Notu yaz (UTF-8). Anlamadığın şeyi uydurma; emin olmadığın yere "(tahmin)" yaz. Üst bilgide değerleri tırnaksız
   yaz, her alan tek satır; `tarih` bugünün tarihi (sistem saati).

```markdown
---
baslik: <en fazla 7 kelime; aracın/tekniğin/kanalın adıyla başlar, neyi verdiği belli: "Seedance 2.5: ürün videosu prompt şablonu">
ozet: <tek cümle, en fazla 95 karakter: somut olarak ne kazandırır; sonunda " — dene", " — izle", " — atla" ya da " — uygula">
platform: x | instagram
kaynak: <gönderi linki>
yazar: <@hesap>
tarih: <bugün, YYYY-MM-DD>
tur: repo | skill | arac | tarz | fikir | egitim | ilham
konu: ai-video | kodla-video | icerik | cekim | uygulama | tasarim | claude | diger
etiketler: [..]
uygun_projeler: [<projeler.md'deki adlar, en uygun önce; yalnızca fikrin o projede somut bir işe yarayacağı yerler, yoksa boş>]
durum: yeni
hedef_proje:
---

## Ne bu
<2-4 cümle: gönderide ne gösteriliyor/anlatılıyor; video konuşmasının özü>

## Neden kaydetmiş olabilirsin
<kullanıcının projeleri ve ilgileriyle bağ>

## Uygulama planı
1. <somut adım: ne kurulacak, hangi dosya, hangi komut>
2. ...

## Kaynaklar
- Gönderi: <link>
- <repo / makale / araç linkleri>
```

Notun sonuna `## Araştırma (<tarih>)` ekle: gönderideki iddiaları web'de doğrula (resmi link, güncel durum, fiyat, sınırlar,
alternatifler), doğrulanamayanı öyle yaz. `tur: tarz` ise `tarzlar/<kısa-ad>/STIL.md` (özellikler, araç zinciri, hazır prompt
şablonu, kaçınılacaklar) ve `ref/` (medyadan 2-4 kare) oluştur, notun Kaynaklar'ına `- Tarz klasörü: tarzlar/<kısa-ad>/` yaz.
`tur: repo | skill` ise repoyu `git clone --depth 1` ile `kurulum/<repo>/` altına indir (çalıştırma, global kurma),
`kurulum/_repo-rehberi.md` ya da `_skill-rehberi.md`'ye deneme komutlarını ekle, Kaynaklar'a `- Kurulum: kurulum/<repo>/` yaz.
En sonda `python araclar.py dizin` (DEFTER.md'yi yeniden üretir).

Bitince kullanıcıya: kaç not yazıldı, hangi projeye kaç fikir uyuyor, kaçırmaması gereken 1-2 fikir.
İşlenen kayıtların `medya/` klasöründeki kareler not yazıldıktan sonra da kalır (Fikirler penceresi gösterebilir).

## 3. Projeye gönderme

Claunchpad'deki Fikirler penceresi yapar: notu `<proje>\from bookmarked ideas\<başlık>.md` olarak kopyalar,
defterdeki notta `durum: gonderildi`, `hedef_proje: <proje>` yazar. Kullanıcı burada "şu fikri X projesine gönder"
derse aynısını yap. Durumlar: `yeni | gonderildi | yapildi | vazgecildi`.
