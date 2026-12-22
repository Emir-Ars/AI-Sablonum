# Aşama kapanışı ve arşivleme

Bu dosya bir aşama kapatılırken ve kapanmış bir aşamadaki hata düzeltilirken ("Kurallar" bölümü) okunur. Amaç: sonraki aşamada ajanın eski aşamanın yazılarını okumaması, ama sonraki aşamaları etkileyen hiçbir bilginin kaybolmaması.

## Ne zaman

- Aşamanın bütün alt adımları "Doğrulandı" durumunda,
- `PLAN.md` içindeki aşama kapanış ölçütleri karşılanmış,
- kullanıcı açıkça "aşamayı kapat" demiş.

Bunlardan biri eksikse kapatma; eksik olanı kullanıcıya söyle.

## Yetki

Kullanıcının "aşamayı kapat" veya "arşivle" demesi şu işleri kapsar; her biri için ayrıca onay istenmez:

- Zaten verilmiş kararları ve belgelerden kesin olan bilgiyi ilgili aktif belgeye aktarmak (numaralar değişmez).
- Kapanış özetini yazmak, `docs/kurallar/betikler/arsivle.ps1` ile klasörü taşımak, boş aşama klasörünü açmak, bağlantıları güncellemek ve `YOL_HARITASI.md` ile `DURUM.md` satırlarını güncellemek.
- Dizinde "Yerine geçildi" olan kararların tam metnini `docs/arsiv/KARARLAR_ESKI.md` dosyasına taşımak ve dizindeki "Tam metin" bağlantısını güncellemek.

Şunlar için kullanıcıya sorulur: yeni karar vermek veya bekleyen kararı ertelemek; kararın kapsamını kayıtta dayanağı olmadan "Proje geneli" yapmak; aşama kuralını proje geneline yaymak; emin olunmayan bilgiyi silmek veya taşımak; var olan arşiv klasörünün üzerine yazmak; "öner" denen düzenlemeler; sonraki aşamaya başlamak. Arşivleme yetkisi genel silme yetkisi değildir. Commit ve push `docs/kurallar/GIT.md` "Ne zaman sorulur" tablosuna uyar.

## Adımlar

1. **Kapanış kontrolü.** `docs/PROJE.md` "Test komutları" bölümü boşsa `docs/kurallar/PLANLAMA.md` "Test komutu" bölümündeki keşif sırasını uygula; komut yine belirlenemezse dur, kullanıcıya sor ve onaylanan komutu önce oraya yaz; komut uydurma. Sonra `docs/PROJE.md` içindeki bütün testleri çalıştır, kapanış ölçütlerini tek tek kontrol et. Sonucu aşamanın `GUNLUK.md` dosyasına `## yyyy-MM-dd HH:mm — Aşama N kapanış kontrolü` kaydı olarak yaz: her test komutu ve her kapanış ölçütü ayrı satırda, kanıtıyla (`docs/kurallar/sablonlar/GUNLUK.md` biçimi; `arsivle.ps1` bu kaydı arar). Başarısız, atlanan veya çalıştırılamayan test varsa dur.

2. **Kalıcı bilgiyi ayıkla ve belge-kod kaymasını (doc-drift) denetle.** Aşama klasöründeki her şeyi şu soruyla gözden geçir: "Sonraki aşamalarda buna ihtiyaç olacak mı?"

   | Aşama klasöründe bulunan | Sonraki aşamaları etkiliyorsa nereye |
   |---|---|
   | Karar (`aktif-asama/KARARLAR.md`) | Tam metni `aktif-asama/KARARLAR.md` içinden **keserek** `docs/KARARLAR.md` dosyasına taşı (numara değişmez); aşama dosyasında yalnız "K-003 — tam metni docs/KARARLAR.md içine taşındı" satırı kalır; dizinde kapsamı "Proje geneli", "Tam metin" sütununu `bu dosya` yap. Etkilemiyorsa `aşama` olarak bırak (`arsivle.ps1` bunu arşiv bağlantısına çevirir); "Durum" sütunu aynen kalır |
   | Elenen yaklaşım / tuzak (`GUNLUK.md`, `TASARIM.md`) | Başarısız olup gelecekte tekrar denenmemesi gereken önemli yaklaşımları `docs/KARARLAR.md` "Elenen yaklaşımlar ve tuzaklar" tablosuna tek satır ekle |
   | Tasarım (`TASARIM.md`), kod yapısı, komut, veri biçimi, alan değişmezleri | `docs/PROJE.md` dosyasını gerçek kodla karşılaştır (doc-drift denetimi; `sablon-kontrol.ps1` `[HARITA]` satırındaki dosyalardan başla): eskimiş bilgiyi sil, yeni sözleşme/değişmezleri işle ve başındaki `Son doğrulanan commit` satırını güncelle |
   | Açık kalan iş veya bilinen sınır (`PLAN.md` "Bilinen sınırlar" dahil) | Bileşene ait sınır `docs/PROJE.md`, proje düzeyi sınır ve açık işler `docs/ACIK_KONULAR.md` veya `docs/YOL_HARITASI.md` |
   | Aşama kuralı (`PLAN.md` "Aşama kuralları") | Bütün projede geçerli olacaksa (kullanıcı onayıyla) `AGENTS.md` "Projeye özel kurallar" |
   | Araştırma belgesi | İleride de kullanılacaksa `docs/arastirma/` altına taşı |

   Emin olmadığın her maddeyi kullanıcıya liste hâlinde sor.

3. **Ana belgelerde birikmeyi temizle.**
   - `docs/KARARLAR.md`: tamamen yerine geçilmiş kararların tam metnini `docs/arsiv/KARARLAR_ESKI.md` dosyasına taşı (dosya yoksa `# Yerine geçilmiş kararlar (arşiv)` başlığıyla aç; tarih sırasıyla sona ekle). Dizinde satır kalır: "Durum" sütunu `Yerine geçildi: K-xxx`, "Tam metin" sütunu arşiv bağlantısı olur.
   - `docs/ACIK_KONULAR.md`: bu aşamada kapanması gereken "En geç" satırları karara bağlandı mı? Bağlanmamışsa kullanıcıya sor; ertelenirse yeni aşamayı ve tek cümlelik nedeni yaz. Giderilmiş sınır satırlarını sil ve günlüğe yaz.
   - `docs/DURUM.md` "Devreden işler": sahipsiz iş bırakma; her işi `YOL_HARITASI.md` veya `ACIK_KONULAR.md` dosyasına bağla.
   - `docs/PROJE.md`: yaklaşık 150 satırı geçiyorsa bileşenlere bölmeyi öner.
   - `AGENTS.md` ve `docs/kurallar/proje-*.md`: `docs/kurallar/betikler/sablon-kontrol.ps1` boyut uyarısı (`>16 KB` uyarı / `>22 KB` sınır) veriyorsa veya tekrar/çelişki varsa düzenleme öner.
   - `docs/arastirma/`: artık hiçbir kalan aşamayı ilgilendirmeyen belgeleri `docs/arsiv/00-hazirlik/` altına taşımayı öner.
   - Kaynak kod: bu aşamada birden çok bağımsız sorumluluğu taşıyacak kadar büyüyen dosya veya biriken paralel tekrar varsa otomatik refactor yapma; bölme/sadeleştirme önerisini `docs/ACIK_KONULAR.md` yan bulgularına yaz. Liste sonraki aşama planlanırken kullanıcıya sunulur (`PLANLAMA.md` "Aşama planı").

   Bu adımda yalnız durumu kesin olan bilgi taşınır/silinir; emin olunmayan her madde ve "öner" denen her düzenleme kullanıcıya sorulur.

4. **Özet yaz.** `docs/aktif-asama/OZET.md` dosyasını oluştur (en fazla 15 satır): aşamanın amacı, yapılan alt adımlar, proje geneline taşınan kararlar, devreden işler, kapanış testi sonucu.

5. **Mekanik taşıma, boş aşama açma ve bağlantı doğrulama (`arsivle.ps1`).** Aşağıdaki komutu önce kuru çalıştırma ile (ör. Aşama 2 ve `kisa-ad` için; projede `faz-02` gibi mevcut bir adlandırma varsa `-KisaAd` yerine `-KlasorAdi "faz-02"` kullanarak) kontrol et, sonra `-Uygula` ile çalıştır:
   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\docs\kurallar\betikler\arsivle.ps1 -AsamaNo 2 -KisaAd "kisa-ad"
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\docs\kurallar\betikler\arsivle.ps1 -AsamaNo 2 -KisaAd "kisa-ad" -Uygula
   ```
   Betik şu mekanik işleri deterministik olarak yapar:
   - Taşımadan önce (kuru çalıştırmada da) şunlardan biri varsa hiçbir dosyaya dokunmadan durur: `## Alt adımlar` bölümü yok, tablo boş veya satır biçimi bozuk; bir adım `Doğrulandı` değil; `OZET.md` 1–15 satır değil; "Aşama N kapanış kontrolü" kaydı yok; `sablon-kontrol.ps1` HATA veriyor; hedef `docs/arsiv/NN-kisa-ad/` zaten var.
   - `docs/aktif-asama/` klasörünü `docs/arsiv/NN-kisa-ad/` olarak taşır (Git varsa `git mv`).
   - `docs/kurallar/sablonlar/` altındaki boş dosyalarla yeni `docs/aktif-asama/` klasörünü açar.
   - Arşivlenen klasördeki dış bağlantılara `../` ekler, aktif ana belgelerdeki `aktif-asama/` ve `aşama` karar bağlantılarını günceller.
   - Sonunda `docs/kurallar/betikler/sablon-kontrol.ps1` taramasını çalıştırır.

   Betik çıktısındaki tarama sonucunu (kırık bağlantı sayısı) arşive değil, yeni açılan `docs/aktif-asama/GUNLUK.md` dosyasına "Aşama N kapanış sonucu" kaydı içinde yaz.

6. **Ana belgeleri güncelle ve sağlık kontrolünü doğrula.**
   - `docs/YOL_HARITASI.md`: aşama satırı `Tamamlandı`, arşiv sütununa `arsiv/NN-kisa-ad/OZET.md` bağlantısı.
   - `docs/DURUM.md`: baştan yaz (`Aktif aşama: Yok (Aşama N kapandı)`, `Güncel alt adım: Yok`, `Son yapılan` bölümüne özet bağlantısı, `Sonraki devam noktası`na sıradaki aşama araştırması ve kullanıcı seçiminin beklendiği notu).
   - Son kez `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\docs\kurallar\betikler\sablon-kontrol.ps1` çalıştırıp `HATA=0` olduğunu gör.

7. **Commit et.** `docs/kurallar/GIT.md` "Ne zaman sorulur" tablosuna göre commit ve push yap (ana daldaysa önce sor); değişen ve taşınan dosyaları özette listele.

## Hazırlık belgeleri

Yol haritası kabul edildikten sonra kullanıcı isterse yalnız yol haritası hazırlığına ait belgeler `docs/arsiv/00-hazirlik/` altına taşınabilir. Yol haritası ve proje geneli kararlar taşınmaz.

## Kurallar

- Arşive taşınan dosyaların içeriği değiştirilmez; yalnız göreli bağlantılar kapanış anında `arsivle.ps1` ile düzeltilir. Eski arşivler sırf yeni belge biçimine uydurmak için yeniden yazılmaz.
- Arşivdeki bir karar sonradan değişirse arşiv metni değiştirilmez: yeni `K-xxx` açılır, "Önceki karar" alanı ve `docs/KARARLAR.md` dizini ilişkiyi gösterir.
- **Kapanış sonucu:** Bağlantı tarama sonucu ve kapanış commit'inin sonradan gelen CI sonucu arşive (`OZET.md` dahil) yazılmaz; yeni aktif `GUNLUK.md` dosyasına "Aşama N kapanış sonucu" kaydı olarak yazılır (`GIT.md` "Kayıt"). `DURUM.md` "Git" satırı yalnız durumu ve bu kayda bağlantıyı taşır.
- Alt adım ve karar numaraları tekrar kullanılmaz. Projede daha önce başka bir arşiv adlandırması kullanılmışsa (ör. `faz-01`) o düzene uyulur.
- Kapanmış bir aşamada sonradan hata çıkarsa arşiv değiştirilmez; düzeltme aktif aşamada yeni bir alt adım olarak yapılır (yeni aşama seçilmediyse kapanmış aşamanın numarasıyla devam eden alt adım açılır, ör. `1.11`).
- Taşıma yarıda kalırsa yeniden denemeden önce `docs/aktif-asama/` ve hedef arşiv klasörünü karşılaştır; kayıp veya kopya varsa kullanıcıya bildir.
- Arşivleme sonraki aşamayı planlama veya uygulama izni değildir.
