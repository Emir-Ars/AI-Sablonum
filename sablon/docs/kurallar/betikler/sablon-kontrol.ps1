[CmdletBinding()]
param(
    [string]$ProjeKoku
)

# Proje-içi şablon sağlık ve bütünlük denetçisi (salt okunur, Windows PowerShell 5.1 uyumlu).
# Çıkış kodu: 0 = hata yok (uyarı olabilir), 1 = en az bir hata var.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$utf8Strict = New-Object Text.UTF8Encoding($false, $true)

$errors = New-Object 'Collections.Generic.List[string]'
$warnings = New-Object 'Collections.Generic.List[string]'
$infos = New-Object 'Collections.Generic.List[string]'

function Add-CheckError {
    param([string]$Code, [string]$Path, [string]$Message, [string]$Fix)
    $errors.Add(('HATA [{0}] {1}: {2} Düzeltme: {3}' -f $Code, $Path, $Message, $Fix))
}

function Add-CheckWarning {
    param([string]$Code, [string]$Path, [string]$Message, [string]$Fix)
    $warnings.Add(('UYARI [{0}] {1}: {2} Öneri: {3}' -f $Code, $Path, $Message, $Fix))
}

function Get-RelativePath {
    param([string]$Root, [string]$FullPath)
    $prefix = $Root.TrimEnd('\') + '\'
    if ($FullPath.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
        return $FullPath.Substring($prefix.Length).Replace('\', '/')
    }
    return $FullPath.Replace('\', '/')
}

function Strip-MarkdownCode {
    param([string]$Text)
    $clean = [regex]::Replace($Text, '(?s)```.*?```', '')
    $clean = [regex]::Replace($clean, '`[^`\r\n]*`', '')
    return $clean
}

function Get-ReadableText {
    # Kod bloklarını çıkarır, satır içi kodun içeriğini korur. Ters tırnağın yerine metinde geçmeyen U+E001 konur;
    # böylece satır başında kod içinde anılan "### 3.1" veya "- İnceleme:" gerçek başlık ya da alan sanılmaz.
    param([string]$Text)
    $mark = [string][char]0xE001
    $clean = [regex]::Replace($Text.Replace("`r`n", "`n"), '(?s)```.*?```', '')
    return [regex]::Replace($clean, '`([^`\n]*)`', ($mark + '$1' + $mark))
}

function Get-PlainValue {
    # Biçim işaretlerini (ters tırnak, kalın, italik) ve bağlantı adresini atar, yazıyı bırakır.
    param([string]$Value)
    $text = [regex]::Replace($Value, '\[([^\]]*)\]\([^)]*\)', '$1')
    return [regex]::Replace($text, '[`*\uE001]|(?<!\w)_+|_+(?!\w)', '').Trim()
}

function Split-TableLine {
    # Satırı yazıldığı hâliyle hücrelere böler; satır içi koddaki ve "\|" ile yazılmış dikey çizgi hücre ayırmaz.
    # Kod, açıldığı sayıda ters tırnakla kapanır; ters bölüyle yazılmış ters tırnak kod açmaz.
    param([string]$Line)
    $mark = [string][char]0xE000
    $masked = [regex]::Replace($Line, '\\[\\`|]|(?<!`)(`+)(?!`).+?(?<!`)\1(?!`)', { param($m) $m.Value.Replace('|', $mark) })
    return @($masked.Trim('|') -split '\|' | ForEach-Object { $_.Replace($mark, '|').Trim() })
}

function Get-TrimmedLineCount {
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return 0 }
    $normalized = $Text.Replace("`r`n", "`n").TrimEnd("`n")
    if ([string]::IsNullOrEmpty($normalized)) { return 0 }
    return ($normalized -split "`n").Count
}

function Get-SectionContent {
    param([string]$Text, [string]$HeadingPattern)
    $normalized = $Text.Replace("`r`n", "`n")
    $match = [regex]::Match($normalized, '(?m)^' + $HeadingPattern + '\s*$')
    if (-not $match.Success) { return $null }
    $afterStart = $match.Index + $match.Length
    $rest = $normalized.Substring($afterStart)
    $nextHeading = [regex]::Match($rest, '(?m)^##\s+')
    if ($nextHeading.Success) {
        return $rest.Substring(0, $nextHeading.Index)
    }
    return $rest
}

function Get-TableRows {
    param([string]$SectionText)
    $rows = New-Object 'Collections.Generic.List[object]'
    if ([string]::IsNullOrWhiteSpace($SectionText)) { return ,$rows }
    $noCode = [regex]::Replace($SectionText, '(?s)```.*?```', '')
    $headerSeen = $false
    $sepSeen = $false
    foreach ($rawLine in ($noCode -split "`n")) {
        $line = $rawLine.Trim()
        if (-not $line.StartsWith('|')) { continue }
        if (-not $headerSeen) { $headerSeen = $true; continue }
        if (-not $sepSeen -and $line -match '^\|[\s:-]+(\|[\s:-]+)*\|?$') { $sepSeen = $true; continue }
        $raw = @(Split-TableLine $line)
        # Cells: biçim işaretsiz metin; Raw: bağlantı denetimi için hücrenin yazıldığı hâli.
        $rows.Add([pscustomobject]@{ Cells = @($raw | ForEach-Object { Get-PlainValue $_ }); Raw = $raw })
    }
    return ,$rows
}

function Get-HeadingBlock {
    # Eşleşen başlıktan aynı veya daha üst düzeydeki sonraki başlığa kadar olan metin; başlık yoksa $null.
    param([string]$Text, [string]$HeadingRegex)
    $m = [regex]::Match($Text, $HeadingRegex)
    if (-not $m.Success) { return $null }
    $rest = $Text.Substring($m.Index + $m.Length)
    $next = [regex]::Match($rest, '(?m)^#{1,' + $m.Groups['h'].Length + '}\s')
    if ($next.Success) { return $rest.Substring(0, $next.Index) }
    return $rest
}

function Get-StepLogRecords {
    # GUNLUK.md içinde başlığında adım numarası geçen kayıtların metinleri, dosyadaki sırayla.
    param([string]$Text, [string]$StepNo)
    $records = New-Object 'Collections.Generic.List[string]'
    $headingRegex = '(?m)^##\s+\d{4}-\d{2}-\d{2}[^\n]*?(?<![\d.])' + [regex]::Escape($StepNo) + '(?![.\d])[^\n]*'
    foreach ($m in [regex]::Matches($Text, $headingRegex)) {
        $rest = $Text.Substring($m.Index + $m.Length)
        $next = [regex]::Match($rest, '(?m)^##\s')
        $body = if ($next.Success) { $rest.Substring(0, $next.Index) } else { $rest }
        $records.Add($m.Value + "`n" + $body)
    }
    return ,$records
}

function Get-FieldValues {
    # "- Etiket: değer" alanlarının düz metin değerleri. Madde işareti (-, *, +), kalın yazı ve büyük/küçük harf fark etmez.
    # Alanın altındaki girintili satırlar ve boşluk bırakılmadan süren satır değere dahildir.
    param([string]$Text, [string]$LabelRegex)
    $values = New-Object 'Collections.Generic.List[string]'
    $fieldRegex = '^(?<indent>\s*)[-*+]\s+[*_\uE001]*(?i:' + $LabelRegex + ')[*_\uE001]*\s*:(?<value>.*)$'
    $lines = $Text -split "`n"
    $i = 0
    while ($i -lt $lines.Length) {
        $m = [regex]::Match($lines[$i], $fieldRegex)
        $i++
        if (-not $m.Success) { continue }
        $parts = New-Object 'Collections.Generic.List[string]'
        $parts.Add($m.Groups['value'].Value)
        $afterBlank = $false
        while ($i -lt $lines.Length) {
            $next = $lines[$i]
            if ([string]::IsNullOrWhiteSpace($next)) { $afterBlank = $true; $i++; continue }
            $indented = ($next.Length - $next.TrimStart().Length) -gt $m.Groups['indent'].Length
            if (-not $indented -and ($afterBlank -or $next -match '^\s*([-*+]\s|\d+[.)]\s|[#|>])')) { break }
            $parts.Add($next.Trim())
            $i++
        }
        $values.Add((Get-PlainValue ($parts -join "`n")))
    }
    return ,$values
}

function Get-ReviewRemark {
    # İnceleme alanında katman adı ve noktalama dışında kalan söz; yalnız katman yazılmışsa boş dizge.
    param([string]$Value)
    return [regex]::Replace($Value, '(?i)\b(Zorunlu|Hafif)\b', '').Trim(" `n`t.,;:()-–—".ToCharArray())
}

function Get-ReviewState {
    # İnceleme alanı ne söylüyor: Yapildi, Yapilmadi (boş, yalnız katman adı veya açık olumsuz) ya da Belirsiz.
    param([string]$Value)
    $remark = Get-ReviewRemark $Value
    if ($remark -eq '') { return 'Yapilmadi' }
    $done = [regex]::Match($remark, '(?i)(yapıl(dı|mış(tır?)?)|tamamlan(dı|mış(tır?)?)|incelen(di|miş(tir?)?)|bitti)(?!\p{L})')
    $notDone = [regex]::Match($remark, '(?i)yapılma(dı|mış)|yapılama(dı|mış)|yapıl(ma)?yacak|yapılacak|henüz|bekl(iyor|eniyor|emede)|başla(dı|madı|yacak)|sürüyor|atlandı')
    # İkisi de geçiyorsa ilk söylenen esas alınır: "yapıldı; ikinci tur yapılmadı" yapılmış incelemedir,
    # "yapılmadı; kendi kontrolüm yapıldı" ise açıklama ister.
    if ($done.Success -and (-not $notDone.Success -or $done.Index -lt $notDone.Index)) { return 'Yapildi' }
    if ($done.Success) { return 'Belirsiz' }
    if ($notDone.Success -or $remark -match '^yok(?!\p{L})') { return 'Yapilmadi' }
    $severity = '(kritik|önemli|engelleyici|yüksek|orta|düşük|küçük)'
    if ($remark -match ('bulgu|\bonay(landı|ladı)?\b|düzeltil|(hata|sorun|eksik) (yok|bulunmadı)|' + $severity + '\s*:?\s*(\d|yok)|\d\s+' + $severity)) { return 'Yapildi' }
    return 'Belirsiz'
}

function Get-FailedTestNote {
    # Kaydın doğrulama/test alanlarındaki son sonuç: başarısız test varsa o ifade, geçtiyse boş dizge, sonuç yoksa $null.
    param([string]$Record)
    $fail = '(?:başar[ıI]s[ıI]z|failed)'
    $pass = '(?:geçt[iİ]|passed)'
    # "5 başarısız giriş denemesi" gibi ürün davranışı test sonucu sayılmaz.
    $failedRegex = '(?i)(?<![\d.,:/-])[1-9][\d.]*\s+(?:test\w*\s+' + $fail + '\b|' + $fail + '\b(?!\s+(?!test|in\b|ve\b|var\b|oldu|kald)\p{L}))' +
        '|' + $pass + '[^.\n]{0,20}?(?<![\d.,:/=-])[1-9][\d.]*\s+(?:test\w*\s+)?kald[ıI]\b(?!\s*[=:])|\b(?:kald[ıI]|' + $fail + ')\s*[=:]\s*[1-9]'
    $passedRegex = '(?i)\d\s+(?:test\w*\s+)?' + $pass + '\b|\b' + $pass + '\s*[=:]\s*\d|\b(?:tüm|bütün|hepsi|tamam[ıI]|all)\b[^.\n]{0,40}\b(?:' + $pass + '|yeşil)\b'
    # Düzeltilmiş, önceki veya bilerek kırılmış deneme son sonuç sayılmaz.
    $explainedRegex = '(?i)düzelt(?:il(?:di|ip|ince|en|miş)|ti|ip|ince)|gideril(?:di|ip|ince|en|miş)|önce|ilk (?:koşu|deneme)|mutasyon|bozma|beklen(?:en|diği)'
    $note = $null
    foreach ($value in (Get-FieldValues $Record '[^:\n]{0,40}?(?:doğrulama|başarısız|test|kontrol)[^:\n]{0,80}?')) {
        foreach ($line in ($value -split "`n")) {
            # Kullanıcının kabul ettiği sonuç, satırında karar numarası (K-xxx) taşır.
            $accepted = $line -match '\bK-\d{3}'
            foreach ($part in [regex]::Split($line, '(?<=[.;])\s+')) {
                $failed = [regex]::Match($part, $failedRegex)
                if ($failed.Success) {
                    if (-not $accepted -and $part -notmatch $explainedRegex) { $note = $failed.Value }
                } elseif ($part -match $passedRegex) { $note = '' }
            }
        }
    }
    return $note
}

function Add-MapFreshnessInfo {
    # docs/PROJE.md haritasına dokunmayan commit'lerde değişen kod dosyalarını bilgi satırı olarak listeler.
    param([string]$Root, [string]$MapText)
    $mapPaths = @('docs/PROJE.md', 'docs/proje')
    $base = $null
    $recorded = [regex]::Match($MapText, '(?m)^\W*Son doğrulanan commit\W*?([0-9a-f]{7,40})\b')
    if ($recorded.Success) {
        & git -C $Root merge-base --is-ancestor $recorded.Groups[1].Value HEAD 2>$null
        if ($LASTEXITCODE -eq 0) { $base = $recorded.Groups[1].Value }
    }
    if ($null -eq $base) {
        # Doğrulanan commit yazılmamış veya bu geçmişte yok: haritaya son dokunan commit esas alınır.
        $base = & git -C $Root log -1 --format=%h -- $mapPaths 2>$null
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($base)) { return }
    }
    $log = @(& git -C $Root -c core.quotepath=off log --no-renames --name-only --format=/%h ($base + '..HEAD') 2>$null)
    if ($LASTEXITCODE -ne 0) { return }
    $stale = New-Object 'Collections.Generic.SortedSet[string]' ([StringComparer]::Ordinal)
    $files = New-Object 'Collections.Generic.List[string]'
    $mapTouched = $false
    # Git yolları "/" ile başlamaz; bu işaretle başlayan satır yeni commit demektir.
    foreach ($line in ($log + '/')) {
        if ($line.StartsWith('/')) {
            if (-not $mapTouched) { foreach ($f in $files) { [void]$stale.Add($f) } }
            $files.Clear()
            $mapTouched = $false
        } elseif ($line -cmatch '^docs/(PROJE\.md$|proje/)') {
            $mapTouched = $true
        } elseif ($line -ne '' -and $line -notmatch '^(docs|\.ai-sablon)/|\.md$|(^|/)\.git(ignore|attributes)$') {
            $files.Add($line)
        }
    }
    if ($stale.Count -eq 0) { return }
    # Sonradan geri alınmış değişiklik listelenmez.
    $changed = @(& git -C $Root -c core.quotepath=off diff --no-renames --name-only $base HEAD 2>$null)
    if ($LASTEXITCODE -ne 0) { return }
    $stale.IntersectWith([string[]]$changed)
    if ($stale.Count -eq 0) { return }
    $shown = @($stale | Select-Object -First 15)
    $more = if ($stale.Count -gt $shown.Count) { ' ve ' + ($stale.Count - $shown.Count) + ' dosya daha (git diff --name-only ' + $base + ' HEAD)' } else { '' }
    $infos.Add(('BİLGİ [HARITA] docs/PROJE.md: {0} sonrasında haritaya dokunulmadan {1} dosya değişti: {2}{3}. Bu dosyalarda harita eskimiş olabilir; koda bak.' -f $base, $stale.Count, ($shown -join ', '), $more))
}

function Read-Utf8NoBomFile {
    param([string]$FullPath, [string]$RelPath)
    [byte[]]$bytes = [IO.File]::ReadAllBytes($FullPath)
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191) {
        Add-CheckError 'BOM' $RelPath 'UTF-8 BOM içeriyor.' 'Dosyayı BOM''suz UTF-8 olarak yeniden kaydet.'
        $noBom = New-Object byte[] ($bytes.Length - 3)
        [Array]::Copy($bytes, 3, $noBom, 0, $noBom.Length)
        try { return [pscustomobject]@{ Bytes = $bytes; Text = $utf8Strict.GetString($noBom) } }
        catch {
            Add-CheckError 'UTF8' $RelPath 'Geçerli UTF-8 metin değil.' 'Dosyayı UTF-8 kodlamasıyla kaydet.'
            return $null
        }
    }
    try { return [pscustomobject]@{ Bytes = $bytes; Text = $utf8Strict.GetString($bytes) } }
    catch {
        Add-CheckError 'UTF8' $RelPath 'Geçerli UTF-8 metin değil.' 'Dosyayı BOM''suz UTF-8 kodlamasıyla kaydet.'
        return $null
    }
}

try {
    if ($PSVersionTable.PSVersion -lt [version]'5.1') { throw 'Windows PowerShell 5.1 veya daha yenisi gerekir.' }
    if ([string]::IsNullOrWhiteSpace($ProjeKoku)) {
        $root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
    } else {
        $root = [IO.Path]::GetFullPath($ProjeKoku)
    }
    if (-not (Test-Path -LiteralPath $root -PathType Container)) {
        throw ('Proje kökü bulunamadı: ' + $root)
    }

    $mdCache = @{}

    # --- 1. Kök giriş dosyaları ve AGENTS.md boyut/yapı kontrolü ---
    $agentsPath = Join-Path $root 'AGENTS.md'
    if (-not (Test-Path -LiteralPath $agentsPath -PathType Leaf)) {
        Add-CheckError 'YAPI' 'AGENTS.md' 'Proje kökünde AGENTS.md bulunamadı.' 'Şablonu kur.ps1 ile kur veya AGENTS.md dosyasını geri yükle.'
    } else {
        $agentsData = Read-Utf8NoBomFile $agentsPath 'AGENTS.md'
        if ($null -ne $agentsData) {
            $mdCache['AGENTS.md'] = $agentsData.Text
            $byteLen = $agentsData.Bytes.Length
            if ($byteLen -gt 22000) {
                Add-CheckError 'BOYUT' 'AGENTS.md' ('Dosya ' + $byteLen + ' bayt (sert sınır 22.000 bayt; Antigravity 24.000 baytta sondan keser).') 'Uzun proje kurallarını docs/kurallar/proje-<konu>.md dosyasına taşı ve AGENTS.md içinde tek satırlık işaretçi bırak.'
            } elseif ($byteLen -gt 16000) {
                Add-CheckWarning 'BOYUT' 'AGENTS.md' ('Dosya ' + $byteLen + ' bayt (uyarı eşiği 16.000 bayt).') 'Projeye özel uzun kuralları docs/kurallar/proje-<konu>.md dosyasına ayırmayı düşün.'
            }
            $markerCount = [regex]::Matches($agentsData.Text, '(?m)^## Projeye özel kurallar\r?$').Count
            if ($markerCount -ne 1) {
                Add-CheckError 'YAPI' 'AGENTS.md' ('"## Projeye özel kurallar" başlığı ' + $markerCount + ' kez bulundu (tam 1 olmalı).') 'Başlığı tam bir kez olacak şekilde düzelt (guncelle.ps1 bu başlığa bağlıdır).'
            }
        }
    }

    foreach ($rootDoc in @('CLAUDE.md', 'GEMINI.md')) {
        $p = Join-Path $root $rootDoc
        if (Test-Path -LiteralPath $p -PathType Leaf) {
            $d = Read-Utf8NoBomFile $p $rootDoc
            if ($null -ne $d) { $mdCache[$rootDoc] = $d.Text }
        }
    }

    $installJsonPath = Join-Path $root '.ai-sablon\kurulum.json'
    if (Test-Path -LiteralPath $installJsonPath -PathType Leaf) {
        $null = Read-Utf8NoBomFile $installJsonPath '.ai-sablon/kurulum.json'
    }

    # --- 2. docs/ altındaki tüm .md ve betikler/*.ps1 kodlama kontrolü ---
    $docsDir = Join-Path $root 'docs'
    if (-not (Test-Path -LiteralPath $docsDir -PathType Container)) {
        Add-CheckError 'YAPI' 'docs/' 'docs/ klasörü bulunamadı.' 'Şablonu kur.ps1 ile kur.'
    } else {
        foreach ($file in Get-ChildItem -LiteralPath $docsDir -Recurse -File -Filter '*.md') {
            $rel = Get-RelativePath $root $file.FullName
            $d = Read-Utf8NoBomFile $file.FullName $rel
            if ($null -ne $d) { $mdCache[$rel] = $d.Text }
        }
        $scriptsDir = Join-Path $docsDir 'kurallar\betikler'
        if (Test-Path -LiteralPath $scriptsDir -PathType Container) {
            foreach ($psFile in Get-ChildItem -LiteralPath $scriptsDir -File -Filter '*.ps1') {
                $rel = Get-RelativePath $root $psFile.FullName
                [byte[]]$psBytes = [IO.File]::ReadAllBytes($psFile.FullName)
                if ($psBytes.Length -lt 3 -or $psBytes[0] -ne 239 -or $psBytes[1] -ne 187 -or $psBytes[2] -ne 191) {
                    Add-CheckError 'BOM' $rel 'PowerShell 5.1 betiği UTF-8 BOM içermiyor.' 'Betiği UTF-8 BOM ile yeniden kaydet (WINDOWS.md).'
                }
            }
        }
    }

    # --- 3. Satır sınırları (DURUM.md <= 30, PLAN Başlangıç <= 15, arsiv/*/OZET.md <= 15) ---
    if ($mdCache.ContainsKey('docs/DURUM.md')) {
        $durumLines = Get-TrimmedLineCount $mdCache['docs/DURUM.md']
        if ($durumLines -gt 30) {
            Add-CheckError 'SATIR' 'docs/DURUM.md' ($durumLines.ToString() + ' satır (üst sınır 30).') 'DURUM.md dosyasını 30 satır veya altına indir; ayrıntıyı GUNLUK.md veya PLAN.md dosyasında tut.'
        }
    } else {
        Add-CheckError 'YAPI' 'docs/DURUM.md' 'docs/DURUM.md bulunamadı.' 'Şablon dosyayı geri yükle.'
    }

    if ($mdCache.ContainsKey('docs/aktif-asama/PLAN.md')) {
        $startSec = Get-SectionContent $mdCache['docs/aktif-asama/PLAN.md'] '## Başlangıç'
        if ($null -ne $startSec) {
            $startTrimmed = $startSec.Trim("`r", "`n")
            $startLines = if ([string]::IsNullOrWhiteSpace($startTrimmed)) { 0 } else { ($startTrimmed -split "`n").Count }
            if ($startLines -gt 15) {
                Add-CheckError 'SATIR' 'docs/aktif-asama/PLAN.md' ('"Başlangıç" bölümü ' + $startLines + ' satır (üst sınır 15).') 'Başlangıç bölümünü en fazla 15 satıra indir; tasarım, commit ve test ayrıntılarını TASARIM.md/GUNLUK.md içinde tut.'
            }
        }
    }

    foreach ($rel in @($mdCache.Keys | Where-Object { $_ -match '^docs/arsiv/[^/]+/OZET\.md$' })) {
        $ozetLines = Get-TrimmedLineCount $mdCache[$rel]
        if ($ozetLines -gt 15) {
            Add-CheckError 'SATIR' $rel ($ozetLines.ToString() + ' satır (üst sınır 15).') 'Aşama özetini en fazla 15 satıra indir.'
        }
    }

    # --- 4. Kırık göreli Markdown bağlantıları ---
    $brokenLinks = 0
    foreach ($rel in @($mdCache.Keys | Sort-Object)) {
        # Dış kaynaklardan yapıştırılan ham araştırma belgeleri (arastirma/) yerel şablon link kontrolü dışındadır.
        if ($rel -match '(^|/)arastirma/') { continue }
        $isArchive = ($rel -match '^docs/arsiv/')
        $fullPath = Join-Path $root ($rel.Replace('/', '\'))
        $fileDir = [IO.Path]::GetDirectoryName($fullPath)
        $prose = Strip-MarkdownCode $mdCache[$rel]
        foreach ($m in [regex]::Matches($prose, '\]\(([^)\s]+)\)')) {
            $link = $m.Groups[1].Value
            # Herhangi bir URI şeması (http:, https:, mailto:, sandbox:, file: vb.) veya yalnız #anchor atlanır.
            if ($link -match '^[A-Za-z][A-Za-z0-9+.-]*:' -or $link.StartsWith('#')) { continue }
            if ($link.Contains('<') -or $link.Contains('>')) { continue }
            $pathPart = [Uri]::UnescapeDataString($link.Split('#')[0])
            if ([string]::IsNullOrWhiteSpace($pathPart)) { continue }
            try {
                $resolved = [IO.Path]::GetFullPath((Join-Path $fileDir $pathPart.Replace('/', '\')))
            } catch {
                $brokenLinks++
                if ($isArchive) {
                    Add-CheckWarning 'LINK' $rel ('Eski arşivde geçersiz bağlantı yolu: ' + $link) 'Arşiv değiştirilmez; bilgi amaçlı not edildi.'
                } else {
                    Add-CheckError 'LINK' $rel ('Geçersiz bağlantı yolu: ' + $link) 'Bağlantıyı geçerli bir göreli yol olarak düzelt.'
                }
                continue
            }
            if (-not (Test-Path -LiteralPath $resolved)) {
                $brokenLinks++
                if ($isArchive) {
                    Add-CheckWarning 'LINK' $rel ('Eski arşivde kırık göreli bağlantı: ' + $link) 'Arşiv değiştirilmez; yeni aşamalarda referans verirken dikkat et.'
                } else {
                    Add-CheckError 'LINK' $rel ('Kırık göreli bağlantı: ' + $link) 'Hedef dosya/klasör yolunu düzelt veya eksik hedefi oluştur.'
                }
            }
        }
    }

    # --- 5. docs/KARARLAR.md dizin ve çapraz referans bütünlüğü ---
    if ($mdCache.ContainsKey('docs/KARARLAR.md')) {
        $kararText = $mdCache['docs/KARARLAR.md']
        $kararProse = Strip-MarkdownCode $kararText
        $dizinSec = Get-SectionContent $kararText '## Karar dizini'
        $rows = Get-TableRows $dizinSec
        $seenIds = @{}
        $rowRecords = New-Object 'Collections.Generic.List[object]'
        foreach ($rowObj in $rows) {
            $cells = $rowObj.Cells
            if ($cells.Count -lt 5) {
                Add-CheckError 'KARAR' 'docs/KARARLAR.md' ('Karar dizininde eksik sütunlu satır: ' + ($cells -join ' | ')) 'Satırı No | Başlık | Kapsam | Durum | Tam metin | Konu biçiminde tamamla (Konu isteğe bağlıdır).'
                continue
            }
            $id = $cells[0]
            if ($id -cnotmatch '^K-\d{3,}$') {
                Add-CheckError 'KARAR' 'docs/KARARLAR.md' ('Geçersiz karar numarası: ' + $id) 'Karar numarasını K-001 biçiminde yaz.'
                continue
            }
            if ($seenIds.ContainsKey($id)) {
                Add-CheckError 'KARAR' 'docs/KARARLAR.md' ('Tekrarlayan karar numarası: ' + $id) 'Karar numaraları benzersiz olmalıdır; yeni karara bir sonraki numarayı ver.'
            } else {
                $seenIds[$id] = $true
            }
            $rowRecords.Add([pscustomobject]@{ Id = $id; Scope = $cells[2]; Status = $cells[3]; Location = $cells[4]; RawLocation = $rowObj.Raw[4] })
        }

        $stageKararProse = if ($mdCache.ContainsKey('docs/aktif-asama/KARARLAR.md')) { Strip-MarkdownCode $mdCache['docs/aktif-asama/KARARLAR.md'] } else { '' }
        foreach ($rec in $rowRecords) {
            foreach ($refMatch in [regex]::Matches($rec.Status, '(?:Yerine geçildi|Kısmen değişti):\s*(K-\d{3,})')) {
                $targetId = $refMatch.Groups[1].Value
                if (-not $seenIds.ContainsKey($targetId)) {
                    Add-CheckError 'KARAR' 'docs/KARARLAR.md' ($rec.Id + ' satırı dizinde bulunmayan ' + $targetId + ' kararına işaret ediyor.') ($targetId + ' satırını karar dizinine ekle veya hedef numarayı düzelt.')
                }
            }
            $loc = $rec.Location
            $headingRegex = '(?m)^##\s+' + [regex]::Escape($rec.Id) + '\b'
            $locLink = [regex]::Match($rec.RawLocation, '\]\(([^)#\s]+)')
            if (-not $locLink.Success -and $loc -ieq 'bu dosya') {
                if (-not [regex]::IsMatch($kararProse, $headingRegex)) {
                    Add-CheckError 'KARAR' 'docs/KARARLAR.md' ($rec.Id + ' için "bu dosya" yazılı ama tam metin başlığı (## ' + $rec.Id + ') yok.') ('## ' + $rec.Id + ' tam metin kaydını docs/KARARLAR.md içine ekle veya Tam metin sütununu düzelt.')
                }
            } elseif (-not $locLink.Success -and $loc -ieq 'aşama') {
                if (-not [regex]::IsMatch($stageKararProse, $headingRegex)) {
                    Add-CheckError 'KARAR' 'docs/KARARLAR.md' ($rec.Id + ' için "aşama" yazılı ama docs/aktif-asama/KARARLAR.md içinde ## ' + $rec.Id + ' başlığı yok.') ('Tam metni docs/aktif-asama/KARARLAR.md içine ekle veya aşama arşivlendiyse arşiv bağlantısına çevir.')
                }
            } elseif ($locLink.Success) {
                $linkRel = [Uri]::UnescapeDataString($locLink.Groups[1].Value)
                $targetFull = [IO.Path]::GetFullPath((Join-Path (Join-Path $root 'docs') $linkRel.Replace('/', '\')))
                $targetKey = Get-RelativePath $root $targetFull
                if ($mdCache.ContainsKey($targetKey)) {
                    $targetProse = Strip-MarkdownCode $mdCache[$targetKey]
                    if (-not [regex]::IsMatch($targetProse, $headingRegex)) {
                        Add-CheckError 'KARAR' 'docs/KARARLAR.md' ($rec.Id + ' arşiv bağlantısı ' + $targetKey + ' içinde ## ' + $rec.Id + ' başlığı bulunamadı.') 'Karar tam metnini ilgili dosyaya taşı veya bağlantıyı düzelt.'
                    }
                }
            }
        }
    }

    # --- 6. PLAN.md <-> TASARIM.md / GUNLUK.md ve Durum / İnceleme tutarlılığı ---
    if ($mdCache.ContainsKey('docs/aktif-asama/PLAN.md')) {
        $planText = $mdCache['docs/aktif-asama/PLAN.md']
        $stepsSec = Get-SectionContent $planText '## Alt adımlar'
        $planRows = Get-TableRows $stepsSec
        $validStatuses = @('Taslak', 'Planlandı', 'Uygulanıyor', 'Doğrulama bekliyor', 'Doğrulandı', 'Karar bekliyor')
        # Bu durumlardaki yaprak (alt satırı olmayan) adımın TASARIM.md bölümü zorunludur.
        $designRequired = @('Planlandı', 'Uygulanıyor', 'Doğrulama bekliyor')
        $seenSteps = @{}
        $tasarimText = if ($mdCache.ContainsKey('docs/aktif-asama/TASARIM.md')) { Get-ReadableText $mdCache['docs/aktif-asama/TASARIM.md'] } else { '' }
        $gunlukText = if ($mdCache.ContainsKey('docs/aktif-asama/GUNLUK.md')) { Get-ReadableText $mdCache['docs/aktif-asama/GUNLUK.md'] } else { '' }
        $allStepNos = @($planRows | Where-Object { $_.Cells.Count -ge 7 } | ForEach-Object { $_.Cells[0] })

        foreach ($rowObj in $planRows) {
            $cells = $rowObj.Cells
            if ($cells.Count -lt 7) {
                Add-CheckError 'PLAN' 'docs/aktif-asama/PLAN.md' ('Alt adım tablosunda eksik sütunlu satır: ' + ($cells -join ' | ')) 'Satırı 7 sütun (No | Kapsam | Kabul ölçütü | Doğrulama | İnceleme | İlgili kaynaklar | Durum) biçiminde tamamla.'
                continue
            }
            $stepNo = $cells[0]
            $reviewCell = $cells[4]
            $sourcesCell = Strip-MarkdownCode $rowObj.Raw[5]
            $statusCell = $cells[6]

            if ($seenSteps.ContainsKey($stepNo)) {
                Add-CheckError 'PLAN' 'docs/aktif-asama/PLAN.md' ('Tekrarlayan alt adım numarası: ' + $stepNo) 'Her alt adım numarası benzersiz olmalıdır.'
            } else {
                $seenSteps[$stepNo] = $true
            }
            if ($validStatuses -notcontains $statusCell) {
                Add-CheckError 'PLAN' 'docs/aktif-asama/PLAN.md' ($stepNo + ' satırında geçersiz Durum: "' + $statusCell + '".') ('Geçerli durumlardan birini kullan: ' + ($validStatuses -join ', ') + '.')
            }
            if ($reviewCell -notmatch '^(Zorunlu|Hafif|Yok)\b') {
                Add-CheckError 'PLAN' 'docs/aktif-asama/PLAN.md' ($stepNo + ' satırında geçersiz İnceleme katmanı: "' + $reviewCell + '".') 'İnceleme hücresine Zorunlu, Hafif veya Yok ile başla.'
            }
            $isLeaf = @($allStepNos | Where-Object { $_.StartsWith($stepNo + '.') }).Count -eq 0
            # (?![.\d]): "3.1" için "### 3.1.1" başlığı kabul edilmez.
            $designBlock = Get-HeadingBlock $tasarimText ('(?m)^(?<h>#{2,4})\s+[*_\uE001]*' + [regex]::Escape($stepNo) + '(?![.\d])')
            if ($null -ne $designBlock) {
                # Bölüm "Tasarım bölümünü ayırma" ile tasarim/ altına taşındıysa o dosya da okunur.
                foreach ($dm in [regex]::Matches($designBlock, '\]\((tasarim/[^)#\s]+)')) {
                    $splitKey = 'docs/aktif-asama/' + [Uri]::UnescapeDataString($dm.Groups[1].Value)
                    if ($mdCache.ContainsKey($splitKey)) { $designBlock += "`n" + (Get-ReadableText $mdCache[$splitKey]) }
                }
            }
            if ($sourcesCell -match 'TASARIM\.md#' -or ($isLeaf -and $designRequired -contains $statusCell)) {
                if ($null -eq $designBlock) {
                    Add-CheckError 'TASARIM' 'docs/aktif-asama/TASARIM.md' ('PLAN.md ' + $stepNo + ' satırı (' + $statusCell + ') için ### ' + $stepNo + ' başlığı yok.') ('docs/aktif-asama/TASARIM.md içine "### ' + $stepNo + ' — kısa ad" bölümünü sablonlar/TASARIM.md alanlarıyla ekle (PLANLAMA.md "Alt adımı planlama").')
                } elseif ($isLeaf -and $statusCell -eq 'Planlandı') {
                    $scanValues = Get-FieldValues $designBlock 'Kapsam taramas[ıI]'
                    if ($scanValues.Count -eq 0) {
                        Add-CheckError 'TASARIM' 'docs/aktif-asama/TASARIM.md' ('### ' + $stepNo + ' bölümünde "- Kapsam taraması:" satırı yok.') 'Emsal aramasını, taslakta yazmayıp eklenenleri ve ACIK_KONULAR.md''ye yazılan kapsam dışı bulguları yaz; yoksa "yok" yaz.'
                    } elseif (@($scanValues | Where-Object { $_ -ne '' }).Count -eq 0) {
                        Add-CheckError 'TASARIM' 'docs/aktif-asama/TASARIM.md' ('### ' + $stepNo + ' bölümünde "Kapsam taraması" boş bırakılmış.') 'Aranan emsal adını ve sonucu yaz; bulgu yoksa "yok" yaz.'
                    }
                }
            }

            if ($isLeaf -and $statusCell -eq 'Doğrulandı') {
                $records = Get-StepLogRecords $gunlukText $stepNo
                if ($records.Count -eq 0) {
                    Add-CheckError 'GUNLUK' 'docs/aktif-asama/GUNLUK.md' ($stepNo + ' Doğrulandı ama başlığında ' + $stepNo + ' geçen "## yyyy-MM-dd HH:mm — ..." kaydı yok.') 'Doğrulama kanıtını GUNLUK.md kayıt biçimiyle yaz veya durumu geri al (AGENTS.md §1.5).'
                } else {
                    # Test sonucu yazan en son kayıt geçerlidir; eski kayıt değiştirilmez, yeni sonuç yeni kayda yazılır.
                    for ($r = $records.Count - 1; $r -ge 0; $r--) {
                        $failedNote = Get-FailedTestNote $records[$r]
                        if ($null -eq $failedNote) { continue }
                        if ($failedNote -ne '') {
                            Add-CheckError 'GUNLUK' 'docs/aktif-asama/GUNLUK.md' ($stepNo + ' Doğrulandı ama son test sonucu "' + $failedNote + '" diyor.') 'Testi düzeltip sonucu yeni kayda yaz veya durumu geri al; kullanıcı bu sonucu kabul ettiyse yeni kayıtta sonucun yanına karar numarasını (K-xxx) yaz.'
                        }
                        break
                    }
                    $reviewValues = Get-FieldValues ($records -join "`n") '(?:(?:Bağımsız|Kod|Tasarım)\s+)*[İi]nceleme\w*(?:\s+sonu\w+)?(?:\s*\([^)\n]*\))?'
                    if ($reviewCell -match '^Zorunlu') {
                        $states = @($reviewValues | ForEach-Object { Get-ReviewState $_ })
                        if ($states -notcontains 'Yapildi') {
                            if ($states -contains 'Belirsiz') {
                                Add-CheckWarning 'INCELEME' 'docs/aktif-asama/GUNLUK.md' ($stepNo + ' Zorunlu inceleme katmanında; "İnceleme:" satırından yapılıp yapılmadığı anlaşılmıyor.') 'Sonucu açık yaz: yapıldı veya yapılamadı (neden); bulgu → sonuç.'
                            } else {
                                Add-CheckError 'INCELEME' 'docs/aktif-asama/GUNLUK.md' ($stepNo + ' Zorunlu inceleme katmanında ama kaydında yapılmış inceleme ("- İnceleme: …") yok.') 'İncelemeyi yap ve sonucunu yaz; yapılamadıysa adım Doğrulandı olmaz (INCELEME.md).'
                            }
                        }
                    } elseif ($reviewCell -match '^Hafif' -and @($reviewValues | Where-Object { (Get-ReviewRemark $_) -ne '' }).Count -eq 0) {
                        Add-CheckWarning 'INCELEME' 'docs/aktif-asama/GUNLUK.md' ($stepNo + ' Hafif inceleme katmanında ama kaydında "- İnceleme:" satırı yok veya boş.') 'İnceleme sonucunu veya yapılamama nedenini yaz (INCELEME.md).'
                    }
                }
            }
        }
    }

    # --- 7. Git hijyeni ve arşiv değişmezliği (yalnız Git varsa, salt okunur) ---
    $gitDir = Join-Path $root '.git'
    if ((Test-Path -LiteralPath $gitDir) -and ($null -ne (Get-Command git -ErrorAction SilentlyContinue))) {
        $prevErrPref = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $archiveStatus = @(& git -C $root status --porcelain -- docs/arsiv 2>$null)
            if ($LASTEXITCODE -eq 0) {
                foreach ($line in $archiveStatus) {
                    if ($line.Length -ge 2) {
                        $xy = $line.Substring(0, 2)
                        # Yalnız mevcut takip edilen arşiv dosyasında değişiklik/silme varsa uyar (yeni arşivleme A/R/?? hariç).
                        if ($xy -match '[MD]') {
                            Add-CheckWarning 'ARSIV' $line.Substring(3).Trim() 'Arşivlenmiş dosyada değişiklik/silme görünüyor.' 'Kapanmış aşama arşivi değiştirilmez (ARSIVLEME.md); gerekli düzeltmeyi aktif aşamada yeni adım olarak yap.'
                        }
                    }
                }
            }
            $lastCommitMsg = (& git -C $root log -1 --pretty=%B 2>$null) -join "`n"
            if ($LASTEXITCODE -eq 0 -and $lastCommitMsg -match '(?i)Co-Authored-By:.*\b(Claude|Codex|ChatGPT|OpenAI|Gemini|Antigravity|Copilot|Anthropic)\b') {
                Add-CheckWarning 'GIT' 'HEAD commit' 'Son commit mesajında yasak yapay zekâ imzası (Co-Authored-By) görünüyor.' 'Sonraki commitlerde yapay zekâ imzası veya Co-Authored-By ekleme (GIT.md).'
            }
            if ($mdCache.ContainsKey('docs/PROJE.md')) { Add-MapFreshnessInfo $root $mdCache['docs/PROJE.md'] }
        } finally {
            $ErrorActionPreference = $prevErrPref
        }
    }

    # --- Özet Çıktı ---
    foreach ($e in $errors) { Write-Output $e }
    foreach ($w in $warnings) { Write-Output $w }
    foreach ($info in $infos) { Write-Output $info }
    Write-Output ('Şablon kontrolü tamamlandı: HATA={0} UYARI={1} (taranan belge={2}, kırık bağlantı={3})' -f $errors.Count, $warnings.Count, $mdCache.Count, $brokenLinks)
    if ($errors.Count -gt 0) { exit 1 }
    exit 0
} catch {
    [Console]::Error.WriteLine(('Şablon kontrolü çalıştırılamadı: ' + $_.Exception.Message))
    exit 1
}
