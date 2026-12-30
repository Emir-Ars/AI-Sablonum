# Eski belge düzeninden (v0.2.0 - v0.5.0) iş dosyası düzenine geçiş. Doğrudan çalıştırılmaz; guncelle.ps1 yükler ve
# yol, özet, yazma işlevlerini oradan kullanır.
#
# Üç ilke:
# - Kullanıcının yazdığı hiçbir şey silinmez. Eski dosya docs/arsiv/eski-duzen altına olduğu gibi taşınır; betik yalnız
#   anlam gerektirmeyen dönüşümü yapar, kalanı docs/isler altındaki geçiş işine yazar.
# - Engel varsa hiçbir dosyaya dokunulmaz.
# - Her işlem önce günlüğe yazılır ve ters çevrilebilir. Yarıda kalan geçiş kendini geri alır.
#
# İşlem türleri: yaz (yeni dosya), klasor (boş klasörü sil), tasi (dosyayı taşı), degistir (yedekle ve üzerine yaz).

$oldArchive = 'docs/arsiv/eski-duzen'
$migrationJob = 'docs/isler/0-yeni-duzene-gecis.md'
$stageDirectory = 'docs/aktif-asama'
$undoCommand = 'guncelle.ps1 -TargetDirectory <proje> -GeriAl -Uygula'

# --- Metin okuma ---

function Get-DocLines {
    # UTF-8 metni satırlara böler; UTF-8 değilse $null döner, çağıran dosyayı yerinde bırakır.
    param([byte[]]$Bytes)
    try { $text = $utf8.GetString($Bytes) } catch { return $null }
    return ,($text.TrimStart([char]0xFEFF).Replace("`r`n", "`n").Split("`n"))
}

function Get-VisibleLines {
    # Kod bloğundaki örnek başlık ve tablolar veri sayılmaz; blok boşaltılır, satır numaraları korunur.
    # Kapanmamış blok, altındaki gerçek satırları gizlerdi. Blok kapanmadan yenisi açılıyorsa veya dosya bitiyorsa $null
    # döner ve çağıran dosyayı okunamadı sayar.
    param([string[]]$Lines)
    $visible = New-Object string[] $Lines.Length
    $fence = $null
    for ($i = 0; $i -lt $Lines.Length; $i++) {
        $visible[$i] = ''
        if ($Lines[$i] -match '^\s*(`{3,}|~{3,})(.*)$') {
            $mark = $Matches[1]
            if ($null -eq $fence) { $fence = $mark; continue }
            if ($mark[0] -eq $fence[0] -and $mark.Length -ge $fence.Length) {
                if (-not [string]::IsNullOrWhiteSpace($Matches[2])) { return $null }
                $fence = $null
                continue
            }
        }
        if ($null -eq $fence) { $visible[$i] = $Lines[$i] }
    }
    if ($null -ne $fence) { return $null }
    return ,$visible
}

function Get-PlainValue {
    # Biçim işaretlerini ve bağlantı adresini atar, yazıyı bırakır.
    param([string]$Value)
    $text = [regex]::Replace($Value, '\[([^\]]*)\]\([^)]*\)', '$1')
    return [regex]::Replace($text, '[`*]|(?<!\w)_+|_+(?!\w)', '').Trim()
}

function Split-TableLine {
    # Satır içi koddaki ve "\|" ile yazılmış dikey çizgi hücre ayırmaz.
    param([string]$Line)
    $mark = [string][char]0xE000
    $masked = [regex]::Replace($Line.Trim(), '\\[\\`|]|(?<!`)(`+)(?!`).+?(?<!`)\1(?!`)', { param($m) $m.Value.Replace('|', $mark) })
    $masked = [regex]::Replace($masked, '^\||\|$', '')
    return $masked.Split('|') | ForEach-Object { $_.Replace($mark, '|').Trim() }
}

function Get-Tables {
    # Görünen tabloların başlık hücreleri, veri satırları ve satır numaraları.
    param([string[]]$Visible)
    $tables = New-Object 'Collections.Generic.List[object]'
    for ($i = 0; $i + 1 -lt $Visible.Length; $i++) {
        if (-not $Visible[$i].Trim().StartsWith('|') -or $Visible[$i + 1] -notmatch '^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?\s*$') { continue }
        $rows = New-Object 'Collections.Generic.List[object]'
        $j = $i + 2
        while ($j -lt $Visible.Length -and $Visible[$j].Trim().StartsWith('|')) {
            $rows.Add([pscustomobject]@{ Line = $j; Cells = @(Split-TableLine $Visible[$j]) })
            $j++
        }
        $header = @(Split-TableLine $Visible[$i] | ForEach-Object { Get-PlainValue $_ })
        $tables.Add([pscustomobject]@{ Header = $header; Rows = $rows.ToArray(); Start = $i })
        $i = $j - 1
    }
    return $tables.ToArray()
}

function Get-DecisionHeadings {
    param([string[]]$Visible)
    return @($Visible | ForEach-Object { if ($_ -match '^#{2,6}\s+[`*]*(K-\d+)\b') { $Matches[1] } })
}

function Convert-ToTargetBytes {
    # Üretilen metin, yerini aldığı dosyanın satır sonu biçimini korur.
    param([string]$Text, [byte[]]$OldBytes)
    if ($null -ne $OldBytes) {
        $old = [Text.Encoding]::UTF8.GetString($OldBytes)
        if ($old.Contains("`r`n") -and -not [regex]::IsMatch($old, '(?<!\r)\n')) { $Text = $Text.Replace("`n", "`r`n") }
    }
    return ,$utf8.GetBytes($Text)
}

# --- Karar dizini ---

function Resolve-DocLink {
    # docs/ içindeki bir belgede yazan göreli adresin projeye göre yolu; dış adres veya proje dışıysa $null.
    param([string]$Address)
    $file = [Uri]::UnescapeDataString($Address).Replace('\', '/')
    if ($file -match '^([A-Za-z][A-Za-z0-9+.-]*:|//)') { return $null }
    $parts = New-Object 'Collections.Generic.List[string]'
    if (-not $file.StartsWith('/')) { $parts.Add('docs') }
    foreach ($part in $file.Split('/')) {
        if ($part -in '', '.') { continue }
        if ($part -ne '..') { $parts.Add($part); continue }
        if ($parts.Count -eq 0) { return $null }
        $parts.RemoveAt($parts.Count - 1)
    }
    # Proje köküne göre yazılmış "docs/..." adresi de aynı dosyayı anlatır.
    if ($parts.Count -gt 2 -and $parts[0] -eq 'docs' -and $parts[1] -eq 'docs') { $parts.RemoveAt(0) }
    return ($parts -join '/')
}

function Convert-DecisionLinks {
    # Yeni karar dosyası eskisinin yerinde durur ama tam metinler ve taşınan dosyalar arşivdedir; bağlantılar onları izler.
    # Satır içi koddaki örnek ve yeni dosyada da duran başlığın bağlantısı değişmez.
    param([string]$Text, [hashtable]$Moved, [string[]]$OwnAnchors, [switch]$AlsoWithoutAnchor)
    return [regex]::Replace($Text, '(?<!`)(`+)(?!`).+?(?<!`)\1(?!`)|(\]\(\s*<?|^ {0,3}\[[^\]]+\]:\s+<?)([^)\s>]+)', {
        param($m)
        if (-not $m.Groups[3].Success) { return $m.Value }
        $file, $anchor = $m.Groups[3].Value.Split([char[]]'#', 2)
        if ($file) { $path = Resolve-DocLink $file } else { $path = 'docs/KARARLAR.md' }
        if ($null -eq $path) { return $m.Value }
        if ($path -eq 'docs/KARARLAR.md') {
            if (-not $anchor -and -not $AlsoWithoutAnchor) { return $m.Value }
            if (-not $file -and $OwnAnchors -contains [Uri]::UnescapeDataString($anchor)) { return $m.Value }
            $path = $oldArchive + '/KARARLAR.md'
        } elseif ($Moved.ContainsKey($path)) { $path = $Moved[$path] } else { return $m.Value }
        $address = $path.Substring('docs/'.Length).Replace(' ', '%20')
        if ($anchor) { $address += '#' + $anchor }
        return $m.Groups[2].Value + $address
    })
}

function Test-StageLink {
    # Kapanmış aşamanın klasörünü gösteren bağlantı; karar metni artık orada değildir.
    param([string]$Text)
    foreach ($link in [regex]::Matches($Text, '\]\(\s*<?([^)\s>#]+)')) {
        if ((Resolve-DocLink $link.Groups[1].Value) -like ($stageDirectory + '/*')) { return $true }
    }
    return $false
}

function Get-HeadingAnchors {
    # GitHub'ın başlıktan ürettiği bağlantı adları.
    param([string[]]$Visible)
    return @($Visible | ForEach-Object { if ($_ -match '^#{1,6}\s+(.+?)\s*#*\s*$') { [regex]::Replace((Get-PlainValue $Matches[1]).ToLowerInvariant(), '[^\p{L}\p{M}\p{N}\p{Pc} -]', '').Replace(' ', '-') } })
}

function Convert-DecisionIndex {
    # Eski dizini satır satır yeni tabloya çevirir. Tek satır bile okunamıyorsa dönüştürmez; dosya yerinde kalır.
    param([byte[]]$Bytes, [hashtable]$ArchivedTexts, [hashtable]$Moved)
    $lines = Get-DocLines $Bytes
    if ($null -eq $lines) { return [pscustomobject]@{ Error = 'dosya UTF-8 değil' } }
    $visible = Get-VisibleLines $lines
    if ($null -eq $visible) { return [pscustomobject]@{ Error = 'kapanmamış kod bloğu var' } }
    $headings = @(Get-DecisionHeadings $visible)
    $rows = New-Object 'Collections.Generic.List[string]'
    $withoutText = New-Object 'Collections.Generic.List[string]'
    $seen = @{}
    $indexLines = @{}
    foreach ($table in (Get-Tables $visible)) {
        $column = @{}
        for ($i = 0; $i -lt $table.Header.Count; $i++) { if (-not $column.ContainsKey($table.Header[$i])) { $column[$table.Header[$i]] = $i } }
        if (-not ($column.ContainsKey('No') -and $column.ContainsKey('Başlık') -and $column.ContainsKey('Durum'))) { continue }
        $indexLines[$table.Start] = $true
        foreach ($row in $table.Rows) {
            if ($row.Cells.Count -ne $table.Header.Count) { return [pscustomobject]@{ Error = ('dizinde sütun sayısı tutmayan satır: ' + ($row.Line + 1)) } }
            $number = Get-PlainValue $row.Cells[$column['No']]
            if ($number -notmatch '^K-\d+$') { return [pscustomobject]@{ Error = ('dizinde karar numarası okunamayan satır: ' + ($row.Line + 1)) } }
            if ($seen.ContainsKey($number)) { return [pscustomobject]@{ Error = ('dizinde iki kez geçen numara: ' + $number) } }
            $seen[$number] = $true
            $cells = @($row.Cells | ForEach-Object { Convert-DecisionLinks $_ $Moved @() })
            $place = ''
            if ($column.ContainsKey('Tam metin')) { $place = $row.Cells[$column['Tam metin']] }
            if ($place.Contains('](') -and -not (Test-StageLink $place)) { $place = Convert-DecisionLinks $place $Moved @() -AlsoWithoutAnchor }
            else {
                if ($headings -contains $number) { $place = '[tam metin](arsiv/eski-duzen/KARARLAR.md)' }
                elseif ($ArchivedTexts.ContainsKey($number)) { $place = '[tam metin](' + $ArchivedTexts[$number] + ')' }
                else { $withoutText.Add($number); $place = 'tam metni bulunamadı' }
            }
            $topic = ''
            if ($column.ContainsKey('Konu')) { $topic = $cells[$column['Konu']] }
            $rows.Add('| ' + (@($number, $topic, $cells[$column['Başlık']], $place, $cells[$column['Durum']]) -join ' | ') + ' |')
        }
    }

    # Başlığı tanınmayan tabloda kalan karar satırı sessizce atlanmasın.
    $decisionLines = @($visible | Where-Object { $_ -match '^\s*\|\s*[`*\[]*K-\d' }).Count
    if ($decisionLines -ne $rows.Count) { return [pscustomobject]@{ Error = ('dizin tablosu dışında kalan ' + ($decisionLines - $rows.Count) + ' karar satırı var') } }

    # Elenen yaklaşımlar ve kullanıcının açtığı bölümler yeni dosyaya aynen geçer. Karar metinleri, dizin açıklaması ve
    # kayıt biçimi yalnız arşivdeki dosyada kalır.
    $starts = @(for ($i = 0; $i -lt $visible.Length; $i++) { if ($visible[$i] -match '^##\s+\S') { $i } })
    $kept = New-Object 'Collections.Generic.List[string]'
    $keptRanges = New-Object 'Collections.Generic.List[int[]]'
    $anchors = New-Object 'Collections.Generic.List[string]'
    for ($s = 0; $s -lt $starts.Count; $s++) {
        $first = $starts[$s]
        $last = $visible.Length - 1
        if ($s + 1 -lt $starts.Count) { $last = $starts[$s + 1] - 1 }
        $title = ($visible[$first] -replace '^##\s+', '').Trim()
        if ($title -in @('Karar dizini', 'Kayıt biçimi') -or @($first..$last | Where-Object { $indexLines.ContainsKey($_) }).Count -gt 0) { continue }
        [string[]]$part = $visible[$first..$last]
        if ((Get-DecisionHeadings $part).Count -gt 0) { continue }
        if ($title -like 'Elenen yaklaşımlar*' -and @(Get-Tables $part | ForEach-Object { $_.Rows }).Count -eq 0) { continue }
        $keptRanges.Add(@($first, $last))
        foreach ($anchor in (Get-HeadingAnchors $part)) { $anchors.Add($anchor) }
    }
    foreach ($range in $keptRanges) {
        # Görünmeyen satır kod bloğundadır ve aynen geçer.
        $body = @(for ($i = $range[0]; $i -le $range[1]; $i++) { if ($visible[$i]) { Convert-DecisionLinks $lines[$i] $Moved $anchors.ToArray() } else { $lines[$i] } })
        $kept.Add('')
        $kept.Add(($body -join "`n").TrimEnd())
    }
    return [pscustomobject]@{
        Error = $null; Rows = $rows; Kept = $kept; WithoutText = $withoutText
        WithoutRow = @($headings | Where-Object { -not $seen.ContainsKey($_) } | Select-Object -Unique)
        LastNumber = (@(@($seen.Keys) + $headings | ForEach-Object { [int]$_.Substring(2) }) + 0 | Measure-Object -Maximum).Maximum
    }
}

function Get-ArchivedDecisions {
    # Kapanmış aşamalardaki karar metinleri: K-numarası -> docs/ klasörüne göre yol.
    param([string]$Root)
    $found = @{}
    $archiveRoot = Get-PackagePath $Root 'docs/arsiv'
    if (-not (Test-Path -LiteralPath $archiveRoot -PathType Container)) { return $found }
    $docsRoot = Get-PackagePath $Root 'docs'
    foreach ($file in @(Get-ChildItem -LiteralPath $archiveRoot -Recurse -File -Filter 'KARARLAR*.md' | Sort-Object FullName)) {
        $lines = Get-DocLines ([IO.File]::ReadAllBytes($file.FullName))
        if ($null -eq $lines) { continue }
        $visible = Get-VisibleLines $lines
        if ($null -eq $visible) { $visible = $lines }
        foreach ($number in (Get-DecisionHeadings $visible)) {
            if (-not $found.ContainsKey($number)) { $found[$number] = $file.FullName.Substring($docsRoot.Length + 1).Replace('\', '/').Replace(' ', '%20') }
        }
    }
    return $found
}

# --- Git (yalnız okunur) ---

function Invoke-GitRead {
    param([string]$Root, [string[]]$Arguments)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = @(& git -C $Root -c core.quotepath=off @Arguments 2>$null)
        return [pscustomobject]@{ Code = $LASTEXITCODE; Lines = $output }
    } catch { return [pscustomobject]@{ Code = -1; Lines = @() } }
    finally { $ErrorActionPreference = $previous }
}

function Test-InsideGit {
    param([string]$Root)
    $directory = $Root
    while (-not [string]::IsNullOrEmpty($directory)) {
        if (Test-Path -LiteralPath (Join-Path $directory '.git')) { return $true }
        $directory = [IO.Path]::GetDirectoryName($directory)
    }
    return $false
}

# --- Geçiş planı (hiçbir şey yazmaz) ---

function Get-EmptyDirectories {
    # İçinde hiçbir şey olmayan klasörler. Bağlantılı klasörün içine girilmez.
    param([string]$Directory)
    if (((Get-Item -LiteralPath $Directory -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { return }
    $entries = @([IO.Directory]::GetFileSystemEntries($Directory))
    if ($entries.Count -eq 0) { return $Directory }
    foreach ($entry in $entries) { if (Test-Path -LiteralPath $entry -PathType Container) { Get-EmptyDirectories $entry } }
}

function New-MigrationPlan {
    param([string]$Root, [string]$FromVersion, [string]$ToVersion, [object[]]$FileRows, [hashtable]$RecordedHashes, [hashtable]$RecordedLfHashes)
    $blocks = New-Object 'Collections.Generic.List[string]'
    $operations = New-Object 'Collections.Generic.List[object]'
    $stays = New-Object 'Collections.Generic.List[string]'
    $tasks = New-Object 'Collections.Generic.List[string]'
    $notes = New-Object 'Collections.Generic.List[string]'
    $warnings = New-Object 'Collections.Generic.List[string]'
    $moved = @{}

    $pathOf = { param([string]$Rel) $path = Get-PackagePath $Root $Rel; Assert-UnredirectedPath $path; return $path }
    $exists = { param([string]$Rel) return (Test-Path -LiteralPath (& $pathOf $Rel) -PathType Leaf) }
    $read = { param([string]$Rel) return ,[IO.File]::ReadAllBytes((& $pathOf $Rel)) }
    $isInstalledText = {
        # Kurulumdan beri değişmemiş mi? Satır sonu farkı değişiklik sayılmaz.
        param([string]$Rel, [byte[]]$Bytes)
        if (-not $RecordedHashes.ContainsKey($Rel)) { return $false }
        $lfHash = Get-LfHash $Bytes
        return ((Get-BytesHash $Bytes) -eq $RecordedHashes[$Rel] -or $lfHash -eq $RecordedHashes[$Rel] -or ($RecordedLfHashes.ContainsKey($Rel) -and $lfHash -eq $RecordedLfHashes[$Rel]))
    }
    $hasFolder = {
        # Üst klasörlerinden biri dosyaysa oraya yazılamaz. Aynı engel yüzünden duran her dosya ayrıca sayılmaz.
        param([string]$Rel)
        $parent = Get-BlockingParent $Root (& $pathOf $Rel)
        if ($null -eq $parent) { return $true }
        $block = 'Klasör yerine dosya var: ' + $parent.Substring($Root.Length + 1).Replace('\', '/')
        if (-not $blocks.Contains($block)) { $blocks.Add($block) }
        return $false
    }
    $write = {
        param([string]$Rel, [byte[]]$Bytes, [string]$Note)
        if (-not (& $hasFolder $Rel)) { return }
        if (Test-Path -LiteralPath (& $pathOf $Rel)) { $blocks.Add('Bu ad dolu, üzerine yazılmaz: ' + $Rel); return }
        $operations.Add([pscustomobject]@{ Kind = 'yaz'; Path = $Rel; From = $null; Bytes = $Bytes; Hash = (Get-BytesHash $Bytes); OldHash = $null; Note = $Note })
    }
    $move = {
        param([string]$From, [string]$To, [string]$Note)
        if (-not (& $hasFolder $To)) { return }
        if (Test-Path -LiteralPath (& $pathOf $To)) { $blocks.Add('Taşınacak yer dolu, üzerine yazılmaz: ' + $From + ' -> ' + $To); return }
        $hash = Get-BytesHash (& $read $From)
        $operations.Add([pscustomobject]@{ Kind = 'tasi'; Path = $To; From = $From; Bytes = $null; Hash = $hash; OldHash = $hash; Note = $Note })
        $moved[$From] = $To
    }
    $replace = {
        param([string]$Rel, [byte[]]$OldBytes, [byte[]]$Bytes, [string]$Note)
        if (Test-ReadOnlyFile (& $pathOf $Rel)) { $blocks.Add('Salt okunur dosya: ' + $Rel) }
        $operations.Add([pscustomobject]@{ Kind = 'degistir'; Path = $Rel; From = $null; Bytes = $Bytes; Hash = (Get-BytesHash $Bytes); OldHash = (Get-BytesHash $OldBytes); Note = $Note })
    }

    # Her geçiş yedek klasörüne ve kurulum kaydına yazar.
    $null = & $hasFolder '.ai-sablon/yedek/gecis.json'
    if (Test-ReadOnlyFile (& $pathOf '.ai-sablon/kurulum.json')) { $blocks.Add('Salt okunur dosya: .ai-sablon/kurulum.json') }

    # Yeni kurallar, rehberler ve giriş dosyaları: güncelleyicinin kendi planından gelir.
    foreach ($row in $FileRows) {
        if ($row.Rel -eq 'docs/DURUM.md') { continue }
        switch ($row.Action) {
            'Ekle' { & $write $row.Rel $row.Bytes 'yeni' }
            { $_ -in 'Guncelle', 'AgentsGuncelle' } { & $replace $row.Rel (& $read $row.Rel) $row.Bytes $row.Detail }
            { $_ -in 'AgentsElle', 'AgentsDokunma' } {
                $blocks.Add('AGENTS.md ortak kısmı kurulumdan sonra değiştirilmiş (' + $row.Detail + '). Kendi satırlarını "## Projeye özel kurallar" bölümüne taşı, o başlığın üstünü paketteki genel/KURALLAR.md dosyasının aynı kısmıyla değiştir, sonra yeniden çalıştır.')
            }
            'Kullanici' {
                if ($row.Rel -eq 'kontrol.json' -or $row.Rel.StartsWith('docs/rehber/')) { $blocks.Add('Yeni düzenin dosyasıyla aynı adlı bir dosyan var: ' + $row.Rel + '. Yeniden adlandır.') }
                else { $stays.Add($row.Rel + ' (sen değiştirmişsin)') }
            }
            'Silinmis' { $stays.Add($row.Rel + ' (silmişsin, geri yazılmaz)') }
        }
    }

    # Aktif aşama: yalnız kapanmış aşamada geçilir.
    $stageRoot = & $pathOf $stageDirectory
    $stageFiles = @()
    if (Test-Path -LiteralPath $stageRoot -PathType Container) {
        $stageFiles = @(Get-ChildItem -LiteralPath $stageRoot -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($Root.Length + 1).Replace('\', '/') } | Sort-Object)
    }
    foreach ($rel in $stageFiles) {
        $name = $rel.Substring($stageDirectory.Length + 1)
        [byte[]]$bytes = & $read $rel
        if ($name.StartsWith('arastirma/') -and $name -ne 'arastirma/BENIOKU.md') {
            & $move $rel ('docs/' + $name) 'gelecek aşamanın araştırması'
            continue
        }
        if ($name -notin @('PLAN.md', 'TASARIM.md', 'KARARLAR.md', 'GUNLUK.md', 'arastirma/BENIOKU.md')) {
            $blocks.Add('Aktif aşamada kapanışta taşınmamış dosya var: ' + $rel)
            continue
        }
        $lines = Get-DocLines $bytes
        $visible = $null
        if ($null -ne $lines) { $visible = Get-VisibleLines $lines }
        if ($null -eq $visible) { $blocks.Add('İçi denetlenemeyen dosya (UTF-8 değil veya kapanmamış kod bloğu var): ' + $rel); continue }
        if ($name -eq 'PLAN.md') {
            $steps = @(Get-Tables $visible | ForEach-Object { $_.Rows } | ForEach-Object { , $_.Cells })
            if ($steps.Count -gt 0) {
                $done = @($steps | Where-Object { (Get-PlainValue $_[-1]) -eq 'Doğrulandı' }).Count
                $blocks.Add('Aşama açık: ' + $rel + ' içinde ' + $steps.Count + ' satır var, ' + $done + ' tanesi "Doğrulandı". Aşamayı eski düzende bitir ve ajana "aşamayı kapat" de; kapanış bu klasörü arşive taşır.')
                continue
            }
        }
        # Tablosu bozulmuş plan da açık aşamadır: numarayla başlayan her satır adım veya karar sayılır.
        if ($name -eq 'PLAN.md' -or $name -eq 'TASARIM.md') {
            $stepLines = @($visible | Where-Object { $_ -match '^\s*(\|\s*|[-*]\s+|#{2,6}\s+)[`*]*\d+\.\d' -or ($name -eq 'TASARIM.md' -and $_ -match '^###\s') })
            if ($stepLines.Count -gt 0) { $blocks.Add('Aşama açık: ' + $rel + ' içinde adım var: ' + $stepLines[0].Trim()); continue }
        }
        if ($name -eq 'KARARLAR.md') {
            $decisionLines = @($visible | Where-Object { $_ -match '^\s*(\|\s*|[-*]\s+|#{2,6}\s+)[`*]*K-\d' })
            if ($decisionLines.Count -gt 0) { $blocks.Add('Aşama açık: ' + $rel + ' içinde karar var: ' + $decisionLines[0].Trim()); continue }
        }
        $blankForm = 'docs/kurallar/sablonlar/' + $name.Replace('/', '-')
        $isBlank = (& $isInstalledText $rel $bytes) -or ((& $exists $blankForm) -and (Get-LfHash (& $read $blankForm)) -eq (Get-LfHash $bytes))
        $note = ''
        if (-not $isBlank) { $note = 'boş biçimden farklı' }
        & $move $rel ($oldArchive + '/aktif-asama/' + $name) $note
        # Kapanış sonucu kaydı (bağlantı taraması, CI) kapanan aşamanın geçmişidir, dağıtılacak bir şey taşımaz.
        $records = @($visible | Where-Object { $_ -match '^##\s+\d{4}-' })
        $onlyClosing = $name -eq 'GUNLUK.md' -and $records.Count -gt 0 -and @($records | Where-Object { $_ -notmatch 'kapanış sonucu' }).Count -eq 0
        if (-not $isBlank -and -not $onlyClosing) { $tasks.Add('`' + $oldArchive + '/aktif-asama/' + $name + '` boş biçimden farklı: içindeki notlardan hâlâ gerekli olanlar yol haritasına, `docs/PROJE.md` "Borçlar" bölümüne veya bir iş dosyasına geçti') }
    }

    # Eski rehberler ve betikler. Kullanıcının kendi eklediği dosya yerinde kalır.
    $rulesRoot = & $pathOf 'docs/kurallar'
    if (Test-Path -LiteralPath $rulesRoot -PathType Container) {
        foreach ($rel in @(Get-ChildItem -LiteralPath $rulesRoot -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($Root.Length + 1).Replace('\', '/') } | Sort-Object)) {
            if (-not $RecordedHashes.ContainsKey($rel)) { $stays.Add($rel + ' (senin dosyan)'); continue }
            $to = $oldArchive + '/' + $rel.Substring('docs/'.Length)
            if (& $isInstalledText $rel (& $read $rel)) { & $move $rel $to '' }
            else {
                & $move $rel $to 'sen değiştirmişsin'
                $tasks.Add('`' + $to + '` kurulumdan sonra değiştirilmiş: eklenen kural hâlâ gerekliyse `docs/rehber/proje-<konu>.md` dosyasına veya `AGENTS.md` sonuna taşındı')
            }
        }
    }

    # Eski düzenin boş klasörleri. Git onları izlemez; kalırsa proje hâlâ eski düzende görünür. Yalnız boş klasörü içeren
    # üst klasör, içindeki silinince boşaldığı için ayrıca yazılmaz.
    foreach ($directory in @($stageRoot, $rulesRoot)) {
        if (-not (Test-Path -LiteralPath $directory -PathType Container)) { continue }
        foreach ($path in @(Get-EmptyDirectories $directory | Sort-Object)) {
            $rel = $path.Substring($Root.Length + 1).Replace('\', '/')
            if (Test-ReadOnlyFile $path) { $blocks.Add('Salt okunur klasör: ' + $rel) }
            $operations.Add([pscustomobject]@{ Kind = 'klasor'; Path = $rel; From = $null; Bytes = $null; Hash = $null; OldHash = $null; Note = '' })
        }
    }

    # Açık konular: dağıtmak anlam ister, dosya dağıtılana kadar yerinde kalır.
    $rel = 'docs/ACIK_KONULAR.md'
    if (& $exists $rel) {
        [byte[]]$bytes = & $read $rel
        if (& $isInstalledText $rel $bytes) { & $move $rel ($oldArchive + '/ACIK_KONULAR.md') 'boş' }
        else {
            $count = 'içindeki'
            $lines = Get-DocLines $bytes
            $visible = $null
            if ($null -ne $lines) { $visible = Get-VisibleLines $lines }
            if ($null -ne $visible) {
                $items = @($visible | Where-Object { $_ -match '^\s*[-*]\s+\S' -and $_ -notmatch '^\s*[-*]\s+Henüz yok\.?\s*$' }).Count + @(Get-Tables $visible | ForEach-Object { $_.Rows }).Count
                $count = 'içindeki ' + $items
            }
            $stays.Add($rel + ' (dağıtılana kadar)')
            $tasks.Add('`docs/ACIK_KONULAR.md` ' + $count + ' maddenin her biri yerine geçti: bekleyen karar `docs/KARARLAR.md` tablosuna `Bekliyor` satırı, bilinen sınır `docs/PROJE.md` "Tuzaklar", devreden iş ve yan bulgu "Borçlar" bölümü; sonra dosya `' + $oldArchive + '/ACIK_KONULAR.md` olarak taşındı')
        }
    }

    $rel = 'docs/YOL_HARITASI.md'
    if (& $exists $rel) {
        if (& $isInstalledText $rel (& $read $rel)) { & $move $rel ($oldArchive + '/YOL_HARITASI.md') 'boş' }
        else {
            $stays.Add($rel)
            $lines = Get-DocLines (& $read $rel)
            if ($null -ne $lines -and @($lines | Where-Object { $_ -match '\|\s*[`*]*(Devam ediyor|Planlanıyor)[`*]*\s*\|' }).Count -gt 0) { $warnings.Add('docs/YOL_HARITASI.md bir aşamayı hâlâ sürüyor gösteriyor, aktif aşama klasörü ise boş. Aşama gerçekten kapandıysa satırını düzelt.') }
            $tasks.Add('`docs/YOL_HARITASI.md` başındaki açıklama yeni düzeni anlatıyor (aşama planı yerine `docs/isler/` dosyaları); aşama satırları ve numaraları değişmedi')
        }
    }

    # Karar dizini. Taşınan dosyalara giden bağlantıları da düzelttiği için taşımalardan sonra planlanır.
    $rel = 'docs/KARARLAR.md'
    if (& $exists $rel) {
        [byte[]]$bytes = & $read $rel
        $index = Convert-DecisionIndex $bytes (Get-ArchivedDecisions $Root) $moved
        if ($null -ne $index.Error) {
            $stays.Add($rel + ' (dönüştürülemedi: ' + $index.Error + ')')
            $tasks.Add('`docs/KARARLAR.md` eski biçimde kaldı (' + $index.Error + '): her karar `docs/rehber/planla.md` sonundaki tabloda bir satır oldu, eski dosya `' + $oldArchive + '/KARARLAR.md` olarak saklandı')
        } elseif ($index.Rows.Count -eq 0 -and $index.WithoutRow.Count -eq 0 -and $index.Kept.Count -eq 0) {
            & $move $rel ($oldArchive + '/KARARLAR.md') 'karar yok, dosya ilk kararda yeniden açılır'
            if (-not (& $isInstalledText $rel $bytes)) { $tasks.Add('`' + $oldArchive + '/KARARLAR.md` içinde karar satırı yok ama dosya boş biçimden farklı: içindeki notlardan gerekli olanlar `docs/KARARLAR.md` tablosuna geçti') }
        } else {
            $text = "# Kararlar`n`n> Karar başına tek satır; biçimi ``docs/rehber/planla.md`` sonundadır. Eski düzenden gelen satırlarda karar sütunu başlıktır, neden sütunu tam metnin yerini gösterir. Bir işten önce konu adıyla ara.`n`n| No | Konu | Karar (tek cümle) | Neden, elenen seçenek | Durum |`n|---|---|---|---|---|`n"
            if ($index.Rows.Count -gt 0) { $text += ($index.Rows -join "`n") + "`n" }
            if ($index.Kept.Count -gt 0) { $text += ($index.Kept -join "`n") + "`n" }
            & $write ($oldArchive + '/KARARLAR.md') $bytes 'eski dosyanın aynısı'
            & $replace $rel $bytes (Convert-ToTargetBytes $text $bytes) ($index.Rows.Count.ToString() + ' karar yeni tabloda')
            $notes.Add($index.Rows.Count.ToString() + ' karar yeni tabloya geçti. Sıradaki karar numarası K-' + ($index.LastNumber + 1).ToString('000') + '. Eski dosyanın tanıtımı, dizin açıklaması ve tam metinleri yalnız `' + $oldArchive + '/KARARLAR.md` içinde.')
            if ($index.WithoutRow.Count -gt 0) { $tasks.Add('Eski dizinde satırı olmayan ' + ($index.WithoutRow -join ', ') + ' için `docs/KARARLAR.md` tablosuna satır eklendi (metinleri `' + $oldArchive + '/KARARLAR.md` içinde)') }
            if ($index.WithoutText.Count -gt 0) { $tasks.Add('`docs/KARARLAR.md` içinde "tam metni bulunamadı" yazan satırlar arandı, bulunanın yeri yazıldı: ' + ($index.WithoutText -join ', ')) }
        }
    }

    # Proje bilgisi kullanıcınındır; kısaltılırken bilgi kaybolmasın diye bir kopyası arşive girer.
    $rel = 'docs/PROJE.md'
    if ((& $exists $rel) -and @($FileRows | Where-Object { $_.Rel -eq $rel -and $_.Action -eq 'Kullanici' }).Count -gt 0) {
        [byte[]]$bytes = & $read $rel
        & $write ($oldArchive + '/PROJE.md') $bytes 'kopya'
        $lines = Get-DocLines $bytes
        $size = ''
        if ($null -ne $lines) { $size = ' (şimdi ' + ([string]::Join("`n", $lines).TrimEnd().Split("`n").Length) + ' satır, sınır 100)' }
        $tasks.Add('`docs/PROJE.md` yeni başlıklara geçti' + $size + ': Amaç, Komutlar, Modül sınırları, Sözleşmeler ve değişmezler, Tuzaklar, Borçlar. Sığmayan ama gerekli bilgi silinmedi; `docs/proje/<bileşen>.md` dosyasına ayrıldı veya `kontrol.json` sınırı yükseltildi')
    }

    foreach ($rel in @('docs/arsiv', 'docs/arastirma')) { if (Test-Path -LiteralPath (& $pathOf $rel) -PathType Container) { $stays.Add($rel + '/ (var olan dosyalara dokunulmaz)') } }

    # Kalan eski adresler
    $agentsRow = @($FileRows | Where-Object { $_.Rel -eq 'AGENTS.md' })[0]
    $oldNames = @('aktif-asama', 'kurallar/PLANLAMA', 'kurallar/INCELEME', 'kurallar/GIT.md', 'kurallar/ARSIVLEME', 'kurallar/WINDOWS', 'kurallar/betikler', 'kurallar/sablonlar', 'sablon-kontrol', 'arsivle.ps1', 'ACIK_KONULAR')
    if ((& $exists 'AGENTS.md') -and $agentsRow.Action -notin @('AgentsElle', 'AgentsDokunma')) {
        [byte[]]$agentsBytes = & $read 'AGENTS.md'
        if ($null -ne $agentsRow.Bytes) { $agentsBytes = $agentsRow.Bytes }
        $split = Split-AgentsBytes $agentsBytes
        if ($null -ne $split) {
            $tail = $utf8.GetString($split.Tail)
            $hits = @($oldNames + 'GUNLUK.md', 'PLAN.md', 'TASARIM.md' | Where-Object { $tail.IndexOf($_, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
            $extra = ''
            if ($hits.Count -gt 0) { $extra = '; şimdi eski düzenin adları geçiyor: ' + ($hits -join ', ') }
            $ownLines = @($tail.Split("`n") | Select-Object -Skip 1 | Where-Object { $_.Trim() -and $_.Trim() -notin @('- Henüz yok.', 'Proje ilerledikçe kullanıcının verdiği kalıcı kurallar buraya tek tek eklenir.') })
            if ($ownLines.Count -gt 0) { $tasks.Add('`AGENTS.md` "Projeye özel kurallar" bölümünde yeni düzenle çelişen veya ortak kurala girmiş madde kalmadı' + $extra + '. Değişiklik yapılmadan önce liste kullanıcıya gösterildi') }
            if ($agentsBytes.Length -gt 12000) { $tasks.Add('`AGENTS.md` ' + $agentsBytes.Length + ' bayt, sınır 12000: uzun kurallar `docs/rehber/proje-<konu>.md` dosyasına ayrıldı veya `kontrol.json` sınırı yükseltildi') }
        }
    }
    if (Test-InsideGit $Root) {
        $status = Invoke-GitRead $Root @('status', '--porcelain', '--untracked-files=no', '--', '.')
        if ($status.Code -ne 0) { $blocks.Add('Git durumu okunamadı; commit edilmemiş değişiklik olup olmadığı bilinmiyor.') }
        elseif ($status.Lines.Count -gt 0) { $blocks.Add('Commit edilmemiş ' + $status.Lines.Count + ' değişiklik var. Önce onları commit et; geçişin farkı tek başına görünsün ve geri alınabilsin.') }
        $arguments = @('grep', '--untracked', '-I', '-l', '-i', '-F')
        # Karar başlıkları arşive geçti; onlara dışarıdan verilen bağlantı da eski yoldur.
        foreach ($name in $oldNames + 'KARARLAR.md#') { $arguments += @('-e', $name) }
        $grep = Invoke-GitRead $Root ($arguments + @('--', '.', ':(exclude)docs/arsiv', ':(exclude).ai-sablon'))
        if ($grep.Code -notin 0, 1) { $warnings.Add('Eski yolları kullanan dosyalar aranamadı; CI ayarında ve betiklerde docs/kurallar ve docs/aktif-asama adlarını kendin ara.') }
        $users = @($grep.Lines | Where-Object { -not $moved.ContainsKey($_) -and $_ -notin @('AGENTS.md', 'docs/DURUM.md', 'docs/KARARLAR.md', 'docs/ACIK_KONULAR.md', 'docs/YOL_HARITASI.md', 'docs/PROJE.md') })
        if ($users.Count -gt 0) {
            $tasks.Add('Eski yolları kullanan dosyalar düzeltildi: ' + (@($users | ForEach-Object { '`' + $_ + '`' }) -join ', '))
            $warnings.Add('Eski yolları kullanan ' + $users.Count + ' dosya var; geçişten sonra bozulabilirler: ' + ($users -join ', '))
        }
    } else { $warnings.Add('Proje Git deposu değil: eski yolları kullanan dosyalar aranmadı ve geçiş yalnız -GeriAl ile geri alınabilir. kontrol.py de Git ister.') }

    # Durum notu her oturumda ilk okunan dosyadır; geçiş bitene kadar geçiş işini gösterir.
    $rel = 'docs/DURUM.md'
    $oldStatus = 'yok'
    $statusText = "# Durum`n`n> Yeni oturumda ilk okunan not. En fazla 20 satır, her seferinde baştan yazılır.`n`n- Güncelleme: {0}`n- Şu anki iş: yeni düzene geçişi tamamlamak, ``{1}```n- Son biten: şablon v{2} sürümünden v{3} sürümüne geçişin dosya taşıma kısmı`n- Yarım kalan ve sıradaki adım: geçiş işinin ölçütleri; önceki durum notu: {4}`n- Engel veya beklenen cevap: yok`n- Dal ve son görülen CI: yok`n"
    [byte[]]$bytes = $null
    if (& $exists $rel) {
        $bytes = & $read $rel
    }
    if ($null -ne $bytes -and -not (& $isInstalledText $rel $bytes)) {
        $oldStatus = '`' + $oldArchive + '/DURUM.md`'
        & $write ($oldArchive + '/DURUM.md') $bytes 'eski durum notunun aynısı'
        $tasks.Add($oldStatus + ' içindeki yarım iş, engel ve devam noktası yeni `docs/DURUM.md` dosyasına, sahipsiz işler "Borçlar" bölümüne geçti')
    }
    $newStatus = Convert-ToTargetBytes ($statusText -f (Get-Date -Format 'yyyy-MM-dd'), $migrationJob, $FromVersion, $ToVersion, $oldStatus) $bytes
    if ($null -eq $bytes) { & $write $rel $newStatus 'geçiş işini gösterir' } else { & $replace $rel $bytes $newStatus 'geçiş işini gösterir' }

    $archiveNote = "# Eski düzen`n`nŞablon v$FromVersion sürümünden v$ToVersion sürümüne geçilirken buraya taşınan dosyalar. Geçerli kural değildir; kurallar ``AGENTS.md`` ve ``docs/rehber/`` içindedir. Eski bir karar veya not aranırken okunur.`n`nDosyaların içi değiştirilmedi. İçlerindeki göreli bağlantılar dosyanın eski yerine (``docs/``) göredir.`n"
    & $write ($oldArchive + '/BENIOKU.md') $utf8.GetBytes($archiveNote) 'bu klasörün açıklaması'
    & $write $migrationJob $utf8.GetBytes((Get-MigrationJobText $FromVersion $ToVersion $tasks $notes)) 'geçiş işi'

    return [pscustomobject]@{ Blocks = $blocks; Operations = $operations; Stays = $stays; Tasks = $tasks; Warnings = $warnings }
}

function Get-MigrationJobText {
    param([string]$FromVersion, [string]$ToVersion, [string[]]$Tasks, [string[]]$Notes)
    $criteria = @('Projenin gerçek test, lint ve tip komutları `kontrol.json` içinde (eski yeri: `docs/PROJE.md` "Test komutları")') + $Tasks
    $list = @($criteria | ForEach-Object { '- [ ] ' + $_ + ' → kanıt:' }) -join "`n"
    $noteLines = @($Notes | Where-Object { $_ } | ForEach-Object { '- ' + $_ + "`n" }) -join ''
    return "# 0 Yeni düzene geçiş`n`n- Durum: Hazır`n- Hedef: proje v$ToVersion düzeninde çalışıyor, v$FromVersion düzeninden bilgi kaybolmadı`n- Sınırlar: ürün kodu değişmez; ``$oldArchive/`` altındaki dosyaların içi değiştirilmez`n- İnceleme: Yok`n`n## Kabul ölçütleri`n$list`n- [ ] ``python docs/rehber/kontrol.py`` yeşil → kanıt:`n- [ ] Hata veya sınır durumu: taşınmasına karar verilmeyen hiçbir madde sessizce atılmadı, özette tek tek söylendi → kanıt:`n`n## Yaklaşım`nDosyaları ``guncelle.ps1`` taşıdı; burada yalnız anlam isteyen kısım kaldı. Kararı kullanıcının olan maddeyi sor, kalanını bitir.`n`n## Notlar`n$noteLines`n## Açıklanan bulgular`n``kontrol`` bulgusu bilerek yapılan bir değişiklikten geliyorsa buraya, bulgu başına en az 20 karakterlik bir neden:`n- F-xxxxxxxx: neden gerekli`n`n## Sonuç`n"
}

function Write-MigrationReport {
    param([object]$Plan)
    $groups = @(
        @('Yazılacak yeni dosyalar', @($Plan.Operations | Where-Object { $_.Kind -eq 'yaz' })),
        @('Değiştirilecek (eski hâli yedeklenir)', @($Plan.Operations | Where-Object { $_.Kind -eq 'degistir' })),
        @('Taşınacak (içi değişmez)', @($Plan.Operations | Where-Object { $_.Kind -eq 'tasi' })),
        @('Silinecek boş klasörler', @($Plan.Operations | Where-Object { $_.Kind -eq 'klasor' }))
    )
    foreach ($group in $groups) {
        if ($group[1].Count -eq 0) { continue }
        Write-Output ($group[0] + ' (' + $group[1].Count + '):')
        $silent = @($group[1] | Where-Object { $_.Kind -eq 'tasi' -and -not $_.Note })
        if ($silent.Count -gt 0) { Write-Output ('  ' + $silent.Count + ' eski rehber, betik ve boş biçim -> ' + $oldArchive + '/ (değiştirilmemiş şablon dosyaları)') }
        foreach ($operation in $group[1]) {
            if ($silent -contains $operation) { continue }
            $line = '  ' + $operation.Path
            if ($operation.Kind -eq 'tasi') { $line = '  ' + $operation.From + ' -> ' + $operation.Path }
            if ($operation.Note) { $line += ' - ' + $operation.Note }
            Write-Output $line
        }
    }
    if ($Plan.Stays.Count -gt 0) {
        Write-Output ('Yerinde kalacak (' + $Plan.Stays.Count + '):')
        foreach ($line in $Plan.Stays) { Write-Output ('  ' + $line) }
    }
    Write-Output ('Geçişten sonra ajanın bitireceği işler (' + $migrationJob + '):')
    foreach ($line in $Plan.Tasks) { Write-Output ('  - ' + $line) }
    foreach ($line in $Plan.Warnings) { Write-Output ('UYARI: ' + $line) }
}

# --- Uygulama, günlük ve geri alma ---

function Write-FileInOneStep {
    # Önce yan dosyaya yazar, sonra yerine koyar: kesinti yarım yazılmış dosya bırakmaz.
    param([string]$Path, [byte[]]$Bytes, [bool]$Replace)
    Assert-UnredirectedPath $Path
    $sidePath = $Path + '.gecis-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
    Write-NewFile $sidePath $Bytes
    try {
        if ($Replace) { [IO.File]::Replace($sidePath, $Path, [NullString]::Value) } else { [IO.File]::Move($sidePath, $Path) }
    } catch {
        if (Test-Path -LiteralPath $sidePath) { [IO.File]::Delete($sidePath) }
        throw
    }
}

function Remove-EmptyParents {
    # Taşıma sonrası boş kalan klasörleri siler; dolu klasöre dokunmaz.
    param([string]$Root, [string]$Path)
    $directory = [IO.Path]::GetDirectoryName($Path)
    while ($directory -ne $Root -and (Test-InDirectory $directory $Root)) {
        if (-not (Test-Path -LiteralPath $directory -PathType Container) -or @([IO.Directory]::GetFileSystemEntries($directory)).Count -gt 0) { return }
        [IO.Directory]::Delete($directory, $false)
        $directory = [IO.Path]::GetDirectoryName($directory)
    }
}

function Get-FileHashOrNull {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    return Get-BytesHash ([IO.File]::ReadAllBytes($Path))
}

function Save-MigrationLog {
    param([string]$BackupDirectory, [string]$State, [string]$FromVersion, [string]$ToVersion, [object[]]$Operations)
    $log = [ordered]@{
        schemaVersion = 1; durum = $State; eskiSurum = $FromVersion; yeniSurum = $ToVersion
        islemler = @($Operations | ForEach-Object { [pscustomobject]@{ tur = $_.Kind; yol = $_.Path; kaynak = $_.From; sha256 = $_.Hash; eskiSha256 = $_.OldHash } })
    }
    $path = Join-Path $BackupDirectory 'gecis.json'
    Write-FileInOneStep $path $utf8.GetBytes((ConvertTo-Json -InputObject $log -Depth 5)) (Test-Path -LiteralPath $path)
}

function Get-MigrationLog {
    # Geri alınmamış son geçişin günlüğü; yoksa $null.
    param([string]$Root)
    $backupRoot = Get-PackagePath $Root '.ai-sablon/yedek'
    if (-not (Test-Path -LiteralPath $backupRoot -PathType Container)) { return $null }
    foreach ($directory in @(Get-ChildItem -LiteralPath $backupRoot -Directory | Sort-Object Name -Descending)) {
        $path = Join-Path $directory.FullName 'gecis.json'
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        Assert-UnredirectedPath $path
        try { $log = $utf8.GetString([IO.File]::ReadAllBytes($path)) | ConvertFrom-Json } catch { throw ('Geçiş günlüğü okunamadı: ' + $path) }
        if ($log.schemaVersion -ne 1 -or $log.durum -notin @('basladi', 'tamam', 'geri-alindi')) { throw ('Geçiş günlüğü geçersiz: ' + $path) }
        if ($log.durum -eq 'geri-alindi') { continue }
        $operations = @($log.islemler | ForEach-Object {
            if ($_.tur -notin @('yaz', 'klasor', 'tasi', 'degistir') -or ($_.tur -ne 'klasor' -and $_.sha256 -cnotmatch '^[0-9a-f]{64}$')) { throw ('Geçiş günlüğü geçersiz: ' + $path) }
            [pscustomobject]@{ Kind = $_.tur; Path = $_.yol; From = $_.kaynak; Hash = $_.sha256; OldHash = $_.eskiSha256 }
        })
        return [pscustomobject]@{ Directory = $directory.FullName; State = $log.durum; FromVersion = $log.eskiSurum; ToVersion = $log.yeniSurum; Operations = $operations }
    }
    return $null
}

function Get-UndoSteps {
    # Her işlemin yapılıp yapılmadığını dosyanın kendisinden okur. Geçişten sonra değişen dosya engeldir (Changed); geri
    # almayı ortasında durduracak salt okunur dosya ve dolu eski yer de baştan bulunur (Blocked).
    param([string]$Root, [string]$BackupDirectory, [object[]]$Operations)
    $steps = New-Object 'Collections.Generic.List[object]'
    $changed = New-Object 'Collections.Generic.List[string]'
    $blocked = New-Object 'Collections.Generic.List[string]'
    $logPath = Join-Path $BackupDirectory 'gecis.json'
    if ((Test-Path -LiteralPath $logPath) -and (Test-ReadOnlyFile $logPath)) { $blocked.Add('Salt okunur dosya: ' + $logPath) }
    for ($i = $Operations.Count - 1; $i -ge 0; $i--) {
        $operation = $Operations[$i]
        $path = Get-PackagePath $Root $operation.Path
        Assert-UnredirectedPath $path
        $current = Get-FileHashOrNull $path
        if ($operation.Kind -eq 'klasor') {
            if ($null -ne $current) { $blocked.Add('Klasör yerine dosya var: ' + $operation.Path) }
            elseif (-not (Test-Path -LiteralPath $path)) { $steps.Add($operation) }
        } elseif ($operation.Kind -eq 'tasi') {
            $fromPath = Get-PackagePath $Root $operation.From
            Assert-UnredirectedPath $fromPath
            $from = Get-FileHashOrNull $fromPath
            if ($null -eq $from -and $current -eq $operation.Hash) {
                $steps.Add($operation)
                if (Test-Path -LiteralPath $fromPath) { $blocked.Add('Dosyanın eski yerinde klasör var: ' + $operation.From) }
            } elseif (-not ($from -eq $operation.Hash -and $null -eq $current)) { $changed.Add($operation.From + ' / ' + $operation.Path) }
        } elseif ($operation.Kind -eq 'yaz') {
            if ($current -eq $operation.Hash) { $steps.Add($operation) } elseif ($null -ne $current) { $changed.Add($operation.Path) }
        } else {
            if ($current -eq $operation.Hash) {
                if ((Get-FileHashOrNull (Get-PackagePath $BackupDirectory $operation.Path)) -ne $operation.OldHash) { $changed.Add($operation.Path + ' (yedeği yok veya bozuk)') } else { $steps.Add($operation) }
            } elseif ($current -ne $operation.OldHash) { $changed.Add($operation.Path) }
        }
    }
    foreach ($operation in $steps) {
        if ($operation.Kind -in 'yaz', 'degistir') {
            if (Test-ReadOnlyFile (Get-PackagePath $Root $operation.Path)) { $blocked.Add('Salt okunur dosya: ' + $operation.Path) }
            continue
        }
        $target = $operation.Path
        if ($operation.Kind -eq 'tasi') { $target = $operation.From }
        $parent = Get-BlockingParent $Root (Get-PackagePath $Root $target)
        if ($null -eq $parent) { continue }
        $block = 'Klasör yerine dosya var: ' + $parent.Substring($Root.Length + 1).Replace('\', '/')
        if (-not $blocked.Contains($block)) { $blocked.Add($block) }
    }
    return [pscustomobject]@{ Steps = $steps; Changed = $changed; Blocked = $blocked }
}

function Undo-Migration {
    # $undoneSteps kaç işlemin geri alındığını tutar; yarıda kalan geri almanın iletisi bunu söyler.
    param([string]$Root, [string]$BackupDirectory, [object[]]$Operations)
    $script:undoneSteps = 0
    $undo = Get-UndoSteps $Root $BackupDirectory $Operations
    if ($undo.Changed.Count -gt 0) { throw ('Geçişten sonra değişen dosyalar var; üzerlerine yazmamak için hiçbir şey geri alınmadı:' + [Environment]::NewLine + ($undo.Changed -join [Environment]::NewLine)) }
    if ($undo.Blocked.Count -gt 0) { throw ('Geri almayı yarıda bırakacak engeller var; hiçbir şey geri alınmadı:' + [Environment]::NewLine + ($undo.Blocked -join [Environment]::NewLine)) }
    foreach ($operation in $undo.Steps) {
        $path = Get-PackagePath $Root $operation.Path
        Assert-UnredirectedPath $path
        if ($operation.Kind -eq 'yaz') { [IO.File]::Delete($path) }
        elseif ($operation.Kind -eq 'klasor') { New-InstallDirectory $path }
        elseif ($operation.Kind -eq 'tasi') {
            $from = Get-PackagePath $Root $operation.From
            New-InstallDirectory ([IO.Path]::GetDirectoryName($from))
            [IO.File]::Move($path, $from)
        } else { Write-FileInOneStep $path ([IO.File]::ReadAllBytes((Get-PackagePath $BackupDirectory $operation.Path))) $true }
        $script:undoneSteps++
        if ($operation.Kind -in 'yaz', 'tasi') { Remove-EmptyParents $Root $path }
    }
    # Tam yazma anında kesildiyse yan dosya veya boş klasör kalmış olabilir.
    foreach ($operation in $Operations) {
        $path = Get-PackagePath $Root $operation.Path
        $directory = [IO.Path]::GetDirectoryName($path)
        if (Test-Path -LiteralPath $directory -PathType Container) {
            foreach ($file in [IO.Directory]::GetFiles($directory)) {
                if ($file.StartsWith($path + '.gecis-') -and $file.Substring($path.Length) -cmatch '^\.gecis-[0-9a-f]{8}$') { [IO.File]::Delete($file) }
            }
            Remove-EmptyParents $Root $path
        }
    }
}

function Invoke-Migration {
    # Sıra: yedekler, günlük, yeni dosyalar, boş klasörler, taşımalar, değişiklikler, en son kurulum kaydı. Hata olursa hepsi geri alınır.
    param([string]$Root, [string]$BackupDirectory, [string]$FromVersion, [string]$ToVersion, [object[]]$Operations)
    $record = '.ai-sablon/kurulum.json'
    $sorted = @(foreach ($kind in 'yaz', 'klasor', 'tasi', 'degistir') { $Operations | Where-Object { $_.Kind -eq $kind -and $_.Path -ne $record } }) + @($Operations | Where-Object { $_.Path -eq $record })
    foreach ($operation in $sorted) {
        if ($operation.Kind -ne 'degistir') { continue }
        [byte[]]$original = [IO.File]::ReadAllBytes((Get-PackagePath $Root $operation.Path))
        if ((Get-BytesHash $original) -ne $operation.OldHash) { throw ('Dosya planlamadan sonra değişmiş, hiçbir şey yazılmadı: ' + $operation.Path) }
        Write-NewFile (Get-PackagePath $BackupDirectory $operation.Path) $original
    }
    Save-MigrationLog $BackupDirectory 'basladi' $FromVersion $ToVersion $sorted
    try {
        foreach ($operation in $sorted) {
            $path = Get-PackagePath $Root $operation.Path
            if ($operation.Kind -eq 'yaz') { Write-FileInOneStep $path $operation.Bytes $false; continue }
            if ($operation.Kind -eq 'degistir') {
                if ((Get-FileHashOrNull $path) -ne $operation.OldHash) { throw ('Dosya planlamadan sonra değişmiş: ' + $operation.Path) }
                Write-FileInOneStep $path $operation.Bytes $true
                continue
            }
            if ($operation.Kind -eq 'klasor') {
                # Dolu klasör silinmez; Delete hata verir ve geçiş geri alınır.
                Assert-UnredirectedPath $path
                [IO.Directory]::Delete($path, $false)
                Remove-EmptyParents $Root $path
                continue
            }
            $from = Get-PackagePath $Root $operation.From
            if ((Get-FileHashOrNull $from) -ne $operation.Hash) { throw ('Dosya planlamadan sonra değişmiş: ' + $operation.From) }
            Assert-UnredirectedPath $from
            New-InstallDirectory ([IO.Path]::GetDirectoryName($path))
            Assert-UnredirectedPath $path
            [IO.File]::Move($from, $path)
            Remove-EmptyParents $Root $from
        }
        $left = Get-UndoSteps $Root $BackupDirectory $sorted
        if ($left.Steps.Count -ne $sorted.Count) { throw 'Yazma sonrası denetim tutmadı.' }
        Save-MigrationLog $BackupDirectory 'tamam' $FromVersion $ToVersion $sorted
    } catch {
        $reason = $_.Exception.Message
        $script:stateReported = $true
        try {
            Undo-Migration $Root $BackupDirectory $sorted
            Save-MigrationLog $BackupDirectory 'geri-alindi' $FromVersion $ToVersion $sorted
        } catch { throw ('Geçiş yarıda kaldı ve geri alma bitmedi (' + $undoneSteps + ' işlem geri alındı): ' + $reason + [Environment]::NewLine + $_.Exception.Message + [Environment]::NewLine + 'Yedekler ve günlük .ai-sablon/yedek altında. Engeli kaldırıp şunu çalıştır: ' + $undoCommand) }
        throw ('Geçiş yapılamadı, proje eski hâline döndürüldü: ' + $reason)
    }
}
