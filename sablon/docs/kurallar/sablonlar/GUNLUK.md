# Aşama günlüğü

> Bu aşamada yapılan iş ve çalıştırılan kontroller (olay-temelli, sabit kayıt kotası yoktur). Baştan sona okunmaz; adım numarası, hata metni veya K-numarasıyla aranır. Yeni kayıt dosyanın sonuna eklenir; eski kayıt değiştirilmez.
>
> - Alt adım bittiğinde, doğrulama sonucu değiştiğinde, gerçek hata/çözüm çıktığında, kesinti olduğunda veya commit/push/CI sonucu geldiğinde kısa kayıt eklenir. Sonuç kaydı hâlâ son kayıtken gelen CI/push sonucu sonuna satır olarak eklenebilir (`docs/kurallar/GIT.md`).
> - Ham komut çıktısı yapıştırılmaz; çalıştırılan komut, çıkış/sonuç, sayı ve commit/zaman bilgisi yazılır.
> - Yanlış bir eski kayıt, ona işaret eden düzeltme kaydıyla düzeltilir. Başarısız deneme sonradan başarılı gösterilmez.

Henüz kayıt yok.

## Kayıt biçimi

```text
## yyyy-MM-dd HH:mm — 2.3 kısa açıklama
- Yapılan: Ne ve neden (1–3 cümle).
- Değişen dosyalar:
- Doğrulama: Çalıştırılan komut, gözlenen sonuç ve ilgili commit (varsa).
- Başarısız / atlanan / çalıştırılamayan: Yoksa "yok".
- İnceleme: Katman; yapıldı veya yapılamadı (neden); bulgu → sonuç. Katman Yok ise "yok".
- Kapsam dışı bırakılan: Ne, neden ve yazıldığı ACIK_KONULAR.md satırı; yoksa "yok".
- Sorun → çözüm: Yalnız gerçek hata olduysa; hata mesajı birebir.
- Yarım kaldıysa: Kalan iş, engel ve devam noktası.
```

Kapanış kontrolü (arşivlemeden önce, bu aşamanın günlüğüne; `arsivle.ps1` arar):

```text
## yyyy-MM-dd HH:mm — Aşama 2 kapanış kontrolü
- Testler: `docs/PROJE.md` "Test komutları"ndaki her komut ayrı satırda → geçti / kaldı / atlandı / çalıştırılamadı (sayılarla).
- Kapanış ölçütleri: `PLAN.md` "Aşama kapanış ölçütleri"ndeki her ölçüt ayrı satırda → kanıt (kayıt, test veya dosya).
- Açık kalan: devreden iş ve yazıldığı yer; yoksa "yok".
```

Kapanış sonucu (`arsivle.ps1` bağlantı taraması ve kapanmış aşamanın commit/CI sonucu; arşiv değişmez):

```text
## yyyy-MM-dd HH:mm — Aşama 2 kapanış sonucu
- Bağlantı taraması: kırık bağlantı sayısı.
- Commit: gözlenen commit kimliği.
- Sonuç: CI yeşil / kırmızı / okunamadı; varsa koşu kimliği veya bağlantısı.
```

Düzeltme kaydı:

```text
## yyyy-MM-dd HH:mm — 2.3 düzeltme
- Düzeltilen kayıt: yyyy-MM-dd HH:mm — 2.3 kısa açıklama
- Doğrusu: Ne yanlıştı, doğrusu ne, nasıl anlaşıldı.
```
