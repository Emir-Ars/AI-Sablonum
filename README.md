# AI proje şablonu (Codex + Claude + Gemini)

Codex, Claude Code, Gemini CLI, Gemini Code Assist ve Google Antigravity ile aynı çalışma düzenini kullanmak için kurulan küçük bir kural ve belge paketi.

Ortak kurallar proje kökündeki `AGENTS.md` dosyasındadır. Codex ve Google Antigravity bu dosyayı doğrudan okur ([Antigravity kural dosyaları](https://antigravity.google/docs/rules)); kurucu Claude için `CLAUDE.md`, Gemini CLI ve Gemini Code Assist için `GEMINI.md` (`@AGENTS.md`) giriş dosyalarını üretir.

Dayandığı fikirler:
- **Kısa çekirdek:** her oturumda yalnız bir sayfalık kural ve durum notu yüklenir. Planlama, inceleme ve teslim rehberleri işi gelince okunur.
- **Ölçülebileni betik denetler:** `kontrol` testleri kendisi çalıştırır, farkta silinen testi, gevşetilen eşiği ve yarım işi arar. "Bitti" sözü değil, betiğin sonucu sayılır.
- **İş başına tek dosya:** hedef, kabul ölçütü, yaklaşım, notlar ve sonuç aynı yerdedir. Küçük iş dosya istemez.
- **Sınır yazılır, tarif yazılmaz:** ajan yöntemi kendisi seçer; ana dala ekleme, birleştirme, silme ve mimari seçim sana sorulur.

![Proje akışı](gorseller/akis.svg)

## Kurulum

Şablon paketinin kökünde Windows PowerShell ile:

```powershell
powershell.exe -NoProfile -File .\kur.ps1 -TargetDirectory "C:\Projeler\ProjeAdi"
```

Betik çalıştırma engellenirse yalnız bu işlem için:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\kur.ps1 -TargetDirectory "C:\Projeler\ProjeAdi"
```

Kontrol betiği için Python 3.11 veya yenisi ve Git gerekir; ek paket gerekmez. Kurucu yalnız yeni dosya ekler. Kurulacak dosyalardan biri hedefte varsa hiçbir şey yazmadan durur. Ağ veya Git işlemi yapmaz; `.claude`, `.codex`, `.gemini` ve diğer global klasörlere dokunmaz. Projendeki diğer dosyalar olduğu gibi kalır.

Windows'ta araçlar Markdown dosyalarını CRLF satır sonuyla kaydedebilir; o zaman Git bütün dosyayı değişmiş gösterir ve küçük kayıt değişiklikleri büyük fark gibi görünür. Projenin `.gitattributes` dosyasına `*.md text eol=lf` satırını eklemen önerilir. Kurucu ve güncelleyici bu dosyaya yazmaz; satırı sen eklersin.

Ajana repo bağlantısını verip kurdurmak istersen şunu söyleyebilirsin:

> Bu şablon reposunu geçici bir klasöre indir, kur.ps1 ile şu anki projeme kur, kurulum sonucunu göster ve geçici klasörü yalnız benim onayımla sil.

### Kurulumdan sonraki ilk mesaj

`kontrol.json` boş komut listesiyle gelir ve betik gerçek bir komut yazılana kadar yeşil vermez. Bu yüzden ilk iş onu doldurmaktır.

Yeni projede:

> İlk iş olarak kapıları kur: test, lint, tip denetimi ve modül sınırı aracını seçmeden önce önerini ve bedelini göster. Onayımdan sonra kur, komutlarını kontrol.json dosyasına yaz ve kontrol betiğini yeşile getir.

Kodu olan projede:

> docs/PROJE.md dosyasını gerçek koda bakarak doldur: amaç, komutlar, modül sınırları, sözleşmeler, değişmezler ve tuzaklar. Koddan kolayca anlaşılanı yazma. Projenin var olan test, lint ve tip komutlarını kontrol.json dosyasına yaz, kontrol betiğini çalıştır ve sonucu göster. Ürün kodunu değiştirme.

## Var olan projeye kurulum

Hedefte `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `kontrol.json` veya `docs/` altında kurulacak dosyalardan aynı adlı biri varsa kurucu hiçbir şey yazmadan durur. Elle birleştirmek için:

1. Şablonu boş bir geçici klasöre kur.
2. Projendeki mevcut `AGENTS.md` / `CLAUDE.md` / `GEMINI.md` içeriğini kurulan `AGENTS.md` dosyasının "Projeye özel kurallar" bölümüne taşı.
3. Projendeki `CLAUDE.md` ve `GEMINI.md` dosyalarının ilk satırına `@AGENTS.md` ekle.
4. Çakışmayan dosyaları (`kontrol.json` ve `docs/`) projene kopyala.

Not: Elle birleştirmede `.ai-sablon/kurulum.json` oluşturulmadığı için ileride `guncelle.ps1` kullanılamaz; şablon güncellemeleri de elle birleştirilir.

Uyarı: projen `docs/` klasörünü MkDocs, Docusaurus veya GitHub Pages gibi bir belge sitesi için kullanıyorsa şablon belgeleri o sitede yayımlanabilir; site ayarında bu dosyaları dışarıda bırak.

## Önerilen araç izin ayarları

`AGENTS.md` içindeki kurallar düz metindir; ajanın bunlara uyması model davranışına bağlıdır. Asıl teknik koruma ve gereksiz izin pencerelerinin azaltılması aracın kendi izin ayarlarıyla yapılır. Aşağıdakiler yalnız öneridir; kurucu ve ajan bu dosyalara yazmaz, onları sen oluşturursun.

**Claude Code.** Proje düzeyinde `.claude/settings.json` (söz dizimi [Claude Code ayar belgesinden](https://code.claude.com/docs/en/settings) ve [izin belgesinden](https://code.claude.com/docs/en/permissions) doğrulandı):

```json
{
  "attribution": { "commit": "", "pr": "" },
  "permissions": {
    "allow": [
      "Bash(git status *)",
      "Bash(git log *)",
      "Bash(git diff *)",
      "PowerShell(git status *)",
      "PowerShell(git log *)",
      "PowerShell(git diff *)"
    ],
    "deny": [
      "Bash(git push --force *)",
      "Bash(git reset --hard *)",
      "Bash(git clean *)",
      "PowerShell(git push --force *)",
      "PowerShell(git reset --hard *)",
      "PowerShell(git clean *)",
      "Read(./.env)",
      "Read(./.env.*)"
    ]
  }
}
```

- **Windows'ta kuralları iki araç için de yaz.** Claude Code komutları Bash ve PowerShell araçlarıyla çalıştırır; `Bash(...)` kuralı PowerShell'de çalışan komutu kısıtlamaz. Git Bash kurulu Windows'ta yalnız `Bash(...)` yasağı yazarsan PowerShell aracı o oturumda kapanır; `PowerShell(...)` eşini eklemek aracı hem açık tutar hem korur ([araç belgesi](https://code.claude.com/docs/en/tools-reference#bash-deny-rules-also-turn-off-the-powershell-tool)).
- `attribution` satırı commit ve birleştirme isteği metnine yapay zekâ imzası eklenmesini araç düzeyinde kapatır ([ayar listesi](https://code.claude.com/docs/en/settings-reference#attribution)).
- Şablon ana dala eklemeden önce ajanın sana sormasını ister. Aracın da ayrıca sormasını istersen `permissions` içine `"ask": ["Bash(git merge *)", "PowerShell(git merge *)", "Bash(git push * main)", "PowerShell(git push * main)"]` ekle; dal adı yazılmamış yalın `git push` bu kurala uymaz.
- `allow` listesine kontrol betiğini de ekleyebilirsin: `Bash(python docs/rehber/kontrol.py *)` ve `PowerShell(python docs/rehber/kontrol.py *)`. Dikkat: betik `kontrol.json` içindeki her komutu çalıştırır ve ajan o dosyayı değiştirebilir; bu izin o komutlara da izin demektir. Değişikliği kontrol çıktısında `kontrol ayarı` bulgusu olarak görürsün.
- Bu kurallar komut metnini eşler: belgeye göre `git -C . push` gibi farklı yazılmış bir komut `Bash(git push *)` kuralına uymaz. Bu liste ek bir güvenlik katmanıdır, tek başına kesin engel değildir. `git push --force` yerine `-f` kısaltmasını ayrıca yasaklamak istersen `Bash(git push -f *)` ve `PowerShell(git push -f *)` ekle.
- `Read(...)` ve `Edit(...)` yasakları Claude'un dosya araçlarına ve tanıdığı dosya komutlarına (ör. `cat`, `head`) uygulanır; dosya adını vermeden okuyan komutlara (ör. `grep -r`) ve dosyayı kendisi açan betiklere (Python, Node) uygulanmaz. Codex bu dosyayı okumaz. Ajanın hiç okumaması gereken veri için kod içinde erişim kontrolü ve test kullan; işletim sistemi düzeyinde koruma için aracın sandbox ayarına bak ([belge](https://code.claude.com/docs/en/permissions)). Belgeye göre Claude Code yerel Windows'ta komutları sandbox'sız çalıştırır ([sandbox belgesi](https://code.claude.com/docs/en/sandboxing)).

**Codex.** Onay ve sandbox ayarları `config.toml` dosyasında yapılır: kullanıcı düzeyinde `~/.codex/config.toml`, proje düzeyinde `.codex/config.toml` (yalnız güvenilen projelerde yüklenir). İlgili anahtarlar `approval_policy` (ör. `"on-request"`) ve `sandbox_mode` (ör. `"workspace-write"`) anahtarlarıdır. Geçerli değerlerin tam listesini [Codex belgesinden](https://developers.openai.com/codex/config-basic) kontrol et; bu README'de yalnız belgede örnek olarak geçenler anılmıştır.

**Gemini CLI.** Kullanıcı düzeyi ayarlar `~/.gemini/settings.json`, proje düzeyi ayarlar `.gemini/settings.json` dosyasında yapılır. Sandbox (`--sandbox` / `GEMINI_SANDBOX`) ve kural tabanlı araç izinleri (`allow`, `deny`, `ask_user` ile Policy Engine) için [Gemini CLI yapılandırma](https://geminicli.com/docs/get-started/configuration) ve [Policy Engine](https://geminicli.com/docs/core/policy-engine) belgelerine bak.

## Kontrol betiği

```powershell
python docs/rehber/kontrol.py              # komutları çalıştırır ve farkı tarar
python docs/rehber/kontrol.py --fark       # yalnız farkı tarar, bütün bulguları gösterir
python docs/rehber/kontrol.py --taze-mi    # son yeşil sonuç şimdiki kod için geçerli mi
```

Çıkış kodu 0 yeşil, 1 kırmızı, 2 "kontrol yapılamadı" demektir. Ayarı proje kökündeki `kontrol.json` dosyasıdır:

```json
{
  "commands": [
    {"name": "testler", "run": "{python} -m pytest -q"},
    {"name": "lint", "run": "ruff check ."},
    {"name": "modül sınırları", "run": "lint-imports"}
  ],
  "fileLimits": {
    "AGENTS.md": {"maxBytes": 12000},
    "docs/DURUM.md": {"maxLines": 20},
    "docs/PROJE.md": {"maxLines": 100}
  }
}
```

- Komutlar yukarıdakiler olmak zorunda değil; projenin gerçek komutlarını yaz. Modül sınırını ve karmaşıklığı betik kendisi ölçmez, dilin aracı ölçer (Python'da import-linter, JavaScript'te dependency-cruiser, Java'da ArchUnit).
- Bulgu hata demek değildir, gerekçe ister. Değişiklik bilerek yapıldıysa ajan iş dosyasına `F-1a2b3c4d: os içe aktarması eklentileri kaydediyor` gibi bir satır ekler; neden en az 20 karakter olmalıdır. Açıklanan bulgu listede görünmeye devam eder; gizli bilgi açıklamayla kapanmaz.
- `fileLimits` kuralların ve durum notunun yeniden şişmesini önler. Uzun özel kuralın varsa sınırı sen yükselt.
- Betik zayıf ama geçen testi, ustaca yumuşatılmış beklentiyi ve yanlış anlaşılmış isteği yakalayamaz. Bunlar için kabul ölçütü ve bağımsız inceleme vardır.

**CI'da çalıştırma.** Yerel sonuç elle de yazılabilir; bağlayıcı olan CI'daki koşudur. Kurucu CI dosyası yazmaz. GitHub Actions kullanıyorsan `.github/workflows/kontrol.yml` için başlangıç:

```yaml
name: kontrol
on:
  pull_request:
  push:
    branches: [main]
permissions:
  contents: read
jobs:
  kontrol:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v6
        with:
          fetch-depth: 0
      - uses: actions/setup-python@v6
        with:
          python-version: '3.13'
      # Projenin bağımlılıklarını kuran adımı buraya yaz.
      - if: github.event_name == 'pull_request'
        run: python docs/rehber/kontrol.py --temel "origin/${{ github.base_ref }}"
      - if: github.event_name == 'push'
        run: python docs/rehber/kontrol.py --temel "${{ github.event.before }}"
```

`fetch-depth: 0` geçmişin tamamını indirir; betik farkı onunla bulur. Ana dala push'ta karşılaştırma bir önceki commit ile yapılır, yoksa fark boş çıkar. Deponun ilk push'unda önceki commit yoktur ve GitHub yalnız sıfırlardan oluşan bir kimlik gönderir; betik o zaman bütün depoyu yeni sayar, eski kodda duran işaretler de o koşuda bulgu olur.

## Kurulu projeyi güncelleme

Daha önce `kur.ps1` ile kurduğun bir projeyi yeni şablon sürümüne getirmek için paketin kökünde (proje v0.6.0'dan eskiyse önce "Eski düzendeki projeler" bölümünü oku):

```powershell
# Önce kuru çalıştırma: yalnız rapor verir, hiçbir dosya yazmaz
powershell.exe -NoProfile -File .\guncelle.ps1 -TargetDirectory "C:\Projeler\ProjeAdi"

# Raporu beğendiysen uygula
powershell.exe -NoProfile -File .\guncelle.ps1 -TargetDirectory "C:\Projeler\ProjeAdi" -Uygula
```

| Durum | Ne olur |
|---|---|
| Yeni şablonda olan, projede ve kurulum kaydında olmayan dosya | Eklenir |
| Dosya kurulumdan beri değişmemiş, şablondaki hâli farklı | Güncellenir |
| Dosya şablonla zaten aynı | İşlem yok |
| Dosyayı kurulumdan sonra sen değiştirmişsin | Dokunulmaz, raporlanır |
| Kurulum kaydında olup projede olmayan dosya | Sildiğin sayılır, geri yazılmaz |
| Kurulum kaydında olup yeni şablonda olmayan dosya | Silinmez, raporlanır |
| `AGENTS.md` | "Projeye özel kurallar" başlığından önceki ortak kısım, kurulumdan beri değişmemişse veya bilinen bir eski şablon sürümüyle birebir aynıysa yenilenir; başlık ve sonrası aynen korunur, dosyanın satır sonu biçimi (CRLF/LF) korunur |

- **Güvenlik:** üzerine yazılan her dosyanın eski hâli önce `.ai-sablon/yedek/<tarih-saat>/` altına kopyalanır. Hiçbir dosya silinmez. Yedek alınamazsa hiçbir dosya değiştirilmez. Kurulu sürüm paketten yeniyse güncelleme reddedilir. Yedekler ve elle birleştirme dosyası Git'te izlenmeyen dosya olarak görünür; istersen projenin `.gitignore` dosyasına `.ai-sablon/yedek/` ve `.ai-sablon/yeni-AGENTS-ortak.md` satırlarını ekle (kurucu ve güncelleyici `.gitignore` dosyasına yazmaz).
- **Sınırlar:** yalnız satır sonu (CRLF/LF) farkı olan dosya "aynı" sayılır ve yeniden yazılmaz; içeriği kurulumdan beri değişmemiş ama satır sonu CRLF↔LF dönmüş rehber ve şablon dosyaları da yeni sürümde güncellenir ve hedef `.md` dosyasının CRLF biçimi korunur. Bunun dışındaki karşılaştırma bayt düzeyindedir: BOM eklenmiş veya içeriği değişmiş dosya "sen değiştirmişsin" diye raporlanır ve güvenli tarafta kalınır. Hedefte `.ai-sablon/kurulum.json` yoksa betik çıkış kodu 1 ile durur.
- Betik yalnız `kur.ps1` ile kurulmuş projeler içindir. Eski düzenden geçiş dışında yedekten geri yükleme yapmaz; geri almak için yedek klasöründeki dosyayı kendin kopyalarsın.


Güncellemeden sonra ajana şunu söyle: "Ortak kısım güncellendi. Projeye özel kurallarda ve docs/rehber/proje-*.md dosyalarında artık ortak kurala girmiş veya onunla çelişen maddeleri listele. Değişiklik yapma, önce listeyi göster." Silmek veya değiştirmek senin kararındır. `kontrol.py` yenilendiyse sonraki kontrol bunu `kontrol ayarı` bulgusu olarak gösterir; açıklaması `F-1a2b3c4d: şablon v0.7.0 güncellemesi ile kontrol.py yenilendi` gibi yazılır.

### Eski düzendeki projeler

v0.2.0 ile v0.5.0 arası projeler aşama düzenini (`docs/aktif-asama/`, `docs/kurallar/`) kullanır. Aynı `guncelle.ps1` onları yeni düzene geçirir. Geçiş yalnız aşama kapalıyken yapılır; açık aşamada betik nedenini söyler ve hiçbir dosyaya dokunmaz. Açık aşamayı eski rehberlerle bitir, onlar projenin içinde çalışmaya devam eder.

1. Ajana "aşamayı kapat" de ve çıkan değişikliği commit et.
2. Yukarıdaki kuru çalıştırmayı yap. Rapor her dosyanın nereye gideceğini, engelleri ve ajana kalan işleri yazar.
3. `-Uygula` ile çalıştır, farkı gözden geçir ve commit et.
4. Ajana "docs/isler/0-yeni-duzene-gecis.md işini uygula" de. Betik yalnız dosya taşır; anlam isteyen kısım bu işin ölçütleridir ve `docs/DURUM.md` iş bitene kadar onu gösterir.

| Eski dosya | Geçişte ne olur |
|---|---|
| `AGENTS.md` | Ortak kısım yenilenir, "Projeye özel kurallar" bayt bayt kalır |
| `docs/kurallar/` ve boş `docs/aktif-asama/` | `docs/arsiv/eski-duzen/` altına taşınır. Kendi eklediğin dosya (`proje-*.md`) yerinde kalır, içinde hiçbir şey olmayan klasörler silinir |
| `docs/KARARLAR.md` | Her dizin satırı yeni tabloda bir satır olur; elenen yaklaşımlar ve kendi açtığın bölümler aynen geçer, yalnız eski karar başlıklarına ve taşınan dosyalara giden bağlantılar arşivdeki yeri gösterir. Eski dosya tam metinleriyle arşivde durur |
| `docs/DURUM.md` | Yeniden yazılır, eskisi arşivde durur |
| `docs/ACIK_KONULAR.md` | Dolu ise yerinde kalır; maddelerini ajan kararlara, "Tuzaklar" ve "Borçlar" bölümlerine dağıtır |
| `docs/PROJE.md`, `docs/YOL_HARITASI.md` | Yerinde kalır; ajan yeni başlıklara geçirir. `PROJE.md` dosyasının bir kopyası arşive girer |
| `docs/aktif-asama/arastirma/` | Belgelerin `docs/arastirma/` altına taşınır |
| `docs/arsiv/`, `docs/arastirma/` | Dokunulmaz |

- **Durduran durumlar:** açık aşama, commit edilmemiş değişiklik, `AGENTS.md` ortak kısmında kendi değişikliğin, dolu hedef ad, salt okunur dosya, klasör olması gereken yerde duran dosya, UTF-8 olmayan aşama dosyası. Kuru çalıştırma da aynı engellerde durur.
- **Yarıda kalırsa:** hata olursa betik yaptığını kendisi geri alır. Bilgisayar kapanırsa sonraki çalıştırma bunu fark eder ve aşağıdaki komutu ister.
- **Geri alma:** `guncelle.ps1 -TargetDirectory "C:\Projeler\ProjeAdi" -GeriAl -Uygula` projeyi geçişten önceki hâline döndürür (`-Uygula` olmadan yalnız söyler). Geçişten sonra değişen dosya varsa hiçbirine dokunmaz ve adını yazar; o durumda geçiş commit'i için `git revert` kullan. Salt okunur dosyada da baştan durur. Başka programın açık tuttuğu bir dosya yüzünden ortasında kalırsa kaç işlemi geri aldığını söyler; dosyayı kapatıp aynı komutu yeniden çalıştırınca kaldığı yerden bitirir.
- **CI:** eski betikleri çağıran dosyalar raporda uyarı olarak çıkar. `sablon-kontrol.ps1` çalıştıran bir CI adımı geçişten sonra kırılır; yerine `kontrol.py` adımını koy.

Yeni `kur.ps1` eski düzendeki projeye kurulum yapmaz. v0.1.0 geçişi desteklenmez.

Sürümler arasında ne değiştiği `SURUM_NOTLARI.md` dosyasındadır.

## Kurulan dosyalar

```text
ProjeAdi/
├── AGENTS.md                 Ortak kurallar (5 KB'tan kısa; Codex ve Antigravity doğrudan okur)
├── CLAUDE.md                 @AGENTS.md
├── GEMINI.md                 @AGENTS.md
├── kontrol.json              Test, lint, tip ve sınır komutları, boyut sınırları
├── .ai-sablon/kurulum.json   Kurulan sürüm ve dosya özetleri
└── docs/
    ├── DURUM.md              Şu an neredeyiz (en çok 20 satır, oturum başında okunur)
    ├── PROJE.md              Koddan çıkmayan bilgi, sınırlar, tuzaklar, borçlar (en çok 100 satır)
    └── rehber/               Yalnız işi gelince okunur
        ├── planla.md         İş dosyası, karar satırı ve yol haritası nasıl yazılır
        ├── is-sablonu.md     Boş iş dosyası
        ├── incele.md         Riskli işte bağımsız inceleme
        ├── teslim.md         Kontrol, commit, CI, iş ve aşama kapatma
        ├── windows.md        PowerShell ve dosya kodlaması
        └── kontrol.py        Kontrol betiği
```

Ajan şunları ilk gerektiğinde açar; küçük proje hiçbirini görmez:

```text
docs/
├── isler/3.1-kisa-ad.md      İş başına tek dosya
├── KARARLAR.md               Karar başına tek satır
├── YOL_HARITASI.md           Yalnız büyük projede aşamalar ve sıra
└── arastirma/                Senin araştırma belgelerin
```

## İşin ağırlığı

| Ağırlık | Ne zaman | Ne yapılır | Ne yazılır |
|---|---|---|---|
| Küçük | Tek oturumda biter, kolay geri alınır, sözleşme ve veri değişmez, inceleme gerekmez | Yap, test et, `kontrol` | Yalnız commit mesajı |
| Normal | Kalan işler | Önce iş dosyası, sonra kod | Bir iş dosyası, gerekirse karar satırı |
| Büyük | Birden çok oturum veya aşama | Yol haritası, parça başına yeni oturum | Yol haritası ve iş dosyaları |
| Riskli (her boyda) | Para, veri kaybı, güvenlik, sessiz yanlış sonuç | Tasarım ve kod bağımsız incelenir | Bulgu ve sonucu iş dosyasında |

## Kullanım

| Ne zaman | Ne yaparsın | Ajana örnek mesaj |
|---|---|---|
| Büyük projenin başı | Araştırma belgelerini `docs/arastirma/` altına koy | "Araştırma belgelerini oku, yalnız yol haritasını hazırla." |
| Aşamaya başlarken | O aşamanın belgelerini aynı klasöre ekle | "2. aşamayı planla: işlere böl, iş dosyalarını yaz, uygulama yapma." |
| İşi planla | Ajan iş dosyasını yazar ve durur. Aşama planlandıysa iş dosyaları hazırdır; bunu yalnız tek iş eklerken veya plan eskidiğinde kullan | "3.1'i planla." |
| Yalnız sohbette değerlendir | Ajan önerisini sohbette gösterir | "3.1'i sohbette değerlendir, dosyaya yazma." |
| Uygulama | Ajan kodu, testi, incelemeyi, kaydı ve çalışma dalına commit ile push'u bitirir; ana dala eklemeden önce sorar | "3.1'i uygula." |
| Uygulama (aralık) | Aradaki işlerde durmaz | "3.1 ile 3.3 arasını uygula." |
| Küçük düzeltme | Dosya açılmadan yapılır | "README'deki yazım hatasını düzelt." |
| Yeni kural | Çalışırken söyle | "Bundan sonra bütün tarihler UTC olsun, kurallara ekle." |
| Yeni oturum | Durumu okut | "Yarım kalan işi dosyalardan bul ve özetle, henüz uygulama yapma." |
| Aşama bitince | Kapat | "2. aşamayı kapat." |

Planı beğenmen uygulama izni değildir; uygulamayı "3.1'i uygula" gibi ayrı bir mesajla sen başlatırsın.

## Hafıza ve kayıt

- **Ne zaman yazılır:** karar, işe yaramayan deneme ve yarım kalan iş oluştuğunda yazılır, oturum sonu beklenmez. Ani kesintide son kayıttan sonraki iş kaybolabilir.
- **Ne okunur:** yeni oturumda `AGENTS.md`, `docs/DURUM.md`, son commit'ler ve sürüyorsa iş dosyası. Eski kararlar ve işler konu adıyla aranır, baştan okunmaz.
- **Hafıza nerede:** her proje kendi hafızasını kendi reposunda tutar. `.ai-sablon/kurulum.json` ilerleme günlüğü değildir; güncelleyicinin kullandığı sürüm ve dosya özetleridir.

### Kayıt nerede durur?

| Durum | Anlamı | Nasıl anlaşılır |
|---|---|---|
| 1. Dosyaya yazıldı | Yalnız bu bilgisayarda; Git geçmişinde yok | `git status` dosyayı değişmiş gösterir |
| 2. Yerel commit oluşturuldu | Yerel Git geçmişinde; GitHub'da henüz yok | `git log` commit'i gösterir; `git status -sb` "ahead" der |
| 3. GitHub'a push edildi | Uzak depoda | Push çıktısı başarılıdır ve `git ls-remote origin <dal>` yerel commit kimliğini gösterir |

Başlattığın işin çalışma dalına commit ve push'u o işin parçasıdır; ana dala commit ve push, birleştirme ve dal silme ayrıca sorulur. Zamanlanmış veya kancayla çalışan otomatik commit yoktur.

## Biten iş ve aşama

Kapanış sırası hep aynıdır: önce iş dosyası, `docs/PROJE.md` ve `docs/DURUM.md` güncellenir, sonra `kontrol` yeşil olur, en son kod ve kayıtlar birlikte commit edilir. Kontrolden sonra değişen `docs/DURUM.md` veya `docs/PROJE.md` yeşil sonucu geçersiz kılar.

Biten iş dosyası yerinde kalır, taşınmaz. Sonradan çıkan hata yeni bir iş olur ve eskisine bağlanır. Böylece bağlantılar kırılmaz, ajan da eski işi yalnız ararken görür.

"2. aşamayı kapat" dediğinde ajan `docs/PROJE.md` dosyasında eskiyen satırı siler, bekleyen kararları ve "Borçlar" listesini sana sunar, bütün testleri çalıştırır, aşama ölçütlerini kanıtla karşılaştırır ve yol haritası satırını kapatır. Seçtiğin borçlar sonraki aşamanın ilk işi olur. Sonraki aşamayı sen başlatırsın.

## Kuralları değiştirmek

- **Tek projede kalıcı kural:** ajana söylemen yeterli; `AGENTS.md` sonundaki "Projeye özel kurallar" bölümüne ekler.
- **Uzun, yalnız belirli işlerde gereken kural:** `docs/rehber/proje-<konu>.md` dosyasına yazılır; `AGENTS.md` içinde tek satırlık işaretçi kalır.
- **Yalnız bir işi ilgilendiren kural:** o işin dosyasındaki "Sınırlar" satırına yazılır.
- **Bütün projeler için:** bu repoda `genel/KURALLAR.md` düzenlenir. Kurulmuş projeler kendiliğinden güncellenmez.

## Bu repodaki dosyalar

Şablonu geliştirmek için VS Code'da bu klasörü açıp ajanla doğrudan çalışabilirsin. Kök `AGENTS.md` (ve onu yükleyen `CLAUDE.md` ile `GEMINI.md`) kısa geliştirme rehberidir. Yukarıdaki iş ve kayıt düzeni şablonu kurduğun projelerde geçerlidir.

| Dosya | Görev |
|---|---|
| `AGENTS.md`, `CLAUDE.md`, `GEMINI.md` | Bu şablon deposunun geliştirme rehberi ve araç girişleri |
| `genel/KURALLAR.md` | Hedef projeye `AGENTS.md` olarak kurulan kurallar |
| `sablon/` | Hedef projeye kurulan belgeler, rehberler, kontrol betiği ve ayarı |
| `kur.ps1`, `surum.json` | Kurucu ve kurulacak dosya listesi |
| `guncelle.ps1`, `gecis.ps1` | Kurulu projeyi yeni şablon sürümüne getirir (kuru çalıştırma ve yedekli uygulama); ikincisi eski düzenden geçişin planı ve geri alması |
| `SURUM_NOTLARI.md` | Sürümler arasında ne değişti |
| `MODEL_SECIMI.md` | Hangi işe hangi model |
| `docs/DURUM.md`, `docs/OLAY_DEFTERI.md` | Şablonun güncel durumu; şablonun engelleyemediği kaçışlar |
| `tests/kur-smoke.ps1` | Kurucu ve güncelleyicinin duman testi (Windows) |
| `tests/bilinen-hashler.ps1` | Eski ortak kural hash listesini ana dalda yayımlanmış metinlerle karşılaştırır (tam geçmiş gerekir) |
| `tests/test_kontrol.py`, `tests/test_paket.py` | Kontrol betiğinin ve kurulan paketin testleri (Linux ve Windows) |
| `gorseller/akis.svg` | Akış görseli |

Sürüm 0.7.0, durum "geliştirme". Doğrulama sonuçları ve açık sınırlar `docs/DURUM.md` içindedir.
