# Planlama

Çıktı tek dosyadır: `docs/isler/<no>-<kisa-ad>.md`, boş biçimi `docs/rehber/is-sablonu.md`. Araştırma belgeleri `docs/arastirma/` altındadır.

## Plan yazmadan önce
- İlgili kodu, testleri, `docs/PROJE.md` sınırlarını ve `docs/KARARLAR.md` içinde bu konunun satırlarını oku.
- Eklediğin veya değiştirdiğin şeyin benzerini projede ara. Geçtiği her yer ya kapsama girer ya da nedeniyle dışarıda kalır.
- Araştırma belgesini koda karşı, eski kararı da yeni bulguya karşı sına. Bir şeyin kayıtlı veya yazılmış olması onu haklı çıkarmaz.
- Yol haritasındaki satır kaba kapsamdır, üst sınır değildir. Gerekeni ekle, gereksizi çıkar.
- Büyük işte konunun araştırma belgesi yoksa sor: belge eklenecek mi, eldeki bilgiyle mi yazılacak?

## Plan ne söyler
- Hedefi, sınırları ve kabul ölçütlerini yaz; adım adım kod tarifi yazma. Ölçü: sohbeti görmeyen başka bir ajan sözleşme düzeyinde tahmin yürütmeden uygulayabilmeli.
- En az bir kabul ölçütü hata veya sınır durumunu anlatır.
- Kabul ölçütlerini kod yazılmadan önce kesinleştir. Sonradan değişirse nedenini aynı dosyaya yaz.
- Hız, hata kaydı, geri dönüş, eski veri ve kullanım kolaylığından yalnız bu işi ilgilendireni yaz.
- Şimdi kolayca doğrulanabilen şey varsayım diye yazılmaz, doğrulanır.
- İşi, tek başına çalışıp sınanabilen parçalara böl; her parça kendi dosyasını alır. Numara yeniden kullanılmaz.
- Yeni projede ilk iş kapıları kurmaktır: test, lint, tip ve modül sınırı araçları `kontrol.json` komutlarına yazılır.

## Planı bitirince
Dosyayı kaydet, ürün veya test kodu yazma. Sohbette konuşulan teknik ayrıntıyı kısaltmadan aktar. Özette üç şey söyle: önerdiğin yol ve elediğin seçenek, kullanıcının vermesi gereken karar, doğrulayamadığın varsayım. Kararı bekleyen işin durumu `Karar bekliyor` olur. Uygulama kullanıcının açık isteğiyle başlar.

## Kararlar ve yol haritası
Bu iki dosya ilk gerektiğinde açılır.

`docs/KARARLAR.md`: karar başına tek satır, konu adıyla aranır.

```text
| No | Konu | Karar (tek cümle) | Neden, elenen seçenek | Durum |
|---|---|---|---|---|
```

- Durum: `Geçerli`, `Elendi`, `Bekliyor: en geç <iş no>` veya `Yerine geçildi: K-012`. Denenip işe yaramayan yol `Elendi` satırıdır.
- Satır silinmez, numara yeniden kullanılmaz. Değişen karar yeni numara alır, eski satırın durumu ona bağlanır.
- Kullanıcının seçmediği öneri `Geçerli` yazılmaz. Söylemediği gerekçe uydurulmaz, "belirtilmedi" yazılır.

`docs/YOL_HARITASI.md`: yalnız büyük projede; işlerin sırasını ve amacını tutar.

```text
| No | Aşama veya iş | Amaç (1-2 cümle) | Durum |
|---|---|---|---|
```

Ekleme, çıkarma ve sıra değişikliği kullanıcı onayıyla yapılır.
