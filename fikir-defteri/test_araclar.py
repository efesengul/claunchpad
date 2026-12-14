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
print('ok')
