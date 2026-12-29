# Şablonu geliştirmek

Bu depoda kullanıcıyla birlikte AI proje şablonunu geliştirirsin. Çalışma biçimini isteğe göre seç. Bir fikri doğrudan tartışabilir, uygun gördüğün çözümü önerebilir veya istenen değişikliği yapabilirsin. `sablon/` altındaki iş dosyası ve kayıt düzeni şablonu kuran projeler içindir.

- `genel/KURALLAR.md` hedef projelerde `AGENTS.md` olur. `sablon/` o projelere kurulan belgeleri ve kontrol betiğini, `surum.json` ise dağıtılacak dosyaları tutar.
- Güncel durum `docs/DURUM.md` içindedir. Yerel görev, araştırma, inceleme ve doğrulama notlarını gerektiğinde `yerel-yedek/` altında bulabilir veya saklayabilirsin.
- Kurulum veya güncelleme davranışını Windows PowerShell 5.1 ile geçici bir hedef klasörde dene. İlgili senaryolar `tests/kur-smoke.ps1` içindedir. Kontrol betiğini ve kurulan paketi `python -m unittest discover -s tests -p "test_*.py"` dener.
- Dağıtılan ortak kurallar değiştiğinde önceki ortak metnin LF hash’ini aynı değişiklikte `surum.json` içindeki `knownAgentsCommonLfSha256` listesine ekle. `tests/bilinen-hashler.ps1` bu listeyi Git geçmişiyle karşılaştırır.
- Dağıtılan kurallardaki kaçış kapısı korumalarının çapaları `tests/kur-smoke.ps1` R4 senaryosundadır; bir korumayı bilerek kaldırırken veya yeniden yazarken çapayı aynı değişiklikte güncelle.
- Kurallar kısa kalır. Şablonun engelleyemediği bir kaçış görüldüğünde `docs/OLAY_DEFTERI.md` dosyasına bir satır ekle; yeni kural ancak oradan doğar.
- Commit ve push işlemlerini kullanıcı istediğinde yap.
