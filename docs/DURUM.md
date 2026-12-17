# Durum

- Son güncelleme: 2026-12-17 15:18 +03:00
- Sürüm: v0.4.3 (geliştirme).
- Güncel çalışma: `v0.4.3` kaçış kapısı korumaları (kapsam = sonuç, planlama bulgu sınıflaması ve sabit özet alanları, mekanik izler) uygulandı; doğrulama tamamlandı, kullanıcı commit/push onayı bekleniyor.

## Son yapılan

- `v0.4.3`: `genel/KURALLAR.md` §1'e "Kapsam = sonuç, dosya listesi değil" kuralı ve Seviye 1'de gerekli testin sayılması, §5'e test beklentisinin uygulamanın kopyasından değil belirtilen davranıştan türetilmesi ile test/kontrol kapatma ve yer tutucu yasağı eklendi (`7.580 karakter / 8.176 bayt`). `PLANLAMA.md` taslak sınaması, emsal taraması, *Kapsamda/Kapsam dışı/Karar gerekli* sınıflaması, sabit planlama özeti, v0.4.0'da düşen tamlık çıtası ve adım sonunda `PROJE.md` güncellemesi; `INCELEME.md`, `ARSIVLEME.md`, `ACIK_KONULAR.md` ve `PLAN`/`TASARIM`/`GUNLUK` şablonları hizalandı. `sablon-kontrol.ps1` TASARIM bölümü, "Kapsam taraması", `GUNLUK` kanıtı ve `Zorunlu` inceleme izini; `arsivle.ps1` bozuk/boş tabloyu, "Aşama N kapanış kontrolü" kaydını ve taşıma öncesi `sablon-kontrol` HATA=0'ı denetler. `surum.json` (`0.4.3` + önceki ortak kısım LF hash'i `c9b651fa...`), `README.md` ve kök `AGENTS.md` (R4 çapa notu) güncellendi.
- `v0.4.2` (`84e5212`): statüko yanlılığına karşı çift yönlü sınama ve karar gerekçesi kuralları.

## Doğrulama

- `tests/kur-smoke.ps1` (Windows PowerShell 5.1): 40 geçti, 0 kaldı, 0 atlandı (yeni `R4` koruma çapaları ve `B5` iz denetimi dahil; `B3` kapanış kaydı ve taşıma öncesi tarama adımlarıyla genişletildi).
- `tests/bilinen-hashler.ps1` (Windows PowerShell 5.1): geçti (`EKSİK=0`, `FAZLA=0`; geçmiş ortak kısım=19).

## Açık kalan / sınırlar

- Mekanik denetim beyanın doğruluğunu değil varlığını zorlar; yanlış beyan inceleme ve sabit alanlı özette görünür olur.
- `agent-session-validation`: yeni kuralların gerçek çok-oturumlu ajan akışında token, süre ve doğruluk ölçümü ayrı sonraki fazda yapılacak.

## Sonraki devam noktası

`v0.4.3` commit ve push onayı bekleniyor; onay sonrası kurulu projeler `guncelle.ps1` kuru çalıştırmasıyla `v0.4.3`'e yükseltilebilir.
