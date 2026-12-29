# Teslim: kayıt, kontrol, commit, CI, kapatma

Önce kayıtlar, sonra kontrol, en son commit. Kontrolden sonra değişen `docs/DURUM.md` veya `docs/PROJE.md` yeşil sonucu geçersiz kılar.

## 1. Kayıtlar
- İş dosyasında ölçütlerin kanıtını ve "Sonuç" bölümünü doldur. Kapsama alınan bir iş yapılmadıysa durum `Bitti` olmaz. Yanlış çıkan varsayımı etkisiyle bildir.
- Değişen komut, sınır veya tuzak varsa `docs/PROJE.md`, yeni karar veya elenen yol varsa `docs/KARARLAR.md` güncellenir (biçimi `docs/rehber/planla.md` sonunda).
- `docs/DURUM.md` baştan yazılır.
- Biten iş dosyası yerinde kalır ve yeniden açılmaz. Sonradan çıkan hata yeni iş olur ve eskisine bağlanır.

## 2. Kontrol
- `python docs/rehber/kontrol.py`: 0 yeşil, 1 kırmızı, 2 kontrol yapılamadı. Kırmızı da "yapılamadı" da yeşil diye anlatılmaz; nedenini yaz.
- `kontrol.json` komutları projenin gerçek test, lint ve tip komutlarıdır; yalnız yerelde çalışır, canlı sisteme ve gerçek veriye dokunmaz. Birden çok aday varsa veya komut belirsizse uydurma, sor.
- Bulguyu gizleme, düzelt. Değişiklik bilerek yapıldıysa iş dosyasına `F-` numarasıyla en az 20 karakterlik nedenini yaz; iş dosyası yoksa `docs/kontrol-aciklama.md` dosyasını aç. Açıkladığın bulguları özette de say.
- Kontrolün sonucunu ve `Bitti` durumunu iş dosyasına yeşili gördükten sonra yaz; iş dosyasındaki düz not sonucu geçersiz kılmaz.

## 3. Commit ve push
- Kod, test veya ayar değiştiyse `kontrol` yeşil olmadan commit etme. Kod ve kayıtlar aynı commit'e girer. `git diff --staged` ile gizli bilgi, geçici dosya ve ilgisiz değişiklik ara.
- Mesaj Türkçe, tek konu, nedeniyle. Başkasına ait değişikliği dışarıda bırak ve bildir. Git kimliği kullanıcınındır, değiştirme.
- Push sonrası `git ls-remote origin <dal>` ile uzaktaki kimliği karşılaştır. CI varsa sonucu kendin oku; görmeden "CI geçti" yazma. Sonucu özette söyle, `docs/DURUM.md` satırına sonraki commit ile girer. CI'ı yeniden çalıştırmak, ayarını değiştirmek ve birleştirme isteği açmak sorulur.
- "Evet" yalnız hemen önce sorduğun işi onaylar: commit onayı birleştirme, birleştirme onayı dal silme veya sonraki işe başlama izni değildir. Dalı silmeden önce birleştirildiğini gör.
- CI'ı atlatan ifade (`[skip ci]`), `--no-verify` ve `--force` kullanma. Zamanlanmış veya kancayla çalışan otomatik commit kurma.

## Aşama kapatınca
- Kullanıcının açık isteğiyle yapılır, sıra aynıdır. Önce `docs/PROJE.md` dosyasını kodla karşılaştırıp eskiyen satırı sil.
- Bekleyen kararları ve "Borçlar" listesini kullanıcıya sun; seçtikleri sonraki aşamanın ilk işi olur, seçmedikleri listede kalır.
- Bütün testleri çalıştır, aşama ölçütlerini tek tek kanıtla karşılaştır. Hepsi tamamsa `docs/YOL_HARITASI.md` satırını kapat ve commit et.
- Sonraki aşamayı kullanıcı başlatır.
