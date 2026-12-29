# Durum

- Son güncelleme: 2026-12-29
- Sürüm: v0.6.0 (geliştirme).
- Güncel çalışma: yeni kural ve belge düzeni birleştirme isteği olarak hazırlandı. Birleştirme ve CI durumu için `git log` ile GitHub Actions esas alınır.

## Son yapılan

- `v0.6.0`: Kısa çekirdek, beş kısa rehber, iş başına tek dosya ve `kontrol.py` kuruluma katıldı. Eski rehberler, aşama şablonları, `sablon-kontrol.ps1` ve `arsivle.ps1` paketten çıktı. Ne neyin yerini aldı ve hangi koruma düştü: `SURUM_NOTLARI.md`.
- `guncelle.ps1`, v0.6.0 öncesi kurulumda hiçbir dosyaya dokunmadan durur; iki kural takımı aynı projede yan yana kalmaz.
- `kontrol.py`, ilk kurulumda kendi içindeki arama desenlerini bulgu saymıyor. Betik değiştirilirse değişikliğin tamamı `kontrol ayarı` bulgusu olarak görünür.

## Doğrulama

- `tests/kur-smoke.ps1` (Windows PowerShell 5.1, CI): kurulum, güncelleme, eski düzen (gerçek v0.5.0 paketi) ve kurulan kontrol betiği senaryoları.
- `tests/test_kontrol.py`, `tests/test_paket.py` (Linux ve Windows, CI): kontrol betiği, ilk gün akışı, boyut bütçesi.
- `tests/bilinen-hashler.ps1` (CI): eski ortak kural hash listesi ana dalda yayımlanmış metinlerle aynı. Birleşmemiş dalın ara metni listeye yazılmaz.

## Açık kalan / sınırlar

- Kurulu v0.5.0 projelerini yeni düzene taşıyan adım yok (`old-layout-migration`). Kararlaştırılan zaman: açık aşama kapanınca.
- `sablon-kontrol.ps1` ile gelen belge denetimleri (kırık bağlantı, karar numarası, BOM, inceleme kaydı) yeni düzende makineyle yapılmıyor.
- Kısaltmanın ajan davranışına etkisi ölçülmedi (`agent-session-validation`). Kaçışlar `docs/OLAY_DEFTERI.md` dosyasında toplanır.

## Sonraki devam noktası

Geçiş adımı: `guncelle.ps1` eski düzendeki projede özel kuralları ve kararları koruyarak yeni düzene geçirir, eski rehberleri arşive alır. Kullanıcı başlatır.
