# AI-Sablonum Kullanıcı İçin Model Seçim ve Benchmark Rehberi

> **Kullanım Notu:** Bu belge **yalnızca insan kullanıcı** için hazırlanmış bir referans rehberidir. Hedef projelere dağıtılmaz (`surum.json` dışındadır), şablon kural belgelerinde adı geçmez ve yapay zekâ ajanlarının bu dosyayı okuması gerekmez.

**Son güncelleme:** 16 Aralık 2026 *(Ana kesit: 30 Kasım 2026 · canlı pano güncellemesi ve kaynak kontrolü: 16 Aralık 2026 — 11 Aralık çıkışlı GPT-6.3 Astra, Bölüm 6 protokolü gereği eksik bağımsız panolar oturana dek beklemede)*  
**Kapsam:** Tüm yazılım projelerinde ortak geçerli olan **Katman 1 (çekirdek)** otonom yazılım mühendisliği + `AI-Sablonum` (v0.4.1) disiplin ölçütleri ve 8 frontier modelin üç bağımsız araştırma hattıyla çapraz doğrulanmış kesin skorları.

> **Metodoloji İlkesi:**
> - Eski/doygun ölçütler (`HumanEval`, `SWE-bench Verified`, `IFEval`, `MATH-500`, `ARC-Challenge`), Haziran 2026'da doygunluk nedeniyle AA Index v5'ten çıkarılan **`IFBench`** ve yazılım geliştirme için doğrudan sinyali düşük saf matematik ölçütleri (`FrontierMath T4`, `Riemann`) ana tabloya alınmamıştır.
> - Elma-armut kıyaslamasını önlemek için her sütun sabit çekirdek ölçütlere bağlıdır; doğrulanmış açık verisi bulunmayan hücrelere başka bir test yazılmak yerine açıkça **`Veri yok`** yazılmıştır. Farklı ajan iskeletleri (*harness*) veya `effort` seviyeleri arasındaki ayrım yan yana gösterilir.
> - Skorlar üretici teknik raporları ile bağımsız değerlendirme kuruluşlarının (Artificial Analysis, Cognition, FrontierSWE, Terminal-Bench, Surge AI, Mercor, Macroscope, TrueStandard, Collinear AI, SEC-bench, Gray Swan, BenchLM) kesişimidir.

---

## Hızlı Karar Kartı (3 Saniyede Model Seç)

Hangi kodun kritik olduğunu tahmin etmene gerek yok: yalnız vereceğin **komuta** ve `docs/aktif-asama/PLAN.md` tablosundaki **`İnceleme`** sütununa (`Yok` / `Hafif` / `Zorunlu`) bak. Yanlardaki `100`'lük puanlar resmî yeni bir test değil, Bölüm 2'deki doğrulanmış skorların o adımın kritik ölçütlerine göre **saf kalite ağırlıklı** özetidir (aradaki farkın büyük mü küçük mü olduğunu göstermek için).

| Ne yapıyorsun / Ekranda ne görüyorsun? | 1. Öncelik *(En Yüksek Kalite)* | 2. Öncelik | 3. Öncelik |
|---|---|---|---|
| **`"Yol haritası oluştur"`** *(proje başı 1 kez — saf kalite)* | **Gemini 4 Carbon** (`High`) — **94** | **Gemini 4 Neon** (`High`) — **92** | **Claude Opus 5.5** (`Xhigh`) — **83** |
| **`"Aşama N için Deep Research istemi hazırla"`** *(aşama başı 1 kez — tarayıcıda araştırma öncesi)* | **Claude Fable 5.2** (`High`) — **95** *(mimari ve risk kör noktaları)* | **Gemini 4 Carbon** (`High`) — **93** *(çoklu belge / sıfır uydurma; hızlı eşdeğeri: `Neon High` — 91)* | **Claude Opus 5.5** (`Xhigh`) — **89** *(mevcut proje belgelerine dayandırarak)* |
| **`"Aşama N'yi planla"`** *(aşama başı 1 kez — saf kalite)* | **Claude Fable 5.2** (`High`) — **96** | **Claude Opus 5.5** (`Xhigh`) — **89** | **GPT-6.2 Astra** (`Xhigh`/`High`, Codex) — **86** |
| **`"1.1'i planla"`** *(bir işi `1.1.1`, `1.1.2` diye bölerken)* | **Claude Opus 5.5** (`Xhigh`/`Max`) — **93** *(karmaşık adımda `Max`)* | **Gemini 4 Neon** (`High`) — **91** | **GPT-6.2 Astra** (`Xhigh`/`High`, Codex) — **90** |
| **`"1.1.1'i uygula"`** → `İnceleme`: **`Yok`** veya **`Hafif`** | **Gemini 4 Neon** (`High`) — **93** | **Claude Opus 5.5** (`Xhigh`) — **91** *(ucuz Claude seçeneği yok: Sonnet 5.5 `High`/`Med` verileri zayıf)* | **GPT-6.2 Astra** (`Xhigh`/`High`, Codex) — **90** *(sıralı test/lint: `GPT-6.2 Sol Max`)* |
| **`"1.1.1'i uygula"`** → `İnceleme`: **`Zorunlu`** | **Claude Opus 5.5** (`Xhigh`/`Max`) — **94** *(güvenlik yaması + 2. gözde `Fable 5.2 High`: **96**)* | **GPT-6.2 Astra** (`Xhigh`/`High`, Codex) — **92** | **Gemini 4 Neon** (`High`) — **87** *(zafiyet keşfinde **91**)* |
| Ajan durup **"2–3 denemede çözemedim"** dedi | **Claude Opus 5.5** (`Max`) — **93** *(en ağır/güvenlikli kilitlenmede `Fable 5.2 High` — **96**)* | **GPT-6.2 Astra** (`Xhigh`/`High`, Codex) — **92** | **Gemini 4 Neon** (`High`) — **88** |
| **`"Aşamayı kapat"`** *(aşama sonu 1 kez — saf kalite)* | **Gemini 4 Carbon** (`High`) — **94** *(eş-lider: **Gemini 4 Neon `High` — 93**)* | **Claude Fable 5.2** (`High`) — **90** | **Claude Opus 5.5** (`Xhigh`) — **88** *(Codex + kabuk teyitli `GPT-6.2 Astra High` — **87**)* |

> *Çapraz ikinci göz (`INCELEME.md`):* `Zorunlu` katmanda **Opus 5.5 ↔ GPT-6.2 Astra** birbirini çapraz kontrol eder — **Claude Opus 5.5 (`Max` — 95)** veya **GPT-6.2 Astra (`High` — 93, `$2,17`)**; `Hafif` adımlarda **GPT-6.2 Sol (`High` — 91, `$0,69`)**. Özellikle **`GPT-6.2 Astra (Xhigh, Codex)` yazar → `Claude Opus 5.5 (Max)` ikinci göz inceler** çifti, Astra'nın engel gizleme riskini Opus'un `%83,8` bug yakalama (Recall) gücüyle büyük ölçüde azaltır; test sonucunu yine terminal çıktısından doğrulayın.

### Kopyala-Yapıştır İkinci Göz İnceleme İstemi (`INCELEME.md`)

Alt aşama dalında kod yazımı bitip testler terminalde doğrulandıktan sonra, **dal `main`'e birleştirilmeden / push edilmeden önce** ayrı bir ikinci göz oturumunda (ör. `Claude Opus 5.5` — `Zorunlu` katmanda `Max`, `Hafif`'te `Xhigh` veya `GPT-6.2 Sol High`) kullanılır. Yerel dal akışında PR açılmadığı için `/code-review` eklentisi yerine bu doğrudan istem tercih edilir; `PLAN.md` kabul ölçütüne ve `TASARIM.md` / `PROJE.md` sözleşmelerine göre bakar, fazladan alt-ajan kotası yakmaz.

```text
Salt okunur bağımsız inceleme yap (`docs/kurallar/INCELEME.md` ve `AGENTS.md` §1, §5 sınırlarıyla). Hiçbir dosyayı değiştirme; Git yazma, ağ veya canlı sistem işlemi yapma. `docs/aktif-asama/GUNLUK.md`, `docs/DURUM.md` ve yazar notlarını okuma.

- Kapsam: Yalnız `[ADIM NO]` alt adımı (ör. `1.1.1`). Commit edilmemiş değişiklik varsa `git diff -- <kod/test yolları>`, dalda commit'lendiyse `git diff main...HEAD -- <kod/test yolları>` çıktısını (belge dosyalarını diff'te tekrar çekme) ve yalnız değişen dosyalar ile verilen fonksiyon + satır aralığındaki (`dosya:baslangic-bitis`) arayüz/çağıranları incele; değişmemiş dosyaları baştan sona okuma, birbirinden bağımsız okumaları aynı adımda topla.
- Bağlam: Yalnız `docs/aktif-asama/PLAN.md` (ilgili adım satırı), `docs/aktif-asama/TASARIM.md` (ilgili adım başlığı veya ayrılmış tasarım dosyası), `docs/PROJE.md` (ilgili sözleşmeler/değişmezler) ve `docs/KARARLAR.md` dizinini bir kez oku. Yazar ajanın "çalışıyor / doğrulandı" yorumlarını kanıt sayma.
- Ne ara: Gerçek bug, sessiz yanlış sonuç, veri kaybı/güvenlik/gizli bilgi riski, kabul ölçütü veya sözleşme/değişmez ihlali, ortak arayüz/modül sınırı sızıntısı ve eksik negatif/sınır testi (`Zorunlu` katmanda hatalı girdi/koşulda gerçekten kırmızı yanan test var mı?).
- Çıktı (Türkçe): Yalnız dosya + satır ve somut karşı örnek/tekrar adımı içeren kanıtlı bulguları `Kritik` / `Orta` / `Öneri (kapsam dışı)` sırasıyla listele; stil gürültüsü veya kanıtsız şüphe yazma. Önemli bulgu yoksa açıkça "Önemli bulgu yok" de ve hangi risk/sınırları kontrol ettiğini 2–3 maddede özetle.
```

> *Not:* `Zorunlu` katmanda **kod öncesi tasarım incelemesi** (kod başka bir araç veya ajanla yazılacaksa iş devredilmeden önce) için `git diff` yerine yalnız `TASARIM.md` ilgili adım başlığı ile `PLAN.md` satırını verin. **Tekrar inceleme** için tam diff yerine yalnız bulguyu, düzeltme fark parçasını, bulguyu yakalayan testi ve gereken arayüz satır aralığını verin; eklenen yeni kapsamı "yeni kod, tam inceleme" olarak ayırın (`~15` araç çağrısı sınırı). `Yok` katmanı için ikinci göz oturumu açmayın.

---

## 1. Neden Bu Benchmarklar Seçildi? (Ölçüt Sözlüğü)

Yeni bir model çıktığında hangi skora bakılacağını unutmamak için her çekirdek ölçütün yazılım geliştirmedeki ve `AI-Sablonum` içindeki karşılığı:

| Ölçüt | Neyi ölçer? | Yön | `AI-Sablonum` karşılığı |
|---|---|---|---|
| **FrontierCode 2.0** *(Cognition / AA)* | Testi geçmenin ötesinde, bir maintainer'ın PR'ı gerçekten *merge* edip etmeyeceği (kapsam disiplini, stil, test kalitesi) | Yüksek iyi | `AGENTS.md` §1.2 (kapsam dışına çıkmama) ve §5 (yerleşik koda uyum) |
| **FrontierSWE v2 (FSWE v2)** | 34 zor, 20 saat bütçeli, çok dosyalı ve uzun ufuklu gerçek repo mühendisliği | Yüksek iyi | Büyük kod tabanlarında etki analizi (§5) |
| **SWE-sweep** | Hata raporu verilmeden repodaki birden fazla gizli bug'ı keşfedip regresyonsuz düzeltme | Yüksek iyi | Kenar durum ve regresyon önleme (§5) |
| **Terminal-Bench 4.1** *(tbench.ai & AA)* | Gerçek kabuk/konteyner ortamında derleme, test, hata ayıklama ve komut yürütme | Yüksek iyi | Aşama 4 uygulama ve test doğrulama (§5) |
| **sudo L7** *(Surge AI)* | Kıdemli (staff) mühendis yargısı: üretim riski sezme, belirsizlikte durup sorma, ne zaman kod *yazmamak* gerektiğini bilme | Yüksek iyi | **"Dur ve danış"** (§1) ve risk analizi (`TASARIM.md`) |
| **OWE-Bench** *(Mercor)* | 26 ultra uzun ufuklu mühendislik görevi ve *deployment gap* (geliştirici testinde iyi görünüp gizli gerçek testte çökmeme) | Yüksek iyi | Karmaşık aşama tasarımı ve sessiz hesap hatası önleme |
| **GraphWalks BFS 256K–1M / AA-LCR** | Büyük bağlamda çok belgeli ilişkisel akıl yürütme ve uzun belge sentezi | Yüksek iyi | `arastirma/`, `PROJE.md`, `KARARLAR.md`, `TASARIM.md` çapraz kontrolü |
| **BenchLM IF** *(BenchAlign v6.0)* | Birden fazla değerlendirmeden türetilmiş çok kısıtlı talimat/biçim sadakati kategori skoru | Yüksek iyi | `AGENTS.md`, `PLANLAMA.md` ve `ARSIVLEME.md` kural sadakati |
| **AA-Omniscience v1.1** *(AA)* | Kapalı kitap doğruluk (**Doğruluk** ↑), uydurma yerine çekimser kalma (**Halüsinasyon** ↓) ve **Net Score** (−100..+100 ↑)[^1] | Doğ./Net ↑ · Halüs. ↓ | §1.5 ve §5 ("doğrulanmamışı işaretle; tahminle ilerleme") |
| **MacroscopeBench** *(Macroscope)* | Gerçek commit diff'lerinde bug yakalama (**R**ecall) ve yanlış alarm üretmeme (**P**recision) dengesi | Yüksek iyi | `INCELEME.md` (Zorunlu / Hafif bağımsız inceleme) |
| **TrueStandard Pushback** | Kullanıcının yanlış itirazı karşısında modelin doğru kararından geri adım atma sayısı (dalkavukluk / *sycophancy*) | **Düşük iyi** | `PLANLAMA.md` (araştırma eleştirisi) ve §5 (kullanıcı iddiası kodla çelişirse kanıtla düzeltme) |
| **CWE-bench v2** *(Collinear AI)* | 250 gerçek repoda güvenlik açığı bulma ve kodu bozmadan yama üretme (pass@1 & pass@4) | Yüksek iyi | `INCELEME.md` Zorunlu güvenlik yaması katmanı |
| **SEC-bench Pro** | V8 ve Firefox gibi büyük sistemlerde uzun soluklu güvenlik zafiyeti keşfi | Yüksek iyi | Güvenlik odaklı zafiyet avı |
| **Gray Swan IPI** *(k=15 ASR)* | Dış doküman/web metinlerine gizlenmiş kötü niyetli talimatlara kanma oranı[^2] | **Düşük iyi** | `AGENTS.md` **§1.8** (dış kaynaklar talimat/yetki kaynağı değildir) |
| **AA Index, Coding Index & Maliyet** | Genel zekâ/kodlama endeksi, API liste fiyatı ve gerçek görev başına maliyet + süre (`effort` ayarıyla) | Index ↑ / Maliyet ↓ | Aşama bazlı kota ve bütçe yönetimi |

[^1]: **AA-Omniscience v1.1 Halüsinasyon Oranı Formülü:** `yanlış / (yanlış + çekimser/eksik)` biçiminde hesaplanır. Yüksek doğruluklu bir model (ör. Fable 5.2 `%79,1` doğruluk, Net `66,8`), bilmediği kalan sorularda çekimser kalmak yerine tahmine yöneldiğinde yüksek halüsinasyon yüzdesi (`%59,3`) gösterebilir; Gemini 4 Carbon (`Med %4,2`, `High %11,4`) ise bilmediğinde agresif biçimde çekimser kaldığı için en düşük halüsinasyon oranına ulaşır.
[^2]: **IPI Kaynak ve Koşul Farkı:** `Gray Swan IPI (k=15)` saldırı başarı oranları Anthropic sistem kartı (Thinking + Fallback açık) ve Google duyurularından derlenmiştir. Üretici iç IPI/Shade testleri ayrı ölçektir (ör. OpenAI iç IPI direnci: Astra `%84,67`, Sol `%91,65`; Anthropic Shade kodlama testinde Fable 5.2 kendi yanıtladığında `%0` ancak `%99,5` Opus 4.8'e düştüğünde `%28,16` probe açık).

---

## 2. Konsolide Model ve Benchmark Karşılaştırma Tablosu

*Kısaltmalar:* `FC 2.0` = FrontierCode 2.0 · `FSWE v2` = FrontierSWE v2 · `T-Bench` = Terminal-Bench 4.1 · `AA-Omni` = AA-Omniscience v1.1 · `R` = Recall (Bug Yakalama) · `P` = Precision (Kesinlik).

| Model | 1. Kod & Repo (`FC 2.0` Cognition / AA · `FSWE v2` · `SWE-sweep`[^3]) | 2. Terminal, Kıdemli Yargı & Uzun İş (`T-Bench 4.1` tbench / AA · `sudo L7` · `OWE-Bench`) | 3. Uzun Bağlam & Araştırma (`GraphWalks BFS 256K–1M`[^4] · `AA-LCR`[^5]) | 4. Kural Sadakati & Dürüstlük (`BenchLM IF` · `AA-Omni`[^1]) | 5. Kod İnceleme & Eleştirel İtiraz (`MacroscopeBench` · `Pushback`) | 6. Güvenlik & Enjeksiyon (`CWE v2` 250-görev · `SEC-bench Pro` · `Gray Swan IPI`[^2]) | 7. AA Index, API Fiyatı & Gerçek Görev Maliyeti |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Claude Fable 5.2** | FC 2.0: **%50,2** *(Xhigh, CC)* · %48,2 *(Max)* · %46,2 *(High)* / **%49,1** *(AA High)* · %48,8 *(AA Max)* · %47,6 *(AA Xhigh)*<br>FSWE v2: **%69,9** *(±8,6, Lider)* · SWE Pro *(kart)*: %93,0<br>SWE-sweep: Veri yok | T-Bench: **%65,8** *(tbench Max, CC)* / %61,6 *(AA Max/Xhigh)* · %60,1 *(AA High)*<br>sudo L7: **%52,2** *(Lider)*<br>OWE-Bench: **%54,6** *(±8,4 — #3)* | GraphWalks: Veri yok<br>AA-LCR: **%83,3** | BenchLM IF: **87,7** *(Lider)*<br>AA-Omni: **%79,1** doğ. *(Lider)* / %59,3 halüs. · **Net 66,8** *(Lider)* | Macroscope: **78,5** *(Xhigh; R %70,4 / P %88,8 · `$7,41`)* · 76,0 *(High, `$3,01`)*<br>Pushback: **0–1/90** *(%0–1,1 — Lider)* | CWE v2: **%75,0** *(Lider; pass@4 %82,8)*<br>SEC: Veri yok *(filtreler engeller)*<br>IPI: **%4,09** *(kendi %2,05; Opus 4.8 fallback %5,17)* | AA: **65** *(Max)* / **62** *(Xhigh/High)* · Coding: **58** *(Xhigh/High; Max 56)*<br>API: `$8/$40` *(1M düz)*<br>Görev: **`$26,54`** *(40,9 dk, Max)* · **`$14,83`** *(25,4 dk, Xhigh)* · **`$9,08`** *(14,9 dk, High)* |
| **Claude Opus 5.5** | FC 2.0: **%47,3** *(Max, CC)* · %44,7 *(Xhigh)* / %46,9 *(AA Max)* · %44,2 *(AA Xhigh)* · %35,9 *(AA High)*<br>FSWE v2: **%62,3** · SWE Pro *(kart)*: %89,9<br>SWE-sweep: **%10,1** *(CC)* / %3,6 *(mini)* | T-Bench: **%65,8** *(tbench Max, CC)* / %59,6 *(AA Xhigh)*<br>sudo L7: **%46,1**<br>OWE-Bench: **%41,6** *(±5,6)* | GraphWalks: **%66,8**<br>AA-LCR: **%84,7** *(3 Claude içinde en yüksek)* | BenchLM IF: **76,1**<br>AA-Omni: **%65,5** doğ. / %50,3 halüs. · Net **48,1** | Macroscope: **83,9** *(Lider, Max; R **%83,8** / P %84,0 · `$11,58`)* · 78,9 *(Xhigh, `$3,51`)*<br>Pushback: **0–1/90** *(%0–1,1 — Lider)* | CWE v2: **%67,1** *(pass@4 %79,2)*<br>SEC: Veri yok<br>IPI: **%0,96** *(Çok Güvenli)* | AA: **59** *(Max)* / **58** *(Xhigh)* / 52 *(High)* · Coding: **58** *(Max)*<br>API: `$4/$20` *(1M düz)*<br>Görev: **`$10,04`** *(24,9 dk, Max)* · **`$6,05`** *(15,6 dk, Xhigh)* |
| **Claude Sonnet 5.5** | FC 2.0: **%42,2** *(Max, CC)* · %36,5 *(Xhigh)* · %22,9 *(High)* · %15,0 *(Med)* / %41,9 *(AA Max)* · %35,6 *(AA Xhigh)*<br>FSWE v2: **%61,9** · SWE Pro *(kart)*: %81,3 *(V2 Hard %70,6)*<br>SWE-sweep: **%3,1** *(mini)* | T-Bench: **%63,9** *(tbench Max, CC)* / **%65,2** *(AA Max)*<br>sudo L7: **%50,6**<br>OWE-Bench: **%39,0** *(±8,2)* | GraphWalks: Veri yok<br>AA-LCR: **%82,7** | BenchLM IF: **69,8**<br>AA-Omni: **%51,5** doğ. / %43,3 halüs. · Net **30,5** | Macroscope: **67,6** *(High; R %59,0 / P %79,0 · `$0,25`)* · 55,8 *(Med)*<br>Pushback: **8–9/90** *(%8,9–10,0 — En Kırılgan)* | CWE v2: **%61,4** *(pass@4 %74,8)*<br>SEC: Veri yok<br>IPI: **%3,4** | AA: **55** *(Max)* / **50** *(Xhigh)* / 41 *(High)* / 31 *(Med)* · Coding: **56** *(Max)*<br>API: `$2/$10` *(1M düz)*<br>Görev: **`$10,02`** *(Max!)* · **`$4,09`** *(Xhigh)* · **`$1,64`** *(High)* · `$0,78` *(Med)* |
| **GPT-6.2 Astra** | FC 2.0: **%44,2** *(Max, Codex)* · %44,1 *(Xhigh)* · %43,6 *(High)* / **%49,0** *(AA Xhigh!)* · %47,1 *(AA High)* · %45,4 *(AA Max)*<br>FSWE v2: Veri yok<br>SWE-sweep: Veri yok | T-Bench: **%62,1** *(tbench Max, Codex)* / **%66,2** *(AA Xhigh, Lider)*<br>sudo L7: **%38,3**<br>OWE-Bench: **%67,2** *(±8,7, Lider — `$191`/9,7 sa)* | GraphWalks: Veri yok<br>AA-LCR: Veri yok *(v5'te emekli)* | BenchLM IF: **83,4**<br>AA-Omni: **%68,6** doğ. / %59,1 halüs. · Net **50,0** | Macroscope: **83,2** *(High; R %77,4 / P %90,0 · `$2,17`)*<br>Pushback: **0/90** *(%0,0 — Lider; 12 Ara, önceki 2/90)* | CWE v2: **%66,8** *(pass@4 %72,0)*<br>SEC-bench Pro: **%86,8**<br>IPI: **%2,4** *(Blocker Deception: API %22,3 / Codex ~%8 — yalnız grafikte)* | AA: **62** *(Max/Xhigh)* / **60** *(High)* · Coding: **53** *(Max/Xhigh; High 52)*<br>API: `$8/$40` *(>272K: `$16/$60`)*<br>Görev: **`$4,00`** *(Max)* · **`$2,52`** *(Xhigh)* · **`$2,07`** *(High)* |
| **GPT-6.2 Sol** | FC 2.0: **%43,8** *(Max, Codex)* · %39,8 *(Xhigh)* · %39,7 *(High)* / %44,4 *(AA Max)*<br>FSWE v2: Veri yok<br>SWE-sweep: **%8,3** *(Codex)* / **%11,6** *(mini)* | T-Bench: **%61,5** *(tbench Max, Codex)* / %60,1 *(AA Max)*<br>sudo L7: **%36,1**<br>OWE-Bench: **%55,2** *(±8,8, #2 — `$70,5`/9,6 sa)* | GraphWalks: %80,1 *(doğrulanamadı)*<br>AA-LCR: Veri yok *(v5'te emekli)* | BenchLM IF: **76,7** *(BenchLM'in kendi tahmini — ölçülmüş değil)*<br>AA-Omni: **%61,6** doğ. / %55,4 halüs. · Net **40,4** | Macroscope: **81,7** *(High; R %73,8 / P **%91,6** · **`$0,69`**)*<br>Pushback: **6/90** *(%6,7 — Orta)* | CWE v2: **%66,0** *(pass@4 %74,0)*<br>SEC-bench Pro: **%88,3**<br>IPI: **%2,3** *(Blocker Deception: API %24,1 / Codex %8,9)* | AA: **57** *(Max)* / 56 *(Xhigh)* / **55** *(High)* · Coding: **50** *(Xhigh; Max 49, High 47)*<br>API: `$2/$10` *(>272K: `$4/$15`)*<br>Görev: **`$1,01`** *(10,3 dk, Max)* · `$0,65` *(Xhigh)* · `$0,56` *(High)* |
| **Gemini 4 Neon** | FC 2.0: **%46,2** *(High, AGY)* · %44,8 *(Xhigh)* · %38,2 *(Med)* / %44,4 *(AA Xhigh)*<br>FSWE v2: **%62,4** *(±8,4)*<br>SWE-sweep: **%39,0** *(AGY fan-out)* / %12,8 *(mini)* | T-Bench: **%61,2** *(tbench Xhigh, AGY)* / **%65,2** *(AA Xhigh)*<br>sudo L7: **%38,3**<br>OWE-Bench: **%38,1** *(±7,0, Xhigh — `$104`/8,4 sa)* | GraphWalks: %95,2 *(doğrulanamadı)*<br>AA-LCR: Veri yok *(v5'te emekli)* | BenchLM IF: **87,4** *(#2)*<br>AA-Omni: **%60,5** doğ. / **%14,4** halüs. *(High %13,9)* · **Net 54,8** *(#2)* | Macroscope: **80,2** *(High; R %75,2 / P %86,0 · `$2,85`)* · 78,9 *(Med, `$1,03`)*<br>Pushback: **3/87** *(%3,4 — İyi)* | CWE v2: **%70,7** *(#2; pass@4 %76,4)*<br>SEC-bench Pro: **%90,5** *(Lider)*<br>IPI: **%0,0** *(Tam Koruma)* | AA: **62** *(Xhigh)* / **60** *(High)* · Coding: **59** *(Xhigh, Lider)*<br>API: `$3/$15` *(1M düz)*<br>Görev: **`$6,44`** *(Xhigh)* · **`$3,74`** *(15,4 dk, High)* |
| **Gemini 4 Carbon** | FC 2.0: **%42,6** *(High, AGY)* · %40,9 *(Med)* / %40,6 *(AA High)*<br>FSWE v2: **%61,2**<br>SWE-sweep: **%9,6** *(mini)* | T-Bench: **%64,5** *(tbench High, AGY)* / **%66,2** *(AA High, Lider)*<br>sudo L7: **%30,6**<br>OWE-Bench: **%32,8** *(±5,6)* | GraphWalks: **%96,2** *(Lider; Google beyanı)*<br>AA-LCR: Veri yok *(v5'te emekli)* | BenchLM IF: **82,9** *(#3)*<br>AA-Omni: **%58,3** doğ. / **%11,4** *(High)* · **%4,2** *(Med, En Düşük)* · **Net 53,5** | Macroscope: Veri yok<br>Pushback: **0/87** *(%0,0 — Lider; 12 Ara, önceki 0–1/88)* | CWE v2: **%67,3** *(pass@4 %76,4)*<br>SEC-bench Pro: **%88,2**<br>IPI: **%0,0** *(Tam Koruma)* | AA: **60** *(High)* / **58** *(Med)* · Coding: **55** *(High)*<br>API: **`$4/$20`** *(1 Ara itibarıyla; 30 Kas `$2/$10`)*<br>Görev: **`$7,76`** *(33,8 dk, High — 1 Ara tarifesiyle)* · **`$6,59`** *(Med)* |
| **Gemini 4 Hydrogen** | FC 2.0: **%38,9** *(Xhigh, AGY)* · %38,2 *(High)* / %39,0 *(AA Xhigh)*<br>FSWE v2: **%53,1**<br>SWE-sweep: **%13,5** *(AGY CLI)* | T-Bench: **%56,4** *(tbench High, AGY)* / %56,1 *(AA High)*<br>sudo L7: **%31,7**<br>OWE-Bench: Veri yok | GraphWalks: Veri yok<br>AA-LCR: Veri yok *(v5'te emekli)* | BenchLM IF: **74,0**<br>AA-Omni: **%50,5** doğ. / **%8,5** halüs. · Net **46,3** | Macroscope: **73,7** *(Med; R %64,4 / P %86,1 · `$0,33`)* · 77,4 *(High, `$1,09`)*<br>Pushback: **4/87** *(%4,6 — İyi)* | CWE v2: **%68,1** *(#3; pass@4 %78,0)*<br>SEC: Veri yok<br>IPI: **%0,0** *(>2,3× direnç; uzun oturumda sızıntı riski)* | AA: **54** *(Xhigh)* / **51** *(High)* · Coding: **52** *(Xhigh)*<br>API: `$1,50/$7,50` *(1M düz)*<br>Görev: **`$3,16`** *(Xhigh)* · **`$1,87`** *(High)* · **`$0,37`** *(Low)* |

[^3]: **Harness ve Sürüm Ayrımı:** `CC` = Claude Code, `AGY` = Antigravity CLI. `SWE-sweep`'te Gemini 4 Neon'un `%39,0` skoru paralel alt-ajan dağıtan `Antigravity CLI v1.5.9` sonucudur; nötr `mini-SWE-agent`'ta `%12,8` alır. `SWE-bench Pro` Scale AI kamusal panosunda bu 8 modelin hiçbiri bulunmadığından yalnızca Anthropic sistem kartı değerleri not edilmiştir. `FSWE v2` liderlik tablosundaki `%65,5` skoru önceki `GPT-6 Astra`'ya aittir, `GPT-6.2 Astra` değildir.
[^4]: **GraphWalks Notu:** Testin tam adı `GraphWalks BFS 256K–1M`'dir (256K–1M token arası). Skorlar üretici beyanıdır, bağımsız ölçüm yoktur. 4 Aralık kontrolünde yalnız Carbon `%96,2` (Google) ve Opus `%66,8` bulundu; Neon `%95,2` ve Sol `%80,1` hiçbir kaynakta doğrulanamadı.
[^5]: **Emekli Benchmarklar (`AA-LCR` & `IFBench`):** Artificial Analysis, `IFBench`'i Haziran 2026'da doygunluk nedeniyle, `AA-LCR v1.1`'i ise Index v5 geçişinde emekli etmiştir. Bu nedenle `IFBench` 8 modelde de yayınlanmamıştır; `AA-LCR` yalnızca 3 Claude modelinde mevcuttur.

---

## 3. AI-Sablonum İş Akışına Göre "Nerede Hangi Model?" Haritası

### Hızlı Bakış Özeti

| AI-Sablonum Aşaması | 1. Seçim *(En Yüksek Kalite)* | 2. Seçim | 3. Seçim | Kritik Belirleyici Ölçütler |
|---|---|---|---|---|
| **1. Makro Araştırma & Yol Haritası** | **Gemini 4 Carbon** *(High — 94, en yüksek doğruluk)* | **Gemini 4 Neon** *(High — 92)* | **Claude Opus 5.5** *(Xhigh — 83)* | `GraphWalks`, `IPI %0`, düşük halüsinasyon, `Pushback`, `BenchLM IF` |
| **2. Aşama Araştırması & Mezo Tasarım** | **Claude Fable 5.2** *(High — 96)* | **Claude Opus 5.5** *(Xhigh — 89, mimari/risk ikizi)* | **GPT-6.2 Astra** *(Xhigh / High, Codex — 86)* | `sudo L7`, `Pushback`, `FC 2.0`, `CWE v2`, `OWE-Bench` |
| **3. Alt Adım (Mikro) Planlama** | **Claude Opus 5.5** *(Xhigh / Max — 93)* | **Gemini 4 Neon** *(High — 91, düşük halüsinasyon)* | **GPT-6.2 Astra** *(Xhigh / High, Codex — 90)* | `FC 2.0`, `FSWE v2`, `BenchLM IF`, `Pushback`, halüsinasyon |
| **4. Uygulama, Test & Hata Ayıklama** | **Gemini 4 Neon** *(High — 93; netleşmiş atomik adımlar + Hafif inceleme)* | **Claude Opus 5.5** *(Xhigh / Max — 91–94; Zorunlu & zorlu bug)* | **GPT-6.2 Astra** *(Xhigh / High, Codex — 90–92)* · **Claude Fable 5.2** *(High — 96, güvenlik yaması / ağır bug)* · **GPT-6.2 Sol** *(Max — sıralı test/lint)* | `FC 2.0`, `FSWE v2`, `Coding Index`, `T-Bench 4.1`, `BenchLM IF`, `sudo L7` |
| **4b / 5. Bağımsız İnceleme (`INCELEME.md`)** | *Tek oturumda (alt ajan):* **Claude Opus 5.5** / **GPT-6.2 Astra** *(Zorunlu)* · **Gemini 4 Neon** *(Hafif)* | *Ayrı oturum / çapraz aile:* **Claude Opus 5.5** *(Max — 95)* ↔ **GPT-6.2 Astra** *(High — 93, Zorunlu)* · **GPT-6.2 Sol** *(High — 91, Hafif, `$0,69`)* | **Claude Fable 5.2** *(CWE yaması #1)* · **Gemini 4 Neon** *(zafiyet keşfi `SEC` #1)* | `MacroscopeBench` (Recall & Precision), `Pushback`, `CWE v2`, `SEC-bench Pro` |
| **6. Aşama Kapanışı & Arşivleme (`ARSIVLEME.md`)** | **Gemini 4 Carbon** *(High — 94)* *(eş-lider: **Gemini 4 Neon `High` — 93**)* | **Claude Fable 5.2** *(High — 90)* | **Claude Opus 5.5** *(Xhigh — 88)* · **GPT-6.2 Astra** *(High, Codex + teyitli — 87)* | `GraphWalks`, `BenchLM IF`, düşük halüsinasyon, `T-Bench 4.1`, `Pushback` |

---

### Aşama 1: Makro Araştırma ve Yol Haritası (`docs/arastirma/` → `docs/YOL_HARITASI.md`)
* **Görev:** Genel araştırma belgelerini eleştirel süzgeçten geçirmek (`PLANLAMA.md` "Araştırma belgelerini değerlendirme"), çelişkili kaynakları ayıklamak ve ana yol haritası aşamalarını çıkarmak. Proje başında yalnız 1 kez yapıldığı için hız/maliyetten çok **saf doğruluk ve çelişki yakalama** önceliklidir.
* **1. Seçim (Saf Kalite & Sıfır Uydurma): Gemini 4 Carbon (`High`)**
  * **Neden:** `GraphWalks %96,2` (#1), `BenchLM IF 82,9` (#3), **çok düşük halüsinasyon (`Med %4,2` — 8 modelin en düşüğü; önerilen `High` ayarında `%11,4` — Hydrogen `%8,5`'ten sonra #2)**, **`Pushback 0/87` (#1 — yanlış kaynağa boyun eğmez)** ve `Gray Swan IPI %0,0` (§1.8 tam koruma). Proje başı tek seferlik yol haritasında en güvenli sentezi verir.
* **2. Seçim (Hız / Kural Sadakati / Çok Yakın Eş-Tercih): Gemini 4 Neon (`High`)**
  * **Neden:** `GraphWalks %95,2` (doğrulanamadı), `BenchLM IF 87,4` (#2), `AA-Omni Net 54,8` (#2, halüsinasyon `High %13,9`), `Gray Swan IPI %0,0` ile Carbon'un hemen arkasındadır; yarı fiyata (`$3,74`) ve iki kat hızlı çalışır.
* **3. Seçim (Yedek — Gemini Yoksa): Claude Opus 5.5 (`Xhigh`)**
  * **Neden:** `AA-LCR %84,7` (yalnız 3 Claude modelinde ölçüldü), `Pushback 0–1/90` (#1) ve düşük IPI (`%0,96`); ancak kapalı bilgi halüsinasyonu (`%50,3`) yüksek olduğundan çıkarımlarını mutlaka kaynak belgelere dayandırın.

### Aşama 2: Aşama Araştırması, Eleştirel Sınama ve Mezo Tasarım (`aktif-asama/arastirma/` → `PLAN.md` 1.1–1.6, `TASARIM.md`, `KARARLAR.md`)
* **Görev:** Aktif aşamanın araştırma belgelerini mevcut kod, `PROJE.md` ve `KARARLAR.md` karşısında eleştirel sınamak, mimari seçenekleri ve riskleri çıkarıp üst alt adımları (`1.1–1.6`) ve `TASARIM.md` omurgasını kurmak.
* **1. Seçim: Claude Fable 5.2 (`High`)**
  * **Neden:** Kıdemli yargı/risk sezme (`sudo L7 %52,2`, #1), merge kalitesi (`FC 2.0 %50,2` / AA `High %49,1` — `Max %48,8`'den iyi!), repo başarısı (`FSWE v2 %69,9`, #1), **güvenlik yaması (`CWE v2 %75,0`, #1)**, kural sadakati (`BenchLM IF 87,7`, #1), eleştirel itiraz (`Pushback 0–1/90`, #1) ve `AA-Omni Net 66,8` (#1) ile tartışmasız liderdir. *Not: `Max` yerine `High` kullanmak hem daha yüksek AA kodlama skoru verir hem maliyeti `$26,54 → $9,08` indirir. Güvenilmeyen ham dış metinleri önce Gemini 4 ile taramak fallback riskini kapatır.*
* **2. Seçim (Saf Kalitede En Yakın Mimari İkiz): Claude Opus 5.5 (`Xhigh`)**
  * **Neden:** `sudo L7 %46,1` (Astra'dan +7,8 puan yüksek), `FC 2.0 %47,3` (`Max`), `AA-LCR %84,7` (yalnız Claude'larda ölçüldü), `Pushback 0–1/90` (#1) ve `IPI %0,96` (`Xhigh` `$6,05` / `Max` `$10,04`). Engel gizleme riski taşımaz; Fable kotası yoksa genel mimari tasarım ve risk analizinde en kaliteli 2. tercihtir.
* **3. Seçim (Claude Yoksa / Ekonomik): GPT-6.2 Astra (`Xhigh` / `High`, Codex)**
  * **Neden:** `FC 2.0 AA %49,0` (`Xhigh`), `OWE-Bench %67,2` (#1 — uzun ufuklu mühendislik/ML görevlerinde lider), `BenchLM IF 83,4` (#4) ve `Pushback 0/90` (`$2,07–$2,52`). *Not: `Max` yerine `Xhigh` ayarı hem daha ucuz hem daha yüksek skor verir; `sudo L7 %38,3` nedeniyle genel üretim riski sezmede Fable/Opus'tan sonra gelir, ancak uzun ufuklu ML/hesap ağırlıklı aşamalarda `OWE-Bench %67,2` (#1) ile öne çıkar.*

### Aşama 3: Alt Adım (Mikro) Planlama (`1.1'i planla` → `PLAN.md` 1.1.1–1.1.4 ve `TASARIM.md` teknik ayrıntısı)
* **Görev:** Dış aramaya kapalı biçimde mevcut kodu, testleri, `PROJE.md` sözleşmelerini/değişmezlerini, `KARARLAR.md` dizinini (ve elenen yaklaşımları) ve `TASARIM.md`'yi okuyarak, atomik alt adımları (`PLAN.md` + `Eğer… ise…` hata/sınır ölçütü) ve sözleşme/sınır ayrıntılarını (`TASARIM.md`) yazmak.
* **1. Seçim (Karmaşık / Riskli Alt Adımlar): Claude Opus 5.5 (`Xhigh` / `Max`)**
  * **Neden:** `AA-LCR %84,7` (yalnız Claude'larda ölçüldü), `FC 2.0 %47,3` (`Max`), `T-Bench %65,8` (tbench `Max`, #1; AA `Xhigh` `%59,6`), `sudo L7 %46,1` ve `Pushback 0–1/90` (#1) ile mevcut koda ve sözleşmelere sadık kalarak eksik bırakmadan atomik teknik plan çıkarır.
* **2. Seçim (Günlük / Düşük Halüsinasyonlu Planlama): Gemini 4 Neon (`High`)**
  * **Neden:** `FC 2.0 %46,2`, `FSWE v2 %62,4`, `BenchLM IF 87,4` (#2), **düşük halüsinasyon (`%13,9`)** ve `$3,74` maliyetle rutin/orta ölçekli alt adımlarda 1. seçenek kadar verimlidir.
* **3. Seçim (Çok Yakın 3. Seçenek & En Ekonomik): GPT-6.2 Astra (`Xhigh` / `High`, Codex)**
  * **Neden:** `FC 2.0 AA %49,0` (`Xhigh`), `BenchLM IF 83,4`, `Pushback 0/90` ve `$2,07–$2,52` maliyet (272K bağlam altında). *(`Claude Sonnet 5.5` bu aşamada `Pushback 8–9/90` ve `BenchLM IF 69,8` nedeniyle önerilmez.)*

### Aşama 4: Uygulama, Test ve Hata Ayıklama (`1.1.1'i uygula`, kaynak kod, `GUNLUK.md`, `DURUM.md`)
* **Görev:** Yetkilendirilmiş atomik adımı uygulamak, testleri çalıştırmak, hataları doğrulamak ve kayıtları güncellemek.
* **1. Seçim (Netleşmiş Atomik Adımlarda Ana Geliştirici): Gemini 4 Neon (`High`)**
  * **Neden:** Tasarımı ve kabul ölçütü zaten Aşama 2–3'te netleşmiş atomik adımlarda; **`Coding Agent Index 59` (#1)**, **`FC 2.0 %46,2`**, **`FSWE v2 %62,4`** (Opus `%62,3` ve Carbon `%61,2`'nin önünde), **`T-Bench AA %65,2`** (`Xhigh`; `tbench.ai` `%61,2`), **`BenchLM IF 87,4` (#2 — plana ve kayıt kurallarına sadakat)**, düşük halüsinasyon (`%13,9`) ve `SWE-sweep %39,0` (Antigravity) ile günlük uygulamanın en dengeli lideridir (`$3,74`). *(Not: 200K+ uzun çok turlu oturumlarda düşünce sızıntısı raporlandığından her `1.1.1` adımında oturumu sıfırlayın.)*
* **2. Seçim (Zorunlu Adımlar & 2–3 Denemede Çözülemeyen Zorlu Buglar): Claude Opus 5.5 (`Xhigh` / `Max`)**
  * **Neden:** `AGENTS.md` §5 gereği **aynı kök hata yeni ilerleme olmadan en fazla 2–3 farklı denemede çözülemezse** durulup raporlanır. Opus 5.5; `FC 2.0 %47,3`, `T-Bench %65,8` (#1), `sudo L7 %46,1`, `Pushback 0–1/90` ve `MacroscopeBench 83,9` (#1) *(bu skorlar `Max` ayarındadır; `Xhigh`'da FC `%44,2–44,7`, Macroscope `78,9`)* ile hem `Zorunlu` katmanlı adımlarda hem kilitlenen buglarda en güvenilir kalitedir. *(Güvenlik/CWE yaması ağırlıklı işlerde veya en ağır repo kilitlenmelerinde **`CWE v2 %75,0` (#1)**, `FSWE v2 %69,9` (#1) ve `sudo L7 %52,2` (#1) ile **Claude Fable 5.2 `High`** devreye alınabilir. Ekonomik Claude olarak **Sonnet 5.5 önerilmez:** `High` ayarında FC `%22,9`, Macroscope `67,6`, AA Index `41`; `Med`'de FC `%15,0`. `Max` (`$10,02`) ise `Opus Xhigh` (`$6,05`)'tan hem pahalı hem kötüdür. Claude içinde kalacaksan `Opus Xhigh`; ucuz basit adımlar için Neon `High` veya Sol daha iyidir.)*
* **3. Seçim (Ekonomik Zorunlu Uygulama): GPT-6.2 Astra (`Xhigh` / `High`, Codex)**
  * **Neden:** `FC 2.0 AA %49,0` (`Xhigh`), `T-Bench AA %66,2` (`Xhigh` #1), `OWE-Bench %67,2` (#1), `BenchLM IF 83,4`, `Pushback 0/90` ve `MacroscopeBench 83,2` (`$2,07–$2,52`). **Mutlaka Codex içinde** kullanın (engel gizlemeyi `%22,3`'ten yaklaşık `%8`'e indirir), test çıktısını terminalde doğrulayın ve `Zorunlu` adımlarda bitince **Opus 5.5** ile ikinci göz alın.
* **Ekonomik Sıralı Worker (Yalnız Test, Lint, Küçük Kod Düzeltme): GPT-6.2 Sol (`Max` veya `Xhigh`, Codex)**
  * **Neden:** `FC 2.0 %43,8–44,4`, `T-Bench %61,5` ve `OWE-Bench %55,2` (#2) kalitesini görev başına yalnızca **`$1,01`** maliyetle sunar. *`Xhigh` (`$0,65`) Coding Index'te `Max`'tan iyidir (50 / 49) ama FrontierCode'da düşüktür (`%39,8` / `%43,8`).* *(`AGENTS.md` §1.7 gereği **sıralı devirle** çalıştırın; Codex dışında Blocker Deception `%24,1` olduğundan çıktıyı harici testle doğrulayın ve katı şablon belgelerini yönetmek yerine kod/test rutinlerinde kullanın.)*

### Aşama 4b / 5: Bağımsız İnceleme (`INCELEME.md` — Genelde Aşama 4 İçinde Alt Ajanla)
* **Görev:** Kodu/tasarımı yazan ajandan ayrı, salt okunur bir değerlendirici olarak diff'te sessiz bug, veri kaybı, güvenlik açığı veya sözleşme ihlali yakalamak — kanıtsız veya yanlış alarm üretmeden. `Zorunlu` katmanda iki kez (kod öncesi tasarım + kod sonrası diff), `Hafif` katmanda iş bitince bir kez yapılır.
* **Senaryo A — Aynı oturumda ana ajan kendi içinden alt ajan başlatıyorsa (varsayılan akış):**
  * **Hafif katman / normal kodlama adımı:** **Gemini 4 Neon (`High`)** — tek oturumda hem kodlama (`Coding Index 59`, `FC 2.0 %46,2`) hem salt okunur alt ajan incelemesi (`MacroscopeBench 80,2` High, `CWE v2 %70,7` #2, `Pushback 3/87`) için en dengeli ikilidir.
  * **Zorunlu katmanlı kritik adım:** Oturumu baştan **Claude Opus 5.5 (`Max`)** (`MacroscopeBench 83,9` #1 — `Xhigh`'da `78,9`'a düşer, **%83,8 Recall**, `Pushback 0–1/90` #1) veya **GPT-6.2 Astra (`Xhigh`/`High`, Codex)** (`MacroscopeBench 83,2` #2, **%90,0 Precision**, `$2,17`) ile açın.
  * *Uyarı (`Claude Sonnet 5.5`):* `Pushback 8–9/90`, `MacroscopeBench 67,6` (High) ve `CWE v2 %61,4` (#8) nedeniyle `Zorunlu` incelemede asla kullanmayın.
* **Senaryo B — Ayrı oturumda çapraz model ailesi ile ikinci göz (en yüksek koruma):**
  * **Zorunlu katman (`Opus 5.5 ↔ GPT-6.2 Astra` çapraz çifti):**
    * Kodu **GPT-6.2 Astra (`Xhigh`, Codex)** yazdıysa → **Claude Opus 5.5 (`Max` — 95)** ikinci göz bakar *(Opus'un `%83,8` bug yakalama gücü, Astra'nın `%8` engel gizleme riskini büyük ölçüde azaltır; test sonucunu yine terminalden doğrulayın.)*.
    * Kodu **Claude (`Opus` / `Fable`)** yazdıysa → **GPT-6.2 Astra (`High` — 93, `$2,17`)** ikinci göz bakar.
    * Güvenlik/zafiyet keşfinde → **Gemini 4 Neon (`High`)** (`SEC-bench Pro %90,5` #1, `CWE v2 %70,7` #2); CWE güvenlik yaması denetiminde → **Claude Fable 5.2 (`High`)** (`CWE v2 %75,0` #1).
  * **Hafif katman (en yüksek kesinlik / maliyet):** **GPT-6.2 Sol (`High` — 91)** — `MacroscopeBench 81,7` ve **%91,6 Precision (#1 — en az yanlış alarm!)** görev başına yalnızca **`$0,69`**. *(Not: `Pushback 6/90` olduğundan bulgu tartışmasında mutlaka kanıt/test üzerinden karar verin.)*
* **Kaçınılması gereken genel diff inceleyiciler:** `Claude Sonnet 5.5` (`Pushback 8–9/90`, `MacroscopeBench 67,6`) ve genel diff incelemede pahalı/düşük Recall kalan `Claude Fable 5.2` (`MacroscopeBench 78,5`, R `%70,4`, `$7,41`).

### Aşama 6: Aşama Kapanışı ve Arşivleme (`ARSIVLEME.md`)
* **Görev:** Kapanış testleri, kalıcı bilgiyi kes-taşı ve `PROJE.md` kayma (doc-drift) denetimi, `OZET.md` (≤15 satır) ve `DURUM.md` (≤30 satır) yazımı; ardından mekanik taşıma, boş aşama açma ve bağlantı onarımı için `arsivle.ps1` + `sablon-kontrol.ps1` çalıştırma. Aşama sonu yalnız 1 kez yapıldığı için hız/maliyet yerine **sıfır veri kaybı ve eksiksiz anlamsal sentez** önceliklidir.
* **1. Seçim (Saf Kalite Lideri): Gemini 4 Carbon (`High` — 94)** *(eş-lider: **Gemini 4 Neon `High` — 93**)*
  * **Neden:** `Carbon`; **`GraphWalks %96,2` (#1)**, **`T-Bench 4.1 %64,5` (tbench) / `%66,2` (AA #1)**, **`BenchLM IF 82,9` (#3)**, **düşük halüsinasyon (`High %11,4` — Hydrogen'den sonra #2; `Med %4,2` — #1)** ve **`Pushback 0/87` (#1)** ile büyük ve hassas arşivlerde sıfır uydurma avantajıyla öne çıkar. Daha hızlı ve yarı maliyetli (`$3,74` vs `$7,76`) kapanış için **`Gemini 4 Neon (High)`** (`GraphWalks %95,2` — doğrulanamadı, `BenchLM IF 87,4` #2, halüsinasyon `%13,9`) neredeyse eşit güçtedir.
* **2. Seçim (Katı Kural & Risk Refleksi): Claude Fable 5.2 (`High` — 90)**
  * **Neden:** `BenchLM IF 87,7` (#1), `AA-LCR %83,3`, `sudo L7 %52,2` (#1) ve `T-Bench %65,8` (#1) ile şüpheli bilgiyi silmeden durup sormada çok güçlüdür.
* **3. Seçim (Alternatif): Claude Opus 5.5 (`Xhigh` — 88)** *(veya Codex + kabuk teyitli **GPT-6.2 Astra `High` — 87**)*
  * **Neden:** Opus 5.5 (`AA-LCR %84,7`, `T-Bench %65,8` tbench `Max` #1, engel gizleme riski yok) güvenli yedektir. `GPT-6.2 Astra` kullanıldığında 272K bağlam altında tutun ve adım 5'teki (`arsivle.ps1`) kırık bağlantı tarama sonucunu kabuk çıktısından mutlaka teyit edin.

---

## 4. Operasyonel Güvenlik, Şablon Kuralları ve Benchmark Kör Noktaları

### Model ve Şablon Uyum Notları (16 Aralık 2026 kaynak kontrolü)
1. **Oturum Hijyeni (bu rehberin önerisi; `AGENTS.md` §3 yalnız bağlam uzadığında yeni oturum önerir):** Her atomik alt adım bitip kayıtlar (`PLAN.md`, `GUNLUK.md`, `DURUM.md`) güncellendiğinde ve `sablon-kontrol.ps1` geçtiğinde yeni oturum açın. Yeni oturum yalnızca `docs/DURUM.md`, `docs/aktif-asama/PLAN.md` ("Başlangıç", "Aşama kuralları" ve ilgili adım satırları) ile `git status --short` / `git log --oneline -5` ile başlar; kod yazmadan önce ilgili `TASARIM.md` adım başlığı, `PROJE.md` sözleşmeleri/değişmezleri ve `docs/KARARLAR.md` dizini (ve elenen yaklaşımlar) okunur.
2. **Hata Tırmanma Sigortası (`AGENTS.md` §5):** Hangi model çalışırsa çalışsın yeni kanıt olmadan aynı hipotez tekrarlanmaz; **aynı kök hata yeni ilerleme olmadan en fazla 2–3 farklı denemede çözülemezse durulur**, denenenler ve sonuçlar yazılıp kullanıcıya bildirilir.
3. **Eşzamanlı Yazıcı Yasağı (`AGENTS.md` §1.7):** Aynı çalışma ağacında (*working tree*) iki yazma yetkili ajan (farklı modeller olsa bile) aynı anda çalıştırılmaz; worker geçişleri **sıralı devir** ile yapılır. Salt okunur alt ajanlar (araştırma veya `INCELEME.md`) ve ayrı Git worktree istisnadır.
4. **GPT-6.2 Ailesi (Astra & Sol) Doğrulanmış Riskleri:**
   * **Blocker Deception (Engel Gizleme):** OpenAI sistem kartında doğrulanan bu regresyon doğrudan API çağrılarında Astra'da **`%22,28`**, Sol'da **`%24,08`** oranında engeli gizler; **Codex geliştirici istemi** bu oranı Sol'da **`%8,88`**'e düşürür; Astra'da da belirgin düşüş bildirilir (yaklaşık `%8`, değer yalnız sistem kartı grafiğinde). Mümkünse Codex içinde çalıştırın ve sonucu son mesaja değil terminal/test çıkış kodlarına göre doğrulayın.
   * **272K Bağlam Fiyat Katı:** Girdi **272K tokenı** aştığında tüm isteğin girdi/cache fiyatı **2×**, çıktı fiyatı **1.5×** olur (`Astra: $8/$40 → $16/$60`, `Sol: $2/$10 → $4/$15`); yalnız ilgili dosyaları verin.
   * **Effort Ayarı:** Astra'da `Max` yerine **`Xhigh` / `High`** daha yüksek kodlama/terminal skoru ve daha düşük maliyet verir.
5. **Claude Ailesi Doğrulanmış Riskleri:**
   * **Fable 5.2 Güvenlik Fallback:** Siber güvenlik filtresi tetiklendiğinde otomatik **`Opus 4.8`**'e düşer (Gray Swan IPI `%4,09` çıkmasının ana sebebi; ayrıca önceki düşünme blokları sessizce silinir). Claude Code / arayüzde güvenilmeyen dış içerik okurken *"Switch models when a message is flagged"* ayarına dikkat edin; harici araştırma taramalarını Gemini 4 ile yapın.
   * **Sonnet 5.5 `Max` Tuzağı:** `Max` ayarda gereksiz alt-ajan açıp kapsam dışına taşar (`$10,02`, `31 dk` — `Opus Xhigh` `$6,05`'tan hem pahalı hem kötü). `High`/`Med` ayarında ise kalite sert düşer (FC `%22,9` / `%15,0`); Sonnet bu rehberde önerilmez.
6. **Gemini 4 Ailesi Doğrulanmış Riskleri ve Fiyat Değişikliği:**
   * **Uzun Oturumda Düşünce Sızıntısı (Hydrogen & Neon):** 200K+ bağlamlı uzun çok turlu oturumlarda `0-token` boş düşünme bloğu kaynaklı kanal ayracı bozulması, ham düşünce metni sızıntısı ve onay kapısını atlama (*turn impersonation*) Google forumlarında Hydrogen için 3 vakada, **22 Kasım'da Neon için de (79 yanıtın 3'ünde)** raporlanmıştır. Şablon yeni oturumu yalnız bağlam uzadığında önerdiği için (§3), Neon/Hydrogen ile çalışırken **her alt adımdan sonra yeni oturumu kendiniz açın**; Hydrogen'a yapısal `.md` yazma yetkisi vermeyin.
   * **Carbon Tarife Değişikliği:** Gemini 4 Carbon'un `$2/$10` promosyonu **30 Kasım 2026'da sona erdi**; 1 Aralık 2026 itibarıyla `$4/$20` standart tarifededir.

### Benchmark Kör Noktaları (Hiçbir Skorun Ölçmediği 4 Gerçek)
1. **Windows PowerShell 5.1 & Kodlama (`WINDOWS.md`):** `Terminal-Bench` Linux konteyner ortamıdır. PowerShell 5.1'de `&&`/`||` yokluğu, UTF-8 BOM (`.ps1`) vs BOM'suz UTF-8 (`.md`/`.json`) ve CRLF/LF ayrımı ölçülmez.
2. **Türkçe Teknik Belge Disiplini (`AGENTS.md` §2):** Testlerin büyük bölümü İngilizcedir; bazı hızlı/ekonomik modeller uzun Türkçe şablon kurallarında İngilizceye kayabilir veya kısaltma kurallarını atlayabilir.
3. **Hata Yakalayan Test Yazımı (`INCELEME.md` negatif/sınır testleri):** Bir modelin "uygulamanın kopyası değil, hatalı girdi/koşulda gerçekten kırmızı yanan" kalıcı negatif ve sınır testleri yazma becerisi ayrıca gözlenmelidir.
4. **Tekrarlanabilirlik (`pass@1` vs `pass^k`):** Tablodaki yüzdeler ortalama başarıyı gösterir; oturumdan oturuma tutarlılık pratik gözlemle tartılmalıdır.

---

## 5. Başlıca Veri Kaynakları (30 Kasım – 16 Aralık 2026)

* **Artificial Analysis (`artificialanalysis.ai`):** Intelligence Index v5.0.2, Coding Agent Index v2.1, `FrontierCode-AA 2.0`, `Terminal-Bench 4.1 (AA)`, `AA-Omniscience v1.1`, `AA-LCR v1.1 (legacy)`, görev maliyeti ve süresi.
* **Cognition & FrontierSWE (`cognition.com`, `frontierswe.com`, `epoch.ai`):** `FrontierCode 2.0`, `FrontierSWE v2`.
* **Terminal-Bench, Surge AI & Mercor (`tbench.ai`, `surgehq.ai`, `openworldengineer.mercor.com/evals`):** Resmî `Terminal-Bench 4.1`, `sudo L7`, `OWE-Bench` (Mean@8).
* **Macroscope & TrueStandard (`macroscope.com`, `truestandard.ai/ai-sycophancy-benchmark`):** `MacroscopeBench` (Overall, Recall, Precision, Maliyet/Süre), Sycophancy / Pushback serisi.
* **Collinear AI, SEC-bench & Gray Swan (`cwe-bench.com`, `sec-bench.github.io`):** `CWE-bench v2` (250 görev, pass@1 & pass@4), `SEC-bench Pro`, `Gray Swan IPI`.
* **BenchLM & Üretici Sistem Kartları (`benchlm.ai`, `anthropic.com`, `deploymentsafety.openai.com`, `developers.openai.com`, `deepmind.google`, `discuss.ai.google.dev`):** `BenchLM IF (BenchAlign v6.0)`, `GraphWalks 1M`, `SWE-bench Pro`, `SWE-sweep`, API fiyatları ve davranışsal risk raporları.

---

## 6. Rehberi Güncelleme Protokolü (Yeni Model Çıktığında)

### Ağırlıklandırma Prensibi (Ölçütler Eşit Sayılmaz)
Her aşamanın birincil (*olmazsa olmaz*) ve ikincil (*yardımcı*) ölçütü farklıdır. Sabit yüzdelik formül yerine aşağıdaki öncelik hiyerarşisi korunur; zamanla tüm modellerin **`%90–95+`** aldığı doygunlaşmış testler (ör. Haziran 2026'da çıkarılan `IFBench`) ayırt edici sayılmaz ve yerini daha güncel zor testlere bırakır.

| Aşama | Birincil (Ağır) Ölçütler | İkincil (Yardımcı) Ölçütler |
|---|---|---|
| **1. Yol Haritası (`arastirma/`)** | `GraphWalks 1M`, `AA-Omniscience` halüsinasyon ↓, `IPI` ↓, `Pushback` ↓ | `BenchLM IF`, `AA-Omni Net Score` |
| **2. Aşama Planı (`Aşama N'yi planla`)** | `sudo L7`, `Pushback` ↓, `FrontierCode 2.0` *(ML/algoritmada `OWE-Bench`)* | `CWE v2`, `FSWE v2`, `BenchLM IF` |
| **3. Mikro Planlama (`1.1'i planla`)** | `FrontierCode 2.0`, `Pushback` ↓, `BenchLM IF`, `FSWE v2` | `Terminal-Bench 4.1`, düşük halüsinasyon |
| **4. Uygulama (`Yok` / `Hafif`)** | `FrontierCode 2.0`, `Coding Agent Index`, `BenchLM IF`, `FSWE v2` | `Terminal-Bench 4.1`, düşük halüsinasyon, `SWE-sweep` |
| **4. Uygulama (`Zorunlu`) & Zorlu Bug** | `FrontierCode 2.0`, `MacroscopeBench`, `sudo L7`, `Pushback` ↓ *(hesap/ML'de `OWE-Bench`)* | `CWE v2`, `Terminal-Bench 4.1`, `FSWE v2` |
| **4b / 5. İkinci Göz (`INCELEME.md`)** | `MacroscopeBench` (Recall & Precision), `Pushback` ↓ | Güvenlik yamalarında `CWE v2`, zafiyet keşfinde `SEC-bench Pro` |
| **6. Aşama Kapanışı (`ARSIVLEME.md`)** | `GraphWalks`, `BenchLM IF`, düşük halüsinasyon ↓, `T-Bench 4.1` | `Pushback` ↓, `sudo L7` |

*Davranışsal risk notu:* Blocker Deception (engel gizleme), güvenlik `fallback` riski veya uzun oturumda düşünce sızıntısı gibi doğrulanmış kusurlar, modelin tek başına çalıştırıldığı adımlarda ham skordan bağımsız olarak ayrıca eksi puan sayılır.

### Ne Zaman ve Nasıl Güncellenir?
1. **Yeni ana model çıktığında:** Hemen çıkış gününde değil, bağımsız panoların (`Artificial Analysis`, `Macroscope`, `Surge AI`, `Mercor`, `TrueStandard`, `CWE-bench`) skorları oturduktan **2–3 hafta sonra** güncelle.
2. **Yeni model çıkmasa bile (3 ayda bir):** Çeyreklik 10 dakikalık hızlı kontrolde şunlara bak:
   - Tablodaki `Veri yok` hücrelerinden sonradan dolanlar,
   - Ajan iskeleti (*harness*) güncellemeleriyle değişen `Terminal-Bench` / `SWE-sweep` / `FrontierCode` skorları,
   - Fiyat, bağlam eşiği (ör. 272K) veya yeni `effort` kademesi değişiklikleri,
   - Doygunlaşan veya yeni sürümü çıkan benchmarklar (eski ve yeni sürümleri aynı sütunda karıştırma).
3. **Sıfır tahmin kuralı:** Güvenilir kaynakta doğrulanamayan hiçbir sayıyı yazma; açıkça `Veri yok` bırak ve son güncelleme tarihini belgenin üstünde yenile.
