# Bağımsız inceleme

- **Zorunlu:** para, veri kaybı, güvenlik, geri alması zor işlem veya test kırılmadan yanlış sonuç üretebilen hesap. Hem tasarım (kod yazılmadan önce) hem kod incelenir.
- **Hafif:** birden çok modülün kullandığı kod, bir korumaya istisna veya testle zor yakalanan mantık. İş bitince bir tur.
- **Yok:** kalan işler.

Kodun uzunluğuna değil hatanın sonucuna bak. Emin değilsen üst katmanı seç. Uygulama sırasında risk büyürse katmanı yükselt ve bildir; katmanı düşürmek kullanıcı kararıdır.

## Nasıl yapılır
- İnceleyen, kodu yazmamış ve sohbeti görmemiş ayrı bir oturum veya salt okunur alt ajandır. Mümkünse başka firmanın modelidir.
- Ona yalnız iş dosyasını, farkı (`git diff`) ve gereken arayüzleri ver. "Çalışıyor" yorumunu, "Notlar" ve "Sonuç" bölümlerini verme.
- Aradığı şey: kabul ölçütünde boşluk, sessiz yanlış sonuç, atlanmış çağıran veya benzer yer, modül sınırı ihlali, kopyalanmış mantık, hatalı girdide kırılmayan test. Üslup yorumu istenmez.
- Her bulgu dosya, satır ve tekrar adımı taşır. Kanıtlanmayan bulgu uygulanmaz. Doğrulanan bulgu, mümkünse onu yakalayan testle birlikte düzeltilir.
- Düzeltmeden sonra yalnız düzeltilen yer yeniden incelenir. İnceleyenin göremediği kısım incelenmiş sayılmaz.
- `Zorunlu` işte kritik davranışın kalıcı bir hatalı girdi testi olur ve o testin bozuk durumda kırmızı olduğu görülür.
- İnceleme yapılamadıysa bunu yaz; `Zorunlu` iş o zaman `Bitti` olmaz. Kendi kontrolünü bağımsız inceleme diye sunma.
