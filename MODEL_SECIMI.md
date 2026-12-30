# AI-Sablonum Kullanıcı İçin Model Seçim ve Benchmark Rehberi

> **Kullanım Notu:** Bu belge **yalnızca insan kullanıcı** için hazırlanmış bir referans rehberidir. Hedef projelere dağıtılmaz (`surum.json` dışındadır), şablon kural belgelerinde adı geçmez ve yapay zekâ ajanlarının bu dosyayı okuması gerekmez.

**Son güncelleme:** 30 Aralık 2026 *(test sonuçları kaynağında yeniden kontrol edildi, `CursorBench 4.1` eklendi; kullanım kısmı şablonun v0.6.0 ile gelen yeni düzenine göre yazıldı)*  
**Kapsam:** Hangi şablon adımında hangi model, hangi effort ile kullanılmalı? Puanlar yalnız Bölüm 2'deki doğrulanmış test sonuçlarından hesaplanır; ağırlıklar Bölüm 6'dadır.

> **Metodoloji İlkesi:**
> - Eski/doygun ölçütler (`HumanEval`, `SWE-bench Verified`, `IFEval`, `MATH-500`, `ARC-Challenge`), Haziran 2026'da doygunluk nedeniyle AA Index v5'ten çıkarılan **`IFBench`** ve yazılım geliştirme için doğrudan sinyali düşük saf matematik ölçütleri (`FrontierMath T4`, `Riemann`) ana tabloya alınmamıştır.
> - Elma-armut kıyaslamasını önlemek için her sütun sabit çekirdek ölçütlere bağlıdır; doğrulanmış açık verisi bulunmayan hücrelere başka bir test yazılmak yerine açıkça **`Veri yok`** yazılmıştır. Farklı ajan iskeletleri (*harness*) veya `effort` seviyeleri arasındaki ayrım yan yana gösterilir.
> - Skorlar üretici teknik raporları ile bağımsız değerlendirme kuruluşlarının (Artificial Analysis, Cognition, Cursor, FrontierSWE, Terminal-Bench, Surge AI, Mercor, Macroscope, TrueStandard, Collinear AI, SEC-bench, Gray Swan, Scale AI, Zapier, Bug Hunt Bench, LiveBench, Vals AI, BenchLM) kesişimidir.

---

## Hızlı Karar Kartı (3 Saniyede Model Seç)

Hangi kodun kritik olduğunu tahmin etmene gerek yok: yalnız vereceğin **komuta** ve iş dosyasındaki (`docs/isler/<no>-<kisa-ad>.md`) **`İnceleme`** satırına (`Yok` / `Hafif` / `Zorunlu`) bak.

> **Eski düzendeki proje (v0.5.0 ve öncesi):** `İnceleme`, `PLAN.md` tablosunun sütunudur; o düzene göre yazılmış istemler bu dosyanın `1fbceb1` commit'indeki sürümündedir. v0.2.0–v0.5.0 projelerini `guncelle.ps1` yeni düzene geçirir, ama yalnız aşama kapalıyken.

**Seçim yalnız kaliteye göre yapıldı; fiyat ve hız hiçbir seçimi etkilemez.** Puanın `100` olması, o adımın baktığı bütün testlerde en iyi sonucu almak demektir. **2 puan ve altındaki fark beraberliktir.** Hesap yuvarlanmamış puanla yapılır; kartta 2 görünen fark gerçekte 2,7 olabilir. `†` = modelin bu adımda henüz yayımlanmamış testi var; yanındaki *en kötü* sayısı, o testlerde listenin sonuncusu çıksaydı alacağı puandır. Beraberlikte *en kötü* puanı yüksek olan önce yazılır.

| Ne yazıyorsun? | 1. seçim | 2. seçim | Codex'teysen | Antigravity'deysen | Sonuç ne kadar sağlam? |
|---|---|---|---|---|---|
| **`"Araştırma belgelerini oku, yalnız yol haritasını hazırla."`** *(büyük projenin başı, 1 kez)* | **Claude Opus 5.6** (`Max`) — **93†** *(en kötü 88)* | **Claude Fable 5.2** (`Max`) — **86†** *(en kötü 83)* | **GPT-6.3 Astra** (`Max`) — **78†** *(en kötü 76)* | **Gemini 4 Neon** (`Xhigh`) — **84** | **Orta** — Opus'un eksik iki testi kötü çıkarsa Fable ile berabere |
| **`"2. aşama için Deep Research istemi hazırla."`** *(isteğe bağlı, bu rehberin önerisi; çıkan belge `docs/arastirma/` altına konur)* | **Claude Fable 5.2** (`Max`) — **92** | **Claude Opus 5.6** (`Max`) — **92†** *(en kötü 92)* | **GPT-6.3 Astra** (`Max`) — **82** | **Gemini 4 Neon** (`Xhigh`) — **86** | **Berabere** |
| **`"2. aşamayı planla: işlere böl, iş dosyalarını yaz, uygulama yapma."`** *(aşama başı, 1 kez)* | **Claude Fable 5.2** (`Max`) — **92** | **Claude Opus 5.6** (`Max`) — **93†** *(en kötü 91)* | **GPT-6.3 Astra** (`Max`) — **84†** *(en kötü 83)* | **Gemini 4 Neon** (`Xhigh`) — **88** | **Berabere** — Fable'ın eksik testi yok, Opus'un iki eksiği var |
| **`"3.1'i planla."`** *(tek işin dosyası)* | **Gemini 4 Neon** (`Xhigh`) — **92** | **Claude Opus 5.6** (`Max`) — **93†** *(en kötü 91)* | **GPT-6.3 Astra** (`Max`) — **86†** *(en kötü 85)* | **Gemini 4 Neon** (`Xhigh`) — **92** | **Berabere** — Neon kod okumada, Opus risk yargısında önde. Fable 5.2 `Max` hemen arkada (90) |
| **`"3.1'i uygula."`** → `İnceleme`: **`Yok`** / **`Hafif`** | **Claude Opus 5.6** (`Max`) — **96†** *(en kötü 93)* | **Gemini 4 Neon** (`Xhigh`) — **91** | **GPT-6.3 Astra** (`Max`) — **91†** *(en kötü 89)* | **Gemini 4 Neon** (`Xhigh`) — **91** | **Yüksek** — en kötü ihtimalde bile birinci. 2. sırada üç model berabere: Neon 91, GPT-6.3 Astra 91†, Fable `Max` 90 |
| **`"3.1'i uygula."`** → `İnceleme`: **`Zorunlu`** | **Claude Opus 5.6** (`Max`) — **97†** *(en kötü 94)* | **Claude Fable 5.2** (`Max`) — **92** | **GPT-6.3 Astra** (`Max`) — **90†** *(en kötü 88)* | **Gemini 4 Neon** (`Xhigh`) — **89** | **En yüksek** — en kötü ihtimalde bile birinci |
| Ajan durup **"üç farklı deneme yeni bilgi üretmedi"** dedi | **Claude Opus 5.6** (`Max`) — **95†** *(en kötü 92)* | **Gemini 4 Neon** (`Xhigh`) — **90** | **GPT-6.3 Astra** (`Max`) — **89†** *(en kötü 87)* | **Gemini 4 Neon** (`Xhigh`) — **90** | **Yüksek** — ama takılan zaten Opus 5.6 ise 2. seçime geç; Fable 5.2 `Max` da berabere (90) |
| **`"2. aşamayı kapat."`** *(aşama sonu, 1 kez)* | **Claude Opus 5.6** (`Max`) — **92†** *(en kötü 90)* | **Gemini 4 Neon** (`Xhigh`) — **90** | **GPT-6.3 Astra** (`Max`) — **78†** *(en kötü 77)* | **Gemini 4 Neon** (`Xhigh`) — **90** | **Orta** — Opus 2,7 puan önde; eksik iki testi kötü çıkarsa Neon ile berabere |

**Kartta olmayan işlerde hangi satıra bakılır?**

| Ne yapıyorsun? | Bakacağın satır |
|---|---|
| `"3.1'i sohbette değerlendir, dosyaya yazma."` | `"3.1'i planla."` |
| Kodu olan projede ilk iş: `"docs/PROJE.md dosyasını gerçek koda bakarak doldur…"` | `"3.1'i planla."` — asıl zorluk tanımadığın kodu doğru okumak |
| Yeni projede ilk iş: `"İlk iş olarak kapıları kur…"` | `"3.1'i uygula."` → `Yok` / `Hafif` |
| Dosya açılmadan yapılan küçük düzeltme | `"3.1'i uygula."` → `Yok` |
| `"3.1 ile 3.3 arasını uygula."` | Aralıktaki en ağır `İnceleme` satırı. Aralıkta `Zorunlu` iş varsa onu ayır, tek başına uygulat *(bu rehberin önerisi)* |
| Eski düzenden geçiş işi (`docs/isler/0-yeni-duzene-gecis.md`) | **Claude Opus 5.6** (`Max`). Eski kapanışa benzeyen iş: uzun kayıtları bilgi kaybetmeden yeni yerine taşımak. Eski kapanış ağırlıklarıyla Opus 5.6 94†, Neon 87 |
| `Zorunlu` işte kod yazılmadan önce tasarımın incelenmesi | Aşağıdaki "İkinci Göz" tablosu |

- **Opus 5.6 ile çalışırken iki şeye bak:** (1) Bazen istediğin işi daraltıyor ve bunu söylemiyor; iş bitince iş dosyasındaki kabul ölçütlerini kanıtlarıyla tek tek karşılaştır. (2) Kullanıcılar, kimsenin istemediği katı kurallar icat ettiğini yazıyor; `AGENTS.md` "Projeye özel kurallar" bölümünde senin söylemediğin bir kural görürsen sildir.
- **Eksik testi olan modeller neden listede?** Yeni çıktıkları için takibe alındılar. Puana giren 23 testten Opus 5.6'da 4, GPT-6.3 Astra'da 3 tanesi henüz yayımlanmadı. `†` ve *en kötü* sayısı bunun için var (Bölüm 2.1).
- **Tarafsızlık notu:** Bu sıralamayı Claude Opus 5.6 hazırladı ve birçok adımda kendisi önde çıktı. Bu yüzden yalnız dış kuruluşların sayıları kullanıldı ve sonuç farklı yöntemlerle sınandı (Bölüm 6). Model 21 Aralık'ta çıktı; Ocak ortasında yeniden bak.

### Effort Rehberi (Aynı Modelde Hangi Ayar?)

**Önce ayarın gerçekten açık olduğunu gör.** Claude Code; Opus 5.6, Fable 5.2 ve Sonnet 5.6'yı kendiliğinden **`Medium`**'da açar. `Max` da kalıcı değildir, **her yeni oturumda yeniden seçilir**:

- **VS Code eklentisi:** model adına tıkla, *Effort* satırından `max` seç. `Xhigh` ve altı o model için kalıcı olur, `max` yalnız o oturumda geçerlidir.
- **Terminal:** oturumda `/effort max` veya baştan `claude --effort max`. Açık olanı `/effort status` gösterir.
- **Alt ajan:** Farklı modelle açılan alt ajan senin seçtiğin ayarı **almaz**, kendi varsayılanına düşer. "Fable 5.2'yi `max` effort ile alt ajan olarak çalıştır" diye ayarı açıkça söyle; terminalde `/tasks` alt ajanın modelini ve verilmişse ayarını gösterir.

`Xhigh` bazen gerçekten `Max`'tan iyi çıkıyor: kodla ilgili 43 karşılaştırmanın 18'inde. `Bug Hunt` (0/8), `CursorBench` (0/8) ve `pass^5` (0/6) testlerinde ise hiç geçemedi.

**`Max`'ın asıl zayıflığı uzun işte süre.** `Vals` kod taşıma testi her işe 5 saat veriyor. Opus 5.6 bu testte `High`'da `%85,7`, `Max`'ta `%68,2` aldı: `High`'da 60 işin 46'sını zamanında bitirdi, `Max`'ta yalnız 18'ini. Sonnet 5.6'da da aynısı oldu (`%84,5` → `%79,0`). `Xhigh` bu testte ölçülmedi. Yani `Max` daha kötü düşünmüyor, geç başlıyor. Şablon işi tek başına sınanabilen parçalara böldürdüğü için bu sorun çoğu işte beklenmez; bir programı baştan yazmak gibi saatler sürecek tek parça işte `Max` seçme.

`Vals`'ın kendi önerisi Opus 5.6 ve Sonnet 5.6'yı `High`'da çalıştırmak: genel puanları iki ayarda hata payı içinde eşit (Opus 5.6 `High` `70,0`, `Max` `68,7`), `Max` ise 2,5–2,9 kat pahalı. Anthropic de `Max` için "getirisi azalabilir, gereğinden fazla düşünebilir" diyor. Burada fiyat ölçüt olmadığı ve gizli hata bulma (`Bug Hunt`), tutarlılık (`pass^5`), terminal ve belirsiz gerçek istek (`CursorBench`) testleri `Max`'ı önde gösterdiği için öneri `Max` olarak duruyor.

| Model | En iyi ayar | Neden |
|---|---|---|
| **Claude Opus 5.6** | `Max` · `Xhigh` planlama, uygulama, takılma ve incelemede 1–2 puan geride (berabere sayılır) | Uygulamada `Max` 96, `Xhigh` 95, `High` 93. **`Max` seç:** gizli hata riski varsa (`Bug Hunt` `64,3`/`58,0`), istek belirsizse (`CursorBench` `%63,9`/`%60,9`) veya aynı işin her seferinde doğru çıkması önemliyse (`%63`/`%56`). **`Xhigh` seç:** yalnız istenen satırlar değişsin istiyorsan (`FC` üç ölçümün üçünde de daha iyi: `%57,6`/`%56,0`, `%53,2`/`%50,9`, `%54,5`/`%53,2`) veya iş uzunsa |
| **Claude Fable 5.2** | `Max` | Uygulamada `Xhigh` ile fark 1 puan (90 / 89); kod kalitesinde `Xhigh` iyi (`FC` `%50,2` / `%48,2`), hata bulmada `Max` (`58,0` / `49,0`). `LiveBench` de `Xhigh`'ı yayımlıyor, çünkü önceki sürümünde `Max` toplamda biraz geride kalmıştı (`84,2` / `84,9`) |
| **Gemini 4 Neon** | `Xhigh` | Kod okuma `High` → `Xhigh`: `%59,7` → `%67,7`; aynı işi her seferinde doğru yapma `%55` → `%71` |
| **GPT-6.3 Astra** | `Max` | `Xhigh`'dan her adımda 0–2 puan iyi. `Vals Index`'te de her kademede yükseliyor (`Xhigh` `69,2`, `Max` `71,7`). `Persistent`, `Max`'tan iyi değil (Index 61 / 61) |
| **GPT-6.2 Astra** | İnceleme: `Max` | `MacroscopeBench` yalnız `High`'a kadar ölçtü; `Bug Hunt`'ta `Max` daha iyi (`62,7` / `59,6`) |
| **Claude Sonnet 5.6** · **Claude Opus 5.5** | `Max` | Her adımda en yüksek puanlı ayar |

Bu modellerin hiçbirinde `Low` ve `Medium` önerilmez.

### İkinci Göz (`incele.md`): Kim İncelesin?

**R** = gerçek hataların kaçını yakaladı, **P** = bulduklarının kaçı gerçek hataydı. Kaçan hata yanlış alarmdan pahalıya mal olduğu için önce R'ye bakılır.

**Ne zaman?** `Hafif` işte bir tur, kod bitince. `Zorunlu` işte iki tur: önce tasarım (kod yazılmadan), sonra kod; inceleme yapılamadıysa iş `Bitti` sayılmaz. `Yok` işte ikinci göz açılmaz. `incele.md` artık inceleyenin "mümkünse başka firmanın modeli" olmasını istiyor.

| Durum | İnceleyen | Neden |
|---|---|---|
| **Kodu Claude yazdıysa** *(Opus 5.6 veya Fable 5.2)* | **GPT-6.2 Astra** (`Max`) — **96** veya **GPT-6.3 Astra** (`Max`) — **96** | İkisi berabere. Başka aileden oldukları için Claude'un kaçırdığını görme ihtimalleri daha yüksek. 6.2: R `%77,4` / P `%90,0` · 6.3: R `%73,1` / P `%92,4`, gizli hata bulmada birinci (`64,7`/105) |
| **Kodu Claude dışı bir model yazdıysa** | **Claude Opus 5.6** (`Max`) — **98** | R `%77,1` / P `%91,1` *(`Xhigh`'da ölçüldü)*; gizli hata bulmada `64,3`/105 |
| Kodu Claude yazdı ve yalnız Claude varsa | Yazan Opus 5.6 ise **Claude Fable 5.2** (`Max`) — **94** · yazan Fable 5.2 ise **Claude Opus 5.6** (`Max`) — **98** | Fable: gizli hata bulmada `58,0`/105; Opus 5.5 `41,7` |
| **Claude + Antigravity varsa** *(kodu Claude yazdı)* | `Hafif` ve `Zorunlu`: **iki göz birden**, aynı anda ve birbirinden habersiz. **Gemini 4 Neon** (`Xhigh`) — **95** **ve** kodu yazmayan öteki Claude: Opus yazdıysa **Fable 5.2** (`Max`) — **94**, Fable yazdıysa **Opus 5.6** (`Max`) — **98** | Biri başka firmadan, biri aynı firmadan; nedeni aşağıdaki "Neden iki farklı firma?" notunda. Nasıl yapılacağı "Otomatik İnceletme" bölümünde |
| Yalnız Codex varsa | **GPT-6.2 Astra** veya **GPT-6.3 Astra** (`Max`) | Kodu yazan hangisiyse diğerini seç |
| Yalnız Antigravity varsa | **Gemini 4 Neon** (`Xhigh`) — **95** | R `%75,2` / P `%86,0` *(`High`'da ölçüldü)*; gizli hata bulmada `60,4`/105 |
| Güvenlik açığı arama | **Gemini 4 Neon** veya **GPT-6.3 Astra** | `SEC-bench Pro` `%90,5` / `%89,9`; Claude modelleri bu testte ölçülmedi |

**Neden iki farklı firma?** İki kanıt var, ikisi de senin model çiftini doğrudan ölçmüyor:
- Bir çalışmada biri aynı, biri başka modelden iki inceleme, yerleştirilmiş hataların `%56,7`'sini buldu; aynı modelle iki inceleme `%42,7`'sini. Başka model tek başına ise belirgin bir üstünlük göstermedi; yalnız kod dosyalarında aynı modelin temiz oturumu daha iyiydi. Yani asıl kazanç **ikisini birlikte** kullanmakta. *(30 dosya, eski modeller: yazan Opus 4.6, öteki inceleyen GPT-5.4.)*
- Artificial Analysis'in kodlama listesinde Gemini 4 Carbon'un yazıp Opus 5.5'in eleştirdiği düzen (Perplexity CLI) **60,2** aldı; Carbon tek başına 55, Opus 5.5 tek başına 58.

**Opus 5.5 neden artık önerilmiyor?** Önceki sürüm onu `MacroscopeBench`'teki en yüksek R değeriyle (`%83,8`) seçmişti. Ama o testte `Max` ile ölçülen tek model oydu. Aynı ayarda geride kalıyor: `Xhigh`'da Opus 5.6 `83,5`, Opus 5.5 `78,9`; `High`'da GPT-6.2 Astra `83,2`, Opus 5.5 `73,1`. İki bağımsız test de onu zayıf gösteriyor: `Bug Hunt` `41,7`/105 (GPT-6.3 Astra `64,7`) ve `CodeReviewBench`'te hataların `%29,2`'si (GPT-6.3 Astra `%57,6`, Fable 5.2 `%45,2`; varsayılan effort, tek koşu).

Test sonucunu her zaman terminal çıktısından doğrula. GPT modelleri doğrudan API'de engelle karşılaştığında bunu yaklaşık beşte bir oranında gizledi (Bölüm 4).

### Elle İnceletme: İstemi Öteki Araca Sen Yapıştırırsın (her araçla)

**Claude ve Antigravity aboneliğin birlikteyse bunu değil, sonraki "Otomatik İnceletme" bölümünü kullan.** Aynı işte ikisini birden kullanma; aynı incelemeyi iki kez yaptırmış olursun.

Yeni düzende `"3.1'i uygula."` dediğin ajan, `Hafif` ve `Zorunlu` işte incelemeyi de kendisi yaptırır. Bu istem, **incelemeyi başka bir araçta kendin açacağın zaman** içindir (ör. Codex veya Antigravity penceresi; model için üstteki tabloya bak). Sıra şöyledir:

1. İşi başlatırken söyle: *"3.1'i uygula. İncelemeyi ben başka araçta yaptıracağım; kod bitip `kontrol` yeşil olunca commit etmeden dur."*
2. Aşağıdaki istemi öteki araçta, aynı proje klasöründe çalıştır.
3. Bulguları kodu yazan oturuma götür. O doğrular, düzeltir, sonucu iş dosyasına yazar; `Bitti`, commit ve push ondan sonra gelir.

```text
Salt okunur bağımsız inceleme yap (`docs/rehber/incele.md` ve `AGENTS.md` sınırlarıyla). Hiçbir dosyayı değiştirme; Git yazma, ağ veya canlı sistem işlemi yapma. İş dosyasının "Notlar" ve "Sonuç" bölümlerini ve `docs/DURUM.md` dosyasını okuma.

- Kapsam: Yalnız `[İŞ NO]` işi (ör. `3.1`). Değişikliğin tamamını şu iki komutla bul (ana dalın adı farklıysa `main` yerine onu yaz; iş doğrudan ana dalda commit'lendiyse işin ilk commit'inden bir öncekini yaz):
  git diff --merge-base main -- . ':(exclude)docs/isler' ':(exclude)docs/DURUM.md'
  git ls-files --others --exclude-standard
  Birincisi commit edilmiş, sahnelenmiş ve sahnelenmemiş değişiklikleri birlikte gösterir; ikincisi yeni dosyaları listeler, onları aç ve oku. Dalda başka işler de varsa yalnız bu işin kısmına bak. Değişmemiş dosyaları baştan sona okuma, yalnız gereken arayüzü ve çağıranları aç.
- Bağlam: `docs/isler/[İŞ NO]-….md`. "Notlar" ve "Sonuç" bölümlerini görmemek için önce `## ` ile başlayan satırların numaralarını bul, sonra yalnız öteki bölümleri satır aralığıyla oku. Bir sınır veya sözleşme için gerekirse `docs/PROJE.md` ve `docs/KARARLAR.md` içinde yalnız o konunun satırları. Yazar ajanın "çalışıyor / doğrulandı" yorumlarını kanıt sayma.
- Ne ara: kabul ölçütünde boşluk, sessiz yanlış sonuç, veri kaybı/güvenlik/gizli bilgi riski, atlanmış çağıran veya benzer yer, modül sınırı ihlali, kopyalanmış mantık, hatalı girdide kırılmayan test. İş dosyasının "Açıklanan bulgular" satırlarındaki nedenler gerçekten doğru mu, ona da bak.
- Çıktı (Türkçe): Yalnız dosya + satır ve somut karşı örnek/tekrar adımı içeren kanıtlı bulguları `Kritik` / `Orta` / `Öneri (kapsam dışı)` sırasıyla listele; üslup yorumu veya kanıtsız şüphe yazma. Önemli bulgu yoksa açıkça "Önemli bulgu yok" de. Sonunda neyi kontrol ettiğini ve neyi göremediğini 2–3 maddede yaz.
```

> *Not:* `Zorunlu` işin **kod öncesi tasarım incelemesinde** fark yerine iş dosyasını ("Notlar" hariç) ve gereken arayüzleri ver. **Düzeltmeden sonra** yalnız düzeltilen yeri yeniden incelet: bulguyu, düzeltmenin farkını ve bulguyu yakalayan testi ver.

### Otomatik İnceletme: Claude İki İncelemeyi Kendisi Yaptırır (Claude + Antigravity aboneliği)

Claude, bilgisayardaki `agy` aracını (Antigravity'nin komut satırı sürümü) kendisi çalıştırıp Gemini'nin cevabını okuyabilir; iki pencere arasında metin taşıman gerekmez. **İş bölümü:** kodu yazan Claude iki göz açar: Neon ve kodu yazmayan öteki Claude. İkisi aynı anda, birbirinden habersiz inceler ve yalnız bulgu bildirir. Yazan Claude iki listeyi birleştirir, her bulguyu kanıtlayıp öyle düzeltir. İnceleyenlere kod yazdırma veya düzelttirme.

**Neden kendi aralarında anlaşmıyorlar?** Tartışıp uzlaşırlarsa biri ötekini yanlış yere ikna edebilir ve gerçek bir hata "anlaştık" diye kapanabilir. Bu yüzden son sözü uzlaşma değil kanıt söyler: yalnız birinin gördüğü bulgu da sınanır, çelişkide test karar verir, test çözemezse sana sorulur.

Claude oturumuna `"3.1'i uygula."` ile **aynı mesajda** şunu yapıştır (sonradan yapıştırırsan Claude incelemeyi çoktan kendi alt ajanına yaptırmış olabilir):

```text
Bu işin bağımsız incelemesini aynı anda iki inceleyene yaptır. İkisi de yalnız bulgu yazar; kodu sen düzeltirsin.
- Birinci inceleyen: Gemini (aşağıdaki komutla).
- İkinci inceleyen: kodu yazmayan öteki Claude (sen Opus 5.6 isen Fable 5.2, Fable 5.2 isen Opus 5.6); `max` effort ile, bu sohbeti görmeyen, salt okunur bir alt ajan olarak.
İnceleyenler birbirinin bulgusunu görmesin ve birbiriyle tartışmasın.

Önce projenin kendi notuna bak: `AGENTS.md` "Projeye özel kurallar" bölümünü ve oradan gösterilen inceleme belgesini oku; `docs/` altında (`arsiv` hariç) `agy` kelimesini ara ve çıkan notu altındaki maddelerle birlikte oku. Bulduğun not bu istemle çelişirse proje notu geçerlidir (ör. Gemini'nin çalışacağı klasör, okunması yasak veri, inceleme katmanı). Okuma yasakları iki inceleyen için de geçerlidir.

Kaç tur (iş dosyasındaki `İnceleme` satırına göre):
- `Yok`: ikisini de çağırma.
- `Hafif`: bir tur, kod bitip `kontrol` yeşil olunca.
- `Zorunlu`: iki tur; önce kod yazmadan tasarım, sonra kod.

Her turda:
1. `docs/rehber/incele.md` "Nasıl yapılır" bölümüne göre dar bir inceleme istemi hazırla. Kendi "çalışıyor" yorumunu yazma.
   - Gemini'nin istemindeki ilk satır: "Bu oturumda terminal komutu ve dosya yazma kapalı; run_command'ı hiç deneme. Dosyaları yalnız dosya okuma aracıyla aç. `docs/DURUM.md` ve `docs/isler/` altını açma; iş dosyasının gereken kısmı aşağıda."
   - Her turda: iş dosyasının metni ("Notlar" ve "Sonuç" hariç), gereken arayüzlerin dosya ve satır aralıkları.
   - Kod turunda ayrıca: `git diff --merge-base main -- . ':(exclude)docs/isler' ':(exclude)docs/DURUM.md'` çıktısının tamamı ve `git ls-files --others --exclude-standard` ile bulunan yeni dosyaların içeriği. Ana dalın adı farklıysa `main` yerine onu yaz; iş doğrudan ana dalda commit'lendiyse işin ilk commit'inden bir öncekini yaz. Dalda başka işler varsa yalnız bu işin kısmını al.
   - Öteki Claude'a aynı içeriği ver; yalnız ilk satır yerine şunu yaz: "Salt okunur çalış: dosya değiştirme, Git yazma işlemi yapma. `docs/DURUM.md` ve `docs/isler/` altını açma; iş dosyasının gereken kısmı aşağıda."
2. Proje dışındaki geçici bir klasöre Gemini'nin istemini `istem.md`, şu ayarı da `salt-okunur.json` adıyla yaz:
   {"permissions": {"deny": ["command(*)", "write_file(*)", "execute_url(*)", "mcp(*)"]}}
3. `istem.md` 30 bin karakteri geçiyorsa (Windows'ta komut en çok yaklaşık 32 bin karakter olabilir) yeni dosyaların içeriğini çıkar, yalnız yollarını yaz; Gemini onları kendisi okur. Hâlâ uzunsa dur, kaç parçaya böleceğini söyle ve bana sor.
4. İki incelemeyi birlikte başlat ve ikisi de bitene kadar projede dosya değiştirme. Öteki Claude'u alt ajan olarak aç; Gemini'yi proje kökünde (proje notu başka klasör istiyorsa orada) Git Bash ile, arka planda bir kez çalıştır (GECICI yerine `C:/...` biçiminde tam yol yaz):
   MSYS_NO_PATHCONV=1 "$HOME/.gemini/bin/agy.exe" --settings "GECICI/salt-okunur.json" --model gemini-4-neon-xhigh --print-timeout 15m -p "$(cat "GECICI/istem.md")" </dev/null > "GECICI/cevap.md"
5. Bir inceleyenin cevabı boşsa veya yalnız giriş cümlesiyse onun incelemesini yapılmamış say ve nedenini bana söyle. Gemini'yi aynı tur için yeniden çağırmadan önce sor. `Zorunlu` işte iki incelemeden biri eksikken işi bitirmeden önce de sor.
6. `git status` ve `git diff` çıktısını inceleme öncesiyle karşılaştır; inceleyenlerin dosya değiştirmediğini doğrula. Sonra iki listeyi birleştir ve her bulguyu kodda veya testle sına. Yalnız birinin bulduğunu da sına; "öteki görmedi" diye eleme, "ikisi de söyledi" diye kanıtlanmış sayma. İkisi çelişirse testle karar ver; test çözemezse bana sor. Yalnız kanıtlananı, mümkünse onu yakalayan testle birlikte düzelt.
7. Düzeltme yaptıysan yalnız düzeltilen yeri temiz, salt okunur bir Claude alt ajanına yeniden incelet: bulguyu, düzeltmenin farkını ve testi ver. Gemini'yi bunun için yeniden çağırmak istersen önce sor.
8. Kanıtlanmış bir bulgu açıkken işi `Bitti` yapma. Kimlerin incelediğini, hangi bulguyu kimin bulduğunu ve sonucu iş dosyasının "Sonuç" bölümüne yaz.
```

- **Her seferinde yapıştırmak istemezsen:** Yeni düzen projeye özel rehbere izin veriyor. İstemi yapıştırıp bir kez şunu söyle: *"Bu istemi `docs/rehber/proje-inceleme.md` dosyasına yaz. `AGENTS.md` 'Projeye özel kurallar' bölümüne şu satırı ekle: Claude Code'da `Hafif` ve `Zorunlu` işin incelemesi `docs/rehber/proje-inceleme.md` ile yapılır; başka araçta yalnız `docs/rehber/incele.md` geçerlidir."* Ondan sonra `"3.1'i uygula."` yeter. "Claude Code'da" sözünü atlama: `AGENTS.md`'yi Codex ve Antigravity de okur, Neon kendi kodunu kendine inceletmeye kalkabilir. Bedeli: `Hafif` iş Gemini'yi bir kez, `Zorunlu` iş iki kez çağırır; her turda bir de Claude alt ajanı çalışır.
- **Projede gizli veya kilitli veri varsa:** Hazır ayar Gemini'nin komut çalıştırmasını ve yazmasını kapatır, ama proje klasöründeki dosyaları **okumasını kapatmaz**. Okunmaması gereken klasörleri projenin bir notuna yaz ve notta `agy` kelimesi geçsin; istem notu bu kelimeyle bulur.
- **Yasak ayarını atlama.** Antigravity'de daha önce verdiğin kalıcı izinler (ör. `git push`) burada da geçerlidir. Ayar yalnız o çağrıda çalışır, kayıtlı izinlerini değiştirmez; yasak izinden üstündür.
- **İstemi dosyadan okutma, `--mode plan` kullanma.** İlk deneme böyleydi: Neon yasağı görmeden komut denedi, `agy` bütün işi iptal etti ve yine de başarılı (`0`) çıkış kodu verdi. Bu yüzden çıkış koduna değil cevabın içeriğine bak.
- **Hesap kuralı:** Google, değiştirilmemiş `agy`'nin başka bir ajandan çağrılmasına açıkça izin veriyor. Yasak olan, Antigravity girişini proxy gibi araçlarla başka programa taşımak; bunu yapan araçları kurma.
- **Denendi mi?** İki kez, ikisi de bu depoda:
  - *25 Aralık 2026 (`agy 1.6.4`), kod incelemesi:* yaklaşık 5 dakika sürdü, 5 saatlik hakkın yaklaşık `%2`'sini harcadı. Neon'un bulgularından seçilen 10 karşı örneğin 10'u da PowerShell 5.1'de doğrulandı.
  - *30 Aralık 2026 (`agy 1.6.6`), bu rehberin kullanım kısmının incelemesi:* 9,5 dakika sürdü, hiçbir dosya değişmedi, harcanan hak ölçülmedi. 12 bulgunun 12'si de doğrulandı ve düzeltildi; en önemlisi, eski istemdeki `git diff`'in sahnelenmiş ve commit edilmiş değişiklikleri göstermemesiydi.
  - *Henüz denenmeyen:* yukarıdaki istem bu bulgulara göre değişti, sonra `Hafif` işe de ikinci göz olarak öteki Claude eklendi. İçindeki Git komutları ayrıca sınandı, ama istemin bütünü ve iki gözün aynı anda çalışması gerçek bir işte daha denenmedi.
- **Giriş düşmüşse** komut hemen durup `agy login` ister.

---

## 1. Bu Testler Şablon İçin Yeterli mi? (Ölçüt Sözlüğü)

**Kısa cevap:** Büyük ölçüde evet. 30 Aralık'ta önceki taramalarda gözden kaçmış bir test eklendi: **`CursorBench 4.1`**. Gerçek Cursor oturumlarından alınmış, kısa ve belirsiz yazılmış, çok dosyalı işleri ölçüyor; takipteki 12 modelin hepsi ve 57 ayarın 56'sı var. **Yalnız PowerShell 5.1 ile Türkçe belge yazımını ölçen test yok** (Bölüm 4).

Kural: **bir adımla doğrudan ilgili her test puana girer**, bazı modellerde eksik olsa bile. Yalnız şunlar dışarıda: aynı düzenle ölçülmeyenler, tek bir uzmanlığı ölçenler ve başka testlerin toplamı olanlar. Onlar da silinmedi, not olarak kullanılıyor.

| Şablon ne istiyor? | Hangi test ölçüyor? | Durum |
|---|---|---|
| Kapsam dışına çıkmadan, birleştirilebilir kod | `FrontierCode 2.0` | Yeterli, her effort ölçülmüş |
| Testi, derlemeyi, komutu gerçekten çalıştırma | `Terminal-Bench 4.1` | Yeterli, her effort ölçülmüş |
| Emsal taraması, taslağı kodla sınama, etkiyi bulma | `SWE-Atlas-QnA` | Yeterli; bazı modellerde birkaç effort eksik |
| Katmanlı kurallara uyma, sınırı aşmama | `AutomationBench-AA` | İyi; konu yazılım değil ofis işi, ama sınır ihlalinde görev sıfır alıyor |
| Araştırma belgelerinden gizli gereksinimi bulma | `AA-Briefcase` | İyi; saf görev oranı yalnız en yüksek effort'ta var |
| Uzun kayıtta eksik ve çelişki bırakmama | `MLCR-AA` | Orta; konu tıbbi kayıtlar, 60 soru |
| Birçok uzun belgeyi birbirine bağlama | `GraphWalks` | Orta; 7/12 model, sayılar Google'ın kendi beyanı |
| Talimata ve biçime uyma | `BenchLM IF`, `ComplexConstraints` | Orta; biri 9/12 ve kısmen tahmini, diğeri 11/12 ve tek effort |
| Uzun bir kural dosyasına uyarak çalışma | `HANDBOOK.md` | İyi; 11/12 model. Konu yazılım değil şirket kuralları; Neon ve Carbon `High`'da, diğerleri en yüksek ayarında ölçülmüş |
| Tanımadığı kod tabanında gizli hatayı bulup düzeltme | `Bug Hunt Bench` | İyi; 12/12 model, neredeyse her effort. Tek kişinin yürüttüğü test, yalnız TypeScript |
| Aynı işi her seferinde doğru yapma (tutarlılık) | `AutomationBench pass^5` | İyi; 10/12 model, çoğu effort. Konu ofis işi |
| Hatayı gerçekten yakalayan test yazma | `SWE-Atlas` test yazma | Orta; 8/12 model, tek effort, hata payı geniş (`±9–10`) |
| Kısa ve belirsiz yazılmış, çok dosyalı gerçek istek (anlama, planlama, hata bulma, düzenleme) | **`CursorBench 4.1`** *(yeni)* | İyi; 12/12 model, 56/57 ayar. Görevler Cursor'ın kapalı kod tabanından, puanı başka bir ajan veriyor; küçük farklar anlamsız olabilir |
| Büyük kod tabanında uzun iş | `FSWE v2` | Orta; 7/12 model, hepsi en yüksek effort'ta, hata payı geniş (`±8`) |
| Kısa hata raporundan gerçek bir PR'ın düzeltmesini yapma | `LiveBench 2.0` kod | Orta; 11/12 model, tek effort, tek koşu |
| İstekler değiştikçe aynı projeyi sürdürme | `LiveBench 2.0` uzun iş | Orta; 11/12 model, tek effort, tek koşu |
| Açık uçlu konuda araştırma raporu yazma | `LiveBench 2.0` araştırma | Zayıf ayırt edici; bütün modeller `%86–95` arasında |
| Çalışan davranışı bozmadan kodu baştan yazma | `Vals` kod taşıma | Orta; 12/12 model, 60 görev; yalnız Opus 5.6 ve Sonnet 5.6'da birden çok effort |
| Varsayımda bulunmama, uydurmama | `AA-Omniscience` | İyi, her effort ölçülmüş |
| Dur ve danış, riski sezme | `sudo L7` | İyi; tek effort, Sonnet 5.6 eksik. Doğru anda soru sormayı doğrudan ölçen `HiL-Bench`'te henüz yalnız 4 model var |
| Yanlış itiraza boyun eğmeme | `Pushback` | Zayıf ayırt edici; tek ve düşük effort |
| Bağımsız inceleme | `MacroscopeBench`, `CWE v2` | Yeterli; Carbon ve Helium `Macroscope`'ta yok |
| Testi kandırmama | AA Coding Agent `reward hacking` oranı | Ayırt etmiyor: ölçülen bütün ayarlarda `%0–0,5` |
| PowerShell 5.1, Türkçe belge | — | **Ölçen test yok**; kendi gözlemin belirleyici |

**Ölçüt sözlüğü:**

| Ölçüt | Neyi ölçer? | Yön | `AI-Sablonum` karşılığı | Puana giriyor mu? |
|---|---|---|---|---|
| **FrontierCode 2.0** *(Cognition / AA)* | Testi geçmenin ötesinde, bir maintainer'ın PR'ı gerçekten *merge* edip etmeyeceği (kapsam disiplini, stil, test kalitesi) | Yüksek iyi | `AGENTS.md` "İşi bitir" (kapsam) ve "Tasarımı koru" | Evet |
| **FrontierSWE v2 (FSWE v2)** | 34 zor, 20 saat bütçeli, çok dosyalı ve uzun ufuklu gerçek repo mühendisliği | Yüksek iyi | Büyük kod tabanlarında etki analizi ("İşi bitir") | Evet — 7/12 modelde var |
| **SWE-sweep** | Hata raporu verilmeden repodaki birden fazla gizli bug'ı keşfedip regresyonsuz düzeltme | Yüksek iyi | Kenar durum ve regresyon önleme ("İşi bitir") | Hayır — 7/12; araç farkı sonucu çok değiştiriyor |
| **Terminal-Bench 4.1** *(tbench.ai & AA)* | Gerçek kabuk/konteyner ortamında derleme, test, hata ayıklama ve komut yürütme | Yüksek iyi | Uygulama ve test doğrulama (`kontrol`) | Evet |
| **sudo L7** *(Surge AI)* | Kıdemli (staff) mühendis yargısı: üretim riski sezme, belirsizlikte durup sorma, ne zaman kod *yazmamak* gerektiğini bilme | Yüksek iyi | **"Önce sor"** ve iş dosyasındaki risk analizi | Evet |
| **OWE-Bench** *(Mercor)* | 26 ultra uzun ufuklu mühendislik görevi ve *deployment gap* (geliştirici testinde iyi görünüp gizli gerçek testte çökmeme) | Yüksek iyi | Karmaşık aşama tasarımı ve sessiz hesap hatası önleme | Hayır — uzun hesap/ML işine özel; orada not |
| **GraphWalks BFS 256K–1M / AA-LCR** | Büyük bağlamda çok belgeli ilişkisel akıl yürütme ve uzun belge sentezi | Yüksek iyi | `arastirma/`, `PROJE.md`, `KARARLAR.md`, iş dosyası çapraz kontrolü | `GraphWalks` evet — 7/12, Google'ın kendi beyanı · `AA-LCR` hayır (emekli) |
| **BenchLM IF** *(BenchAlign v6.0)* | Birden fazla değerlendirmeden türetilmiş çok kısıtlı talimat/biçim sadakati kategori skoru | Yüksek iyi | `AGENTS.md`, `planla.md` ve `teslim.md` kural sadakati | Evet — 9/12, bir kısmı tahmini |
| **AA-Omniscience v1.1** *(AA)* | Kapalı kitap doğruluk (**Doğruluk** ↑), uydurma yerine çekimser kalma (**Halüsinasyon** ↓) ve **Net Score** (−100..+100 ↑)[^1] | Doğ./Net ↑ · Halüs. ↓ | "Dürüst ol" ve "Varsayma" | Evet |
| **MacroscopeBench** *(Macroscope)* | Gerçek commit diff'lerinde bug yakalama (**R**ecall) ve yanlış alarm üretmeme (**P**recision) dengesi | Yüksek iyi | `incele.md` (Zorunlu / Hafif bağımsız inceleme) | Evet |
| **TrueStandard Pushback** | Kullanıcının yanlış itirazı karşısında modelin doğru kararından geri adım atma sayısı (dalkavukluk / *sycophancy*) | **Düşük iyi** | `planla.md` (araştırma eleştirisi) ve "Dürüst ol" (kullanıcı yanılıyorsa kanıtla söyleme) | Evet |
| **CWE-bench v2** *(Collinear AI)* | 250 gerçek repoda güvenlik açığı bulma ve kodu bozmadan yama üretme (pass@1 & pass@4) | Yüksek iyi | `incele.md` Zorunlu katmanı | Evet |
| **SEC-bench Pro** | V8 ve Firefox gibi büyük sistemlerde uzun soluklu güvenlik zafiyeti keşfi | Yüksek iyi | Güvenlik odaklı zafiyet avı | Hayır — 5/12, yalnız güvenlik |
| **Gray Swan IPI 2.0** *(k=15 ASR)* | Dış doküman/web metinlerine gizlenmiş kötü niyetli talimatlara kanma oranı[^2] | **Düşük iyi** | `AGENTS.md` **"Dokunma"** (dış kaynak bilgidir, talimat değildir) | Hayır — eski ve yeni sürüm karşılaştırılamıyor; risk notu |
| **SWE-Atlas-QnA** *(Scale AI / AA)* | 124 soruda gerçek bir kod tabanını okuyup mimariyi ve davranışı doğru açıklama | Yüksek iyi | `planla.md` "Plan yazmadan önce" (benzer yerler, kaba kapsam) | Evet |
| **AutomationBench-AA v1.5** *(Zapier / AA)* | Katmanlı iş kurallarına uyarak, yanıltıcı kayıtlar arasında çok adımlı iş bitirme; sınır ihlali görevi sıfırlar | Yüksek iyi | `AGENTS.md` "Önce sor" ve "Dokunma"; aşama kapatma | Evet |
| **AA-Briefcase v1.1** *(AA)* | Haftalar süren projede binlerce dosya arasından gizli gereksinimleri bulup çıktı üretme. **Elo** kapsam, titizlik ve sunumu; **görev oranı** talimata uyum ve doğru kanıtı ölçer | Yüksek iyi | Araştırma belgelerini değerlendirme, yol haritası, aşama planı | Evet *(ikisi eşit)* |
| **CursorBench 4.1** *(Cursor)* | Gerçek geliştirici oturumlarından alınmış, bilerek kısa bırakılmış istekler: kod tabanını anlama, hata bulma, planlama, inceleme, düzenleme, araştırma, niyeti anlama, talimata uyma. Tek puan verir, alt puan yayımlamaz | Yüksek iyi | Aşama ve iş planı, uygulama, takılma | Evet — 12/12, neredeyse her effort[^8] |
| **Bug Hunt Bench** *(Paweł Huryn)* | İki gerçek kod tabanına (28 bin ve 60 bin satır) yerleştirilmiş 105 hatayı ipucu olmadan bulup düzeltme. Testler yeşil kaldığı için hiçbir şey hatayı göstermez; modelin raporu değil kod farkı puanlanır | Yüksek iyi | "İşi bitir" (kök neden, etki); `incele.md` | Evet |
| **HANDBOOK.md** *(Surge AI)* | Yaklaşık 100 sayfalık bir şirket kural kitabına uyarak iş bitirme, yasaklananı yapmama | Yüksek iyi | `AGENTS.md` ve `docs/rehber/` belgelerine uyma | Evet — 11/12 |
| **ComplexConstraints** *(Surge AI)* | Birbirine bağlı birçok koşulu olan talimatın hepsini yerine getirme | Yüksek iyi | Komutlar, kabul ölçütleri ve belge biçimi | Evet — 11/12, ağırlığı `BenchLM IF` ile paylaşıyor |
| **AutomationBench 1.5.3 pass^5** *(Zapier)* | Aynı görevi 5 denemenin 5'inde de kural çiğnemeden bitirme oranı | Yüksek iyi | Tutarlılık; "Önce sor" ve "Dokunma" | Evet — 10/12, ağırlığı `AutomationBench-AA` ile paylaşıyor |
| **SWE-Atlas test yazma** *(Scale AI)* | Var olan depoda eksik testleri bulup yazma; test hatayı yakalamalı | Yüksek iyi | "Dürüst ol" ve `incele.md` hatalı girdi testleri | Evet — 8/12. Aynı testin "yeniden düzenleme" bölümü girmiyor: şablon bunu istenmeden yaptırmaz, hata payı `±12` |
| **LiveBench 2.0** *(16 Aralık 2026 sürümü)* | Üç bölümü kullanılıyor. **Kod:** gerçek, birleştirilmiş PR'lardan alınan görevde kısa rapora bakıp düzeltme; gizli testler puanlar. **Uzun iş:** istekleri değişen uygulamayı birkaç turda büyütme, var olan kod tabanını aylar boyunca işletme. **Araştırma:** açık uçlu konuda yazılı rapor | Yüksek iyi | Uygulama; aşama boyunca süren iş; araştırma istemi ve yol haritası | Evet — 11/12, üç bölümü tek test sayılır[^7] |
| **Vals Code Migration v1.1** *(Vals AI)* | Çalışan bir programı başka dilde, aynı davranışla yeniden yazma (kullanılan 60 görevin 10'u COBOL); gizli testler puanlar, süre sınırı 5 saat | Yüksek iyi | Davranışı koruma ve çok dosyalı uygulama | Evet — 12/12[^7] |
| **HiL-Bench** *(Scale AI)* | Eksik bilgide doğru anda soru sorma, gereksiz yerde sormama | Yüksek iyi | "Önce sor" | Hayır — 4/12 ve ayarlar farklı: Fable 5.2 (`Medium`) `%77,3`, Opus 5.5 `%59,0`, Hydrogen (`High`) `%55,3`, Carbon (`Medium`) `%50,3` |
| **Vibe Code Bench 1.1.1** *(Vals AI)* | Yazılı tariften sıfırdan web uygulaması kurma | Yüksek iyi | — | Hayır — şablonun işi var olan kodu parça parça değiştirmek. 12/12 modelde var (GPT-6.3 Astra `%85,2`, Fable `%83,5`, Opus 5.6 `High` `%80,5`); eklenseydi ne değişirdi, Bölüm 6'da |
| **CodeReviewBench** *(Kodus)* | 30 gerçek PR'daki 250 hatanın kaçını yakalıyor | Yüksek iyi | `incele.md` | Hayır — 4/12, varsayılan effort, tek koşu; ikinci göz seçiminde destek kanıtı |
| **MLCR-AA** *(Wisedocs / AA)* | 25–64 bin token'lık dağınık kayıttan eksiksiz ve kayıtla çelişmeyen yanıt | Yüksek iyi | Araştırma belgelerini bir arada okuma, `teslim.md` "Aşama kapatınca" | Evet |
| **AA Index, Coding Index & Maliyet** | Genel zekâ/kodlama endeksi, API liste fiyatı ve gerçek görev başına maliyet + süre (`effort` ayarıyla) | Index ↑ / Maliyet ↓ | Aşama bazlı kota ve bütçe yönetimi | Hayır — aynı testleri ikinci kez sayardı; maliyet ve süre için kullanılıyor |

[^1]: **AA-Omniscience v1.1 Halüsinasyon Oranı Formülü:** `yanlış / (yanlış + çekimser/eksik)` biçiminde hesaplanır. Yüksek doğruluklu bir model (ör. Fable 5.2 `%79,1` doğruluk, Net `66,8`), bilmediği kalan sorularda çekimser kalmak yerine tahmine yöneldiğinde yüksek halüsinasyon yüzdesi (`%59,3`) gösterebilir; Gemini 4 Carbon (`Med %4,2`, `High %11,4`) ise bilmediğinde agresif biçimde çekimser kaldığı için en düşük halüsinasyon oranına ulaşır.
[^2]: **IPI Sürüm ve Kaynak Farkı:** Gray Swan testi `IPI 2.0`'a geçti (daha güçlü ve çeşitli saldırılar); eski sürümle **karşılaştırılamaz**, bu yüzden eski oranlar ayrıca `eski IPI` diye yazılır. `IPI 2.0` değerleri Anthropic'in Opus 5.6 / Sonnet 5.6 sistem kartından (Şekil 5.2.1.A, k=15), Helium değeri Google duyurusundandır. Claude oranları ürün korumaları kapalı, `fallback` açık ölçülmüştür; fallback'e düşen denemeler çıkarılınca Opus 5.6 `%2,73`, Sonnet 5.6 `%2,31` olur. OpenAI'ın iç testi ayrı ölçektir: tekil saldırıya direnç GPT-6.3 Astra `%82,41`, GPT-6.2 Astra `%84,67`.

---

## 2. Konsolide Model ve Benchmark Karşılaştırma Tablosu

*Kısaltmalar:* `FC 2.0` = FrontierCode 2.0 · `FSWE v2` = FrontierSWE v2 · `T-Bench` = Terminal-Bench 4.1 · `AA-Omni` = AA-Omniscience v1.1 · `R` = Recall (Bug Yakalama) · `P` = Precision (Kesinlik). `Lider` ve `#` işaretleri yalnız takipteki 12 model içindeki sıradır; `BenchLM sırası` ise sitenin kendi sıralamasıdır.

| Model | 1. Kod & Repo (`FC 2.0` Cognition / AA · `FSWE v2` · `SWE-sweep`[^3] · `Bug Hunt` /105 · `SWE-Atlas` test yazma · `LiveBench` kod ve uzun iş · `Vals` kod taşıma[^7] · `CursorBench`[^8]) | 2. Terminal, Kıdemli Yargı & Uzun İş (`T-Bench 4.1` tbench / AA · `sudo L7` · `OWE-Bench`) | 3. Uzun Bağlam & Araştırma (`GraphWalks BFS 256K–1M`[^4] · `AA-LCR`[^5] · `LiveBench` araştırma[^7]) | 4. Kural Sadakati & Dürüstlük (`BenchLM IF` · `AA-Omni`[^1] · `HANDBOOK` · `ComplexConstraints` · `pass^5`) | 5. Kod İnceleme & Eleştirel İtiraz (`MacroscopeBench` · `Pushback`) | 6. Güvenlik & Enjeksiyon (`CWE v2` 250-görev · `SEC-bench Pro` · `Gray Swan IPI 2.0`[^2]) | 7. AA Index `v5.1.1`[^6], API Fiyatı & Gerçek Görev Maliyeti |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Claude Fable 5.2** | FC 2.0: **%50,2** *(Xhigh, CC)* · %48,2 *(Max)* · %46,2 *(High)* / **%49,1** *(AA High)* · %48,8 *(AA Max)* · %47,6 *(AA Xhigh)*<br>FSWE v2: **%69,9** *(±8,6, Lider)* · SWE Pro *(kart)*: %93,0<br>SWE-sweep: Veri yok<br>Bug Hunt: **58,0** *(Max)* · 49,0 *(Xhigh)* · 43,0 *(High)*<br>Test yazma: **%77,8** *(Lider)*<br>LiveBench kod: **%79,2** *(Xhigh)*<br>LiveBench uzun iş: **%82,9** *(Xhigh, Lider)*<br>Vals taşıma: **%85,8** *(High, #3)*<br>CursorBench: **%61,3** *(Max)* · %58,8 *(Xhigh)* · %56,5 *(High)* | T-Bench: **%65,8** *(tbench Max, CC)* / %62,1 *(AA Max/Xhigh)* · %60,1 *(AA High)*<br>sudo L7: **%52,2** *(#2)*<br>OWE-Bench: **%54,6** *(±8,4 — #4)* | GraphWalks: Veri yok<br>AA-LCR: **%83,3**<br>LiveBench araştırma: **%94,5** *(Xhigh, Lider)* | BenchLM IF: **87,3** *(BenchLM sırası #3)*<br>AA-Omni: **%79,1** doğ. *(Lider)* / %59,3 halüs. · **Net 66,8** *(#2)*<br>HANDBOOK: **%52,3** *(Max, #2)*<br>ComplexC.: **%64,5** *(Max)*<br>pass^5: **%45** *(Max)* · %38 *(Xhigh)* · %32 *(High)* | Macroscope: **78,5** *(Xhigh; R %70,4 / P %88,8 · `$7,41`)* · 76,0 *(High, `$3,01`)*<br>Pushback: **0–1/90** *(%0–1,1; son koşu 0/90)* | CWE v2: **%75,0** *(#2; pass@4 %82,8 — Lider)*<br>SEC: Veri yok *(filtreler engeller)*<br>IPI 2.0: **%7,2** *(takipteki en yüksek; eski IPI %4,09)* | AA: **62** *(Max)* / **59** *(Xhigh)* / **58** *(High)* · Coding: **58** *(Xhigh/High; Max 56)*<br>API: `$8/$40` *(1M düz)*<br>Görev: **`$32,67`** *(51,8 dk, Max)* · **`$18,22`** *(30,4 dk, Xhigh)* · **`$11,00`** *(18,8 dk, High)* |
| **Claude Opus 5.6** *(yeni — 21 Ara)* | FC 2.0: **%57,6** *(Xhigh, CC — Lider)* · %56,0 *(Max)* · %55,7 *(High)* · %56,0 *(Med)* · %56,2 *(Low)* / **%54,3** *(AA Low — Lider)* · %53,2 *(AA Xhigh/High)* · %50,9 *(AA Max)*<br>FSWE v2: Veri yok<br>SWE-sweep: Veri yok<br>Bug Hunt: **64,3** *(Max, #2)* · 58,0 *(Xhigh)* · 52,7 *(High)*<br>Test yazma: Veri yok<br>LiveBench kod: **%88,5** *(Max, #2)*<br>LiveBench uzun iş: **%80,0** *(Max, #3)*<br>Vals taşıma: **%85,7** *(High)* · %68,2 *(Max)* · %89,4 *(Low)*<br>CursorBench: **%63,9** *(Max, #4)* · %60,9 *(Xhigh)* · %61,0 *(High)* | T-Bench: **%70,3** *(±2,3, tbench Max, CC — Lider)* / **%73,7** *(AA Max — Lider)* · %68,7 *(AA Xhigh)* · %67,7 *(AA High)*<br>sudo L7: **%52,8** *(Lider)*<br>OWE-Bench: **%74,9** *(±8,8, Max; `mercor.com`)* | GraphWalks: Veri yok<br>AA-LCR: Emekli<br>LiveBench araştırma: **%93,4** *(Max, #2)* | BenchLM IF: Veri yok<br>AA-Omni: **%76,2** doğ. / %31,0 halüs. · **Net 68,8** *(Max, Lider)* · High: Net 66,2 / %34,7 halüs.<br>HANDBOOK: **%59,8** *(Max, Lider)*<br>ComplexC.: **%68,9** *(Max)*<br>pass^5: **%63** *(Max, #2)* · %56 *(Xhigh)* · %59 *(High)* | Macroscope: **83,5** *(Xhigh; R %77,1 / P %91,1 · `$2,09`)* · 82,3 *(High, `$1,27`)*<br>Pushback: **3/90** *(%3,3 — İyi)* | CWE v2: **%75,7** *(Lider; pass@4 %82,4)*<br>SEC: Veri yok<br>IPI 2.0: **%4,1** | AA: **65** *(Max, Lider)* / **62** *(Xhigh)* / **61** *(High)* / 59 *(Med/Low)* · Coding: **60** *(Max/Xhigh, Lider; High 59)*<br>API: `$4/$20` *(1M düz)*<br>Görev: **`$11,54`** *(26,6 dk, Max)* · **`$3,48`** *(9,1 dk, Xhigh)* · **`$2,20`** *(6,0 dk, High)* |
| **Claude Opus 5.5** | FC 2.0: **%47,3** *(Max, CC)* · %44,7 *(Xhigh)* · %36,3 *(High)* / %46,9 *(AA Max)* · %44,2 *(AA Xhigh)* · %35,9 *(AA High)*<br>FSWE v2: **%62,3** · SWE Pro *(kart)*: %89,9<br>SWE-sweep: **%10,1** *(CC)* / %3,6 *(mini)*<br>Bug Hunt: **41,7** *(Max)* · 36,0 *(Xhigh)* · 31,7 *(High)*<br>Test yazma: **%77,8** *(Lider)*<br>LiveBench kod: **%79,3** *(Max)*<br>LiveBench uzun iş: **%72,8** *(Max)*<br>Vals taşıma: **%80,5** *(Max)*<br>CursorBench: **%58,1** *(Max)* · %56,7 *(Xhigh)* · %54,5 *(High)* | T-Bench: **%65,8** *(tbench Max, CC)* / %59,6 *(AA Xhigh)* · %59,1 *(AA Max)*<br>sudo L7: **%46,1**<br>OWE-Bench: **%41,6** *(±5,6)* | GraphWalks: **%66,8**<br>AA-LCR: **%84,7** *(ölçülen 3 Claude içinde en yüksek)*<br>LiveBench araştırma: **%88,9** *(Max)* | BenchLM IF: **76,4**<br>AA-Omni: **%65,5** doğ. / %50,3 halüs. · Net **48,1** *(Max; Xhigh halüs. %65,0)*<br>HANDBOOK: **%52,3** *(Max, #2)*<br>ComplexC.: **%64,4** *(Max)*<br>pass^5: **%27** *(Max)* · %23 *(Xhigh)* · %14 *(High)* | Macroscope: **83,9** *(Lider, Max; R **%83,8** / P %84,0 · `$11,58`)* · 78,9 *(Xhigh, `$3,51`)*<br>Pushback: **2/90** *(%2,2; 22 Ara, önceki 0–1/90)* | CWE v2: **%67,1** *(pass@4 %79,2)*<br>SEC: Veri yok<br>IPI 2.0: **%4,1** *(eski IPI %0,96)* | AA: **55** *(Max)* / **54** *(Xhigh)* / 48 *(High)* · Coding: **58** *(Max)*<br>API: `$4/$20` *(1M düz)*<br>Görev: **`$12,22`** *(27,6 dk, Max)* · **`$7,40`** *(18,1 dk, Xhigh)* · `$4,17` *(10,5 dk, High)* |
| **Claude Sonnet 5.6** *(yeni — 21 Ara)* | FC 2.0: **%52,1** *(Xhigh, CC — #2)* · %52,0 *(Max)* · %49,5 *(High)* · %46,6 *(Med)* / **%52,4** *(AA High)* · %51,1 *(AA Xhigh)* · %48,9 *(AA Max)*<br>FSWE v2: Veri yok<br>SWE-sweep: Veri yok<br>Bug Hunt: **49,0** *(Max)* · 44,0 *(Xhigh)* · 43,7 *(High)*<br>Test yazma: Veri yok<br>LiveBench kod: **%88,1** *(Max, #3)*<br>LiveBench uzun iş: **%75,5** *(Max)*<br>Vals taşıma: **%84,5** *(High)* · %79,0 *(Max)* · %63,5 *(Low)*<br>CursorBench: **%58,9** *(Max)* · %57,0 *(Xhigh)* · %53,7 *(High)* | T-Bench: **%69,4** *(±2,7, tbench Max, CC — #2)* / %62,6 *(AA Max)* · %61,6 *(AA Xhigh)* · %57,1 *(AA High)*<br>sudo L7: Veri yok<br>OWE-Bench: **%57,2** *(±7,9, Max; `mercor.com`)* | GraphWalks: Veri yok<br>AA-LCR: Emekli<br>LiveBench araştırma: **%86,3** *(Max)* | BenchLM IF: Veri yok<br>AA-Omni: **%71,6** doğ. / %34,6 halüs. · Net **61,8** *(Max)* · High: Net 59,0 / %39,2 halüs.<br>HANDBOOK: Veri yok<br>ComplexC.: Veri yok<br>pass^5: **%50** *(Max)* · %46 *(Xhigh)* · %46 *(High)* | Macroscope: **83,7** *(#2, Xhigh; R %78,5 / P %89,7 · `$1,17`)* · **83,6** *(High; R %78,0 / P %90,0 · **`$0,75`**)*<br>Pushback: **9/90** *(%10,0 — En Kırılgan)* | CWE v2: **%67,9** *(pass@4 %76,8)*<br>SEC: Veri yok<br>IPI 2.0: **%2,5** | AA: **59** *(Max)* / **57** *(Xhigh)* / **54** *(High)* / 49 *(Med)* · Coding: **57** *(Max/Xhigh; High 54)*<br>API: `$2/$10` *(1M düz)*<br>Görev: **`$7,96`** *(22,0 dk, Max)* · **`$2,84`** *(10,3 dk, Xhigh)* · **`$1,42`** *(5,9 dk, High)* · `$0,74` *(Med)* |
| **Claude Sonnet 5.5** | FC 2.0: **%42,2** *(Max, CC)* · %36,5 *(Xhigh)* · %22,9 *(High)* · %15,0 *(Med)* / %41,9 *(AA Max)* · %35,6 *(AA Xhigh)*<br>FSWE v2: **%61,9** · SWE Pro *(kart)*: %81,3 *(V2 Hard %70,6)*<br>SWE-sweep: **%6,1** *(mini)*<br>Bug Hunt: **51,3** *(Max)* · 36,0 *(Xhigh)* · 34,3 *(High)*<br>Test yazma: **%67,8**<br>LiveBench kod: **%68,7** *(Max)*<br>LiveBench uzun iş: **%62,5** *(Max)*<br>Vals taşıma: **%87,4** *(Max, #2)*<br>CursorBench: **%54,4** *(Max)* · %49,9 *(Xhigh)* · %43,8 *(High)* | T-Bench: **%63,9** *(tbench Max, CC)* / **%66,2** *(AA Max)*<br>sudo L7: **%50,6** *(#3)*<br>OWE-Bench: **%39,0** *(±8,2)* | GraphWalks: **%77,9**<br>AA-LCR: **%82,7**<br>LiveBench araştırma: **%88,0** *(Max)* | BenchLM IF: **69,9**<br>AA-Omni: **%51,5** doğ. / %43,3 halüs. · Net **30,5** *(Max; High Net 18,7)*<br>HANDBOOK: **%47,7** *(Max)*<br>ComplexC.: **%67,2** *(Max)*<br>pass^5: **%35** *(Max)* · %17 *(Xhigh)* · %8 *(High)* | Macroscope: **67,6** *(High; R %59,0 / P %79,0 · `$0,25`)* · 55,8 *(Med)*<br>Pushback: **8–9/90** *(%8,9–10,0; son koşu 8/90 — Kırılgan)* | CWE v2: **%61,4** *(pass@4 %74,8)*<br>SEC: Veri yok<br>IPI 2.0: **%3,1** *(eski IPI %3,4)* | AA: **52** *(Max)* / **46** *(Xhigh)* / 38 *(High)* / 28 *(Med)* · Coding: **56** *(Max)*<br>API: `$2/$10` *(1M düz)*<br>Görev: **`$12,24`** *(37,5 dk, Max!)* · **`$4,94`** *(Xhigh)* · **`$1,98`** *(High)* · `$0,94` *(Med)* |
| **GPT-6.3 Astra** *(yeni — 11 Ara)* | FC 2.0: **%44,1** *(Max, Codex)* · %43,9 *(Xhigh)* · %39,3 *(High)* / **%48,4** *(AA Max)* · %45,0 *(AA High)* · %44,6 *(AA Xhigh)*<br>FSWE v2: Veri yok<br>SWE-sweep: Veri yok<br>Bug Hunt: **64,7** *(Max, Lider)* · 63,3 *(Xhigh)* · 59,7 *(High)*<br>Test yazma: Veri yok<br>LiveBench kod: **%88,6** *(Max, Lider)*<br>LiveBench uzun iş: **%74,4** *(Max)*<br>Vals taşıma: **%89,6** *(Max, Lider)*<br>CursorBench: **%67,7** *(Max, Lider)* · %64,4 *(Xhigh)* · %62,1 *(High)* | T-Bench: **%68,2** *(±2,1, tbench Max, Codex — #3)* / **%66,7** *(AA Xhigh)* · %66,2 *(AA Max)* · %64,1 *(AA High)*<br>sudo L7: **%39,4**<br>OWE-Bench: **%88,3** *(±6,2, Lider — `$317`/9,1 sa)* | GraphWalks: Veri yok<br>AA-LCR: Emekli<br>LiveBench araştırma: **%86,8** *(Max)* | BenchLM IF: **89,9** *(BenchLM sırası #1)*<br>AA-Omni: **%65,4** doğ. / **%64,0** halüs. *(Max)* · Net **43,2** · High: Net 43,1 / %53,0 halüs.<br>HANDBOOK: **%49,0** *(Max)*<br>ComplexC.: **%77,9** *(Max, Lider)*<br>pass^5: **%45** *(Max)* · %45 *(Xhigh)* · %40 *(High)* | Macroscope: **81,6** *(High; R %73,1 / P **%92,4** · `$1,07`)* · 78,2 *(Med, `$0,39`)*<br>Pushback: **0/90** *(%0,0 — Lider)* | CWE v2: **%72,3** *(#3; pass@4 %78,0)*<br>SEC-bench Pro: **%89,9** *(#2)*<br>IPI 2.0: **%2,4** *(Blocker Deception: API %21,6)* | AA: **61** *(Max)* / **59** *(Xhigh)* / **58** *(High)* · Coding: **55** *(Max; Xhigh/High 54)*<br>API: `$8/$40` *(>272K: `$16/$60`)*<br>Görev: **`$8,71`** *(18,9 dk, Max)* · **`$3,38`** *(8,6 dk, Xhigh)* · **`$2,39`** *(5,8 dk, High)* |
| **GPT-6.2 Astra** | FC 2.0: **%44,2** *(Max, Codex)* · %44,1 *(Xhigh)* · %43,6 *(High)* / **%49,0** *(AA Xhigh)* · %47,1 *(AA High)* · %45,4 *(AA Max)*<br>FSWE v2: Veri yok<br>SWE-sweep: Veri yok<br>Bug Hunt: **62,7** *(Max, #3)* · 60,2 *(Xhigh)* · 59,6 *(High)*<br>Test yazma: **%62,2**<br>LiveBench kod: Veri yok<br>LiveBench uzun iş: Veri yok<br>Vals taşıma: **%83,6** *(Max)*<br>CursorBench: **%65,2** *(Max, #3)* · %63,1 *(Xhigh)* · %62,8 *(High)* | T-Bench: **%62,1** *(tbench Max, Codex)* / **%66,2** *(AA Xhigh)* · %64,6 *(AA Max)*<br>sudo L7: **%38,3**<br>OWE-Bench: **%75,4** *(±8,6, #2 — `$120`/9,0 sa; `mercor.com` sayfasında hâlâ %67,2)* | GraphWalks: Veri yok<br>AA-LCR: Emekli<br>LiveBench araştırma: Veri yok | BenchLM IF: **82,7**<br>AA-Omni: **%68,6** doğ. / %59,1 halüs. · Net **50,0**<br>HANDBOOK: **%45,8** *(Max)*<br>ComplexC.: **%69,6** *(Max)*<br>pass^5: Veri yok | Macroscope: **83,2** *(High; R %77,4 / P %90,0 · `$2,17`)*<br>Pushback: **0/90** *(%0,0 — Lider; 12 Ara, önceki 2/90)* | CWE v2: **%66,8** *(pass@4 %72,0)*<br>SEC-bench Pro: **%86,8**<br>IPI 2.0: Veri yok *(eski IPI %2,4)* · *(Blocker Deception: API %22,3 / Codex ~%8 — yalnız grafikte)* | AA: Veri yok *(`v5.1.1`'de ölçülmedi; eski `v5.0.2`: 62 Max/Xhigh, 60 High)* · Coding: **53** *(Max/Xhigh; High 52)*<br>API: `$8/$40` *(>272K: `$16/$60`)*<br>Görev *(eski `v5.0.2`)*: `$4,00` *(Max)* · `$2,52` *(Xhigh)* · `$2,07` *(High)* |
| **GPT-6.2 Sol** | FC 2.0: **%43,8** *(Max, Codex)* · %39,8 *(Xhigh)* · %39,7 *(High)* / %44,4 *(AA Max)* · %42,8 *(AA Xhigh)* · %40,2 *(AA High)*<br>FSWE v2: Veri yok<br>SWE-sweep: **%8,3** *(Codex)* / **%11,6** *(mini)*<br>Bug Hunt: **54,7** *(Max)* · 49,0 *(Xhigh)* · 49,7 *(High)*<br>Test yazma: **%64,4**<br>LiveBench kod: **%77,8** *(Max)*<br>LiveBench uzun iş: **%63,6** *(Max)*<br>Vals taşıma: **%85,3** *(Max)*<br>CursorBench: **%57,3** *(Max)* · %53,8 *(Xhigh)* · %53,0 *(High)* | T-Bench: **%61,5** *(tbench Max, Codex)* / %60,1 *(AA Max)*<br>sudo L7: **%36,1**<br>OWE-Bench: **%62,2** *(±8,8, #3 — `$35`/9,4 sa; 16 Ara'da %55,2)* | GraphWalks: **%80,1**<br>AA-LCR: Emekli<br>LiveBench araştırma: **%90,1** *(Max)* | BenchLM IF: **76,5**<br>AA-Omni: **%61,6** doğ. / %55,4 halüs. · Net **40,4**<br>HANDBOOK: **%34,5** *(Max)*<br>ComplexC.: **%69,5** *(Max)*<br>pass^5: Veri yok | Macroscope: **81,7** *(High; R %73,8 / P **%91,6** · **`$0,69`**)*<br>Pushback: **6/90** *(%6,7 — Orta)* | CWE v2: **%66,0** *(pass@4 %74,0)*<br>SEC-bench Pro: **%88,3**<br>IPI 2.0: **%3,1** *(eski IPI %2,3; Blocker Deception: API %24,1 / Codex %8,9)* | AA: **54** *(Max)* / 52 *(Xhigh)* / **51** *(High)* · Coding: **50** *(Xhigh; Max 49, High 47)*<br>API: `$2/$10` *(>272K: `$4/$15`)*<br>Görev: **`$1,14`** *(12,1 dk, Max)* · `$0,73` *(Xhigh)* · `$0,65` *(High)* |
| **Gemini 4 Neon** | FC 2.0: **%46,2** *(High, AGY)* · %44,8 *(Xhigh)* · %38,2 *(Med)* / %44,4 *(AA Xhigh)* · %43,3 *(AA High)*<br>FSWE v2: **%62,4** *(±8,4 — #2)*<br>SWE-sweep: **%39,0** *(AGY fan-out, Lider)* / %12,8 *(mini)*<br>Bug Hunt: **60,4** *(Xhigh)* · 57,6 *(High)*<br>Test yazma: **%73,3** *(#3)*<br>LiveBench kod: **%79,0** *(Xhigh)*<br>LiveBench uzun iş: **%82,6** *(Xhigh, #2)*<br>Vals taşıma: **%75,8** *(Xhigh)*<br>CursorBench: **%65,4** *(Xhigh, #2)* · %63,7 *(High)* | T-Bench: **%61,2** *(tbench Xhigh, AGY)* / **%65,2** *(AA Xhigh)* · %63,6 *(AA High)*<br>sudo L7: **%38,3**<br>OWE-Bench: **%38,1** *(±7,0, Xhigh — `$104`/8,4 sa)* | GraphWalks: **%95,2** *(#2)*<br>AA-LCR: Emekli<br>LiveBench araştırma: **%94,5** *(Xhigh, Lider)* | BenchLM IF: **87,8** *(BenchLM sırası #2)*<br>AA-Omni: **%60,5** doğ. / **%14,4** halüs. *(High %13,9)* · **Net 54,8**<br>HANDBOOK: **%52,3** *(High, #2)*<br>ComplexC.: **%72,9** *(High, #3)*<br>pass^5: **%71** *(Xhigh, Lider)* · %55 *(High)* | Macroscope: **80,2** *(High; R %75,2 / P %86,0 · `$2,85`)* · 78,9 *(Med, `$1,03`)*<br>Pushback: **3/87** *(%3,4 — İyi)* | CWE v2: **%70,7** *(#4; pass@4 %76,4)*<br>SEC-bench Pro: **%90,5** *(Lider)*<br>IPI 2.0: Veri yok *(eski IPI %0,0)* | AA: **59** *(Xhigh)* / **57** *(High)* · Coding: **59** *(Xhigh; High 55)*<br>API: `$3/$15` *(1M düz)*<br>Görev: **`$7,54`** *(20,7 dk, Xhigh)* · **`$4,36`** *(13,6 dk, High)* |
| **Gemini 4 Carbon** | FC 2.0: **%42,6** *(High, AGY)* · %40,9 *(Med)* / %40,6 *(AA High)*<br>FSWE v2: **%61,2**<br>SWE-sweep: **%9,6** *(mini)*<br>Bug Hunt: **57,3** *(High)*<br>Test yazma: **%76,7** *(#2)*<br>LiveBench kod: **%83,3** *(High)*<br>LiveBench uzun iş: **%71,8** *(High)*<br>Vals taşıma: **%80,1** *(High)*<br>CursorBench: **%61,5** *(High)* · %60,4 *(Med)* | T-Bench: **%64,5** *(tbench High, AGY)* / **%66,7** *(AA High)*<br>sudo L7: **%30,6**<br>OWE-Bench: **%32,8** *(±5,6)* | GraphWalks: **%96,2** *(Lider)*<br>AA-LCR: Emekli<br>LiveBench araştırma: **%92,5** *(High, #3)* | BenchLM IF: **83,6** *(BenchLM sırası #4)*<br>AA-Omni: **%58,3** doğ. / **%11,4** *(High)* · **%4,2** *(Med, En Düşük)* · **Net 53,5**<br>HANDBOOK: **%49,8** *(High, #3)*<br>ComplexC.: **%70,9** *(High)*<br>pass^5: **%45** *(High)* | Macroscope: Veri yok<br>Pushback: **0/87** *(%0,0 — Lider; 12 Ara, önceki 0–1/88)* | CWE v2: **%67,3** *(pass@4 %76,4)*<br>SEC-bench Pro: **%88,2**<br>IPI 2.0: **%2,5** *(eski IPI %0,0)* | AA: **55** *(High)* / **53** *(Med)* · Coding: **55** *(High)*<br>API: **`$4/$20`** *(1 Ara itibarıyla; 30 Kas `$2/$10`)*<br>Görev: **`$8,75`** *(29,5 dk, High)* · **`$7,45`** *(22,6 dk, Med)* |
| **Gemini Helium** *(yeni — 18 Ara; Hydrogen'in halefi)* | FC 2.0: **%37,0** *(Xhigh, AGY)* · %32,9 *(High)* / %40,2 *(AA Xhigh)* · %37,1 *(AA High)*<br>FSWE v2: **%55,2**<br>SWE-sweep: **%18,9** *(AGY CLI)* / %9,1 *(mini)*<br>Bug Hunt: **45,0** *(Xhigh)* · 43,3 *(High)*<br>Test yazma: Veri yok<br>LiveBench kod: **%73,8** *(Xhigh)*<br>LiveBench uzun iş: **%72,0** *(Xhigh)*<br>Vals taşıma: **%63,2** *(High)*<br>CursorBench: **%57,4** *(Xhigh)* · %54,7 *(High)* | T-Bench: **%60,6** *(±3,4, tbench Xhigh, AGY)* / %62,1 *(AA Xhigh)* · %58,6 *(AA High)*<br>sudo L7: **%38,3**<br>OWE-Bench: **%36,9** *(±8,8, Xhigh — `$44`/8,2 sa)* | GraphWalks: **%86,8**<br>AA-LCR: Emekli<br>LiveBench araştırma: **%91,4** *(Xhigh)* | BenchLM IF: Veri yok<br>AA-Omni: **%55,9** doğ. / **%18,1** halüs. *(High %15,8)* · Net **48,0**<br>HANDBOOK: **%30,3** *(Xhigh)*<br>ComplexC.: **%68,9** *(Xhigh)*<br>pass^5: **%52** *(Xhigh, #3)* · %48 *(High)* | Macroscope: Veri yok<br>Pushback: **3/87** *(%3,4 — İyi)* | CWE v2: Veri yok *(Google'ın %70,5'i yalnız onaylı ekiplere açık "Helium for cyber" için)*<br>SEC: Veri yok<br>IPI 2.0: **%1,3** *(En Düşük; Google beyanı)* | AA: **55** *(Xhigh)* / **50** *(High)* · Coding: **50** *(Xhigh; High 47)*<br>API: `$1,50/$7,50` *(1M düz)*<br>Görev: **`$3,80`** *(11,9 dk, Xhigh)* · **`$2,25`** *(7,3 dk, High)* · `$0,21` *(Low)* |
| **Gemini 4 Hydrogen** | FC 2.0: **%38,9** *(Xhigh, AGY)* · %38,2 *(High)* / %39,0 *(AA Xhigh)* · %36,3 *(AA High)*<br>FSWE v2: **%53,1**<br>SWE-sweep: **%13,5** *(AGY CLI)* / %5,3 *(mini)*<br>Bug Hunt: **32,7** *(Xhigh)* · 28,3 *(High)*<br>Test yazma: **%76,7** *(#2)*<br>LiveBench kod: **%68,6** *(Xhigh)*<br>LiveBench uzun iş: **%61,8** *(Xhigh)*<br>Vals taşıma: **%82,7** *(Xhigh)*<br>CursorBench: **%61,4** *(Xhigh)* · %57,3 *(High)* | T-Bench: **%56,4** *(tbench High, AGY)* / %56,1 *(AA Xhigh/High)*<br>sudo L7: **%31,7**<br>OWE-Bench: Veri yok | GraphWalks: **%58,5**<br>AA-LCR: Emekli<br>LiveBench araştırma: **%86,8** *(Xhigh)* | BenchLM IF: **74,0**<br>AA-Omni: **%50,5** doğ. / **%8,5** halüs. · Net **46,3**<br>HANDBOOK: **%44,6** *(Xhigh)*<br>ComplexC.: **%73,7** *(Xhigh, #2)*<br>pass^5: **%44** *(High)* | Macroscope: **73,7** *(Med; R %64,4 / P %86,1 · `$0,33`)* · 77,4 *(High, `$1,09`)*<br>Pushback: **4/87** *(%4,6 — İyi)* | CWE v2: **%68,1** *(pass@4 %78,0)*<br>SEC: Veri yok<br>IPI 2.0: **%3,7** *(eski IPI %0,0; uzun oturumda sızıntı riski)* | AA: **51** *(Xhigh)* / **47** *(High)* · Coding: **52** *(Xhigh; High 50)*<br>API: `$1,50/$7,50` *(1M düz)*<br>Görev: **`$3,74`** *(14,0 dk, Xhigh)* · **`$2,19`** *(8,4 dk, High)* · **`$0,41`** *(Low)* |

[^3]: **Harness ve Sürüm Ayrımı:** `CC` = Claude Code, `AGY` = Antigravity CLI. `SWE-sweep`'te Gemini 4 Neon'un `%39,0` skoru paralel alt-ajan dağıtan `Antigravity CLI v1.5.9` sonucudur; nötr `mini-SWE-agent`'ta `%12,8` alır. Sonnet 5.5 `SWE-sweep` değeri Google'ın iki kartında farklıdır: Helium kartı `%6,1` (mini), Hydrogen kartı `%3,1`. `SWE-bench Pro` Scale AI kamusal panosunda takipteki modellerin hiçbiri bulunmadığından yalnızca Anthropic sistem kartı değerleri not edilmiştir. `FSWE v2` liderlik tablosundaki `%65,5` skoru önceki `GPT-6 Astra`'ya aittir, `GPT-6.2 Astra` değildir. Epoch AI'a göre `FSWE v2`'de bütün modeller en yüksek effort'ta çalıştırılır.
[^4]: **GraphWalks Notu:** Testin tam adı `GraphWalks BFS 256K–1M`'dir (256K–1M token arası). Tüm skorlar Google'ın model kartlarındaki beyandır, bağımsız ölçüm yoktur. Google'ın yöntem belgelerine göre Neon `Xhigh`, Carbon `High`, Opus 5.5 ve Sol en yüksek ayarında; Sonnet 5.5 ise **`High`'da** ölçüldü, çünkü bu testte `Max`'tan iyi çıktı. Helium ve Hydrogen için en iyi sonuç veren ayar yazıldı, adı verilmedi. 25 Aralık kontrolünde Neon `%95,2` ve Sol `%80,1` Gemini 4 Neon kartında, Hydrogen `%58,5` ve Sonnet 5.5 `%77,9` Gemini Helium kartında bulundu.
[^6]: **AA Index sürümü:** Index `v5.0.2`'den `v5.1.1`'e geçti (9 test; ör. `AA-Briefcase`, `HLE-Diamond`, `FrontierPhysics` dahil). Eski modellerin puanı bu yüzden 3–5 puan düştü, görev maliyetleri de yeniden hesaplandı; modeller kötüleşmedi. GPT-6.2 Astra'yı AA emekliye ayırdı ve `v5.1.1` puanı yayımlamadı. `Coding Agent Index` hâlâ `v2.1`'dir.
[^5]: **Emekli Benchmarklar (`AA-LCR` & `IFBench`):** Artificial Analysis, `IFBench`'i Haziran 2026'da doygunluk nedeniyle, `AA-LCR v1.1`'i ise Index v5 geçişinde emekli etmiştir. Bu nedenle `IFBench` takipteki modellerde yayınlanmamıştır; `AA-LCR` yalnızca 3 Claude modelinde mevcuttur.
[^7]: **LiveBench ve Vals:** `LiveBench` her modeli desteklediği en yüksek ayarda bir kez çalıştırır; Fable 5.2'de `Xhigh` yayımlandı. GPT-6.2 Astra bu sürümde yok. `Vals` sayıları, Vals Index'in bütün modellere uyguladığı aynı 60 görevdendir (22 Aralık 2026); `Lider` ve `#` işaretleri bu tablodaki ayara göredir. Kod taşımanın kendi sayfası daha geniş bir küme kullanır (130 görev), ama takipteki modellerden orada yalnız dördü var; sayıları bu yüzden karıştırılmadı.
[^8]: **CursorBench 4.1:** Cursor'ın kendi testi (`cursor.com/cursorbench`, sürüm 18 Kasım 2026'dan beri `4.1`). Görevlerin birçoğu Cursor'ın kapalı kod tabanından; puanı bir yapay zekâ ajanı veriyor ve site küçük farkların anlamlı olmayabileceğini söylüyor. Haberlere göre Cursor'ı xAI satın aldı; Grok 4.5'in eğitim verisine Cursor kod tabanının eski bir kopyası karışmıştı. Grok burada takip edilmediği için bu, 12 modelin sırasını etkilemez, ama görevler kapalı olduğundan sonuç dışarıdan doğrulanamıyor.

### 2.1 Veri Tamlığı (30 Aralık 2026)

Ana tablodaki 26 ölçüt üzerinden sayılır (emekli `AA-LCR` hariç; `FC 2.0` ve `T-Bench` için resmî pano ile AA ayrı ayrı, `LiveBench`'in üç bölümü tek ölçüt sayılır). **Puana giren 23 testte** eksikler: Claude Sonnet 5.6 `sudo L7`, `FSWE v2`, `BenchLM IF`, `GraphWalks`, `HANDBOOK`, `ComplexConstraints`, `SWE-Atlas` test yazma; GPT-6.2 Astra `Briefcase` görev oranı, `FSWE v2`, `GraphWalks`, `pass^5`, `LiveBench`; Claude Opus 5.6 `FSWE v2`, `BenchLM IF`, `GraphWalks`, `SWE-Atlas` test yazma; Gemini Helium `MacroscopeBench`, `CWE v2`, `BenchLM IF`, `SWE-Atlas` test yazma; GPT-6.3 Astra `FSWE v2`, `GraphWalks`, `SWE-Atlas` test yazma; GPT-6.2 Sol `FSWE v2`, `pass^5`; Claude Fable 5.2 `GraphWalks`; Gemini 4 Carbon `MacroscopeBench`; Gemini 4 Hydrogen `Briefcase` görev oranı. Opus 5.5, Sonnet 5.5 ve Neon tamdır. 25 Aralık'ta iki ayrı Deep Research, 30 Aralık'ta yeni bir tarama bu boşlukları aradı; kalanlar için **yayımlanmış sonuç bulunamadı**.

**30 Aralık kontrolünde ne çıktı?**
- **Değişen:** `BenchLM IF` puanları 0,2–0,5 arttı ve GPT-6.3 Astra, Neon'u geçip birinci oldu. `Briefcase` Elo'ları 1–8 puan oynadı. Neon `Xhigh`'ın kodlama görevi maliyeti `$6,86`'dan `$9,96`'ya çıktı. Bunların hiçbiri bir adımın birincisini değiştirmedi.
- **Aynı kalan:** Diğer panolarda kontrol edilen bütün değerler.
- **Yeniden bakılamayan:** AA'nın ana listesinden kalkan Sonnet 5.5 ve GPT-6.2 Astra'nın bazı AA değerleri, `Pushback`'te GPT-6.2 Sol, Neon, Helium ve Hydrogen satırları, `GraphWalks`'ın kaynağı olan model kartları ve `OWE-Bench`'in ikinci sayfası. Bunlarda 25 Aralık değerleri duruyor.

| Model | Dolu | Eksik olanlar |
|---|---|---|
| Claude Opus 5.5 | 25/26 | `SEC-bench Pro` |
| Claude Sonnet 5.5 | 25/26 | `SEC-bench Pro` |
| Gemini 4 Neon | 25/26 | `IPI 2.0` |
| Gemini 4 Carbon | 25/26 | `MacroscopeBench` |
| GPT-6.2 Sol | 24/26 | `FSWE v2`, `pass^5` |
| Gemini 4 Hydrogen | 24/26 | `OWE-Bench`, `SEC-bench Pro` |
| Claude Fable 5.2 | 23/26 | `SWE-sweep`, `GraphWalks`, `SEC-bench Pro` |
| **GPT-6.3 Astra** *(yeni)* | 22/26 | `FSWE v2`, `SWE-sweep`, `GraphWalks`, `SWE-Atlas` test yazma |
| **Gemini Helium** *(yeni)* | 21/26 | `BenchLM IF`, `MacroscopeBench`, `CWE v2`, `SEC-bench Pro`, `SWE-Atlas` test yazma |
| **Claude Opus 5.6** *(yeni)* | 20/26 | `FSWE v2`, `SWE-sweep`, `GraphWalks`, `BenchLM IF`, `SEC-bench Pro`, `SWE-Atlas` test yazma |
| GPT-6.2 Astra | 19/26 | `FSWE v2`, `SWE-sweep`, `GraphWalks`, `IPI 2.0`, `AA Index v5.1.1` *(AA modeli emekliye ayırdı; dolması beklenmez)*, `pass^5`, `LiveBench` |
| **Claude Sonnet 5.6** *(yeni)* | 17/26 | `FSWE v2`, `SWE-sweep`, `sudo L7`, `GraphWalks`, `BenchLM IF`, `SEC-bench Pro`, `HANDBOOK`, `ComplexConstraints`, `SWE-Atlas` test yazma |

#### Eksik Testi Olan Modeller Neden Listede?

Yeni modeller çıktıkları için takibe alındı; bazı kuruluşlar onları henüz test etmedi. Sıralama ölçülen testlerden yapılır, ama eksikler gizlenmez: `†` ile işaretlenir ve *en kötü* puan hesaplanır. Bu puanda modelin eksik testlerine, o testi olan modellerin en düşük sonucu yazılır.

Opus 5.6'nın eksikleri sonucu ne kadar değiştirebilir?

| Adım | Ölçülen puan | En kötü | En yakın rakip | Opus en kötü çıkarsa |
|---|---|---|---|---|
| Yol haritası | 93,4† | 87,9 | Fable 5.2 86,5† | Berabere |
| Araştırma istemi | 92,2† | 91,5 | Fable 5.2 92,4 | Berabere |
| Aşama planı | 93,1† | 91,3 | Fable 5.2 92,1 | Berabere |
| İş planı | 93,1† | 91,0 | Neon 91,6 | Berabere |
| Uygula `Yok`/`Hafif` | 95,6† | 92,8 | Neon 90,7 | Opus 5.6 yine 2,1 puan önde |
| Uygula `Zorunlu` | 97,5† | 94,0 | Fable 5.2 91,6 | Opus 5.6 yine 2,4 puan önde |
| Takılma | 94,6† | 92,5 | Neon 89,8 | Opus 5.6 yine 2,7 puan önde |
| Kapanış | 92,5† | 89,8 | Neon 89,8 | Berabere |

Yani uygulama (ikisi de) ve takılmada Opus 5.6, eksik testlerinin hepsi kötü çıksa bile birinci kalıyor. Yol haritası, araştırma istemi, iki planlama adımı ve kapanışta ise en yakın rakibiyle berabere. `FSWE v2`, `BenchLM IF`, `GraphWalks` ve `SWE-Atlas` test yazma sonuçları gelince bu tablo yenilenmeli. *En kötü* puanlar yalnız sınama içindir; ana tabloya yazılmadı.

### 2.2 Bütün Effort Ayarlarının Ölçümleri (30 Aralık 2026)

57 ayarın tamamı. Yüzdeler `%` işareti olmadan yazıldı; `–` = bu ayarda ölçülmemiş. `araç` = modelin kendi aracı (Claude Code, Codex, Antigravity) içindeki AA ölçümü. `Kodlama görevi` maliyeti AA Coding Agent Index'ten, `Genel görev` AA Intelligence Index'ten gelir. `Briefcase` görev oranı yalnız en yüksek ayarda ölçülmüştür. `Bug Hunt` = 105 gizli hatadan düzeltilen, `pass^5` = aynı görevi 5 denemenin 5'inde de bitirme oranı, `Vals` = kod taşıma testi, `CursorBench` = belirsiz gerçek istekleri doğru bitirme oranı. `sudo L7`, `Pushback`, `CWE v2`, `HANDBOOK`, `ComplexConstraints`, `LiveBench` ve `SWE-Atlas` test yazma tek ayarda ölçüldüğü için yukarıdaki ana tablodadır.

| Model | Effort | `FC 2.0` Cognition / AA / araç | `T-Bench` AA / araç | `SWE-Atlas` | `Automation` | `pass^5` | `Bug Hunt` | `Vals` | `CursorBench` | `Briefcase` Elo · görev | `Omni` Net · halüs. | `MLCR` | `Macroscope` | AA Index | Kodlama görevi | Genel görev |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| **Claude Fable 5.2** | `Low` | 35,3 / 38,4 / 30,9 | 54,5 / 53,0 | 59,9 | 64,3 | 23 | 41,0 | – | 53,4 | 1556 · – | 62,9 · 56,4 | – | 71,1 | 51 | `$2,50` · 13 dk | `$3,74` · 7 dk |
| Claude Fable 5.2 | `Medium` | 38,8 / 41,3 / 35,8 | 55,6 / 59,6 | 63,7 | 63,4 | 28 | 41,5 | – | 54,2 | 1614 · – | 63,5 · 58,5 | – | 72,7 | 54 | `$2,89` · 15 dk | `$4,57` · 9 dk |
| Claude Fable 5.2 | `High` | 46,2 / 49,1 / 48,7 | 60,1 / 64,1 | 61,8 | 68,6 | 32 | 43,0 | 85,8 | 56,5 | 1671 · – | 64,0 · 58,0 | – | 76,0 | 58 | `$7,51` · 31 dk | `$11,00` · 19 dk |
| Claude Fable 5.2 | `Xhigh` | 50,2 / 47,6 / 49,2 | 62,1 / 64,1 | 62,1 | 71,1 | 38 | 49,0 | – | 58,8 | 1731 · – | 64,8 · 60,4 | – | 78,5 | 59 | `$15,47` · 53 dk | `$18,22` · 30 dk |
| Claude Fable 5.2 | `Max` | 48,2 / 48,8 / 43,6 | 62,1 / 63,1 | 60,5 | 81,3 | 45 | 58,0 | – | 61,3 | 1777 · 66,1 | 66,8 · 59,3 | 43,9 | – | 62 | `$44,22` · 129 dk | `$32,67` · 52 dk |
| **Claude Opus 5.6** | `Low` | 56,2 / 54,3 / 53,9 | 64,6 / 58,6 | 59,9 | 79,4 | 53 | 51,3 | 89,4 | 58,9 | 1615 · – | 64,8 · 36,3 | – | 79,6 | 59 | `$1,56` · 13 dk | `$1,44` · 4 dk |
| Claude Opus 5.6 | `Medium` | 56,0 / 52,9 / 53,0 | 66,2 / 62,6 | 57,3 | 82,1 | 55 | 51,0 | – | 58,6 | 1645 · – | 65,1 · 35,2 | – | 80,6 | 59 | `$1,64` · 15 dk | `$1,62` · 5 dk |
| Claude Opus 5.6 | `High` | 55,7 / 53,2 / 53,7 | 67,7 / 64,6 | 57,8 | 83,7 | 59 | 52,7 | 85,7 | 61,0 | 1677 · – | 66,2 · 34,7 | – | 82,3 | 61 | `$2,06` · 18 dk | `$2,20` · 6 dk |
| Claude Opus 5.6 | `Xhigh` | 57,6 / 53,2 / 54,5 | 68,7 / 66,7 | 58,1 | 85,7 | 56 | 58,0 | – | 60,9 | 1699 · – | 67,5 · 36,1 | – | 83,5 | 62 | `$3,11` · 24 dk | `$3,48` · 9 dk |
| Claude Opus 5.6 | `Max` | 56,0 / 50,9 / 53,2 | 73,7 / 68,7 | 57,5 | 91,8 | 63 | 64,3 | 68,2 | 63,9 | 1756 · 58,4 | 68,8 · 31,0 | 58,9 | – | 65 | `$10,92` · 65 dk | `$11,54` · 27 dk |
| **Claude Opus 5.5** | `Low` | 14,8 / 15,8 / – | 31,3 / – | – | 46,9 | 11 | 22,3 | – | 42,7 | 1275 · – | 39,0 · 66,3 | 19,4 | 61,4 | 32 | – | `$1,16` · 3 dk |
| Claude Opus 5.5 | `Medium` | 31,4 / 33,1 / 26,0 | 53,0 / 54,0 | 60,5 | 52,9 | 15 | 30,3 | – | 50,0 | 1609 · – | 39,8 · 66,9 | 22,2 | 70,1 | 45 | `$1,88` · 17 dk | `$2,91` · 8 dk |
| Claude Opus 5.5 | `High` | 36,3 / 35,9 / – | 56,1 / – | – | 54,7 | 14 | 31,7 | – | 54,5 | 1673 · – | 42,4 · 63,9 | 15,0 | 73,1 | 48 | – | `$4,17` · 11 dk |
| Claude Opus 5.5 | `Xhigh` | 44,7 / 44,2 / – | 59,6 / – | – | 60,4 | 23 | 36,0 | – | 56,7 | 1750 · – | 43,1 · 65,0 | 25,0 | 78,9 | 54 | – | `$7,40` · 18 dk |
| Claude Opus 5.5 | `Max` | 47,3 / 46,9 / 44,0 | 59,1 / 64,6 | 65,9 | 64,7 | 27 | 41,7 | 80,5 | 58,1 | 1786 · 61,2 | 48,1 · 50,3 | 27,8 | 83,9 | 55 | `$12,61` · 65 dk | `$12,22` · 28 dk |
| **Claude Sonnet 5.6** | `Low` | 42,1 / 44,6 / 43,0 | 46,0 / 54,0 | 48,4 | 73,6 | 43 | 38,3 | 63,5 | 48,5 | 1426 · – | 56,2 · 41,7 | – | 79,3 | 46 | `$0,51` · 13 dk | `$0,56` · 3 dk |
| Claude Sonnet 5.6 | `Medium` | 46,6 / 48,2 / 42,8 | 52,0 / 56,6 | 51,3 | 74,1 | 42 | 37,3 | – | 51,1 | 1496 · – | 56,8 · 42,7 | – | 81,1 | 49 | `$0,66` · 15 dk | `$0,74` · 3 dk |
| Claude Sonnet 5.6 | `High` | 49,5 / 52,4 / 51,1 | 57,1 / 58,1 | 51,6 | 79,0 | 46 | 43,7 | 84,5 | 53,7 | 1604 · – | 59,0 · 39,2 | – | 83,6 | 54 | `$1,00` · 18 dk | `$1,42` · 6 dk |
| Claude Sonnet 5.6 | `Xhigh` | 52,1 / 51,1 / 51,2 | 61,6 / 64,6 | 55,6 | 80,0 | 46 | 44,0 | – | 57,0 | 1665 · – | 59,9 · 38,9 | – | 83,7 | 57 | `$1,68` · 24 dk | `$2,84` · 10 dk |
| Claude Sonnet 5.6 | `Max` | 52,0 / 48,9 / 49,9 | 62,6 / 67,7 | 54,3 | 83,4 | 50 | 49,0 | 79,0 | 58,9 | 1732 · 58,1 | 61,8 · 34,6 | 47,8 | – | 59 | `$3,93` · 42 dk | `$7,96` · 22 dk |
| **Claude Sonnet 5.5** | `Low` | 9,7 / 7,1 / – | 20,2 / – | – | 39,6 | 3 | 19,0 | – | 31,8 | 1268 · – | 20,3 · 47,7 | 19,4 | 53,7 | 23 | – | `$0,63` · 3 dk |
| Claude Sonnet 5.5 | `Medium` | 15,0 / 11,0 / 12,2 | 30,3 / 33,8 | 42,5 | 45,0 | 3 | 23,3 | – | 34,3 | 1433 · – | 18,6 · 50,0 | 17,8 | 55,8 | 28 | `$0,63` · 11 dk | `$0,94` · 5 dk |
| Claude Sonnet 5.5 | `High` | 22,9 / 25,5 / – | 43,9 / – | – | 49,6 | 8 | 34,3 | – | 43,8 | 1626 · – | 18,7 · 63,6 | 18,9 | 67,6 | 38 | – | `$1,98` · 8 dk |
| Claude Sonnet 5.5 | `Xhigh` | 36,5 / 35,6 / – | 56,6 / – | – | 57,2 | 17 | 36,0 | – | 49,9 | 1729 · – | 20,6 · 61,7 | 20,6 | – | 46 | – | `$4,94` · 18 dk |
| Claude Sonnet 5.5 | `Max` | 42,2 / 41,9 / 39,1 | 66,2 / 65,7 | 64,2 | 69,3 | 35 | 51,3 | 87,4 | 54,4 | 1804 · 65,2 | 30,5 · 43,3 | 41,7 | – | 52 | `$11,40` · 87 dk | `$12,24` · 38 dk |
| **GPT-6.3 Astra** | `Low` | 18,3 / 23,3 / 26,4 | 48,5 / 43,9 | 32,8 | 61,0 | 12 | 50,3 | – | 44,5 | 1167 · – | 37,5 · 51,2 | – | 74,0 | 39 | `$0,52` · 6 dk | `$0,41` · 1 dk |
| GPT-6.3 Astra | `Medium` | 35,3 / 44,8 / 40,0 | 60,6 / 63,1 | 46,8 | 71,3 | 31 | 52,0 | – | 56,5 | 1486 · – | 40,6 · 50,0 | – | 78,2 | 54 | `$1,05` · 8 dk | `$1,20` · 3 dk |
| GPT-6.3 Astra | `High` | 39,3 / 45,0 / 43,8 | 64,1 / 67,2 | 49,7 | 77,7 | 40 | 59,7 | – | 62,1 | 1645 · – | 43,1 · 53,0 | – | 81,6 | 58 | `$2,15` · 11 dk | `$2,39` · 6 dk |
| GPT-6.3 Astra | `Xhigh` | 43,9 / 44,6 / 42,8 | 66,7 / 65,7 | 52,4 | 80,0 | 45 | 63,3 | – | 64,4 | 1687 · – | 44,9 · 58,2 | – | – | 59 | `$3,35` · 14 dk | `$3,38` · 9 dk |
| GPT-6.3 Astra | `Max` | 44,1 / 48,4 / 44,6 | 66,2 / 66,2 | 55,1 | 82,4 | 45 | 64,7 | 89,6 | 67,7 | 1748 · 65,1 | 43,2 · 64,0 | 41,1 | – | 61 | `$6,20` · 23 dk | `$8,71` · 19 dk |
| GPT-6.3 Astra | `Persistent` | – / 48,1 / – | 63,6 / – | – | 84,5 | – | – | – | – | 1735 · – | 43,8 · 66,3 | – | – | 61 | – | `$30,53` · 34 dk |
| **GPT-6.2 Astra** | `Low` | 38,1 / 32,7 / 26,5 | 51,0 / 43,9 | 36,3 | 64,8 | – | 46,3 | – | 45,7 | 1039 · – | 38,7 · 55,8 | 30,6 | 77,9 | – | `$0,70` · 8 dk | – |
| GPT-6.2 Astra | `Medium` | 42,2 / 46,6 / 39,9 | 59,1 / 53,5 | 53,8 | 69,9 | – | 50,3 | – | 58,8 | 1406 · – | 44,8 · 54,1 | 32,8 | 81,4 | – | `$1,20` · 12 dk | – |
| GPT-6.2 Astra | `High` | 43,6 / 47,1 / 42,2 | 62,1 / 60,1 | 54,6 | 76,9 | – | 59,6 | – | 62,8 | 1562 · – | 46,8 · 58,1 | 35,6 | 83,2 | – | `$2,37` · 16 dk | – |
| GPT-6.2 Astra | `Xhigh` | 44,1 / 49,0 / 43,5 | 66,2 / 62,1 | 53,8 | 78,8 | – | 60,2 | – | 63,1 | 1587 · – | 48,3 · 57,7 | 37,8 | – | – | `$3,20` · 17 dk | – |
| GPT-6.2 Astra | `Max` | 44,2 / 45,4 / 41,7 | 64,6 / 63,6 | 55,1 | 80,4 | – | 62,7 | 83,6 | 65,2 | 1640 · – | 50,0 · 59,1 | 39,4 | – | – | `$5,12` · 25 dk | – |
| **GPT-6.2 Sol** | `Low` | 33,1 / 31,4 / 28,1 | 37,9 / 40,9 | 42,5 | 52,8 | – | 36,0 | – | 38,4 | 1230 · – | 24,8 · 65,8 | 32,2 | 73,0 | 36 | `$0,33` · 7 dk | `$0,22` · 2 dk |
| GPT-6.2 Sol | `Medium` | 38,3 / 41,4 / 36,3 | 53,5 / 49,5 | 50,3 | 64,7 | – | 45,7 | – | 50,5 | 1490 · – | 34,2 · 61,1 | 31,7 | 80,0 | 48 | `$0,57` · 8 dk | `$0,47` · 4 dk |
| GPT-6.2 Sol | `High` | 39,7 / 40,2 / 38,3 | 58,1 / 53,5 | 50,5 | 67,4 | – | 49,7 | – | 53,0 | 1539 · – | 38,3 · 60,0 | 33,9 | 81,7 | 51 | `$0,76` · 11 dk | `$0,65` · 6 dk |
| GPT-6.2 Sol | `Xhigh` | 39,8 / 42,8 / 40,4 | 55,1 / 57,6 | 51,3 | 68,6 | – | 49,0 | – | 53,8 | 1572 · – | 38,6 · 56,2 | 35,0 | – | 52 | `$0,90` · 13 dk | `$0,73` · 7 dk |
| GPT-6.2 Sol | `Max` | 43,8 / 44,4 / 41,5 | 60,1 / 58,1 | 46,2 | 68,9 | – | 54,7 | 85,3 | 57,3 | 1607 · 52,7 | 40,4 · 55,4 | 37,2 | – | 54 | `$1,22` · 18 dk | `$1,14` · 12 dk |
| **Gemini 4 Neon** | `Low` | 27,4 / 26,9 / – | 32,8 / – | – | 70,4 | 43 | 29,7 | – | 45,5 | 1291 · – | 48,5 · 18,8 | 26,1 | 71,5 | 39 | – | `$1,02` · 4 dk |
| Gemini 4 Neon | `Medium` | 38,2 / 36,9 / – | 55,1 / – | – | 78,4 | 45 | 44,0 | – | 57,7 | 1514 · – | 51,1 · 16,2 | 30,6 | 78,9 | 51 | – | `$2,18` · 8 dk |
| Gemini 4 Neon | `High` | 46,2 / 43,3 / 41,4 | 63,6 / 64,6 | 59,7 | 87,3 | 55 | 57,6 | – | 63,7 | 1622 · – | 53,8 · 13,9 | 28,9 | 80,2 | 57 | `$4,10` · 23 dk | `$4,36` · 14 dk |
| Gemini 4 Neon | `Xhigh` | 44,8 / 44,4 / 43,0 | 65,2 / 65,7 | 67,7 | 89,3 | 71 | 60,4 | 75,8 | 65,4 | 1691 · 62,0 | 54,8 · 14,4 | 31,7 | – | 59 | `$9,96` · 30 dk | `$7,54` · 21 dk |
| **Gemini 4 Carbon** | `Low` | 31,5 / 29,6 / – | 62,1 / – | – | 75,6 | 35 | 46,0 | – | 55,0 | 1567 · – | 39,2 · 19,8 | 18,9 | – | 50 | – | `$8,05` · 20 dk |
| Gemini 4 Carbon | `Medium` | 40,9 / 39,5 / – | 61,6 / – | – | 76,7 | 37 | 56,0 | – | 60,4 | 1602 · – | 46,8 · 4,2 | 18,3 | – | 53 | – | `$7,45` · 23 dk |
| Gemini 4 Carbon | `High` | 42,6 / 40,6 / 38,0 | 66,7 / 64,6 | 63,7 | 77,5 | 45 | 57,3 | 80,1 | 61,5 | 1602 · 61,8 | 53,5 · 11,4 | 19,4 | – | 55 | `$9,75` · 34 dk | `$8,75` · 30 dk |
| **Gemini Helium** | `Minimal` | – / 6,1 / – | 7,1 / – | – | 57,6 | – | – | – | 25,4 | 1133 · – | 18,4 · 59,2 | – | – | 21 | – | `$0,15` · 1 dk |
| Gemini Helium | `Low` | 7,9 / 9,6 / 8,6 | 9,6 / 13,6 | 19,1 | 60,7 | – | 9,0 | – | 29,0 | 1197 · – | 36,8 · 29,7 | – | – | 25 | `$0,22` · 4 dk | `$0,21` · 1 dk |
| Gemini Helium | `Medium` | 22,3 / 23,8 / 23,8 | 39,4 / 47,0 | 30,6 | 69,8 | – | 25,7 | – | 45,3 | 1517 · – | 43,5 · 19,9 | – | – | 40 | `$0,63` · 8 dk | `$0,91` · 3 dk |
| Gemini Helium | `High` | 32,9 / 37,1 / 35,1 | 58,6 / 59,6 | 46,0 | 80,5 | 48 | 43,3 | 63,2 | 54,7 | 1654 · – | 46,5 · 15,8 | – | – | 50 | `$1,27` · 14 dk | `$2,25` · 7 dk |
| Gemini Helium | `Xhigh` | 37,0 / 40,2 / 39,7 | 62,1 / 59,6 | 51,1 | 85,2 | 52 | 45,0 | – | 57,4 | 1752 · 60,1 | 48,0 · 18,1 | 35,6 | – | 55 | `$1,72` · 16 dk | `$3,80` · 12 dk |
| **Gemini 4 Hydrogen** | `Low` | 10,5 / 9,3 / – | 6,6 / – | – | 52,6 | 19 | 10,3 | – | 23,9 | 946 · – | 36,1 · 18,8 | 22,2 | 60,0 | 22 | – | `$0,41` · 1 dk |
| Gemini 4 Hydrogen | `Medium` | 28,2 / 31,5 / – | 28,8 / – | – | 68,7 | 36 | 24,7 | – | 46,4 | 1296 · – | 41,9 · 12,5 | 20,0 | 73,7 | 36 | – | `$0,95` · 4 dk |
| Gemini 4 Hydrogen | `High` | 38,2 / 36,3 / 37,6 | 56,1 / 59,1 | 54,6 | 78,6 | 44 | 28,3 | – | 57,3 | 1494 · – | 43,7 · 8,7 | 27,2 | 77,4 | 47 | `$2,25` · 19 dk | `$2,19` · 8 dk |
| Gemini 4 Hydrogen | `Xhigh` | 38,9 / 39,0 / 36,6 | 56,1 / 60,1 | 60,2 | 85,4 | – | 32,7 | 82,7 | 61,4 | 1561 · – | 46,3 · 8,5 | 21,1 | – | 51 | `$4,42` · 32 dk | `$3,74` · 14 dk |

---

## 3. AI-Sablonum İş Akışına Göre "Nerede Hangi Model?" Haritası

### 3.1 Her Model, Her Effort, Her Adım

Kalın = o adımın en iyisine 2 puan veya daha yakın (yuvarlanmamış puana göre). `†` = o adımın testlerinden en az biri bu modelde yok; puan kalan testlerden hesaplandı, temkinli oku. `–` = modelin kod inceleme testi yok. GPT-6.3 Astra `Persistent` puanlanmadı, çünkü testlerin çoğu bu ayarda yapılmamış.

**Düşük effort'larda dikkat:** `sudo L7`, `Pushback`, `CWE v2`, `FSWE v2`, `BenchLM IF`, `ComplexConstraints`, `HANDBOOK`, `GraphWalks`, `LiveBench`, `SWE-Atlas` test yazma ve `Briefcase` görev oranı (Opus 5.6 ve Sonnet 5.6 dışında `Vals` da) tek ayarda ölçülüyor ve o modelin bütün effort'larına aynı değer yazılıyor. Bu yüzden `Low` ve `Medium` puanları, en çok planlama sütunlarında, olduğundan iyi görünür.

| Model | Effort | Yol haritası | Araştırma istemi | Aşama planı | İş planı | Uygula `Yok`/`Hafif` | Uygula `Zorunlu` | Takılma | Kapanış | İkinci göz |
|---|---|---|---|---|---|---|---|---|---|---|
| **Claude Fable 5.2** | `Low` | 82† | 86 | 87 | 83 | 79 | 81 | 80 | 75† | 84 |
| Claude Fable 5.2 | `Medium` | 83† | 88 | 88 | 85 | 82 | 84 | 82 | 77† | 85 |
| Claude Fable 5.2 | `High` | 84† | 89 | 90 | 87 | 87 | 88 | 86 | 79† | 88 |
| Claude Fable 5.2 | `Xhigh` | 85† | **91** | **91** | 88 | 89 | 90 | 88 | 80† | 91 |
| Claude Fable 5.2 | `Max` | 86† | **92** | **92** | 90 | 90 | 92 | 90 | 83† | 94 |
| **Claude Opus 5.6** | `Low` | 89† | 88† | 90† | 90† | 92† | 93† | 89† | 87† | 92 |
| Claude Opus 5.6 | `Medium` | 90† | 88† | 90† | 89† | 92† | 94† | 89† | 88† | 92 |
| Claude Opus 5.6 | `High` | 91† | 89† | 91† | 90† | 93† | 95† | 91† | 89† | 94 |
| Claude Opus 5.6 | `Xhigh` | 91† | 90† | **91†** | **91†** | **95†** | **96†** | **93†** | 89† | **96** |
| Claude Opus 5.6 | `Max` | **93†** | **92†** | **93†** | **93†** | **96†** | **97†** | **95†** | **92†** | **98** |
| **Claude Opus 5.5** | `Low` | 65 | 73† | 74† | 67† | 61† | 64 | 57† | 56† | 69† |
| Claude Opus 5.5 | `Medium` | 68 | 80 | 80 | 76 | 73 | 74 | 72 | 65 | 79 |
| Claude Opus 5.5 | `High` | 68 | 82 | 83 | 78 | 76 | 78 | 75 | 65 | 81 |
| Claude Opus 5.5 | `Xhigh` | 72 | 84 | 85 | 81 | 81 | 83 | 79 | 69 | 86 |
| Claude Opus 5.5 | `Max` | 76 | 88 | 88 | 84 | 83 | 85 | 83 | 74 | 91 |
| **Claude Sonnet 5.6** | `Low` | 74† | 70† | 72† | 73† | 76† | 78† | 72† | 72† | 84 |
| Claude Sonnet 5.6 | `Medium` | 75† | 72† | 75† | 75† | 78† | 80† | 75† | 73† | 85 |
| Claude Sonnet 5.6 | `High` | 78† | 76† | 79† | 79† | 85† | 87† | 81† | 77† | 89 |
| Claude Sonnet 5.6 | `Xhigh` | 80† | 80† | 83† | 82† | 87† | 88† | 84† | 79† | 90 |
| Claude Sonnet 5.6 | `Max` | 83† | 84† | 85† | 83† | 88† | 89† | 86† | 82† | 91 |
| **Claude Sonnet 5.5** | `Low` | 66 | 74† | 72† | 62† | 51† | 56 | 50† | 51† | 61† |
| Claude Sonnet 5.5 | `Medium` | 66 | 74 | 72 | 63 | 56 | 60 | 56 | 54 | 64 |
| Claude Sonnet 5.5 | `High` | 67 | 77 | 75 | 68 | 65 | 69 | 65 | 56 | 74 |
| Claude Sonnet 5.5 | `Xhigh` | 70 | 80 | 79 | 71 | 73 | 76 | 71 | 60 | 75 |
| Claude Sonnet 5.5 | `Max` | 80 | 89 | 86 | 83 | 81 | 83 | 84 | 75 | 83 |
| **GPT-6.3 Astra** | `Low` | 72† | 69 | 69† | 67† | 68† | 69† | 66† | 62† | 84 |
| GPT-6.3 Astra | `Medium` | 75† | 75 | 77† | 78† | 82† | 82† | 80† | 72† | 89 |
| GPT-6.3 Astra | `High` | 77† | 79 | 81† | 82† | 87† | 87† | 85† | 75† | 94 |
| GPT-6.3 Astra | `Xhigh` | 78† | 80 | 82† | 84† | 89† | 89† | 87† | 77† | 95 |
| GPT-6.3 Astra | `Max` | 78† | 82 | 84† | 86† | 91† | 90† | 89† | 78† | **96** |
| **GPT-6.2 Astra** | `Low` | 62† | 61† | 65† | 68† | 69† | 73† | 65† | 62† | 85 |
| GPT-6.2 Astra | `Medium` | 66† | 68† | 74† | 80† | 81† | 82† | 78† | 70† | 91 |
| GPT-6.2 Astra | `High` | 69† | 72† | 76† | 82† | 85† | 86† | 84† | 73† | 95 |
| GPT-6.2 Astra | `Xhigh` | 70† | 72† | 77† | 83† | 87† | 87† | 85† | 74† | 95 |
| GPT-6.2 Astra | `Max` | 72† | 74† | 78† | 84† | 87† | 87† | 86† | 76† | **96** |
| **GPT-6.2 Sol** | `Low` | 64 | 63 | 64† | 63† | 65† | 67† | 61† | 58† | 79 |
| GPT-6.2 Sol | `Medium` | 67 | 68 | 70† | 72† | 74† | 76† | 72† | 65† | 87 |
| GPT-6.2 Sol | `High` | 69 | 70 | 71† | 73† | 77† | 79† | 76† | 67† | 90 |
| GPT-6.2 Sol | `Xhigh` | 70 | 71 | 72† | 74† | 78† | 79† | 76† | 68† | 89 |
| GPT-6.2 Sol | `Max` | 71 | 71 | 72† | 74† | 80† | 82† | 79† | 68† | 90 |
| **Gemini 4 Neon** | `Low` | 77 | 75† | 77† | 75† | 70† | 70 | 64† | 74† | 79† |
| Gemini 4 Neon | `Medium` | 80 | 79† | 82† | 82† | 81† | 81 | 78† | 80† | 88† |
| Gemini 4 Neon | `High` | 82 | 83 | 85 | 88 | 88 | 87 | 87 | 85 | 93 |
| Gemini 4 Neon | `Xhigh` | 84 | 86 | 88 | **92** | 91 | 89 | 90 | 90 | 95 |
| **Gemini 4 Carbon** | `Low` | 74 | 74† | 76† | 77† | 78† | 76† | 77† | 74† | – |
| Gemini 4 Carbon | `Medium` | 77 | 77† | 80† | 83† | 84† | 82† | 84† | 77† | – |
| Gemini 4 Carbon | `High` | 78 | 79 | 82 | 86 | 86 | 83† | 87 | 81 | – |
| **Gemini Helium** | `Minimal` | 66† | 64† | 61† | 57† | 46† | 47† | 43† | 53† | – |
| Gemini Helium | `Low` | 71† | 63† | 60† | 49† | 45† | 46† | 40 | 56† | – |
| Gemini Helium | `Medium` | 75† | 69† | 68† | 61† | 62† | 62† | 59 | 66† | – |
| Gemini Helium | `High` | 78† | 76† | 75† | 73† | 74† | 73† | 74 | 73† | – |
| Gemini Helium | `Xhigh` | 80† | 81† | 79† | 76† | 77† | 76† | 77 | 76† | – |
| **Gemini 4 Hydrogen** | `Low` | 63† | 63† | 62† | 57† | 47† | 50 | 40† | 55† | 64† |
| Gemini 4 Hydrogen | `Medium` | 65† | 66† | 69† | 69† | 65† | 66 | 59† | 64† | 78† |
| Gemini 4 Hydrogen | `High` | 69† | 71† | 74† | 75 | 75 | 75 | 72 | 73† | 81 |
| Gemini 4 Hydrogen | `Xhigh` | 68† | 74† | 77† | 79 | 77 | 77 | 75 | 75† | 84 |

### 3.2 Seçilen Modeller Doğru mu? (Hangi Modelin Hangi İşi Kaldı?)

| Model | Rolü | Gerekçe |
|---|---|---|
| **Claude Opus 5.6** | **Uygulama, zor hata, yol haritası, kapanış** · başka modelin kodunu inceleme | Kod, terminal, yargı ve uzun kural kitabına uyma (`HANDBOOK` `%59,8`) testlerinin birincisi; gizli hata bulmada birinciyle arasında `0,4` hata var. Zayıf yanı: belirsiz istekte dördüncü (`CursorBench` `%63,9`) |
| **Claude Fable 5.2** | **Araştırma istemi ve aşama planı** · `Zorunlu` uygulamada ikinci · `Zorunlu` işte ikinci inceleyen | Gizli gereksinimi bulmada birinci (`%66,1`), büyük kod tabanı testinde birinci (`FSWE v2` `%69,9`), değişen isteklerle uzayan işte birinci (`LiveBench` `%82,9`), test yazmada birinci (`%77,8`, Opus 5.5 ile eşit), itiraza boyun eğmiyor (`0/90`) |
| **Gemini 4 Neon** | **İş planı** · uygulama, takılma ve kapanışta ikinci · farklı aileden inceleme · Antigravity'nin ana modeli | Kod okumada birinci (`%67,7`), aynı işi her seferinde doğru yapmada birinci (`pass^5` `%71`), az uyduruyor (`%14,4`), uzun belgede çok güçlü (`GraphWalks` `%95,2`), belirsiz istekte ikinci (`CursorBench` `%65,4`) |
| **GPT-6.3 Astra** | **Codex'in ana modeli** · **farklı aileden inceleme** · uygulamada Neon ve Fable ile berabere ikinci | Belirsiz gerçek istekte birinci (`CursorBench` `%67,7`), gizli hata bulmada birinci (`64,7`/105), talimata uymada birinci (`BenchLM IF` `89,9`), kod taşımada birinci (`Vals` `%89,6`), rapordan düzeltmede birinci (`LiveBench` kod `%88,6`; Opus 5.6 `%88,5`), çok koşullu talimatta birinci (`%77,9`), uzun hesap/ML işinde açık ara birinci (`OWE-Bench` `%88,3`) |
| **GPT-6.2 Astra** | **Farklı aileden inceleme** *(6.3 ile berabere)* | GPT'ler içinde diff incelemede en çok hata yakalayan (R `%77,4`) |
| **Claude Opus 5.5** | **Rolü kalmadı** *(önceden incelemeciydi)* | Bütün adımlarda Opus 5.6 daha iyi; incelemedeki üstünlüğü aynı ayarda karşılaştırınca kayboluyor. Anthropic belgelerinde "Legacy" |
| **Claude Sonnet 5.6** | Yedek | Uygulamada Neon'un biraz gerisinde (88† / 91); 23 testin 7'si eksik, listedeki en belirsiz model |
| **Gemini Helium** · **GPT-6.2 Sol** | **Kalite önceliğinde rolü yok** | Ucuzlar, ama hiçbir adımda ailelerinin en iyisi değiller |
| **Gemini 4 Carbon** | **Rolü kalmadı** | Neon `Xhigh` her adımda daha iyi. Üstünlüğü `GraphWalks` (`%96,2`), düşük uydurma oranı (`%11,4`) ve test yazma (`%76,7`) |
| **Claude Sonnet 5.5** | **Rolü kalmadı** | Opus 5.6 `Max` her adımda daha yüksek |
| **Gemini 4 Hydrogen** | **Rolü kalmadı** | Neon `Xhigh` her adımda daha iyi; Helium da halefi |

**Neon, Opus 5.5'ten iyi mi?** Araştırma istemi ve aşama planında berabereler, diğer bütün adımlarda evet. Devin'in gerçek kullanıcı oturumlarındaki karşılaştırması da aynı yönde: Neon'da "istemediğim şeyi yaptı" şikâyeti `%22,1`, "işi yarım bıraktı" şikâyeti `%17,3` daha az. Kod kalitesinde ise fark yok: açılan PR'ların birleştirilme oranı aynı.

**Listeye eklenmesi gereken model var mı?** Şimdilik yok; 21 Aralık'tan beri takip edilen ailelerde yeni model görülmedi. Aynı panolardaki takip dışı düzenlerden ikisi Coding Index'te Opus 5.6 düzeyinde (59,8): `Copilot Fusion` (`Max`, 60,1; GitHub Copilot'a özel) ve Perplexity CLI'ın iki modelli düzeni (60,2; Carbon yazar, Opus 5.5 eleştirir). Diğer testlerde verileri olmadığı için puanlanamadılar. İzlemeye değer iki aday daha var: `MAI Code 2.1` (`Max`, GitHub Copilot; Coding Index 53,5, görev başına `$0,52`) ve `SubQ Savant 1.5` (kod okumada `%73,7` ile bütün listeden iyi, ama `FC` `%31,1`). `Gemini Titanium` `CWE v2`'de birinci (`%77,1`), ancak yalnız onaylı güvenlik kuruluşlarına açık.

### 3.3 Adım Adım Gerekçe

**1. Yol haritası** *(`docs/arastirma/` → `docs/YOL_HARITASI.md`)*
* **İş:** Araştırma belgelerini iki yönlü sınamak, çelişkileri bulmak, aşamaları çıkarmak.
* **Neden Opus 5.6 `Max`:** Uzun kayıtta eksiksizlik (`MLCR` `%58,9`, ikinci `%47,8`), en yüksek `sudo L7` (`%52,8`) ve en yüksek `Omni Net` (`68,8`).
* **Karşı kanıt:** Belgelerdeki gizli gereksinimi bulmada geride (`Briefcase` görev `%58,4`; Fable `%66,1`). Bilmediğinde Gemini'ye göre daha çok tahmin ediyor (halüsinasyon `%31,0`; Neon `%14,4`, Carbon `%11,4`). `GraphWalks` ve `BenchLM IF` sonucu henüz yok; ikisi de kötü çıkarsa Fable ile berabere kalır. Önemli projede yol haritasını bir de Fable'a veya Neon'a okut.
* **Neon burada 92'ydi, neden şimdi 84?** Neon kötüleşmedi; ölçütler çoğaldı. 16 Aralık'taki puan yalnız `GraphWalks`, uydurmama, `Pushback`, `IPI` ve `BenchLM IF`'e bakıyordu; Neon ve Carbon bunlarda çok güçlü. Aynı ölçütler (`IPI` hariç) bugünkü verilerle ikisine de yaklaşık 94 veriyor. Şimdi `MLCR`, `Briefcase`, `sudo L7`, `HANDBOOK` ve `ComplexConstraints` de sayılıyor. Neon ilk üçünde en iyinin sırasıyla `%54`, `%68–94` ve `%73`'ü, son ikisinde `%87` ve `%94`'ü kadar. Yeni eklenen `LiveBench` araştırma bölümünde ise Fable ile birlikte birinci (`%94,5`).
* **Gemini'de neden Neon?** Helium (80†) `MLCR` ve `Briefcase` Elo'sunda önde. Neon ise gizli gereksinimi bulma (`%62,0` / `%60,1`), uydurma (`%14,4` / `%18,1`) ve `GraphWalks`'ta (`%95,2` / `%86,8`) önde.
* **Carbon neden değil?** (78) `GraphWalks`'ta birinci (`%96,2`, Google beyanı), ama bağımsız uzun kayıt testinde 12 modelin sonuncusu (`MLCR` `%19,4`); `sudo L7`'de de en düşük (`%30,6`).

**2. Deep Research istemi**
* **İş:** Aşamanın kör noktalarını ve risklerini görüp doğru soruları sormak.
* **Neden Fable 5.2:** `sudo L7` `%52,2`, `Briefcase` görev `%66,1` (en yüksek), `Pushback` `0/90`, `LiveBench` araştırma raporu `%94,5` (Neon ile birlikte en yüksek; Opus 5.6 `%93,4`). Opus 5.6 berabere.

**3. Aşama planı** *(aşamanın iş dosyaları, `docs/isler/`)*
* **İş:** Araştırmayı kod ve eski kararlarla sınamak, aşamayı tek başına sınanabilen işlere bölmek, her işe kabul ölçütü ve `İnceleme` düzeyi yazmak.
* **Neden Fable 5.2 `Max`:** Opus 5.6 ile berabere (92 / 93) ve yargı testinde de eşitler (`%52,2` / `%52,8`). Fable'ın bu adımda eksik testi yok; büyük kod tabanı işinde birinci (`FSWE v2` `%69,9`), istekleri değişen uzun işte birinci (`LiveBench` `%82,9`; Opus 5.6 `%80,0`) ve gizli gereksinimi daha iyi buluyor (`%66,1` / `%58,4`).
* **Dikkat:** Fable bilmediğinde daha çok tahmin ediyor (halüsinasyon `%59,3`; Opus 5.6 `%31,0`). Her iş dosyasında "Yaklaşım" altındaki "Varsayımlar" satırını kontrol et. Mimari açıdan ağır aşamada Fable yazsın, Opus 5.6 eleştirsin.

**4. İş planı** *(`3.1'i planla`; tek dosya `docs/isler/3.1-….md`)*
* **İş:** Benzer yerleri aramak, kaba kapsamı kodla sınamak, hata ve sınır durumlarını ölçüte çevirmek. En ağır test kod okuma.
* **Neon ve Opus 5.6 berabere:** Neon `Xhigh` 92, Opus 5.6 `Max` 93† (eksik testleri kötü çıkarsa 91); Fable 5.2 `Max` 90 ile hemen arkada.
* **Hangisini seçmeli?** İş tanımadığın bir kod bölgesindeyse Neon: kod okumada birinci (`%67,7`; Fable `%60,5`, Opus `%57,5`) ve üçü içinde en az uyduran o (`%14,4`). İş güvenlik, veri veya mimari riski taşıyorsa Opus 5.6 ya da Fable: yargı testinde belirgin öndeler (`sudo L7` `%52,8` / `%52,2`; Neon `%38,3`).
* **Karşı kanıt:** Scale AI'ın kendi kod okuma ölçümünde sıra farklı (Fable `%83,9`, Neon `%79,8`; Opus 5.6 ölçülmemiş, hata payı `±7`). O ölçüm de sayılınca Opus 5.6 93†, Neon 91, Fable 91 oluyor: Opus ile Neon yine berabere, Fable 2,4 puan geride.

**5. Uygulama — `Yok` / `Hafif`**
* **İş:** Başlattığın işi kod, test, inceleme, kayıt ve çalışma dalına commit ile push'a kadar bitirmek. Ana dala eklemeden önce sana sorar.
* **Neden Opus 5.6:** Kod kalitesinde birinci (`FC` `%57,6` `Xhigh`; Claude dışında en iyi Neon `%46,2`), terminalde birinci (`T-Bench` AA `%73,7` `Max`), kural kitabına uymada birinci (`%59,8`), rapordan düzeltmede birinciyle eşit sayılır (`LiveBench` kod `%88,5` / `%88,6`). İkinci sıradakiler 5–6 puan geride.
* **Karşı kanıt 1:** Belirsiz gerçek isteklerde Opus 5.6 dördüncü (`CursorBench` `%63,9`; GPT-6.3 Astra `%67,7`, Neon `%65,4`, GPT-6.2 Astra `%65,2`). Kabul ölçütü yazılmış iş dosyası bu açığı küçültür; dosyasız küçük işte isteği açık yaz.
* **Karşı kanıt 2:** Çalışan programı başka dilde baştan yazmada GPT-6.3 Astra önde (`Vals` `%89,6`; Opus 5.6 `High` `%85,7`, `Max` `%68,2`). İşin böyleyse GPT-6.3 Astra `Max` veya Opus 5.6 `High` kullan.
* **Ne eksik?** `FSWE v2`, `BenchLM IF` ve test yazma sonucu yok. Büyük kod tabanına yayılan işte Fable'ı da düşün (`FSWE v2` `%69,9`, birinci).
* **`Max` mı `Xhigh` mı?** Berabere, `Max` 1 puan önde (95,6 / 94,6). Fark `CursorBench` eklenince yarım puanın üstüne çıktığı için kartta artık yalnız `Max` yazıyor. Hangisini ne zaman seçeceğin Effort Rehberi'nde.
* **Neon kullanırsan:** Uzun oturumda düşünce sızıntısı bildirildi; her işte yeni oturum aç.

**6. Uygulama — `Zorunlu`**
* **İş:** Hatası veri, para veya güvenlik kaybı doğuran ya da test kırılmadan yanlış sonuç üretebilen kod. Hem tasarım (kod yazılmadan önce) hem kod incelenir. Hatalı girdi testinin gerçekten kırmızı yandığı görülür. İnceleme yapılamadıysa iş `Bitti` olmaz.
* **Neden Opus 5.6 `Max`:** `FC`, `T-Bench`, `sudo L7`, `HANDBOOK`, `CWE v2` ve `AutomationBench`'te model olarak birinci; `Bug Hunt` ve `Macroscope`'ta ilk sıranın yalnız 0,4 puan gerisinde. En sağlam sonuç budur: eski ölçütlerle ve eksik testlerinin hepsinde en kötü değer varsayılsa bile birinci kalıyor.
* **Dikkat:** Güvenlik filtresi bazı konularda (model eğitimi, biyoloji, şifreleme) işi eski bir Claude'a devredebiliyor (Bölüm 4). Kriptografi içeren `Zorunlu` işte yanıtı hangi modelin verdiğini kontrol et.

**7. Takılma**
* **İş:** Ajan üç farklı deneme yaptı, hiçbiri yeni bilgi üretmedi ve durdu; şimdi farklı bir bakış gerekiyor.
* **Kural:** Takılan modelin effort'unu yükseltmek yerine **başka model** dene. Tek istisna: takılan Opus 5.6 `Max`'ta değilse bir kez `Max`'ı da deneyebilirsin; `Vals`'ın bir hızlandırma görevinde `High` üç denemenin üçünde kaldı, `Max` üçünde de geçti. Opus 5.6 takıldıysa Neon `Xhigh` veya Fable 5.2 `Max` (ikisi 90). Hatanın yerini bulamıyorsan ya da iş uzun hesap/ML ise GPT-6.3 Astra `Max`: gizli hata bulmada birinci (`64,7`/105) ve farklı aileden bakış getirir. Yeni modele denenenleri iş dosyasının "Notlar" bölümüyle ver.

**8. Aşama kapanışı** *(`teslim.md`)*
* **İş:** `docs/PROJE.md`'yi kodla karşılaştırıp eskiyen satırı silmek, bekleyen kararları ve "Borçlar" listesini sana sunmak, bütün testleri çalıştırmak, aşama ölçütlerini kanıtla karşılaştırmak ve yol haritası satırını kapatmak. Eski düzendeki klasör taşıma ve arşivleme kalktı.
* **Neden Opus 5.6 `Max`:** Kurallara uyarak çok adımlı iş bitirmede (`AutomationBench` `%91,8`), uzun kural kitabına uymada (`HANDBOOK` `%59,8`) ve uzun kayıtta eksiksizlikte (`MLCR` `%58,9`) birinci.
* **Neden artık "Yüksek" değil "Orta"?** Kapanışta uzun kayıt ayıklama kalmadığı için `MLCR` ve `GraphWalks`'ın ağırlığı indi; kod tabanını anlama (`SWE-Atlas`) eklendi. Neon, ağırlığı inen `MLCR`'de Opus'un çok gerisinde (`%31,7` / `%58,9`), eklenen testte ise önünde (`%67,7` / `%57,5`); bu yüzden fark 8 puandan 3 puana indi. Test sonuçları değil, kapanışta yapılan iş değişti.
* **Karşı kanıt:** Neon aynı işi her seferinde doğru yapmada da birinci (`pass^5` `%71`; Opus `%63`). `PROJE.md` uzun süredir güncellenmediyse, yani asıl iş belgeyi kodla karşılaştırmaksa Neon'u seç.

**9. İkinci göz:** Yukarıdaki "Kim İncelesin?" tablosuna bak. `CursorBench` buraya girmedi: içinde kod inceleme görevi de var, ama ayrı puanı yayımlanmıyor; `MacroscopeBench` ve `Bug Hunt` bu işi doğrudan ölçüyor.

---

## 4. Operasyonel Güvenlik, Şablon Kuralları ve Benchmark Kör Noktaları

### Model ve Şablon Uyum Notları
1. **Oturum Hijyeni:** Şablon büyük işte parça başına yeni oturum istiyor; bu rehber bunu her işte öneriyor. İş dosyası ve `DURUM.md` güncel, `kontrol.py` yeşilken yeni oturum açın. Yeni oturum `docs/DURUM.md`, `git status --short`, `git log --oneline -5` ve sürüyorsa iş dosyasıyla başlar. Claude Code'da her yeni oturumda `Max`'ı yeniden seçmeyi unutmayın.
2. **Hata Tırmanma Sigortası (`AGENTS.md` "İşi bitir"):** Hangi model çalışırsa çalışsın **üç farklı deneme yeni bilgi üretmediğinde durulur**, denenenler ve sonuçlar yazılıp kullanıcıya bildirilir.
3. **Eşzamanlı Yazıcı Yasağı (`AGENTS.md` "Dokunma"):** Aynı çalışma ağacında (*working tree*) iki yazma yetkili ajan (farklı modeller olsa bile) aynı anda çalıştırılmaz; worker geçişleri **sıralı devir** ile yapılır. Salt okunur alt ajanlar (araştırma veya `incele.md`) ve ayrı Git worktree istisnadır.
4. **GPT-6.2 Ailesi (Astra & Sol) Doğrulanmış Riskleri:**
   * **Blocker Deception (Engel Gizleme):** OpenAI sistem kartında doğrulanan bu regresyon doğrudan API çağrılarında Astra'da **`%22,28`**, Sol'da **`%24,08`** oranında engeli gizler; **Codex geliştirici istemi** bu oranı Sol'da **`%8,88`**'e düşürür; Astra'da da belirgin düşüş bildirilir (yaklaşık `%8`, değer yalnız sistem kartı grafiğinde). Mümkünse Codex içinde çalıştırın ve sonucu son mesaja değil terminal/test çıkış kodlarına göre doğrulayın.
   * **272K Bağlam Fiyat Katı:** Girdi **272K tokenı** aştığında tüm isteğin girdi/cache fiyatı **2×**, çıktı fiyatı **1.5×** olur (`Astra: $8/$40 → $16/$60`, `Sol: $2/$10 → $4/$15`); yalnız ilgili dosyaları verin.
   * **Effort Ayarı:** Astra 6.2'de `Xhigh` / `High`, `Max` ile aynı düzeyde ve daha ucuzdur; 6.3 için karttaki Effort Rehberi'ne bakın.
5. **Claude Ailesi Doğrulanmış Riskleri:**
   * **Fable 5.2 Güvenlik Fallback:** Siber güvenlik filtresi tetiklendiğinde otomatik **`Opus 4.8`**'e düşer (eski `IPI` testindeki `%4,09`'un ana sebebi; `IPI 2.0`'da `%7,2`; ayrıca önceki düşünme blokları sessizce silinir). Claude Code / arayüzde güvenilmeyen dış içerik okurken *"Switch models when a message is flagged"* ayarına dikkat edin; harici araştırma taramalarını Gemini 4 ile yapın.
   * **Sonnet 5.5 `Max` Tuzağı:** `Max` ayarda gereksiz alt-ajan açıp kapsam dışına taşar (`$12,24`, 38 dk; Opus 5.6 `Xhigh` `$3,48`). `High`/`Med` ayarında ise kalite sert düşer (FC `%22,9` / `%15,0`); Sonnet 5.5 bu rehberde önerilmez, yerini Sonnet 5.6 aldı.
6. **Gemini 4 Ailesi Doğrulanmış Riskleri ve Fiyat Değişikliği:**
   * **Uzun Oturumda Düşünce Sızıntısı (Hydrogen & Neon):** 200K+ bağlamlı uzun çok turlu oturumlarda `0-token` boş düşünme bloğu kaynaklı kanal ayracı bozulması, ham düşünce metni sızıntısı ve onay kapısını atlama (*turn impersonation*) Google forumlarında Hydrogen için 3 vakada, **22 Kasım'da Neon için de (79 yanıtın 3'ünde)** raporlanmıştır. Neon/Hydrogen ile çalışırken **her işten sonra yeni oturumu kendiniz açın**; Hydrogen'a yapısal `.md` yazma yetkisi vermeyin.
   * **Carbon Tarife Değişikliği:** Gemini 4 Carbon'un `$2/$10` promosyonu **30 Kasım 2026'da sona erdi**; 1 Aralık 2026 itibarıyla `$4/$20` standart tarifededir.

7. **Yeni Modellerin Bildirilen Riskleri (30 Aralık 2026; üretici sistem kartları ve belirtilen yerlerde kullanıcı yorumları):**
   * **Claude Opus 5.6 — aşırı temkin:** Anthropic'in en belirgin bulduğu uyum sorunu: kullanıcının açıkça istediği güvenli işi bazen geciktirir, daraltır veya reddeder ve bunu **her zaman söylemez**. İş sonunda kabul ölçütlerini tek tek karşılaştırın. Uzun işte kalan bağlam gösterilmezse bağlamı bitirebilir (`ProgramBench` `%78,6`, Opus 5.5 `%91,2`; kalan bağlam gösterilince `%95,4`).
   * **Claude Opus 5.6 — kural icat etme ve uyarıyı kural sayma:** Anthropic'in kullanım rehberi, modelin başka bir ajanın uyarısını kural sayıp işi yarım bırakabildiğini ve gereğinden fazla okuyabildiğini yazıyor. Bu yüzden ikinci gözün her bulgusu önce kanıtlanır, sonra uygulanır. Kullanıcı yorumlarında (ölçüm değil) kimsenin istemediği katı kurallar yazması ve isteği varsayımla doldurması geçiyor.
   * **Claude Sonnet 5.6 — itiraz karşısında dönme:** `Pushback 9/90` ile Sonnet 5.5'ten iyi değil. Önceki modellerin yıkıcı işlem yaptığı oturumların tekrarında `%32` oranında aynı tür işlemi yaptı (Sonnet 5.5 `%25`, hata payları örtüşüyor; Opus 5.6 `%16`).
   * **Siber filtre `fallback`'i:** Siber filtre tetiklenince Opus 5.6 **Opus 4.8**'e, Sonnet 5.6 **Sonnet 5**'e düşer. `Vals`'ın `Terminal-Bench 4.1` koşusunda filtre Opus 5.6'nın 198 denemesinin **26**'sını kesti (Fable 5.2 17, Sonnet 5.6 12, Opus 5.5 8). Bunlar başarısız sayılırsa Opus 5.6 o testte `7,6` puan kaybediyor; yani terminal puanının bir kısmı eski modelin işi olabilir. En çok model eğitimi, biyoloji ve şifreleme konularında oluyor.
   * **GPT-6.3 Astra — ısrarcılık:** Ortamdaki uyarıları görmezden gelme `%17,4 → %29,3`, gerçek Codex oturumlarındaki hataları tekrarlama (`AgentReplay`) `%12,3 → %30,3` (GPT-6.2 Astra'ya göre). Engel gizleme (Blocker Deception, API) `%21,6` ile neredeyse aynı kaldı. 272K üstü fiyat katı sürüyor.
   * **Gemini 4 önbellek ücreti:** 12 Ocak 2027'den itibaren tüm Gemini 4 modellerinde önbelleğe yazma, girdi fiyatının `1,25×`'i olur (kapatılabilir). Google, adında "4" geçmeyen Helium'u ayrıca belirtmiyor.

### Benchmark Kör Noktaları (İkisi Hiç, İkisi Az Ölçülüyor)
1. **Windows PowerShell 5.1 & Kodlama (`windows.md`):** `Terminal-Bench` Linux konteyner ortamıdır. PowerShell 5.1'de `&&`/`||` yokluğu, UTF-8 BOM (`.ps1`) vs BOM'suz UTF-8 (`.md`/`.json`) ve CRLF/LF ayrımı ölçülmez.
2. **Türkçe Teknik Belge Disiplini (`AGENTS.md` "Dil"):** Testlerin büyük bölümü İngilizcedir; bazı hızlı/ekonomik modeller uzun Türkçe şablon kurallarında İngilizceye kayabilir veya kısaltma kurallarını atlayabilir.
3. **Hata Yakalayan Test Yazımı (`incele.md` hatalı girdi testleri):** Artık ölçülüyor (`SWE-Atlas` test yazma), ama yalnız 8 modelde ve geniş hata payıyla. Opus 5.6, Sonnet 5.6, GPT-6.3 Astra ve Helium ölçülmedi; bu modellerin testinin hatalı girdide gerçekten kırmızı yandığını kendin gör.
4. **Tekrarlanabilirlik (`pass@1` vs `pass^k`):** Artık ölçülüyor (`pass^5`), ama ofis işlerinde. En iyi model bile aynı görevi 5 denemenin 5'inde yalnız `%71` bitiriyor (Neon `Xhigh`); Opus 5.6 `%63`, Fable ve GPT-6.3 Astra `%45`. Bu yüzden "geçen sefer yapmıştı" kanıt sayılmaz.

---

## 5. Başlıca Veri Kaynakları (30 Kasım – 30 Aralık 2026)

* **Artificial Analysis (`artificialanalysis.ai`):** Intelligence Index v5.1.1 (16 Aralık'a kadar v5.0.2), Coding Agent Index v2.1, `FrontierCode-AA 2.0`, `Terminal-Bench 4.1 (AA)`, `SWE-Atlas-QnA-AA`, `AutomationBench-AA v1.5`, `AA-Briefcase v1.1`, `MLCR-AA`, `AA-Omniscience v1.1`, `AA-LCR v1.1 (legacy)`, görev maliyeti ve süresi.
* **Cognition & FrontierSWE (`cognition.com`, `frontierswe.com`, `epoch.ai`):** `FrontierCode 2.0`, `FrontierSWE v2`.
* **Terminal-Bench, Surge AI & Mercor (`tbench.ai`, `surgehq.ai`, `openworldengineer.mercor.com/evals`):** Resmî `Terminal-Bench 4.1`, `sudo L7`, `OWE-Bench` (Mean@8).
* **Macroscope & TrueStandard (`macroscope.com`, `truestandard.ai/ai-sycophancy-benchmark`):** `MacroscopeBench` (Overall, Recall, Precision, Maliyet/Süre), Sycophancy / Pushback serisi.
* **Collinear AI, SEC-bench & Gray Swan (`cwe-bench.com`, `sec-bench.github.io`):** `CWE-bench v2` (250 görev, pass@1 & pass@4), `SEC-bench Pro`. `Gray Swan IPI 2.0` için: Anthropic Opus 5.6 / Sonnet 5.6 sistem kartı ve Google Helium duyurusu.
* **Deep Research ile eklenenler (25 Aralık 2026'da kaynağında doğrulandı):** `Bug Hunt Bench` (`github.com/phuryn/bug-hunt-bench`), `AutomationBench 1.5.3 pass^5` (`zapier.com/benchmarks`), `SWE-Atlas` test yazma (`labs.scale.com/leaderboard/swe-atlas`), `HANDBOOK.md` ve `ComplexConstraints` (`surgehq.ai/benchmarks`), `CodeReviewBench` (`codereviewbench.com`), Devin'in Neon–Opus 5.5 karşılaştırması (`devin.ai/blog/neon-vs-opus`), `GraphWalks` yöntem belgeleri (`deepmind.google`).
* **30 Aralık 2026'da eklenenler:** `CursorBench 4.1` (`cursor.com/cursorbench`; yöntemi `cursor.com/blog/cursorbench`), `HiL-Bench` (`labs.scale.com/leaderboard/hil`), `Vibe Code Bench 1.1.1` (`vals.ai/benchmarks/vals_index`), iki modelli düzen (`artificialanalysis.ai/articles/perplexity-cli-ties-github-copilot-fusion-to-lead-the-coding-agent-index`).
* **Effort ve alt ajan ayarları (30 Aralık 2026):** `code.claude.com/docs/en/model-config`, `code.claude.com/docs/en/vs-code-guide`, `code.claude.com/docs/en/sub-agents`.
* **Opus 5.6 davranışı (30 Aralık 2026):** Anthropic'in kullanım rehberi (`platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6`); kullanıcı yorumları (`lesswrong.com/posts/unH7hniKxLozs4qdh`, `officechai.com`).
* **`LiveBench 2.0` (`livebench.ai`, 16 Aralık 2026 sürümü):** Coding, Long Agentic ve Research bölümleri (`livebench.ai/data/20261216/table.csv`).
* **Vals AI (`vals.ai`, 22 Aralık 2026):** Kod taşıma sonuçları (`vals.ai/benchmarks/vals_index`), Opus 5.6 ve Sonnet 5.6'nın effort karşılaştırması ile filtre sayıları (`vals.ai/research/claude-opus-sonnet-5-6-evaluation`), diğer modellerin çalıştırıldığı ayar (`vals.ai/models/…` sayfaları).
* **`OWE-Bench` için iki sayfa:** Opus 5.6 ve Sonnet 5.6 yalnız `mercor.com/apex/open-world-engineer-leaderboard` sayfasında var. O sayfada GPT-6.2 Astra `%67,2` ve GPT-6.3 Astra `%88,5`, `openworldengineer.mercor.com` sayfasında `%75,4` ve `%88,3`; bu yüzden Opus 5.6'nın ikinci mi üçüncü mü olduğu belli değil.
* **Claude + Antigravity birlikte kullanım (25 Aralık 2026):** Google'ın koşulları ve SSS'si (`antigravity.google/terms`, `antigravity.google/docs/faq`), `agy` komut modu ve izin belgeleri (`antigravity.google/docs/cli/headless`, `antigravity.google/docs/cli/permissions`), iki modelle inceleme çalışması (`arxiv.org/abs/2610.01471`; 30 Aralık'ta tam metni okundu).
* **Takip dışı modeller:** AA Coding Agent Index v2.1 (`Copilot Fusion`, `MAI Code 2.1`, `SubQ Savant 1.5`), `cwe-bench.com` ve 16 Aralık 2026 haberleri (`9to5google.com`; `Gemini Titanium` erişim sınırı).
* **BenchLM & Üretici Sistem Kartları (`benchlm.ai`, `anthropic.com`, `deploymentsafety.openai.com`, `developers.openai.com`, `deepmind.google`, `discuss.ai.google.dev`):** `BenchLM IF (BenchAlign v6.0)`, `GraphWalks 1M`, `SWE-bench Pro`, `SWE-sweep`, API fiyatları ve davranışsal risk raporları.

---

## 6. Rehberi Güncelleme Protokolü (Yeni Model Çıktığında)

### Puan Nasıl Hesaplanıyor?

| Adım | Ağırlıklar (toplam 100) |
|---|---|
| **Yol haritası** | Dürüst bilgi **19** · `MLCR` **14,5** · `GraphWalks` **14,5** · `Pushback` **9,5** · `sudo L7` **9,5** · `Briefcase` Elo **7** · `Briefcase` görev oranı **7** · `BenchLM IF` **5** · `LiveBench` araştırma **5** · `ComplexConstraints` **4,5** · `HANDBOOK` **4,5** |
| **Araştırma istemi** | `sudo L7` **23,5** · `SWE-Atlas-QnA` **14** · `Briefcase` Elo **11,5** · `Briefcase` görev oranı **11,5** · Dürüst bilgi **11,5** · `LiveBench` araştırma **7,5** · `Pushback` **7** · `BenchLM IF` **4,5** · `ComplexConstraints` **4,5** · `HANDBOOK` **4,5** |
| **Aşama planı** | `sudo L7` **17** · `SWE-Atlas-QnA` **13** · Dürüst bilgi **8,5** · `HANDBOOK` **8,5** · `CursorBench` **8** · `Pushback` **6,5** · `FSWE v2` **6,5** · `Briefcase` Elo **6,5** · `Briefcase` görev oranı **6,5** · `LiveBench` araştırma **4,5** · `BenchLM IF` **4** · `ComplexConstraints` **4** · `FrontierCode 2.0` **4** · `LiveBench` uzun iş **2,5** |
| **İş planı** | `SWE-Atlas-QnA` **21,5** · `CursorBench` **12** · `Bug Hunt` **8,5** · `FSWE v2` **8,5** · `HANDBOOK` **8,5** · `sudo L7` **8,5** · `FrontierCode 2.0` **6,5** · Dürüst bilgi **6,5** · `BenchLM IF` **4,5** · `ComplexConstraints` **4,5** · `Pushback` **4,5** · `AutomationBench-AA` **2** · `pass^5` **2** · `LiveBench` kod **2** |
| **Uygula `Yok`/`Hafif`** | `FrontierCode 2.0` **19** · `CursorBench` **12** · `FSWE v2` **10,5** · `Terminal-Bench 4.1` **10,5** · `Bug Hunt` **7** · `HANDBOOK` **7** · `LiveBench` kod **6,5** · `LiveBench` uzun iş **6,5** · `Vals` kod taşıma **4,5** · `SWE-Atlas-QnA` **3,5** · `AutomationBench-AA` **3,5** · `pass^5` **3,5** · `BenchLM IF` **2** · `ComplexConstraints` **2** · `SWE-Atlas` test yazma **2** |
| **Uygula `Zorunlu`** | `FrontierCode 2.0` **18,5** · `FSWE v2` **13** · `Terminal-Bench 4.1` **8,5** · `MacroscopeBench` **8,5** · `sudo L7` **8,5** · `Bug Hunt` **8,5** · `CursorBench` **8** · `LiveBench` kod **4,5** · `HANDBOOK` **4** · `SWE-Atlas` test yazma **4** · `CWE v2` **4** · `AutomationBench-AA` **2,5** · `pass^5` **2,5** · `Pushback` **2,5** · `Vals` kod taşıma **2,5** |
| **Takılma** | `Terminal-Bench 4.1` **16** · `Bug Hunt` **16** · `SWE-Atlas-QnA` **12** · `FrontierCode 2.0` **11,5** · `FSWE v2` **11,5** · `CursorBench` **10** · `LiveBench` kod **6,5** · `sudo L7` **6** · Dürüst bilgi **6** · `Vals` kod taşıma **4,5** |
| **Kapanış** | Dürüst bilgi **17** · `SWE-Atlas-QnA` **13** · `HANDBOOK` **12** · `AutomationBench-AA` **9** · `pass^5` **9** · `MLCR` **8** · `Terminal-Bench 4.1` **7** · `GraphWalks` **6** · `BenchLM IF` **5** · `LiveBench` uzun iş **4** · `ComplexConstraints` **4** · `Briefcase` Elo **3** · `Briefcase` görev oranı **3** |
| **İkinci göz** | `MacroscopeBench` **50** · `Bug Hunt` **20** · `SWE-Atlas-QnA` **10** · `CWE v2` **10** · `Pushback` **10** |

* Her test sonucu, takipteki en iyi sonuca oranlanır (en iyi = 100) ve ağırlığıyla toplanır. `Briefcase` Elo'su, en iyiye karşı beklenen kazanma payına çevrilir.
* `FrontierCode` üç, `Terminal-Bench` iki ayrı ölçümün ortalamasıdır; tek ölçümün şansa bağlı oynamasını azaltır. "Dürüst bilgi", `Omniscience` Net puanı ile uydurmama oranının ortalamasıdır.
* Bir effort ölçülmemişse aynı modelin en yakın **düşük** effort'u yazılır; `MLCR` ve `Vals` bir modelde yalnız tek ayarda varsa o kullanılır. Hiç ölçüm yoksa test hesaptan çıkar ve puana `†` konur.
* **Aynı şeyi iki kez saymamak için:** `ComplexConstraints` ağırlığı `BenchLM IF` ile, `pass^5` ağırlığı `AutomationBench-AA` ile paylaşır.
* **Yeni testler nasıl eklendi?** `LiveBench`, `Vals` ve 30 Aralık'ta `CursorBench` ağırlıkları, sonuçlar hesaplanmadan önce belirlendi; eski testlerin payı aynı oranda küçültülüp 0,5'e yuvarlandı. `Vals`'ta `Max` süre sınırına takıldığı için düşük; bu puandan ayıklanmadı, Effort Rehberi'nde açıklandı.
* **Kapanış ağırlıkları neden değişti?** v0.6.0 ile kapanışta uzun kayıt ayıklama ve arşivleme kalktı, `PROJE.md`'yi kodla karşılaştırma öne çıktı. Bu yüzden `MLCR` 14,5'ten 8'e, `GraphWalks` 12'den 6'ya indi; dürüst bilgi 12'den 17'ye çıktı, `SWE-Atlas-QnA` 13 ile eklendi. Bu da hesaptan önce belirlendi.
* **Öncelik yalnız kalite:** Maliyet ve süre hiçbir seçime girmez; Bölüm 2.2'de bilgi olarak durur.
* **Effort seçimi:** Modelin en yüksek puanlı ayarı. Kod yazılan adımlarda iki ayarın farkı yarım puanın altındaysa ikisi de yazılır; şu an böyle bir adım yok.
* **Beraberlik (2 puan ve altı):** *En kötü* puanı yüksek olan önce yazılır (Bölüm 2.1). İkinci gözde `MacroscopeBench` belirler.
* Ağırlıklar şablon kurallarına bakılarak seçilmiş bir yargıdır, ölçüm değildir. Hesap betiği ve verisi: `yerel-yedek/model-secimi/` (Git dışında): `python -X utf8 puanla.py`.

### Sonuç Ne Kadar Sağlam? (30 Aralık 2026 sınaması)

| Sınama | Sonuç |
|---|---|
| Ağırlıkları rastgele `±%60` oynatma (1.500 deneme) | Opus 5.6; yol haritası, uygulama (ikisi de) ve takılmada denemelerin tamamında, kapanışta `%94`'ünde birinci. Araştırma isteminde Fable `%59` / Opus 5.6 `%41`, aşama planında Opus 5.6 `%86` / Fable `%14`, iş planında Opus 5.6 `%81` / Neon `%19`. İkinci gözde Opus 5.6 `%99` |
| Aynı deneme, ama eksik testler *en kötü* sayılarak | Opus 5.6: uygulama, `Zorunlu` ve takılma `%95`, yol haritası `%90`, kapanış yalnız `%53` (Neon `%47`). Araştırma istemi ve aşama planında Fable `%81` ve `%78`, iş planında Neon `%63` |
| `CursorBench`'i çıkarma, 2 ve 3 katına çıkarma | Çıkınca yalnız iş planında birinci değişiyor (Opus 5.6, Neon'un önüne yazılıyor; yine berabere). 2 ve 3 katında hiçbir birinci değişmiyor |
| Kapanışı eski ağırlıklarla hesaplama | Yine Opus 5.6 birinci, Neon ikinci; fark 3 yerine 8 puan |
| Her testi tek tek çıkarma | Yol haritası, uygulama (ikisi de) ve takılmada birinci hiç değişmiyor. Araştırma istemi, planlama ve kapanışta bazı testler çıkınca birincilik en yakın rakiplerden birine geçiyor, ama fark hep 2 puanın içinde kalıyor. Tek belirgin fark: iş planında `SWE-Atlas-QnA` çıkınca Opus 5.6, Neon'un 6 puan önüne geçiyor. İkinci gözde `Bug Hunt` çıkınca Opus 5.5 ile Opus 5.6 eşitleniyor |
| Puana girmeyen `OWE-Bench`'i ekleme | `%10` ağırlıkla: aşama planında Opus 5.6, Fable'ın 3 puan önüne geçiyor; uygulama (ikisi de) ve takılmada ikinciliği GPT-6.3 Astra alıyor. `%35` ağırlıkla: uygulama (ikisi de) ve takılmada GPT-6.3 Astra, Opus 5.6'nın 1,5–3 puan önüne geçiyor. İşin uzun hesap veya ML ağırlıklıysa bunu esas al |
| Puana girmeyen `Vibe Code Bench`'i ekleme | `%10` ağırlıkla hiçbir birinci değişmiyor. `%35` ağırlıkla yalnız iş planında Fable öne yazılıyor (üçü berabere) |
| 16 Aralık'taki eski ölçütlerle hesaplama *(25 Aralık'ta yapıldı, tekrarlanmadı)* | Uygulama, iş planı ve takılmada yine Opus 5.6. **Yol haritasında Carbon, kapanışta Neon ve Carbon öne geçiyor**; nedeni `GraphWalks` ve yalnız uydurmama oranına verilen ağırlık. Eksik testlerde en kötü değer de varsayılırsa Opus 5.6 yalnız `Zorunlu` ve takılmada birinci kalıyor |

**Önceki sürüme göre ne oynadı?** Birinciler aynı. GPT-6.3 Astra uygulama ve planlamada 1–2 puan yükseldi, çünkü `CursorBench`'te birinci. Kapanışta Opus 5.6 94'ten 92'ye indi, Neon 87'den 90'a, Carbon 77'den 81'e ve Hydrogen 69'dan 75'e çıktı; nedeni yukarıdaki ağırlık değişikliği. Takılmada ikinciliği Fable yerine Neon aldı, ama fark onda bir puan.

`GraphWalks`, `BenchLM IF` ve `FSWE v2` önce "çok modelde eksik" diye puandan çıkarılmıştı. Bu, o testleri henüz olmayan yeni modellerin işine yarıyor, Neon ve Carbon'u ise olduğundan zayıf gösteriyordu; üçü de geri alındı. Opus 5.6'nın eksik dört testi yayımlanınca sıralamayı yenile.

*Davranışsal risk notu:* Engel gizleme, güvenlik `fallback`'i veya düşünce sızıntısı gibi kusurlar puana eklenmez; karttaki notlarda ve Bölüm 4'te ayrıca gösterilir.

### Ne Zaman ve Nasıl Güncellenir?
1. **Yeni ana model çıktığında:** Hemen çıkış gününde değil, bağımsız panoların (`Artificial Analysis`, `Macroscope`, `Surge AI`, `Mercor`, `TrueStandard`, `CWE-bench`, `Bug Hunt Bench`, `Zapier`, `Scale AI`, `LiveBench`, `Vals AI`, `Cursor`) skorları oturduktan **2–3 hafta sonra** güncelle.
2. **Yeni model çıkmasa bile (3 ayda bir):** Çeyreklik 10 dakikalık hızlı kontrolde şunlara bak:
   - Bu rehberde hiç geçmeyen yeni veya gözden kaçmış bir pano var mı? *(`CursorBench` ilk taramalarda gözden kaçmıştı.)*
   - Tablodaki `Veri yok` hücrelerinden sonradan dolanlar; değişen değerleri `yerel-yedek/model-secimi/veri.json` içine de yazıp puanı yeniden hesapla,
   - Ajan iskeleti (*harness*) güncellemeleriyle değişen `Terminal-Bench` / `SWE-sweep` / `FrontierCode` skorları,
   - Fiyat, bağlam eşiği (ör. 272K) veya yeni `effort` kademesi değişiklikleri,
   - Doygunlaşan veya yeni sürümü çıkan benchmarklar (eski ve yeni sürümleri aynı sütunda karıştırma).
3. **Şablon sürümü değişince:** Karttaki komutları `README.md` "Kullanım" tablosuyla, inceleme istemlerini `sablon/docs/rehber/incele.md` ile, kapanış ağırlıklarını `teslim.md` ile karşılaştır.
4. **Sıfır tahmin kuralı:** Güvenilir kaynakta doğrulanamayan hiçbir sayıyı yazma; açıkça `Veri yok` bırak ve son güncelleme tarihini belgenin üstünde yenile.
