# Planlama

Bu dosya yol haritası, aşama planı veya alt adım planı hazırlanırken, plan yapısı değiştirilirken, işin kapsam seviyesi seçilirken ve `docs/PROJE.md` içinde test komutu yokken okunur. İlgili bölüm yeterlidir. Yetki kuralları `AGENTS.md` içindedir.

## İş sınıflandırması (3 kademeli seçici)

Her iş aynı ağırlıkta planlama gerektirmez; kapsam ve riske göre şu üç seviyeden biri seçilir:

| Seviye | Ne zaman | Süreç |
|---|---|---|
| **Seviye 1 — Küçük iş** | Kullanıcının doğrudan istediği, gerekli test dahil en fazla 2 dosyalık (kayıt belgeleri sayılmaz); bağımlılık, mimari, veri biçimi, şema veya arayüz değiştirmeyen ve `INCELEME.md` `Zorunlu`/`Hafif` katmanına girmeyen iş (yazım hatası, küçük yerel hata, belge düzeltmesi) | Plan adımı açmadan testli uygula; aktif aşama varsa `GUNLUK.md` dosyasına `Plan dışı küçük iş: …` satırı ekle. Sınır aşılırsa dur ve plan adımı öner; sınırda kalmak için gerekli test veya eşlik değişikliği atlanmaz |
| **Seviye 2 — Standart alt adım** | Mevcut mimari ve sözleşmeler içinde kalan, orta kapsamlı, geri alınabilir iş (`Yok` veya `Hafif` inceleme) | `PLAN.md` satırı + kısa `TASARIM.md` sınır/uç-durum notu + test |
| **Seviye 3 — Mimari / Riskli iş** | Çoklu modül, yeni bağımlılık/sözleşme, veri modeli veya `INCELEME.md` `Zorunlu` katmanı | Ayrıntılı `TASARIM.md` (sözleşme, değişmezler, riskler, test senaryoları) + `INCELEME.md` |

## Araştırma belgelerini değerlendirme

`docs/arastirma/` ve `docs/aktif-asama/arastirma/` içindeki belgeler bağlayıcı karar değil, eleştirel değerlendirilecek bilgi girdisidir (`AGENTS.md` §1.8). Yol haritası ve aşama planı hazırlanırken bu belgeleri körü körüne plana aktarma; sınamayı **çift yönlü** yap — araştırmayı mevcut kod, `docs/PROJE.md`, yürürlükteki kararlar (`docs/KARARLAR.md`) ve proje amacı karşısında sınadığın gibi, eski kararları, mevcut kodu ve yol haritası zamanlamasını da yeni bulgulara ve güncel varsayımlara karşı sına:

- Mevcut mimariyle veya geçerli kararlarla çelişen, gereksiz karmaşıklık yaratan, projeye uymayan varsayım taşıyan ya da yerine daha yalın ve sağlam bir alternatif bulunan noktaları açıkça belirt.
- **Statüko yanlılığından kaçın:** Bir kararın kayıtlı olması (`K-xxx`), kodun zaten yazılmış olması veya işin yol haritasında başka bir aşamaya konmuş olması tek başına "değiştirmeme" gerekçesi değildir. Mevcut düzeni koruma önerisi de tıpkı değişiklik önerisi gibi dayandığı varsayımın hâlâ geçerli olduğu kanıtlanarak savunulur. Özellikle `docs/ACIK_KONULAR.md` içinde doğrulamaya bırakılan noktalarda, yeni kanıt eski varsayımı zayıflattığında veya henüz geri dönülmez sonuç/bağımlılık oluşmamışken değiştirme seçeneğini gizleme; koruma ve değiştirme seçeneklerini bedeliyle adilce sun.
- Her eleştiride sorunu, dayandığı kanıtı (kod, sözleşme, karar veya yeni doğrulama), gerekçeli önerini ve başlıca bedelini kısaca sun; eşdeğer tercih farkları için gereksiz tartışma açma.
- Kullanıcı onayı olmadan yol haritasını, yürürlükteki kararları veya araştırmadaki yönelimi kendiliğinden değiştirme; bu yasak değişiklik önermeyi engellemez — çelişkili veya kritik noktaları planı kesinleştirmeden önce kullanıcıya sor.
- Kullanıcının araştırmadan farklı seçtiği yaklaşımı `docs/KARARLAR.md` (veya aşama içi ise `docs/aktif-asama/KARARLAR.md`) dosyasına kaydet; aşama planlamasında farkı `docs/aktif-asama/TASARIM.md` "Yol haritasından ve araştırmadan farklar" bölümüne işle.

## Mevcut projeye ilk giriş (Brownfield haritalama)

Şablon sıfırdan değil, mevcut büyük bir kod tabanına kurulduysa ilk aşamayı planlamadan önce `docs/PROJE.md` dosyasını gerçek koda dayanarak doldur: giriş noktaları, klasör sorumlulukları, derleme/test komutları, kritik dış sözleşmeler, **alan değişmezleri (invariants)**, **mimari sınırlar** ve `Son doğrulanan commit`. Tüm dosyaları tek tek özetleyen genel geçer metin yığma; yalnız ajanın koddan hızlıca çıkaramayacağı sınırları ve gerçek test komutlarını yaz.

## Yol haritası

Kullanıcı genel araştırma belgelerini `docs/arastirma/` altına koyar. Belgeler önce "Araştırma belgelerini değerlendirme" bölümüne göre sınanır. `docs/YOL_HARITASI.md` bunlardan hazırlanır: yalnız ana aşamalar ve her birinin 1–2 cümlelik amacı. Aşama ayrıntısı yol haritasına yazılmaz; değişiklik kuralı o dosyanın başındadır. Yeni projede ilk aşama, dilin ekosistemine uygun otomatik yapısal kalite kapılarını (biçimlendirici, linter, karmaşıklık uyarısı, modül bağımlılık kuralı) mekanik olarak kurmayı içerir; yalnız metinde kalan kurallar zamanla aşınır.

## Aşama planı

1. Kullanıcı aşamanın araştırma belgelerini `docs/aktif-asama/arastirma/` altına koyar.
2. `arastirma/` içinde `BENIOKU.md` dışında belge yoksa planı hemen yazma: koddan ve proje belgelerinden çıkardığın bilgiyi ve eksik kalanı birkaç satırla özetle, tek soru sor: "Araştırma belgesi eklenecek mi, yoksa bu bilgiyle plan yazayım mı?" Kullanıcı onaylarsa planı yaz ve `TASARIM.md` içinde "Araştırma belgesi yok; kaynak: kod ve proje belgeleri" diye belirt.
3. Plan şu kaynaklara göre yazılır: aşama araştırması, yol haritası, `docs/PROJE.md`, `docs/KARARLAR.md` (özellikle yürürlükteki kararlar ve **Elenen yaklaşımlar ve tuzaklar**) ile `docs/ACIK_KONULAR.md`. Aşama araştırması "Araştırma belgelerini değerlendirme" bölümüne göre sınanır. Bu aşamada "en geç" olan bekleyen kararlar kullanıcıya sunulur. `docs/ACIK_KONULAR.md` içindeki **birikmiş yan bulgular** (dağınık yapı, teknik borç, eksik test) da kısa listeyle sunulur: yeri, zararı, temizleme bedeli ve önerin. Liste uzunsa bu aşamanın dokunacağı yerler önce gelir, kalanların sayısı yazılır. Kullanıcının seçtikleri aşamanın ilk alt adımı olur; seçmedikleri listede kalır.
4. Yol haritasının (aşama sırası ve karar zamanlaması dahil) ve ilgili eski kararların varsayımlarının hâlâ geçerli olduğunu kontrol et; değişiklik gerekiyorsa öner, kendin değiştirme.
5. Tasarım (`docs/aktif-asama/TASARIM.md`) ve alt adım tablosu (`docs/aktif-asama/PLAN.md`) yazılır. Alt adım tasarımları `### 1.1 — kısa ad` gibi ayrı Markdown başlığı alır; kalın yazı başlık yerine geçmez. İleride alt adım planlamasıyla ayrıntılandırılacak ana satırlar `Taslak` durumunda açılır (aşama planı sırasında `TASARIM.md` ayrıntısı ve sözleşmeleri zaten tam yazılan küçük adımlar doğrudan `Planlandı` açılabilir; bu adımlar da `TASARIM.md` "Kapsam taraması" satırını taşır). `Taslak` satırı hedef ve kaba kapsamı yazar; dosya listesi değildir. Plan yazıldığında `docs/YOL_HARITASI.md` içindeki ilgili aşama durumu ve `PLAN.md` "Başlangıç" içindeki "Aşama durumu" `Planlanıyor` yapılır.
   - **Nitelikler:** Aşağıdaki sorular her aşama planında yanıtlanır. Bu aşamayı ilgilendirenin ölçüsü `TASARIM.md` "Nitelikler" bölümüne ve ilgili adımın kabul ölçütüne yazılır; ilgisiz olan tek sözle geçilir, onun için iş üretilmez. Güvenlik ve veri kaybı `INCELEME.md` katmanıyla ele alınır.
     - *Hız:* Beklenen veri ve kullanımda yeterince hızlı mı, nasıl ölçülecek?
     - *Hata kaydı:* Bir şey bozulduğunda bunu kim, nereden, nasıl anlayacak?
     - *Geri dönüş:* Değişiklik sorun çıkarırsa önceki çalışan hâle nasıl dönülecek?
     - *Eski veri:* Mevcut veri, ayar ve dosyalar yeni biçime nasıl taşınacak veya onunla nasıl çalışacak?
     - *Kullanım kolaylığı:* Kullanan kişi ne yapacağını ve hata olunca ne olduğunu anlıyor mu?
6. Aşama planının özeti de "Alt adımı planlama" madde 5'teki alanlarla verilir.

## Alt adımı planlama

Aşama planında `Taslak` durumundaki kısa bir `3.1` veya `3.4` satırı varsa `"3.1'i planla"` komutu o satırı ayrıntılandırıp `PLAN.md` ve `TASARIM.md` dosyalarına, kapsam dışı yan bulguları `docs/ACIK_KONULAR.md` dosyasına kaydetme yetkisidir. İş bölünüyorsa `3.1.1`, `3.1.2` … alt satırları açılır; bölünmeden tek adımda uygulanacaksa yeni alt numara (`3.1.1`) açılmadan mevcut satır ayrıntılandırılıp `Taslak` → `Planlandı` yapılır.

1. Ana satırın kapsamını, kabul ölçütünü ve "İlgili kaynaklar" hücresini, mevcut alt satırları, `TASARIM.md` ilgili bölümünü, `PROJE.md` sözleşmelerini, `docs/KARARLAR.md` dizininde adımın `Konu`sunu taşıyan, `genel` olan ve konusu boş satırları, elenen yaklaşımları, kodu ve testleri incele:
   - **Taslak sınaması:** `Taslak` satırı, aşama planlanırken eksik bilgiyle yazılmış hedef ve kaba kapsamdır; dosya listesi veya kapsamın üst sınırı değildir. Kod taraması onu çift yönlü sınar ("Araştırma belgelerini değerlendirme"): taslakta yazmaması gerekli bir işi dışlamaz, yazması da gereksiz işi zorunlu kılmaz.
   - **Emsal taraması:** Adım yeni bir öğe (alan, komut, durum, hata kodu, ayar, uç nokta) ekliyor veya mevcut birini değiştiriyorsa aynı türden mevcut bir öğenin adını projede ara (kod, test, `docs/`). Bulunan her yer (belge tablosu satırı, şema, eşlem/serileştirici, eşlik testi, çağıran) ya kapsama girer ya da gerekçesiyle dışarıda bırakılır; aranan ad ve sonuç `TASARIM.md` "Kapsam taraması" satırına yazılır.
   - **Bulguları ayır (madde 5'teki onaysız kayıttan önce gelir):** Taslakta yazmayan her bulgu üç sınıftan birine girer:
     - *Kapsamda:* Kabul ölçütünü veya dokunulan sözleşmenin tutarlılığını sağlamak için gerekir (ör. yeni alanın durum tablosundaki satırı, yeni alanın eşlik testi). Satırlara ve `TASARIM.md` adım bölümüne eklenir; ayrı onay gerekmez (`AGENTS.md` §1 "Kapsam = sonuç").
     - *Kapsam dışı:* Hedefi değiştirmeyen iyileştirme veya önceden var olan borç (ör. başka test dosyalarındaki kopya fikstürler, adımın dokunmadığı paketteki eksik test). Yapılmaz; `docs/ACIK_KONULAR.md` yan bulgular bölümüne tek satır yazılır.
     - *Karar gerekli:* Ana kapsamı, kabul ölçütünü veya geçerli kararı değiştirir ya da sınıfı belirsizdir. Etkilenen satır `Karar bekliyor` kaydedilir ve soru özette sorulur; etkilenmeyen satırlar `Planlandı` kaydedilir.
   - Bir bulguyu yalnız sohbette, dipnotta veya özetin sonunda anıp satırı `Planlandı` bırakmak bu sınıflamanın yerine geçmez.
2. Alt adım sayısını işin sınırları belirler. Her satır tek başına yetkilendirilebilir, uygulanabilir ve doğrulanabilir bir sonuç içersin. Önkoşul varsa belirt. Hem bölünerek açılan alt satırlara hem de bölünmeden tek adım kalan mevcut satıra kapsam, kabul ölçütü, doğrulama yöntemi, inceleme katmanı ve gerekçesi, ilgili kaynaklar ve `Planlandı` durumu yaz (tablo hücreleri kısa ve özlü; teknik ayrıntı `TASARIM.md`'de eksiksiz):
   - **Hata/sınır ölçütü (EARS ilkesi):** Her davranışsal alt adımın kabul ölçütü mutlu yolun yanında **en az bir hata veya sınır koşulu** içerir (ör. *"Eğer girdi boş veya geçersizse kayıt yazılmaz ve hata kodu 1 döner"*).
   - **TASARIM.md ayrıntısı (reçete değil, sözleşme ve sınır):** `TASARIM.md` içindeki `### 3.1.1 — kısa ad` (veya tek adım kaldıysa `### 3.4 — kısa ad`) bölümü `docs/kurallar/sablonlar/TASARIM.md` adım alanlarıyla yazılır: etkilenen dosya/arayüzler, veri biçimi/imza değişiklikleri, **dokunulmayacak mevcut değişmezler (invariants)**, uç durumlar/hata yolları, test senaryoları, **sınanan eski karar/kod**, **varsayımlar** ve **kapsam taraması**. Ölçü: planı yazmayan ve sohbeti görmeyen başka bir ajan (başka araç veya sağlayıcı dahil) sözleşme düzeyinde tahmin yürütmeden uygulayabilmelidir. Ajanın muhakemesini kilitleyecek satır satır kod reçetesi yazılmaz; yerel uygulama ayrıntıları uygulayan ajana bırakılır. Çoklu dosya imza/arayüz refactor'ında değişiklik öncesi tüm çağıranları tarama ve sonrası tam derleme/tip kontrolü doğrulama ölçütüne eklenir.
   - Kritik bir sözleşme veya mimari bilgi belirlenemiyorsa ya da madde 1'de *Karar gerekli* bulgu varsa satır `Karar bekliyor` kalır ve eksik bilgi kullanıcıya sorulur.
3. Ana satırı ve numarasını koru:
   - **İş bölündüyse:** Ana satırın kapsam hücresine alt satır numaralarını yaz, ana satırı `Planlandı` yap ve alt satırları hemen altında aynı tabloda tut. Ana satır ancak tüm alt satırlar doğrulandıktan ve kendi kabul ölçütü karşılandıktan sonra `Doğrulandı` olur.
   - **İş bölünmeden tek adımda uygulanacaksa:** Yeni alt numara (`3.4.1`) açma; mevcut satırı (`3.4`) ve `TASARIM.md` `### 3.4 — kısa ad` başlığını ayrıntılandırıp satırı `Taslak` → `Planlandı` yap (henüz ayrıntılandırılmamış diğer satırlar `Taslak` kalır).
4. Yeniden planlamada açık satırları güncelle, yeni iş için kullanılmamış numara ekle. Tamamlanmış satırları yeniden açma ve mevcut numaraları değiştirme. Her alt adım için ayrı dosya açma.
5. Dosya yazılabilen modda `PLAN.md`, `TASARIM.md` ve gerekiyorsa `docs/ACIK_KONULAR.md` değişikliğini ayrı onay beklemeden kaydet, `docs/kurallar/betikler/sablon-kontrol.ps1` ile doğrula (`HATA=0`), aşağıdaki özeti ver ve dur. Planlama sırasında ürün veya test kodu yazma. Kullanıcı "sohbette değerlendir, dosyaya yazma" derse dosyaya yazma; özeti yine bu alanlarla ver. Özet alanları atlanmaz, boşsa `yok` yazılır:
   - **Kaydedilen satırlar:** numara ve durum.
   - **Taranan kaynaklar:** okunan kod/test/belge yolları ve emsal aramasında aranan ad.
   - **Sınanan eski karar ve kod:** planın dayandığı her eski karar (`K-xxx`) ve mevcut yapı; neye karşı sınandığı, sonucu (korunuyor / değişmeli) ve nedeni. "Kayıtlı", "zaten yazılmış" ve "daha az iş" neden sayılmaz. Daha iyi ama daha çok iş isteyen bir yol varsa bedeliyle birlikte burada gösterilir.
   - **Varsayımlar:** doğrulanmadan dayanılan her bilgi ve onu ne zaman, nasıl doğrulayacağın. Şimdi kolayca doğrulanabilen şey varsayım olarak yazılmaz, doğrulanır.
   - **Taslakta yazmayıp kapsama eklenenler:** her biri ve gerektiren kabul ölçütü veya sözleşme.
   - **Kapsam dışı bırakılanlar:** her biri ve yazıldığı `ACIK_KONULAR.md` satırı.
   - **Karar gerekenler:** `Karar bekliyor` satırları ve tek cümlelik soru.
   - **Kontrol:** `sablon-kontrol.ps1` sonucu.
6. Araç o anda yalnız sohbet içinde plan sunabiliyorsa teslimatı açıkça belirt ("Bu plan onaylandığında `3.1.1`, `3.1.2` … aktif plana kaydedilecek; kod uygulaması ayrı komutla başlayacak"). Hemen ardından gelen "uygula" / "Implement this plan" yalnız belge kaydını yetkilendirir, kod yazımını başlatmaz. Sohbette sunulan plan kaydedilirken teknik ayrıntı özetlenmez veya kısaltılmaz.
7. Açık "3.1.1'i uygula" veya "3.1.1–3.1.2'yi uygula" komutuyla yeniden plan sunmadan uygula, doğrula ve kaydet; commit ile push'u `GIT.md`'ye göre tamamla (`AGENTS.md` §1.1). Yetkilendirilmeyen sonraki satıra kendiliğinden başlama.
8. **Adım tamamlandığında:** Satır yeniden ~300 karaktere sıkıştırılmaz; `Durum` sütunu `Doğrulandı` yapılır ve `Doğrulama` veya `İlgili kaynaklar` hücresine `GUNLUK.md` doğrulama kaydı bağlantısı eklenir (commit/CI kimliği ve test sayısı yalnız `GUNLUK.md`'de kalır; `sablon-kontrol.ps1` başlığında adım numarası geçen kaydı arar, son test sonucu başarısızsa `HATA` verir). Adımın değiştirdiği komut, sözleşme, değişmez veya yapı aynı düzenlemede `docs/PROJE.md`'ye işlenir. `TASARIM.md` "Kapsam taraması"nda kapsama alınan bir iş yapılmadıysa satır `Doğrulandı` olmaz. "Varsayımlar"daki her madde doğrulandı mı bakılır; yanlış çıkan varsayım, plana etkisiyle birlikte bildirilir.

## Tasarım bölümünü ayırma

`TASARIM.md` içinde bir alt adımın bölümü bağımsız bir alt problem hâline gelip büyüdüğünde (ör. ~15–20 bin karakteri geçerse) kullanıcı onayıyla `docs/aktif-asama/tasarim/<numara>-<kisa-ad>.md` dosyasına taşınır. `TASARIM.md` içinde başlık ve bağlantı kalır; dosya aşama klasörüyle birlikte arşive gider.

## PLAN.md yapısı

- **Başlangıç** (en fazla 15 satır — `sablon-kontrol.ps1` denetler): aşama, aşama durumu, güncel adım işaretçisi, kapsam sınırları ve bağlantılar. Tasarım, commit/CI kimliği ve test sayısı burada yazılmaz.
- **Alt adımlar:** `1.1`, `1.2`, `1.2.1` gibi kalıcı, benzersiz numaralar. Durumlar: `Taslak` (aşama taslağı, henüz alt planlama yapılmadı; hedef ve kaba kapsamdır, üst sınır değildir), `Planlandı` (alt adım planlamasıyla ayrıntılandırıldı; `TASARIM.md` adım bölümü "Kapsam taraması" satırını taşır), `Uygulanıyor`, `Doğrulama bekliyor`, `Doğrulandı`, `Karar bekliyor`.
- **İlgili kaynaklar:** yalnız o adım için gereken belge/bölüm, K-numarası, kod ya da test yolu (ör. `[TASARIM.md — 1.2](TASARIM.md#12--kısa-ad)`, `K-004`, `src/x.py`). Bütün repo listelenmez.

## Test komutu

`docs/PROJE.md` "Test komutları" bölümü boşsa projede tanımlı komut aranır (`package.json`, `pyproject.toml`, `Makefile`, CI dosyaları, test klasörleri). Açıkça tanımlı ve yalnız yerel test çalıştıran tek bir komut bulunursa çalıştırılır ve `docs/PROJE.md` içine yazılır. Komut bulunamazsa, birden fazla aday varsa veya ağa/canlı sisteme/gerçek veriye dokunabiliyorsa uydurulmaz, kullanıcıya sorulur.
