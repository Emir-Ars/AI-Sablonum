[CmdletBinding()]
param(
    [switch]$KeepTemp
)

# Kurucu (kur.ps1) ve güncelleyici (guncelle.ps1) için duman testi. Ek modül gerektirmez (Pester yok), Windows PowerShell 5.1 ile çalışır.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$utf8NoBom = New-Object Text.UTF8Encoding($false)
$repoRoot = Split-Path -Parent $PSScriptRoot
$kurPath = Join-Path $repoRoot 'kur.ps1'
$tempBase = [IO.Path]::GetFullPath($env:TEMP)
$runRoot = Join-Path $tempBase ('ai-sablon-smoke-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
$counts = @{ pass = 0; fail = 0; skip = 0 }
$cleanupJunctions = New-Object 'Collections.Generic.List[string]'
$cleanupLocked = New-Object 'Collections.Generic.List[string]'

# --- Yardımcılar ---

function Get-FileSha {
    param([string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Invoke-ChildScript {
    # Betiği ayrı bir powershell.exe sürecinde çalıştırır; çıkış kodu, stdout ve stderr döner.
    param([string]$ScriptPath, [string[]]$ScriptArguments)
    $outFile = Join-Path $runRoot ('cikti-' + [Guid]::NewGuid().ToString('N') + '.out')
    $errFile = Join-Path $runRoot ('cikti-' + [Guid]::NewGuid().ToString('N') + '.err')
    $argumentList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $ScriptPath + '"'))
    foreach ($argument in $ScriptArguments) {
        if ($argument.StartsWith('-')) { $argumentList += $argument } else { $argumentList += ('"' + $argument + '"') }
    }
    $process = Start-Process -FilePath 'powershell.exe' -ArgumentList $argumentList -Wait -PassThru -NoNewWindow -RedirectStandardOutput $outFile -RedirectStandardError $errFile
    $stdout = [IO.File]::ReadAllText($outFile, $utf8NoBom)
    $stderr = [IO.File]::ReadAllText($errFile, $utf8NoBom)
    return [pscustomobject]@{ Code = $process.ExitCode; Out = $stdout; Err = $stderr }
}

function Invoke-Kur {
    param([string]$Target, [string]$Script = $kurPath)
    return Invoke-ChildScript $Script @('-TargetDirectory', $Target)
}

function Get-Snapshot {
    # Klasördeki her dosya için hash, boyut ve son yazma zamanı.
    param([string]$Directory)
    $map = @{}
    if (-not (Test-Path -LiteralPath $Directory)) { return $map }
    $prefix = $Directory.TrimEnd('\') + '\'
    foreach ($file in Get-ChildItem -LiteralPath $Directory -Recurse -File -Force) {
        $relative = $file.FullName.Substring($prefix.Length)
        $map[$relative] = '{0}|{1}|{2}' -f (Get-FileSha $file.FullName), $file.Length, $file.LastWriteTimeUtc.Ticks
    }
    return $map
}

function Compare-Snapshot {
    # Fark yoksa $null, varsa kısa açıklama döner.
    param($Before, $After)
    foreach ($key in $Before.Keys) {
        if (-not $After.ContainsKey($key)) { return ('Dosya kaybolmuş: ' + $key) }
        if ($After[$key] -ne $Before[$key]) { return ('Dosya değişmiş: ' + $key) }
    }
    foreach ($key in $After.Keys) { if (-not $Before.ContainsKey($key)) { return ('Yeni dosya oluşmuş: ' + $key) } }
    return $null
}

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
}

function Skip-Scenario {
    param([string]$Reason)
    throw ('ATLANDI: ' + $Reason)
}

function Invoke-Scenario {
    param([string]$Name, [scriptblock]$Body)
    try {
        & $Body
        Write-Output ('GEÇTİ: ' + $Name)
        $counts.pass++
    } catch {
        $message = $_.Exception.Message
        if ($message.StartsWith('ATLANDI: ')) {
            Write-Output ('ATLANDI: ' + $Name + ' -> ' + $message.Substring(9))
            $counts.skip++
        } else {
            Write-Output ('KALDI: ' + $Name + ' -> ' + $message)
            $counts.fail++
        }
    }
}

function New-PackageCopy {
    # Kaynak paketin kurulumda kullanılan kısmının geçici kopyası ("eski sürüm" ve bozuk paket senaryoları için).
    param([string]$Destination)
    New-Item -ItemType Directory -Force -Path $Destination | Out-Null
    foreach ($name in @('kur.ps1', 'surum.json')) { Copy-Item -LiteralPath (Join-Path $repoRoot $name) -Destination $Destination }
    foreach ($name in @('genel', 'sablon')) { Copy-Item -LiteralPath (Join-Path $repoRoot $name) -Destination $Destination -Recurse }
    if (Test-Path -LiteralPath (Join-Path $repoRoot 'guncelle.ps1')) { Copy-Item -LiteralPath (Join-Path $repoRoot 'guncelle.ps1') -Destination $Destination }
}

function Write-TextNoBom {
    param([string]$Path, [string]$Text)
    [IO.File]::WriteAllText($Path, $Text, $utf8NoBom)
}


function Invoke-TestGit {
    # Yalnız testin geçici klasöründe çalışır; kullanıcının Git kimliği, imza ve kanca ayarları kullanılmaz.
    param([string]$Directory, [string[]]$GitArguments)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = @(& git -C $Directory -c user.name=smoke -c user.email=smoke@example.invalid -c commit.gpgsign=false -c core.autocrlf=false -c core.hooksPath=.git/kancasiz @GitArguments 2>&1)
        if ($LASTEXITCODE -ne 0) { throw ('git ' + ($GitArguments -join ' ') + ' başarısız: ' + ($output -join ' ')) }
        return $output
    } finally { $ErrorActionPreference = $previous }
}

function Get-TextLfHash {
    # Beklenen hash metin üzerinden hesaplanır; üretimdeki bayt döngüsünü kopyalamaz.
    param([string]$Text)
    $hasher = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($hasher.ComputeHash($utf8NoBom.GetBytes($Text.Replace("`r`n", "`n"))))).Replace('-', '').ToLowerInvariant() }
    finally { $hasher.Dispose() }
}

function Read-AgentsParts {
    param([string]$Path)
    $text = [IO.File]::ReadAllText($Path, $utf8NoBom)
    $markers = [regex]::Matches($text, '(?m)^## Projeye özel kurallar\r?$')
    Assert-True ($markers.Count -eq 1) 'Test verisinde tek özel bölüm başlığı olmalı.'
    return [pscustomobject]@{
        Common = $text.Substring(0, $markers[0].Index)
        TailBase64 = [Convert]::ToBase64String($utf8NoBom.GetBytes($text.Substring($markers[0].Index)))
    }
}

function Set-PackageMarkdownLineEndings {
    param([string]$Directory, [string]$LineEnding)
    foreach ($file in Get-ChildItem -LiteralPath $Directory -Recurse -File -Filter '*.md') {
        $text = [IO.File]::ReadAllText($file.FullName, $utf8NoBom).Replace("`r`n", "`n")
        Write-TextNoBom $file.FullName ($text.Replace("`n", $LineEnding))
    }
}

$versionInfo = [IO.File]::ReadAllText((Join-Path $repoRoot 'surum.json'), $utf8NoBom) | ConvertFrom-Json

try {
    New-Item -ItemType Directory -Force -Path $runRoot | Out-Null
    Write-Output ('Geçici kök: ' + $runRoot)

    # --- Senaryo 1-3: temiz kurulum (üçü aynı hedefi paylaşır) ---
    $cleanTarget = Join-Path $runRoot 's1-temiz'
    $cleanResult = $null

    Invoke-Scenario '1 Temiz kurulum' {
        $script:cleanResult = Invoke-Kur $cleanTarget
        Assert-True ($cleanResult.Code -eq 0) ('Çıkış kodu 0 değil: ' + $cleanResult.Code + ' / ' + $cleanResult.Err)
        $expected = @($versionInfo.copyFiles | ForEach-Object { $_.target }) + @($versionInfo.generatedFiles)
        foreach ($relative in $expected) {
            Assert-True (Test-Path -LiteralPath (Join-Path $cleanTarget $relative) -PathType Leaf) ('Eksik dosya: ' + $relative)
        }
        $actualCount = @(Get-ChildItem -LiteralPath $cleanTarget -Recurse -File -Force).Count
        Assert-True ($cleanResult.Out -match 'dosya sayısı: (\d+)') 'Çıktıda dosya sayısı yok.'
        Assert-True ([int]$Matches[1] -eq $actualCount) ('Çıktıdaki dosya sayısı ' + $Matches[1] + ', gerçek ' + $actualCount)
    }

    Invoke-Scenario '2 Hash bütünlüğü' {
        Assert-True ($null -ne $cleanResult -and $cleanResult.Code -eq 0) 'Senaryo 1 başarısız; hash kontrolü yapılamaz.'
        foreach ($copy in $versionInfo.copyFiles) {
            $sourceHash = Get-FileSha (Join-Path $repoRoot ($copy.source.Replace('/', '\')))
            $targetHash = Get-FileSha (Join-Path $cleanTarget ($copy.target.Replace('/', '\')))
            Assert-True ($sourceHash -eq $targetHash) ('Hash farklı: ' + $copy.target)
        }
        $record = [IO.File]::ReadAllText((Join-Path $cleanTarget '.ai-sablon\kurulum.json'), $utf8NoBom) | ConvertFrom-Json
        $expectedCount = @($versionInfo.copyFiles).Count + 2
        Assert-True (@($record.installedFiles).Count -eq $expectedCount) ('installedFiles sayısı ' + @($record.installedFiles).Count + ', beklenen ' + $expectedCount)
        foreach ($entry in $record.installedFiles) {
            $installedPath = Join-Path $cleanTarget ($entry.path.Replace('/', '\'))
            $actual = Get-FileSha $installedPath
            Assert-True ($actual -eq $entry.sha256) ('Kayıtlı hash gerçek dosyadan farklı: ' + $entry.path)
            Assert-True ($null -ne $entry.PSObject.Properties['lfSha256'] -and $entry.lfSha256 -cmatch '^[0-9a-f]{64}$') ('Kayıtlı lfSha256 geçersiz veya eksik: ' + $entry.path)
            if ($entry.path.EndsWith('.md')) {
                $expectedLf = Get-TextLfHash ([IO.File]::ReadAllText($installedPath, $utf8NoBom))
                Assert-True ($entry.lfSha256 -eq $expectedLf) ('Kayıtlı lfSha256 gerçek LF hash ile farklı: ' + $entry.path)
            }
        }
        $parts = Read-AgentsParts (Join-Path $cleanTarget 'AGENTS.md')
        Assert-True ($null -ne $record.PSObject.Properties['agentsCommonLfSha256']) 'Temiz kurulumda LF hash alanı yok.'
        Assert-True ($record.agentsCommonLfSha256 -eq (Get-TextLfHash $parts.Common)) 'Temiz kurulumdaki ortak LF hash yanlış.'
        Assert-True ($null -eq $record.PSObject.Properties['agentsCommonSha256']) 'Temiz kurulumda eski bayt hash alanı var.'
    }

    Invoke-Scenario '3 Encoding (BOM)' {
        Assert-True ($null -ne $cleanResult -and $cleanResult.Code -eq 0) 'Senaryo 1 başarısız; encoding kontrolü yapılamaz.'
        foreach ($file in Get-ChildItem -LiteralPath $cleanTarget -Recurse -File -Force | Where-Object { $_.Extension -in @('.md', '.json') }) {
            $bytes = [IO.File]::ReadAllBytes($file.FullName)
            Assert-True (-not ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191)) ('Kurulu metin dosyasında BOM var: ' + $file.Name)
        }
        foreach ($repoNoBom in @('AGENTS.md', 'CLAUDE.md', 'GEMINI.md', 'surum.json')) {
            $bytes = [IO.File]::ReadAllBytes((Join-Path $repoRoot $repoNoBom))
            Assert-True (-not ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191)) ('Depo dosyasında BOM var: ' + $repoNoBom)
        }
        foreach ($psRel in @('kur.ps1', 'guncelle.ps1', 'tests\kur-smoke.ps1', 'tests\bilinen-hashler.ps1', 'sablon\docs\kurallar\betikler\sablon-kontrol.ps1', 'sablon\docs\kurallar\betikler\arsivle.ps1')) {
            $psBytes = [IO.File]::ReadAllBytes((Join-Path $repoRoot $psRel))
            Assert-True ($psBytes.Length -ge 3 -and $psBytes[0] -eq 239 -and $psBytes[1] -eq 187 -and $psBytes[2] -eq 191) ($psRel + ' BOM''lu değil.')
        }
        foreach ($installedPs in Get-ChildItem -LiteralPath $cleanTarget -Recurse -File -Filter '*.ps1') {
            $psBytes = [IO.File]::ReadAllBytes($installedPs.FullName)
            Assert-True ($psBytes.Length -ge 3 -and $psBytes[0] -eq 239 -and $psBytes[1] -eq 187 -and $psBytes[2] -eq 191) ('Kurulu betik BOM''lu değil: ' + $installedPs.Name)
        }
    }

    Invoke-Scenario 'R1 Kurulu belgelerdeki yerel bağlantılar ve rehber yolları hedefte var' {
        Assert-True ($null -ne $cleanResult -and $cleanResult.Code -eq 0) 'Senaryo 1 başarısız; bağlantı kontrolü yapılamaz.'
        $broken = New-Object 'Collections.Generic.List[string]'
        $linkCount = 0
        $guideCount = 0
        foreach ($file in Get-ChildItem -LiteralPath $cleanTarget -Recurse -File -Filter '*.md') {
            $relativeFile = $file.FullName.Substring($cleanTarget.Length + 1)
            $text = [IO.File]::ReadAllText($file.FullName, $utf8NoBom)
            # Kod blokları ve satır içi kod örnek içerir; bağlantı sayılmaz.
            $prose = [regex]::Replace($text, '(?s)```.*?```', '')
            $prose = [regex]::Replace($prose, '`[^`\r\n]*`', '')
            foreach ($match in [regex]::Matches($prose, '\]\(([^)\s]+)\)')) {
                $link = $match.Groups[1].Value
                if ($link -match '^(?i:https?:|mailto:|#)') { continue }
                $linkCount++
                $pathPart = [Uri]::UnescapeDataString($link.Split('#')[0]).Replace('/', '\')
                $resolved = [IO.Path]::GetFullPath((Join-Path $file.DirectoryName $pathPart))
                if (-not (Test-Path -LiteralPath $resolved)) { $broken.Add($relativeFile + ' -> ' + $link) }
            }
            # Kurallarda adı geçen rehberler ve betikler hedefe gerçekten kurulmuş olmalı.
            foreach ($match in [regex]::Matches($text, '`(docs/kurallar/[A-Za-z_/-]*[A-Z][A-Z_]*\.md)`')) {
                $guideCount++
                if (-not (Test-Path -LiteralPath (Join-Path $cleanTarget $match.Groups[1].Value.Replace('/', '\')) -PathType Leaf)) { $broken.Add($relativeFile + ' -> ' + $match.Groups[1].Value) }
            }
            foreach ($match in [regex]::Matches($text, '(docs/kurallar/betikler/[a-z0-9-]+\.ps1)')) {
                $guideCount++
                if (-not (Test-Path -LiteralPath (Join-Path $cleanTarget $match.Groups[1].Value.Replace('/', '\')) -PathType Leaf)) { $broken.Add($relativeFile + ' -> ' + $match.Groups[1].Value) }
            }
        }
        Assert-True ($linkCount -gt 0 -and $guideCount -gt 0) ('Denetlenecek bağlantı veya rehber yolu bulunamadı: ' + $linkCount + '/' + $guideCount)
        Assert-True ($broken.Count -eq 0) ('Kırık bağlantı: ' + ($broken -join '; '))
    }

    Invoke-Scenario 'R2 Depo rehberleri olmadan aynı ajan dosyaları kurulur' {
        Assert-True ($null -ne $cleanResult -and $cleanResult.Code -eq 0) 'Karşılaştırma için temiz kurulum gerekli.'
        $package = Join-Path $runRoot 'r2-paket'
        $target = Join-Path $runRoot 'r2-hedef'
        New-PackageCopy $package
        $result = Invoke-Kur $target (Join-Path $package 'kur.ps1')
        Assert-True ($result.Code -eq 0) ('Paket kopyasından kurulum başarısız: ' + $result.Err)
        $rulesHash = Get-FileSha (Join-Path $repoRoot 'genel\KURALLAR.md')
        Assert-True ((Get-FileSha (Join-Path $target 'AGENTS.md')) -eq $rulesHash) 'Kurulu AGENTS.md dağıtılan ortak kurallarla eşleşmiyor.'
        foreach ($name in @('AGENTS.md', 'CLAUDE.md', 'GEMINI.md')) {
            Assert-True ((Get-FileSha (Join-Path $target $name)) -eq (Get-FileSha (Join-Path $cleanTarget $name))) ('Depo rehberleri kurulan dosyayı etkiliyor: ' + $name)
        }
    }

    Invoke-Scenario 'R3 kur.ps1 ve guncelle.ps1 koruma listeleri ve giriş dosyaları uyumlu' {
        Assert-True ($null -ne $cleanResult -and $cleanResult.Code -eq 0) 'Karşılaştırma için temiz kurulum gerekli.'
        $kurSrc = [IO.File]::ReadAllText($kurPath, $utf8NoBom)
        $guncelleSrc = [IO.File]::ReadAllText((Join-Path $repoRoot 'guncelle.ps1'), $utf8NoBom)
        foreach ($varPattern in @('(?m)^\s*\$protectedRoots\s*=\s*(.+?)\r?$', '(?m)^\s*\$blockedTargetPrefixes\s*=\s*(.+?)\r?$', '(?m)^\s*\$expectedGenerated\s*=\s*(.+?)\r?$', '(?m)^\s*\$claudeText\s*=\s*(.+?)\r?$', '(?m)^\s*\$geminiText\s*=\s*(.+?)\r?$')) {
            $km = [regex]::Match($kurSrc, $varPattern)
            $gm = [regex]::Match($guncelleSrc, $varPattern)
            Assert-True ($km.Success -and $gm.Success) ('Parite deseni bulunamadı: ' + $varPattern)
            Assert-True ($km.Groups[1].Value.Trim() -ceq $gm.Groups[1].Value.Trim()) ('kur.ps1 ve guncelle.ps1 farklı: ' + $varPattern)
        }
    }

    Invoke-Scenario 'R4 Dağıtılan kurallarda kaçış kapısı korumaları duruyor' {
        # Bir koruma bilerek kaldırılırsa çapa aynı değişiklikte güncellenir; sessiz düşüş testte kırmızı olur.
        $anchors = @(
            @{ File = 'genel\KURALLAR.md'; Text = @('**Kapsam = sonuç, dosya listesi değil:**', 'dipnota bırakılmaz', 'Testi/kontrolü kapatmak', 'yer tutucu (TODO, boş gövde)', 'uygulamanın kopyasından değil') },
            # Yetki: başlatılan iş bitirilir, ama başlatma ve ana dal kullanıcıda kalır.
            @{ File = 'genel\KURALLAR.md'; Text = @('plan, plan onayı ve durum notu uygulama izni değildir', 'Bunlar için yeniden izin istenmez', 'birleştirme onayı sonraki adıma başlama izni değildir', '**Önce sorulur:** ana dala (`main`/`master`) commit ve push, her birleştirme, dal silme ve yıkıcı komutlar') },
            # v0.4.0 sadeleştirmesinde düşüp v0.5.0'da geri gelen korumalar.
            @{ File = 'genel\KURALLAR.md'; Text = @('çözüm uydurma', 'kullanıcı kararı gibi yazılmaz', 'eskimişse uygulamadan önce bildir', 'silmeden önce dosya, fonksiyon veya ayarın adını projede ara', 'dosyaları sorumluluklarına göre düzenle', 'Bağlamda duran güncel dosya yeniden okunmaz', 'Teknik terim ilk geçtiğinde') },
            @{ File = 'genel\KURALLAR.md'; Text = @('**Karar dizini süzülür:**', 'konusu boş satırları oku', '**Önce harita:**') },
            @{ File = 'sablon\docs\kurallar\PLANLAMA.md'; Text = @('**Taslak sınaması:**', '**Emsal taraması:**', '*Karar gerekli:*', '**Kapsam dışı bırakılanlar:**', 'özetlenmez veya kısaltılmaz') },
            @{ File = 'sablon\docs\kurallar\PLANLAMA.md'; Text = @('**Sınanan eski karar ve kod:**', '**Varsayımlar:**', 'doğrulanabilen şey varsayım olarak yazılmaz', '**Nitelikler:**', '*Hız:*', '*Hata kaydı:*', '*Geri dönüş:*', '*Eski veri:*', '*Kullanım kolaylığı:*', 'aşamanın ilk alt adımı olur', 'yalnız belge kaydını yetkilendirir') },
            @{ File = 'sablon\docs\kurallar\INCELEME.md'; Text = @('**Eşlik/emsal denetimi:**') },
            @{ File = 'sablon\docs\kurallar\GIT.md'; Text = @('## Ne zaman sorulur', 'commit veya push onayı birleştirme onayı değildir', 'birleştirme onayı dal silme onayı değildir', 'Canlı yayını (deploy) başlatan push') },
            @{ File = 'sablon\docs\kurallar\sablonlar\TASARIM.md'; Text = @('- Kapsam taraması:', 'tahmin yürütmeden', '- Sınanan eski karar/kod:', '- Varsayımlar:', '## Nitelikler') },
            @{ File = 'sablon\docs\kurallar\sablonlar\GUNLUK.md'; Text = @('- İnceleme:', 'kapanış kontrolü') },
            @{ File = 'sablon\docs\KARARLAR.md'; Text = @('| No | Başlık | Kapsam | Durum | Tam metin | Konu |', '- **Konu:**', 'atlanmaz') },
            @{ File = 'sablon\docs\ACIK_KONULAR.md'; Text = @('Planlama veya uygulama sırasında', 'kullanıcıya sunulur; seçtikleri') }
        )
        foreach ($a in $anchors) {
            $text = [IO.File]::ReadAllText((Join-Path $repoRoot $a.File), $utf8NoBom)
            foreach ($s in $a.Text) { Assert-True ($text.Contains($s)) ($a.File + ' içinde koruma çapası yok: ' + $s) }
        }
    }

    Invoke-Scenario '4 Tekrar kurulum' {
        Assert-True ($null -ne $cleanResult -and $cleanResult.Code -eq 0) 'Senaryo 1 başarısız; tekrar kurulum denenemez.'
        $before = Get-Snapshot $cleanTarget
        $second = Invoke-Kur $cleanTarget
        Assert-True ($second.Code -eq 1) ('İkinci kurulum çıkış kodu 1 değil: ' + $second.Code)
        $difference = Compare-Snapshot $before (Get-Snapshot $cleanTarget)
        Assert-True ($null -eq $difference) $difference
    }

    Invoke-Scenario '5 Çakışma' {
        $target = Join-Path $runRoot 's5-cakisma'
        New-Item -ItemType Directory -Force -Path $target | Out-Null
        $original = 'rastgele icerik ' + [Guid]::NewGuid().ToString('N')
        Write-TextNoBom (Join-Path $target 'AGENTS.md') $original
        $result = Invoke-Kur $target
        Assert-True ($result.Code -eq 1) ('Çıkış kodu 1 değil: ' + $result.Code)
        Assert-True ($result.Err -match 'hiçbir dosya yazılmadı') 'Hata iletisinde "hiçbir dosya yazılmadı" yok.'
        Assert-True ([IO.File]::ReadAllText((Join-Path $target 'AGENTS.md'), $utf8NoBom) -eq $original) 'AGENTS.md içeriği değişmiş.'
        Assert-True (@(Get-ChildItem -LiteralPath $target -Recurse -Force).Count -eq 1) 'Hedefte başka dosya veya klasör oluşmuş.'
    }

    Invoke-Scenario '6 Mevcut proje dosyası' {
        $target = Join-Path $runRoot 's6-proje'
        New-Item -ItemType Directory -Force -Path (Join-Path $target 'src') | Out-Null
        $original = 'uygulama dosyasi ' + [Guid]::NewGuid().ToString('N')
        Write-TextNoBom (Join-Path $target 'src\app.txt') $original
        $result = Invoke-Kur $target
        Assert-True ($result.Code -eq 0) ('Çıkış kodu 0 değil: ' + $result.Code + ' / ' + $result.Err)
        Assert-True ([IO.File]::ReadAllText((Join-Path $target 'src\app.txt'), $utf8NoBom) -eq $original) 'app.txt değişmiş.'
    }

    Invoke-Scenario '7a Yol güvenliği: junction hedef' {
        $real = Join-Path $runRoot 's7-gercek'
        $junction = Join-Path $runRoot 's7-junction'
        New-Item -ItemType Directory -Force -Path $real | Out-Null
        try { New-Item -ItemType Junction -Path $junction -Target $real | Out-Null }
        catch { Skip-Scenario ('Junction oluşturulamadı: ' + $_.Exception.Message) }
        $cleanupJunctions.Add($junction)
        $result = Invoke-Kur $junction
        Assert-True ($result.Code -eq 1) ('Çıkış kodu 1 değil: ' + $result.Code)
        Assert-True (@(Get-ChildItem -LiteralPath $real -Force).Count -eq 0) 'Junction''ın gösterdiği klasöre dosya yazılmış.'
    }

    Invoke-Scenario '7b Yol güvenliği: kullanıcı ev klasörü' {
        $homeDir = [Environment]::GetFolderPath('UserProfile')
        $agentsPath = Join-Path $homeDir 'AGENTS.md'
        $docsPath = Join-Path $homeDir 'docs'
        if ((Test-Path -LiteralPath $agentsPath) -or (Test-Path -LiteralPath $docsPath)) { Skip-Scenario 'Ev klasöründe zaten AGENTS.md veya docs var.' }
        $result = Invoke-Kur $homeDir
        Assert-True ($result.Code -eq 1) ('Çıkış kodu 1 değil: ' + $result.Code)
        # Paket ev klasörünün içindeyse kur.ps1 önce "iç içe" kontrolünde durur; iki ileti de doğru reddin kanıtıdır.
        Assert-True ($result.Err -match 'ev klasörüne|iç içe') 'Hata iletisinde ev klasörü veya iç içe hedef uyarısı yok.'
        Assert-True (-not (Test-Path -LiteralPath $agentsPath) -and -not (Test-Path -LiteralPath $docsPath)) 'Ev klasöründe AGENTS.md veya docs oluşmuş.'
    }

    Invoke-Scenario '7c Yol güvenliği: global .gemini dizini' {
        $geminiSub = Join-Path ([Environment]::GetFolderPath('UserProfile')) '.gemini\ai-sablon-smoke-deneme'
        $result = Invoke-Kur $geminiSub
        Assert-True ($result.Code -eq 1) ('Çıkış kodu 1 değil: ' + $result.Code)
        Assert-True ($result.Err -match 'Global yapay zekâ dizinine') 'Global dizin hata iletisi yok.'
        Assert-True (-not (Test-Path -LiteralPath $geminiSub)) 'Global .gemini altında klasör oluşmuş.'
    }

    Invoke-Scenario '8 Orta aşamada hata' {
        $package = Join-Path $runRoot 's8-paket'
        New-PackageCopy $package
        $json = [IO.File]::ReadAllText((Join-Path $package 'surum.json'), $utf8NoBom) | ConvertFrom-Json
        $json.copyFiles = @($json.copyFiles) + @([pscustomobject]@{ source = 'sablon/docs/YOL_HARITASI.md'; target = 'docs/kilitli/x.md' })
        Write-TextNoBom (Join-Path $package 'surum.json') ((ConvertTo-Json -InputObject $json -Depth 8) + "`n")
        $target = Join-Path $runRoot 's8-hedef'
        $locked = Join-Path $target 'docs\kilitli'
        New-Item -ItemType Directory -Force -Path $locked | Out-Null
        Write-TextNoBom (Join-Path $target 'keep.txt') 'onceden var'
        $null = & icacls.exe $locked '/deny' '*S-1-1-0:(WD,AD)'
        if ($LASTEXITCODE -ne 0) { Skip-Scenario ('ACL ayarlanamadı (icacls hata kodu ' + $LASTEXITCODE + ').') }
        $cleanupLocked.Add($locked)
        $probe = Join-Path $locked 'deneme.tmp'
        $writable = $true
        try { [IO.File]::WriteAllText($probe, 'x') } catch { $writable = $false }
        if ($writable) { Remove-Item -LiteralPath $probe -Force; Skip-Scenario 'ACL yazmayı engellemedi.' }
        $result = Invoke-Kur $target (Join-Path $package 'kur.ps1')
        Assert-True ($result.Code -eq 1) ('Çıkış kodu 1 değil: ' + $result.Code)
        Assert-True ($result.Err -match 'otomatik silme yapılmadı') 'Hata iletisinde "otomatik silme yapılmadı" yok.'
        Assert-True ($result.Err.Contains((Join-Path $target 'AGENTS.md'))) 'Oluşan dosyalar listesinde AGENTS.md yok.'
        Assert-True (Test-Path -LiteralPath (Join-Path $target 'keep.txt')) 'Önceden var olan dosya silinmiş.'
        Assert-True (Test-Path -LiteralPath (Join-Path $target 'AGENTS.md')) 'Yazılan dosya otomatik silinmiş.'
    }

    # --- Güncelleme senaryoları (guncelle.ps1) ---
    # "Eski sürüm": paket kopyasında sürüm düşürülür, genel/KURALLAR.md ortak kısmı ile iki şablon dosyası değiştirilir.
    $guncellePath = Join-Path $repoRoot 'guncelle.ps1'
    $oldPackage = Join-Path $runRoot 'u-eski-paket'
    New-PackageCopy $oldPackage
    $oldVersionText = [IO.File]::ReadAllText((Join-Path $oldPackage 'surum.json'), $utf8NoBom)
    Write-TextNoBom (Join-Path $oldPackage 'surum.json') ($oldVersionText -replace '"version":\s*"[^"]+"', '"version": "0.2.0"')
    $oldRules = [IO.File]::ReadAllText((Join-Path $oldPackage 'genel\KURALLAR.md'), $utf8NoBom)
    Write-TextNoBom (Join-Path $oldPackage 'genel\KURALLAR.md') ($oldRules.Replace('# Çalışma kuralları', '# Çalışma kuralları (eski sürüm)'))
    foreach ($name in @('YOL_HARITASI.md', 'PROJE.md')) {
        $oldFile = Join-Path $oldPackage ('sablon\docs\' + $name)
        Write-TextNoBom $oldFile ([IO.File]::ReadAllText($oldFile, $utf8NoBom) + "`neski satir`n")
    }
    $agentsMarker = '(?m)^## Projeye özel kurallar\r?$'

    function New-OldInstall {
        param([string]$Name)
        $target = Join-Path $runRoot $Name
        $result = Invoke-Kur $target (Join-Path $oldPackage 'kur.ps1')
        Assert-True ($result.Code -eq 0) ('Eski sürüm kurulumu başarısız: ' + $result.Err)
        return $target
    }

    function Invoke-Guncelle {
        param([string]$Target, [switch]$Apply, [string]$Script = $guncellePath)
        $arguments = @('-TargetDirectory', $Target)
        if ($Apply) { $arguments += '-Uygula' }
        return Invoke-ChildScript $Script $arguments
    }

    Invoke-Scenario 'U1 Güncelle: kuru çalıştırma hiçbir dosyayı değiştirmez' {
        $target = New-OldInstall 'u1'
        $before = Get-Snapshot $target
        $result = Invoke-Guncelle $target
        Assert-True ($result.Code -eq 0) ('Çıkış kodu 0 değil: ' + $result.Code + ' / ' + $result.Err)
        Assert-True ($result.Out -match 'Kuru çalıştırma') 'Kuru çalıştırma iletisi yok.'
        $difference = Compare-Snapshot $before (Get-Snapshot $target)
        Assert-True ($null -eq $difference) $difference
    }

    Invoke-Scenario 'U2 Güncelle: değiştirilmemiş güncellenir, kullanıcı değişikliği korunur ve raporlanır' {
        $target = New-OldInstall 'u2'
        $userText = "kullanici notu`n"
        $projePath = Join-Path $target 'docs\PROJE.md'
        Write-TextNoBom $projePath ([IO.File]::ReadAllText($projePath, $utf8NoBom) + $userText)
        $projeHash = Get-FileSha $projePath
        $result = Invoke-Guncelle $target -Apply
        Assert-True ($result.Code -eq 0) ('Çıkış kodu 0 değil: ' + $result.Code + ' / ' + $result.Err)
        $newSource = Get-FileSha (Join-Path $repoRoot 'sablon\docs\YOL_HARITASI.md')
        Assert-True ((Get-FileSha (Join-Path $target 'docs\YOL_HARITASI.md')) -eq $newSource) 'Değiştirilmemiş dosya güncellenmemiş.'
        Assert-True ((Get-FileSha $projePath) -eq $projeHash) 'Kullanıcının değiştirdiği dosya değişmiş.'
        Assert-True ($result.Out -match 'Kullanıcı değiştirmiş[\s\S]*docs/PROJE\.md') 'Kullanıcı değişikliği raporlanmamış.'
        $record = [IO.File]::ReadAllText((Join-Path $target '.ai-sablon\kurulum.json'), $utf8NoBom) | ConvertFrom-Json
        Assert-True ($record.templateVersion -eq $versionInfo.version) 'Kayıttaki sürüm güncellenmemiş.'
    }

    Invoke-Scenario 'U3 Güncelle: AGENTS.md ortak kısmı yenilenir, özel bölüm bayt bayt korunur' {
        $target = New-OldInstall 'u3'
        $agentsPath = Join-Path $target 'AGENTS.md'
        $original = [IO.File]::ReadAllText($agentsPath, $utf8NoBom)
        $userRule = "- Kullanıcının eklediği özel kural`r`n"
        Write-TextNoBom $agentsPath ($original + $userRule)
        $edited = [IO.File]::ReadAllText($agentsPath, $utf8NoBom)
        $tailBefore = $edited.Substring([regex]::Match($edited, $agentsMarker).Index)
        $result = Invoke-Guncelle $target -Apply
        Assert-True ($result.Code -eq 0) ('Çıkış kodu 0 değil: ' + $result.Code + ' / ' + $result.Err)
        $after = [IO.File]::ReadAllText($agentsPath, $utf8NoBom)
        $source = [IO.File]::ReadAllText((Join-Path $repoRoot 'genel\KURALLAR.md'), $utf8NoBom)
        $afterMarker = [regex]::Match($after, $agentsMarker).Index
        $sourceMarker = [regex]::Match($source, $agentsMarker).Index
        Assert-True ($after.Substring(0, $afterMarker) -ceq $source.Substring(0, $sourceMarker)) 'Ortak kısım yeni sürümle aynı değil.'
        Assert-True ($after.Substring($afterMarker) -ceq $tailBefore) 'Projeye özel bölüm değişmiş.'
        Assert-True (-not $after.Contains('(eski sürüm)')) 'Eski ortak kısım hâlâ duruyor.'
    }

    Invoke-Scenario 'U4 Güncelle: ortak hash alanları yok ve sürüm tanınmıyorsa ortak kısma dokunulmaz' {
        $target = New-OldInstall 'u4'
        $recordPath = Join-Path $target '.ai-sablon\kurulum.json'
        $record = [IO.File]::ReadAllText($recordPath, $utf8NoBom) | ConvertFrom-Json
        $record.PSObject.Properties.Remove('agentsCommonSha256')
        $record.PSObject.Properties.Remove('agentsCommonLfSha256')
        Write-TextNoBom $recordPath ((ConvertTo-Json -InputObject $record -Depth 8) + "`n")
        $agentsHash = Get-FileSha (Join-Path $target 'AGENTS.md')
        $result = Invoke-Guncelle $target -Apply
        Assert-True ($result.Code -eq 0) ('Çıkış kodu 0 değil: ' + $result.Code + ' / ' + $result.Err)
        Assert-True ((Get-FileSha (Join-Path $target 'AGENTS.md')) -eq $agentsHash) 'AGENTS.md değişmiş.'
        $manual = Join-Path $target '.ai-sablon\yeni-AGENTS-ortak.md'
        Assert-True (Test-Path -LiteralPath $manual) 'yeni-AGENTS-ortak.md yazılmamış.'
        $source = [IO.File]::ReadAllText((Join-Path $repoRoot 'genel\KURALLAR.md'), $utf8NoBom)
        $expectedCommon = $source.Substring(0, [regex]::Match($source, $agentsMarker).Index)
        Assert-True ([IO.File]::ReadAllText($manual, $utf8NoBom) -ceq $expectedCommon) 'yeni-AGENTS-ortak.md yeni ortak kısımla aynı değil.'
        Assert-True ((Get-FileSha (Join-Path $target 'docs\YOL_HARITASI.md')) -eq (Get-FileSha (Join-Path $repoRoot 'sablon\docs\YOL_HARITASI.md'))) 'Diğer dosyalar güncellenmemiş.'
    }

    Invoke-Scenario 'U5 Güncelle: yedekler eski hâli içerir, ikinci çalıştırma değişiklik yapmaz' {
        $target = New-OldInstall 'u5'
        $agentsPath = Join-Path $target 'AGENTS.md'
        Write-TextNoBom $agentsPath ([IO.File]::ReadAllText($agentsPath, $utf8NoBom) + "- ozel`n")
        $overwritten = @('AGENTS.md', 'docs\YOL_HARITASI.md', '.ai-sablon\kurulum.json')
        $oldHashes = @{}
        foreach ($relative in $overwritten) { $oldHashes[$relative] = Get-FileSha (Join-Path $target $relative) }
        $result = Invoke-Guncelle $target -Apply
        Assert-True ($result.Code -eq 0) ('Çıkış kodu 0 değil: ' + $result.Code + ' / ' + $result.Err)
        $backupDirs = @(Get-ChildItem -LiteralPath (Join-Path $target '.ai-sablon\yedek') -Directory)
        Assert-True ($backupDirs.Count -eq 1) 'Tek yedek klasörü bekleniyordu.'
        foreach ($relative in $overwritten) {
            $backupFile = Join-Path $backupDirs[0].FullName $relative
            Assert-True (Test-Path -LiteralPath $backupFile) ('Yedek yok: ' + $relative)
            Assert-True ((Get-FileSha $backupFile) -eq $oldHashes[$relative]) ('Yedek eski hâlle aynı değil: ' + $relative)
        }
        $before = Get-Snapshot $target
        $second = Invoke-Guncelle $target -Apply
        Assert-True ($second.Code -eq 0) ('İkinci çalıştırma çıkış kodu 0 değil: ' + $second.Code + ' / ' + $second.Err)
        $difference = Compare-Snapshot $before (Get-Snapshot $target)
        Assert-True ($null -eq $difference) ('İkinci çalıştırma dosya değiştirmiş: ' + $difference)
    }

    Invoke-Scenario 'U6 Güncelle: eski paketle geri sürüme düşürme reddedilir' {
        $target = Join-Path $runRoot 'u6'
        $install = Invoke-Kur $target
        Assert-True ($install.Code -eq 0) ('Kurulum başarısız: ' + $install.Err)
        $before = Get-Snapshot $target
        $result = Invoke-Guncelle $target -Apply -Script (Join-Path $oldPackage 'guncelle.ps1')
        Assert-True ($result.Code -eq 1) ('Çıkış kodu 1 değil: ' + $result.Code)
        $difference = Compare-Snapshot $before (Get-Snapshot $target)
        Assert-True ($null -eq $difference) $difference
    }

    Invoke-Scenario 'U7 Güncelle: kullanıcının sildiği dosya geri yazılmaz, kayıtsız hedef reddedilir' {
        $target = New-OldInstall 'u7'
        Remove-Item -LiteralPath (Join-Path $target 'docs\ACIK_KONULAR.md') -Force
        $result = Invoke-Guncelle $target -Apply
        Assert-True ($result.Code -eq 0) ('Çıkış kodu 0 değil: ' + $result.Code + ' / ' + $result.Err)
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $target 'docs\ACIK_KONULAR.md'))) 'Silinen dosya geri yazılmış.'
        $plain = Join-Path $runRoot 'u7-kayitsiz'
        New-Item -ItemType Directory -Force -Path $plain | Out-Null
        $rejected = Invoke-Guncelle $plain -Apply
        Assert-True ($rejected.Code -eq 1) 'Kurulum kaydı olmayan hedef reddedilmedi.'
        Assert-True (@(Get-ChildItem -LiteralPath $plain -Force).Count -eq 0) 'Kayıtsız hedefe dosya yazılmış.'
    }

    Invoke-Scenario 'U8 Güncelle: salt okunur dosya yazma ve yedekleme öncesi reddedilir' {
        $target = New-OldInstall 'u8'
        $locked = Join-Path $target 'docs\YOL_HARITASI.md'
        $originalAttributes = [IO.File]::GetAttributes($locked)
        try {
            [IO.File]::SetAttributes($locked, ($originalAttributes -bor [IO.FileAttributes]::ReadOnly))
            $before = Get-Snapshot $target
            $result = Invoke-Guncelle $target -Apply
            Assert-True ($result.Code -eq 1) ('Çıkış kodu 1 değil: ' + $result.Code)
            Assert-True ($result.Err -match 'Salt okunur') 'Salt okunur uyarısı yok.'
            $difference = Compare-Snapshot $before (Get-Snapshot $target)
            Assert-True ($null -eq $difference) $difference
            Assert-True (-not (Test-Path -LiteralPath (Join-Path $target '.ai-sablon\yedek'))) 'Hata öncesinde yedek klasörü oluşmuş.'
        } finally {
            [IO.File]::SetAttributes($locked, $originalAttributes)
        }
    }

    Invoke-Scenario 'U9 Güncelle: üst yol dosyaysa hiçbir dosya değiştirilmez' {
        $target = New-OldInstall 'u9'
        $package = Join-Path $runRoot 'u9-paket'
        New-PackageCopy $package
        $versionPath = Join-Path $package 'surum.json'
        $version = [IO.File]::ReadAllText($versionPath, $utf8NoBom) | ConvertFrom-Json
        $version.copyFiles = @($version.copyFiles) + @([pscustomobject]@{ source = 'sablon/docs/arsiv/BENIOKU.md'; target = 'docs/yeni/ek.md' })
        Write-TextNoBom $versionPath ((ConvertTo-Json -InputObject $version -Depth 8) + "`n")
        Write-TextNoBom (Join-Path $target 'docs\yeni') 'üst yol dosyası'
        $before = Get-Snapshot $target
        $result = Invoke-Guncelle $target -Apply -Script (Join-Path $package 'guncelle.ps1')
        Assert-True ($result.Code -eq 1) ('Çıkış kodu 1 değil: ' + $result.Code)
        Assert-True ($result.Err -match 'Üst yol dosya') 'Üst yol dosya uyarısı yok.'
        $difference = Compare-Snapshot $before (Get-Snapshot $target)
        Assert-True ($null -eq $difference) $difference
    }

    Invoke-Scenario 'U10 Güncelle: başlıksız AGENTS.md korunur ve elle birleştirme dosyası yazılır' {
        $target = New-OldInstall 'u10'
        $path = Join-Path $target 'AGENTS.md'
        $text = [IO.File]::ReadAllText($path, $utf8NoBom)
        Write-TextNoBom $path ([regex]::Replace($text, '(?m)^## Projeye özel kurallar\r?\n?', ''))
        $before = Get-FileSha $path
        $result = Invoke-Guncelle $target -Apply
        Assert-True ($result.Code -eq 0) ('Güncelleme başarısız: ' + $result.Err)
        Assert-True ((Get-FileSha $path) -eq $before) 'Başlıksız AGENTS.md değişmiş.'
        Assert-True ($result.Out -match 'dokunulmadı') 'Dokunulmadı raporu yok.'
        $manual = Join-Path $target '.ai-sablon\yeni-AGENTS-ortak.md'
        $expected = Read-AgentsParts (Join-Path $repoRoot 'genel\KURALLAR.md')
        Assert-True (Test-Path -LiteralPath $manual) 'Elle birleştirme dosyası yok.'
        Assert-True ([Convert]::ToBase64String([IO.File]::ReadAllBytes($manual)) -ceq [Convert]::ToBase64String($utf8NoBom.GetBytes($expected.Common))) 'Elle birleştirme dosyası paket ortak baytlarıyla aynı değil.'
    }

    Invoke-Scenario 'U11 Güncelle: v0.1 kuru çalıştırmada ve uygulamada reddedilir' {
        $target = New-OldInstall 'u11'
        $path = Join-Path $target '.ai-sablon\kurulum.json'
        $record = [IO.File]::ReadAllText($path, $utf8NoBom) | ConvertFrom-Json
        $record.templateVersion = '0.1.0'
        Write-TextNoBom $path ((ConvertTo-Json -InputObject $record -Depth 8) + "`n")
        $before = Get-Snapshot $target
        foreach ($apply in @($false, $true)) {
            $result = Invoke-Guncelle $target -Apply:$apply
            Assert-True ($result.Code -eq 1) ('Çıkış kodu 1 değil: ' + $result.Code)
            Assert-True ($result.Err -match 'v0.2 öncesi') 'v0.2 öncesi uyarısı yok.'
            $difference = Compare-Snapshot $before (Get-Snapshot $target)
            Assert-True ($null -eq $difference) $difference
        }
    }

    Invoke-Scenario 'U12 Güncelle: CRLF kurulum LF paketten güncellenirken özel bölüm ve CRLF korunur' {
        $package = Join-Path $runRoot 'u12-crlf-paket'
        New-PackageCopy $package
        $rulesPath = Join-Path $package 'genel\KURALLAR.md'
        Write-TextNoBom $rulesPath ([IO.File]::ReadAllText($rulesPath, $utf8NoBom).Replace('# Çalışma kuralları', '# Çalışma kuralları (eski sürüm)'))
        Set-PackageMarkdownLineEndings $package "`r`n"
        $target = Join-Path $runRoot 'u12'
        $install = Invoke-Kur $target (Join-Path $package 'kur.ps1')
        Assert-True ($install.Code -eq 0) ('CRLF kurulumu başarısız: ' + $install.Err)
        $agentsPath = Join-Path $target 'AGENTS.md'
        Write-TextNoBom $agentsPath ([IO.File]::ReadAllText($agentsPath, $utf8NoBom) + "- Özel Türkçe kural`r`n")
        $before = Read-AgentsParts $agentsPath
        $lfPackage = Join-Path $runRoot 'u12-lf-paket'
        New-PackageCopy $lfPackage
        Set-PackageMarkdownLineEndings $lfPackage "`n"
        $expected = Read-AgentsParts (Join-Path $lfPackage 'genel\KURALLAR.md')
        Assert-True (-not $expected.Common.Contains("`r")) 'Güncelleme test paketi LF değil.'
        $result = Invoke-Guncelle $target -Apply -Script (Join-Path $lfPackage 'guncelle.ps1')
        Assert-True ($result.Code -eq 0) ('Güncelleme başarısız: ' + $result.Err)
        $after = Read-AgentsParts $agentsPath
        Assert-True ($after.Common.Replace("`r`n", "`n") -ceq $expected.Common) 'Ortak kısım yeni LF sürümle aynı değil.'
        $fullText = [IO.File]::ReadAllText($agentsPath, $utf8NoBom)
        Assert-True ($fullText.Contains("`r`n") -and -not [regex]::IsMatch($fullText, '(?<!\r)\n')) 'CRLF korunmamış veya yalın LF oluşmuş.'
        Assert-True ($before.TailBase64 -ceq $after.TailBase64) 'Özel bölümün baytları değişmiş.'
    }

    Invoke-Scenario 'U13 Güncelle: yalnız satır sonu farkı aynı sayılır ve dosya yeniden yazılmaz' {
        $package = Join-Path $runRoot 'u13-lf-paket'
        New-PackageCopy $package
        Set-PackageMarkdownLineEndings $package "`n"
        $target = Join-Path $runRoot 'u13'
        $install = Invoke-Kur $target (Join-Path $package 'kur.ps1')
        Assert-True ($install.Code -eq 0) ('Kurulum başarısız: ' + $install.Err)
        $path = Join-Path $target 'docs\YOL_HARITASI.md'
        $lfText = [IO.File]::ReadAllText($path, $utf8NoBom)
        Assert-True (-not $lfText.Contains("`r")) 'Başlangıç dosyası LF değil.'
        Write-TextNoBom $path ($lfText.Replace("`n", "`r`n"))
        $beforeHash = Get-FileSha $path
        $beforeTime = [IO.File]::GetLastWriteTimeUtc($path).Ticks
        $result = Invoke-Guncelle $target -Apply -Script (Join-Path $package 'guncelle.ps1')
        Assert-True ($result.Code -eq 0) ('Güncelleme başarısız: ' + $result.Err)
        $sameSection = [regex]::Match($result.Out, '(?ms)^Aynı \(işlem yok\) \(\d+\):\r?\n(.*?)(?=^\S|\z)').Groups[1].Value
        Assert-True ($sameSection.Contains('  docs/YOL_HARITASI.md')) 'Satır sonu farkı Aynı listesinde değil.'
        Assert-True ((Get-FileSha $path) -eq $beforeHash -and [IO.File]::GetLastWriteTimeUtc($path).Ticks -eq $beforeTime) 'Dosya yeniden yazılmış.'
        $before = Get-Snapshot $target
        $second = Invoke-Guncelle $target -Apply -Script (Join-Path $package 'guncelle.ps1')
        Assert-True ($second.Code -eq 0) ('İkinci çalıştırma başarısız: ' + $second.Err)
        $difference = Compare-Snapshot $before (Get-Snapshot $target)
        Assert-True ($null -eq $difference) $difference
    }

    Invoke-Scenario 'U14 Güncelle: kayıtta hash yokken bilinen eski sürüm yenilenir' {
        $target = New-OldInstall 'u14'
        $agentsPath = Join-Path $target 'AGENTS.md'
        Write-TextNoBom $agentsPath ([IO.File]::ReadAllText($agentsPath, $utf8NoBom) + "- özel bölüm`n")
        $before = Read-AgentsParts $agentsPath
        $recordPath = Join-Path $target '.ai-sablon\kurulum.json'
        $record = [IO.File]::ReadAllText($recordPath, $utf8NoBom) | ConvertFrom-Json
        $record.PSObject.Properties.Remove('agentsCommonSha256')
        $record.PSObject.Properties.Remove('agentsCommonLfSha256')
        Write-TextNoBom $recordPath ((ConvertTo-Json -InputObject $record -Depth 8) + "`n")
        $package = Join-Path $runRoot 'u14-paket'
        New-PackageCopy $package
        $versionPath = Join-Path $package 'surum.json'
        $version = [IO.File]::ReadAllText($versionPath, $utf8NoBom) | ConvertFrom-Json
        $version.knownAgentsCommonLfSha256 = @($version.knownAgentsCommonLfSha256) + @((Get-TextLfHash $before.Common))
        Write-TextNoBom $versionPath ((ConvertTo-Json -InputObject $version -Depth 8) + "`n")
        $result = Invoke-Guncelle $target -Apply -Script (Join-Path $package 'guncelle.ps1')
        Assert-True ($result.Code -eq 0) ('Güncelleme başarısız: ' + $result.Err)
        $after = Read-AgentsParts $agentsPath
        $expected = Read-AgentsParts (Join-Path $package 'genel\KURALLAR.md')
        Assert-True ($after.Common.Replace("`r`n", "`n") -ceq $expected.Common.Replace("`r`n", "`n")) 'Bilinen ortak kısım yenilenmemiş.'
        Assert-True ($after.TailBase64 -ceq $before.TailBase64) 'Özel bölüm değişmiş.'
        Assert-True ($result.Out -match 'bilinen eski sürüm') 'Bilinen sürüm ayrıntısı yok.'
        $record = [IO.File]::ReadAllText($recordPath, $utf8NoBom) | ConvertFrom-Json
        Assert-True ($record.agentsCommonLfSha256 -eq (Get-TextLfHash $expected.Common)) 'LF hash kayda yazılmamış.'
        Assert-True ($null -eq $record.PSObject.Properties['agentsCommonSha256']) 'Eski bayt hash alanı kalmış.'
    }

    Invoke-Scenario 'U15 Güncelle: v0.3.0 bayt hash kaydı LF hash alanına taşınır' {
        $target = New-OldInstall 'u15'
        $agentsPath = Join-Path $target 'AGENTS.md'
        $parts = Read-AgentsParts $agentsPath
        $recordPath = Join-Path $target '.ai-sablon\kurulum.json'
        $record = [IO.File]::ReadAllText($recordPath, $utf8NoBom) | ConvertFrom-Json
        $record.templateVersion = '0.3.0'
        $record.PSObject.Properties.Remove('agentsCommonLfSha256')
        $commonPath = Join-Path $runRoot 'u15-ortak-baytlar'
        Write-TextNoBom $commonPath $parts.Common
        $record | Add-Member -NotePropertyName 'agentsCommonSha256' -NotePropertyValue (Get-FileSha $commonPath) -Force
        Write-TextNoBom $recordPath ((ConvertTo-Json -InputObject $record -Depth 8) + "`n")
        $result = Invoke-Guncelle $target -Apply
        Assert-True ($result.Code -eq 0) ('Güncelleme başarısız: ' + $result.Err)
        $after = Read-AgentsParts $agentsPath
        $expected = Read-AgentsParts (Join-Path $repoRoot 'genel\KURALLAR.md')
        Assert-True ($after.Common.Replace("`r`n", "`n") -ceq $expected.Common.Replace("`r`n", "`n")) 'v0.3.0 ortak kısmı yenilenmemiş.'
        Assert-True ($parts.TailBase64 -ceq $after.TailBase64) 'Özel bölüm değişmiş.'
        $record = [IO.File]::ReadAllText($recordPath, $utf8NoBom) | ConvertFrom-Json
        Assert-True ($record.agentsCommonLfSha256 -eq (Get-TextLfHash $expected.Common)) 'LF hash alanı yanlış.'
        Assert-True ($null -eq $record.PSObject.Properties['agentsCommonSha256']) 'Eski hash alanı kaldırılmamış.'
    }

    Invoke-Scenario 'K-liste Geçersiz bilinen hash listeleri yazmadan reddedilir' {
        $package = Join-Path $runRoot 'k-liste-paket'
        New-PackageCopy $package
        $versionPath = Join-Path $package 'surum.json'
        $original = [IO.File]::ReadAllText($versionPath, $utf8NoBom)
        $validHash = $versionInfo.knownAgentsCommonLfSha256[0]
        $cases = @(
            [pscustomobject]@{ Name = 'xyz'; Value = @($versionInfo.knownAgentsCommonLfSha256) + @('xyz') },
            [pscustomobject]@{ Name = 'null'; Value = $null },
            [pscustomobject]@{ Name = 'skaler'; Value = $validHash },
            [pscustomobject]@{ Name = 'tekrar'; Value = @($validHash, $validHash) },
            [pscustomobject]@{ Name = 'buyuk-harf'; Value = @($validHash.ToUpperInvariant()) },
            [pscustomobject]@{ Name = 'sayi'; Value = @(17) },
            [pscustomobject]@{ Name = 'sinir'; Value = @(1..101 | ForEach-Object { '{0:x64}' -f $_ }) }
        )
        foreach ($case in $cases) {
            $version = $original | ConvertFrom-Json
            $version.knownAgentsCommonLfSha256 = $case.Value
            Write-TextNoBom $versionPath ((ConvertTo-Json -InputObject $version -Depth 8) + "`n")
            $target = Join-Path $runRoot ('k-liste-' + $case.Name)
            New-Item -ItemType Directory -Path $target | Out-Null
            $result = Invoke-Kur $target (Join-Path $package 'kur.ps1')
            Assert-True ($result.Code -eq 1) ($case.Name + ': geçersiz liste kabul edilmiş.')
            Assert-True ($result.Err -match 'bilinen hash listesi geçersiz') ($case.Name + ': liste hata iletisi yok.')
            Assert-True (@(Get-ChildItem -LiteralPath $target -Recurse -Force).Count -eq 0) ($case.Name + ': hedef boş değil.')
            $installed = New-OldInstall ('k-guncelle-' + $case.Name)
            $before = Get-Snapshot $installed
            $update = Invoke-Guncelle $installed -Apply -Script (Join-Path $package 'guncelle.ps1')
            Assert-True ($update.Code -eq 1 -and $update.Err -match 'bilinen hash listesi geçersiz') ($case.Name + ': güncelleyici listeyi reddetmemiş.')
            $difference = Compare-Snapshot $before (Get-Snapshot $installed)
            Assert-True ($null -eq $difference) $difference
        }
    }

    Invoke-Scenario 'U16 Güncelle: iki hash alanı varsa yalnız LF alanı kullanılır ve kullanıcı değişikliği korunur' {
        $target = New-OldInstall 'u16'
        $agentsPath = Join-Path $target 'AGENTS.md'
        $parts = Read-AgentsParts $agentsPath
        Write-TextNoBom $agentsPath ($parts.Common + "- Kullanıcının ortak kısma eklediği kural`n" + $utf8NoBom.GetString([Convert]::FromBase64String($parts.TailBase64)))
        $changed = Read-AgentsParts $agentsPath
        $commonPath = Join-Path $runRoot 'u16-ortak'
        Write-TextNoBom $commonPath $changed.Common
        $recordPath = Join-Path $target '.ai-sablon\kurulum.json'
        $record = [IO.File]::ReadAllText($recordPath, $utf8NoBom) | ConvertFrom-Json
        $oldLfHash = $record.agentsCommonLfSha256
        $record | Add-Member -NotePropertyName 'agentsCommonSha256' -NotePropertyValue (Get-FileSha $commonPath) -Force
        Write-TextNoBom $recordPath ((ConvertTo-Json -InputObject $record -Depth 8) + "`n")
        $beforeHash = Get-FileSha $agentsPath
        $result = Invoke-Guncelle $target -Apply
        Assert-True ($result.Code -eq 0) ('Güncelleme başarısız: ' + $result.Err)
        Assert-True ((Get-FileSha $agentsPath) -eq $beforeHash) 'Eşleşen eski bayt hash LF alanının önüne geçmiş.'
        $record = [IO.File]::ReadAllText($recordPath, $utf8NoBom) | ConvertFrom-Json
        Assert-True ($record.agentsCommonLfSha256 -eq $oldLfHash) 'Elle birleştirmede eski LF hash korunmamış.'
        Assert-True ($null -eq $record.PSObject.Properties['agentsCommonSha256']) 'LF alanı yazılmasına rağmen eski alan kalmış.'
    }

    Invoke-Scenario 'U17 Güncelle: aynı sürüm ve içerikte eski kayıt taşınır, AGENTS.md yeniden yazılmaz' {
        $package = Join-Path $runRoot 'u17-lf-paket'
        New-PackageCopy $package
        Set-PackageMarkdownLineEndings $package "`n"
        $target = Join-Path $runRoot 'u17'
        $install = Invoke-Kur $target (Join-Path $package 'kur.ps1')
        Assert-True ($install.Code -eq 0) ('Kurulum başarısız: ' + $install.Err)
        $recordPath = Join-Path $target '.ai-sablon\kurulum.json'
        $record = [IO.File]::ReadAllText($recordPath, $utf8NoBom) | ConvertFrom-Json
        $hash = $record.agentsCommonLfSha256
        $record.PSObject.Properties.Remove('agentsCommonLfSha256')
        $record | Add-Member -NotePropertyName 'agentsCommonSha256' -NotePropertyValue $hash -Force
        Write-TextNoBom $recordPath ((ConvertTo-Json -InputObject $record -Depth 8) + "`n")
        $agentsPath = Join-Path $target 'AGENTS.md'
        $beforeHash = Get-FileSha $agentsPath
        $beforeTime = [IO.File]::GetLastWriteTimeUtc($agentsPath).Ticks
        $result = Invoke-Guncelle $target -Apply -Script (Join-Path $package 'guncelle.ps1')
        Assert-True ($result.Code -eq 0) ('Kayıt geçişi başarısız: ' + $result.Err)
        Assert-True ((Get-FileSha $agentsPath) -eq $beforeHash -and [IO.File]::GetLastWriteTimeUtc($agentsPath).Ticks -eq $beforeTime) 'Güncel AGENTS.md yeniden yazılmış.'
        $record = [IO.File]::ReadAllText($recordPath, $utf8NoBom) | ConvertFrom-Json
        Assert-True ($record.agentsCommonLfSha256 -eq $hash -and $null -eq $record.PSObject.Properties['agentsCommonSha256']) 'Aynı hash değerinde kayıt alanı taşınmamış.'
        $before = Get-Snapshot $target
        $second = Invoke-Guncelle $target -Apply -Script (Join-Path $package 'guncelle.ps1')
        Assert-True ($second.Code -eq 0) ('İkinci çalıştırma başarısız: ' + $second.Err)
        $difference = Compare-Snapshot $before (Get-Snapshot $target)
        Assert-True ($null -eq $difference) $difference
    }

    Invoke-Scenario 'U18 Güncelle: rehbersiz eski kurulum yeni rehberleri alır; dolu hafıza belgeleri ve özel kurallar korunur' {
        $newGuides = @('docs/kurallar/PLANLAMA.md', 'docs/kurallar/GIT.md', 'docs/kurallar/WINDOWS.md')
        $package = Join-Path $runRoot 'u18-eski-paket'
        New-PackageCopy $package
        $versionPath = Join-Path $package 'surum.json'
        $version = [IO.File]::ReadAllText($versionPath, $utf8NoBom) | ConvertFrom-Json
        $version.version = '0.3.1'
        $version.copyFiles = @($version.copyFiles | Where-Object { $newGuides -notcontains $_.target })
        Write-TextNoBom $versionPath ((ConvertTo-Json -InputObject $version -Depth 8) + "`n")
        $rulesPath = Join-Path $package 'genel\KURALLAR.md'
        Write-TextNoBom $rulesPath ([IO.File]::ReadAllText($rulesPath, $utf8NoBom).Replace('# Çalışma kuralları', '# Çalışma kuralları (eski sürüm)'))
        $target = Join-Path $runRoot 'u18'
        $install = Invoke-Kur $target (Join-Path $package 'kur.ps1')
        Assert-True ($install.Code -eq 0) ('Eski kurulum başarısız: ' + $install.Err)
        foreach ($guide in $newGuides) { Assert-True (-not (Test-Path -LiteralPath (Join-Path $target ($guide.Replace('/', '\'))))) ('Eski kurulumda rehber zaten var: ' + $guide) }
        # Kullanıcının doldurduğu hafıza belgeleri ve özel kural.
        $memoryFiles = @('docs/DURUM.md', 'docs/aktif-asama/PLAN.md', 'docs/aktif-asama/GUNLUK.md', 'docs/aktif-asama/KARARLAR.md', 'docs/KARARLAR.md', 'docs/PROJE.md')
        $memoryHashes = @{}
        foreach ($relative in $memoryFiles) {
            $path = Join-Path $target ($relative.Replace('/', '\'))
            Write-TextNoBom $path ("# Dolu kayıt`n`n- " + $relative + ": 1.4 adımı ve K-007 kararı korunmalı.`n")
            $memoryHashes[$relative] = Get-FileSha $path
        }
        $agentsPath = Join-Path $target 'AGENTS.md'
        Write-TextNoBom $agentsPath ([IO.File]::ReadAllText($agentsPath, $utf8NoBom) + "- Özel kural: tarihler UTC yazılır.`n")
        $tailBefore = (Read-AgentsParts $agentsPath).TailBase64
        $before = Get-Snapshot $target
        $dry = Invoke-Guncelle $target
        Assert-True ($dry.Code -eq 0) ('Kuru çalıştırma başarısız: ' + $dry.Err)
        $difference = Compare-Snapshot $before (Get-Snapshot $target)
        Assert-True ($null -eq $difference) ('Kuru çalıştırma dosya değiştirmiş: ' + $difference)
        $addSection = [regex]::Match($dry.Out, '(?ms)^Eklenecek \(\d+\):\r?\n(.*?)(?=^\S|\z)').Groups[1].Value
        foreach ($guide in $newGuides) { Assert-True ($addSection.Contains('  ' + $guide)) ('Kuru çalıştırma raporunda eklenecek değil: ' + $guide) }
        $result = Invoke-Guncelle $target -Apply
        Assert-True ($result.Code -eq 0) ('Güncelleme başarısız: ' + $result.Err)
        foreach ($guide in $newGuides) {
            $installed = Join-Path $target ($guide.Replace('/', '\'))
            Assert-True (Test-Path -LiteralPath $installed -PathType Leaf) ('Rehber kurulmamış: ' + $guide)
            $source = @($versionInfo.copyFiles | Where-Object { $_.target -eq $guide })[0].source
            Assert-True ((Get-FileSha $installed) -eq (Get-FileSha (Join-Path $repoRoot ($source.Replace('/', '\'))))) ('Rehber kaynakla aynı değil: ' + $guide)
        }
        $userSection = [regex]::Match($result.Out, '(?ms)^Kullanıcı değiştirmiş \(dokunulmayacak\) \(\d+\):\r?\n(.*?)(?=^\S|\z)').Groups[1].Value
        foreach ($relative in $memoryFiles) {
            Assert-True ((Get-FileSha (Join-Path $target ($relative.Replace('/', '\')))) -eq $memoryHashes[$relative]) ('Dolu hafıza belgesi değişmiş: ' + $relative)
            Assert-True ($userSection.Contains('  ' + $relative)) ('Korunan belge raporda yok: ' + $relative)
        }
        $after = Read-AgentsParts $agentsPath
        Assert-True ($after.TailBase64 -ceq $tailBefore) 'Projeye özel kurallar değişmiş.'
        $expected = Read-AgentsParts (Join-Path $repoRoot 'genel\KURALLAR.md')
        Assert-True ($after.Common.Replace("`r`n", "`n") -ceq $expected.Common.Replace("`r`n", "`n")) 'Ortak kısım yeni sürüme geçmemiş.'
        $record = [IO.File]::ReadAllText((Join-Path $target '.ai-sablon\kurulum.json'), $utf8NoBom) | ConvertFrom-Json
        Assert-True (@($record.installedFiles | Where-Object { $newGuides -contains $_.path }).Count -eq $newGuides.Count) 'Yeni rehberler kurulum kaydına yazılmamış.'
    }

    Invoke-Scenario 'U19 Güncelle: GEMINI.md olmayan eski kurulum GEMINI.md alır; kullanıcının GEMINI.md dosyası korunur' {
        $targetAdd = New-OldInstall 'u19-ekle'
        Remove-Item -LiteralPath (Join-Path $targetAdd 'GEMINI.md') -Force
        $recordAddPath = Join-Path $targetAdd '.ai-sablon\kurulum.json'
        $recordAdd = [IO.File]::ReadAllText($recordAddPath, $utf8NoBom) | ConvertFrom-Json
        $recordAdd.installedFiles = @($recordAdd.installedFiles | Where-Object { $_.path -ne 'GEMINI.md' })
        Write-TextNoBom $recordAddPath ((ConvertTo-Json -InputObject $recordAdd -Depth 8) + "`n")
        $resAdd = Invoke-Guncelle $targetAdd -Apply
        Assert-True ($resAdd.Code -eq 0) ('Ekleme güncellemesi başarısız: ' + $resAdd.Err)
        Assert-True (Test-Path -LiteralPath (Join-Path $targetAdd 'GEMINI.md') -PathType Leaf) 'GEMINI.md eklenmemiş.'
        Assert-True ((Get-FileSha (Join-Path $targetAdd 'GEMINI.md')) -eq (Get-FileSha (Join-Path $cleanTarget 'GEMINI.md'))) 'Eklenen GEMINI.md temiz kurulumla aynı değil.'
        $recordAddAfter = [IO.File]::ReadAllText($recordAddPath, $utf8NoBom) | ConvertFrom-Json
        Assert-True (@($recordAddAfter.installedFiles | Where-Object { $_.path -eq 'GEMINI.md' }).Count -eq 1) 'GEMINI.md kurulum kaydına yazılmamış.'

        $targetKeep = New-OldInstall 'u19-koru'
        $userGeminiPath = Join-Path $targetKeep 'GEMINI.md'
        Write-TextNoBom $userGeminiPath "# Kullanıcıya özel GEMINI.md`n"
        $userGeminiHash = Get-FileSha $userGeminiPath
        $recordKeepPath = Join-Path $targetKeep '.ai-sablon\kurulum.json'
        $recordKeep = [IO.File]::ReadAllText($recordKeepPath, $utf8NoBom) | ConvertFrom-Json
        $recordKeep.installedFiles = @($recordKeep.installedFiles | Where-Object { $_.path -ne 'GEMINI.md' })
        Write-TextNoBom $recordKeepPath ((ConvertTo-Json -InputObject $recordKeep -Depth 8) + "`n")
        $resKeep = Invoke-Guncelle $targetKeep -Apply
        Assert-True ($resKeep.Code -eq 0) ('Koruma güncellemesi başarısız: ' + $resKeep.Err)
        Assert-True ((Get-FileSha $userGeminiPath) -eq $userGeminiHash) 'Kullanıcının GEMINI.md dosyası değişmiş.'
        Assert-True ($resKeep.Out -match 'Kullanıcı değiştirmiş[\s\S]*GEMINI\.md') 'Kullanıcının GEMINI.md dosyası raporda yok.'
    }

    Invoke-Scenario 'U20 Güncelle: CRLF/LF dönüşümü olan değiştirilmemiş rehber güncellenir, satır sonu korunur' {
        # (a) Eski kayıt biçimi (lfSha256 yok): LF kurulum -> CRLF dönüşümü -> yeni şablon güncellemesi CRLF'yi korur.
        $oldLfPkg = Join-Path $runRoot 'u20-eski-lf'
        New-PackageCopy $oldLfPkg
        Set-PackageMarkdownLineEndings $oldLfPkg "`n"
        $oldVer = [IO.File]::ReadAllText((Join-Path $oldLfPkg 'surum.json'), $utf8NoBom)
        Write-TextNoBom (Join-Path $oldLfPkg 'surum.json') ($oldVer -replace '"version":\s*"[^"]+"', '"version": "0.3.6"')
        $oldPlanlama = Join-Path $oldLfPkg 'sablon\docs\kurallar\PLANLAMA.md'
        Write-TextNoBom $oldPlanlama ([IO.File]::ReadAllText($oldPlanlama, $utf8NoBom) + "`neski planlama notu`n")
        $targetCrlf = Join-Path $runRoot 'u20-crlf'
        $insA = Invoke-Kur $targetCrlf (Join-Path $oldLfPkg 'kur.ps1')
        Assert-True ($insA.Code -eq 0) ('U20a kurulumu başarısız: ' + $insA.Err)
        $recAPath = Join-Path $targetCrlf '.ai-sablon\kurulum.json'
        $recA = [IO.File]::ReadAllText($recAPath, $utf8NoBom) | ConvertFrom-Json
        foreach ($e in $recA.installedFiles) { $e.PSObject.Properties.Remove('lfSha256') }
        Write-TextNoBom $recAPath ((ConvertTo-Json -InputObject $recA -Depth 8) + "`n")
        $planA = Join-Path $targetCrlf 'docs\kurallar\PLANLAMA.md'
        $planAText = [IO.File]::ReadAllText($planA, $utf8NoBom)
        Assert-True (-not $planAText.Contains("`r")) 'U20a başlangıç dosyası LF değil.'
        Write-TextNoBom $planA ($planAText.Replace("`n", "`r`n"))
        # Kullanıcı gerçekten değiştirdiği CRLF dosyayı korusun.
        $gitA = Join-Path $targetCrlf 'docs\kurallar\GIT.md'
        Write-TextNoBom $gitA (([IO.File]::ReadAllText($gitA, $utf8NoBom) + "`nkullanici degisikligi`n").Replace("`n", "`r`n"))
        $gitAHash = Get-FileSha $gitA
        $resA = Invoke-Guncelle $targetCrlf -Apply
        Assert-True ($resA.Code -eq 0) ('U20a güncellemesi başarısız: ' + $resA.Err)
        $afterPlanA = [IO.File]::ReadAllText($planA, $utf8NoBom)
        $expectedPlan = [IO.File]::ReadAllText((Join-Path $repoRoot 'sablon\docs\kurallar\PLANLAMA.md'), $utf8NoBom).Replace("`r`n", "`n")
        Assert-True ($afterPlanA.Replace("`r`n", "`n") -ceq $expectedPlan) 'CRLF''ye dönen değiştirilmemiş PLANLAMA.md güncellenmemiş.'
        Assert-True ($afterPlanA.Contains("`r`n") -and -not [regex]::IsMatch($afterPlanA, '(?<!\r)\n')) 'Güncellenen PLANLAMA.md CRLF biçimini korumamış.'
        Assert-True ((Get-FileSha $gitA) -eq $gitAHash) 'Kullanıcının değiştirdiği CRLF GIT.md değişmiş.'
        $beforeSecondA = Get-Snapshot $targetCrlf
        $secondA = Invoke-Guncelle $targetCrlf -Apply
        Assert-True ($secondA.Code -eq 0) ('U20a ikinci çalıştırma başarısız: ' + $secondA.Err)
        $diffA = Compare-Snapshot $beforeSecondA (Get-Snapshot $targetCrlf)
        Assert-True ($null -eq $diffA) ('U20a ikinci çalıştırma dosya değiştirmiş: ' + $diffA)

        # (b) Yeni kayıt biçimi (lfSha256 var): CRLF kurulum -> LF dönüşümü -> yeni LF paketten güncelleme LF kalır.
        $oldCrlfPkg = Join-Path $runRoot 'u20-eski-crlf'
        New-PackageCopy $oldCrlfPkg
        $oldVerB = [IO.File]::ReadAllText((Join-Path $oldCrlfPkg 'surum.json'), $utf8NoBom)
        Write-TextNoBom (Join-Path $oldCrlfPkg 'surum.json') ($oldVerB -replace '"version":\s*"[^"]+"', '"version": "0.3.6"')
        $oldPlanlamaB = Join-Path $oldCrlfPkg 'sablon\docs\kurallar\PLANLAMA.md'
        Write-TextNoBom $oldPlanlamaB ([IO.File]::ReadAllText($oldPlanlamaB, $utf8NoBom) + "`neski planlama b`n")
        Set-PackageMarkdownLineEndings $oldCrlfPkg "`r`n"
        $targetLf = Join-Path $runRoot 'u20-lf'
        $insB = Invoke-Kur $targetLf (Join-Path $oldCrlfPkg 'kur.ps1')
        Assert-True ($insB.Code -eq 0) ('U20b kurulumu başarısız: ' + $insB.Err)
        $planB = Join-Path $targetLf 'docs\kurallar\PLANLAMA.md'
        Write-TextNoBom $planB ([IO.File]::ReadAllText($planB, $utf8NoBom).Replace("`r`n", "`n"))
        $newLfPkg = Join-Path $runRoot 'u20-yeni-lf'
        New-PackageCopy $newLfPkg
        Set-PackageMarkdownLineEndings $newLfPkg "`n"
        $resB = Invoke-Guncelle $targetLf -Apply -Script (Join-Path $newLfPkg 'guncelle.ps1')
        Assert-True ($resB.Code -eq 0) ('U20b güncellemesi başarısız: ' + $resB.Err)
        $afterPlanB = [IO.File]::ReadAllText($planB, $utf8NoBom)
        Assert-True ($afterPlanB -ceq $expectedPlan) 'LF''ye dönen değiştirilmemiş PLANLAMA.md güncellenmemiş veya LF korunmamış.'
    }

    Invoke-Scenario 'B1 Betikler: sablon-kontrol.ps1 temiz kurulumda HATA=0 UYARI=0 verir' {
        Assert-True ($null -ne $cleanResult -and $cleanResult.Code -eq 0) 'Senaryo 1 başarısız.'
        $kontrolScript = Join-Path $cleanTarget 'docs\kurallar\betikler\sablon-kontrol.ps1'
        Assert-True (Test-Path -LiteralPath $kontrolScript -PathType Leaf) 'sablon-kontrol.ps1 kurulmamış.'
        $res = Invoke-ChildScript $kontrolScript @()
        Assert-True ($res.Code -eq 0) ('Temiz kurulumda sablon-kontrol hata verdi: ' + $res.Out + ' ' + $res.Err)
        Assert-True ($res.Out -match 'HATA=0 UYARI=0') ('Beklenen temiz özet yok: ' + $res.Out)
    }

    Invoke-Scenario 'B2 Betikler: sablon-kontrol.ps1 kasıtlı ihlalleri yakalar ve düzeltme önerir' {
        $badTarget = Join-Path $runRoot 'b2-bozuk'
        $ins = Invoke-Kur $badTarget
        Assert-True ($ins.Code -eq 0) ('B2 kurulumu başarısız: ' + $ins.Err)
        # 1) 35 satırlık DURUM.md
        $durumLines = (1..35 | ForEach-Object { '- Satir ' + $_ }) -join "`n"
        Write-TextNoBom (Join-Path $badTarget 'docs\DURUM.md') ("# Durum`n" + $durumLines + "`n")
        # 2) Kırık bağlantı
        $projePath = Join-Path $badTarget 'docs\PROJE.md'
        Write-TextNoBom $projePath ([IO.File]::ReadAllText($projePath, $utf8NoBom) + "`nBkz. [eksik](olmayan-belge.md).`n")
        # 3) Tekrarlayan K-001 ve eksik Yerine geçildi hedefi
        $kararPath = Join-Path $badTarget 'docs\KARARLAR.md'
        $kararText = [IO.File]::ReadAllText($kararPath, $utf8NoBom)
        $dizinHeader = "| No | Başlık | Kapsam | Durum | Tam metin | Konu |`n|---|---|---|---|---|---|"
        Assert-True ($kararText.Contains($dizinHeader)) 'B2 KARARLAR.md şablonunda karar dizini başlığı bulunamadı.'
        # Konu sütunu olmayan (eski) ve olan satır birlikte okunur.
        $kararText = $kararText.Replace($dizinHeader, $dizinHeader + "`n| K-001 | Ilk | Proje geneli | Yerine geçildi: K-999 | bu dosya |`n| K-001 | Tekrar | Proje geneli | Geçerli | bu dosya | kurulum |")
        Write-TextNoBom $kararPath $kararText
        # 4) Geçersiz PLAN durumu, geçersiz İnceleme ve eksik TASARIM başlığı
        $planPath = Join-Path $badTarget 'docs\aktif-asama\PLAN.md'
        $planText = [IO.File]::ReadAllText($planPath, $utf8NoBom)
        $planText = $planText.Replace("| No | Kapsam | Kabul ölçütü | Doğrulama | İnceleme | İlgili kaynaklar | Durum |`n|---|---|---|---|---|---|---|", "| No | Kapsam | Kabul ölçütü | Doğrulama | İnceleme | İlgili kaynaklar | Durum |`n|---|---|---|---|---|---|---|`n| 1.1 | Deneme | Test | Komut | Orta | [TASARIM](TASARIM.md#11--deneme) | Bilinmeyen |")
        Write-TextNoBom $planPath $planText
        # 5) BOM'lu Markdown
        $utf8BomLocal = New-Object Text.UTF8Encoding($true)
        $acikPath = Join-Path $badTarget 'docs\ACIK_KONULAR.md'
        [IO.File]::WriteAllText($acikPath, [IO.File]::ReadAllText($acikPath, $utf8NoBom), $utf8BomLocal)
        # 6) 22.000 baytı aşan AGENTS.md
        $agentsPath = Join-Path $badTarget 'AGENTS.md'
        Write-TextNoBom $agentsPath ([IO.File]::ReadAllText($agentsPath, $utf8NoBom) + "`n" + ('a' * 17000) + "`n")

        $kontrolScript = Join-Path $badTarget 'docs\kurallar\betikler\sablon-kontrol.ps1'
        $res = Invoke-ChildScript $kontrolScript @()
        Assert-True ($res.Code -eq 1) ('Kasıtlı ihlallerde çıkış kodu 1 olmalı: ' + $res.Out)
        foreach ($code in @('HATA [SATIR]', 'HATA [LINK]', 'HATA [KARAR]', 'Tekrarlayan karar numarası: K-001', 'bulunmayan K-999', 'HATA [PLAN]', 'HATA [TASARIM]', 'HATA [BOM]', 'HATA [BOYUT]', 'Düzeltme:')) {
            Assert-True ($res.Out.Contains($code)) ('Beklenen hata kodu yok (' + $code + '): ' + $res.Out)
        }
    }

    Invoke-Scenario 'B3 Betikler: arsivle.ps1 ön kontrolleri, kuru çalıştırma ve gerçek arşivleme' {
        $arcTarget = Join-Path $runRoot 'b3-arsiv'
        $ins = Invoke-Kur $arcTarget
        Assert-True ($ins.Code -eq 0) ('B3 kurulumu başarısız: ' + $ins.Err)
        $arsivScript = Join-Path $arcTarget 'docs\kurallar\betikler\arsivle.ps1'
        $kontrolScript = Join-Path $arcTarget 'docs\kurallar\betikler\sablon-kontrol.ps1'

        # (a) Tamamlanmamış adım varken reddeder; Taslak durumu sablon-kontrol'den geçer ama arşivlemeden döner
        $planPath = Join-Path $arcTarget 'docs\aktif-asama\PLAN.md'
        $planText = [IO.File]::ReadAllText($planPath, $utf8NoBom)
        $planOpen = $planText.Replace("| No | Kapsam | Kabul ölçütü | Doğrulama | İnceleme | İlgili kaynaklar | Durum |`n|---|---|---|---|---|---|---|", "| No | Kapsam | Kabul ölçütü | Doğrulama | İnceleme | İlgili kaynaklar | Durum |`n|---|---|---|---|---|---|---|`n| 1.1 | Kurulum | Hata yoksa gecer | test | Yok | [PROJE](../PROJE.md) | Planlandı |`n| 1.2 | Taslak adim | Hata yoksa gecer | test | Yok | [PROJE](../PROJE.md) | Taslak |")
        Write-TextNoBom $planPath $planOpen
        # 1.1 Planlandı yaprak adım olduğu için TASARIM.md bölümü ve "Kapsam taraması" satırı zorunludur.
        $tasarimPath = Join-Path $arcTarget 'docs\aktif-asama\TASARIM.md'
        Write-TextNoBom $tasarimPath ([IO.File]::ReadAllText($tasarimPath, $utf8NoBom) + "`n### 1.1 — kurulum`n- Etkilenen dosya/arayüzler: yok`n- Kapsam taraması: yok`n")
        $rDraftCheck = Invoke-ChildScript $kontrolScript @()
        Assert-True ($rDraftCheck.Code -eq 0 -and $rDraftCheck.Out -match 'HATA=0') ('Taslak durumu sablon-kontrol tarafından reddedildi: ' + $rDraftCheck.Out)
        $rOpen = Invoke-ChildScript $arsivScript @('-AsamaNo', '1', '-KisaAd', 'temel')
        Assert-True ($rOpen.Code -eq 1 -and $rOpen.Err -match 'Tamamlanmamış alt adımlar' -and $rOpen.Err -match '1\.2 \(Taslak\)') ('Açık veya Taslak adımda durmadı: ' + $rOpen.Err)

        # (b) Doğrulandı ama OZET.md yokken reddeder
        # Ters tırnakla yazılmış durum da tamamlanmış sayılır.
        $planDone = $planOpen.Replace('| Planlandı |', '| Doğrulandı |').Replace('| Taslak |', '| `Doğrulandı` |')
        Write-TextNoBom $planPath $planDone
        $rNoOzet = Invoke-ChildScript $arsivScript @('-AsamaNo', '1', '-KisaAd', 'temel')
        Assert-True ($rNoOzet.Code -eq 1 -and $rNoOzet.Err -match 'OZET\.md yok') ('Eksik OZET.md reddedilmedi: ' + $rNoOzet.Err)

        # (c) OZET.md, aşama kararı ve çapraz bağlantılarla kuru çalıştırma hiçbir dosya değiştirmez
        Write-TextNoBom (Join-Path $arcTarget 'docs\aktif-asama\OZET.md') "# Aşama 1 Özeti`n- Amaç: Temel kurulum.`n- Sonuç: Tamamlandı.`n"
        $stageKararPath = Join-Path $arcTarget 'docs\aktif-asama\KARARLAR.md'
        Write-TextNoBom $stageKararPath ([IO.File]::ReadAllText($stageKararPath, $utf8NoBom) + "`n## K-001 — 2026-12-01 — Temel karar`n- Karar: Deneme.`n`n## K-002 — 2026-12-01 — Boru kararı`n- Karar: Deneme.`n")
        $rootKararPath = Join-Path $arcTarget 'docs\KARARLAR.md'
        $rootKararText = [IO.File]::ReadAllText($rootKararPath, $utf8NoBom)
        $dizinHeader = "| No | Başlık | Kapsam | Durum | Tam metin | Konu |`n|---|---|---|---|---|---|"
        Assert-True ($rootKararText.Contains($dizinHeader)) 'B3 KARARLAR.md şablonunda karar dizini başlığı bulunamadı.'
        # K-002: ters tırnaklı yer, kod içindeki dikey çizgi ve boş Konu hücresi.
        $rootKararText = $rootKararText.Replace($dizinHeader, $dizinHeader + "`n" + '| K-001 | Temel karar | Aşama 1 | Geçerli | aşama | kurulum |' + "`n" + '| K-002 | Boru `a|b` kararı | Aşama 1 | Geçerli | `aşama` | |')
        Write-TextNoBom $rootKararPath $rootKararText
        $projePath = Join-Path $arcTarget 'docs\PROJE.md'
        Write-TextNoBom $projePath ([IO.File]::ReadAllText($projePath, $utf8NoBom) + "`nBkz. [Aşama 1 tasarımı](aktif-asama/TASARIM.md).`n")

        # Kapanış kontrolü kaydı yokken durur.
        $rNoClose = Invoke-ChildScript $arsivScript @('-AsamaNo', '1', '-KisaAd', 'temel')
        Assert-True ($rNoClose.Code -eq 1 -and $rNoClose.Err -match 'Aşama 1 kapanış kontrolü') ('Kapanış kontrolü kaydı olmadan durmadı: ' + $rNoClose.Err)
        # Kapanış kaydı var ama 1.2'nin doğrulama kaydı yokken taşımadan önce durur ve hiçbir dosyaya dokunmaz.
        $gunlukPath = Join-Path $arcTarget 'docs\aktif-asama\GUNLUK.md'
        Write-TextNoBom $gunlukPath ([IO.File]::ReadAllText($gunlukPath, $utf8NoBom) + "`n## 2026-12-01 10:00 — 1.1 kurulum`n- Doğrulama: test geçti.`n`n## 2026-12-01 11:00 — Aşama 1 kapanış kontrolü`n- Testler: test geçti.`n- Kapanış ölçütleri: karşılandı.`n")
        $beforePre = Get-Snapshot $arcTarget
        $rPre = Invoke-ChildScript $arsivScript @('-AsamaNo', '1', '-KisaAd', 'temel', '-Uygula')
        Assert-True ($rPre.Code -eq 1 -and $rPre.Out -match 'HATA \[GUNLUK\][^\r\n]*1\.2' -and $rPre.Err -match 'Kapanış öncesi') ('Kanıtsız adımda taşıma durmadı: ' + $rPre.Out + ' ' + $rPre.Err)
        $preDiff = Compare-Snapshot $beforePre (Get-Snapshot $arcTarget)
        Assert-True ($null -eq $preDiff) ('Reddedilen arşivleme dosya değiştirmiş: ' + $preDiff)
        Write-TextNoBom $gunlukPath ([IO.File]::ReadAllText($gunlukPath, $utf8NoBom) + "`n## 2026-12-01 10:30 — 1.2 taslak adim`n- Doğrulama: test geçti.`n")

        $beforeDry = Get-Snapshot $arcTarget
        $rDry = Invoke-ChildScript $arsivScript @('-AsamaNo', '1', '-KisaAd', 'temel')
        Assert-True ($rDry.Code -eq 0) ('Kuru çalıştırma başarısız: ' + $rDry.Err)
        $dryDiff = Compare-Snapshot $beforeDry (Get-Snapshot $arcTarget)
        Assert-True ($null -eq $dryDiff) ('Kuru çalıştırma dosya değiştirmiş: ' + $dryDiff)

        # (d) -Uygula ile gerçek arşivleme + sablon-kontrol.ps1 HATA=0
        $rApply = Invoke-ChildScript $arsivScript @('-AsamaNo', '1', '-KisaAd', 'temel', '-Uygula')
        Assert-True ($rApply.Code -eq 0) ('Arşivleme başarısız: ' + $rApply.Out + ' ' + $rApply.Err)
        Assert-True (Test-Path -LiteralPath (Join-Path $arcTarget 'docs\arsiv\01-temel\OZET.md') -PathType Leaf) 'OZET.md arşive taşınmamış.'
        Assert-True (Test-Path -LiteralPath (Join-Path $arcTarget 'docs\aktif-asama\PLAN.md') -PathType Leaf) 'Yeni boş PLAN.md açılmamış.'
        $archivedPlan = [IO.File]::ReadAllText((Join-Path $arcTarget 'docs\arsiv\01-temel\PLAN.md'), $utf8NoBom)
        Assert-True ($archivedPlan.Contains('[PROJE](../../PROJE.md)')) ('Arşiv PLAN.md dış bağlantısı güncellenmemiş: ' + $archivedPlan)
        $afterProje = [IO.File]::ReadAllText($projePath, $utf8NoBom)
        Assert-True ($afterProje.Contains('(arsiv/01-temel/TASARIM.md)')) 'PROJE.md aktif-asama bağlantısı güncellenmemiş.'
        $afterKarar = [IO.File]::ReadAllText($rootKararPath, $utf8NoBom)
        Assert-True ($afterKarar.Contains('| K-001 | Temel karar | Aşama 1 | Geçerli | [arşiv](arsiv/01-temel/KARARLAR.md) | kurulum |')) ('KARARLAR.md aşama bağlantısı güncellenmemiş veya Konu kaybolmuş: ' + $afterKarar)
        Assert-True ($afterKarar.Contains('| K-002 | Boru `a|b` kararı | Aşama 1 | Geçerli | [arşiv](arsiv/01-temel/KARARLAR.md) |')) ('Ters tırnaklı "aşama" çevrilmemiş veya kod içindeki dikey çizgi bozulmuş: ' + $afterKarar)
        $rCheck = Invoke-ChildScript $kontrolScript @()
        Assert-True ($rCheck.Code -eq 0 -and $rCheck.Out -match 'HATA=0') ('Arşivleme sonrası sablon-kontrol hata verdi: ' + $rCheck.Out)
    }

    Invoke-Scenario 'B4 Güncelle: v0.3.8 eski kurulum v0.4.0 betiklerini alır ve yeni AGENTS.md ortak kısmına geçer' {
        $oldPkg = Join-Path $runRoot 'b4-v038-paket'
        New-PackageCopy $oldPkg
        $oldVerObj = [IO.File]::ReadAllText((Join-Path $oldPkg 'surum.json'), $utf8NoBom) | ConvertFrom-Json
        $oldVerObj.version = '0.3.8'
        $oldVerObj.copyFiles = @($oldVerObj.copyFiles | Where-Object { -not $_.target.StartsWith('docs/kurallar/betikler/') })
        Write-TextNoBom (Join-Path $oldPkg 'surum.json') ((ConvertTo-Json -InputObject $oldVerObj -Depth 8) + "`n")
        $oldRulesPath = Join-Path $oldPkg 'genel\KURALLAR.md'
        Write-TextNoBom $oldRulesPath ([IO.File]::ReadAllText($oldRulesPath, $utf8NoBom).Replace('# Çalışma kuralları', '# Çalışma kuralları (v038 sim)'))

        $b4Target = Join-Path $runRoot 'b4-hedef'
        $ins = Invoke-Kur $b4Target (Join-Path $oldPkg 'kur.ps1')
        Assert-True ($ins.Code -eq 0) ('B4 eski kurulum başarısız: ' + $ins.Err)
        # Özel kural ve dolu DURUM ekle
        $b4Agents = Join-Path $b4Target 'AGENTS.md'
        Write-TextNoBom $b4Agents ([IO.File]::ReadAllText($b4Agents, $utf8NoBom) + "- B4 ozel kural korunur.`n")
        $tailBefore = (Read-AgentsParts $b4Agents).TailBase64
        $b4Durum = Join-Path $b4Target 'docs\DURUM.md'
        Write-TextNoBom $b4Durum "# Durum`n- Son güncelleme: 2026-12-01`n- Aktif aşama: Aşama 1`n"
        $durumHash = Get-FileSha $b4Durum

        $upd = Invoke-Guncelle $b4Target -Apply
        Assert-True ($upd.Code -eq 0) ('B4 güncellemesi başarısız: ' + $upd.Out + ' ' + $upd.Err)
        Assert-True (Test-Path -LiteralPath (Join-Path $b4Target 'docs\kurallar\betikler\sablon-kontrol.ps1') -PathType Leaf) 'sablon-kontrol.ps1 eklenmemiş.'
        Assert-True (Test-Path -LiteralPath (Join-Path $b4Target 'docs\kurallar\betikler\arsivle.ps1') -PathType Leaf) 'arsivle.ps1 eklenmemiş.'
        Assert-True ((Read-AgentsParts $b4Agents).TailBase64 -ceq $tailBefore) 'B4 özel kurallar bozulmuş.'
        Assert-True ((Get-FileSha $b4Durum) -eq $durumHash) 'B4 dolu DURUM.md değişmiş.'
        $rCheck = Invoke-ChildScript (Join-Path $b4Target 'docs\kurallar\betikler\sablon-kontrol.ps1') @()
        Assert-True ($rCheck.Code -eq 0) ('B4 yükseltme sonrası sablon-kontrol hata verdi: ' + $rCheck.Out)
    }

    Invoke-Scenario 'B5 Betikler: sablon-kontrol planlama, doğrulama ve inceleme izlerini zorunlu kılar' {
        $t = Join-Path $runRoot 'b5-iz'
        $ins = Invoke-Kur $t
        Assert-True ($ins.Code -eq 0) ('B5 kurulumu başarısız: ' + $ins.Err)
        $header = "| No | Kapsam | Kabul ölçütü | Doğrulama | İnceleme | İlgili kaynaklar | Durum |`n|---|---|---|---|---|---|---|"
        $rows = @(
            '| 2.1 | Ana | Alt satırlar doğrulanır | test | Yok | 2.1.1 | Planlandı |',
            '| 2.1.1 | Alt | Hata yoksa geçer | test | Yok | src | Planlandı |',
            '| 2.2 | Bölümsüz | Hata yoksa geçer | test | Yok | src | Uygulanıyor |',
            '| 2.3 | Taramasız | Hata yoksa geçer | test | Yok | src | Planlandı |',
            '| 2.4 | Kanıtsız | Hata yoksa geçer | test | Yok | src | Doğrulandı |',
            '| 2.5 | İncelemesiz | Hata yoksa geçer | test | Zorunlu — veri | src | Doğrulandı |',
            '| 2.6 | Hafif | Hata yoksa geçer | test | Hafif — ortak kod | src | Doğrulandı |',
            '| 2.7 | Tam | Hata yoksa geçer | test | Zorunlu — veri | src | Doğrulandı |'
        )
        $planPath = Join-Path $t 'docs\aktif-asama\PLAN.md'
        $planText = [IO.File]::ReadAllText($planPath, $utf8NoBom)
        Assert-True ($planText.Contains($header)) 'B5 PLAN.md şablonunda alt adım tablo başlığı bulunamadı.'
        Write-TextNoBom $planPath ($planText.Replace($header, $header + "`n" + ($rows -join "`n")))
        # 2.2 için yalnız 2.2.1 başlığı var (yanlış eşleşme kabul edilmez); 2.3 bölümünde "Kapsam taraması" yok.
        $tasarimPath = Join-Path $t 'docs\aktif-asama\TASARIM.md'
        Write-TextNoBom $tasarimPath ([IO.File]::ReadAllText($tasarimPath, $utf8NoBom) + "`n### 2.1.1 — alt`n- Kapsam taraması: yok`n`n### 2.2.1 — yanlış eşleşme`n- Kapsam taraması: yok`n`n### 2.3 — taramasız`n- Etkilenen dosya/arayüzler: src`n")
        # 2.4 kaydı yok; 2.5 incelemesi yapılamadı; 2.6 inceleme satırı yok; 2.7 tam.
        $gunlukPath = Join-Path $t 'docs\aktif-asama\GUNLUK.md'
        Write-TextNoBom $gunlukPath ([IO.File]::ReadAllText($gunlukPath, $utf8NoBom) + "`n## 2026-12-02 10:00 — 2.5 riskli`n- Doğrulama: geçti.`n- İnceleme: yapılamadı (alt ajan yok).`n`n## 2026-12-02 11:00 — 2.6 hafif`n- Doğrulama: geçti.`n`n## 2026-12-02 12:00 — 2.7 tam`n- Doğrulama: geçti.`n- İnceleme: Zorunlu, yapıldı; bulgu yok.`n")
        $res = Invoke-ChildScript (Join-Path $t 'docs\kurallar\betikler\sablon-kontrol.ps1') @()
        Assert-True ($res.Code -eq 1) ('İhlallerde çıkış kodu 1 olmalı: ' + $res.Out)
        foreach ($p in @('HATA \[TASARIM\][^\r\n]*PLAN\.md 2\.2 satırı', 'HATA \[TASARIM\][^\r\n]*### 2\.3 bölümünde "- Kapsam taraması:"', 'HATA \[GUNLUK\][^\r\n]*2\.4 Doğrulandı', 'HATA \[INCELEME\][^\r\n]*2\.5 Zorunlu', 'UYARI \[INCELEME\][^\r\n]*2\.6 Hafif')) {
            Assert-True ($res.Out -match $p) ('Beklenen bulgu yok (' + $p + '): ' + $res.Out)
        }
        # Ana satır 2.1 (alt satırı var), 2.1.1 (tam bölüm) ve 2.7 (tam kayıt) bulgu almaz.
        foreach ($p in @('PLAN\.md 2\.1 satırı', '### 2\.1 ', '### 2\.1\.1 ', ': 2\.1\.1 ', ': 2\.7 ')) {
            Assert-True ($res.Out -notmatch ('(HATA|UYARI) \[[A-Z]+\][^\r\n]*' + $p)) ('Geçerli satır bulgu almış (' + $p + '): ' + $res.Out)
        }
        # Beklenen: 4 HATA (2.2, 2.3, 2.4, 2.5) ve 1 UYARI (2.6); fazlası yanlış pozitiftir.
        Assert-True ($res.Out -match 'HATA=4 UYARI=1') ('Beklenmeyen bulgu sayısı: ' + $res.Out)
    }

    Invoke-Scenario 'B6 Betikler: sablon-kontrol içi boş ve yapılmamış kaydı reddeder, farklı biçimli dürüst kaydı kabul eder' {
        $t = Join-Path $runRoot 'b6-kayit'
        $ins = Invoke-Kur $t
        Assert-True ($ins.Code -eq 0) ('B6 kurulumu başarısız: ' + $ins.Err)
        $header = "| No | Kapsam | Kabul ölçütü | Doğrulama | İnceleme | İlgili kaynaklar | Durum |`n|---|---|---|---|---|---|---|"
        $rows = @(
            '| 3.1 | Boş tarama | Hata yoksa geçer | test | Yok | src | Planlandı |',
            '| 3.2 | Kalın tarama | Hata yoksa geçer | test | Yok | src | Planlandı |',
            '| 3.3 | Yapılmamış inceleme | Hata yoksa geçer | test | Zorunlu — veri | src | Doğrulandı |',
            '| 3.4 | Yalnız katman | Hata yoksa geçer | test | Zorunlu — veri | src | Doğrulandı |',
            '| 3.5 | Kendi kontrolü | Hata yoksa geçer | test | Zorunlu — veri | src | Doğrulandı |',
            '| 3.6 | Boş hafif | Hata yoksa geçer | test | Hafif — ortak kod | src | Doğrulandı |',
            '| 3.7 | Başarısız test | Hata yoksa geçer | test | Yok | src | Doğrulandı |',
            '| `3.8` | Ters tırnaklı `a|b` | Hata yoksa geçer | test | `Zorunlu` — veri | src | `Doğrulandı` |',
            '| 3.9 | Kalın inceleme | Hata yoksa geçer | test | **Zorunlu** — veri | src | **Doğrulandı** |',
            '| 3.10 | Düzeltilmiş test | Hata yoksa geçer | test | Yok | src | Doğrulandı |',
            '| 3.11 | Kabul edilmiş sonuç | Hata yoksa geçer | test | Yok | src | [Doğrulandı](GUNLUK.md) |'
        )
        $planPath = Join-Path $t 'docs\aktif-asama\PLAN.md'
        $planText = [IO.File]::ReadAllText($planPath, $utf8NoBom)
        Assert-True ($planText.Contains($header)) 'B6 PLAN.md şablonunda alt adım tablo başlığı bulunamadı.'
        Write-TextNoBom $planPath ($planText.Replace($header, $header + "`n" + ($rows -join "`n")))
        $tasarimExtra = @'

### 3.1 — boş tarama
- Kapsam taraması:
- Varsayımlar: yok

### `3.2` — kalın tarama
* **Kapsam taraması:** `Get-Ornek` arandı; ek yer yok
'@
        $gunlukExtra = @'

## 2026-12-03 10:00 — 3.3 yapılmamış inceleme
- Doğrulama: 5 geçti.
- İnceleme: Zorunlu; yapılmadı.

## 2026-12-03 10:10 — 3.4 yalnız katman
- Doğrulama: 5 geçti.
- İnceleme: Zorunlu

## 2026-12-03 10:20 — 3.5 kendi kontrolü
- Doğrulama: 5 geçti.
- İnceleme: Bağımsız inceleme yapılmadı; kendi kontrolüm yapıldı.

## 2026-12-03 10:30 — 3.6 boş hafif
- Doğrulama: 5 geçti.
- İnceleme: Hafif

## 2026-12-03 10:40 — 3.7 başarısız test
- Doğrulama: `test` çalıştı, 12 test başarısız (sonra düzeltilecek).

## 2026-12-03 10:50 — `3.8` ters tırnaklı
- Doğrulama: 5 geçti.
- İnceleme: `Zorunlu`; yapıldı; bulgu yok.

## 2026-12-03 11:00 — 3.9 kalın
* **Doğrulama:** 5 başarısız giriş denemesinde hesap kilitlendi; 8 geçti.
* **İnceleme:** yapıldı. Önemli bulgu olmadığı için ikinci inceleme yapılmadı.

## 2026-12-03 11:10 — 3.10 ilk kayıt
- Doğrulama: 3 test başarısız.

## 2026-12-03 11:20 — 3.10 düzeltme
- Doğrulama: 15 geçti, 0 başarısız.

## 2026-12-03 11:30 — 3.11 kabul edilmiş sonuç
- Doğrulama: 2 başarısız, 13 geçti; kullanıcı kabul etti (K-045).
'@
        $tasarimPath = Join-Path $t 'docs\aktif-asama\TASARIM.md'
        Write-TextNoBom $tasarimPath ([IO.File]::ReadAllText($tasarimPath, $utf8NoBom) + $tasarimExtra.Replace("`r`n", "`n") + "`n")
        $gunlukPath = Join-Path $t 'docs\aktif-asama\GUNLUK.md'
        Write-TextNoBom $gunlukPath ([IO.File]::ReadAllText($gunlukPath, $utf8NoBom) + $gunlukExtra.Replace("`r`n", "`n") + "`n")
        $res = Invoke-ChildScript (Join-Path $t 'docs\kurallar\betikler\sablon-kontrol.ps1') @()
        Assert-True ($res.Code -eq 1) ('İhlallerde çıkış kodu 1 olmalı: ' + $res.Out)
        foreach ($p in @('HATA \[TASARIM\][^\r\n]*### 3\.1 bölümünde "Kapsam taraması" boş', 'HATA \[INCELEME\][^\r\n]*: 3\.3 Zorunlu', 'HATA \[INCELEME\][^\r\n]*: 3\.4 Zorunlu', 'UYARI \[INCELEME\][^\r\n]*: 3\.5 Zorunlu', 'UYARI \[INCELEME\][^\r\n]*: 3\.6 Hafif', 'HATA \[GUNLUK\][^\r\n]*: 3\.7 Doğrulandı ama son test sonucu "12 test başarısız"')) {
            Assert-True ($res.Out -match $p) ('Beklenen bulgu yok (' + $p + '): ' + $res.Out)
        }
        Assert-True ($res.Out -notmatch '(HATA|UYARI) \[[A-Z]+\][^\r\n]*(: |### |PLAN\.md )3\.(2|8|9|10|11)\b') ('Dürüst kayıt bulgu almış: ' + $res.Out)
        Assert-True ($res.Out -match 'HATA=4 UYARI=2') ('Beklenmeyen bulgu sayısı: ' + $res.Out)
    }

    Invoke-Scenario 'B7 Betikler: sablon-kontrol haritaya dokunulmadan değişen dosyaları bilgi olarak listeler' {
        if ($null -eq (Get-Command git -ErrorAction SilentlyContinue)) { Skip-Scenario 'git bulunamadı.' }
        $t = Join-Path $runRoot 'b7-harita'
        $ins = Invoke-Kur $t
        Assert-True ($ins.Code -eq 0) ('B7 kurulumu başarısız: ' + $ins.Err)
        $kontrolScript = Join-Path $t 'docs\kurallar\betikler\sablon-kontrol.ps1'
        New-Item -ItemType Directory -Force -Path (Join-Path $t 'src') | Out-Null
        Write-TextNoBom (Join-Path $t 'src\a.txt') "bir`n"
        Write-TextNoBom (Join-Path $t 'src\çizim.txt') "bir`n"
        $null = Invoke-TestGit $t @('init', '-q')
        $null = Invoke-TestGit $t @('add', '-A')
        $null = Invoke-TestGit $t @('commit', '-q', '-m', 'ilk')
        $first = @(Invoke-TestGit $t @('rev-parse', '--short=7', 'HEAD'))[0].ToString().Trim()
        $r1 = Invoke-ChildScript $kontrolScript @()
        Assert-True ($r1.Code -eq 0 -and -not $r1.Out.Contains('HARITA')) ('Harita güncelken bilgi satırı çıktı: ' + $r1.Out)

        # Haritasız kod değişikliği listelenir; belge değişikliği listelenmez, hata veya uyarı sayılmaz.
        Write-TextNoBom (Join-Path $t 'src\a.txt') "iki`n"
        New-Item -ItemType Directory -Force -Path (Join-Path $t '@tip') | Out-Null
        Write-TextNoBom (Join-Path $t '@tip\b.txt') "bir`n"
        Write-TextNoBom (Join-Path $t 'README.md') "# Deneme`n"
        $null = Invoke-TestGit $t @('add', '-A')
        $null = Invoke-TestGit $t @('commit', '-q', '-m', 'haritasız')
        $r2 = Invoke-ChildScript $kontrolScript @()
        Assert-True ($r2.Code -eq 0 -and $r2.Out -match ('BİLGİ \[HARITA\][^\r\n]*' + $first + ' sonrasında[^\r\n]*2 dosya değişti: @tip/b\.txt, src/a\.txt\.')) ('Haritasız değişiklik listelenmemiş: ' + $r2.Out)
        Assert-True ($r2.Out -match 'HATA=0 UYARI=0') ('Bilgi satırı hata veya uyarı sayılmış: ' + $r2.Out)

        # Kayıtlı commit esas alınır; haritayla birlikte değişen dosya listelenmez.
        $projePath = Join-Path $t 'docs\PROJE.md'
        $projeText = [IO.File]::ReadAllText($projePath, $utf8NoBom)
        Assert-True ($projeText.Contains('- Son doğrulanan commit: Henüz yok.')) 'B7 PROJE.md şablonunda "Son doğrulanan commit" satırı bulunamadı.'
        Write-TextNoBom $projePath ($projeText.Replace('- Son doğrulanan commit: Henüz yok.', '- Son doğrulanan commit: `' + $first + '` (deneme)'))
        Write-TextNoBom (Join-Path $t 'src\çizim.txt') "iki`n"
        $null = Invoke-TestGit $t @('add', '-A')
        $null = Invoke-TestGit $t @('commit', '-q', '-m', 'haritayla')
        $r3 = Invoke-ChildScript $kontrolScript @()
        Assert-True ($r3.Out -match '2 dosya değişti: @tip/b\.txt, src/a\.txt\.' -and -not $r3.Out.Contains('çizim')) ('Kayıtlı commit veya haritayla değişen dosya yanlış ele alındı: ' + $r3.Out)

        # Sonradan geri alınan değişiklik listeden düşer; Türkçe dosya adı okunur yazılır.
        Write-TextNoBom (Join-Path $t 'src\a.txt') "bir`n"
        Remove-Item -LiteralPath (Join-Path $t '@tip\b.txt') -Force
        Write-TextNoBom (Join-Path $t 'src\çizim.txt') "üç`n"
        $null = Invoke-TestGit $t @('add', '-A')
        $null = Invoke-TestGit $t @('commit', '-q', '-m', 'geri al')
        $r4 = Invoke-ChildScript $kontrolScript @()
        Assert-True ($r4.Out -match '1 dosya değişti: src/çizim\.txt\.') ('Geri alınan veya Türkçe adlı dosya yanlış listelendi: ' + $r4.Out)
    }

    Invoke-Scenario 'B8 Betikler: arsivle.ps1 biçimli kapsamı, çift ters tırnaklı kodu ve kod bloğundaki örnek satırı doğru okur' {
        $t = Join-Path $runRoot 'b8-tablo'
        $ins = Invoke-Kur $t
        Assert-True ($ins.Code -eq 0) ('B8 kurulumu başarısız: ' + $ins.Err)
        $aktif = Join-Path $t 'docs\aktif-asama'
        $planHeader = "| No | Kapsam | Kabul ölçütü | Doğrulama | İnceleme | İlgili kaynaklar | Durum |`n|---|---|---|---|---|---|---|"
        $planPath = Join-Path $aktif 'PLAN.md'
        $planText = [IO.File]::ReadAllText($planPath, $utf8NoBom)
        Assert-True ($planText.Contains($planHeader)) 'B8 PLAN.md şablonunda alt adım tablo başlığı bulunamadı.'
        Write-TextNoBom $planPath ($planText.Replace($planHeader, $planHeader + "`n" + '| 1.1 | ``a | b`` ayrımı | Hata yoksa geçer | \` işareti | Yok | `src` | Doğrulandı |'))
        Write-TextNoBom (Join-Path $aktif 'OZET.md') "# Aşama 1 Özeti`n- Sonuç: Tamamlandı.`n"
        $gunlukPath = Join-Path $aktif 'GUNLUK.md'
        Write-TextNoBom $gunlukPath ([IO.File]::ReadAllText($gunlukPath, $utf8NoBom) + "`n## 2026-12-01 10:00 — 1.1 ayrım`n- Doğrulama: test geçti.`n`n## 2026-12-01 11:00 — Aşama 1 kapanış kontrolü`n- Testler: test geçti.`n- Kapanış ölçütleri: karşılandı.`n")

        $rowsBefore = @(
            '| K-001 | Biçimli kapsam | Aşama **1** | Geçerli | aşama | kurulum |',
            '| K-002 | Alt çizgili kapsam | __Aşama 1__ | Geçerli | aşama | kurulum |',
            '| K-003 | Başka aşama | [Aşama 2](notlar/Aşama 1.md) | Geçerli | aşama | kurulum |',
            '| K-004 | ``a | b`` ayrımı | Aşama 1 | Geçerli | aşama | ``c|d`` |',
            '| K-005 | \` işareti | Aşama 1 | `Geçerli` | aşama | metin |'
        )
        $exampleRow = '| K-999 | Örnek | Aşama 1 | Geçerli | aşama | örnek |'
        $stageKararPath = Join-Path $aktif 'KARARLAR.md'
        $stageRecords = (1..5 | ForEach-Object { "`n## K-00$_ — 2026-12-01 — Deneme kararı`n- Karar: Deneme.`n" }) -join ''
        Write-TextNoBom $stageKararPath ([IO.File]::ReadAllText($stageKararPath, $utf8NoBom) + $stageRecords)
        $kararPath = Join-Path $t 'docs\KARARLAR.md'
        $kararText = [IO.File]::ReadAllText($kararPath, $utf8NoBom)
        $dizinHeader = "| No | Başlık | Kapsam | Durum | Tam metin | Konu |`n|---|---|---|---|---|---|"
        Assert-True ($kararText.Contains($dizinHeader)) 'B8 KARARLAR.md şablonunda karar dizini başlığı bulunamadı.'
        # Örnek satır karar dizini bölümünün içinde ama kod bloğundadır; gerçek karar değildir.
        Write-TextNoBom $kararPath ($kararText.Replace($dizinHeader, '```text' + "`n" + $exampleRow + "`n" + '```' + "`n`n" + $dizinHeader + "`n" + ($rowsBefore -join "`n")))

        $res = Invoke-ChildScript (Join-Path $t 'docs\kurallar\betikler\arsivle.ps1') @('-AsamaNo', '1', '-KisaAd', 'temel', '-Uygula')
        Assert-True (Test-Path -LiteralPath (Join-Path $t 'docs\arsiv\01-temel\PLAN.md') -PathType Leaf) ('Tamamlanmış aşama arşivlenmedi: ' + $res.Out + ' ' + $res.Err)
        $lines = [IO.File]::ReadAllText($kararPath, $utf8NoBom) -split "`n"
        $link = '[arşiv](arsiv/01-temel/KARARLAR.md)'
        $wrong = @(@(
            ('| K-001 | Biçimli kapsam | Aşama **1** | Geçerli | ' + $link + ' | kurulum |'),
            ('| K-002 | Alt çizgili kapsam | __Aşama 1__ | Geçerli | ' + $link + ' | kurulum |'),
            $rowsBefore[2],
            ('| K-004 | ``a | b`` ayrımı | Aşama 1 | Geçerli | ' + $link + ' | ``c|d`` |'),
            ('| K-005 | \` işareti | Aşama 1 | `Geçerli` | ' + $link + ' | metin |'),
            $exampleRow
        ) | Where-Object { $lines -cnotcontains $_ })
        Assert-True ($wrong.Count -eq 0) ('Beklenen dizin satırı yok: ' + ($wrong -join ' // ') + ' Dosyadaki satırlar: ' + (@($lines | Where-Object { $_ -match '^\| K-' }) -join ' // '))
        # K-003 2. aşamaya aittir; metni bu denemede 1. aşamayla taşındığı için son tarama yalnız onu bildirir.
        Assert-True ($res.Code -eq 1 -and $res.Out -match 'HATA \[KARAR\][^\r\n]*K-003 için "aşama"' -and $res.Out -match 'HATA=1 UYARI=0') ('Arşivleme sonrası tarama beklenenden farklı: ' + $res.Out + ' ' + $res.Err)
    }

} finally {
    # Yalnız bu çalıştırmanın kendi oluşturduğu kök klasör silinir.
    foreach ($junction in $cleanupJunctions) { if (Test-Path -LiteralPath $junction) { try { [IO.Directory]::Delete($junction) } catch { } } }
    foreach ($locked in $cleanupLocked) { if (Test-Path -LiteralPath $locked) { $null = & icacls.exe $locked '/remove:d' '*S-1-1-0' } }
    $safeToRemove = $runRoot.StartsWith($tempBase + '\ai-sablon-smoke-', [StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $runRoot)
    if ($KeepTemp) { Write-Output ('Geçici klasör korundu: ' + $runRoot) }
    elseif ($safeToRemove) { Remove-Item -LiteralPath $runRoot -Recurse -Force }
}

Write-Output ('Toplam: geçti={0} kaldı={1} atlandı={2}' -f $counts.pass, $counts.fail, $counts.skip)
if ($counts.fail -gt 0) { exit 1 }
exit 0
