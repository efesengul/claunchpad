# python fikir-defteri\test_araclar.py  -> al/bilinen/bekleyen geçici bir klasörde, gerçek deftere dokunmadan
import json, tempfile
from pathlib import Path
import araclar as a
a.SINIR_GUN = 0  # tarih süzgeci ayrıca aşağıda

with tempfile.TemporaryDirectory() as t:
    t = Path(t); a.YENI, a.NOTLAR, a.ATLANAN = t / 'yeni', t / 'notlar', t / 'atlanan'; a.NOTLAR.mkdir()
    d1 = t / 'x.json'; d1.write_text(json.dumps([{'platform': 'x', 'id': '1'}, {'platform': 'instagram', 'id': 'Ab', 'text': 'çok\nsatırlı metin',
        'media': [{'type': 'video', 'url': 'u'}], 'links': ['l']}]), encoding='utf-8')
    assert a.al([str(d1)]) == 2 and not d1.exists()
    (a.NOTLAR / 'x-1.md').write_text('---\nbaslik: t\n---\n', encoding='utf-8')
    assert a.bekleyen() == ['instagram-Ab']
    d2 = t / 'y.json'; d2.write_text(json.dumps([{'platform': 'x', 'id': '1'}, {'platform': 'x', 'id': '2'}]), encoding='utf-8')
    assert a.al([str(d2)]) == 1, 'bilinen kayıt yeniden alınmamalı'
    assert a.bilinen() == ['instagram-Ab', 'x-1', 'x-2']
    assert list(a.ozet())[0] == 'instagram-Ab | @None | video | 1 link | çok satırlı metin'
    assert a.atla(['x-2', 'x-yok'], 'haber') == (1, ['x-yok']) and a.bekleyen() == ['instagram-Ab'], 'elenen bekleyende kalmamalı'
    assert not (a.ATLANAN / 'x-yok.txt').exists(), 'yanlış yazılmış kimlik işaretlenmemeli'
    d3 = t / 'z.json'; d3.write_text(json.dumps([{'platform': 'x', 'id': '2'}]), encoding='utf-8')
    a.YENI.joinpath('x-2.json').unlink()  # yeni/ temizlense de elenen geri gelmemeli
    assert a.al([str(d3)]) == 0
    assert a.indirilenler().name  # kayıt defterinden ya da varsayılan
    import threading, time
    a.MEDYA = t / 'medya'; sira = []
    def is_(n):
        with a.tek_sira():
            sira.append(('gir', n)); time.sleep(0.3); sira.append(('cik', n))
    ts = [threading.Thread(target=is_, args=(n,)) for n in (1, 2)]
    [x.start() for x in ts]; [x.join() for x in ts]
    assert [s[0] for s in sira] == ['gir', 'cik', 'gir', 'cik'], f'konuşma kilidi iç içe girdi: {sira}'
    # tarih süzgeci: X kimliğinden zaman çıkar; eski kayıt bekleyende görünmez ama silinmez
    assert abs(a.zaman('x-2128374663478734922') - 1796478000) < 86400 * 400
    a.YENI.joinpath('instagram-Eski.json').write_text(json.dumps({'platform': 'instagram', 'id': 'Eski', 'posted': 1}), encoding='utf-8')
    a.SINIR_GUN = 90
    assert 'instagram-Eski' not in a.bekleyen() and a.YENI.joinpath('instagram-Eski.json').exists()
    a.SINIR_GUN = 0
    assert 'instagram-Eski' in a.bekleyen()
    # dizin: konuya göre gruplar, tarz/kurulum linkleri, BOM'lu not da okunur
    a.KOK = t
    (a.NOTLAR / 'x-3.md').write_text('﻿---\nbaslik: Stil\nozet: Sade stil — dene\nkonu: tasarim\ntur: tarz\n---\n## Kaynaklar\n- Tarz klasörü: tarzlar/s/\n', encoding='utf-8')
    assert a.dizin() == 2
    d = (t / 'DEFTER.md').read_text(encoding='utf-8')
    assert d.index('## Tasarım') < d.index('[Stil](notlar/x-3.md) · Sade stil — dene · [tarz](tarzlar/s/)') < d.index('## Diğer') < d.index('[t](notlar/x-1.md)'), d
    # medya: konuşma/kare hatası raporu düşürmez, video da diskte kalmaz
    a.YENI.joinpath('x-4.json').write_text(json.dumps({'platform': 'x', 'id': '4', 'url': 'u', 'media': [{'type': 'video', 'url': 'u'}]}), encoding='utf-8')
    def sahte_video(url, klasor, n):
        v = klasor / f'video{n}.mp4'; v.write_bytes(b''); return v
    def bozuk(v):
        raise RuntimeError('model inmedi')
    def sahte_kare(v, klasor, n):
        (klasor / f'kare{n}_01.jpg').write_bytes(b''); return 5
    a.video_al, a.kareler, a.konusma = sahte_video, sahte_kare, bozuk
    import shutil
    gercek_which, shutil.which = shutil.which, lambda ad: ad  # testte ffmpeg kurulu sayılır
    r = a.medya('x-4')
    assert r['hatalar'] == ['video1: işlenemedi (RuntimeError: model inmedi)'], r
    assert (a.MEDYA / 'x-4' / 'rapor.json').exists() and not (a.MEDYA / 'x-4' / 'video1.mp4').exists()
    # medya: kare çıkmayan (bozuk) video "konuşma yok" diye geçmez, hata olarak bildirilir
    a.kareler, a.konusma = lambda *x: 0, lambda v: '(konuşma yok: videoda ses izi yok)'
    for p in (a.MEDYA / 'x-4').glob('kare*'):
        p.unlink()
    r = a.medya('x-4')
    assert r['hatalar'] == ['video1: kare çıkarılamadı (dosya bozuk olabilir)'] and r['konusma'] == [], r
    # medya: ffmpeg/ffprobe yoksa hangi aracın eksik olduğu söylenir, video hiç indirilmez
    shutil.which = lambda ad: None
    a.video_al = lambda *x: (_ for _ in ()).throw(AssertionError('indirmemeli'))
    r = a.medya('x-4')
    assert r['hatalar'] == ["video işlenemedi: ffmpeg, ffprobe bulunamadı (PATH'te yok; kurulum: winget install Gyan.FFmpeg)"], r
    # medya: indirme başarısızsa ve yt-dlp kurulu değilse mesaj bunu söyler
    import importlib.util
    shutil.which = lambda ad: ad
    gercek_bul, importlib.util.find_spec = importlib.util.find_spec, lambda ad: None
    a.video_al = lambda *x: None
    r = a.medya('x-4')
    assert r['hatalar'] == ['video1: indirilemedi (u); yt-dlp kurulu değil: python -m pip install yt-dlp'], r
    shutil.which, importlib.util.find_spec = gercek_which, gercek_bul
    # al: bozuk/yarım indirme dosyası sağlam dosyaları engellemez ve silinmez
    b1, b2 = t / 'bozuk.json', t / 'saglam.json'
    b1.write_text('[{"platform":', encoding='utf-8'); b2.write_text(json.dumps([{'platform': 'x', 'id': '9'}]), encoding='utf-8')
    bozuklar = []
    assert a.al([str(b1), str(b2)], bozuklar) == 1 and b1.exists() and not b2.exists()
    assert bozuklar == [str(b1)]
    # zamanı bilinmeyen Instagram kaydı süzgeçte sessizce kaybolmaz
    a.YENI.joinpath('instagram-Zamansiz.json').write_text(json.dumps({'platform': 'instagram', 'id': 'Zamansiz'}), encoding='utf-8')
    a.SINIR_GUN = 90
    assert 'instagram-Zamansiz' in a.bekleyen(), 'zamansız kayıt kayboldu'
    a.SINIR_GUN = 0
    # atla: notu yazılmış kayıt elenmez, geri bildirilir
    (a.NOTLAR / 'x-9.md').write_text('---\nbaslik: n\n---\n', encoding='utf-8')
    assert a.atla(['x-9'], 'haber') == (0, ['x-9']) and not (a.ATLANAN / 'x-9.txt').exists(), 'notlu kayıt elendi'
    # üst bilgi: ayraç yalnız tek başına satır; değer içindeki --- kesmez (BOM ve CRLF dahil)
    u = a.ust_bilgi('﻿---\r\nbaslik: a --- b\r\nozet: x\r\n---\r\ngövde\r\n---\r\n')
    assert {k: v.strip() for k, v in u.items()} == {'baslik': 'a --- b', 'ozet': 'x'}, 'ust bilgi kesildi'
    assert a.ust_bilgi('metin --- iki --- ayraç: yok') == {}, 'ust bilgisiz not'
print('ok')
