# Durum

- Son güncelleme: 2026-12-29
- Sürüm: v0.7.0 (geliştirme).
- Güncel çalışma: eski düzendeki projeleri yeni düzene geçiren adım birleştirme isteği olarak hazırlandı. Birleştirme ve CI durumu için `git log` ile GitHub Actions esas alınır.

## Son yapılan

- `v0.7.0`: `guncelle.ps1`, v0.2.0 ile v0.5.0 arası projeyi aşama kapalıyken yeni düzene geçirir (`gecis.ps1`). Engel varsa hiçbir şey yazmaz, yarıda kalırsa geri alır, `-GeriAl` ile geri alınır. Anlam isteyen iş projede `docs/isler/0-yeni-duzene-gecis.md` olarak kalır.
- `v0.6.0`: Kısa çekirdek, beş kısa rehber, iş başına tek dosya ve `kontrol.py` kuruluma katıldı. Eski rehberler, aşama şablonları, `sablon-kontrol.ps1` ve `arsivle.ps1` paketten çıktı. Ne neyin yerini aldı ve hangi koruma düştü: `SURUM_NOTLARI.md`.
- `kontrol.py`, ilk kurulumda kendi içindeki arama desenlerini bulgu saymıyor. Betik değiştirilirse değişikliğin tamamı `kontrol ayarı` bulgusu olarak görünür.

## Doğrulama

- `tests/kur-smoke.ps1` (Windows PowerShell 5.1, CI): kurulum, güncelleme, eski düzenden geçiş (Git geçmişindeki gerçek v0.2.1, v0.3.2, v0.3.8, v0.4.3 ve v0.5.0 paketleriyle) ve kurulan kontrol betiği senaryoları.
- `tests/test_kontrol.py`, `tests/test_paket.py` (Linux ve Windows, CI): kontrol betiği, ilk gün akışı, boyut bütçesi.
- `tests/bilinen-hashler.ps1` (CI): eski ortak kural hash listesi ana dalda yayımlanmış metinlerle aynı. Birleşmemiş dalın ara metni listeye yazılmaz.

## Açık kalan / sınırlar

- Geçiş gerçek bir projede henüz çalıştırılmadı; örnekler gerçek eski paketlerden kurulan deneme projeleridir. İlk gerçek geçişte raporu gözden geçir.
- Geçişten sonraki ajan işi (`0-yeni-duzene-gecis.md`) bir ajana yaptırılıp denenmedi.
- `sablon-kontrol.ps1` ile gelen belge denetimleri (kırık bağlantı, karar numarası, BOM, inceleme kaydı) yeni düzende makineyle yapılmıyor.
- Kısaltmanın ajan davranışına etkisi ölçülmedi (`agent-session-validation`). Kaçışlar `docs/OLAY_DEFTERI.md` dosyasında toplanır.

## Sonraki devam noktası

İsteğe bağlı kanca katmanı (oturum başında durum notu, bitişte `--taze-mi`), sonra olay defterine göre kural ayıklama. Kullanıcı başlatır.
