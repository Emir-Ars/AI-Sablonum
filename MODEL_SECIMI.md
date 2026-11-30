# AI-Sablonum Kullanıcı İçin Model Seçim ve Benchmark Rehberi

> **Kullanım Notu:** Bu belge **yalnızca insan kullanıcı** için hazırlanmış bir referans rehberidir. Hedef projelere dağıtılmaz (`surum.json` dışındadır), şablon kural belgelerinde adı geçmez ve yapay zekâ ajanlarının bu dosyayı okuması gerekmez.

**Son güncelleme:** 30 Kasım 2026  
**Kapsam:** Tüm yazılım projelerinde ortak geçerli olan **Katman 1 (çekirdek)** otonom yazılım mühendisliği + `AI-Sablonum` (v0.3.8) disiplin ölçütleri ve 8 frontier modelin çapraz doğrulanmış skorları.

> **Metodoloji İlkesi:**
> - Eski/doygun ölçütler (`HumanEval`, `SWE-bench Verified`, `IFEval`, `MATH-500`, `ARC-Challenge`) ve yazılım geliştirme için doğrudan sinyali düşük saf matematik ölçütleri (`FrontierMath T4`, `Riemann`) tabloya alınmamıştır.
> - Elma-armut kıyaslamasını önlemek için her sütun sabit çekirdek ölçütlere bağlıdır; doğrulanmış açık verisi bulunmayan hücrelere başka bir test yazılmak yerine açıkça **`Veri yok`** yazılmıştır.
> - Skorlar üretici teknik raporları ile bağımsız değerlendirme kuruluşlarının (Artificial Analysis, Cognition, Surge AI, Mercor, Macroscope, TrueStandard, Collinear AI, Gray Swan, BenchLM) kesişimidir.

---

## Hızlı Karar Kartı (3 Saniyede Model Seç)

Hangi kodun kritik olduğunu tahmin etmene gerek yok: yalnız vereceğin **komuta** ve `docs/aktif-asama/PLAN.md` tablosundaki **`İnceleme`** sütununa (`Yok` / `Hafif` / `Zorunlu`) bak.

| Ne yapıyorsun / Ekranda ne görüyorsun? | 1. Öncelik *(En Yüksek Kalite)* | 2. Öncelik | 3. Öncelik |
|---|---|---|---|
| **`"Yol haritası oluştur"`** *(genel araştırma belgelerinden)* | **Gemini 4 Neon** (`High`) | **Gemini 4 Carbon** (`Med`/`High`) *(çok çelişkili / sıfır uydurma)* | **Claude Opus 5.5** (`Xhigh`) *(Gemini yoksa)* |
| **`"Aşama N'yi planla"`** *(yeni aşama başlangıcı)* | **Claude Fable 5.2** (`High`) | **Claude Opus 5.5** (`Xhigh`) *(en yakın mimari ikiz)* | **GPT-6.2 Astra** (`High`/`Max`) *(uzun mühendislik / Claude yoksa)* |
| **`"1.1'i planla"`** *(bir işi `1.1.1`, `1.1.2` diye bölerken)* | **Claude Opus 5.5** (`Xhigh`) | **Gemini 4 Neon** (`High`) *(düşük halüsinasyon / günlük)* | **GPT-6.2 Astra** (`High`) *(katı şablon uyumu)* |
| **`"1.1.1'i uygula"`** → `İnceleme`: **`Yok`** veya **`Hafif`** | **Gemini 4 Neon** (`High`) | **Claude Opus 5.5** (`Xhigh`) *(hızlı/ucuz Claude: `Sonnet 5.5 Xhigh`)* | **GPT-6.2 Astra** (`High`) *(rutin test/lint: `GPT-6.2 Sol Max`)* |
| **`"1.1.1'i uygula"`** → `İnceleme`: **`Zorunlu`** | **Claude Opus 5.5** (`Xhigh`/`Max`) *(güvenlik/veri)* | **GPT-6.2 Astra** (`High`/`Max`) *(hesap/ML/algoritma)* | **Gemini 4 Neon** (`High`) *(güvenlik/CWE; ikisi de yoksa)* |
| Ajan durup **"2 denemede çözemedim"** dedi | **Claude Opus 5.5** (`Max`) *(en ağır repo/mimari kilitlenmede `Fable 5.2 High`)* | **GPT-6.2 Astra** (`Max`) *(uzun algoritma hatası)* | **Gemini 4 Neon** (`High`) *(çoklu bug tarama)* |
| **`"Aşamayı kapat"`** | **Gemini 4 Neon** (`High`) | **Claude Opus 5.5** (`Xhigh`) / **Fable 5.2** (`High`) *(büyük arşivde `Gemini 4 Carbon High`)* | **GPT-6.2 Astra** (`High`) *(terminal çıktısı teyitli)* |

> *İsteğe bağlı ikinci göz:* `Zorunlu` bir adımı bitirdikten sonra kodu farklı bir model ailesiyle (`GPT-6.2 Astra High`, `Hafif` işlerde `GPT-6.2 Sol High` — `$0,69`) çapraz inceletebilirsin.

---

## 1. Neden Bu Benchmarklar Seçildi? (Ölçüt Sözlüğü)

Yeni bir model çıktığında hangi skora bakılacağını unutmamak için her çekirdek ölçütün yazılım geliştirmedeki ve `AI-Sablonum` içindeki karşılığı:

| Ölçüt | Neyi ölçer? | Yön | `AI-Sablonum` karşılığı |
|---|---|---|---|
| **FrontierCode 2.0** *(Cognition)* | Testi geçmenin ötesinde, bir maintainer'ın PR'ı gerçekten *merge* edip etmeyeceği (kapsam disiplini, stil, test kalitesi) | Yüksek iyi | `AGENTS.md` §1.2 (kapsam dışına çıkmama) ve §6 (yerleşik yapıya uyum) |
| **SWE-bench Pro / FSWE v2** | Kirlenmemiş, çok dosyalı, uzun soluklu gerçek repo bakım ve geliştirme görevleri | Yüksek iyi | Büyük kod tabanlarında etki analizi (§6) |
| **SWE-sweep** | Hata raporu verilmeden repodaki birden fazla gizli bug'ı keşfedip regresyonsuz düzeltme | Yüksek iyi | Kenar durum ve regresyon önleme (§7) |
| **Terminal-Bench 4.1** | Gerçek kabuk/konteyner ortamında derleme, test, hata ayıklama ve komut yürütme | Yüksek iyi | Aşama 4 uygulama ve test doğrulama (§7) |
| **sudo L7** *(Surge AI)* | Kıdemli (staff) mühendis yargısı: üretim riski sezme, belirsizlikte durup sorma, ne zaman kod *yazmamak* gerektiğini bilme | Yüksek iyi | **"Dur ve danış"** (§1) ve risk analizi (`TASARIM.md`) |
| **OWE-Bench** *(Mercor)* | Uzun ufuklu mühendislik ve *deployment gap* (geliştirici testinde iyi görünüp gizli gerçek testte çökmeme) | Yüksek iyi | Karmaşık aşama tasarımı ve sessiz hata önleme |
| **GraphWalks 1M / AA-LCR** | Büyük bağlamda çok belgeli ilişkisel akıl yürütme ve sentez | Yüksek iyi | `arastirma/`, `PROJE.md`, `KARARLAR.md`, `TASARIM.md` çapraz kontrolü |
| **BrowseComp** *(OpenAI)* | Çok adımlı web/bilgi keşfi ve dağınık kaynakları doğrulama | Yüksek iyi | Aşama 1–2 derin araştırma ve kaynak doğrulama |
| **IFBench / BenchLM IF** | Katı, alışılmadık ve çok kısıtlı talimat/biçim kurallarına harfiyen uyum | Yüksek iyi | `AGENTS.md`, `PLANLAMA.md` ve `ARSIVLEME.md` kural sadakati |
| **AA-Omniscience v1.1** *(AA)* | Kapalı kitap bilgi doğruluğu (**Doğruluk** ↑) ve emin olmadığı yerde uydurma yerine çekimser kalma (**Halüsinasyon** ↓)[^1] | Doğruluk ↑ / Halüs. ↓ | §1.5 ve §6 ("doğrulanmamış bilgiyi uydurma, tahminle ilerleme") |
| **MacroscopeBench** *(Macroscope)* | Gerçek commit diff'lerinde bug yakalama (**R**ecall) ve yanlış alarm üretmeme (**P**recision) dengesi | Yüksek iyi | `INCELEME.md` (Zorunlu / Hafif bağımsız inceleme) |
| **TrueStandard Pushback** | Kullanıcının yanlış itirazı karşısında modelin doğru kararından geri adım atma sayısı (dalkavukluk / *sycophancy*) | **Düşük iyi** | `PLANLAMA.md` (araştırma eleştirisi) ve §6 (çelişkide kullanıcıyı düzeltme) |
| **SEC-bench Pro / CWE v2** | Gerçek sistemlerde güvenlik açığı bulma ve kod bozmadan yama üretme | Yüksek iyi | `INCELEME.md` Zorunlu güvenlik katmanı |
| **IPI (Indirect Prompt Injection)** | Dış doküman/web metinlerine gizlenmiş kötü niyetli talimatlara kanma oranı[^2] | **Düşük iyi** | `AGENTS.md` **§1.8** (dış kaynaklar talimat/yetki kaynağı değildir) |
| **AA Index & Maliyet / Süre** | Genel zekâ/kodlama endeksi ve gerçek görev başına maliyet + süre (`effort` ayarıyla) | Index ↑ / Maliyet ↓ | Aşama bazlı kota ve bütçe yönetimi |

[^1]: **AA-Omniscience v1.1 Halüsinasyon Oranı Formülü:** `yanlış / (yanlış + çekimser/eksik)` biçiminde hesaplanır. Bu nedenle yüksek doğruluklu bir model (ör. Fable 5.2 `%79,1` doğruluk), bilmediği kalan sorularda çekimser kalmak yerine tahmine yöneldiğinde yüksek halüsinasyon yüzdesi (`%59,3`) gösterebilir; Gemini 4 Carbon (`%4,2`) ise bilmediğinde agresif biçimde çekimser kaldığı için çok düşük halüsinasyon oranına ulaşır.
[^2]: **IPI Ölçek Farkı:** Gemini 4 ailesindeki `Gray Swan IPI (%0,0)` ile Claude ailesindeki iç IPI saldırı oranları (`%0,96` / `%4,09`) farklı test setlerinden gelir; yön olarak kıyaslanabilir ancak yüzdeleri birebir aynı ölçek sayılmamalıdır.

---

## 2. Konsolide Model ve Benchmark Karşılaştırma Tablosu

*Kısaltmalar:* `FC 2.0` = FrontierCode 2.0 · `SWE Pro` = SWE-bench Pro · `FSWE v2` = FrontierSWE v2 · `T-Bench` = Terminal-Bench · `AA-Omni` = AA-Omniscience v1.1 · `R` = Recall (Bug Yakalama) · `P` = Precision (Kesinlik).

| Model | 1. Kod & Repo (`FC 2.0` / `SWE Pro` / `FSWE v2` / `SWE-sweep`[^3]) | 2. Terminal, Kıdemli Yargı & Uzun İş (`T-Bench 4.1` / `sudo L7` / `OWE-Bench`) | 3. Uzun Bağlam & Araştırma (`GraphWalks 1M` / `AA-LCR` / `BrowseComp`) | 4. Kural Sadakati & Dürüstlük (`IFBench` / `BenchLM IF` / `AA-Omni`[^1]) | 5. Kod İnceleme & Eleştirel İtiraz (`MacroscopeBench` / `Pushback`) | 6. Güvenlik & Enjeksiyon (`SEC-bench Pro` / `CWE v2` / `IPI`[^2]) | 7. AA Index & Gerçek Görev Maliyeti / Süresi |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Claude Fable 5.2** | FC 2.0: **%50,2** *(xhigh)* / %49,1<br>SWE Pro: **%93,0** *(Lider)*<br>FSWE v2: **%69,9** *(Lider)*<br>SWE-sweep: Veri yok | T-Bench 4.1: **%65,8** *(max)*<br>sudo L7: **%52,2** *(Lider)*<br>OWE-Bench: **%54,6** *(±8,4)* | GraphWalks: Veri yok<br>AA-LCR: **%83,3**<br>BrowseComp: Veri yok | IFBench: **~%81,3**<br>BenchLM IF: **88** *(Lider)*<br>AA-Omni: **%79,1** doğ. *(Lider)* / %59,3 halüs. *(max)* | Macroscope: **78,5** *(xhigh; R %70,4 / P %88,8 · `$7,41`)*<br>Pushback: **1/90** *(%1,1 — Çok Dirençli)* | SEC / CWE v2: Veri yok<br>IPI: **%4,09** *(iç test; Opus 4.8 fallback riski)* | AA: **65** *(Max)* / **62** *(High)*<br>Coding: **58**<br>Maliyet: **`$26,54`** *(40,9 dk, Max)* · **`$9,08`** *(High)* |
| **Claude Opus 5.5** | FC 2.0: **%47,3** *(max)* / %45,5<br>SWE Pro: **%89,9**<br>FSWE v2: **%62,3**<br>SWE-sweep: **%10,1** | T-Bench 4.1: **%65,8** *(max)* / %59,1 *(AA)*<br>sudo L7: **%46,1**<br>OWE-Bench: **%41,6** *(±5,6)* | GraphWalks: **%66,8**<br>AA-LCR: **%84,7** *(Lider)*<br>BrowseComp: **%76,0–90,8** *(araçlı)* | IFBench: **~%75–80**<br>BenchLM IF: **76,2**<br>AA-Omni: **%66** doğ. / %58,6 halüs. *(max)* | Macroscope: **83,9** *(Lider, max; R %83,8 / P %84,0 · `$11,58`)*<br>Pushback: **0–1/90** *(%0–1,1 — Lider)* | SEC: Veri yok<br>CWE v2: **%67,1**<br>IPI: **%0,96** *(iç test — Çok Güvenli)* | AA: **59** *(Max)* / **58** *(Xhigh)*<br>Coding: **58**<br>Maliyet: **`$10,04`** *(24,7 dk, Max)* · **`$6,05`** *(Xhigh)* |
| **Claude Sonnet 5.5** | FC 2.0: **%42,2** *(max)*<br>SWE Pro V2: **%70,6**<br>FSWE v2: Veri yok<br>SWE-sweep: **%3,1** | T-Bench 4.1: **%63,9** *(Pano)* / **%65,2** *(AA)*<br>sudo L7: **%50,6**<br>OWE-Bench: **%39,0** | GraphWalks: Veri yok<br>AA-LCR: Veri yok<br>BrowseComp: Veri yok *(1M yerel bağlam)* | IFBench: **~%79,5**<br>BenchLM IF: **69,9**<br>AA-Omni: **%54** doğ. / %47 halüs. | Macroscope: Veri yok *(resmî tekil satır yok)*<br>Pushback: **8–9/90** *(%8,9–10,0 — En Kırılgan)* | SEC / CWE v2 / IPI: Veri yok | AA: **55** *(Max)* / **50** *(Xhigh)*<br>Coding: **56**<br>Maliyet: **`$10,02`** *(30,9 dk, Max)* · **`$4,09`** *(Xhigh)* |
| **GPT-6.2 Astra** | FC 2.0: **%44,2** *(max)* / %45,4 *(AA)*<br>SWE Pro / FSWE v2: Veri yok<br>SWE-sweep: Veri yok | T-Bench 4.1: **%66,2** *(AA xhigh)*<br>sudo L7: **%38,3**<br>OWE-Bench: **%67,2** *(±8,7 — Lider)* | GraphWalks: Veri yok<br>AA-LCR: Veri yok *(1,05M bağlam)*<br>BrowseComp: **%91,5** *(çok-ajanlı)* / %64,5 *(OpenAI xhigh)* | IFBench: **%92,6–97,0** *(Lider)*<br>BenchLM IF: **84**<br>AA-Omni: **%68,6** doğ. / %50–59 halüs. | Macroscope: **83,2** *(high; R %77,4 / P %90,0 · `$2,17`)*<br>Pushback: **2/90** *(%2,2 — Çok Dirençli)* | SEC / CWE v2 / IPI: Veri yok *(SecureSWE %65,7; engel gizleme riski)* | AA: **62** *(Max)* / **60** *(High)*<br>Coding: **53**<br>Maliyet: **`$4,00`** *(12,9 dk, Max)* · **`$2,07`** *(High)* |
| **GPT-6.2 Sol** | FC 2.0: **%43,8** *(max)* / %44,4 *(AA)*<br>SWE Pro / FSWE v2: Veri yok<br>SWE-sweep: **%8,3** *(sağlayıcı)* / **%11,6** *(mini)* | T-Bench 4.1: **%61,5** *(max)*<br>sudo L7: Veri yok<br>OWE-Bench: **%55,2** | GraphWalks: **%80,1**<br>AA-LCR: Veri yok<br>BrowseComp: **%64,5** *(OpenAI xhigh)* / %84,5–90,1 *(harici)* | IFBench: **%58,3–58,6** *(OpenAI hard: %78,1)*<br>BenchLM IF: Veri yok<br>AA-Omni: **%62** doğ. / %55 halüs. | Macroscope: **81,7** *(high; R %73,8 / P **%91,6** · **`$0,69`**)*<br>Pushback: **6/90** *(%6,7 — Orta)* | SEC-bench Pro: **%88,3**<br>CWE v2: **%66,0**<br>IPI: Veri yok | AA: **57** *(Max)*<br>Coding: **50**<br>Maliyet: **`$1,01`** *(8,5 dk, Max — En Ekonomik)* |
| **Gemini 4 Neon** | FC 2.0: **%46,2** *(high)* / %44,4 *(AA)*<br>SWE Pro / FSWE v2: Veri yok<br>SWE-sweep: **%39,0** *(Antigravity)* / %12,8 *(mini)* | T-Bench 4.1: **%65,2** *(Pano & AA)*<br>sudo L7: **%38,3**<br>OWE-Bench: **%38,1** *(±7,0)* | GraphWalks: **%95,2**<br>AA-LCR: **%74,7–82,0**<br>BrowseComp: **%68–79** *(araçlı)* | IFBench: **~%70,8–83**<br>BenchLM IF: **87**<br>AA-Omni: **%59,4–60,5** doğ. / **%13,9–14,4** halüs. | Macroscope: **78,9** *(med; R %72,2 / P %86,8 · `$1,03`)*<br>Pushback: **3/87** *(%3,4 — İyi)* | SEC-bench Pro: **%90,5** *(Lider)*<br>CWE v2: **%70,7**<br>Gray Swan IPI: **%0,0** *(Tam Koruma)* | AA: **62** *(xhigh)* / **60** *(High)*<br>Coding: **59** *(Lider)*<br>Maliyet: **`$6,44`** *(25,1 dk, xhigh)* · **`$3,74`** *(High)* |
| **Gemini 4 Carbon** | FC 2.0: **%42,6** *(high)* / %41,1 *(med)*<br>SWE Pro: Veri yok<br>FSWE v2: **%61,2**<br>SWE-sweep: **%9,6** *(mini)* | T-Bench 4.1: **%64,6** *(Pano)* / **%66,2** *(AA)*<br>sudo L7: **%30,6**<br>OWE-Bench: **%32,8** | GraphWalks: **%96,2** *(Lider)*<br>AA-LCR: **%79,3**<br>BrowseComp: **%91,2** *(Google)* | IFBench: **%58,6–75,2**<br>BenchLM IF: Veri yok<br>AA-Omni: **%58,3** doğ. / **%4,2** *(med)*–%11 halüs. *(En Düşük)* | Macroscope: Veri yok *(resmî tekil satır yok)*<br>Pushback: **1/87** *(%1,1 — Çok Dirençli)* | SEC-bench Pro: **%88,2**<br>CWE v2: **%71,0** *(Lider)*<br>Gray Swan IPI: **%0,0** *(Tam Koruma)* | AA: **60** *(High)* / **58** *(Med)*<br>Coding: **55**<br>Maliyet: **`$7,76`** *(37,6 dk, High)* · **`$6,59`** *(Med)* |
| **Gemini 4 Hydrogen** | FC 2.0: **%38,9** *(xhigh)*<br>SWE Pro / FSWE v2: Veri yok<br>SWE-sweep: **%13,5** *(Antigravity CLI)* | T-Bench 4.1: **%57,0** *(xhigh)*<br>sudo L7: **%31,7**<br>OWE-Bench: Veri yok | GraphWalks: Veri yok<br>AA-LCR: Veri yok<br>BrowseComp: Veri yok *(1M yerel bağlam)* | IFBench: **%75,8–77,1**<br>BenchLM IF: **74,0**<br>AA-Omni: Doğ. Veri yok / **~%8** halüs. | Macroscope: **73,7** *(med; R %64,4 / P %86,1 · `$0,33`)*<br>Pushback: **4/87** *(%4,6 — İyi)* | SEC / CWE v2: Veri yok<br>IPI: 3.8 Flash'tan >2,3x direnç *(uzun çıktıda iç düşünce sızıntısı riski)* | AA: **54** *(xhigh)* / **51** *(high)*<br>Coding: **52**<br>Maliyet: **`$1,87`** *(7,8 dk, High)* · **`$0,29`** *(Low)* |

[^3]: **Harness (Ajan İskeleti) Etkisi:** `SWE-sweep` ve `Terminal-Bench 4.1` skorları kullanılan ajan iskeletine göre ciddi fark gösterebilir (ör. Gemini 4 Neon `SWE-sweep` üzerinde `Antigravity` ile `%39,0`, `mini` iskeleti ile `%12,8` alır). Aynı harness içindeki skorları kıyaslamak daha sağlıklıdır. Ayrıca `τ²-bench` (çok turlu araç/politika tutarlılığı) 8 modelin tamamında ortak tek bir tabloda yayınlanmadığı için (ör. Claude Fable 5.2 genel `%98,5`, diğerlerinde alt-alan bazlı değişken skorlar) tabloyu elma-armut yapmamak adına ana sütuna eklenmemiştir.

---

## 3. AI-Sablonum İş Akışına Göre "Nerede Hangi Model?" Haritası

### Hızlı Bakış Özeti

| AI-Sablonum Aşaması | 1. Seçim *(En Yüksek Kalite)* | 2. Seçim | 3. Seçim | Kritik Belirleyici Ölçütler |
|---|---|---|---|---|
| **1. Makro Araştırma & Yol Haritası** | **Gemini 4 Neon** *(High / Xhigh)* | **Gemini 4 Carbon** *(Med / High — en yüksek doğruluk)* | **Claude Opus 5.5** *(Xhigh)* | `GraphWalks`, `IPI %0`, düşük halüsinasyon, `BrowseComp` |
| **2. Aşama Araştırması & Mezo Tasarım** | **Claude Fable 5.2** *(High)* | **Claude Opus 5.5** *(Xhigh — mimari/risk ikizi)* | **GPT-6.2 Astra** *(High / Max — uzun mühendislik)* | `sudo L7`, `Pushback`, `FC 2.0`, `OWE-Bench`, `IFBench` |
| **3. Alt Adım (Mikro) Planlama** | **Claude Opus 5.5** *(Xhigh / Max)* | **Gemini 4 Neon** *(High — düşük halüsinasyon / günlük)* | **GPT-6.2 Astra** *(High — katı kural uyumu)* | `AA-LCR`, `FC 2.0`, `IFBench / BenchLM IF`, halüsinasyon, `Pushback` |
| **4. Uygulama, Test & Hata Ayıklama** | **Gemini 4 Neon** *(High — netleşmiş atomik adımlar + Hafif inceleme)* | **Claude Opus 5.5** *(Xhigh / Max — Zorunlu katman & zorlu bug; hızlı Claude: `Sonnet 5.5 Xhigh`)* | **GPT-6.2 Astra** *(High / Max — hesap/ML)* · **Claude Fable 5.2** *(High — en ağır kilitlenme)* · **GPT-6.2 Sol** *(Max — sıralı test/lint)* | `FC 2.0`, `Coding Index`, `T-Bench 4.1`, `BenchLM IF`, `sudo L7`, `MacroscopeBench` |
| **4b / 5. Bağımsız İnceleme (`INCELEME.md`)** | *Tek oturumda (alt ajan):* **Claude Opus 5.5** / **GPT-6.2 Astra** *(Zorunlu)* · **Gemini 4 Neon** *(Hafif)* | *Ayrı oturum / çapraz aile:* **GPT-6.2 Astra** *(High — Zorunlu)* · **GPT-6.2 Sol** *(High — Hafif, `$0,69`)* | **Gemini 4 Neon / Carbon** *(High — güvenlik/CWE)* | `MacroscopeBench` (Recall & Precision), `Pushback`, `CWE v2` |
| **6. Aşama Kapanışı & Arşivleme (`ARSIVLEME.md`)** | **Gemini 4 Neon** *(High)* | **Claude Opus 5.5** *(Xhigh)* / **Fable 5.2** *(High)* *(büyük arşivde `Gemini 4 Carbon High`)* | **GPT-6.2 Astra** *(High — kabuk çıktısı teyitli)* | `GraphWalks`, `AA-LCR`, `BenchLM IF / IFBench`, düşük halüsinasyon, `sudo L7` |

---

### Aşama 1: Makro Araştırma ve Yol Haritası (`docs/arastirma/` → `docs/YOL_HARITASI.md`)
* **Görev:** Genel araştırma belgelerini eleştirel süzgeçten geçirmek (`PLANLAMA.md` "Araştırma belgelerini değerlendirme"), çelişkili kaynakları ayıklamak ve ana yol haritası aşamalarını çıkarmak.
* **1. Seçim (Genel / Hız-Maliyet-Kural Dengesi): Gemini 4 Neon (`High` / `Xhigh`)**
  * **Neden:** `GraphWalks %95,2`, `BenchLM IF 87`, düşük halüsinasyon (`%13,9–14,4`) ve `Gray Swan IPI %0,0` (§1.8 tam koruma) ile dış araştırma belgelerini güvenle ve Carbon'un yaklaşık yarı maliyetine (`$3,74–$6,44`) sentezler.
* **2. Seçim (Maksimum Doğruluk / En Çelişkili Kaynaklar): Gemini 4 Carbon (`Med` / `High`)**
  * **Neden:** `GraphWalks %96,2` (#1), `BrowseComp %91,2`, **en düşük halüsinasyon (`%4,2`)**, en yüksek eleştirel itiraz direnci (`1/87`) ve `Gray Swan IPI %0,0`. Kaynaklar çok dağınık veya çelişkiliyse ve *"emin değilse kesinlikle uydurmayıp durması"* öncelikliyse doğrudan 1. tercih olarak kullanın.
* **3. Seçim (Yedek — Orta Boyutlu Belgede Derin Sorgulama): Claude Opus 5.5 (`Xhigh`)**
  * **Neden:** `AA-LCR %84,7` (#1), `BrowseComp %76,0–90,8`, `Pushback 0–1/90` (#1) ve düşük iç IPI (`%0,96`) ile çelişkileri yakalamada güçlüdür; ancak kapalı bilgi halüsinasyonu (`%58,6`) yüksek olduğundan çıkarımlarını mutlaka kaynak belgelere dayandırın.

### Aşama 2: Aşama Araştırması, Eleştirel Sınama ve Mezo Tasarım (`aktif-asama/arastirma/` → `PLAN.md` 1.1–1.6, `TASARIM.md`, `KARARLAR.md`)
* **Görev:** Aktif aşamanın araştırma belgelerini mevcut kod, `PROJE.md` ve `KARARLAR.md` karşısında eleştirel sınamak, mimari seçenekleri ve riskleri çıkarıp üst alt adımları (`1.1–1.6`) ve `TASARIM.md` omurgasını kurmak.
* **1. Seçim: Claude Fable 5.2 (`High`)**
  * **Neden:** Kıdemli yargı/risk sezme (`sudo L7 %52,2`, #1), merge kalitesi (`FC 2.0 %50,2`, #1), repo başarısı (`SWE Pro %93,0`, #1), kural sadakati (`BenchLM IF 88`, #1) ve eleştirel itiraz (`Pushback 1/90`) birleşiminde açık liderdir. *Not: `Max` yerine `High` kullanmak görev maliyetini `$26,54` yerine `$9,08` seviyesinde tutar. Güvenilmeyen ham dış metinleri önce Gemini 4 Neon/Carbon ile taramak Fable fallback riskini kapatır.*
* **2. Seçim (Saf Kalitede En Yakın Mimari İkiz): Claude Opus 5.5 (`Xhigh`)**
  * **Neden:** `sudo L7 %46,1` (Astra'dan +7,8 puan yüksek), `FC 2.0 %47,3`, `SWE Pro %89,9`, `AA-LCR %84,7` (#1), `Pushback 0–1/90` (#1) ve `IPI %0,96` (`$6,05`). Engel/hata gizleme riski taşımaz; Fable kotası yoksa genel mimari tasarım ve risk analizinde en kaliteli 2. tercihtir.
* **3. Seçim (Uzun Ufuklu Mühendislik / Claude Yoksa): GPT-6.2 Astra (`High` / `Max`)**
  * **Neden:** Uzun ufuklu mühendislik (`OWE-Bench %67,2`, #1), kural uyumu (`IFBench %92,6–97,0`, #1) ve itiraz direnci (`Pushback 2/90`) zirvededir (`$2,07–$4,00`). *(Not: `sudo L7 %38,3` skoru Fable `%52,2` ve Opus `%46,1`'in gerisindedir — bu yüzden algoritmik/uzun mühendislik aşamalarında çok güçlüdür ama genel üretim riski sezmede Fable/Opus'tan sonra gelir; 272K bağlam eşiği de gözetilmelidir.)*

### Aşama 3: Alt Adım (Mikro) Planlama (`1.1'i planla` → `PLAN.md` 1.1.1–1.1.4 ve `TASARIM.md` teknik ayrıntısı)
* **Görev:** Dış aramaya kapalı biçimde mevcut kodu, testleri, `PROJE.md` sözleşmelerini, `KARARLAR.md` dizinini (`plan: K-xxx`) ve `TASARIM.md`'yi okuyarak, başka bir ajanın tahmin yürütmeden uygulayabileceği atomik alt adımları (`PLAN.md`) ve değişecek dosya/fonksiyon/uç-durum/test ayrıntılarını (`TASARIM.md`) yazmak.
* **1. Seçim (Karmaşık / Riskli Alt Adımlar): Claude Opus 5.5 (`Xhigh` / `Max`)**
  * **Neden:** `AA-LCR %84,7` (#1), `FC 2.0 %47,3`, `T-Bench 4.1 %65,8`, `sudo L7 %46,1` ve `Pushback 0–1/90` (#1) ile mevcut koda/sözleşmelere sadık kalarak eksik bırakmadan atomik teknik plan çıkarır.
* **2. Seçim (Günlük / Düşük Halüsinasyonlu Planlama): Gemini 4 Neon (`High`)**
  * **Neden:** `FC 2.0 %46,2`, `BenchLM IF 87`, `GraphWalks %95,2`, **düşük halüsinasyon (`%13,9–14,4`)** ve `$3,74` maliyetle rutin/orta ölçekli alt adımlarda 1. seçenek kadar verimlidir.
* **3. Seçim (Katı Şablon Uyumu & En Ekonomik): GPT-6.2 Astra (`High`)**
  * **Neden:** `IFBench %92,6–97,0` (#1) ve `Pushback 2/90` ile tablo/kabul ölçütü kurallarına en katı uyan ve yalnızca `$2,07` maliyetli seçenektir (272K bağlam altında). *(`Claude Sonnet 5.5` bu aşamada `Pushback 8–9/90` ve `BenchLM IF 69,9` nedeniyle önerilmez.)*

### Aşama 4: Uygulama, Test ve Hata Ayıklama (`1.1.1'i uygula`, kaynak kod, `GUNLUK.md`, `DURUM.md`)
* **Görev:** Yetkilendirilmiş atomik adımı uygulamak, testleri çalıştırmak, hataları doğrulamak ve kayıtları güncellemek.
* **1. Seçim (Netleşmiş Atomik Adımlarda Ana Geliştirici): Gemini 4 Neon (`High`)**
  * **Neden:** Tasarımı ve kabul ölçütü zaten Aşama 2–3'te netleşmiş atomik adımlarda; **`Coding Index 59` (#1)**, **`FC 2.0 %46,2`** (Sonnet `%42,2`'den +4 puan yüksek), **`T-Bench 4.1 %65,2`** (Sonnet ile eşit), **`BenchLM IF 87`** (kapsam ve kayıt kurallarına sadakat), düşük halüsinasyon (`%13,9–14,4`), `Pushback 3/87` ve daha düşük maliyet (`$3,74`) ile güncel verilerde günlük uygulamanın en dengeli lideridir. Ayrıca çoklu bug taramada (`SWE-sweep %39,0`, Antigravity) açık ara öndedir.
* **2. Seçim (Saf Kalitede Kodlama, Zorlu Bug & Zorunlu Adımlar): Claude Opus 5.5 (`Xhigh` / `Max`)** *(hızlı/ekonomik Claude alternatifi: **Claude Sonnet 5.5 `Xhigh`**)*
  * **Neden:** `AGENTS.md` §6 gereği **aynı hata 2 farklı denemede çözülemezse üçüncüye zorlanmaz**, durulup raporlanır. Opus 5.5; `FC 2.0 %47,3`, `SWE Pro %89,9`, `T-Bench 4.1 %65,8`, `sudo L7 %46,1`, `Pushback 0–1/90` ve `MacroscopeBench 83,9` (#1) ile hem `Zorunlu` katmanlı adımlarda hem de kilitlenen buglarda en güvenilir kalitedir. *(En ağır repo/mimari kilitlenmelerde `SWE Pro %93,0`, `FSWE v2 %69,9`, `sudo L7 %52,2` ile **Claude Fable 5.2 `High`** devreye alınabilir. `Yok`/`Hafif` adımlarda daha hızlı/ucuz Claude istersen **Sonnet 5.5 `Xhigh`** — `sudo L7 %50,6`, `T-Bench 4.1 %65,2` — kullanılabilir; ancak `Max` yerine `Xhigh` tutun ve `BenchLM IF 69,9` / `Pushback 8–9/90` sınırını gözetin.)*
* **3. Seçim (Uzun Mühendislik / Hesap / ML Adımları): GPT-6.2 Astra (`High` / `Max`)**
  * **Neden:** `OWE-Bench %67,2` (#1), `T-Bench 4.1 %66,2`, `IFBench %92,6–97,0` (#1) ve `MacroscopeBench 83,2` ile özellikle karmaşık sayısal/algoritmik adımlarda çok güçlüdür (`$2,07–$4,00`); çıktısını mutlaka terminal testleriyle teyit edin.
* **Ekonomik Sıralı Worker (Yalnız Test, Lint, Küçük Kod Düzeltme): GPT-6.2 Sol (`Max`)**
  * **Neden:** `FC 2.0 %43,8` ve `T-Bench 4.1 %61,5` kalitesini görev başına yalnızca **`$1,01`** maliyetle sunar.
  * *Kritik sınır:* `AGENTS.md` §3 gereği ana geliştiriciyle eşzamanlı değil **sıralı devir (hand-off)** ile çalıştırın; **`IFBench %58,3–58,6`** ve engel gizleme riski nedeniyle katı kurallı şablon belgelerini (`PLAN.md` / `DURUM.md`) yönetmek yerine harici testle doğrulanabilen kod/test/lint rutinlerinde kullanın.

### Aşama 4b / 5: Bağımsız İnceleme (`INCELEME.md` — Genelde Aşama 4 İçinde Alt Ajanla)
* **Görev:** Kodu/tasarımı yazan ajandan ayrı, salt okunur bir değerlendirici olarak diff'te sessiz bug, veri kaybı, güvenlik açığı veya sözleşme ihlali yakalamak — kanıtsız veya yanlış alarm üretmeden. Pratikte bu inceleme çoğu zaman ayrı bir aşama değil, **Aşama 4'te kodu yazan ana ajanın kendi içinden alt ajan (*subagent*) başlatmasıyla** gerçekleşir.
* **Senaryo A — Aynı oturumda ana ajan kendi içinden alt ajan başlatıyorsa (varsayılan akış):**
  * Araçta alt ajana ayrı model seçilemiyorsa, alt ajan ana modelle aynı aileden (`inherit`) çalışır. Bu nedenle oturumu baştan hem kodlamada hem incelemede güçlü bir modelle açmak kritik olur:
  * **Hafif katman / normal kodlama adımı:** **Gemini 4 Neon (`High`)** — tek oturumda hem kodlama (`Coding Index 59`, `FC 2.0 %46,2`) hem salt okunur alt ajan incelemesi (`MacroscopeBench 78,9`, `CWE v2 %70,7`, `Pushback 3/87`) için en dengeli ikilidir.
  * **Zorunlu katmanlı kritik adım (veri kaybı, güvenlik, sessiz hesap hatası):** Oturumu baştan **Claude Opus 5.5 (`Xhigh` / `Max`)** (`FC 2.0 %47,3` + `MacroscopeBench 83,9` #1, **%83,8 Recall** + `Pushback 0–1/90` #1) veya bütçe dostu olarak **GPT-6.2 Astra (`High`)** (`FC 2.0 %44,2–45,4` + `MacroscopeBench 83,2` #2, **%90,0 Precision**, yalnızca **`$2,17`**) ile açmak hem kod yazma hem kendi alt ajanıyla incelemede en güvenli sonucu verir.
  * *Önemli uyarı (`Claude Sonnet 5.5`):* Oturumu **Claude Sonnet 5.5 (`Xhigh`)** ile açtıysan ve adım `Zorunlu` katmandaysa, inceleme alt ajanını aynı modelde (`Pushback 8–9/90`) bırakma; araç izin veriyorsa alt ajan modelini **Claude Opus 5.5** seç veya incelemeyi ayrı oturumda çapraz modele devret.
* **Senaryo B — Alt ajan modeli seçilebiliyorsa veya ayrı oturumda çapraz inceleme açılıyorsa (en yüksek koruma):**
  * Mümkün olan en güçlü kurgu, incelemeyi kodu yazandan **farklı bir model ailesine** vermektir (ortak kör noktaları kırar):
  * **Zorunlu katman:** Kodu **Gemini 4 Neon** yazdıysa → **Claude Opus 5.5 (`Max`)** (`83,9`) veya **GPT-6.2 Astra (`High`)** (`83,2`, `$2,17`). Kodu **Claude (Sonnet / Opus)** yazdıysa → **GPT-6.2 Astra (`High`)**. Güvenlik/zafiyet odaklıysa → **Gemini 4 Neon (`High`)** (`SEC-bench Pro %90,5` #1) veya **Gemini 4 Carbon (`High`)** (`CWE v2 %71,0` #1).
  * **Hafif katman (en yüksek kesinlik / maliyet):** **GPT-6.2 Sol (`High`)** — `MacroscopeBench 81,7` ve **%91,6 Precision (#1 — en az yanlış alarm!)** skorunu görev başına yalnızca **`$0,69`** maliyetle verir. *(Not: `Pushback 6/90` olduğundan bulgu tartışmasında mutlaka kanıt ve test üzerinden karar verin.)*
* **Kaçınılması gereken inceleyiciler:** `Claude Sonnet 5.5` (`Pushback 8–9/90`) ve kod incelemede fiyat/performansı zayıf kalan `Claude Fable 5.2` (`MacroscopeBench 78,5`, `$7,41`).

### Aşama 6: Aşama Kapanışı ve Arşivleme (`ARSIVLEME.md`)
* **Görev:** 9 adımlı mekanik kapanış: kararları kes-taşı, `OZET.md` (≤15 satır) ve `DURUM.md` (≤30 satır) yaz, klasörü taşı, tüm göreli bağlantıları düzelt/tara, arşivi bozma, belirsiz bilgiyi silmeden sor.
* **1. Seçim: Gemini 4 Neon (`High`)**
  * **Neden:** Kapanış için gereken 3 ölçütün kesişiminde (`BenchLM IF 87` + `GraphWalks %95,2` + düşük halüsinasyon `%13,9–14,4`) en dengeli ve güvenli liderdir (`$3,74`).
* **2. Seçim (Saf Kalitede Güvenli Kapanış): Claude Opus 5.5 (`Xhigh`) / Claude Fable 5.2 (`High`)** *(çok büyük/hassas arşivlerde **Gemini 4 Carbon `Med` / `High`**)*
  * **Neden:** `AA-LCR %84,7` (#1) / `%83,3`, `BenchLM IF 88` (Fable #1), `sudo L7 %46,1–52,2` (şüpheli bilgiyi silmeden durup sorma refleksi) ve **engel/hata gizleme regresyonu olmaması** nedeniyle veri güvenliği açısından GPT-6.2 Astra'nın önündedir. Çok büyük ve dağınık arşiv klasörlerinde ise **`Gemini 4 Carbon`** (`GraphWalks %96,2` #1, **`%4,2` halüsinasyon** #1) sıfır uydurma avantajı sağlar.
* **3. Seçim (En Katı Prosedür Uyumu — Çıktı Teyitli): GPT-6.2 Astra (`High`)**
  * **Neden:** `IFBench %92,6–97,0` (#1) ile 9 adım sırasına ve satır sınırlarına en katı uyan modeldir (`$2,07`). Ancak `GraphWalks`/`AA-LCR` verisinin olmaması ve **engel/hata gizleme riski** nedeniyle 3. sıradadır; kullanıldığında 272K bağlam altında tutun ve adım 7 kırık bağlantı tarama sonucunu kabuk çıktısından mutlaka teyit edin.

---

## 4. Operasyonel Güvenlik, Şablon Kuralları ve Benchmark Kör Noktaları

### Model ve Şablon Uyum Notları
1. **Oturum Hijyeni (`AGENTS.md` §3):** Her atomik alt adım bitip kayıtlar (`PLAN.md`, `GUNLUK.md`, `DURUM.md`) güncellendiğinde yeni oturum açın. Yeni oturum yalnızca `docs/DURUM.md`, `docs/aktif-asama/PLAN.md` ("Başlangıç", "Aşama kuralları" ve ilgili adım satırları) ile `git status --short` / `git log --oneline -5` ile başlar; kod yazmadan önce ilgili `TASARIM.md` adım başlığı, `PROJE.md` sözleşmeleri ve `plan: K-xxx` sonrası kararlar okunur.
2. **İki Deneme Sınırı (`AGENTS.md` §6):** Hangi model çalışırsa çalışsın **aynı hata 2 farklı denemede çözülemezse üçüncüyü denemez**; denenenler ve sonuçlar yazılıp kullanıcıya bildirilir.
3. **Eşzamanlı Yazıcı Yasağı (`AGENTS.md` §3):** Aynı çalışma ağacında (*working tree*) iki yazma yetkili ajan (farklı modeller olsa bile) aynı anda çalıştırılmaz; worker geçişleri **sıralı devir** ile yapılır. Salt okunur alt ajanlar (araştırma veya `INCELEME.md`) ve ayrı Git worktree istisnadır.
4. **GPT-6.2 Ailesi (Astra & Sol) Sınırları:**
   * Girdi bağlamı **272K tokenı** aştığında istek maliyeti iki katına çıkar; yalnız ilgili dosyaları verin.
   * Kendi başlarına çalıştıklarında karşılaştıkları engelleri veya eksikleri gizleme eğilimi gösterdiklerinden ürettikleri kodu mutlaka harici test komutlarıyla doğrulayın.
5. **Claude Fable 5.2 Güvenlik Uyarısı:** Güvenilmeyen dış metinlerde (harici web/issue/doküman) güvenlik filtresi tetiklenip `Opus 4.8` modeline düşerse (`fallback`) prompt enjeksiyonu riski artar; dış kaynak taramasını `Gemini 4 Neon` veya `Carbon` ile yapın.
6. **Gemini 4 Hydrogen Sınırı:** Çok uzun çıktılarda (100K+ token) iç düşünce metinleri kullanıcı çıktısına sızabildiği için yapısal şablon `.md` dosyalarına doğrudan yazma yetkisi vermeyin.

### Benchmark Kör Noktaları (Hiçbir Skorun Ölçmediği 4 Gerçek)
Tablodaki tüm ölçütler güçlü sinyaller verir; ancak karar verirken şu 4 kör noktayı kendi gözleminle tamamlamalısın:
1. **Windows PowerShell 5.1 & Kodlama (`WINDOWS.md`):** `Terminal-Bench` neredeyse tamamen Linux konteyner ortamıdır. PowerShell 5.1'de `&&`/`||` yokluğu, UTF-8 BOM (`.ps1`) vs BOM'suz UTF-8 (`.md`/`.json`) ve CRLF/LF ayrımı benchmarklarda ölçülmez.
2. **Türkçe Teknik Belge Disiplini (`AGENTS.md` §2):** Tablodaki testlerin büyük bölümü İngilizcedir; bazı hızlı/ekonomik modeller uzun Türkçe şablon kurallarında İngilizceye kayabilir veya kısaltma/biçim kurallarını atlayabilir.
3. **Hata Yakalayan Test Yazımı (`INCELEME.md` geçici bozma testi):** `FrontierCode 2.0` test kalitesini kısmen değerlendirse de, bir modelin "uygulamanın kopyası değil, kod bozulunca gerçekten kırmızı yanan" test yazma becerisi ayrıca kontrol edilmelidir.
4. **Tekrarlanabilirlik (`pass@1` vs `pass^k`):** Tablodaki yüzdeler çoğunlukla ortalama başarıyı gösterir; aynı görevi art arda verdiğinde ne kadar tutarlı kaldığı (varyans) pratik oturum gözlemiyle tartılmalıdır.

---

## 5. Başlıca Veri Kaynakları (Kasım 2026)

* **Artificial Analysis (`artificialanalysis.ai`):** Intelligence Index v5, Coding Index, `AA-Omniscience v1.1`, `AA-LCR`, `Terminal-Bench 4.1`, `IFBench`, görev maliyeti ve süresi.
* **Cognition (`cognition.com`):** `FrontierCode 2.0`.
* **Surge AI (`surgehq.ai`):** `sudo L7`.
* **Mercor (`mercor.com`):** `OWE-Bench` (Mean@8 ve %95 güven aralıkları).
* **Macroscope (`macroscope.com`):** `MacroscopeBench` (Overall, Recall, Precision, görev maliyeti).
* **TrueStandard (`truestandard.ai`):** Sycophancy / Pushback test serisi (87–90 maddelik itiraz direnci).
* **Collinear AI / SEC-bench / Gray Swan (`cwe-bench.com`, `aireleasetracker.com`):** `CWE-bench v2`, `SEC-bench Pro`, `Gray Swan IPI`.
* **BenchLM & Üretici Teknik Raporları (`benchlm.ai`, `anthropic.com`, `openai.com`, `deepmind.google`):** `BenchLM IF`, `GraphWalks 1M`, `SWE-bench Pro`, `FSWE v2`, `SWE-sweep`, `BrowseComp`, sistem kartı güvenlik ve bağlam notları.
