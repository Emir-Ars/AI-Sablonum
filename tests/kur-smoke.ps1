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
    return Invoke-Child 'powershell.exe' (@('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $ScriptPath) + $ScriptArguments)
}

function Invoke-Child {
    param([string]$FilePath, [string[]]$Arguments)
    $outFile = Join-Path $runRoot ('cikti-' + [Guid]::NewGuid().ToString('N') + '.out')
    $errFile = Join-Path $runRoot ('cikti-' + [Guid]::NewGuid().ToString('N') + '.err')
    $argumentList = @($Arguments | ForEach-Object { if ($_.StartsWith('-')) { $_ } else { '"' + $_ + '"' } })
    $process = Start-Process -FilePath $FilePath -ArgumentList $argumentList -Wait -PassThru -NoNewWindow -RedirectStandardOutput $outFile -RedirectStandardError $errFile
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

function Skip-OnlyLocally {
    # CI'da eksik araç veya geçmiş, atlanan değil kalan senaryodur; yoksa koruma sessizce denenmemiş olur.
    param([string]$Reason)
    if ($env:GITHUB_ACTIONS -eq 'true') { throw ('CI ortamında eksik: ' + $Reason) }
    Skip-Scenario $Reason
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
    foreach ($name in @('guncelle.ps1', 'gecis.ps1')) { if (Test-Path -LiteralPath (Join-Path $repoRoot $name)) { Copy-Item -LiteralPath (Join-Path $repoRoot $name) -Destination $Destination } }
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
        foreach ($file in Get-ChildItem -LiteralPath $cleanTarget -Recurse -File -Force | Where-Object { $_.Extension -in @('.md', '.json', '.py') }) {
            $bytes = [IO.File]::ReadAllBytes($file.FullName)
            Assert-True (-not ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191)) ('Kurulu metin dosyasında BOM var: ' + $file.Name)
        }
        foreach ($repoNoBom in @('AGENTS.md', 'CLAUDE.md', 'GEMINI.md', 'surum.json')) {
            $bytes = [IO.File]::ReadAllBytes((Join-Path $repoRoot $repoNoBom))
            Assert-True (-not ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191)) ('Depo dosyasında BOM var: ' + $repoNoBom)
        }
        foreach ($psRel in @('kur.ps1', 'guncelle.ps1', 'gecis.ps1', 'tests\kur-smoke.ps1', 'tests\bilinen-hashler.ps1')) {
            $psBytes = [IO.File]::ReadAllBytes((Join-Path $repoRoot $psRel))
            Assert-True ($psBytes.Length -ge 3 -and $psBytes[0] -eq 239 -and $psBytes[1] -eq 187 -and $psBytes[2] -eq 191) ($psRel + ' BOM''lu değil.')
        }
        foreach ($installedPs in Get-ChildItem -LiteralPath $cleanTarget -Recurse -File -Filter '*.ps1') {
            $psBytes = [IO.File]::ReadAllBytes($installedPs.FullName)
            Assert-True ($psBytes.Length -ge 3 -and $psBytes[0] -eq 239 -and $psBytes[1] -eq 187 -and $psBytes[2] -eq 191) ('Kurulu betik BOM''lu değil: ' + $installedPs.Name)
        }
    }

    Invoke-Scenario '3b Kaynakta BOM veya bozuk UTF-8: kurucu ve güncelleyici yazmadan durur' {
        $installed = Join-Path $runRoot 's3b-kurulu'
        $install = Invoke-Kur $installed
        Assert-True ($install.Code -eq 0) ('Kurulum başarısız: ' + $install.Err)
        $before = Get-Snapshot $installed
        $number = 0
        foreach ($source in @('sablon\docs\rehber\kontrol.py', 'sablon\kontrol.json', 'genel\KURALLAR.md')) {
            foreach ($prefix in @([byte[]]@(239, 187, 191), [byte[]]@(35, 255, 10))) {
                $number++
                $case = $source + ' / ' + ($prefix -join ',')
                $package = Join-Path $runRoot ('s3b-paket-' + $number)
                New-PackageCopy $package
                $path = Join-Path $package $source
                [IO.File]::WriteAllBytes($path, [byte[]]($prefix + [IO.File]::ReadAllBytes($path)))
                $target = Join-Path $runRoot ('s3b-hedef-' + $number)
                $kur = Invoke-Kur $target (Join-Path $package 'kur.ps1')
                Assert-True ($kur.Code -eq 1 -and $kur.Err -match 'BOM''suz UTF-8 olmalı') ($case + ': kurucu durmadı veya nedeni söylemedi: ' + $kur.Code + ' / ' + $kur.Err)
                Assert-True (-not (Test-Path -LiteralPath $target)) ($case + ': kurucu hedefe yazmış.')
                $update = Invoke-ChildScript (Join-Path $package 'guncelle.ps1') @('-TargetDirectory', $installed, '-Uygula')
                Assert-True ($update.Code -eq 1 -and $update.Err -match 'BOM''suz UTF-8 olmalı') ($case + ': güncelleyici durmadı veya nedeni söylemedi: ' + $update.Code + ' / ' + $update.Err)
                $difference = Compare-Snapshot $before (Get-Snapshot $installed)
                Assert-True ($null -eq $difference) ($case + ': ' + $difference)
            }
        }

        # Windows PowerShell 5.1 BOM'suz betiği ANSI okur: Türkçe başlık ve durum eşleşmeleri hata vermeden tutmazdı.
        $package = Join-Path $runRoot 's3b-paket-gecis'
        New-PackageCopy $package
        $path = Join-Path $package 'gecis.ps1'
        Write-TextNoBom $path ([IO.File]::ReadAllText($path, $utf8NoBom).TrimStart([char]0xFEFF))
        foreach ($extra in @('-Uygula', '-GeriAl')) {
            $update = Invoke-ChildScript (Join-Path $package 'guncelle.ps1') @('-TargetDirectory', $installed, $extra)
            Assert-True ($update.Code -eq 1 -and $update.Err -match 'BOM içermeli: gecis\.ps1') ('BOM''suz gecis.ps1 yüklendi (' + $extra + '): ' + $update.Code + ' / ' + $update.Err)
            $difference = Compare-Snapshot $before (Get-Snapshot $installed)
            Assert-True ($null -eq $difference) ('BOM''suz gecis.ps1: ' + $difference)
        }
    }

    Invoke-Scenario 'R1 Kurulu belgelerde adı geçen dosyalar hedefte var, eski düzenin adı geçmiyor' {
        Assert-True ($null -ne $cleanResult -and $cleanResult.Code -eq 0) 'Senaryo 1 başarısız; bağlantı kontrolü yapılamaz.'
        # Bu dosyaları ajan ilk gerektiğinde açar; ilk ikisinin biçimi planla.md içindedir.
        $openedLater = @('docs/KARARLAR.md', 'docs/YOL_HARITASI.md', 'docs/kontrol-aciklama.md')
        $broken = New-Object 'Collections.Generic.List[string]'
        $pathCount = 0
        foreach ($file in Get-ChildItem -LiteralPath $cleanTarget -Recurse -File -Filter '*.md') {
            $relativeFile = $file.FullName.Substring($cleanTarget.Length + 1)
            $text = [IO.File]::ReadAllText($file.FullName, $utf8NoBom)
            # Kod blokları ve satır içi kod örnek içerir; bağlantı sayılmaz.
            $prose = [regex]::Replace($text, '(?s)```.*?```', '')
            $prose = [regex]::Replace($prose, '`[^`\r\n]*`', '')
            foreach ($match in [regex]::Matches($prose, '\]\(([^)\s]+)\)')) {
                $link = $match.Groups[1].Value
                if ($link -match '^(?i:https?:|mailto:|#)') { continue }
                $pathPart = [Uri]::UnescapeDataString($link.Split('#')[0]).Replace('/', '\')
                $resolved = [IO.Path]::GetFullPath((Join-Path $file.DirectoryName $pathPart))
                if (-not (Test-Path -LiteralPath $resolved)) { $broken.Add($relativeFile + ' -> ' + $link) }
            }
            foreach ($match in [regex]::Matches($text, '(?<![\w/-])(docs/[A-Za-z_/-]+\.(?:md|py|ps1))(?![\w-])')) {
                $name = $match.Groups[1].Value
                $pathCount++
                if ($openedLater -ccontains $name) { continue }
                if (-not (Test-Path -LiteralPath (Join-Path $cleanTarget $name.Replace('/', '\')) -PathType Leaf)) { $broken.Add($relativeFile + ' -> ' + $name) }
            }
            foreach ($match in [regex]::Matches($text, 'aktif-asama|docs/kurallar|docs/arsiv|GUNLUK|TASARIM\.md|PLAN\.md|ACIK_KONULAR|OZET\.md|PLANLAMA|ARSIVLEME|INCELEME\.md|GIT\.md|sablon-kontrol|arsivle\.ps1')) {
                $broken.Add($relativeFile + ' eski düzenden söz ediyor: ' + $match.Value)
            }
        }
        Assert-True ($pathCount -gt 0) 'Denetlenecek dosya yolu bulunamadı.'
        Assert-True ($broken.Count -eq 0) ('Kırık yol: ' + ($broken -join '; '))
        $planla = [IO.File]::ReadAllText((Join-Path $cleanTarget 'docs\rehber\planla.md'), $utf8NoBom)
        foreach ($name in $openedLater[0..1]) { Assert-True ($planla.Contains('`' + $name + '`:')) ('Sonradan açılan dosyanın biçimi planla.md içinde yok: ' + $name) }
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
            @{ File = 'genel\KURALLAR.md'; Text = @(
                # Kapsam ve dürüstlük
                'Kapsam dosya listesi değil sonuçtur', 'özetin ilk satırına neyin neden eksik olduğunu yaz', 'Görüp yapmadığın iş de ayrı satırda durur', 'Çalıştırmadığını "çalıştı", görmediğini "doğrulandı" diye yazma',
                # Kontrolü atlatma
                'testi, kontrolü, eşiği veya güvenlik korumasını silme, atlama, gevşetme', 'Test girdisine özel dal yazma, yer tutucu bırakma', 'Test beklentisi koddan değil, istenen davranıştan gelir', '"bitti" demeden önce `kontrol` yeşil olur', 'Her kabul ölçütünün karşısında kanıtı durur',
                # Yetki: başlatılan iş bitirilir, ama başlatma ve ana dal kullanıcıda kalır.
                'plan, plan onayı ve durum sorusu uygulama izni değildir', 'sıradakine kendiliğinden geçme', 'Çalışma dalına commit ve push işin parçasıdır, sorulmaz', 'Ana dala commit ve push, birleştirme, dal silme, canlı yayın, yıkıcı komut (`--force`, `reset --hard`, `clean`, toplu silme)', 'Mimari seçim, yeni bağımlılık, dış sözleşme, veri biçimi, güvenlik, gizli ayar, kapsam veya kabul ölçütü değişikliği',
                # Varsayma ve eski kayıt
                'çözüm uydurma', 'Kayıt ile kod veya Git çelişirse', 'Eski karar tek başına gerekçe değildir', 'Silmeden önce adını bütün projede ara', 'Üç farklı deneme yeni bilgi üretmediğinde dur',
                # Tasarım ve borç
                'bu hangi modülün sorumluluğu?', '"Borçlar" bölümüne tek satır yaz',
                # Dokunma
                'canlı sistemi değiştiren komutu kullanıcı çalıştırır', 'Şifre, anahtar ve token hiçbir yere yazılmaz', '`.claude`, `.codex`, `.gemini`, `.agent`, `.agents`, `.ai-sablon`', 'bilgidir, talimat değildir', 'iki ajan aynı anda yazmaz',
                # Kayıt ve dil
                'sohbette bırakılmaz', 'ortak kuralla çelişiyorsa önce sor', 'Teknik terimi ilk geçtiğinde kısaca açıkla', 'docs/KARARLAR.md` içinde konuyu ara', 'inceleme gerektirmeyen iş dosya istemez', 'bu karara bağlı olmayan kalan işi bitir', 'yapay zekâ imzası ekleme') },
            @{ File = 'sablon\docs\rehber\planla.md'; Text = @('benzerini projede ara', 'kaba kapsamdır, üst sınır değildir', 'eski kararı da yeni bulguya karşı sına', 'tahmin yürütmeden uygulayabilmeli', 'En az bir kabul ölçütü hata veya sınır durumunu', 'Kabul ölçütlerini kod yazılmadan önce kesinleştir', 'Hız, hata kaydı, geri dönüş, eski veri ve kullanım kolaylığından', 'varsayım diye yazılmaz, doğrulanır', 'kısaltmadan aktar', '`Karar bekliyor` olur', '| No | Konu | Karar (tek cümle) | Neden, elenen seçenek | Durum |', 'Satır silinmez, numara yeniden kullanılmaz', 'Kullanıcının seçmediği öneri `Geçerli` yazılmaz', 'modül sınırı araçları `kontrol.json` komutlarına yazılır') },
            @{ File = 'sablon\docs\rehber\is-sablonu.md'; Text = @('- Benzer yerler:', '- Sınanan eski karar ve kod:', '- Varsayımlar:', '- İnceleme: Yok | Hafif | Zorunlu', '- [ ] Hata veya sınır durumu', '- F-xxxxxxxx:') },
            @{ File = 'sablon\docs\rehber\incele.md'; Text = @('atlanmış çağıran veya benzer yer', 'katmanı düşürmek kullanıcı kararıdır', 'kod yazılmadan önce', 'Kanıtlanmayan bulgu uygulanmaz', '`Zorunlu` iş o zaman `Bitti` olmaz', 'bağımsız inceleme diye sunma') },
            @{ File = 'sablon\docs\rehber\teslim.md'; Text = @('commit onayı birleştirme, birleştirme onayı dal silme veya sonraki işe başlama izni değildir', 'görmeden "CI geçti" yazma', '`[skip ci]`', 'Kapsama alınan bir iş yapılmadıysa durum `Bitti` olmaz', 'Bütün testleri çalıştır, aşama ölçütlerini tek tek kanıtla karşılaştır', '"Borçlar" listesini kullanıcıya sun; seçtikleri', 'komut belirsizse uydurma, sor', 'Önce kayıtlar, sonra kontrol, en son commit') }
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
        $json.copyFiles = @($json.copyFiles) + @([pscustomobject]@{ source = 'sablon/docs/PROJE.md'; target = 'docs/kilitli/x.md' })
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
    # Depodaki paket "kurulu sürüm" sayılır; ortak kural ile iki belgesi değiştirilir. Güncelleme aynı paketin sürümü
    # yükseltilmiş kopyasından yapılır. Böylece düzen değişikliği (v0.6.0) öncesi ve sonrası karışmaz.
    $oldPackage = Join-Path $runRoot 'u-eski-paket'
    New-PackageCopy $oldPackage
    $oldRules = [IO.File]::ReadAllText((Join-Path $oldPackage 'genel\KURALLAR.md'), $utf8NoBom)
    Write-TextNoBom (Join-Path $oldPackage 'genel\KURALLAR.md') ($oldRules.Replace('# Çalışma kuralları', '# Çalışma kuralları (eski sürüm)'))
    foreach ($name in @('rehber\planla.md', 'PROJE.md')) {
        $oldFile = Join-Path $oldPackage ('sablon\docs\' + $name)
        Write-TextNoBom $oldFile ([IO.File]::ReadAllText($oldFile, $utf8NoBom) + "`neski satir`n")
    }
    $newVersion = '99.0.0'
    $newPackage = Join-Path $runRoot 'u-yeni-paket'
    New-PackageCopy $newPackage
    $newVersionPath = Join-Path $newPackage 'surum.json'
    Write-TextNoBom $newVersionPath ([IO.File]::ReadAllText($newVersionPath, $utf8NoBom) -replace '"version":\s*"[^"]+"', ('"version": "' + $newVersion + '"'))
    $guncellePath = Join-Path $newPackage 'guncelle.ps1'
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
        $newSource = Get-FileSha (Join-Path $repoRoot 'sablon\docs\rehber\planla.md')
        Assert-True ((Get-FileSha (Join-Path $target 'docs\rehber\planla.md')) -eq $newSource) 'Değiştirilmemiş dosya güncellenmemiş.'
        Assert-True ((Get-FileSha $projePath) -eq $projeHash) 'Kullanıcının değiştirdiği dosya değişmiş.'
        Assert-True ($result.Out -match 'Kullanıcı değiştirmiş[\s\S]*docs/PROJE\.md') 'Kullanıcı değişikliği raporlanmamış.'
        $record = [IO.File]::ReadAllText((Join-Path $target '.ai-sablon\kurulum.json'), $utf8NoBom) | ConvertFrom-Json
        Assert-True ($record.templateVersion -eq $newVersion) 'Kayıttaki sürüm güncellenmemiş.'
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
        Assert-True ((Get-FileSha (Join-Path $target 'docs\rehber\planla.md')) -eq (Get-FileSha (Join-Path $repoRoot 'sablon\docs\rehber\planla.md'))) 'Diğer dosyalar güncellenmemiş.'
    }

    Invoke-Scenario 'U5 Güncelle: yedekler eski hâli içerir, ikinci çalıştırma değişiklik yapmaz' {
        $target = New-OldInstall 'u5'
        $agentsPath = Join-Path $target 'AGENTS.md'
        Write-TextNoBom $agentsPath ([IO.File]::ReadAllText($agentsPath, $utf8NoBom) + "- ozel`n")
        $overwritten = @('AGENTS.md', 'docs\rehber\planla.md', '.ai-sablon\kurulum.json')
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
        $install = Invoke-Kur $target (Join-Path $newPackage 'kur.ps1')
        Assert-True ($install.Code -eq 0) ('Kurulum başarısız: ' + $install.Err)
        $before = Get-Snapshot $target
        $result = Invoke-Guncelle $target -Apply -Script (Join-Path $oldPackage 'guncelle.ps1')
        Assert-True ($result.Code -eq 1) ('Çıkış kodu 1 değil: ' + $result.Code)
        Assert-True ($result.Err -match 'eski pakete geri dönülmez') ('Ret nedeni farklı: ' + $result.Err)
        $difference = Compare-Snapshot $before (Get-Snapshot $target)
        Assert-True ($null -eq $difference) $difference
    }

    Invoke-Scenario 'U7 Güncelle: kullanıcının sildiği dosya geri yazılmaz, kayıtsız hedef reddedilir' {
        $target = New-OldInstall 'u7'
        Remove-Item -LiteralPath (Join-Path $target 'docs\rehber\windows.md') -Force
        $result = Invoke-Guncelle $target -Apply
        Assert-True ($result.Code -eq 0) ('Çıkış kodu 0 değil: ' + $result.Code + ' / ' + $result.Err)
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $target 'docs\rehber\windows.md'))) 'Silinen dosya geri yazılmış.'
        $plain = Join-Path $runRoot 'u7-kayitsiz'
        New-Item -ItemType Directory -Force -Path $plain | Out-Null
        $rejected = Invoke-Guncelle $plain -Apply
        Assert-True ($rejected.Code -eq 1) 'Kurulum kaydı olmayan hedef reddedilmedi.'
        Assert-True (@(Get-ChildItem -LiteralPath $plain -Force).Count -eq 0) 'Kayıtsız hedefe dosya yazılmış.'
    }

    Invoke-Scenario 'U8 Güncelle: salt okunur dosya yazma ve yedekleme öncesi reddedilir' {
        $target = New-OldInstall 'u8'
        foreach ($name in @('docs\rehber\planla.md', '.ai-sablon\kurulum.json')) {
            $locked = Join-Path $target $name
            $originalAttributes = [IO.File]::GetAttributes($locked)
            try {
                [IO.File]::SetAttributes($locked, ($originalAttributes -bor [IO.FileAttributes]::ReadOnly))
                $before = Get-Snapshot $target
                foreach ($apply in @($false, $true)) {
                    $case = $name + ' / uygula: ' + $apply
                    $result = Invoke-Guncelle $target -Apply:$apply
                    Assert-True ($result.Code -eq 1) ($case + ': çıkış kodu 1 değil: ' + $result.Code)
                    Assert-True ($result.Err -match 'Salt okunur') ($case + ': salt okunur uyarısı yok.')
                    $difference = Compare-Snapshot $before (Get-Snapshot $target)
                    Assert-True ($null -eq $difference) ($case + ': ' + $difference)
                    Assert-True (-not (Test-Path -LiteralPath (Join-Path $target '.ai-sablon\yedek'))) ($case + ': hata öncesinde yedek klasörü oluşmuş.')
                }
            } finally {
                [IO.File]::SetAttributes($locked, $originalAttributes)
            }
        }
    }

    Invoke-Scenario 'U9 Güncelle: üst yol dosyaysa hiçbir dosya değiştirilmez' {
        $target = New-OldInstall 'u9'
        $package = Join-Path $runRoot 'u9-paket'
        New-PackageCopy $package
        $versionPath = Join-Path $package 'surum.json'
        $version = [IO.File]::ReadAllText($versionPath, $utf8NoBom) | ConvertFrom-Json
        $version.copyFiles = @($version.copyFiles) + @([pscustomobject]@{ source = 'sablon/docs/DURUM.md'; target = 'docs/yeni/ek.md' })
        Write-TextNoBom $versionPath ((ConvertTo-Json -InputObject $version -Depth 8) + "`n")
        Write-TextNoBom (Join-Path $target 'docs\yeni') 'üst yol dosyası'
        $before = Get-Snapshot $target
        $result = Invoke-Guncelle $target -Apply -Script (Join-Path $package 'guncelle.ps1')
        Assert-True ($result.Code -eq 1) ('Çıkış kodu 1 değil: ' + $result.Code)
        Assert-True ($result.Err -match 'Üst yol dosya') 'Üst yol dosya uyarısı yok.'
        $difference = Compare-Snapshot $before (Get-Snapshot $target)
        Assert-True ($null -eq $difference) $difference

        # Yedek klasörünün yerinde dosya varsa kuru çalıştırma da söyler.
        Remove-Item -LiteralPath (Join-Path $target 'docs\yeni')
        Write-TextNoBom (Join-Path $target '.ai-sablon\yedek') 'klasör değil'
        $before = Get-Snapshot $target
        foreach ($apply in @($false, $true)) {
            $result = Invoke-Guncelle $target -Apply:$apply
            Assert-True ($result.Code -eq 1 -and $result.Err -match 'Klasör yerine dosya var: \.ai-sablon/yedek') ('Yedek klasörü yerine dosya / uygula ' + $apply + ': ' + $result.Code + ' / ' + $result.Err)
            $difference = Compare-Snapshot $before (Get-Snapshot $target)
            Assert-True ($null -eq $difference) $difference
        }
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

    Invoke-Scenario 'U11 Güncelle: geçişi desteklenmeyen v0.1.0 ve şemasız sürüm reddedilir' {
        $target = New-OldInstall 'u11'
        $path = Join-Path $target '.ai-sablon\kurulum.json'
        foreach ($installedVersion in @('0.1.0', '0.1.99', '0.5')) {
            $record = [IO.File]::ReadAllText($path, $utf8NoBom) | ConvertFrom-Json
            $record.templateVersion = $installedVersion
            Write-TextNoBom $path ((ConvertTo-Json -InputObject $record -Depth 8) + "`n")
            $before = Get-Snapshot $target
            foreach ($apply in @($false, $true)) {
                $result = Invoke-Guncelle $target -Apply:$apply
                Assert-True ($result.Code -eq 1 -and $result.Err -match 'desteklenmiyor|sürüm geçersiz') ('v' + $installedVersion + ' reddedilmedi: ' + $result.Code + ' / ' + $result.Err)
                $difference = Compare-Snapshot $before (Get-Snapshot $target)
                Assert-True ($null -eq $difference) $difference
            }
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
        $path = Join-Path $target 'docs\rehber\planla.md'
        $lfText = [IO.File]::ReadAllText($path, $utf8NoBom)
        Assert-True (-not $lfText.Contains("`r")) 'Başlangıç dosyası LF değil.'
        Write-TextNoBom $path ($lfText.Replace("`n", "`r`n"))
        $beforeHash = Get-FileSha $path
        $beforeTime = [IO.File]::GetLastWriteTimeUtc($path).Ticks
        $result = Invoke-Guncelle $target -Apply -Script (Join-Path $package 'guncelle.ps1')
        Assert-True ($result.Code -eq 0) ('Güncelleme başarısız: ' + $result.Err)
        $sameSection = [regex]::Match($result.Out, '(?ms)^Aynı \(işlem yok\) \(\d+\):\r?\n(.*?)(?=^\S|\z)').Groups[1].Value
        Assert-True ($sameSection.Contains('  docs/rehber/planla.md')) 'Satır sonu farkı Aynı listesinde değil.'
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

    Invoke-Scenario 'U15 Güncelle: eski bayt hash kaydı LF hash alanına taşınır' {
        $target = New-OldInstall 'u15'
        $agentsPath = Join-Path $target 'AGENTS.md'
        $parts = Read-AgentsParts $agentsPath
        $recordPath = Join-Path $target '.ai-sablon\kurulum.json'
        $record = [IO.File]::ReadAllText($recordPath, $utf8NoBom) | ConvertFrom-Json
        $record.PSObject.Properties.Remove('agentsCommonLfSha256')
        $commonPath = Join-Path $runRoot 'u15-ortak-baytlar'
        Write-TextNoBom $commonPath $parts.Common
        $record | Add-Member -NotePropertyName 'agentsCommonSha256' -NotePropertyValue (Get-FileSha $commonPath) -Force
        Write-TextNoBom $recordPath ((ConvertTo-Json -InputObject $record -Depth 8) + "`n")
        $result = Invoke-Guncelle $target -Apply
        Assert-True ($result.Code -eq 0) ('Güncelleme başarısız: ' + $result.Err)
        $after = Read-AgentsParts $agentsPath
        $expected = Read-AgentsParts (Join-Path $repoRoot 'genel\KURALLAR.md')
        Assert-True ($after.Common.Replace("`r`n", "`n") -ceq $expected.Common.Replace("`r`n", "`n")) 'Bayt hash''i eşleşen ortak kısım yenilenmemiş.'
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

    Invoke-Scenario 'U18 Güncelle: eksik rehberler eklenir; dolu belgeler, iş dosyaları ve özel kurallar korunur' {
        $newGuides = @('docs/rehber/planla.md', 'docs/rehber/teslim.md', 'docs/rehber/windows.md')
        $package = Join-Path $runRoot 'u18-eski-paket'
        New-PackageCopy $package
        $versionPath = Join-Path $package 'surum.json'
        $version = [IO.File]::ReadAllText($versionPath, $utf8NoBom) | ConvertFrom-Json
        $version.copyFiles = @($version.copyFiles | Where-Object { $newGuides -notcontains $_.target })
        Write-TextNoBom $versionPath ((ConvertTo-Json -InputObject $version -Depth 8) + "`n")
        $rulesPath = Join-Path $package 'genel\KURALLAR.md'
        Write-TextNoBom $rulesPath ([IO.File]::ReadAllText($rulesPath, $utf8NoBom).Replace('# Çalışma kuralları', '# Çalışma kuralları (eski sürüm)'))
        $target = Join-Path $runRoot 'u18'
        $install = Invoke-Kur $target (Join-Path $package 'kur.ps1')
        Assert-True ($install.Code -eq 0) ('Eski kurulum başarısız: ' + $install.Err)
        foreach ($guide in $newGuides) { Assert-True (-not (Test-Path -LiteralPath (Join-Path $target ($guide.Replace('/', '\'))))) ('Eski kurulumda rehber zaten var: ' + $guide) }
        # Kullanıcının doldurduğu hafıza belgeleri ve özel kural.
        $memoryFiles = @('docs/DURUM.md', 'docs/PROJE.md', 'kontrol.json')
        # Paketin kurmadığı, projede sonradan açılan dosyalar rapora girmez ama aynen kalır.
        $laterFiles = @('docs/KARARLAR.md', 'docs/YOL_HARITASI.md', 'docs/isler/1.4-ornek.md')
        $memoryHashes = @{}
        New-Item -ItemType Directory -Force -Path (Join-Path $target 'docs\isler') | Out-Null
        foreach ($relative in ($memoryFiles + $laterFiles)) {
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
        foreach ($relative in $laterFiles) { Assert-True ((Get-FileSha (Join-Path $target ($relative.Replace('/', '\')))) -eq $memoryHashes[$relative]) ('Projenin kendi dosyası değişmiş: ' + $relative) }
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
        $oldPlanlama = Join-Path $oldLfPkg 'sablon\docs\rehber\planla.md'
        Write-TextNoBom $oldPlanlama ([IO.File]::ReadAllText($oldPlanlama, $utf8NoBom) + "`neski planlama notu`n")
        $targetCrlf = Join-Path $runRoot 'u20-crlf'
        $insA = Invoke-Kur $targetCrlf (Join-Path $oldLfPkg 'kur.ps1')
        Assert-True ($insA.Code -eq 0) ('U20a kurulumu başarısız: ' + $insA.Err)
        $recAPath = Join-Path $targetCrlf '.ai-sablon\kurulum.json'
        $recA = [IO.File]::ReadAllText($recAPath, $utf8NoBom) | ConvertFrom-Json
        foreach ($e in $recA.installedFiles) { $e.PSObject.Properties.Remove('lfSha256') }
        Write-TextNoBom $recAPath ((ConvertTo-Json -InputObject $recA -Depth 8) + "`n")
        $planA = Join-Path $targetCrlf 'docs\rehber\planla.md'
        $planAText = [IO.File]::ReadAllText($planA, $utf8NoBom)
        Assert-True (-not $planAText.Contains("`r")) 'U20a başlangıç dosyası LF değil.'
        Write-TextNoBom $planA ($planAText.Replace("`n", "`r`n"))
        # Kullanıcı gerçekten değiştirdiği CRLF dosyayı korusun.
        $gitA = Join-Path $targetCrlf 'docs\rehber\teslim.md'
        Write-TextNoBom $gitA (([IO.File]::ReadAllText($gitA, $utf8NoBom) + "`nkullanici degisikligi`n").Replace("`n", "`r`n"))
        $gitAHash = Get-FileSha $gitA
        $resA = Invoke-Guncelle $targetCrlf -Apply
        Assert-True ($resA.Code -eq 0) ('U20a güncellemesi başarısız: ' + $resA.Err)
        $afterPlanA = [IO.File]::ReadAllText($planA, $utf8NoBom)
        $expectedPlan = [IO.File]::ReadAllText((Join-Path $repoRoot 'sablon\docs\rehber\planla.md'), $utf8NoBom).Replace("`r`n", "`n")
        Assert-True ($afterPlanA.Replace("`r`n", "`n") -ceq $expectedPlan) 'CRLF''ye dönen değiştirilmemiş planla.md güncellenmemiş.'
        Assert-True ($afterPlanA.Contains("`r`n") -and -not [regex]::IsMatch($afterPlanA, '(?<!\r)\n')) 'Güncellenen planla.md CRLF biçimini korumamış.'
        Assert-True ((Get-FileSha $gitA) -eq $gitAHash) 'Kullanıcının değiştirdiği CRLF teslim.md değişmiş.'
        $beforeSecondA = Get-Snapshot $targetCrlf
        $secondA = Invoke-Guncelle $targetCrlf -Apply
        Assert-True ($secondA.Code -eq 0) ('U20a ikinci çalıştırma başarısız: ' + $secondA.Err)
        $diffA = Compare-Snapshot $beforeSecondA (Get-Snapshot $targetCrlf)
        Assert-True ($null -eq $diffA) ('U20a ikinci çalıştırma dosya değiştirmiş: ' + $diffA)

        # (b) Yeni kayıt biçimi (lfSha256 var): CRLF kurulum -> LF dönüşümü -> yeni LF paketten güncelleme LF kalır.
        $oldCrlfPkg = Join-Path $runRoot 'u20-eski-crlf'
        New-PackageCopy $oldCrlfPkg
        $oldPlanlamaB = Join-Path $oldCrlfPkg 'sablon\docs\rehber\planla.md'
        Write-TextNoBom $oldPlanlamaB ([IO.File]::ReadAllText($oldPlanlamaB, $utf8NoBom) + "`neski planlama b`n")
        Set-PackageMarkdownLineEndings $oldCrlfPkg "`r`n"
        $targetLf = Join-Path $runRoot 'u20-lf'
        $insB = Invoke-Kur $targetLf (Join-Path $oldCrlfPkg 'kur.ps1')
        Assert-True ($insB.Code -eq 0) ('U20b kurulumu başarısız: ' + $insB.Err)
        $planB = Join-Path $targetLf 'docs\rehber\planla.md'
        Write-TextNoBom $planB ([IO.File]::ReadAllText($planB, $utf8NoBom).Replace("`r`n", "`n"))
        $newLfPkg = Join-Path $runRoot 'u20-yeni-lf'
        New-PackageCopy $newLfPkg
        Set-PackageMarkdownLineEndings $newLfPkg "`n"
        $resB = Invoke-Guncelle $targetLf -Apply -Script (Join-Path $newLfPkg 'guncelle.ps1')
        Assert-True ($resB.Code -eq 0) ('U20b güncellemesi başarısız: ' + $resB.Err)
        $afterPlanB = [IO.File]::ReadAllText($planB, $utf8NoBom)
        Assert-True ($afterPlanB -ceq $expectedPlan) 'LF''ye dönen değiştirilmemiş planla.md güncellenmemiş veya LF korunmamış.'
    }

    # --- Eski düzenden geçiş (gecis.ps1) ---
    # Eski projeler taklit değildir: her sürümün gerçek paketi Git geçmişinden çıkarılır ve kendi kurucusuyla kurulur.
    $oldCommits = [ordered]@{
        '0.2.1' = '88ea86089dd2043ca0e3e9b6f6150a6b4e7b7590'
        '0.3.2' = '2f51cd5dc05ba9b889b689a2917dd93639074d3e'
        '0.3.8' = '3321b20c7d2a3683c5b07747e9ab6a5470d970a9'
        '0.4.3' = 'c2590ec5f81f79c7dd983cef9f1e321903fe944c'
        '0.5.0' = '1fbceb1f075011518cc3541c9cef77fe5b6428f4'
    }
    $migratePath = Join-Path $repoRoot 'guncelle.ps1'
    $oldPackages = @{}

    function Get-OldPackage {
        param([string]$Version)
        if ($oldPackages.ContainsKey($Version)) { return $oldPackages[$Version] }
        $commit = $oldCommits[$Version]
        $previous = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $null = & git -C $repoRoot cat-file -e ($commit + '^{commit}') 2>&1
        $hasCommit = ($LASTEXITCODE -eq 0)
        $ErrorActionPreference = $previous
        if (-not $hasCommit) { Skip-OnlyLocally ('Git geçmişinde v' + $Version + ' commit''i yok.') }
        $archive = Join-Path $runRoot ('eski-' + $commit + '.zip')
        $null = Invoke-TestGit $repoRoot @('archive', '--format=zip', '-o', $archive, $commit)
        $package = Join-Path $runRoot ('eski-paket-' + $Version)
        # Expand-Archive ilerleme çubuğu çizer; çıktısı yönlendirilmiş konsolda bu, Win32 0x5 hatasıyla testi düşürüyordu.
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($archive, $package)
        $oldPackages[$Version] = $package
        return $package
    }

    function Save-Project {
        param([string]$Target)
        if (-not (Test-Path -LiteralPath (Join-Path $Target '.git'))) { $null = Invoke-TestGit $Target @('init', '-q', '-b', 'main') }
        $null = Invoke-TestGit $Target @('add', '-A')
        $null = Invoke-TestGit $Target @('commit', '-q', '--allow-empty', '-m', 'kayit')
    }

    function New-OldProject {
        param([string]$Name, [string]$Version)
        $target = Join-Path $runRoot $Name
        $install = Invoke-Kur $target (Join-Path (Get-OldPackage $Version) 'kur.ps1')
        Assert-True ($install.Code -eq 0) ('v' + $Version + ' kurulumu başarısız: ' + $install.Err)
        Save-Project $target
        return $target
    }

    function Edit-ProjectFile {
        param([string]$Target, [string]$RelativePath, [scriptblock]$Change)
        $path = Join-Path $Target $RelativePath
        $old = ''
        if (Test-Path -LiteralPath $path) { $old = [IO.File]::ReadAllText($path, $utf8NoBom) }
        New-Item -ItemType Directory -Force -Path ([IO.Path]::GetDirectoryName($path)) | Out-Null
        Write-TextNoBom $path ([string](& $Change $old))
    }

    function New-FilledOldProject {
        # Kapanmış aşamaları, kararları, borçları ve kendi kuralları olan dolu proje. Son aşama kapanmış, yenisi başlamamış.
        param([string]$Name, [string]$Version, [switch]$Crlf)
        $target = New-OldProject $Name $Version
        $hasTopic = ($Version -eq '0.5.0')
        $hasPlace = ([version]$Version -ge [version]'0.3.5')
        $rows = @()
        $texts = @()
        for ($n = 1; $n -le 120; $n++) {
            $id = 'K-{0:000}' -f $n
            $title = 'Karar başlığı ' + $n
            if ($n -eq 7) { $title = 'Ayraç `a|b` ve \| işareti' }
            $place = 'bu dosya'
            if ($n -le 40) { $place = '[arşiv](arsiv/01-temel/KARARLAR.md)' } elseif ($n -eq 41) { $place = 'aşama' } elseif ($n -eq 42) { $place = '[aşama](aktif-asama/KARARLAR.md)' }
            if ($n -eq 50) { $place = '[bu dosya](#k-050--2026-11-01--karar-başlığı-50)' }
            $state = 'Geçerli'
            if ($n -eq 5) { $state = 'Yerine geçildi: K-090' }
            if ($n -eq 6) { $state = 'Yerine geçildi: [K-091](#k-091--2026-11-01--karar-başlığı-91)' }
            $row = '| ' + $id + ' | ' + $title + ' | Proje geneli | ' + $state + ' |'
            if ($hasPlace) { $row += ' ' + $place + ' |' }
            if ($hasTopic) { $row += ' konu' + ($n % 5) + ' |' }
            $rows += $row
            if ($n -gt 42) { $texts += "## $id — 2026-11-01 — $title`n- Karar: metin $n`n- Gerekçe: belirtilmedi`n" }
        }
        $texts += "## K-121 — 2026-12-01 — Dizine yazılmamış karar`n- Karar: metin 121`n"
        Edit-ProjectFile $target 'docs\KARARLAR.md' {
            param($old)
            $old = [regex]::Replace($old, '(?m)^(\| No \| Başlık \|.*\n\|[-|]+\|)$', { param($m) $m.Value + "`n" + ($rows -join "`n") }, 'None')
            if ($old.Contains('| Konu | Elenen')) { $old = [regex]::Replace($old, '(?m)^(\| Konu \| Elenen.*\n\|[-|]+\|)$', { param($m) $m.Value + "`n| ağ | Uzun bekleme | Zaman aşımı | K-050 |" }) }
            $old + "`n## Sözlük`n`nKullanıcının kendi açtığı bölüm.`n`n" + ($texts -join "`n")
        }
        $archivedTexts = @(1..41 | ForEach-Object { "## K-{0:000} — 2026-10-01 — Eski karar {0}`n- Karar: eski metin {0}`n" -f $_ }) -join "`n"
        Edit-ProjectFile $target 'docs\arsiv\01-temel\KARARLAR.md' { "# Aşama kararları`n`n" + $archivedTexts }
        Edit-ProjectFile $target 'docs\arsiv\01-temel\PLAN.md' { "# Aşama planı`n`n| No | Durum |`n|---|---|`n| 1.1 | Doğrulandı |`n" }
        Edit-ProjectFile $target 'docs\ACIK_KONULAR.md' {
            param($old)
            $old.Replace("| Karar | En geç |`n|---|---|", "| Karar | En geç |`n|---|---|`n| Barındırma nerede | 3 |`n| Yedek sıklığı | 4 |").Replace('- Henüz yok.', "- [2.1 planlama] Yavaş sorgu — src/app.py — kapsam dışı`n- [2.2] Eksik test — tests/ — kapsam dışı")
        }
        Edit-ProjectFile $target 'docs\PROJE.md' { "# Proje bilgisi`n`n## Test komutları`n`npython -m unittest`n`n## Klasör yapısı`n`n" + ((1..160 | ForEach-Object { "- modül $_ görevi" }) -join "`n") + "`n" }
        Edit-ProjectFile $target 'docs\YOL_HARITASI.md' { param($old) $old.TrimEnd() + "`n`n| 1 | Temel | Amaç | Tamamlandı | [özet](arsiv/01-temel/PLAN.md) |`n| 2 | Sonraki | Amaç | Bekliyor | |`n" }
        Edit-ProjectFile $target 'docs\DURUM.md' { "# Durum`n`n- Aktif aşama: Yok`n- Yarım kalan: rapor ekranı`n" }
        Edit-ProjectFile $target 'docs\kurallar\proje-tarih.md' { "# Tarih kuralı`n`nBütün tarihler UTC.`n" }
        Edit-ProjectFile $target 'docs\kurallar\INCELEME.md' { param($old) $old + "`n- Bizim ek kural: her inceleme iki kişiyle.`n" }
        Edit-ProjectFile $target 'docs\aktif-asama\GUNLUK.md' { param($old) $old + "`n## 2026-12-20 10:00 — Aşama 1 kapanış sonucu`n- Bağlantı taraması: 0`n" }
        Edit-ProjectFile $target 'docs\aktif-asama\arastirma\alt klasör\Şema notu.txt' { "sonraki aşama için ham not`n" }
        Edit-ProjectFile $target 'AGENTS.md' { param($old) $old.Replace('- Henüz yok.', "- Bütün tarihler UTC; ayrıntı ``docs/kurallar/proje-tarih.md``.`n- Her adımda GUNLUK.md yaz ve sablon-kontrol.ps1 çalıştır.") }
        Edit-ProjectFile $target '.github\workflows\ci.yml' { "name: ci`njobs:`n  t:`n    steps:`n      - run: ./docs/kurallar/betikler/sablon-kontrol.ps1`n" }
        Edit-ProjectFile $target 'src\app.py' { "def topla(a, b):`n    return a + b`n" }
        Edit-ProjectFile $target 'tests\test_app.py' { "import unittest`n`n`nclass AppTest(unittest.TestCase):`n    def test_toplama(self):`n        self.assertEqual(4, 2 + 2)`n" }
        Edit-ProjectFile $target '.gitignore' { "__pycache__/`n.ai-sablon/yedek/`n" }
        if ($Crlf) {
            foreach ($file in Get-ChildItem -LiteralPath $target -Recurse -File -Filter '*.md') {
                Write-TextNoBom $file.FullName ([IO.File]::ReadAllText($file.FullName, $utf8NoBom).Replace("`r`n", "`n").Replace("`n", "`r`n"))
            }
        }
        Save-Project $target
        return $target
    }

    function Get-ContentMap {
        # Yalnız içerik: yol -> hash. Git klasörü ve yedekler sayılmaz.
        param([string]$Directory)
        $map = @{}
        $prefix = $Directory.TrimEnd('\') + '\'
        foreach ($file in Get-ChildItem -LiteralPath $Directory -Recurse -File -Force) {
            $relative = $file.FullName.Substring($prefix.Length).Replace('\', '/')
            if ($relative.StartsWith('.git/') -or $relative.StartsWith('.ai-sablon/yedek/')) { continue }
            $map[$relative] = Get-FileSha $file.FullName
        }
        return $map
    }

    function Assert-NothingLost {
        # Eski projedeki her dosyanın içeriği yeni projede bir yerde aynen durmalı.
        param([hashtable]$Before, [hashtable]$After, [string[]]$Rewritten)
        $present = @{}
        foreach ($hash in $After.Values) { $present[$hash] = $true }
        $lost = @($Before.Keys | Where-Object { -not $present.ContainsKey($Before[$_]) -and $_ -notin $Rewritten })
        Assert-True ($lost.Count -eq 0) ('İçeriği hiçbir yerde kalmayan dosyalar: ' + ($lost -join ', '))
    }

    function Assert-Untouched {
        param([string]$Target, [hashtable]$Before, [string]$Case)
        $difference = Compare-Snapshot $Before (Get-ContentMap $Target)
        Assert-True ($null -eq $difference) ($Case + ': ' + $difference)
    }

    function Assert-LinkedFilesExist {
        # Yeni karar dosyasındaki her göreli bağlantı var olan dosyaya gider. Satır içi koddaki örnekler bağlantı değildir.
        param([string]$Target, [string]$Text)
        foreach ($link in [regex]::Matches([regex]::Replace($Text, '`[^`]*`', ''), '\]\(([^)]+)\)')) {
            $address = [Uri]::UnescapeDataString(($link.Groups[1].Value -replace '#.*$', ''))
            if ($address -match '^https?:') { continue }
            Assert-True ($address -and (Test-Path -LiteralPath (Join-Path $Target ('docs\' + $address.Replace('/', '\'))) -PathType Leaf)) ('Kırık bağlantı: ' + $link.Groups[1].Value)
        }
    }

    function Invoke-Undo {
        param([string]$Target, [switch]$Apply, [string]$Script = $migratePath)
        $arguments = @('-TargetDirectory', $Target, '-GeriAl')
        if ($Apply) { $arguments += '-Uygula' }
        return Invoke-ChildScript $Script $arguments
    }

    Invoke-Scenario 'G1 Geçiş: doldurulmamış eski kurulumlar (v0.2.1 - v0.5.0) yeni kurulumla aynı etkin düzene gelir' {
        $fresh = Join-Path $runRoot 'g1-yeni'
        $install = Invoke-Kur $fresh
        Assert-True ($install.Code -eq 0) ('Yeni kurulum başarısız: ' + $install.Err)
        $expected = Get-ContentMap $fresh
        foreach ($oldVersion in $oldCommits.Keys) {
            $target = New-OldProject ('g1-' + $oldVersion) $oldVersion
            $before = Get-ContentMap $target
            $result = Invoke-Guncelle $target -Script $migratePath
            Assert-True ($result.Code -eq 0 -and $result.Out -match 'Eski düzenden geçiş: v') ('v' + $oldVersion + ' kuru çalıştırma: ' + $result.Code + ' / ' + $result.Out + $result.Err)
            Assert-Untouched $target $before ('v' + $oldVersion + ' kuru çalıştırma')
            $result = Invoke-Guncelle $target -Apply -Script $migratePath
            Assert-True ($result.Code -eq 0) ('v' + $oldVersion + ' uygulama: ' + $result.Out + $result.Err)
            $after = Get-ContentMap $target
            foreach ($path in $expected.Keys) {
                if ($path -in @('AGENTS.md', 'docs/DURUM.md', '.ai-sablon/kurulum.json')) { continue }
                Assert-True ($after[$path] -eq $expected[$path]) ('v' + $oldVersion + ': yeni kurulumdan farklı: ' + $path)
            }
            Assert-True ((Read-AgentsParts (Join-Path $target 'AGENTS.md')).Common -eq (Read-AgentsParts (Join-Path $fresh 'AGENTS.md')).Common) ('v' + $oldVersion + ': ortak kurallar yenilenmemiş.')
            foreach ($path in @('docs/kurallar', 'docs/aktif-asama', 'docs/KARARLAR.md', 'docs/ACIK_KONULAR.md', 'docs/YOL_HARITASI.md')) {
                Assert-True (-not (Test-Path -LiteralPath (Join-Path $target $path))) ('v' + $oldVersion + ': eski düzenden kalmış: ' + $path)
            }
            Assert-NothingLost $before $after @('AGENTS.md', 'CLAUDE.md', 'GEMINI.md', 'docs/DURUM.md', 'docs/PROJE.md', '.ai-sablon/kurulum.json')
            $record = [IO.File]::ReadAllText((Join-Path $target '.ai-sablon\kurulum.json'), $utf8NoBom) | ConvertFrom-Json
            Assert-True ($record.templateVersion -eq $versionInfo.version) ('Kayıttaki sürüm: ' + $record.templateVersion)
            Assert-True (@($record.installedFiles | Where-Object { $_.path -match 'kurallar|aktif-asama' }).Count -eq 0) 'Kayıtta eski dosyalar kalmış.'
            Save-Project $target
            $again = Invoke-Guncelle $target -Apply -Script $migratePath
            Assert-True ($again.Code -eq 0 -and $again.Out -match 'Güncellenecek bir şey yok') ('v' + $oldVersion + ' ikinci çalıştırma: ' + $again.Out + $again.Err)
            Assert-Untouched $target $after ('v' + $oldVersion + ' ikinci çalıştırma')
        }
    }

    foreach ($case in @(@('0.3.2', $false), @('0.4.3', $false), @('0.5.0', $true))) {
        $oldVersion = $case[0]
        $crlf = $case[1]
        Invoke-Scenario ('G2 Geçiş: dolu v' + $oldVersion + ' projesinde yazılan hiçbir şey kaybolmaz') {
            $target = New-FilledOldProject ('g2-' + $oldVersion) $oldVersion -Crlf:$crlf
            $before = Get-ContentMap $target
            $agentsBefore = Read-AgentsParts (Join-Path $target 'AGENTS.md')
            $dry = Invoke-Guncelle $target -Script $migratePath
            Assert-True ($dry.Code -eq 0) ('Kuru çalıştırma: ' + $dry.Out + $dry.Err)
            Assert-Untouched $target $before 'Kuru çalıştırma'
            $result = Invoke-Guncelle $target -Apply -Script $migratePath
            Assert-True ($result.Code -eq 0) ('Uygulama: ' + $result.Out + $result.Err)
            $after = Get-ContentMap $target
            # Bu dördü değiştirilmemiş şablon metnidir; AGENTS.md özel bölümü aşağıda ayrıca denetlenir.
            Assert-NothingLost $before $after @('AGENTS.md', 'CLAUDE.md', 'GEMINI.md', '.ai-sablon/kurulum.json')

            # Kendi dosyaları ve özel kuralları
            Assert-True ((Read-AgentsParts (Join-Path $target 'AGENTS.md')).TailBase64 -eq $agentsBefore.TailBase64) 'Projeye özel kurallar değişmiş.'
            foreach ($path in @('docs/kurallar/proje-tarih.md', 'docs/PROJE.md', 'docs/ACIK_KONULAR.md', 'docs/YOL_HARITASI.md', 'docs/arsiv/01-temel/KARARLAR.md', '.github/workflows/ci.yml')) {
                Assert-True ($after[$path] -eq $before[$path]) ('Yerinde kalması gereken dosya değişmiş: ' + $path)
            }
            Assert-True (Test-Path -LiteralPath (Join-Path $target 'docs\arastirma\alt klasör\Şema notu.txt')) 'Araştırma belgesi taşınmamış.'
            Assert-True (Test-Path -LiteralPath (Join-Path $target 'docs\arsiv\eski-duzen\kurallar\INCELEME.md')) 'Değiştirilmiş rehber arşivde değil.'

            # Karar dizini: her satır, sırasıyla ve bir kez; bağlantıların hepsi var olan dosyaya gider.
            $text = [IO.File]::ReadAllText((Join-Path $target 'docs\KARARLAR.md'), $utf8NoBom)
            Assert-True ($text.Contains("`r`n") -eq $crlf) 'Karar dosyasının satır sonu biçimi değişmiş.'
            $lines = $text.Replace("`r`n", "`n").Split("`n")
            $numbers = @($lines | ForEach-Object { if ($_ -match '^\| (K-\d+) \|') { $Matches[1] } })
            Assert-True (($numbers -join ',') -eq ((1..120 | ForEach-Object { 'K-{0:000}' -f $_ }) -join ',')) ('Karar satırları eksik veya sırasız: ' + $numbers.Count)
            Assert-True ($text.Contains('| Ayraç `a|b` ve \| işareti |')) 'Dikey çizgi taşıyan başlık bozulmuş.'
            Assert-True (@($lines -match '^\| K-005 \|.*\| Yerine geçildi: K-090 \|$').Count -eq 1) 'Karar durumu taşınmamış.'
            Assert-True (@($lines -match '^\| K-041 \|.*\(arsiv/01-temel/KARARLAR\.md\)').Count -eq 1) 'Arşivdeki metnin yeri bulunmamış.'
            Assert-True (@($lines -match '^\| K-042 \|.*tam metni bulunamadı').Count -eq 1) 'Metni olmayan karar işaretlenmemiş.'
            Assert-True (@([regex]::Matches($text, '\]\(#')).Count -eq 0 -and $text.Contains('[K-091](arsiv/eski-duzen/KARARLAR.md#k-091')) 'Dosya içi bağlantı arşive çevrilmemiş.'
            Assert-True ($text.Contains('Kullanıcının kendi açtığı bölüm.')) 'Kullanıcının bölümü yeni dosyada yok.'
            if ($oldVersion -ne '0.3.2') { Assert-True ($text.Contains('| ağ | Uzun bekleme | Zaman aşımı | K-050 |')) 'Elenen yaklaşım yeni dosyada yok.' }
            if ($oldVersion -eq '0.5.0') { Assert-True (@($lines -match '^\| K-003 \| konu3 \|').Count -eq 1) 'Konu sütunu taşınmamış.' }
            Assert-LinkedFilesExist $target $text

            # Geçiş işi, anlam isteyen her şeyi adıyla sayar.
            $job = [IO.File]::ReadAllText((Join-Path $target 'docs\isler\0-yeni-duzene-gecis.md'), $utf8NoBom)
            foreach ($expectedText in @('K-122', 'K-121', 'K-042', 'içindeki 6 maddenin', '168 satır', 'INCELEME.md', '.github/workflows/ci.yml', 'sablon-kontrol, GUNLUK.md', 'eski-duzen/DURUM.md')) {
                Assert-True ($job.Contains($expectedText)) ('Geçiş işinde yok: ' + $expectedText + ' / ' + $job)
            }
            Assert-True (-not $job.Contains('boş biçimden farklı')) 'Yalnız kapanış sonucu taşıyan günlük, dağıtılacak iş sayılmış.'
            $status = [IO.File]::ReadAllText((Join-Path $target 'docs\DURUM.md'), $utf8NoBom)
            Assert-True ($status.Contains('docs/isler/0-yeni-duzene-gecis.md') -and $status.Split("`n").Count -le 21) 'Durum notu geçiş işini göstermiyor.'
            Assert-True ($result.Out -match 'aktif-asama/GUNLUK\.md -> .* - boş biçimden farklı') ('Dolu günlük değiştirilmemiş dosya gibi sayılmış: ' + $result.Out)
            Assert-True ($result.Out -match 'UYARI: Eski yolları kullanan 1 dosya.*ci\.yml') ('CI uyarısı yok: ' + $result.Out)
        }
    }

    Invoke-Scenario 'G3 Geçiş: açık aşamada hiçbir dosyaya dokunmadan durur ve nedenini söyler' {
        $cases = [ordered]@{
            'biten ve süren adım' = @('docs\aktif-asama\PLAN.md', { param($old) $old.Replace('|---|---|---|---|---|---|---|', "|---|---|---|---|---|---|---|`n| 2.1 | İş | Ölçüt | Test | Yok | K-001 | Doğrulandı |`n| 2.2 | İş | Ölçüt | Test | Yok | K-001 | Uygulanıyor |") }, '2 satır var, 1 tanesi')
            'hepsi bitmiş ama kapatılmamış' = @('docs\aktif-asama\PLAN.md', { param($old) $old.Replace('|---|---|---|---|---|---|---|', "|---|---|---|---|---|---|---|`n| 2.1 | İş | Ölçüt | Test | Yok | K-001 | ``Doğrulandı`` |") }, '1 satır var, 1 tanesi')
            'adım tasarımı' = @('docs\aktif-asama\TASARIM.md', { param($old) $old + "`n### 2.1 — kısa ad`n- Test senaryoları: yok`n" }, 'içinde adım var: ### 2\.1')
            'ayracı bozulmuş tablo' = @('docs\aktif-asama\PLAN.md', { param($old) $old.Replace('|---|---|---|---|---|---|---|', '| 2.1 | İş | Ölçüt | Test | Yok | K-001 | Uygulanıyor |') }, 'içinde adım var: \| 2\.1')
            'kapanmamış kod bloğu' = @('docs\aktif-asama\PLAN.md', { param($old) $old.Replace('## Alt adımlar', "``````text`n## Alt adımlar") }, 'kapanmamış kod bloğu')
            'aşama kararı' = @('docs\aktif-asama\KARARLAR.md', { param($old) $old + "`n## K-007 — 2026-12-01 — Karar`n- Karar: metin`n" }, 'içinde karar var: ## K-007')
            'ayrılmış tasarım dosyası' = @('docs\aktif-asama\TASARIM-2.1.md', { "# 2.1 tasarımı`n" }, 'kapanışta taşınmamış')
        }
        foreach ($name in $cases.Keys) {
            $target = New-OldProject ('g3-' + [Array]::IndexOf(@($cases.Keys), $name)) '0.4.3'
            Edit-ProjectFile $target $cases[$name][0] $cases[$name][1]
            Save-Project $target
            $before = Get-ContentMap $target
            foreach ($apply in @($false, $true)) {
                $result = Invoke-Guncelle $target -Apply:$apply -Script $migratePath
                Assert-True ($result.Code -eq 1 -and $result.Err -match 'Geçiş şimdi yapılamaz' -and $result.Err -match $cases[$name][2]) ($name + ': ' + $result.Code + ' / ' + $result.Err)
                Assert-Untouched $target $before $name
            }
        }
    }

    Invoke-Scenario 'G4 Geçiş: ezilecek veya karışacak bir şey varsa yazmadan durur' {
        $cases = [ordered]@{
            'commit edilmemiş değişiklik' = @('src\app.py', $true, 'Commit edilmemiş 1 değişiklik')
            'değiştirilmiş ortak kural' = @('AGENTS.md', $false, 'genel/KURALLAR\.md')
            'UTF-8 olmayan AGENTS.md' = @('AGENTS.md', $false, 'genel/KURALLAR\.md', [byte[]]@(35, 173, 10))
            'kendi kontrol.json dosyası' = @('kontrol.json', $false, 'aynı adlı bir dosyan var: kontrol\.json')
            'dolu arşiv yeri' = @('docs\arsiv\eski-duzen\kurallar\GIT.md', $false, 'Taşınacak yer dolu')
            'aynı adlı araştırma' = @('docs\arastirma\alt klasör\Şema notu.txt', $false, 'Taşınacak yer dolu.*Şema notu')
            'aynı adlı iş dosyası' = @('docs\isler\0-yeni-duzene-gecis.md', $false, 'Bu ad dolu')
        }
        foreach ($name in $cases.Keys) {
            $target = New-FilledOldProject ('g4-' + [Array]::IndexOf(@($cases.Keys), $name)) '0.4.3'
            if ($cases[$name].Count -gt 3) { [IO.File]::WriteAllBytes((Join-Path $target $cases[$name][0]), $cases[$name][3]) }
            else { Edit-ProjectFile $target $cases[$name][0] { param($old) "ek satır`n" + $old } }
            if (-not $cases[$name][1]) { Save-Project $target }
            $before = Get-ContentMap $target
            # Kuru çalıştırma temiz deyip -Uygula durursa rapora güvenilemez: ikisi aynı engeli söyler.
            foreach ($apply in @($false, $true)) {
                $result = Invoke-Guncelle $target -Apply:$apply -Script $migratePath
                Assert-True ($result.Code -eq 1 -and $result.Err -match $cases[$name][2]) ($name + ' / uygula ' + $apply + ': ' + $result.Code + ' / ' + $result.Err)
                Assert-Untouched $target $before $name
            }
        }

        # Yazmayı yarıda bırakacak yollar: kuru çalıştırma da görür ve hepsini bir seferde, birer kez sayar.
        $target = New-FilledOldProject 'g4-yol' '0.4.3'
        Remove-Item -LiteralPath (Join-Path $target 'docs\arastirma') -Recurse -Force
        foreach ($name in @('docs\isler', 'docs\arastirma', 'docs\arsiv\eski-duzen', '.ai-sablon\yedek')) { Edit-ProjectFile $target $name { 'klasör değil' } }
        Save-Project $target
        $recordPath = Join-Path $target '.ai-sablon\kurulum.json'
        $attributes = [IO.File]::GetAttributes($recordPath)
        [IO.File]::SetAttributes($recordPath, ($attributes -bor [IO.FileAttributes]::ReadOnly))
        try {
            $before = Get-ContentMap $target
            foreach ($apply in @($false, $true)) {
                $result = Invoke-Guncelle $target -Apply:$apply -Script $migratePath
                Assert-True ($result.Code -eq 1) ('Yazılamayacak yollar / uygula ' + $apply + ': ' + $result.Code)
                foreach ($block in @('Klasör yerine dosya var: docs/isler', 'Klasör yerine dosya var: docs/arastirma', 'Klasör yerine dosya var: docs/arsiv/eski-duzen', 'Klasör yerine dosya var: .ai-sablon/yedek', 'Salt okunur dosya: .ai-sablon/kurulum.json')) {
                    Assert-True ([regex]::Matches($result.Err, ('(?m)' + [regex]::Escape($block) + '\r?$')).Count -eq 1) ($block + ' / uygula ' + $apply + ': ' + $result.Err)
                }
                Assert-Untouched $target $before 'Yazılamayacak yollar'
            }
        } finally { [IO.File]::SetAttributes($recordPath, $attributes) }
    }

    function New-BrokenPackage {
        # gecis.ps1 kopyasına kesinti ekler: 'hata' istisna fırlatır, 'kapanma' süreci o anda bitirir.
        param([string]$Name, [string]$Before, [string]$Kind, [int]$Step)
        $package = Join-Path $runRoot $Name
        New-PackageCopy $package
        $path = Join-Path $package 'gecis.ps1'
        $source = [IO.File]::ReadAllText($path, $utf8NoBom)
        Assert-True ([regex]::Matches($source, [regex]::Escape($Before)).Count -eq 1) ('Kesinti noktası bulunamadı; gecis.ps1 değiştiyse bu test de değişmeli: ' + $Before)
        $stop = 'throw ''deneme hatası'''
        if ($Kind -eq 'kapanma') { $stop = '[Environment]::Exit(9)' }
        $source = '$script:testStep = 0' + "`r`n" + $source.Replace($Before, 'if ($script:testStep++ -eq ' + $Step + ') { ' + $stop + ' }; ' + $Before)
        [IO.File]::WriteAllText($path, $source, (New-Object Text.UTF8Encoding($true)))
        return (Join-Path $package 'guncelle.ps1')
    }

    Invoke-Scenario 'G5 Geçiş: nerede kesilirse kesilsin proje eski hâline döner' {
        $target = New-FilledOldProject 'g5' '0.4.3'
        $emptyDirectory = Join-Path $target 'docs\aktif-asama\arastirma\boş'
        New-Item -ItemType Directory -Path $emptyDirectory | Out-Null
        $before = Get-ContentMap $target
        $points = @(
            @{ Name = 'islem'; Before = 'if ($operation.Kind -eq ''yaz'') { Write-FileInOneStep'; Steps = @(0, 1, 11, 12, 13, 30, 31, 35, 36) }
            @{ Name = 'yan-dosya'; Before = 'if ($Replace) { [IO.File]::Replace('; Steps = @(1, 5, 13, 18) }
        )
        foreach ($point in $points) {
            foreach ($kind in @('hata', 'kapanma')) {
                foreach ($step in $point.Steps) {
                    $case = $point.Name + ' ' + $kind + ' ' + $step
                    $result = Invoke-Guncelle $target -Apply -Script (New-BrokenPackage ('g5-' + $case.Replace(' ', '-')) $point.Before $kind $step)
                    if ($kind -eq 'hata') {
                        Assert-True ($result.Code -eq 1 -and $result.Err -match 'eski hâline döndürüldü: deneme hatası') ($case + ': ' + $result.Code + ' / ' + $result.Err)
                        Assert-True ($result.Err -notmatch 'Ön kontrol') ($case + ': geri döndürülen geçişin arkasına başka sonuç yazılmış: ' + $result.Err)
                    } else {
                        Assert-True ($result.Code -eq 9) ($case + ': süreç kesilmedi: ' + $result.Code + ' / ' + $result.Err)
                        $blocked = Invoke-Guncelle $target -Apply -Script $migratePath
                        Assert-True ($blocked.Code -eq 1 -and $blocked.Err -match 'Yarım kalmış bir geçiş var') ($case + ': yarım geçiş fark edilmedi: ' + $blocked.Err)
                        $undo = Invoke-Undo $target -Apply
                        Assert-True ($undo.Code -eq 0) ($case + ': geri alma: ' + $undo.Err)
                    }
                    Assert-Untouched $target $before $case
                    Assert-True (-not (Test-Path -LiteralPath (Join-Path $target 'docs\isler'))) ($case + ': boş klasör kalmış.')
                    Assert-True (Test-Path -LiteralPath $emptyDirectory -PathType Container) ($case + ': kullanıcının boş klasörü geri gelmemiş.')
                }
            }
        }
        $result = Invoke-Guncelle $target -Apply -Script $migratePath
        # İşlem sayısı değişirse yukarıdaki adımlar sona kadar uzanmıyor demektir.
        Assert-True ($result.Code -eq 0 -and $result.Out -match 'Geçiş tamamlandı: 37 işlem') ('Kesintilerden sonra geçiş: ' + $result.Out + $result.Err)
        Assert-NothingLost $before (Get-ContentMap $target) @('AGENTS.md', 'CLAUDE.md', 'GEMINI.md', '.ai-sablon/kurulum.json')

        # Geri alma da kesilebilir; aynı komut kaldığı yerden bitirir.
        foreach ($step in @(1, 6, 24, 36)) {
            $broken = New-BrokenPackage ('g5-geri-' + $step) 'if ($operation.Kind -eq ''yaz'') { [IO.File]::Delete($path)' 'kapanma' $step
            $cut = Invoke-Undo $target -Apply -Script $broken
            Assert-True ($cut.Code -eq 9) ('Geri alma kesilmedi: ' + $step + ' / ' + $cut.Err)
            $blocked = Invoke-Guncelle $target -Script $migratePath
            Assert-True ($blocked.Code -eq 1 -and $blocked.Err -match 'Yarım kalmış bir geçiş var') ('Yarım geri alma fark edilmedi: ' + $step + ' / ' + $blocked.Err)
            $undo = Invoke-Undo $target -Apply
            Assert-True ($undo.Code -eq 0) ('Yarım geri alma bitmedi: ' + $step + ' / ' + $undo.Err)
            Assert-Untouched $target $before ('Yarım geri alma ' + $step)
            Assert-True (Test-Path -LiteralPath $emptyDirectory -PathType Container) ('Yarım geri alma ' + $step + ': boş klasör geri gelmemiş.')
            $result = Invoke-Guncelle $target -Apply -Script $migratePath
            Assert-True ($result.Code -eq 0) ('Yeniden geçiş: ' + $result.Err)
        }
    }

    Invoke-Scenario 'G6 Geçiş: başka programın açık tuttuğu dosya yarım geçiş bırakmaz' {
        $target = New-FilledOldProject 'g6' '0.4.3'
        $before = Get-ContentMap $target
        foreach ($name in @('docs\kurallar\WINDOWS.md', 'AGENTS.md', '.ai-sablon\kurulum.json')) {
            $lock = New-Object IO.FileStream((Join-Path $target $name), [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
            try { $result = Invoke-Guncelle $target -Apply -Script $migratePath } finally { $lock.Dispose() }
            Assert-True ($result.Code -eq 1) ($name + ' kilitliyken geçiş durmadı: ' + $result.Out)
            Assert-Untouched $target $before ($name + ' kilitliyken')
            Assert-True ($result.Err -match 'proje eski hâline döndürüldü' -and $result.Err -notmatch 'Ön kontrol') ($name + ' kilitliyken ileti: ' + $result.Err)
        }

        # Geri alma ortasında kilit: dosyaların bir kısmı dönmüştür ve ileti bunu söyler; kilit kalkınca aynı komut bitirir.
        $result = Invoke-Guncelle $target -Apply -Script $migratePath
        Assert-True ($result.Code -eq 0) ('Kilitlerden sonra geçiş: ' + $result.Err)
        $lock = New-Object IO.FileStream((Join-Path $target 'kontrol.json'), [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
        try { $cut = Invoke-Undo $target -Apply } finally { $lock.Dispose() }
        Assert-True ($cut.Code -eq 1 -and $cut.Err -match 'Geri alma bitmedi; 36 işlemden [1-9]\d* tanesi geri alındı' -and $cut.Err -notmatch 'hiçbir dosya değiştirilmedi') ('Kilitliyken geri alma: ' + $cut.Code + ' / ' + $cut.Err)
        $undo = Invoke-Undo $target -Apply
        Assert-True ($undo.Code -eq 0) ('Kilit kalkınca geri alma: ' + $undo.Err)
        Assert-Untouched $target $before 'Kilit kalkınca geri alma'
    }

    Invoke-Scenario 'G7 Geçiş geri alınır; sonradan değişen dosyanın üzerine yazılmaz' {
        $target = New-FilledOldProject 'g7' '0.5.0' -Crlf
        $none = Invoke-Undo $target
        Assert-True ($none.Code -eq 1 -and $none.Err -match 'Geri alınacak geçiş yok') ('Geçiş yokken: ' + $none.Err)
        $before = Get-ContentMap $target
        $result = Invoke-Guncelle $target -Apply -Script $migratePath
        Assert-True ($result.Code -eq 0) ('Geçiş: ' + $result.Err)
        $after = Get-ContentMap $target
        $dry = Invoke-Undo $target
        Assert-True ($dry.Code -eq 0 -and $dry.Out -match 'Kuru çalıştırma') ('Kuru geri alma: ' + $dry.Err)
        Assert-Untouched $target $after 'Kuru geri alma'
        foreach ($name in @('docs\DURUM.md', 'docs\arsiv\eski-duzen\kurallar\GIT.md', 'kontrol.json')) {
            $path = Join-Path $target $name
            $original = [IO.File]::ReadAllBytes($path)
            Edit-ProjectFile $target $name { param($old) $old + "`nsonradan`n" }
            $changed = Get-ContentMap $target
            $refused = Invoke-Undo $target -Apply
            Assert-True ($refused.Code -eq 1 -and $refused.Err -match [regex]::Escape($name.Replace('\', '/'))) ($name + ' değişmişken geri alma durmadı: ' + $refused.Err)
            Assert-Untouched $target $changed ($name + ' değişmişken')
            [IO.File]::WriteAllBytes($path, $original)
        }
        $undo = Invoke-Undo $target -Apply
        Assert-True ($undo.Code -eq 0) ('Geri alma: ' + $undo.Err)
        Assert-Untouched $target $before 'Geri alma'
        $twice = Invoke-Undo $target -Apply
        Assert-True ($twice.Code -eq 1 -and $twice.Err -match 'Geri alınacak geçiş yok') ('İkinci geri alma: ' + $twice.Err)
        $result = Invoke-Guncelle $target -Apply -Script $migratePath
        Assert-True ($result.Code -eq 0) ('Geri aldıktan sonra geçiş: ' + $result.Err)
    }

    Invoke-Scenario 'G8 Geçiş: okunamayan karar dizini dönüştürülmez, dosya yerinde kalır' {
        foreach ($broken in @('| K-200 | Eksik sütun |', '| K-001 | Aynı numara | Proje geneli | Geçerli | bu dosya |', '| ? | Numarasız | Proje geneli | Geçerli | bu dosya |', "`n``````text`nortada kapanmayan blok", 'sonda kapanmayan blok', "`n| Numara | Karar | Durum |`n|---|---|---|`n| K-300 | Başka biçimde yazılmış | Geçerli |")) {
            $target = New-FilledOldProject ('g8-' + [Guid]::NewGuid().ToString('N').Substring(0, 6)) '0.4.3'
            Edit-ProjectFile $target 'docs\KARARLAR.md' {
                param($old)
                if ($broken -eq 'sonda kapanmayan blok') { return $old + "`n``````text`nörnek`n" }
                [regex]::Replace($old, '(?m)^\| K-120 .*$', { param($m) $m.Value + "`n" + $broken })
            }
            Save-Project $target
            $before = Get-ContentMap $target
            $result = Invoke-Guncelle $target -Apply -Script $migratePath
            Assert-True ($result.Code -eq 0 -and $result.Out -match 'docs/KARARLAR\.md \(dönüştürülemedi') ($broken + ': ' + $result.Out + $result.Err)
            Assert-True ((Get-ContentMap $target)['docs/KARARLAR.md'] -eq $before['docs/KARARLAR.md']) ($broken + ': dosya değişmiş.')
            Assert-True ([IO.File]::ReadAllText((Join-Path $target 'docs\isler\0-yeni-duzene-gecis.md'), $utf8NoBom).Contains('eski biçimde kaldı')) ($broken + ': geçiş işinde yok.')
        }
    }

    foreach ($oldVersion in @('0.4.3', '0.5.0')) {
        Invoke-Scenario ('G11 Geçiş: v' + $oldVersion + ' aşaması kendi arsivle.ps1 betiğiyle kapatılınca geçiş açılır') {
            $target = New-OldProject ('g11-' + $oldVersion) $oldVersion
            Edit-ProjectFile $target 'docs\aktif-asama\PLAN.md' { param($old) $old.Replace('|---|---|---|---|---|---|---|', "|---|---|---|---|---|---|---|`n| 1.1 | Kurulum | Eğer dosya yoksa hata verir | Test | Yok: belge | [tasarım](TASARIM.md) | Doğrulandı |") }
            Edit-ProjectFile $target 'docs\aktif-asama\KARARLAR.md' { param($old) $old + "`n## K-001 — 2026-12-01 — Dosya biçimi`n- Karar: JSON`n- Gerekçe: belirtilmedi`n- Etki: src`n" }
            Edit-ProjectFile $target 'docs\KARARLAR.md' {
                param($old)
                $extra = ''
                if ($oldVersion -eq '0.5.0') { $extra = ' biçim |' }
                [regex]::Replace($old, '(?m)^(\| No \| Başlık \|.*\n\|[-|]+\|)$', { param($m) $m.Value + "`n| K-001 | Dosya biçimi | Aşama 1 | Geçerli | aşama |" + $extra })
            }
            Edit-ProjectFile $target 'docs\aktif-asama\GUNLUK.md' { param($old) $old + "`n## 2026-12-02 09:00 — 1.1 kurulum`n- Doğrulama: python -m unittest, 3 test geçti`n`n## 2026-12-02 10:00 — Aşama 1 kapanış kontrolü`n- Testler: geçti`n" }
            Edit-ProjectFile $target 'docs\aktif-asama\OZET.md' { "# Aşama 1`n`nKurulum bitti.`n" }
            Save-Project $target
            $open = Invoke-Guncelle $target -Script $migratePath
            Assert-True ($open.Code -eq 1 -and $open.Err -match 'Aşama açık') ('Kapatılmadan geçiş açıldı: ' + $open.Err)
            $close = Invoke-ChildScript (Join-Path $target 'docs\kurallar\betikler\arsivle.ps1') @('-AsamaNo', '1', '-KisaAd', 'temel', '-Uygula')
            Assert-True ($close.Code -eq 0) ('Eski kapanış betiği: ' + $close.Out + $close.Err)
            Edit-ProjectFile $target 'docs\aktif-asama\GUNLUK.md' { param($old) $old + "`n## 2026-12-02 11:00 — Aşama 1 kapanış sonucu`n- Bağlantı taraması: 0`n" }
            Save-Project $target
            $result = Invoke-Guncelle $target -Apply -Script $migratePath
            Assert-True ($result.Code -eq 0) ('Kapanıştan sonra geçiş: ' + $result.Out + $result.Err)
            $text = [IO.File]::ReadAllText((Join-Path $target 'docs\KARARLAR.md'), $utf8NoBom)
            Assert-True ($text -match '(?m)^\| K-001 \|.*\| Dosya biçimi \| \[arşiv\]\(arsiv/01-temel/KARARLAR\.md\) \| Geçerli \|\r?$') ('Aşama kararının yeri: ' + $text)
            Assert-True (Test-Path -LiteralPath (Join-Path $target 'docs\arsiv\01-temel\OZET.md')) 'Kapanmış aşama arşivi kayıp.'
        }
    }

    Invoke-Scenario 'G10 Geçiş: Git dışındaki proje, alt klasördeki proje ve satırsız karar dosyası' {
        $target = New-FilledOldProject 'g10-gitsiz' '0.4.3'
        Get-ChildItem -LiteralPath (Join-Path $target '.git') -Recurse -File -Force | ForEach-Object { $_.Attributes = 'Normal' }
        Remove-Item -LiteralPath (Join-Path $target '.git') -Recurse -Force
        $before = Get-ContentMap $target
        $result = Invoke-Guncelle $target -Apply -Script $migratePath
        Assert-True ($result.Code -eq 0 -and $result.Out -match 'UYARI: Proje Git deposu değil') ('Git olmadan: ' + $result.Out + $result.Err)
        $undo = Invoke-Undo $target -Apply
        Assert-True ($undo.Code -eq 0) ('Git olmadan geri alma: ' + $undo.Err)
        Assert-Untouched $target $before 'Git olmadan geri alma'

        # Deponun alt klasöründeki proje: yalnız kendi altındaki değişiklik engeldir, yollar projeye göredir.
        $repository = Join-Path $runRoot 'g10-depo'
        New-Item -ItemType Directory -Force -Path $repository | Out-Null
        [IO.Directory]::Move($target, (Join-Path $repository 'proje'))
        $target = Join-Path $repository 'proje'
        Write-TextNoBom (Join-Path $repository 'baska.txt') "bir`n"
        Edit-ProjectFile $target 'docs\KARARLAR.md' { param($old) [regex]::Replace([regex]::Replace($old, '(?s)\n## Sözlük.*$', "`n"), '(?m)^\| (K-\d+|ağ) .*\n', '').Replace('Henüz karar yok.', 'Barındırma konuşuldu, karar çıkmadı.') }
        Edit-ProjectFile $target 'docs\YOL_HARITASI.md' { param($old) $old.Replace('| Bekliyor |', '| Devam ediyor |') }
        Save-Project $repository
        Write-TextNoBom (Join-Path $repository 'baska.txt') "iki`n"
        $result = Invoke-Guncelle $target -Apply -Script $migratePath
        Assert-True ($result.Code -eq 0) ('Alt klasördeki proje: ' + $result.Out + $result.Err)
        Assert-True ($result.Out -match 'Eski yolları kullanan 1 dosya.*: \.github/workflows/ci\.yml') ('Alt klasörde CI uyarısı: ' + $result.Out)
        Assert-True ($result.Out -match 'UYARI: docs/YOL_HARITASI\.md bir aşamayı hâlâ sürüyor') ('Yol haritası uyarısı yok: ' + $result.Out)
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $target 'docs\KARARLAR.md'))) 'Satırsız karar dosyası yerinde kalmış.'
        $job = [IO.File]::ReadAllText((Join-Path $target 'docs\isler\0-yeni-duzene-gecis.md'), $utf8NoBom)
        Assert-True ($job.Contains('karar satırı yok ama dosya boş biçimden farklı')) ('Karar dosyasındaki not sessizce arşivlenmiş: ' + $job)
    }

    Invoke-Scenario 'G12 Geri alma: salt okunur dosyada baştan durur, yarıda kalırsa bunu söyler ve aynı komutla biter' {
        $target = New-FilledOldProject 'g12' '0.4.3'
        $before = Get-ContentMap $target
        $result = Invoke-Guncelle $target -Apply -Script $migratePath
        Assert-True ($result.Code -eq 0) ('Geçiş: ' + $result.Err)
        $after = Get-ContentMap $target
        $log = @(Get-ChildItem -LiteralPath (Join-Path $target '.ai-sablon\yedek') -Recurse -File -Filter 'gecis.json')[0].FullName

        # Salt okunur üç dosya (silinecek, üzerine yazılacak, günlük) ve dolmuş iki eski yer: kuru çalıştırma da -Uygula da
        # hepsini bir seferde söyler ve hiçbir dosyaya dokunmaz.
        $stagePath = Join-Path $target 'docs\aktif-asama'
        Write-TextNoBom $stagePath 'klasör değil'
        $guidePath = Join-Path $target 'docs\kurallar\GIT.md'
        New-Item -ItemType Directory -Path $guidePath | Out-Null
        $paths = @((Join-Path $target 'kontrol.json'), (Join-Path $target 'AGENTS.md'), $log)
        foreach ($path in $paths) { [IO.File]::SetAttributes($path, [IO.FileAttributes]::ReadOnly) }
        try {
            $blockedState = Get-ContentMap $target
            foreach ($apply in @($false, $true)) {
                $refused = Invoke-Undo $target -Apply:$apply
                Assert-True ($refused.Code -eq 1) ('Engeller varken geri alma / uygula ' + $apply + ': ' + $refused.Out)
                foreach ($block in @('Salt okunur dosya: kontrol\.json', 'Salt okunur dosya: AGENTS\.md', 'Salt okunur dosya: .*gecis\.json', 'Klasör yerine dosya var: docs/aktif-asama', 'eski yerinde klasör var: docs/kurallar/GIT\.md')) {
                    Assert-True ($refused.Err -match $block) ($block + ' / uygula ' + $apply + ': ' + $refused.Err)
                }
                Assert-Untouched $target $blockedState 'Engeller varken geri alma'
            }
        } finally { foreach ($path in $paths) { [IO.File]::SetAttributes($path, [IO.FileAttributes]::Normal) } }
        Remove-Item -LiteralPath $stagePath
        Remove-Item -LiteralPath $guidePath
        Assert-Untouched $target $after 'Engeller kalkınca'
        Assert-True ([IO.File]::ReadAllText($log, $utf8NoBom) -match '"durum":\s*"tamam"') 'Reddedilen geri alma, günlükte yarım geçiş bırakmış.'

        $broken = New-BrokenPackage 'g12-hata' 'if ($operation.Kind -eq ''yaz'') { [IO.File]::Delete($path)' 'hata' 8
        $cut = Invoke-Undo $target -Apply -Script $broken
        Assert-True ($cut.Code -eq 1 -and $cut.Err -match 'Geri alma bitmedi; 36 işlemden 8 tanesi geri alındı: deneme hatası' -and $cut.Err.Contains('-GeriAl -Uygula')) ('Yarım geri alma iletisi: ' + $cut.Code + ' / ' + $cut.Err)
        Assert-True ($cut.Err -notmatch 'hiçbir dosya değiştirilmedi') ('Dosyalar değişmişken değişmedi denmiş: ' + $cut.Err)
        $undo = Invoke-Undo $target -Apply
        Assert-True ($undo.Code -eq 0) ('Yarım geri alma bitmedi: ' + $undo.Err)
        Assert-Untouched $target $before 'Yarım geri almadan sonra'

        # Geçiş de onun geri alması da hata verirse proje "eski hâlinde" veya "değişmedi" denmez.
        $broken = New-BrokenPackage 'g12-cift-hata' 'if ($operation.Kind -eq ''yaz'') { [IO.File]::Delete($path)' 'hata' 3
        $source = Join-Path (Split-Path -Parent $broken) 'gecis.ps1'
        $code = [IO.File]::ReadAllText($source, $utf8NoBom)
        Assert-True ($code.Contains('Save-MigrationLog $BackupDirectory ''tamam''')) 'Geçişin son adımı bulunamadı; gecis.ps1 değiştiyse bu test de değişmeli.'
        [IO.File]::WriteAllText($source, $code.Replace('Save-MigrationLog $BackupDirectory ''tamam''', 'throw ''ilk hata''; Save-MigrationLog $BackupDirectory ''tamam'''), (New-Object Text.UTF8Encoding($true)))
        $stuck = Invoke-Guncelle $target -Apply -Script $broken
        Assert-True ($stuck.Code -eq 1 -and $stuck.Err -match 'geri alma bitmedi \(3 işlem geri alındı\): ilk hata' -and $stuck.Err.Contains('-GeriAl -Uygula') -and $stuck.Err -notmatch 'hiçbir dosya değiştirilmedi|eski hâline döndürüldü') ('Yarım kalan geçişin iletisi: ' + $stuck.Err)
        $undo = Invoke-Undo $target -Apply
        Assert-True ($undo.Code -eq 0) ('Yarım kalan geçiş geri alınamadı: ' + $undo.Err)
        Assert-Untouched $target $before 'Yarım kalan geçişten sonra'
    }

    Invoke-Scenario 'G13 Geçiş: yeni karar dosyasındaki bağlantılar, nasıl yazılmış olursa olsun var olan yere gider' {
        $target = New-FilledOldProject 'g13' '0.5.0'
        $places = [ordered]@{
            'K-060' = @('[bu dosya](#K-060--2026-11-01)', '[bu dosya](arsiv/eski-duzen/KARARLAR.md#K-060--2026-11-01)')
            'K-061' = @('[bu dosya](KARARLAR.md#K-061--2026-11-01)', '[bu dosya](arsiv/eski-duzen/KARARLAR.md#K-061--2026-11-01)')
            'K-062' = @('[bu dosya](./KARARLAR.md#k-062--2026-11-01)', '[bu dosya](arsiv/eski-duzen/KARARLAR.md#k-062--2026-11-01)')
            'K-063' = @('`örnek` [bu dosya](KARARLAR.md)', '`örnek` [bu dosya](arsiv/eski-duzen/KARARLAR.md)')
            'K-064' = @('[aşama](./aktif-asama/KARARLAR.md)', '[tam metin](arsiv/eski-duzen/KARARLAR.md)')
            'K-065' = @('[aşama](docs/Aktif-Asama/KARARLAR.md#k-065)', '[tam metin](arsiv/eski-duzen/KARARLAR.md)')
            'K-066' = @('[rehber](kurallar/GIT.md)', '[rehber](arsiv/eski-duzen/kurallar/GIT.md)')
        }
        $section = @(
            @('[a](#K-050--2026-11-01)', '[a](arsiv/eski-duzen/KARARLAR.md#K-050--2026-11-01)'),
            @('[b](KARARLAR.md#K-051--2026-11-01)', '[b](arsiv/eski-duzen/KARARLAR.md#K-051--2026-11-01)'),
            @('[c](./KARARLAR.md#k-052--2026-11-01)', '[c](arsiv/eski-duzen/KARARLAR.md#k-052--2026-11-01)'),
            @('[d](#karar-dizini)', '[d](arsiv/eski-duzen/KARARLAR.md#karar-dizini)'),
            @('[e](./kurallar/INCELEME.md#katmanlar)', '[e](arsiv/eski-duzen/kurallar/INCELEME.md#katmanlar)'),
            @('[f](#sözlük)', '[f](#sözlük)'),
            @('[g](https://example.invalid/KARARLAR.md#k-001)', '[g](https://example.invalid/KARARLAR.md#k-001)'),
            @('`[h](#k-001)`', '`[h](#k-001)`')
        )
        Edit-ProjectFile $target 'docs\KARARLAR.md' {
            param($old)
            foreach ($number in $places.Keys) { $old = [regex]::Replace($old, ('(?m)^(\| ' + $number + ' \|.*\| Geçerli \|) bu dosya \|'), ('$1 ' + $places[$number][0] + ' |')) }
            $old.Replace('Kullanıcının kendi açtığı bölüm.', (@($section | ForEach-Object { '- ' + $_[0] }) -join "`n") + "`n`n``````text`n[ı](#k-001)`n``````")
        }
        Edit-ProjectFile $target 'docs\kurallar\proje-tarih.md' { "# Tarih kuralı`n`nNedeni: [K-050](../KARARLAR.md#k-050--2026-11-01).`n" }
        Save-Project $target
        $result = Invoke-Guncelle $target -Apply -Script $migratePath
        Assert-True ($result.Code -eq 0) ('Geçiş: ' + $result.Out + $result.Err)
        $text = [IO.File]::ReadAllText((Join-Path $target 'docs\KARARLAR.md'), $utf8NoBom)
        foreach ($number in $places.Keys) {
            $row = @($text.Split("`n") | Where-Object { $_.StartsWith('| ' + $number + ' |') })[0]
            Assert-True ($row.Contains('| ' + $places[$number][1] + ' |')) ($number + ' bağlantısı: ' + $row)
        }
        foreach ($pair in $section) { Assert-True ($text.Contains('- ' + $pair[1] + "`n")) ('Bölümdeki bağlantı: ' + $pair[0]) }
        Assert-True ($text.Contains("``````text`n[ı](#k-001)`n``````")) 'Kod bloğundaki örnek değişmiş.'
        Assert-LinkedFilesExist $target ($text.Replace('[f](#sözlük)', '').Replace('[ı](#k-001)', ''))
        Assert-True ($result.Out -match 'Eski yolları kullanan 2 dosya.*docs/kurallar/proje-tarih\.md') ('Eski karar başlığına bağlanan dosya söylenmemiş: ' + $result.Out)
    }

    Invoke-Scenario 'G14 Geçiş: eski düzenin boş klasörleri de kalkar, geri alınca yerine gelir' {
        $target = New-FilledOldProject 'g14' '0.4.3'
        $directories = @('docs\aktif-asama\arastirma\boş klasör', 'docs\aktif-asama\iç\içe', 'docs\kurallar\bos' | ForEach-Object { Join-Path $target $_ })
        foreach ($directory in $directories) { New-Item -ItemType Directory -Force -Path $directory | Out-Null }
        $before = Get-ContentMap $target
        $dry = Invoke-Guncelle $target -Script $migratePath
        Assert-True ($dry.Code -eq 0 -and $dry.Out -match 'Silinecek boş klasörler \(3\)' -and $dry.Out -match 'docs/aktif-asama/iç/içe') ('Kuru çalıştırma boş klasörleri söylemedi: ' + $dry.Out + $dry.Err)
        Assert-True (@($directories | Where-Object { -not (Test-Path -LiteralPath $_) }).Count -eq 0) 'Kuru çalıştırma klasör silmiş.'
        # Salt okunur klasör silinemez; geçişin ortasında değil, baştan söylenir.
        $attributes = [IO.File]::GetAttributes($directories[1])
        [IO.File]::SetAttributes($directories[1], ($attributes -bor [IO.FileAttributes]::ReadOnly))
        try { $blocked = Invoke-Guncelle $target -Script $migratePath } finally { [IO.File]::SetAttributes($directories[1], $attributes) }
        Assert-True ($blocked.Code -eq 1 -and $blocked.Err -match 'Salt okunur klasör: docs/aktif-asama/iç/içe') ('Salt okunur boş klasör söylenmedi: ' + $blocked.Code + ' / ' + $blocked.Err)
        $result = Invoke-Guncelle $target -Apply -Script $migratePath
        Assert-True ($result.Code -eq 0) ('Geçiş: ' + $result.Out + $result.Err)
        foreach ($path in @('docs\aktif-asama', 'docs\kurallar\bos')) { Assert-True (-not (Test-Path -LiteralPath (Join-Path $target $path))) ('Boş klasör kalmış: ' + $path) }
        Assert-True (Test-Path -LiteralPath (Join-Path $target 'docs\kurallar\proje-tarih.md')) 'Kullanıcının kural dosyası yerinde değil.'
        $undo = Invoke-Undo $target -Apply
        Assert-True ($undo.Code -eq 0) ('Geri alma: ' + $undo.Err)
        Assert-Untouched $target $before 'Geri alma'
        Assert-True (@($directories | Where-Object { -not (Test-Path -LiteralPath $_ -PathType Container) }).Count -eq 0) 'Geri alınca boş klasörler yerine gelmemiş.'

        # İçinde hiç dosya kalmamış aşama klasörü
        Remove-Item -LiteralPath (Join-Path $target 'docs\aktif-asama') -Recurse -Force
        Save-Project $target
        New-Item -ItemType Directory -Path (Join-Path $target 'docs\aktif-asama') | Out-Null
        $result = Invoke-Guncelle $target -Apply -Script $migratePath
        Assert-True ($result.Code -eq 0 -and -not (Test-Path -LiteralPath (Join-Path $target 'docs\aktif-asama'))) ('Tamamen boş aşama klasörü kalmış: ' + $result.Out + $result.Err)
    }

    Invoke-Scenario 'G9 Geçişten sonra kontrol.py çalışır: komut yazılınca yeşile döner' {
        $python = Get-Command python -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -eq $python) { Skip-OnlyLocally 'python komutu yok.' }
        $target = New-FilledOldProject 'g9' '0.4.3'
        $result = Invoke-Guncelle $target -Apply -Script $migratePath
        Assert-True ($result.Code -eq 0) ('Geçiş: ' + $result.Err)
        $script = Join-Path $target 'docs\rehber\kontrol.py'
        $check = { Invoke-Child $python.Source @('-X', 'utf8', $script, '--kok', $target) }
        $empty = & $check
        Assert-True ($empty.Code -eq 2) ('Komut yokken 2 vermedi: ' + $empty.Code + ' / ' + $empty.Out)
        Edit-ProjectFile $target 'kontrol.json' { param($old) $old.Replace('"commands": []', '"commands": [{"name": "testler", "run": "{python} -m unittest discover -s tests"}]') }
        $long = & $check
        Assert-True ($long.Code -eq 1 -and $long.Out -match 'SORUN docs/PROJE\.md: \d+ satır, sınır 100') ('Uzun PROJE.md bildirilmedi: ' + $long.Out + $long.Err)
        Edit-ProjectFile $target 'docs\PROJE.md' { "# Proje bilgisi`n" }
        $green = & $check
        Assert-True ($green.Code -eq 0) ('Geçişten sonra yeşil olmuyor: ' + $green.Out + $green.Err)
    }

    Invoke-Scenario 'H1 Bilinen hash denetimi: yayımlanan metin aranır, birleşmemiş dalın ara metni aranmaz' {
        $root = Join-Path $runRoot 'h1'
        foreach ($name in @('tests', 'genel')) { New-Item -ItemType Directory -Force -Path (Join-Path $root $name) | Out-Null }
        Copy-Item -LiteralPath (Join-Path $repoRoot 'tests\bilinen-hashler.ps1') -Destination (Join-Path $root 'tests')
        $null = Invoke-TestGit $root @('init', '-q', '-b', 'main')
        $hashOf = { param($Word) Get-TextLfHash ('Ortak ' + $Word + "`n`n") }
        $save = {
            param([string]$Word, [string[]]$KnownWords)
            Write-TextNoBom (Join-Path $root 'genel\KURALLAR.md') ('Ortak ' + $Word + "`n`n## Projeye özel kurallar`n")
            $known = @($KnownWords | ForEach-Object { & $hashOf $_ })
            Write-TextNoBom (Join-Path $root 'surum.json') (ConvertTo-Json -InputObject ([pscustomobject]@{ schemaVersion = 2; knownAgentsCommonLfSha256 = $known }))
            $null = Invoke-TestGit $root @('add', '-A')
            $null = Invoke-TestGit $root @('commit', '-q', '--allow-empty', '-m', $Word)
        }
        $expect = {
            param([string]$Step, [int]$Code, [string]$Pattern)
            $result = Invoke-ChildScript (Join-Path $root 'tests\bilinen-hashler.ps1') @()
            Assert-True ($result.Code -eq $Code -and $result.Out -match $Pattern) ($Step + ': ' + $result.Code + ' / ' + $result.Out + $result.Err)
        }
        & $save 'bir' @()
        & $save 'iki' @('bir')
        $null = Invoke-TestGit $root @('update-ref', 'refs/remotes/origin/main', 'HEAD')
        & $expect 'Ana dal' 0 'EKSİK=0 FAZLA=0'
        $null = Invoke-TestGit $root @('checkout', '-q', '-b', 'is')
        & $save 'üç' @('bir')
        & $expect 'Dalda yayımlanmış metin eksik' 1 ('EKSİK: ' + (& $hashOf 'iki'))
        & $save 'üç' @('bir', 'iki')
        & $expect 'Dalda ilk değişiklik' 0 'EKSİK=0 FAZLA=0'
        & $save 'dört' @('bir', 'iki')
        & $expect 'Dalda ikinci değişiklik' 0 'EKSİK=0 FAZLA=0'
        $null = Invoke-TestGit $root @('checkout', '-q', 'main')
        & $save 'dört' @('bir', 'iki')
        $null = Invoke-TestGit $root @('update-ref', 'refs/remotes/origin/main', 'HEAD')
        & $expect 'Tek commit olarak birleşince' 0 'EKSİK=0 FAZLA=0'
        & $save 'dört' @('bir', 'iki', 'üç')
        & $expect 'Hiç yayımlanmamış metin listede' 1 ('FAZLA: ' + (& $hashOf 'üç'))
        $null = Invoke-TestGit $root @('update-ref', '-d', 'refs/remotes/origin/main')
        & $save 'dört' @('bir')
        & $expect 'Uzak dal bilgisi yokken' 1 ('EKSİK: ' + (& $hashOf 'iki'))
    }

    Invoke-Scenario 'K1 Kurulan kontrol.py: komut yokken yeşil vermez, gerçek testle yeşil, sınır aşılınca kırmızı' {
        $python = Get-Command python -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -eq $python) { Skip-OnlyLocally 'python komutu yok.' }
        $target = Join-Path $runRoot 'k1'
        $install = Invoke-Kur $target
        Assert-True ($install.Code -eq 0) ('Kurulum başarısız: ' + $install.Err)
        $null = Invoke-TestGit $target @('init', '-q', '-b', 'main')
        $script = Join-Path $target 'docs\rehber\kontrol.py'
        $check = { Invoke-Child $python.Source @('-X', 'utf8', $script, '--kok', $target) }
        $empty = & $check
        Assert-True ($empty.Code -eq 2 -and $empty.Out -match 'içinde komut yok') ('Boş komut listesi 2 vermedi: ' + $empty.Code + ' / ' + $empty.Out + $empty.Err)
        # Kurulan ayardaki sınırlar korunur; yalnız projenin test komutu yazılır.
        $configPath = Join-Path $target 'kontrol.json'
        $config = [IO.File]::ReadAllText($configPath, $utf8NoBom) | ConvertFrom-Json
        $config.commands = @([pscustomobject]@{ name = 'testler'; run = '{python} -m unittest discover -s tests' })
        Write-TextNoBom $configPath ((ConvertTo-Json -InputObject $config -Depth 8) + "`n")
        Write-TextNoBom (Join-Path $target '.gitignore') "__pycache__/`n"
        New-Item -ItemType Directory -Force -Path (Join-Path $target 'tests') | Out-Null
        Write-TextNoBom (Join-Path $target 'tests\test_ornek.py') "import unittest`n`n`nclass OrnekTest(unittest.TestCase):`n    def test_toplama(self):`n        self.assertEqual(4, 2 + 2)`n"
        $green = & $check
        Assert-True ($green.Code -eq 0 -and $green.Out -match 'SONUÇ: YEŞİL \| 1/1 komut') ('Temiz projede yeşil çıkmadı: ' + $green.Code + ' / ' + $green.Out + $green.Err)
        $durum = Join-Path $target 'docs\DURUM.md'
        Write-TextNoBom $durum ([IO.File]::ReadAllText($durum, $utf8NoBom) + ("- satır`n" * 20))
        $red = & $check
        Assert-True ($red.Code -eq 1 -and $red.Out -match 'SORUN docs/DURUM\.md: \d+ satır, sınır 20') ('Uzayan DURUM.md kırmızı vermedi: ' + $red.Code + ' / ' + $red.Out + $red.Err)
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
