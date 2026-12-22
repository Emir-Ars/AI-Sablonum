# Proje bilgisi

> Kodun **şu anki** hâli için önbellek harita (tek gerçek kaynak kod ve testlerdir; çelişkide kod esas alınır). Davranış, komut veya yapı değiştiğinde ilgili bölüm yeniden yazılır ve eskimiş bilgi silinir. `Son doğrulanan commit`, haritanın bütünü kodla karşılaştırıldığında güncellenir (en geç aşama kapanışında). O commit'ten sonra haritaya dokunmadan değişen dosyaları `sablon-kontrol.ps1` `[HARITA]` satırında listeler: listedekiler için koda bakılır, kalanı için bütün proje yeniden okunmaz. Dosya yaklaşık 150 satırı geçerse kullanıcı onayıyla bileşen dosyalarına (`docs/proje/<bileşen>.md`) bölünür.

- Son doğrulanan commit: Henüz yok.

## Amaç

Henüz belirlenmedi.

## Teknoloji

Henüz seçilmedi.

## Klasör yapısı

Kod yazılmaya başlandığında kısa bir harita eklenir: hangi klasör/dosya ne işe yarar.

## Çalıştırma komutları

Henüz yok.

## Test komutları

Henüz yok. Alt adımda ilgili testler, aşama kapanışında bütün testler bu komutlarla çalıştırılır.

## Veri biçimleri ve arayüzler

Aşamalar arasında korunması gereken sözleşmeler (dosya biçimleri, fonksiyon imzaları, API uçları) buraya yazılır.

## Alan değişmezleri (invariants)

Kodda dağınık duran ve hiçbir zaman bozulmaması gereken iş/domain kuralları (ör. para tam sayı kuruş tutulur, tarihler UTC'dir).

- Henüz yok.

## Mimari sınırlar

Katman ve modül izolasyon kuralları: hangi modül/katman hangisine bağımlı olamaz, saf iş mantığı ile yan etkili G/Ç (disk, ağ, veritabanı) nerede ayrılır ve bunu mekanik olarak ne korur (`import-linter`, ESLint sınır kuralı, ArchUnit vb.).

- Henüz yok.

## Bilinen sınırlar

Yok.
