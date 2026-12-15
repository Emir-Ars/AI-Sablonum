# Durum

- Son güncelleme: 2026-12-15 15:46 +03:00
- Sürüm: v0.4.1 (geliştirme).
- Güncel çalışma: `v0.4.1` bağımsız inceleme (`sablon/docs/kurallar/INCELEME.md`) ve `MODEL_SECIMI.md` ikinci göz istemi güncellendi; doğrulama tamamlandı, kullanıcı commit/push onayı bekleniyor.

## Son yapılan

- `v0.4.1`: `sablon/docs/kurallar/INCELEME.md` içine dar istem (arayüz/çağıran satır aralığı, değişmemiş dosyayı baştan sona okumama, bağımsız okumaları aynı adımda toplama, şartnameyi tek kez verme), bağımsızlık sınırı (`GUNLUK.md`/`DURUM.md`/yazar notları yasağı), tekrar inceleme kuralları (yapıştırılmış fark parçası, yeni kapsamı ayırma, yaklaşık 15 araç çağrısı sınırı) ve başka araç/ajanla yazılacak kodda devir öncesi `Zorunlu` tasarım incelemesi eklendi; `surum.json` (`0.4.1`), `README.md` ve `MODEL_SECIMI.md` ikinci göz istemi güncellendi.
- `v0.4.0` ve sonrası (`9d2bfdb`–`86770f6`): `AGENTS.md` sadeleştirmesi (`6.506` karakter), yerel deterministik betikler (`sablon-kontrol.ps1`, `arsivle.ps1`), mimari sınır/yapısal hijyen kontrolleri, `PLAN.md` `Taslak`/`Planlandı` ayrımı ve `MODEL_SECIMI.md` ikinci göz istemi tamamlandı.

## Doğrulama

- `tests/kur-smoke.ps1` (Windows PowerShell 5.1): 36 geçti, 0 kaldı, 2 atlandı (`7a` junction erişim engellendi, `8` ACL yazmayı engellemedi — yerel sandbox kısıtı).
- `tests/bilinen-hashler.ps1` (Windows PowerShell 5.1): geçti (`EKSİK=0`, `FAZLA=0`; geçmiş ortak kısım=17).

## Açık kalan / sınırlar

- `agent-session-validation`: yeni kuralların gerçek çok-oturumlu ajan akışında token, süre ve doğruluk ölçümü ayrı sonraki fazda yapılacak.

## Sonraki devam noktası

`v0.4.1` commit ve push onayı bekleniyor; onay sonrası kurulu projeler `guncelle.ps1` kuru çalıştırmasıyla `v0.4.1`'e yükseltilebilir.
