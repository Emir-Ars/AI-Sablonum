# Durum

- Son güncelleme: 2026-12-25 23:18 +03:00
- Sürüm: v0.5.0 (geliştirme).
- Güncel çalışma: `v0.5.0` sonrası tablo okuma düzeltmesi yerelde doğrulandı; kullanıcı commit ve push'u onayladı. Commit ve CI durumu için `git log` ile GitHub Actions esas alınır.

## Son yapılan

- `v0.5.0` sonrası düzeltme (sürüm numarası aynı): `arsivle.ps1` karar dizininde biçimli yazılmış kapsamı (`Aşama **1**`) tanır, bağlantı adresindeki aşama adına aldanmaz ve kod bloğundaki örnek satırı değiştirmez. İki betik de çift ters tırnaklı kodu ve `\` ile kaçırılmış ters tırnağı doğru böler. Hataları Gemini 4 Neon'a yaptırılan inceleme buldu; yöntemi `MODEL_SECIMI.md` "Claude, Gemini'ye Nasıl İncelettirir?" bölümündedir.
- `v0.5.0`: Başlatılan iş test, inceleme, kayıt, çalışma dalına commit ve push dahil bitirilir; ana dala ekleme, birleştirme, dal silme ve yıkıcı komut sorulur (`KURALLAR.md` §1, `GIT.md` "Ne zaman sorulur"). v0.4.0'da düşen yedi koruma geri geldi. Plan özetine "Sınanan eski karar ve kod" ile "Varsayımlar", aşama planına "Nitelikler" ve birikmiş yan bulguların sunulması eklendi. Karar dizini `Konu` sütunu aldı. `sablon-kontrol.ps1` boş veya yapılmamış kaydı ve başarısız son test sonucunu yakalar, farklı biçimli dürüst kaydı kabul eder, haritaya dokunulmadan değişen dosyaları `BİLGİ [HARITA]` ile listeler; `arsivle.ps1` tabloyu aynı biçimde okur. README izin örneği PowerShell aracını da kapsar.
- `v0.4.3` (`c2590ec`): kapsam = sonuç, planlama bulgu sınıflaması ve mekanik izler.

## Doğrulama

- `tests/kur-smoke.ps1` (Windows PowerShell 5.1): 43 geçti, 0 kaldı, 0 atlandı. `B3`, `B6`, `B7`, `B8` eski betiklerle, `R4` eski kurallarla kırmızı.
- `tests/bilinen-hashler.ps1`: `EKSİK=0`, `FAZLA=0`; geçmiş ortak kısım=20.
- Eski ve yeni tablo bölme bu depodaki 1507 Markdown tablo satırında aynı sonucu verdi.
- Eski ve yeni kontrol betiği iki gerçek projenin dokuz belge takımının kopyasında karşılaştırıldı: yeni `HATA` yok, haksız `HATA` azaldı, bir yeni `UYARI` (dağınık yazılmış inceleme kaydı). `guncelle.ps1 -Uygula` aynı iki projenin kopyasında özel kuralları ve karar dizinini korudu.

## Açık kalan / sınırlar

- `arsivle.ps1`, son hücresi boşluksuz boş bırakılmış (`||`) dizin satırını yeniden yazarken o boş hücreyi düşürür; içerik kaybolmaz, `Konu` zaten isteğe bağlıdır.
- Mekanik denetim beyanın doğruluğunu değil varlığını zorlar. İnceleme ve test sonucu sözcük desenleriyle okunur; alışılmadık bir yazım kaçabilir veya yanlış yakalanabilir.
- Proje özel kuralı her commit/push'ta durmayı istiyorsa yeni yetki düzeni orada etkisizdir; kuralı kullanıcı değiştirir.
- `agent-session-validation` (etkinin ajan koşularıyla ölçülmesi): kullanıcı 2026-12-22'de limit harcadığı için istemedi; yapılmıyor.

## Sonraki devam noktası

Kurulu projeler `guncelle.ps1` kuru çalıştırmasıyla `v0.5.0`'a yükseltilebilir; bunu kullanıcı başlatır. Eski kararlara `Konu` eklemek ayrı ve isteğe bağlı bir iştir.
