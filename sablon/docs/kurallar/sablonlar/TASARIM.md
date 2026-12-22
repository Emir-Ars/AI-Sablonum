# Aşama tasarımı

> Araştırmadan çıkan tasarım, dokunulmayacak değişmezler, riskler ve farklar. **Durum yazılmaz**: durumun tek kaynağı `PLAN.md` dosyasıdır. Alt adım tasarımları kendi Markdown başlığı altında yazılır (`### 1.1 — kısa ad`; kalın yazı başlık sayılmaz), böylece ajan yalnız çalıştığı alt adımın bölümünü okur. Çok büyüyen bölüm `docs/kurallar/PLANLAMA.md` "Tasarım bölümünü ayırma" kuralıyla ayrı dosyaya taşınır. Aşama kapanınca bu dosya arşive taşınır.

- Aşama: Henüz seçilmedi.
- Araştırma belgeleri: bu klasördeki `arastirma/`

## Amaç ve çıkış kapısı

Henüz yazılmadı.

## Dokunulmayacak değişmezler (invariants)

Bu aşamada korunması gereken mevcut davranışlar, dış sözleşmeler veya veri sınırları.

- Henüz yok.

## Nitelikler

Bu aşamayı ilgilendirenin ölçüsü ve ilgili adımı yazılır, ilgisiz olana "ilgisiz" denir (sorular: `docs/kurallar/PLANLAMA.md` "Aşama planı" madde 5).

- Hız: Henüz yazılmadı.
- Hata kaydı: Henüz yazılmadı.
- Geri dönüş: Henüz yazılmadı.
- Eski veri: Henüz yazılmadı.
- Kullanım kolaylığı: Henüz yazılmadı.

## Tasarım

Henüz yazılmadı. Her alt adım `### 3.1.1 — kısa ad` başlığı altında, planı yazmayan ve sohbeti görmeyen başka bir ajanın (başka araç veya sağlayıcı dahil) sözleşme düzeyinde tahmin yürütmeden uygulayabileceği ayrıntıda yazılır; satır satır kod reçetesi yazılmaz, yerel uygulama ayrıntıları uygulayan ajana bırakılır. `PLAN.md` "İlgili kaynaklar" sütunu bu başlığa bağlantı verir. Alanlar atlanmaz; boşsa `yok` yazılır (`sablon-kontrol.ps1` `Planlandı` adımda "Kapsam taraması" satırını arar):

```text
### 3.1.1 — kısa ad
- Etkilenen dosya/arayüzler:
- Veri biçimi / imza değişikliği:
- Korunacak değişmezler:
- Uç durumlar / hata yolları:
- Test senaryoları:
- Sınanan eski karar/kod: K-xxx veya dosya → neye karşı sınandı → korunuyor / değişmeli ve nedeni
- Varsayımlar: doğrulanmadan dayanılan bilgi → ne zaman, nasıl doğrulanacak
- Kapsam taraması: aranan emsal adı → bulunan yerler; taslakta yazmayıp eklenenler; kapsam dışı bırakılanlar → ACIK_KONULAR.md satırı
```

## Riskler ve açık noktalar

Henüz yazılmadı.

## Yol haritasından ve araştırmadan farklar

Aşama araştırması yol haritasıyla, genel araştırmayla ya da mevcut mimariyle çelişirse veya kullanıcı onayıyla araştırmadan farklı bir yaklaşım seçilirse ana belge değiştirilmez; çelişki kullanıcıya bildirilir, karar `KARARLAR.md` dosyasına yazılır ve fark burada belirtilir.

## Alt adım sıralama gerekçesi

Henüz yazılmadı.
