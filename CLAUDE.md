# Claunchpad (Claude Kısayol Paneli)

- Tek dosya: `panel.ps1` (WinForms, Windows PowerShell 5.1). Ek bağımlılık ekleme.
- Düzenledikten sonra dosyayı **UTF-8 BOM'lu** kaydet; PS 5.1 BOM'suz dosyada Türkçe karakterleri bozar:
  `$t=[IO.File]::ReadAllText($p,[Text.Encoding]::UTF8); [IO.File]::WriteAllText($p,$t,(New-Object Text.UTF8Encoding $true))`
- Ayar dosyası yok (ayarlar `Get-Pref`/`Set-Pref` ile `HKCU:\Software\Claunchpad` altında): masaüstündeki (ya da bir alt klasöründeki) `Claude - <ad>.lnk` kısayolları tek kaynak.
- Fonksiyonları denemek için: `. .\panel.ps1 -NoUI`. Arayüzü test ederken kullanıcının ekranından görüntü alma; `$f.DrawToBitmap` ile pencereyi görüntüye çevir.
- Kişiye özel yol/isim koyma; paylaşılabilir kalmalı (`$HOME`, `[Environment]::GetFolderPath('Desktop')`).
- Arayüz metinleri `$L` tablosunda (tr/en); yeni metin eklerken ikisine de ekle.
- README ekran görüntüleri `docs/` altında; gerçek proje adları görünmesin, demo masaüstü/projelerle üret.
