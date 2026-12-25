"""Fikir defteri yardımcıları. Claude CLAUDE.md'deki akışta çağırır.

  python araclar.py bilinen            -> işlenmiş/bekleyen tüm kimlikler (JSON dizi; toplama betiğine verilir)
  python araclar.py al [dosya.json..]  -> tarayıcıdan inen toplama dosyalarını (varsayılan: İndirilenler) yeni/ altına böler, bilinenleri atlar, dosyayı siler
  python araclar.py bekleyen           -> notu yazılmamış, elenmemiş, son 90 günün kayıtları (FIKIR_GUN=0: hepsi)
  python araclar.py ozet               -> bekleyenlerin tek satırlık özeti (eleme için)
  python araclar.py atla "<sebep>" <kimlik>..  -> fikir olmayan kayıtları atlanan/ altına işaretler (bir daha gelmez)
  python araclar.py medya <kimlik>     -> medya/<kimlik>/: fotoğraflar, videodan kareler, konuşma metni, açılmış linkler
  python araclar.py dizin              -> DEFTER.md: notlar konuya göre, tarz ve kurulum klasörlerinin linkleri
"""
import contextlib, json, os, shutil, subprocess, sys, time, urllib.request
from pathlib import Path

os.environ.setdefault('HF_HUB_DISABLE_SYMLINKS_WARNING', '1')  # Windows'ta her çalıştırmada uyarı basmasın
KOK = Path(__file__).resolve().parent
YENI, NOTLAR, MEDYA, ATLANAN = KOK / 'yeni', KOK / 'notlar', KOK / 'medya', KOK / 'atlanan'
UA = {'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131 Safari/537.36'}


def yaz(yol, metin):  # önce geçici dosyaya, sonra yerine: yarıda kesilirse eski dosya bozulmaz, yarım JSON kalmaz
    yol = Path(yol); gecici = yol.with_name(yol.name + '.tmp')
    gecici.write_text(metin, encoding='utf-8'); os.replace(gecici, yol)


def kimlik(k):  # x-123 / instagram-ABC
    return f"{k['platform']}-{k['id']}"


def bilinen():
    return sorted({p.stem for d in (YENI, NOTLAR, ATLANAN) if d.exists() for p in d.iterdir() if p.suffix in ('.json', '.md', '.txt')})


def islendi(k_id):  # notu yazıldı ya da fikir değil diye elendi
    return (NOTLAR / f'{k_id}.md').exists() or (ATLANAN / f'{k_id}.txt').exists()


def ozet():  # eleme için bekleyenlerin tek satırlık listesi
    for k_id in bekleyen():
        try:
            k = json.loads((YENI / f'{k_id}.json').read_text(encoding='utf-8'))
        except ValueError:  # bozuk kayıt bütün listeyi düşürmesin
            yield f'{k_id} | BOZUK KAYIT (JSON okunamadı)'; continue
        tur = ','.join(sorted({m['type'] for m in k.get('media', [])})) or '-'
        yield f"{k_id} | @{k.get('author')} | {tur} | {len(k.get('links', []))} link | {' '.join(k.get('text', '').split())[:160]}"


def atla(kimlikler, sebep):
    """Yalnızca yeni/ altındaki kimlikler elenir: yanlış yazılan kimlik işaretlenmez, geri bildirilir (asıl kayıt bekleyende kalır)."""
    ATLANAN.mkdir(exist_ok=True)
    tamam = [k for k in kimlikler if (YENI / f'{k}.json').exists()]
    for k_id in tamam:
        yaz(ATLANAN / f'{k_id}.txt', sebep + '\n')
    return len(tamam), [k for k in kimlikler if k not in tamam]


def al(dosyalar):
    YENI.mkdir(exist_ok=True)
    var, yeni = set(bilinen()), 0
    for f in dosyalar:
        for k in json.loads(Path(f).read_text(encoding='utf-8-sig')):
            if kimlik(k) in var:
                continue
            yaz(YENI / f'{kimlik(k)}.json', json.dumps(k, ensure_ascii=False, indent=1))
            var.add(kimlik(k)); yeni += 1
        os.remove(f)  # tarayıcının indirdiği geçici toplama dosyası; içeriği artık yeni/ altında
    return yeni


def indirilenler():  # kullanıcı İndirilenler'i başka sürücüye/OneDrive'a taşımış olabilir
    try:
        import winreg
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r'Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders') as k:
            return Path(os.path.expandvars(winreg.QueryValueEx(k, '{374DE290-123F-4565-9164-39C4925E467B}')[0]))
    except OSError:
        return Path.home() / 'Downloads'


# Yalnızca son SINIR_GUN günün gönderileri işlenir (FIKIR_GUN=0: hepsi). Eskiler yeni/ altında kalır, silinmez.
SINIR_GUN = int(os.environ.get('FIKIR_GUN', 90))


def zaman(k_id):  # gönderi zamanı (unix sn): X kimliğinin içinde, Instagram'da kayıtta
    platform, _, no = k_id.partition('-')
    try:
        if platform == 'x':
            return ((int(no) >> 22) + 1288834974657) / 1000  # X snowflake kimliği
        return json.loads((YENI / f'{k_id}.json').read_text(encoding='utf-8')).get('posted') or 0
    except ValueError:  # bozuk kayıt: 0 sayılır (eski), ozet bozuk diye gösterir
        return 0


def bekleyen():
    if not YENI.exists():
        return []
    sinir = time.time() - SINIR_GUN * 86400 if SINIR_GUN else 0
    return [p.stem for p in sorted(YENI.glob('*.json')) if not islendi(p.stem) and zaman(p.stem) >= sinir]


def indir(url, hedef):
    if not url.startswith(('http://', 'https://')):  # urlopen file:// da açar; toplanan veriden yerel dosya okunmasın
        raise ValueError(f'http dışı adres: {url[:40]}')
    gecici = Path(str(hedef) + '.part')  # yarım dosya hedefte kalırsa yt-dlp onu "zaten inmiş" sanıp bozuk videoyu kullanır
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r, open(gecici, 'wb') as f:
            shutil.copyfileobj(r, f)
        os.replace(gecici, hedef)
    except BaseException:
        gecici.unlink(missing_ok=True)
        raise


def ac(url):  # t.co gibi kısaltmaları gerçek adrese çevirir (Smaug'dan)
    try:
        if not url.startswith(('http://', 'https://')):
            return url
        with urllib.request.urlopen(urllib.request.Request(url, headers=UA, method='HEAD'), timeout=15) as r:
            return r.url
    except Exception:
        return url


def video_al(url, klasor, n):
    """Doğrudan mp4 ise indir; değilse yt-dlp, o da olmazsa Chrome çerezleriyle yt-dlp."""
    for eski in klasor.glob(f'video{n}.*'):  # önceki yarım kalan çalıştırmadan bozuk dosya "zaten inmiş" sayılmasın
        eski.unlink(missing_ok=True)
    if '.mp4' in url.split('?')[0]:
        hedef = klasor / f'video{n}.mp4'
        try:
            indir(url, hedef); return hedef
        except Exception:
            pass
    for ek in ([], ['--cookies-from-browser', 'chrome']):
        subprocess.run([sys.executable, '-m', 'yt_dlp', '-q', '--no-warnings', '--no-playlist', '-f', 'best[height<=720]/best',
                        '-o', str(klasor / f'video{n}.%(ext)s'), *ek, url], capture_output=True, timeout=900)
        bulunan = [p for p in klasor.glob(f'video{n}.*') if p.suffix != '.part']
        if bulunan:
            return bulunan[0]
    return None


def sure(v):
    try:
        r = subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', str(v)], capture_output=True, text=True, timeout=60)
        return float(r.stdout.strip())
    except (ValueError, OSError, subprocess.TimeoutExpired):  # ffprobe yok/takıldı/çıktı sayı değil
        return 0.0


def kareler(v, klasor, n):
    d = sure(v); adet = int(min(8, max(2, d // 5))) if d else 4
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(v), '-vf', f'fps={adet / d if d else 0.5},scale=640:-2',
                    '-frames:v', str(adet), str(klasor / f'kare{n}_%02d.jpg')], capture_output=True, timeout=300)
    return d


@contextlib.contextmanager
def tek_sira():
    """Paralel alt ajanlar aynı anda konuşma modeli yüklemesin (her biri ~1 GB bellek); sırayla girerler.
    Kilit işletim sisteminde: süreç ölürse kendiliğinden kalkar."""
    import msvcrt
    MEDYA.mkdir(exist_ok=True)
    with open(MEDYA / '.konusma.kilit', 'a+b') as f:
        while True:
            try:
                f.seek(0); msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1); break
            except OSError:
                time.sleep(2)
        try:
            yield
        finally:
            f.seek(0); msvcrt.locking(f.fileno(), msvcrt.LK_UNLCK, 1)


_model = None
def konusma(v):
    global _model
    from faster_whisper import WhisperModel  # yalnızca video varsa yüklensin (ilk çalıştırmada model iner, ~500 MB)
    import numpy as np
    # ses ffmpeg ile çözülür: faster-whisper'ın kendi çözücüsü (PyAV) kurulu sürümle uyumsuz (metadata_errors TypeError)
    ses = subprocess.run(['ffmpeg', '-v', 'error', '-i', str(v), '-vn', '-ac', '1', '-ar', '16000', '-f', 'f32le', '-'], capture_output=True, timeout=1800).stdout
    if len(ses) < 16000 * 4:  # 1 saniyeden kısa ya da ses izi yok
        return '(konuşma yok: videoda ses izi yok)'
    _model = _model or WhisperModel('small', device='cpu', compute_type='int8', cpu_threads=os.cpu_count() or 4)
    # beam_size=1: 11 dk'lık konuşmada ~2 kat hızlı; fikri anlamak için kelime kelime doğruluk gerekmiyor
    parcalar, bilgi = _model.transcribe(np.frombuffer(ses, np.float32), vad_filter=True, beam_size=1)
    metin = ' '.join(p.text.strip() for p in parcalar).strip()
    if len(metin.split()) < 4:  # Whisper müzikte "You", "Thank you." gibi şeyler uydurur
        return f'(konuşma yok, muhtemelen müzik; model şunu duydu: "{metin}")'
    return f'[{bilgi.language}] {metin}'


def medya(k_id):
    k = json.loads((YENI / f'{k_id}.json').read_text(encoding='utf-8'))
    klasor = MEDYA / k_id; klasor.mkdir(parents=True, exist_ok=True)
    rapor = {'fotograflar': [], 'kareler': [], 'konusma': [], 'linkler': [], 'hatalar': []}
    foto = [m for m in k.get('media', []) if m['type'] == 'photo'][:6]
    for i, m in enumerate(foto, 1):
        try:
            indir(m['url'], klasor / f'foto{i}.jpg'); rapor['fotograflar'].append(str(klasor / f'foto{i}.jpg'))
        except Exception as e:
            rapor['hatalar'].append(f'foto{i}: {e}')
    for i, m in enumerate([m for m in k.get('media', []) if m['type'] == 'video'][:3], 1):
        try:
            v = video_al(m['url'], klasor, i) or (video_al(k['url'], klasor, i) if k.get('url') and m['url'] != k['url'] else None)
        except subprocess.TimeoutExpired:
            v = None
        if not v:
            rapor['hatalar'].append(f'video{i}: indirilemedi ({m["url"][:80]})'); continue
        try:
            saniye = kareler(v, klasor, i)
            with tek_sira():
                rapor['konusma'].append({'video': i, 'saniye': round(saniye), 'metin': konusma(v)})
        except (OSError, subprocess.TimeoutExpired, ImportError) as e:  # ffmpeg/faster-whisper yok ya da takıldı: rapor yine yazılsın
            rapor['hatalar'].append(f'video{i}: işlenemedi ({type(e).__name__}: {e})')
        finally:
            v.unlink(missing_ok=True)  # kareler ve metin yeter; yarıda kesilse de videolar birikmesin
    rapor['kareler'] = [str(p) for p in sorted(klasor.glob('kare*.jpg'))]
    rapor['linkler'] = [ac(u) for u in k.get('links', [])]
    yaz(klasor / 'rapor.json', json.dumps(rapor, ensure_ascii=False, indent=1))
    return rapor


KONULAR = {'ai-video': 'Yapay zekâ ile video ve görsel üretimi', 'kodla-video': 'Claude ile kodla animasyon ve hareketli grafik',
           'icerik': 'İçerik formatları, kanal fikirleri, algoritma', 'cekim': 'Çekim, ışık, kurgu', 'uygulama': 'Mobil uygulama: App Store, paywall, pazarlama',
           'tasarim': 'Tasarım: web, UI, marka, tipografi', 'claude': 'Claude kurulumu, eklentiler, öğrenme', 'diger': 'Diğer'}


def ust_bilgi(metin):  # notun --- arasındaki alanları
    parca = metin.lstrip('﻿').split('---', 2)
    return dict(s.split(':', 1) for s in parca[1].strip().splitlines() if ':' in s) if len(parca) == 3 else {}


def dizin():  # notları konuya göre gruplayan DEFTER.md (elle düzenlenmez, yeniden üretilir)
    gruplar = {}
    for p in sorted(NOTLAR.glob('*.md')):
        t = p.read_text(encoding='utf-8', errors='replace')  # cp1254 kaydedilmiş bir not bütün dizini düşürmesin
        u = {k.strip(): v.strip() for k, v in ust_bilgi(t).items()}
        ekler = [f'[{a}]({y.strip()})' for a, y in [('tarz', s.split(':', 1)[1]) for s in t.splitlines() if s.startswith('- Tarz klasörü:')]
                 + [('kurulum', s.split(':', 1)[1]) for s in t.splitlines() if s.startswith('- Kurulum:')]]
        bilgi = ' · '.join(x for x in [u.get('ozet', u.get('tur', '')), u.get('uygun_projeler', '').strip('[]'), u.get('durum', '') if u.get('durum') != 'yeni' else '', ' '.join(ekler)] if x)
        gruplar.setdefault(u.get('konu') or 'diger', []).append(f"- [{u.get('baslik', p.stem)}](notlar/{p.name}) · {bilgi}")
    out = [f'# Fikir Defteri\n\n{sum(map(len, gruplar.values()))} not. `python araclar.py dizin` ile yeniden üretilir; elle düzenleme.\n']
    out += [f'- [{KONULAR.get(k, k)}](#{k}) ({len(gruplar[k])})' for k in KONULAR if k in gruplar]
    for k in [*KONULAR, *sorted(set(gruplar) - set(KONULAR))]:
        if k in gruplar:
            out += [f'\n<a id="{k}"></a>\n## {KONULAR.get(k, k)}\n', *gruplar[k]]
    tarzlar = sorted(d for d in (KOK / 'tarzlar').glob('*/') if (d / 'STIL.md').exists())
    if tarzlar:
        out += ['\n## Tarz klasörleri\n', *[f'- [{d.name}](tarzlar/{d.name}/STIL.md)' for d in tarzlar]]
    rehber = sorted((KOK / 'kurulum').glob('_*.md'))
    if rehber:
        out += ['\n## Kurulum (indirilen repolar)\n', *[f'- [{r.stem.strip("_")}](kurulum/{r.name})' for r in rehber]]
    yaz(KOK / 'DEFTER.md', '\n'.join(out) + '\n')
    return sum(map(len, gruplar.values()))


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    komut, *arg = sys.argv[1:] or ['yardim']
    if komut == 'bilinen':
        print(json.dumps(bilinen()))
    elif komut == 'al':  # dosya verilmezse İndirilenler'deki toplama dosyaları
        arg = arg or [str(p) for d in ['x-yerimleri-*.json', 'ig-kaydedilenler-*.json'] for p in indirilenler().glob(d)]
        print(f'{len(arg)} dosya, {al(arg)} yeni kayıt; bekleyen toplam {len(bekleyen())}')
    elif komut == 'bekleyen':
        print('\n'.join(bekleyen()))
    elif komut == 'ozet':
        print('\n'.join(ozet()))
    elif komut == 'atla':  # atla "<sebep>" <kimlik>..
        n, yok = atla(arg[1:], arg[0])
        print(f'{n} kayıt atlandı; bekleyen {len(bekleyen())}')
        if yok:
            print('BULUNAMADI, atlanmadı (yanlış yazılmış olabilir):', ' '.join(yok))
    elif komut == 'medya':
        print(json.dumps(medya(arg[0]), ensure_ascii=False, indent=1))
    elif komut == 'dizin':
        print(f'DEFTER.md: {dizin()} not')
    else:
        print(__doc__)
