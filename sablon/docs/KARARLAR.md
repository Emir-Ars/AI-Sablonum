# Proje geneli kararlar

> Bu dosya üç bölümden oluşur: kısa **Karar dizini** (bütün kararlar, tek satır), **Elenen yaklaşımlar ve tuzaklar** ve **proje geneli kararların tam metni**. Karar yazarken sor: "Bu karar sonraki aşamaları etkiler mi?" Evet ise tam metin burada, hayır ise `aktif-asama/KARARLAR.md` dosyasında durur; emin değilsen kullanıcıya sor. Her iki durumda dizine satır eklenir. Numaralar bütün proje boyunca artar ve yeniden kullanılmaz.
>
> Kararın anlamı değişirse yeni numara açılır. Eski kaydın metni değiştirilmez; dizinde eski satırın durumu `Kısmen değişti: K-yyy` veya `Yerine geçildi: K-yyy` olur, yeni kayıt "Önceki karar" alanında neyin değiştiğini yazar. Dizin bütünlüğü `docs/kurallar/betikler/sablon-kontrol.ps1` ile doğrulanır.

Henüz karar yok.

## Karar dizini

Geçerlilik ile saklandığı yer ayrı sütunlardadır; arşivleme yalnız "Tam metin" sütununu değiştirir, "Durum" sütununu ve K-xxx ilişkisini silmez.

- **Durum** (geçerlilik): `Geçerli`, `Kısmen değişti: K-xxx`, `Yerine geçildi: K-xxx`.
- **Tam metin** (yer): `bu dosya`, `aşama` (aşama kapanmadıysa `aktif-asama/KARARLAR.md`) veya arşiv bağlantısı (`arsiv/NN-ad/KARARLAR.md` ya da `arsiv/KARARLAR_ESKI.md`).
- **Kapsam** yalnız `Proje geneli` veya `Aşama N` olur.
- **Konu:** kararın dokunduğu bileşen veya konu, kısa ve küçük harfle (ör. `ödeme`, `arayüz`). Birden fazlaysa virgülle ayrılır; her işi ilgilendiriyorsa `genel` yazılır. Yeni ad açmadan önce dizinde kullanılan adlara bak, aynı konuya iki ad verme.

Bir işten önce dizinde o işin konusunu taşıyan, `genel` olan ve konusu boş satırlar okunur. Konusu boş satır "henüz etiketlenmedi" demektir; atlanmaz.

| No | Başlık | Kapsam | Durum | Tam metin | Konu |
|---|---|---|---|---|---|

## Elenen yaklaşımlar ve tuzaklar

Denenip başarısız olan veya bilinçli olarak elenen yaklaşımların tek satırlık özeti (sonraki oturumlarda aynı ölü yola tekrar girilmesin diye).

| Konu | Elenen / Başarısız Yaklaşım | Neden Olmadı | Kaynak |
|---|---|---|---|

## Kayıt biçimi

Dizin satırı örneği (dizinde K-004 → K-012, K-012 kaydında "Önceki karar: K-004"):

```text
| K-004 | Örnek eski karar | Aşama 1 | Yerine geçildi: K-012 | [arşiv](arsiv/01-ad/KARARLAR.md#k-004--2026-01-05--örnek-eski-karar) | ödeme |
| K-012 | Örnek yeni karar | Proje geneli | Geçerli | bu dosya | ödeme, arayüz |
```

Tam metin kaydı:

```text
## K-001 — yyyy-MM-dd — Kısa başlık
- Karar: Kullanıcının seçtiği yaklaşım.
- Gerekçe: Kullanıcının söylediği gerekçe; söylemediyse "belirtilmedi".
- Elenen alternatifler: Neden seçilmedi veya neden başarısız oldu (varsa).
- Ajan değerlendirmesi: Varsa seçenekler ve bedelleri (isteğe bağlı).
- Önceki karar: Varsa K-xxx ve bu kararla değişen kısım (isteğe bağlı).
- Etki: Etkilenen aşamalar, dosyalar veya kurallar.
- Kaynak: Aşamadan taşındıysa arşiv bağlantısı (isteğe bağlı).
```
