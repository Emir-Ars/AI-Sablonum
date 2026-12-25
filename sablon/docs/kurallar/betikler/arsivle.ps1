[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateRange(1, 99)]
    [int]$AsamaNo,
    [ValidatePattern('^$|^[a-z0-9]+(-[a-z0-9]+)*$')]
    [string]$KisaAd,
    [ValidatePattern('^$|^[a-z0-9]+(-[a-z0-9]+)*$')]
    [string]$KlasorAdi,
    [switch]$Uygula,
    [string]$ProjeKoku
)

# Aşama kapanışının mekanik işlerini deterministik olarak yapar (ARSIVLEME.md adım 5-7).
# -Uygula yoksa kuru çalıştırma (dry-run) yapar, hiçbir dosyaya dokunmaz.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$utf8NoBom = New-Object Text.UTF8Encoding($false)
$utf8Strict = New-Object Text.UTF8Encoding($false, $true)

function Test-InDirectory {
    param([string]$Path, [string]$Directory)
    return ($Path.Equals($Directory, [StringComparison]::OrdinalIgnoreCase) -or $Path.StartsWith($Directory.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase))
}

function Assert-UnredirectedPath {
    param([string]$Path)
    $current = $Path
    while (-not [string]::IsNullOrEmpty($current)) {
        if (Test-Path -LiteralPath $current) {
            $item = Get-Item -LiteralPath $current -Force
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
                throw ('Bağlantılı/yönlendirilmiş yol kullanılmaz: ' + $current)
            }
        }
        $parent = [IO.Path]::GetDirectoryName($current)
        if ($parent -eq $current) { break }
        $current = $parent
    }
}

function Get-SectionContent {
    param([string]$Text, [string]$HeadingPattern)
    $normalized = $Text.Replace("`r`n", "`n")
    $match = [regex]::Match($normalized, '(?m)^' + $HeadingPattern + '\s*$')
    if (-not $match.Success) { return $null }
    $rest = $normalized.Substring($match.Index + $match.Length)
    $nextHeading = [regex]::Match($rest, '(?m)^##\s+')
    if ($nextHeading.Success) { return $rest.Substring(0, $nextHeading.Index) }
    return $rest
}

# Aşağıdaki iki işlev sablon-kontrol.ps1 ile aynıdır; tabloyu iki betik de aynı okur.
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

function Rewrite-MarkdownLinksOutsideCode {
    param(
        [string]$Text,
        [scriptblock]$Rewriter
    )
    # Fenced code blocks ve satır içi kod korunur; yalnız düz metindeki bağlantılar dönüştürülür.
    $pattern = '(?s)(```.*?```|`[^`\r\n]*`)'
    $parts = [regex]::Split($Text, $pattern)
    $sb = New-Object Text.StringBuilder ($Text.Length + 64)
    for ($i = 0; $i -lt $parts.Length; $i++) {
        $part = $parts[$i]
        if (($i % 2) -eq 1) {
            [void]$sb.Append($part)
        } else {
            $updated = [regex]::Replace($part, '\]\(([^)\s]+)\)', {
                param($m)
                $orig = $m.Groups[1].Value
                $next = & $Rewriter $orig
                return '](' + $next + ')'
            })
            [void]$sb.Append($updated)
        }
    }
    return $sb.ToString()
}

try {
    if ($PSVersionTable.PSVersion -lt [version]'5.1') { throw 'Windows PowerShell 5.1 veya daha yenisi gerekir.' }
    if ([string]::IsNullOrWhiteSpace($ProjeKoku)) {
        $root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
    } else {
        $root = [IO.Path]::GetFullPath($ProjeKoku)
    }
    Assert-UnredirectedPath $root
    $docsRoot = Join-Path $root 'docs'
    $aktifRoot = Join-Path $docsRoot 'aktif-asama'
    $arsivRoot = Join-Path $docsRoot 'arsiv'
    $sablonRoot = Join-Path $docsRoot 'kurallar\sablonlar'
    if (-not [string]::IsNullOrWhiteSpace($KlasorAdi)) {
        $arsivName = $KlasorAdi
    } elseif (-not [string]::IsNullOrWhiteSpace($KisaAd)) {
        $arsivName = '{0:D2}-{1}' -f $AsamaNo, $KisaAd
    } else {
        throw 'Klasör adı belirlenemedi: -KisaAd (ör. "temel") veya mevcut proje düzeni için -KlasorAdi (ör. "faz-02") ver.'
    }
    $targetDir = Join-Path $arsivRoot $arsivName

    foreach ($p in @($docsRoot, $aktifRoot, $arsivRoot, $sablonRoot)) { Assert-UnredirectedPath $p }
    if (-not (Test-Path -LiteralPath $aktifRoot -PathType Container)) { throw 'docs/aktif-asama klasörü bulunamadı.' }
    if (Test-Path -LiteralPath $targetDir) { throw ('Hedef arşiv klasörü zaten var; üzerine yazılmaz: docs/arsiv/' + $arsivName) }

    $requiredTemplates = @(
        @{ Src = 'PLAN.md'; Dst = 'PLAN.md' },
        @{ Src = 'TASARIM.md'; Dst = 'TASARIM.md' },
        @{ Src = 'KARARLAR.md'; Dst = 'KARARLAR.md' },
        @{ Src = 'GUNLUK.md'; Dst = 'GUNLUK.md' },
        @{ Src = 'arastirma-BENIOKU.md'; Dst = 'arastirma\BENIOKU.md' }
    )
    foreach ($tpl in $requiredTemplates) {
        $tplPath = Join-Path $sablonRoot $tpl.Src
        if (-not (Test-Path -LiteralPath $tplPath -PathType Leaf)) {
            throw ('Eksik şablon dosyası: docs/kurallar/sablonlar/' + $tpl.Src)
        }
    }

    # --- Ön kontrol 1: alt adım tablosu okunabilir ve bütün adımlar "Doğrulandı" olmalı ---
    $planPath = Join-Path $aktifRoot 'PLAN.md'
    if (-not (Test-Path -LiteralPath $planPath -PathType Leaf)) { throw 'docs/aktif-asama/PLAN.md bulunamadı.' }
    $planText = $utf8Strict.GetString([IO.File]::ReadAllBytes($planPath))
    $stepsSec = Get-SectionContent $planText '## Alt adımlar'
    if ($null -eq $stepsSec) { throw 'PLAN.md içinde "## Alt adımlar" bölümü yok; tamamlanma doğrulanamadığı için arşivleme durduruldu.' }
    $incomplete = New-Object 'Collections.Generic.List[string]'
    $stepCount = 0
    $noCode = [regex]::Replace($stepsSec, '(?s)```.*?```', '')
    $headerSeen = $false
    $sepSeen = $false
    foreach ($rawLine in ($noCode -split "`n")) {
        $line = $rawLine.Trim()
        if (-not $line.StartsWith('|')) { continue }
        if (-not $headerSeen) { $headerSeen = $true; continue }
        if (-not $sepSeen -and $line -match '^\|[\s:-]+(\|[\s:-]+)*\|?$') { $sepSeen = $true; continue }
        $cells = @(Split-TableLine $line | ForEach-Object { Get-PlainValue $_ })
        # Eksik sütunlu satır sessizce atlanmaz; tamamlanma doğrulanamaz.
        if ($cells.Count -lt 7) { $incomplete.Add('biçimi bozuk satır: ' + $line); continue }
        $stepCount++
        if ($cells[6] -ne 'Doğrulandı') { $incomplete.Add($cells[0] + ' (' + $cells[6] + ')') }
    }
    if ($incomplete.Count -gt 0) {
        throw ('Tamamlanmamış alt adımlar var, arşivleme durduruldu: ' + ($incomplete -join ', '))
    }
    if ($stepCount -eq 0) { throw 'PLAN.md alt adım tablosunda adım yok; boş aşama arşivlenmez.' }

    # --- Ön kontrol 2: OZET.md mevcut ve <= 15 satır olmalı ---
    $ozetPath = Join-Path $aktifRoot 'OZET.md'
    if (-not (Test-Path -LiteralPath $ozetPath -PathType Leaf)) {
        throw 'docs/aktif-asama/OZET.md yok. Önce en fazla 15 satırlık kapanış özetini yaz (ARSIVLEME.md adım 4).'
    }
    $ozetText = $utf8Strict.GetString([IO.File]::ReadAllBytes($ozetPath)).Replace("`r`n", "`n").TrimEnd("`n")
    $ozetLineCount = if ([string]::IsNullOrEmpty($ozetText)) { 0 } else { ($ozetText -split "`n").Count }
    if ($ozetLineCount -lt 1 -or $ozetLineCount -gt 15) {
        throw ('docs/aktif-asama/OZET.md ' + $ozetLineCount + ' satır (1..15 satır aralığında olmalı).')
    }

    # --- Ön kontrol 3: kapanış kontrolü günlükte kayıtlı olmalı (ARSIVLEME.md adım 1) ---
    $gunlukPath = Join-Path $aktifRoot 'GUNLUK.md'
    $gunlukText = ''
    if (Test-Path -LiteralPath $gunlukPath -PathType Leaf) {
        $gunlukText = [regex]::Replace($utf8Strict.GetString([IO.File]::ReadAllBytes($gunlukPath)).Replace("`r`n", "`n"), '(?s)```.*?```', '')
    }
    if (-not [regex]::IsMatch($gunlukText, '(?m)^##\s+\d{4}-\d{2}-\d{2}[^\n]*Aşama\s+0*' + $AsamaNo + '\s+kapanış kontrolü')) {
        throw ('GUNLUK.md içinde "## yyyy-MM-dd HH:mm — Aşama ' + $AsamaNo + ' kapanış kontrolü" kaydı yok. Bütün testleri çalıştırıp her kapanış ölçütünü kanıtıyla bu kayda yaz (ARSIVLEME.md adım 1).')
    }

    # --- Ön kontrol 4: taşımadan önce bütünlük taraması HATA=0 olmalı ---
    $kontrolPath = Join-Path $PSScriptRoot 'sablon-kontrol.ps1'
    if (-not (Test-Path -LiteralPath $kontrolPath -PathType Leaf)) { throw 'docs/kurallar/betikler/sablon-kontrol.ps1 bulunamadı; kapanış öncesi tarama yapılamadı.' }
    $preCheck = @(& $kontrolPath -ProjeKoku $root)
    if ($LASTEXITCODE -ne 0) {
        foreach ($l in $preCheck) { Write-Output $l }
        throw 'Kapanış öncesi sablon-kontrol.ps1 HATA bildirdi (yukarıda); hataları giderip yeniden çalıştır.'
    }

    # --- Taşınacak dosyalarda dışa giden bağlantıları ve docs/*.md içindeki aktif-asama/ bağlantılarını hesapla ---
    $archiveLinkPlan = New-Object 'Collections.Generic.List[object]'
    foreach ($mdFile in Get-ChildItem -LiteralPath $aktifRoot -Recurse -File -Filter '*.md') {
        $origDir = $mdFile.DirectoryName
        $relInside = $mdFile.FullName.Substring($aktifRoot.Length + 1).Replace('\', '/')
        $text = $utf8Strict.GetString([IO.File]::ReadAllBytes($mdFile.FullName))
        $counter = @{ Count = 0 }
        $rewritten = Rewrite-MarkdownLinksOutsideCode $text {
            param($link)
            if ($link -match '^(?i:https?:|mailto:|#)' -or $link.Contains('<') -or $link.Contains('>')) { return $link }
            $hashIdx = $link.IndexOf('#')
            $pathPart = if ($hashIdx -ge 0) { $link.Substring(0, $hashIdx) } else { $link }
            $anchorPart = if ($hashIdx -ge 0) { $link.Substring($hashIdx) } else { '' }
            if ([string]::IsNullOrWhiteSpace($pathPart)) { return $link }
            try {
                $resolvedOrig = [IO.Path]::GetFullPath((Join-Path $origDir ([Uri]::UnescapeDataString($pathPart).Replace('/', '\'))))
            } catch { return $link }
            if (-not (Test-InDirectory $resolvedOrig $aktifRoot)) {
                $counter.Count++
                $cleanPath = if ($pathPart.StartsWith('./')) { $pathPart.Substring(2) } else { $pathPart }
                return '../' + $cleanPath + $anchorPart
            }
            return $link
        }
        if ($counter.Count -gt 0) {
            $archiveLinkPlan.Add([pscustomobject]@{ RelInside = $relInside; Count = $counter.Count; NewText = $rewritten })
        }
    }

    $rootDocPlan = New-Object 'Collections.Generic.List[object]'
    foreach ($docName in @('KARARLAR.md', 'PROJE.md', 'ACIK_KONULAR.md', 'YOL_HARITASI.md')) {
        $docPath = Join-Path $docsRoot $docName
        if (-not (Test-Path -LiteralPath $docPath -PathType Leaf)) { continue }
        $text = $utf8Strict.GetString([IO.File]::ReadAllBytes($docPath))
        $counter = @{ Count = 0 }
        $rewritten = Rewrite-MarkdownLinksOutsideCode $text {
            param($link)
            if ($link -match '^(?:\./)?aktif-asama/(.+)$') {
                $counter.Count++
                return 'arsiv/' + $arsivName + '/' + $Matches[1]
            }
            return $link
        }
        # KARARLAR.md dizininde bu aşamaya ait olup hâlâ "aşama" yazılı satırları arşiv bağlantısına çevir.
        if ($docName -eq 'KARARLAR.md') {
            $scopePattern = 'Aşama\s+' + $AsamaNo + '\b'
            $lfText = $rewritten.Replace("`r`n", "`n")
            $lines = $lfText -split "`n"
            # Kod bloğundaki örnek başlık ve satırlar dizin sayılmaz; blok boşaltılır, satır numaraları korunur.
            $visible = [regex]::Replace($lfText, '(?s)```.*?```', { param($m) [regex]::Replace($m.Value, '[^\n]', '') }) -split "`n"
            $eol = if ($rewritten.Contains("`r`n") -and -not [regex]::IsMatch($rewritten, '(?<!\r)\n')) { "`r`n" } else { "`n" }
            $inDizin = $false
            for ($idx = 0; $idx -lt $lines.Length; $idx++) {
                if ($visible[$idx] -match '^## Karar dizini\s*$') { $inDizin = $true; continue }
                if ($inDizin -and $visible[$idx] -match '^##\s+') { $inDizin = $false; continue }
                if ($inDizin -and $visible[$idx].Trim().StartsWith('|')) {
                    $cells = @(Split-TableLine $lines[$idx].Trim())
                    if ($cells.Count -ge 5 -and (Get-PlainValue $cells[0]) -cmatch '^K-\d{3,}$' -and (Get-PlainValue $cells[2]) -match $scopePattern -and -not $cells[4].Contains('](') -and (Get-PlainValue $cells[4]) -ieq 'aşama') {
                        $cells[4] = '[arşiv](arsiv/' + $arsivName + '/KARARLAR.md)'
                        $lines[$idx] = '| ' + ($cells -join ' | ') + ' |'
                        $counter.Count++
                    }
                }
            }
            $rewritten = ($lines -join $eol)
        }
        if ($counter.Count -gt 0) {
            $rootDocPlan.Add([pscustomobject]@{ Path = $docPath; Name = 'docs/' + $docName; Count = $counter.Count; NewText = $rewritten })
        }
    }

    # Git mv kullanılabilir mi?
    $useGitMv = $false
    if ((Test-Path -LiteralPath (Join-Path $root '.git')) -and ($null -ne (Get-Command git -ErrorAction SilentlyContinue))) {
        $prevErr = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $tracked = @(& git -C $root ls-files -- docs/aktif-asama 2>$null)
            if ($LASTEXITCODE -eq 0 -and $tracked.Count -gt 0) { $useGitMv = $true }
        } finally { $ErrorActionPreference = $prevErr }
    }

    # --- Rapor ---
    Write-Output ('Hedef arşiv: docs/aktif-asama -> docs/arsiv/' + $arsivName + ' (yöntem: ' + $(if ($useGitMv) { 'git mv' } else { 'dosya sistemi taşıma' }) + ')')
    Write-Output ('Yeni boş aktif aşama şablonları: ' + $requiredTemplates.Count + ' dosya')
    Write-Output ('Arşiv içinde güncellenecek dış bağlantılı dosya sayısı: ' + $archiveLinkPlan.Count)
    foreach ($item in $archiveLinkPlan) { Write-Output ('  docs/arsiv/' + $arsivName + '/' + $item.RelInside + ' (' + $item.Count + ' bağlantı)') }
    Write-Output ('Ana belgelerde güncellenecek dosya sayısı: ' + $rootDocPlan.Count)
    foreach ($item in $rootDocPlan) { Write-Output ('  ' + $item.Name + ' (' + $item.Count + ' değişiklik)') }

    if (-not $Uygula) {
        Write-Output 'Kuru çalıştırma: hiçbir dosya değiştirilmedi. Uygulamak için -Uygula ekle.'
        exit 0
    }

    # --- Uygulama ---
    if (-not (Test-Path -LiteralPath $arsivRoot)) { [IO.Directory]::CreateDirectory($arsivRoot) | Out-Null }
    if ($useGitMv) {
        & git -C $root mv 'docs/aktif-asama' ('docs/arsiv/' + $arsivName)
        if ($LASTEXITCODE -ne 0) { throw 'git mv başarısız oldu; işlem durduruldu.' }
        # Takip edilmeyen dosyalar (ör. henüz eklenmemiş OZET.md) kaldıysa onları da taşı.
        if (Test-Path -LiteralPath $aktifRoot) {
            foreach ($remFile in Get-ChildItem -LiteralPath $aktifRoot -Recurse -File -Force) {
                $subRel = $remFile.FullName.Substring($aktifRoot.Length + 1)
                $destFile = Join-Path $targetDir $subRel
                $destParent = [IO.Path]::GetDirectoryName($destFile)
                if (-not (Test-Path -LiteralPath $destParent)) { [IO.Directory]::CreateDirectory($destParent) | Out-Null }
                [IO.File]::Move($remFile.FullName, $destFile)
            }
            Remove-Item -LiteralPath $aktifRoot -Recurse -Force
        }
    } else {
        [IO.Directory]::Move($aktifRoot, $targetDir)
    }

    # Boş yeni aktif-asama klasörünü aç
    [IO.Directory]::CreateDirectory((Join-Path $aktifRoot 'arastirma')) | Out-Null
    foreach ($tpl in $requiredTemplates) {
        $srcBytes = [IO.File]::ReadAllBytes((Join-Path $sablonRoot $tpl.Src))
        $dstPath = Join-Path $aktifRoot $tpl.Dst
        [IO.File]::WriteAllBytes($dstPath, $srcBytes)
    }

    # Taşınan arşiv dosyalarındaki dış bağlantıları güncelle
    foreach ($item in $archiveLinkPlan) {
        $movedPath = Join-Path $targetDir ($item.RelInside.Replace('/', '\'))
        [IO.File]::WriteAllText($movedPath, $item.NewText, $utf8NoBom)
    }

    # Ana belgelerdeki aktif-asama/ bağlantılarını güncelle
    foreach ($item in $rootDocPlan) {
        [IO.File]::WriteAllText($item.Path, $item.NewText, $utf8NoBom)
    }

    Write-Output ('Arşivleme tamamlandı: docs/arsiv/' + $arsivName)

    # Kırık bağlantı ve bütünlük taramasını hemen çalıştır ($kontrolPath ön kontrol 4'te tanımlandı)
    if (Test-Path -LiteralPath $kontrolPath -PathType Leaf) {
        Write-Output '--- sablon-kontrol.ps1 taraması ---'
        & $kontrolPath -ProjeKoku $root
        if ($LASTEXITCODE -ne 0) {
            Write-Output 'UYARI: Arşivleme sonrası sablon-kontrol.ps1 hata bildirdi; üstteki satırları incele.'
            exit 1
        }
    }
    exit 0
} catch {
    [Console]::Error.WriteLine(('Arşivleme başarısız: ' + $_.Exception.Message))
    exit 1
}
