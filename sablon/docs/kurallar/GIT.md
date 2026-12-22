# Git işlemleri

Bu dosya commit, push, birleştirme veya dal silme yaparken ve push sonrası CI kontrolünde okunur. Yalnız `git status` veya `git log` bakmak için okunmaz. Kırmızı çizgiler (`git add .` yasağı, dosyaları tek tek ekleme ve `.gitignore`, önce sorulacak işlemler, `--force`/`reset --hard`/`clean`, yapay zekâ imzası yasağı) `AGENTS.md` içindedir.

## Ne zaman sorulur

| İşlem | Kural |
|---|---|
| Çalışma dalına (ana dal dışındaki dal) commit ve push | Başlatılan işin parçasıdır, sorulmaz. Aralıkta her adım kendi commit'iyle biter |
| Ana dala (`main`/`master`) commit ve push | İş bitince dosya listesi ve commit mesajıyla birlikte tek soruda sorulur; aralıkta soru sonda, bir kez sorulur |
| Birleştirme, dal silme, yıkıcı komut | Her zaman sorulur |
| Canlı yayını (deploy) başlatan push | Hangi dalda olursa olsun önce sorulur |

Onay yalnız adını taşıdığı işi kapsar. Birkaç işlem tek soruda adlarıyla sorulabilir ("birleştirip çalışma dalını sileyim mi?"). Proje ana dalda çalışıyorsa adımlar için çalışma dalı önerebilirsin; o zaman yalnız birleştirme sorulur.

## Commit

1. İlgili doğrulamaları ve `docs/kurallar/betikler/sablon-kontrol.ps1` kontrolünü çalıştır. Kırmızı test, yapılmamış `Zorunlu` inceleme veya bu işten kaynaklanan `HATA` varken commit etme; düzelt ya da bildir.
2. Değişen dosya listesini ve Türkçe commit mesajını hazırla. Liste, kodla birlikte değişen hafıza belgelerini (`DURUM.md`, `PLAN.md`, `GUNLUK.md`, kararlar, `PROJE.md`) de içerir. Kullanıcının veya başka oturumun bu işe ait olmayan değişikliği dışarıda kalır ve bildirilir.
3. Yalnızca bu adımda değişen dosyaları tek tek ekle (`git add .` / `git add -A` kullanılmaz); `.gitignore` kapsamındaki dosya commit'e katılmaz. `git diff --staged` ile gözden geçir: gizli bilgi, geçici dosya veya ilgisiz değişiklik kalmasın.
4. Türkçe mesajı proje dışındaki geçici bir klasörde (ör. `$env:TEMP`) BOM'suz UTF-8 dosyaya yaz, `git commit -F <dosya>` ile kullan ve commit sonrası geçici dosyayı sil (çalışma ağacında bırakma).
5. Sonucu `git log --oneline -1` ve `git status --short` ile gözle; commit kimliğini ve dosya listesini özette bildir.

Kullanıcı commit kapsamını daraltırsa dışarıda kalan önemli kayıtları (ör. güncellenmiş `PLAN.md`) bildir; kendiliğinden ekleme.

Git "LF will be replaced by CRLF" uyarısı veriyorsa `docs/kurallar/WINDOWS.md` satır sonu maddesine bak.

## Git işleminden sonra durma

- Adımın commit'i, push'u, bunların kontrolü (push doğrulaması, CI okuma) ve kaydı adımın parçasıdır. Adım bitince yetkili aralık sürüyorsa sonraki adıma geç; kapsam bittiyse sonucu bildirip dur (`AGENTS.md` §1.2). "Dur", sonraki plan adımına geçmemek demektir.
- Birleştirme veya dal silmeden sonra dur; bu onaylar sonraki adıma başlama izni değildir. Kalan aralık yetkili kalır, kullanıcının devam mesajı onu sürdürür. "Birleştir ve 2.4'e geç" gibi tek mesaj, hem işlemi hem devamı kapsar.

## Birleştirme ve dal silme

- Dal birleştirme (yerel `git merge` veya uzak depodaki birleştirme isteğini birleştirme) açık onay ister; commit veya push onayı birleştirme onayı değildir.
- Uzak depodaki işlemler (birleştirme isteği açmak veya birleştirmek) ağ işlemidir ve sorulur; sonucu gözlenmeden "birleştirildi" denmez.
- Dal silme (yerel `git branch -d`, uzak `git push origin --delete <dal>`) ayrı onay ister; birleştirme onayı dal silme onayı değildir. Silmeden önce dalın hedefe birleştirildiği gözlenir; gözlenemiyorsa (ör. uzak depoda sıkıştırılarak birleştirilmiş dal) bunu kullanıcıya söyle ve onay bekle. Birleştirilmemiş yerel veya uzak dalı silmek (`git branch -D` dahil) ayrıca sorulur.

## Push

- Çalışma dalına push işin parçasıdır; ana dala push önce sorulur ("Ne zaman sorulur").
- Push çıktısını kontrol et; `git ls-remote origin <dal>` çıktısındaki kimlik yerel `git rev-parse HEAD` ile aynı olmalı (`git status -sb` yalnız yerel izleme dalını gösterir). Bunu görmeden "GitHub'a kaydedildi" deme.
- Push reddedilirse veya sonucu kontrol edilemezse bunu açıkça yaz; `--force` ile aşma.

## Push sonrası CI

Projede CI (push'ta çalışan otomatik denetim) varsa uygulanır; yoksa bu bölüm atlanır.

- **Okuma:** Sonucu salt okunur komutla (ör. `gh run list`, `gh run view`) kendin oku; ayrıca sorulmaz. Koşu sürüyorsa sık sorgulama; tek bekleme komutu (`gh run watch`) kullan veya adımı "Doğrulama bekliyor" bırakıp bildir. CI okunamıyorsa sonucu kullanıcıdan iste. Projeye özel kural başka türlü diyorsa ona uyulur.
- **Yalnız okuma:** İş akışını başlatma, yeniden çalıştırma ve CI ayarını değiştirme ayrıca onay ister.
- **Sonuç:** CI sonucu gözlenmeden "CI geçti" yazılmaz.
  - Adımın doğrulaması CI'ı içeriyorsa (`PLAN.md` "Doğrulama" sütunu), adım yeşil sonuç görülene kadar "Doğrulama bekliyor" kalır.
  - Kırmızı, iptal edilmiş veya okunamayan sonuçta durum değişmez. Gözlenen sonuç `GUNLUK.md`'ye yazılır ve kullanıcıya hemen bildirilir.
- **Kayıt:** Commit, push, CI, birleştirme ve dal silme sonucu alt adımın tek sonuç kaydında toplanır. Kayıt ilk Git işleminde açılır; sonradan gelen sonuç, kayıt hâlâ günlüğün son kaydıysa sonuna yeni satır olarak eklenir. Var olan satırlar değiştirilmez. Araya başka kayıt girdiyse sonuç kısa yeni kayıtla yazılır. Aşama kapanış commit'inin sonucu, arşiv değişmediği için yeni aktif `GUNLUK.md` dosyasına "Aşama N kapanış sonucu" kaydı olarak yazılır (`ARSIVLEME.md` "Kurallar").
- **Durum satırları:** `PLAN.md` durumu ve `DURUM.md` "Git" satırı aynı anda güncellenir. "Git" satırı son gözlenen commit'i ve CI durumunu (yeşil, kırmızı, bekliyor) taşır; CI çalıştırma kimliği yalnız `GUNLUK.md`'dedir.
- **Kendi kimliği:** Commit kendi kimliğini içeremez; kayıtlara yalnız gözlenen commit kimliği yazılır. Commit veya push sonrası yazılan kayıt satırları commit edilmemiş kalır. Bu kayıt sonraki adımın commit'iyle ya da kullanıcı isterse ayrı bir kayıt commit'iyle gider; durum `DURUM.md` "Git" satırında belirtilir.
- **Atlatma yok:** CI'ı atlatan commit mesajı ifadeleri (ör. `[skip ci]`, `[ci skip]`) kullanılmaz.

## Kaydın üç durumu

| Durum | Anlamı |
|---|---|
| Dosyaya yazıldı | Yalnız bu bilgisayarda; Git geçmişinde yok |
| Yerel commit oluşturuldu | Yerel Git geçmişinde; uzak depoda yok |
| Push edildi | Uzak depoda; ancak push sonucu gözlendiyse böyle bildirilir |

Zamanlanmış veya kancayla çalışan otomatik commit/push ya da gizli yedekleme kurulmaz.
