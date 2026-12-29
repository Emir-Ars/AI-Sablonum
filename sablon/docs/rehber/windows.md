# Windows ve PowerShell

## Kabuk
- Komut çalıştırmadan önce hangi kabukta olduğunu bil (Windows PowerShell 5.1, PowerShell 7, cmd, Git Bash).
- Windows PowerShell 5.1'de `&&` ve `||` yoktur; komutları ayrı çalıştır veya `komut1; if ($?) { komut2 }` kullan.
- Türkçe terminal çıktısı için `[Console]::OutputEncoding = [Text.Encoding]::UTF8`.
- `python` bulunamazsa `py -3` dene.

## Dosya kodlaması
- `.ps1` dosyaları UTF-8 BOM'lu kaydedilir; Windows PowerShell 5.1 BOM'suz betikteki Türkçe karakterleri yanlış okur. Markdown, JSON ve YAML BOM'suz UTF-8 olur.
- Windows PowerShell 5.1'de `Set-Content` ve `Out-File` BOM'suz UTF-8 yazmaz. Bunun için `[IO.File]::WriteAllText($yol, $metin, (New-Object Text.UTF8Encoding($false)))` kullan.
- Kodda metin dosyası okurken ve yazarken kodlamayı açıkça ver; varsayılan kodlama makineye göre değişir.
- Türkçe commit mesajını proje dışındaki geçici bir dosyaya BOM'suz UTF-8 yaz, `git commit -F <dosya>` ile kullan, sonra o dosyayı sil.
- Git "LF will be replaced by CRLF" uyarısı veriyorsa `.gitattributes` için `*.md text eol=lf` öner. Bu dosyayı değiştirmek ve var olan dosyaları yeniden normalleştirmek kullanıcıya sorulur.
