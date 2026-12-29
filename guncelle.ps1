[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$TargetDirectory,
    [switch]$Uygula,
    [switch]$GeriAl
)

# Kurulu projeyi yeni şablon sürümüne getirir. -Uygula yoksa yalnız rapor verir, hiçbir şey yazmaz.
# Hiçbir dosya silinmez; üzerine yazılacak her dosya önce yedeklenir.
# Eski belge düzenindeki (v0.6.0 öncesi) projede geçişi gecis.ps1 planlar ve uygular; -GeriAl son geçişi geri alır.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$utf8 = New-Object Text.UTF8Encoding($false, $true)
$createdDirectories = New-Object 'Collections.Generic.List[string]'
$changeLog = New-Object 'Collections.Generic.List[string]'
$writeStarted = $false
$undoneSteps = 0
# Geçişin hata iletisi dosyaların hâlini kendisi söyler; sonuna aşağıdaki genel sonuç satırları eklenmez.
$stateReported = $false

# kur.ps1 ile aynı tutulmalı
function Get-LocalPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { throw 'Boş hedef veya kaynak yolu kullanılamaz.' }
    foreach ($rawPart in $Path.Replace('/', '\').Split('\')) {
        if ($rawPart -eq '.' -or $rawPart -eq '..' -or $rawPart.Length -eq 0) { continue }
        if ($rawPart.EndsWith('.') -or $rawPart.EndsWith(' ')) { throw ('Geçersiz Windows yol bileşeni: ' + $rawPart) }
    }
    $providerInfo = $null
    $providerDrive = $null
    $providerPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path, [ref]$providerInfo, [ref]$providerDrive)
    if ($providerInfo.Name -ne 'FileSystem') { throw 'Yalnız dosya sistemi yolları kullanılabilir.' }
    $absolutePath = [IO.Path]::GetFullPath($providerPath)
    if ($absolutePath -notmatch '^[A-Za-z]:\\') { throw 'Yalnız yerel sürücü üzerindeki yollar kullanılabilir.' }
    $driveInfo = New-Object IO.DriveInfo([IO.Path]::GetPathRoot($absolutePath))
    if ($driveInfo.DriveType -eq [IO.DriveType]::Network) { throw 'Ağ sürücüsüne kurulum yapılmaz.' }
    foreach ($part in $absolutePath.Substring(3).Split('\')) {
        if ($part.Length -eq 0) { continue }
        if ($part.EndsWith('.') -or $part.EndsWith(' ') -or $part.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0) { throw ('Geçersiz Windows yol bileşeni: ' + $part) }
        if ($part -match '^(?i:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)') { throw ('Ayrılmış Windows adı kullanılamaz: ' + $part) }
    }
    return $absolutePath.TrimEnd('\')
}

# kur.ps1 ile aynı tutulmalı
function Test-InDirectory {
    param([string]$Path, [string]$Directory)
    return ($Path.Equals($Directory, [StringComparison]::OrdinalIgnoreCase) -or $Path.StartsWith($Directory.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase))
}

# kur.ps1 ile aynı tutulmalı
function Assert-UnredirectedPath {
    param([string]$Path)
    $currentPath = $Path
    while (-not [string]::IsNullOrEmpty($currentPath)) {
        if (Test-Path -LiteralPath $currentPath) {
            $item = Get-Item -LiteralPath $currentPath -Force
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw ('Bağlantılı/yönlendirilmiş yol kullanılmaz: ' + $currentPath) }
        }
        $parentPath = [IO.Path]::GetDirectoryName($currentPath)
        if ($parentPath -eq $currentPath) { break }
        $currentPath = $parentPath
    }
}

# kur.ps1 ile aynı tutulmalı
function Get-PackagePath {
    param([string]$Root, [string]$RelativePath)
    if ([string]::IsNullOrWhiteSpace($RelativePath) -or [IO.Path]::IsPathRooted($RelativePath) -or $RelativePath.Contains('\') -or $RelativePath.Split('/') -contains '..' -or $RelativePath.Split('/') -contains '.') { throw 'Sürüm kaydında geçersiz göreli yol.' }
    $absolutePath = Get-LocalPath (Join-Path $Root $RelativePath)
    if (-not (Test-InDirectory $absolutePath $Root) -or $absolutePath -eq $Root) { throw 'Göreli yol izin verilen dizinin dışına çıkıyor.' }
    return $absolutePath
}

# kur.ps1 ile aynı tutulmalı
function Get-BytesHash {
    param([byte[]]$Bytes)
    $hasher = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($hasher.ComputeHash($Bytes))).Replace('-', '').ToLowerInvariant() }
    finally { $hasher.Dispose() }
}

# kur.ps1 ile aynı tutulmalı
function Get-LfHash {
    # CRLF -> LF çevrilmiş baytların SHA-256'sı; satır sonu farkı hash'i değiştirmez.
    param([byte[]]$Bytes)
    $list = New-Object 'Collections.Generic.List[byte]' ($Bytes.Length)
    for ($i = 0; $i -lt $Bytes.Length; $i++) {
        if ($Bytes[$i] -eq 13 -and ($i + 1) -lt $Bytes.Length -and $Bytes[$i + 1] -eq 10) { continue }
        $list.Add($Bytes[$i])
    }
    return Get-BytesHash ($list.ToArray())
}

# kur.ps1 ile aynı tutulmalı
function Split-AgentsBytes {
    param([byte[]]$Bytes)
    $text = $utf8.GetString($Bytes)
    $found = [regex]::Matches($text, '(?m)^## Projeye özel kurallar\r?$')
    if ($found.Count -ne 1) { return $null }
    $offset = $utf8.GetByteCount($text.Substring(0, $found[0].Index))
    $common = New-Object byte[] $offset
    [Array]::Copy($Bytes, 0, $common, 0, $offset)
    $tail = New-Object byte[] ($Bytes.Length - $offset)
    [Array]::Copy($Bytes, $offset, $tail, 0, $tail.Length)
    return [pscustomobject]@{ Common = $common; Tail = $tail }
}

# kur.ps1 ile aynı tutulmalı
function New-InstallDirectory {
    param([string]$Path)
    if (Test-Path -LiteralPath $Path) {
        if (-not (Test-Path -LiteralPath $Path -PathType Container)) { throw ('Klasör yerine dosya var: ' + $Path) }
        Assert-UnredirectedPath $Path
        return
    }
    $parentPath = [IO.Path]::GetDirectoryName($Path)
    if (-not [string]::IsNullOrEmpty($parentPath)) { New-InstallDirectory $parentPath }
    Assert-UnredirectedPath $Path
    [IO.Directory]::CreateDirectory($Path) | Out-Null
    $createdDirectories.Add($Path)
}

function Write-NewFile {
    # Yalnız yeni dosya: var olan dosyanın üzerine yazmaz (CreateNew).
    param([string]$Path, [byte[]]$Bytes)
    Assert-UnredirectedPath $Path
    New-InstallDirectory ([IO.Path]::GetDirectoryName($Path))
    $stream = New-Object IO.FileStream($Path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
    try { $stream.Write($Bytes, 0, $Bytes.Length) }
    finally { $stream.Dispose() }
}

function Write-ExistingFile {
    # Var olan dosyanın üzerine yazar; yalnız yedek alındıktan ve dosya planlanan hâlde olduğu doğrulandıktan sonra çağrılır.
    param([string]$Path, [byte[]]$Bytes)
    Assert-UnredirectedPath $Path
    $stream = New-Object IO.FileStream($Path, [IO.FileMode]::Truncate, [IO.FileAccess]::Write, [IO.FileShare]::None)
    try { $stream.Write($Bytes, 0, $Bytes.Length) }
    finally { $stream.Dispose() }
}

function Test-ReadOnlyFile {
    param([string]$Path)
    return (((Get-Item -LiteralPath $Path -Force).Attributes -band [IO.FileAttributes]::ReadOnly) -ne 0)
}

function Get-BlockingParent {
    # Yazılacak yolun üstünde klasör yerine dosya varsa onu döner; işlem ortasında değil, plan yapılırken yakalanır.
    param([string]$Root, [string]$Path)
    $parent = [IO.Path]::GetDirectoryName($Path)
    while (-not [string]::IsNullOrEmpty($parent) -and (Test-InDirectory $parent $Root)) {
        if (Test-Path -LiteralPath $parent -PathType Leaf) { return $parent }
        $parent = [IO.Path]::GetDirectoryName($parent)
    }
    return $null
}

function Get-FreeBackupDirectory {
    param([string]$Root)
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $name = $stamp
    $suffix = 1
    while (Test-Path -LiteralPath (Get-PackagePath $Root ('.ai-sablon/yedek/' + $name))) { $suffix++; $name = $stamp + '-' + $suffix }
    return Get-PackagePath $Root ('.ai-sablon/yedek/' + $name)
}

function New-RecordBytes {
    # Yeni kurulum kaydı. KeptPaths eski kayıttan taşınacak yollardır; planda yazılan dosyalar üstüne işlenir.
    param([object[]]$Rows, [string[]]$KeptPaths)
    $hashMap = [ordered]@{}
    $lfHashMap = @{}
    foreach ($path in $KeptPaths) {
        $hashMap[$path] = $recordedHashes[$path]
        if ($recordedLfHashes.ContainsKey($path)) { $lfHashMap[$path] = $recordedLfHashes[$path] }
    }
    foreach ($row in $Rows) {
        switch ($row.Action) {
            'Ekle' { $hashMap[$row.Rel] = (Get-BytesHash $row.Bytes); $lfHashMap[$row.Rel] = (Get-LfHash $row.Bytes) }
            'Guncelle' { $hashMap[$row.Rel] = (Get-BytesHash $row.Bytes); $lfHashMap[$row.Rel] = (Get-LfHash $row.Bytes) }
            'AgentsGuncelle' { $hashMap[$row.Rel] = (Get-BytesHash $row.Bytes); $lfHashMap[$row.Rel] = (Get-LfHash $row.Bytes) }
            'Ayni' { $hashMap[$row.Rel] = $row.CurHash; $lfHashMap[$row.Rel] = $row.CurLfHash }
            'AgentsAyni' { if (-not $hashMap.Contains($row.Rel)) { $hashMap[$row.Rel] = $row.CurHash; $lfHashMap[$row.Rel] = $row.CurLfHash } }
        }
    }
    $installedFiles = @($hashMap.Keys | ForEach-Object {
        if ($lfHashMap.ContainsKey($_)) { [pscustomobject]@{ path = $_; sha256 = $hashMap[$_]; lfSha256 = $lfHashMap[$_] } }
        else { [pscustomobject]@{ path = $_; sha256 = $hashMap[$_] } }
    })
    $newRecord = [ordered]@{}
    foreach ($property in $record.PSObject.Properties) { $newRecord[$property.Name] = $property.Value }
    $newRecord['schemaVersion'] = 1
    $newRecord['templateVersion'] = $version.version
    $newRecord['packageStatus'] = $version.packageStatus
    $newRecord['updatedAt'] = [DateTimeOffset]::Now.ToString('o')
    $newRecord['pendingFeatures'] = $pendingFeatures
    $newRecord['sourceFiles'] = $sourceFiles.ToArray()
    $newRecord['installedFiles'] = $installedFiles
    if ($null -ne $finalCommonLf) {
        $newRecord['agentsCommonLfSha256'] = $finalCommonLf
        $newRecord.Remove('agentsCommonSha256')
    }
    return ,$utf8.GetBytes((ConvertTo-Json -InputObject $newRecord -Depth 8) + [Environment]::NewLine)
}

try {
    if ($PSVersionTable.PSVersion -lt [version]'5.1') { throw 'Windows PowerShell 5.1 veya daha yenisi gerekir.' }
    $sourceRoot = Get-LocalPath $PSScriptRoot
    $targetRoot = Get-LocalPath $TargetDirectory
    if ($targetRoot -eq [IO.Path]::GetPathRoot($targetRoot).TrimEnd('\')) { throw 'Sürücü köküne güncelleme yapılmaz.' }
    if ((Test-InDirectory $targetRoot $sourceRoot) -or (Test-InDirectory $sourceRoot $targetRoot)) { throw 'Kaynak paketle iç içe bir hedefe güncelleme yapılmaz.' }
    $profileRoot = Get-LocalPath ([Environment]::GetFolderPath('UserProfile'))
    if ($targetRoot -eq $profileRoot) { throw 'Kullanıcı ev klasörüne güncelleme yapılmaz; bir proje klasörü seç.' }
    $protectedRoots = @((Join-Path $profileRoot '.codex'), (Join-Path $profileRoot '.claude'), (Join-Path $profileRoot '.gemini'), (Join-Path $profileRoot '.agents'), (Join-Path $profileRoot '.vscode'), (Join-Path $profileRoot '.vscode-insiders'))
    $appDataRoot = [Environment]::GetFolderPath('ApplicationData')
    if (-not [string]::IsNullOrWhiteSpace($appDataRoot)) {
        $protectedRoots += Join-Path $appDataRoot 'Code\User'
        $protectedRoots += Join-Path $appDataRoot 'Code - Insiders\User'
    }
    foreach ($variableName in @('CODEX_HOME', 'CLAUDE_CONFIG_DIR', 'GEMINI_CLI_HOME')) {
        $configuredRoot = [Environment]::GetEnvironmentVariable($variableName)
        if (-not [string]::IsNullOrWhiteSpace($configuredRoot)) { $protectedRoots += Get-LocalPath $configuredRoot }
    }
    foreach ($protectedRoot in $protectedRoots) {
        if (Test-InDirectory $targetRoot (Get-LocalPath $protectedRoot)) { throw 'Global yapay zekâ dizinine güncelleme yapılmaz.' }
    }
    Assert-UnredirectedPath $sourceRoot
    Assert-UnredirectedPath $targetRoot
    if (-not (Test-Path -LiteralPath $targetRoot -PathType Container)) { throw 'Hedef klasör yok; önce kur.ps1 ile kurulum yapılmalı.' }

    $migrationScriptPath = Join-Path $sourceRoot 'gecis.ps1'
    if (-not (Test-Path -LiteralPath $migrationScriptPath -PathType Leaf)) { throw 'Kaynak pakette gecis.ps1 eksik.' }
    Assert-UnredirectedPath $migrationScriptPath
    # Windows PowerShell 5.1 BOM'suz betiği ANSI okur; Türkçe başlık ve durum eşleşmeleri hata vermeden tutmazdı.
    [byte[]]$migrationBytes = [IO.File]::ReadAllBytes($migrationScriptPath)
    if ($migrationBytes.Length -lt 3 -or $migrationBytes[0] -ne 239 -or $migrationBytes[1] -ne 187 -or $migrationBytes[2] -ne 191) { throw 'PowerShell betiği UTF-8 BOM içermeli: gecis.ps1' }
    . $migrationScriptPath

    $lastMigration = Get-MigrationLog $targetRoot
    if ($GeriAl) {
        if ($null -eq $lastMigration) { throw 'Geri alınacak geçiş yok (.ai-sablon/yedek altında geçiş günlüğü bulunamadı).' }
        $undo = Get-UndoSteps $targetRoot $lastMigration.Directory $lastMigration.Operations
        Write-Output ('Geri alınacak geçiş: v' + $lastMigration.FromVersion + ' -> v' + $lastMigration.ToVersion + ', ' + $undo.Steps.Count + ' işlem')
        if ($undo.Changed.Count -gt 0) { throw ('Geçişten sonra değişen dosyalar var; üzerlerine yazmamak için geri alınmaz:' + [Environment]::NewLine + ($undo.Changed -join [Environment]::NewLine) + [Environment]::NewLine + 'Geçiş commit edildiyse o commit için git revert kullan.') }
        if ($undo.Blocked.Count -gt 0) { throw ('Geri almayı yarıda bırakacak engeller var; hiçbir şey geri alınmadı:' + [Environment]::NewLine + ($undo.Blocked -join [Environment]::NewLine)) }
        if (-not $Uygula) { Write-Output 'Kuru çalıştırma: hiçbir dosya yazılmadı. Geri almak için -Uygula ekle.'; exit 0 }
        # Geri alma da kesilebilir; bitene kadar günlük yarım geçiş gösterir ve aynı komut kaldığı yerden sürer.
        try {
            Save-MigrationLog $lastMigration.Directory 'basladi' $lastMigration.FromVersion $lastMigration.ToVersion $lastMigration.Operations
            Undo-Migration $targetRoot $lastMigration.Directory $lastMigration.Operations
            Save-MigrationLog $lastMigration.Directory 'geri-alindi' $lastMigration.FromVersion $lastMigration.ToVersion $lastMigration.Operations
        } catch {
            $stateReported = $true
            throw ('Geri alma bitmedi; ' + $undo.Steps.Count + ' işlemden ' + $undoneSteps + ' tanesi geri alındı: ' + $_.Exception.Message + [Environment]::NewLine + 'Engeli kaldırıp aynı komutu yeniden çalıştır, kaldığı yerden sürer: ' + $undoCommand)
        }
        Write-Output ('Geçiş geri alındı: ' + $undoneSteps + ' işlem. Dosyalar geçişten önceki hâlinde.')
        exit 0
    }
    if ($null -ne $lastMigration -and $lastMigration.State -eq 'basladi') { throw ('Yarım kalmış bir geçiş var. Önce geri al: ' + $undoCommand) }

    # --- Kaynak paket (kur.ps1 ile aynı doğrulamalar) ---
    $versionPath = Join-Path $sourceRoot 'surum.json'
    if (-not (Test-Path -LiteralPath $versionPath -PathType Leaf)) { throw 'Kaynak pakette surum.json eksik.' }
    Assert-UnredirectedPath $versionPath
    [byte[]]$versionBytes = [IO.File]::ReadAllBytes($versionPath)
    if ($versionBytes.Length -ge 3 -and $versionBytes[0] -eq 239 -and $versionBytes[1] -eq 187 -and $versionBytes[2] -eq 191) { throw 'surum.json UTF-8 BOM olmadan kaydedilmeli.' }
    $version = $utf8.GetString($versionBytes) | ConvertFrom-Json
    if ($version.schemaVersion -ne 2 -or $version.version -notmatch '^\d+\.\d+\.\d+$' -or $version.packageStatus -notin @('development', 'release') -or $version.minimumPowerShellVersion -ne '5.1') { throw 'Sürüm kaydının biçimi veya alanları geçersiz.' }
    $knownAgentsCommonLfSha256 = @()
    if ($null -ne $version.PSObject.Properties['knownAgentsCommonLfSha256']) {
        $knownAgentsCommonLfSha256 = $version.knownAgentsCommonLfSha256
        if ($knownAgentsCommonLfSha256 -isnot [array] -or $knownAgentsCommonLfSha256.Count -gt 100) { throw 'Sürüm kaydındaki bilinen hash listesi geçersiz.' }
        if (@($knownAgentsCommonLfSha256 | Where-Object { $_ -isnot [string] -or $_ -cnotmatch '^[0-9a-f]{64}$' }).Count -gt 0 -or @($knownAgentsCommonLfSha256 | Select-Object -Unique).Count -ne $knownAgentsCommonLfSha256.Count) { throw 'Sürüm kaydındaki bilinen hash listesi geçersiz.' }
    }

    if (@($version.copyFiles).Count -lt 1 -or @($version.copyFiles).Count -gt 100) { throw 'Sürüm kaydının kaynak dosya listesi geçersiz.' }
    $allowedSourcePrefixes = @('genel/', 'sablon/')
    $blockedTargetPrefixes = @('.git/', '.claude/', '.codex/', '.gemini/', '.agents/', '.agent/', '.vscode/', '.ai-sablon/')
    $requiredTargets = @('AGENTS.md', 'kontrol.json', 'docs/DURUM.md', 'docs/rehber/kontrol.py')
    $expectedGenerated = @('CLAUDE.md', 'GEMINI.md', '.ai-sablon/kurulum.json')
    if (@($version.generatedFiles).Count -ne 3 -or @(Compare-Object ($version.generatedFiles | Sort-Object) ($expectedGenerated | Sort-Object)).Count -ne 0) { throw 'Üretilecek dosya listesi geçersiz.' }
    $pendingFeatures = @($version.pendingFeatures | Where-Object { $null -ne $_ })
    if (@($pendingFeatures | Where-Object { $_ -isnot [string] -or $_ -notmatch '^[a-z0-9-]+$' }).Count -gt 0 -or @($pendingFeatures | Select-Object -Unique).Count -ne $pendingFeatures.Count) { throw 'Bekleyen bileşen listesi geçersiz.' }

    # --- Hedefteki kurulum kaydı ---
    $aiDir = Get-PackagePath $targetRoot '.ai-sablon'
    $recordPath = Get-PackagePath $targetRoot '.ai-sablon/kurulum.json'
    Assert-UnredirectedPath $aiDir
    Assert-UnredirectedPath $recordPath
    if (-not (Test-Path -LiteralPath $recordPath -PathType Leaf)) { throw 'Hedefte .ai-sablon/kurulum.json yok; bu klasör kur.ps1 ile kurulmamış.' }
    [byte[]]$recordBytes = [IO.File]::ReadAllBytes($recordPath)
    try { $record = $utf8.GetString($recordBytes) | ConvertFrom-Json } catch { throw ('Kurulum kaydı okunamadı veya bozuk: ' + $_.Exception.Message) }
    if ($null -eq $record -or $record.schemaVersion -ne 1) { throw 'Kurulum kaydının şema sürümü desteklenmiyor.' }
    if ($record.templateVersion -isnot [string] -or $record.templateVersion -notmatch '^\d+\.\d+\.\d+$') { throw 'Kurulum kaydındaki sürüm geçersiz.' }
    # v0.6.0 belge düzenini değiştirdi. Eski kurulumda yalnız AGENTS.md yenilenseydi yeni çekirdek ile eski rehberler ve açık aşama yan yana kalırdı.
    if ([version]$record.templateVersion -lt [version]'0.2.0') { throw ('v' + $record.templateVersion + ' kurulumundan geçiş desteklenmiyor.') }
    $isMigration = [version]$record.templateVersion -lt [version]'0.6.0'
    if ([version]$record.templateVersion -gt [version]$version.version) { throw ('Kurulu sürüm (' + $record.templateVersion + ') bu paketten (' + $version.version + ') yeni; eski pakete geri dönülmez.') }
    $recordedHashes = @{}
    $recordedLfHashes = @{}
    $recordOrder = New-Object 'Collections.Generic.List[string]'
    foreach ($entry in @($record.installedFiles)) {
        if ($null -eq $entry -or $entry.path -isnot [string] -or $entry.sha256 -isnot [string] -or $entry.sha256 -cnotmatch '^[0-9a-f]{64}$') { throw 'Kurulum kaydındaki installedFiles girdisi geçersiz.' }
        if ($recordedHashes.ContainsKey($entry.path)) { throw ('Kurulum kaydında tekrarlı yol: ' + $entry.path) }
        $recordedHashes[$entry.path] = $entry.sha256
        if ($null -ne $entry.PSObject.Properties['lfSha256']) {
            if ($entry.lfSha256 -isnot [string] -or $entry.lfSha256 -cnotmatch '^[0-9a-f]{64}$') { throw 'Kurulum kaydındaki installedFiles lfSha256 girdisi geçersiz.' }
            $recordedLfHashes[$entry.path] = $entry.lfSha256
        }
        $recordOrder.Add($entry.path)
    }
    $recordedCommonLf = $null
    $recordedCommonBytes = $null
    if ($null -ne $record.PSObject.Properties['agentsCommonLfSha256']) {
        if ($record.agentsCommonLfSha256 -isnot [string] -or $record.agentsCommonLfSha256 -cnotmatch '^[0-9a-f]{64}$') { throw 'Kurulum kaydındaki agentsCommonLfSha256 geçersiz.' }
        $recordedCommonLf = $record.agentsCommonLfSha256
    } elseif ($null -ne $record.PSObject.Properties['agentsCommonSha256']) {
        if ($record.agentsCommonSha256 -isnot [string] -or $record.agentsCommonSha256 -cnotmatch '^[0-9a-f]{64}$') { throw 'Kurulum kaydındaki agentsCommonSha256 geçersiz.' }
        $recordedCommonBytes = $record.agentsCommonSha256
    }

    $payload = New-Object 'Collections.Generic.List[object]'
    $sourceFiles = New-Object 'Collections.Generic.List[object]'
    $seenTargets = @{}
    foreach ($copy in $version.copyFiles) {
        if ($copy.source -isnot [string] -or $copy.target -isnot [string] -or $seenTargets.ContainsKey($copy.target)) { throw 'Kaynak/hedef dosya eşlemesi geçersiz veya tekrarlı.' }
        if (@($allowedSourcePrefixes | Where-Object { $copy.source.StartsWith($_, [StringComparison]::Ordinal) }).Count -eq 0) { throw ('Kaynak şablon klasörlerinin dışında: ' + $copy.source) }
        if (@($blockedTargetPrefixes | Where-Object { $copy.target.StartsWith($_, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0 -or $copy.target -in $expectedGenerated) { throw ('Bu hedefe dosya kopyalanamaz: ' + $copy.target) }
        $sourcePath = Get-PackagePath $sourceRoot $copy.source
        $targetPath = Get-PackagePath $targetRoot $copy.target
        Assert-UnredirectedPath $sourcePath
        if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) { throw ('Kaynak dosya eksik: ' + $copy.source) }
        [byte[]]$sourceBytes = [IO.File]::ReadAllBytes($sourcePath)
        $sourceHash = Get-BytesHash $sourceBytes
        if ([IO.Path]::GetExtension($copy.source) -in @('.md', '.json', '.py')) {
            $isPlainUtf8 = -not ($sourceBytes.Length -ge 3 -and $sourceBytes[0] -eq 239 -and $sourceBytes[1] -eq 187 -and $sourceBytes[2] -eq 191)
            try { $utf8.GetString($sourceBytes) | Out-Null } catch { $isPlainUtf8 = $false }
            if (-not $isPlainUtf8) { throw ('Kaynak dosya BOM''suz UTF-8 olmalı: ' + $copy.source) }
        }
        if ($copy.source.EndsWith('.ps1') -and ($sourceBytes.Length -lt 3 -or $sourceBytes[0] -ne 239 -or $sourceBytes[1] -ne 187 -or $sourceBytes[2] -ne 191)) { throw ('PowerShell betiği UTF-8 BOM içermeli: ' + $copy.source) }
        $sourceFiles.Add([pscustomobject]@{path=$copy.source; sha256=$sourceHash})
        $payload.Add([pscustomobject]@{relativePath=$copy.target; path=$targetPath; bytes=$sourceBytes; sha256=$sourceHash; lfSha256=(Get-LfHash $sourceBytes)})
        $seenTargets[$copy.target] = $true
    }
    foreach ($requiredTarget in $requiredTargets) { if (-not $seenTargets.ContainsKey($requiredTarget)) { throw ('Zorunlu kurulum dosyası eksik: ' + $requiredTarget) } }
    if ($version.packageStatus -eq 'release' -and $pendingFeatures.Count -gt 0) { throw 'Yayımlanmış paket bekleyen bileşen içeremez.' }
    $kurScriptPath = Join-Path $sourceRoot 'kur.ps1'
    if (-not (Test-Path -LiteralPath $kurScriptPath -PathType Leaf)) { throw 'Kaynak pakette kur.ps1 eksik.' }
    Assert-UnredirectedPath $kurScriptPath
    $sourceFiles.Add([pscustomobject]@{path='surum.json'; sha256=(Get-BytesHash $versionBytes)})
    $sourceFiles.Add([pscustomobject]@{path='kur.ps1'; sha256=(Get-BytesHash ([IO.File]::ReadAllBytes($kurScriptPath)))})
    $sourceFiles.Add([pscustomobject]@{path='guncelle.ps1'; sha256=(Get-BytesHash ([IO.File]::ReadAllBytes($PSCommandPath)))})
    $sourceFiles.Add([pscustomobject]@{path='gecis.ps1'; sha256=(Get-BytesHash $migrationBytes)})

    # CLAUDE.md ve GEMINI.md metinleri kur.ps1 ile aynı olmalı.
    $claudeText = "@AGENTS.md`n"
    [byte[]]$claudeBytes = $utf8.GetBytes($claudeText)
    $payload.Add([pscustomobject]@{relativePath='CLAUDE.md'; path=(Get-PackagePath $targetRoot 'CLAUDE.md'); bytes=$claudeBytes; sha256=(Get-BytesHash $claudeBytes); lfSha256=(Get-LfHash $claudeBytes)})
    $geminiText = "@AGENTS.md`n"
    [byte[]]$geminiBytes = $utf8.GetBytes($geminiText)
    $payload.Add([pscustomobject]@{relativePath='GEMINI.md'; path=(Get-PackagePath $targetRoot 'GEMINI.md'); bytes=$geminiBytes; sha256=(Get-BytesHash $geminiBytes); lfSha256=(Get-LfHash $geminiBytes)})

    $newAgentsItem = @($payload | Where-Object { $_.relativePath -eq 'AGENTS.md' })[0]
    $newAgentsSplit = Split-AgentsBytes $newAgentsItem.bytes
    if ($null -eq $newAgentsSplit) { throw 'AGENTS.md kaynağında "## Projeye özel kurallar" başlığı tam bir kez bulunmalı.' }
    $newCommonLfHash = Get-LfHash $newAgentsSplit.Common

    # --- Plan (bu aşamada hiçbir şey yazılmaz) ---
    $plan = New-Object 'Collections.Generic.List[object]'
    $newRecordedHashes = @{}
    $problems = New-Object 'Collections.Generic.List[string]'
    $finalCommonLf = $recordedCommonLf
    $agentsManualBytes = $null
    foreach ($item in $payload) {
        $rel = $item.relativePath
        $entry = [pscustomobject]@{ Rel = $rel; Path = $item.path; Action = ''; Detail = ''; Bytes = $null; CurHash = $null; CurLfHash = $null; NewHash = $item.sha256; NewLfHash = $item.lfSha256 }
        $plan.Add($entry)
        Assert-UnredirectedPath $item.path
        $exists = Test-Path -LiteralPath $item.path
        if ($exists -and -not (Test-Path -LiteralPath $item.path -PathType Leaf)) { throw ('Dosya yerine klasör var: ' + $rel) }
        $recordedHash = $null
        if ($recordedHashes.ContainsKey($rel)) { $recordedHash = $recordedHashes[$rel] }
        if (-not $exists) {
            if ($null -ne $recordedHash) { $entry.Action = 'Silinmis'; $entry.Detail = 'kayıtlı ama hedefte yok; kullanıcı silmiş sayıldı, geri yazılmaz' }
            else {
                $entry.Action = 'Ekle'; $entry.Bytes = $item.bytes
                # Üst yollardan biri dosyaysa yazma aşamasında kısmi durum oluşmasın diye şimdi yakala.
                $blockingParent = Get-BlockingParent $targetRoot $item.path
                if ($null -ne $blockingParent) { $problems.Add('Üst yol dosya: ' + $blockingParent) }
            }
            continue
        }
        [byte[]]$currentBytes = [IO.File]::ReadAllBytes($item.path)
        $entry.CurHash = Get-BytesHash $currentBytes
        $entry.CurLfHash = Get-LfHash $currentBytes
        if ($rel -eq 'AGENTS.md') {
            $currentSplit = $null
            try { $currentSplit = Split-AgentsBytes $currentBytes } catch { $currentSplit = $null }
            if ($null -eq $currentSplit) { $entry.Action = 'AgentsDokunma'; $entry.Detail = '"## Projeye özel kurallar" başlığı tam bir kez bulunamadı veya dosya UTF-8 değil; dokunulmadı'; $agentsManualBytes = $newAgentsSplit.Common; continue }
            $currentCommonLfHash = Get-LfHash $currentSplit.Common
            if ($currentCommonLfHash -eq $newCommonLfHash) { $entry.Action = 'AgentsAyni'; $entry.Detail = 'ortak kısım güncel'; $finalCommonLf = $newCommonLfHash; continue }
            $canUpdateCommon = ($null -ne $recordedCommonLf -and $currentCommonLfHash -eq $recordedCommonLf)
            if ($null -eq $recordedCommonLf -and $null -ne $recordedCommonBytes) {
                $canUpdateCommon = ((Get-BytesHash $currentSplit.Common) -eq $recordedCommonBytes)
            }
            $knownOldCommon = $false
            if (-not $canUpdateCommon -and $knownAgentsCommonLfSha256 -contains $currentCommonLfHash) {
                $canUpdateCommon = $true
                $knownOldCommon = $true
            }
            if ($canUpdateCommon) {
                if (Test-ReadOnlyFile $item.path) { $problems.Add('Salt okunur dosya: ' + $rel) }
                $newCommonText = $utf8.GetString($newAgentsSplit.Common).Replace("`r`n", "`n")
                $currentCommonText = $utf8.GetString($currentSplit.Common)
                if ($currentCommonText.Contains("`r`n") -and -not [regex]::IsMatch($currentCommonText, '(?<!\r)\n')) {
                    $newCommonText = $newCommonText.Replace("`n", "`r`n")
                }
                [byte[]]$newCommonBytes = $utf8.GetBytes($newCommonText)
                $merged = New-Object byte[] ($newCommonBytes.Length + $currentSplit.Tail.Length)
                [Array]::Copy($newCommonBytes, 0, $merged, 0, $newCommonBytes.Length)
                [Array]::Copy($currentSplit.Tail, 0, $merged, $newCommonBytes.Length, $currentSplit.Tail.Length)
                $entry.Action = 'AgentsGuncelle'; $entry.Detail = 'ortak kısım yenilenecek, "Projeye özel kurallar" bölümü korunacak'; $entry.Bytes = $merged
                if ($knownOldCommon) { $entry.Detail += '; bilinen eski sürüm ortak kısmı' }
                $finalCommonLf = $newCommonLfHash
                continue
            }
            $entry.Action = 'AgentsElle'
            if ($null -eq $recordedCommonLf -and $null -eq $recordedCommonBytes) { $entry.Detail = 'kayıtta ortak kısım hash alanı yok (eski kurulum); ortak kısma dokunulmadı' } else { $entry.Detail = 'ortak kısım kurulumdan sonra değiştirilmiş; dokunulmadı' }
            $agentsManualBytes = $newAgentsSplit.Common
            continue
        }
        if ($entry.CurHash -eq $item.sha256 -or $entry.CurLfHash -eq $item.lfSha256) { $entry.Action = 'Ayni'; continue }
        $recordedLfHash = $null
        if ($recordedLfHashes.ContainsKey($rel)) { $recordedLfHash = $recordedLfHashes[$rel] }
        $unmodified = ($null -ne $recordedHash -and $entry.CurHash -eq $recordedHash) -or ($null -ne $recordedLfHash -and $entry.CurLfHash -eq $recordedLfHash) -or ($null -eq $recordedLfHash -and $null -ne $recordedHash -and $entry.CurLfHash -eq $recordedHash)
        if ($unmodified) {
            if (Test-ReadOnlyFile $item.path) { $problems.Add('Salt okunur dosya: ' + $rel) }
            $updateBytes = $item.bytes
            if ($rel.EndsWith('.md')) {
                $currentText = $null
                try { $currentText = $utf8.GetString($currentBytes) } catch { $currentText = $null }
                if ($null -ne $currentText -and $currentText.Contains("`r`n") -and -not [regex]::IsMatch($currentText, '(?<!\r)\n')) {
                    $newText = $utf8.GetString($item.bytes).Replace("`r`n", "`n").Replace("`n", "`r`n")
                    $updateBytes = $utf8.GetBytes($newText)
                }
            }
            $entry.Action = 'Guncelle'; $entry.Bytes = $updateBytes
            continue
        }
        $entry.Action = 'Kullanici'
        if ($null -eq $recordedHash) { $entry.Detail = 'kayıtta yok ve içerik farklı' } else { $entry.Detail = 'kurulumdan sonra değiştirilmiş' }
    }
    $payloadPaths = @{}
    foreach ($item in $payload) { $payloadPaths[$item.relativePath] = $true }
    $orphans = @($recordOrder | Where-Object { -not $payloadPaths.ContainsKey($_) })
    if ($problems.Count -gt 0) { throw ('Yazılamayacak dosyalar var; hiçbir şey değiştirilmedi:' + [Environment]::NewLine + ($problems -join [Environment]::NewLine)) }

    # --- Eski düzenden geçiş ---
    if ($isMigration) {
        $migration = New-MigrationPlan $targetRoot $record.templateVersion $version.version $plan.ToArray() $recordedHashes $recordedLfHashes
        Write-Output ('Hedef: ' + $targetRoot)
        Write-Output ('Eski düzenden geçiş: v' + $record.templateVersion + ' -> v' + $version.version)
        Write-MigrationReport $migration
        if ($migration.Blocks.Count -gt 0) { throw ('Geçiş şimdi yapılamaz:' + [Environment]::NewLine + (@($migration.Blocks | ForEach-Object { '  - ' + $_ }) -join [Environment]::NewLine)) }
        if (-not $Uygula) { Write-Output 'Kuru çalıştırma: hiçbir dosya yazılmadı. Uygulamak için -Uygula ekle.'; exit 0 }

        # Durum notunun içeriği pakettekinden farklı; kayıtta kurulu metin gibi görünmesin.
        foreach ($row in $plan) { if ($row.Rel -eq 'docs/DURUM.md') { $row.Action = 'Gecis' } }
        [byte[]]$migratedRecord = New-RecordBytes $plan.ToArray() @($recordOrder | Where-Object { $payloadPaths.ContainsKey($_) })
        $operations = $migration.Operations.ToArray() + [pscustomobject]@{ Kind = 'degistir'; Path = '.ai-sablon/kurulum.json'; From = $null; Bytes = $migratedRecord; Hash = (Get-BytesHash $migratedRecord); OldHash = (Get-BytesHash $recordBytes); Note = '' }
        Invoke-Migration $targetRoot (Get-FreeBackupDirectory $targetRoot) $record.templateVersion $version.version $operations
        Write-Output ('Geçiş tamamlandı: ' + $operations.Count + ' işlem.')
        Write-Output ('Sıradaki: farkı gözden geçir, commit et, sonra ajana "' + $migrationJob + ' işini uygula" de.')
        Write-Output ('Geri almak için: ' + $undoCommand)
        exit 0
    }

    # --- Rapor ---
    $labels = [ordered]@{
        Ekle = 'Eklenecek'
        Guncelle = 'Güncellenecek'
        AgentsGuncelle = 'AGENTS.md ortak kısmı güncellenecek'
        AgentsAyni = 'AGENTS.md ortak kısmı zaten güncel'
        AgentsElle = 'AGENTS.md elle birleştirme gerekiyor'
        AgentsDokunma = 'AGENTS.md dokunulmadı'
        Ayni = 'Aynı (işlem yok)'
        Kullanici = 'Kullanıcı değiştirmiş (dokunulmayacak)'
        Silinmis = 'Kullanıcı silmiş (geri yazılmayacak)'
    }
    Write-Output ('Hedef: ' + $targetRoot)
    Write-Output ('Kurulu sürüm: v' + $record.templateVersion + ' -> paket sürümü: v' + $version.version)
    foreach ($key in $labels.Keys) {
        $rows = @($plan | Where-Object { $_.Action -eq $key })
        if ($rows.Count -eq 0) { continue }
        Write-Output ($labels[$key] + ' (' + $rows.Count + '):')
        foreach ($row in $rows) { if ($row.Detail) { Write-Output ('  ' + $row.Rel + ' - ' + $row.Detail) } else { Write-Output ('  ' + $row.Rel) } }
    }
    if ($orphans.Count -gt 0) {
        Write-Output ('Artık şablonda yok (silinmeyecek) (' + $orphans.Count + '):')
        foreach ($orphan in $orphans) { Write-Output ('  ' + $orphan) }
    }

    # --- Yazma öncesi son kontrol (kuru çalıştırma da aynı engelde durur) ---
    $backupName = [IO.Path]::GetFileName((Get-FreeBackupDirectory $targetRoot))
    $manualPath = Get-PackagePath $targetRoot '.ai-sablon/yeni-AGENTS-ortak.md'
    Assert-UnredirectedPath $manualPath

    $overwrites = New-Object 'Collections.Generic.List[object]'
    foreach ($row in $plan) { if ($row.Action -eq 'Guncelle' -or $row.Action -eq 'AgentsGuncelle') { $overwrites.Add([pscustomobject]@{ Rel = $row.Rel; Path = $row.Path; ExpectedHash = $row.CurHash }) } }
    $manualExists = ($null -ne $agentsManualBytes) -and (Test-Path -LiteralPath $manualPath)
    if ($manualExists) { $overwrites.Add([pscustomobject]@{ Rel = '.ai-sablon/yeni-AGENTS-ortak.md'; Path = $manualPath; ExpectedHash = (Get-BytesHash ([IO.File]::ReadAllBytes($manualPath))) }) }

    $versionChanged = ($record.templateVersion -ne $version.version)
    $anyChange = @($plan | Where-Object { $_.Action -in @('Ekle', 'Guncelle', 'AgentsGuncelle') }).Count -gt 0
    $refreshNeeded = @($plan | Where-Object { $_.Action -eq 'Ayni' -and $recordedHashes.ContainsKey($_.Rel) -and ($recordedHashes[$_.Rel] -ne $_.CurHash -or ($recordedLfHashes.ContainsKey($_.Rel) -and $recordedLfHashes[$_.Rel] -ne $_.CurLfHash)) }).Count -gt 0
    # Değer aynı kalsa da eski alanın yeni LF alanına taşınması kaydı yenilemeyi gerektirir.
    $commonChanged = ($finalCommonLf -ne $recordedCommonLf) -or ($null -ne $finalCommonLf -and $null -ne $record.PSObject.Properties['agentsCommonSha256'])
    $writeRecord = $anyChange -or $versionChanged -or $refreshNeeded -or $commonChanged
    if ($writeRecord) { $overwrites.Add([pscustomobject]@{ Rel = '.ai-sablon/kurulum.json'; Path = $recordPath; ExpectedHash = (Get-BytesHash $recordBytes) }) }

    # Kayıt ve elle birleştirme dosyası salt okunursa yazmadan önce dur (yarım güncelleme olmasın).
    if ($overwrites.Count -gt 0 -and (Test-Path -LiteralPath (Get-PackagePath $targetRoot '.ai-sablon/yedek') -PathType Leaf)) { throw 'Klasör yerine dosya var: .ai-sablon/yedek' }
    if ($writeRecord -and (Test-ReadOnlyFile $recordPath)) { throw 'Salt okunur dosya, hiçbir dosya değiştirilmedi: .ai-sablon/kurulum.json' }
    if ($manualExists -and (Test-ReadOnlyFile $manualPath)) { throw 'Salt okunur dosya, hiçbir dosya değiştirilmedi: .ai-sablon/yeni-AGENTS-ortak.md' }

    if (-not $Uygula) {
        Write-Output 'Kuru çalıştırma: hiçbir dosya yazılmadı. Uygulamak için -Uygula ekle.'
    } else {
        # --- Uygulama ---
        if ($overwrites.Count -eq 0 -and $null -eq $agentsManualBytes -and -not $anyChange) {
            Write-Output 'Güncellenecek bir şey yok.'
        } else {
            # 1. aşama: bütün yedekler alınır ve doğrulanır; biri başarısızsa hiçbir dosya değiştirilmez.
            $backupPaths = @{}
            foreach ($target in $overwrites) {
                $backupPath = Get-PackagePath $targetRoot ('.ai-sablon/yedek/' + $backupName + '/' + $target.Rel)
                Assert-UnredirectedPath $backupPath
                [byte[]]$original = [IO.File]::ReadAllBytes($target.Path)
                if ((Get-BytesHash $original) -ne $target.ExpectedHash) { throw ('Yedek öncesi dosya değişmiş, işlem durduruldu (hiçbir dosya değiştirilmedi): ' + $target.Rel) }
                try {
                    Write-NewFile $backupPath $original
                    if ((Get-BytesHash ([IO.File]::ReadAllBytes($backupPath))) -ne $target.ExpectedHash) { throw 'Yedek doğrulanamadı.' }
                } catch { throw ('Yedek alınamadı, hiçbir dosya değiştirilmedi: ' + $target.Rel + ' (' + $_.Exception.Message + ')') }
                $backupPaths[$target.Rel] = $backupPath
            }

            # 2. aşama: yazma. Hiçbir dosya silinmez.
            $writeStarted = $true
            $failures = New-Object 'Collections.Generic.List[string]'
            foreach ($row in $plan) {
                if ($row.Action -eq 'Ekle') {
                    try { Write-NewFile $row.Path $row.Bytes; $changeLog.Add('Eklendi: ' + $row.Rel) }
                    catch { $failures.Add('Eklenemedi: ' + $row.Rel + ' (' + $_.Exception.Message + ')') }
                } elseif ($row.Action -eq 'Guncelle' -or $row.Action -eq 'AgentsGuncelle') {
                    try {
                        if ((Get-BytesHash ([IO.File]::ReadAllBytes($row.Path))) -ne $row.CurHash) { throw 'dosya planlamadan sonra değişmiş' }
                        Write-ExistingFile $row.Path $row.Bytes
                        $changeLog.Add('Güncellendi: ' + $row.Rel + ' (yedek: ' + $backupPaths[$row.Rel] + ')')
                    } catch { $failures.Add('Güncellenemedi: ' + $row.Rel + ' (' + $_.Exception.Message + ')') }
                }
            }
            if ($null -ne $agentsManualBytes) {
                try {
                    if ($manualExists) { Write-ExistingFile $manualPath $agentsManualBytes } else { Write-NewFile $manualPath $agentsManualBytes }
                    $changeLog.Add('Yazıldı: .ai-sablon/yeni-AGENTS-ortak.md (AGENTS.md ortak kısmının yeni hâli; elle birleştir)')
                } catch { $failures.Add('Yazılamadı: .ai-sablon/yeni-AGENTS-ortak.md (' + $_.Exception.Message + ')') }
            }
            if ($failures.Count -gt 0) { throw ('Bazı dosyalar yazılamadı; kurulum kaydı güncellenmedi:' + [Environment]::NewLine + ($failures -join [Environment]::NewLine)) }

            # 3. aşama: bütün yazmalar başarılıysa kayıt en son güncellenir.
            if ($writeRecord) {
                [byte[]]$newRecordBytes = New-RecordBytes $plan $recordOrder.ToArray()
                Write-ExistingFile $recordPath $newRecordBytes
                $changeLog.Add('Güncellendi: .ai-sablon/kurulum.json (yedek: ' + $backupPaths['.ai-sablon/kurulum.json'] + ')')
            }
            Write-Output ('Güncelleme tamamlandı: ' + $changeLog.Count + ' işlem.')
            foreach ($line in $changeLog) { Write-Output ('  ' + $line) }
            if ($null -ne $agentsManualBytes) { Write-Output 'UYARI: AGENTS.md ortak kısmı otomatik güncellenmedi; .ai-sablon/yeni-AGENTS-ortak.md dosyasını AGENTS.md ile elle birleştir.' }
        }
    }
} catch {
    [Console]::Error.WriteLine(('Güncelleme başarısız: ' + $_.Exception.Message))
    if ($stateReported) { exit 1 }
    if ($writeStarted) {
        [Console]::Error.WriteLine('Tamamlanmamış işlem; otomatik silme veya geri alma yapılmadı.')
        [Console]::Error.WriteLine(('Değişen dosyalar ve yedekler:' + [Environment]::NewLine + ($changeLog -join [Environment]::NewLine)))
        [Console]::Error.WriteLine(('Oluşan klasörler:' + [Environment]::NewLine + ($createdDirectories -join [Environment]::NewLine)))
    } else { [Console]::Error.WriteLine('Ön kontrol veya yedekleme başarısız; hedefteki hiçbir dosya değiştirilmedi.') }
    exit 1
}
