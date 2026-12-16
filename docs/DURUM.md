# Durum

- Son güncelleme: 2026-12-16 16:21 +03:00
- Sürüm: v0.4.2 (geliştirme).
- Güncel çalışma: `v0.4.2` statüko yanlılığına karşı çift yönlü sınama ve karar gerekçesi kuralları (`genel/KURALLAR.md`, `sablon/docs/kurallar/PLANLAMA.md`) eklendi; doğrulama tamamlandı, kullanıcı commit/push onayı bekleniyor.

## Son yapılan

- `v0.4.2`: `genel/KURALLAR.md` §5'e "eski karar/kod/yol haritası böyle" ifadesinin tek başına gerekçe olmadığı ve yeni kanıt ya da düşük değiştirme maliyeti eski varsayımı zayıflattığında değiştirme seçeneğinin de adilce sunulması kuralı eklendi (`6.750 karakter / 7.274 bayt`). `sablon/docs/kurallar/PLANLAMA.md` içinde araştırma değerlendirmesi ve aşama planlaması çift yönlü sınamaya çevrildi; statüko yanlılığı ve döngüsel gerekçe yasağı ile "onaysız değiştirme yasağı değişiklik önermeyi engellemez" kuralı eklendi. `surum.json` (`0.4.2` + önceki ortak kısım LF hash'i `87a38217...`) ve `README.md` güncellendi.
- `v0.4.1` (`5a6e7f2`–`cd0f7e1`): `sablon/docs/kurallar/INCELEME.md` dar istem, bağımsızlık ve tekrar inceleme kuralları ile `MODEL_SECIMI.md` 16 Aralık canlı pano ve Deep Research satırı güncellemeleri tamamlandı.

## Doğrulama

- `tests/kur-smoke.ps1` (Windows PowerShell 5.1): 36 geçti, 0 kaldı, 2 atlandı (`7a` junction erişim engellendi, `8` ACL yazmayı engellemedi — yerel sandbox kısıtı).
- `tests/bilinen-hashler.ps1` (Windows PowerShell 5.1): geçti (`EKSİK=0`, `FAZLA=0`; geçmiş ortak kısım=18).

## Açık kalan / sınırlar

- `agent-session-validation`: yeni kuralların gerçek çok-oturumlu ajan akışında token, süre ve doğruluk ölçümü ayrı sonraki fazda yapılacak.

## Sonraki devam noktası

`v0.4.2` commit ve push onayı bekleniyor; onay sonrası kurulu projeler `guncelle.ps1` kuru çalıştırmasıyla `v0.4.2`'ye yükseltilebilir.
