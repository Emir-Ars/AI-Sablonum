# Durum

- Son güncelleme: 2026-12-01 14:55 +03:00
- Sürüm: v0.4.0 (geliştirme).
- Güncel çalışma: v0.4.0 mimari sadeleştirme ve deterministik betikler (`sablon-kontrol.ps1`, `arsivle.ps1`) uygulandı; doğrulama ve kullanıcı commit/push onayı bekleniyor.

## Son yapılan

- Aşama 1 (`sablon/docs/kurallar/betikler/`): Proje-içi sıfır bağımlılıklı PowerShell 5.1 `sablon-kontrol.ps1` (boyut/satır, kırık bağlantı, karar dizini, `PLAN`–`TASARIM` tutarlılığı, BOM ve Git hijyeni) ve `arsivle.ps1` (kuru çalıştırma + `git mv`, boş şablon kopyalama, `../` bağlantı onarımı) eklendi.
- Aşama 2 (`sablon/docs/`): Elle geçici kod bozma+hash, ~300 karakter kısaltma, manuel `plan: K-xxx` ve sabit 3 günlük kaydı kotası kaldırıldı; 3 kademeli iş seçici (Triage), EARS hata/sınır ölçütü, dokunulmayacak değişmezler, elenen yaklaşımlar tablosu, `PROJE.md` commit damgası + alan değişmezleri ve brownfield haritalama eklendi.
- Aşama 3 (`genel/KURALLAR.md` + `surum.json`): Ortak kurallar `14.784 karakter / 16.044 bayt` → `6.506 karakter / 7.004 bayt` (`%56,3` küçülme, 73 satır) düzeyine indirildi; `v0.3.8` ortak metin LF hash'i (`0fbf67ae...`) ve yeni betikler `surum.json` (`0.4.0`) içine eklendi.
- Aşama 4 (`tests/`, `README.md`, `gorseller/akis.svg`): `tests/kur-smoke.ps1` içine `B1`–`B4` betik/yükseltme senaryoları ve kurulu `.ps1` BOM/referans denetimleri eklendi; `README.md` ve `gorseller/akis.svg` güncellendi.

## Doğrulama

- `tests/kur-smoke.ps1` (Windows PowerShell 5.1): 36 geçti, 0 kaldı, 2 atlandı (`7a` junction erişim engellendi, `8` ACL yazmayı engellemedi — yerel sandbox kısıtı); `B1`–`B4` betik ve yükseltme senaryoları geçti.
- `tests/bilinen-hashler.ps1` (Windows PowerShell 5.1): geçti (`EKSİK=0`, `FAZLA=0`, 16 geçmiş ortak kısım).

## Açık kalan / sınırlar

- `agent-session-validation`: `v0.4.0` sadeleştirmesinin gerçek çok-oturumlu ajan akışında (`Şablonsuz` vs `v0.3.8` vs `v0.4.0`) token, süre ve doğruluk ölçümü ayrı sonraki fazda yapılacak.

## Sonraki devam noktası

Tüm doğrulamalar geçtikten sonra `v0.4.0` kullanıcı onayıyla commit edilip push edilebilir; ardından kurulu projeler (`Darphane`, `TiktokGame` vb.) kuru çalıştırmayla `v0.4.0`'a yükseltilebilir.
