$DataDir = ""
foreach ($a in $args) {
    if ($a -like "--data-dir=*") { $DataDir = $a.Substring(11).Trim('"') }
    elseif ($a -like "-DataDir=*") { $DataDir = $a.Substring(9).Trim('"') }
}

$ErrorActionPreference = "Stop"
[Console]::InputEncoding  = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)

$PluginRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$UiPath     = Join-Path $PluginRoot "ui\dashboard.html"
$ServerVersion = "0.8.0"
$script:LastTitleSource = "saved_cache"
$script:TranscriptCache = @{}
$script:TokenHistory    = @{}
$script:SessionBaseline = @{}
$script:AgyCache        = $null
$script:AgyCacheTtlSec  = 60
$WallpaperStateFile     = $null

if ([string]::IsNullOrWhiteSpace($DataDir)) {
    $DataDir = Join-Path $env:LOCALAPPDATA "prism-studio"
}
if (-not (Test-Path $DataDir)) {
    New-Item -ItemType Directory -Path $DataDir -Force | Out-Null
}
$StateFile = Join-Path $DataDir "quota_state.json"
$WallpaperStateFile = Join-Path $DataDir "wallpaper_state.json"

function Get-WallpaperState {
    $assetsDir = Join-Path $PluginRoot "assets"
    $themesDir = Join-Path $PluginRoot "themes"
    $themeFile = Join-Path $themesDir "custom-wallpaper.json"
    $res = @{
        hasCustom = (Test-Path -LiteralPath $themeFile)
        label     = ""
        mode      = "dark"
        fileName  = ""
        updatedAt = ""
    }
    if (Test-Path -LiteralPath $WallpaperStateFile) {
        try {
            $raw = [System.IO.File]::ReadAllText($WallpaperStateFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            foreach ($k in @("label", "mode", "fileName", "updatedAt")) {
                if ($raw.PSObject.Properties[$k] -and $null -ne $raw.$k) { $res[$k] = [string]$raw.$k }
            }
        } catch { }
    }
    if (-not $res.hasCustom) { $res.fileName = "" }
    return $res
}

function Save-CustomWallpaper($argsObj) {
    $b64 = if ($argsObj.PSObject.Properties["imageBase64"]) { [string]$argsObj.imageBase64 } else { "" }
    if ([string]::IsNullOrWhiteSpace($b64)) { throw "Missing imageBase64" }
    # Strip optional data URL prefix
    if ($b64 -match '^data:image/[^;]+;base64,(.+)$') { $b64 = $Matches[1] }

    $fmt = if ($argsObj.PSObject.Properties["format"]) { ([string]$argsObj.format).ToLowerInvariant() } else { "webp" }
    if ($fmt -eq "jpeg") { $fmt = "jpg" }
    if ($fmt -notin @("webp", "jpg", "png")) { throw "Unsupported image format: $fmt" }

    $bytes = [Convert]::FromBase64String($b64)
    if ($bytes.Length -eq 0) { throw "Empty image data" }
    if ($bytes.Length -gt 4194304) { throw "Image exceeds Antigravity 4 MiB limit ($($bytes.Length) bytes)" }

    $label = if ($argsObj.PSObject.Properties["themeLabel"] -and -not [string]::IsNullOrWhiteSpace([string]$argsObj.themeLabel)) {
        ([string]$argsObj.themeLabel).Trim()
    } else {
        "My Wallpaper"
    }
    if ($label.Length -gt 32) { $label = $label.Substring(0, 32) }
    $reserved = @("Default","Default Light","Default Dark","Legacy Light","Legacy Dark","Catppuccin","Everforest","Gruvbox Material","One Light","Solarized Light","Dracula","Monokai","Nord","One Dark Pro","Solarized Dark","Tokyo Night","Vesper")
    if ($reserved -contains $label) { $label = "$label Wallpaper" }

    $mode = if ($argsObj.PSObject.Properties["mode"] -and ([string]$argsObj.mode).ToLowerInvariant() -eq "light") { "light" } else { "dark" }

    $assetsDir = Join-Path $PluginRoot "assets"
    $themesDir = Join-Path $PluginRoot "themes"
    if (-not (Test-Path -LiteralPath $assetsDir)) { New-Item -ItemType Directory -Path $assetsDir -Force | Out-Null }
    if (-not (Test-Path -LiteralPath $themesDir)) { New-Item -ItemType Directory -Path $themesDir -Force | Out-Null }

    # Clean up previous custom-wallpaper.* images
    Get-ChildItem -LiteralPath $assetsDir -Filter "custom-wallpaper.*" -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue

    $fileName = "custom-wallpaper.$fmt"
    $imgPath  = Join-Path $assetsDir $fileName
    [System.IO.File]::WriteAllBytes($imgPath, $bytes)

    # Default harmonious palette (overridable by image-sampled palette)
    $pal = if ($mode -eq "light") {
        @{
            background = "#EAF1F3"; foreground = "#172A32"; primary = "#2F7F8A"; primaryForeground = "#FFFFFF"; codeForeground = "#215C65"
            sidebar = "#E0EAED"; card = "#F4F8F9"; homeGlow = "#2F7F8A24"; border = "#172A321F"; cardBorder = "#2F7F8A2A"
            sidebarStrong = "#D6E3E7"; cardStrong = "#FFFFFF"; borderStrong = "#172A3236"; cardBorderStrong = "#2F7F8A44"
            link = "#1E6C78"; success = "#1B7F5C"; warning = "#9A6700"; error = "#C0394B"
        }
    } else {
        @{
            background = "#0E2028"; foreground = "#F4FAFB"; primary = "#74C7CF"; primaryForeground = "#07181E"; codeForeground = "#F7E7C8"
            sidebar = "#0A181F"; card = "#142B35"; homeGlow = "#7DD3D82E"; border = "#A8DCE026"; cardBorder = "#F5E4C32E"
            sidebarStrong = "#071217"; cardStrong = "#193542"; borderStrong = "#A8DCE040"; cardBorderStrong = "#F5E4C348"
            link = "#AEE8EC"; success = "#86E0BE"; warning = "#F6D594"; error = "#F5A6AD"
        }
    }
    if ($argsObj.PSObject.Properties["palette"] -and $null -ne $argsObj.palette) {
        foreach ($pk in @("background","foreground","primary","primaryForeground","codeForeground","sidebar","card","link")) {
            if ($argsObj.palette.PSObject.Properties[$pk]) {
                $v = [string]$argsObj.palette.$pk
                if ($v -match '^#[0-9a-fA-F]{6}$') { $pal[$pk] = $v }
            }
        }
    }

    # Generate feathered chatColumn reading veil SVG matching the theme background
    $veilColor = [string]$pal["background"]
    if ($veilColor -notmatch '^#[0-9a-fA-F]{6}$') { $veilColor = "#0E2028" }
    $veilSvg = @"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" preserveAspectRatio="none">
  <defs>
    <linearGradient id="colVeil" x1="0%" y1="0%" x2="100%" y2="0%">
      <stop offset="0%" stop-color="$veilColor" stop-opacity="0"/>
      <stop offset="9%" stop-color="$veilColor" stop-opacity="0.52"/>
      <stop offset="18%" stop-color="$veilColor" stop-opacity="0.72"/>
      <stop offset="82%" stop-color="$veilColor" stop-opacity="0.72"/>
      <stop offset="91%" stop-color="$veilColor" stop-opacity="0.52"/>
      <stop offset="100%" stop-color="$veilColor" stop-opacity="0"/>
    </linearGradient>
    <linearGradient id="topWash" x1="0%" y1="0%" x2="0%" y2="100%">
      <stop offset="0%" stop-color="$veilColor" stop-opacity="0.22"/>
      <stop offset="40%" stop-color="$veilColor" stop-opacity="0.06"/>
      <stop offset="100%" stop-color="$veilColor" stop-opacity="0.18"/>
    </linearGradient>
  </defs>
  <rect width="100" height="100" fill="url(#colVeil)"/>
  <rect width="100" height="100" fill="url(#topWash)"/>
</svg>
"@
    $veilPath = Join-Path $assetsDir "custom-chat-column.svg"
    [System.IO.File]::WriteAllText($veilPath, $veilSvg, (New-Object System.Text.UTF8Encoding($false)))

    $themeObj = [ordered]@{
        id    = "custom-wallpaper"
        label = $label
        mode  = $mode
        seeds = $pal
        wallpapers = [ordered]@{
            home       = [ordered]@{ src = "assets/$fileName"; rendering = "auto"; opacity = 0.94 }
            chat       = [ordered]@{ src = "assets/$fileName"; rendering = "auto"; opacity = 0.46 }
            chatColumn = [ordered]@{ src = "assets/custom-chat-column.svg"; rendering = "auto"; opacity = 1 }
        }
    }
    $themeJson = $themeObj | ConvertTo-Json -Depth 6
    $themePath = Join-Path $themesDir "custom-wallpaper.json"
    [System.IO.File]::WriteAllText($themePath, $themeJson, (New-Object System.Text.UTF8Encoding($false)))

    $wState = @{
        hasCustom = $true
        label     = $label
        mode      = $mode
        fileName  = $fileName
        bytes     = $bytes.Length
        updatedAt = (Get-Date).ToUniversalTime().ToString("o")
    }
    [System.IO.File]::WriteAllText($WallpaperStateFile, ($wState | ConvertTo-Json -Depth 4), (New-Object System.Text.UTF8Encoding($false)))
    return $wState
}

function Clear-CustomWallpaper {
    $assetsDir = Join-Path $PluginRoot "assets"
    $themesDir = Join-Path $PluginRoot "themes"
    $themeFile = Join-Path $themesDir "custom-wallpaper.json"
    if (Test-Path -LiteralPath $themeFile) { Remove-Item -LiteralPath $themeFile -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $assetsDir) {
        Get-ChildItem -LiteralPath $assetsDir -Filter "custom-wallpaper.*" -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
        $customVeil = Join-Path $assetsDir "custom-chat-column.svg"
        if (Test-Path -LiteralPath $customVeil) { Remove-Item -LiteralPath $customVeil -Force -ErrorAction SilentlyContinue }
    }
    $wState = @{ hasCustom = $false; label = ""; mode = "dark"; fileName = ""; updatedAt = (Get-Date).ToUniversalTime().ToString("o") }
    [System.IO.File]::WriteAllText($WallpaperStateFile, ($wState | ConvertTo-Json -Depth 4), (New-Object System.Text.UTF8Encoding($false)))
    return $wState
}

function Get-DefaultState {
    return @{
        sourceMode              = "manual_calibration"
        fiveHourUsedPct         = 14
        fiveHourResetAtIso      = (Get-Date).AddHours(3.8).ToUniversalTime().ToString("o")
        weeklyUsedPct           = 22
        weeklyResetAtIso        = (Get-Date).AddDays(4.5).ToUniversalTime().ToString("o")
        contextLimitTokens      = 1000000
        contextLimitsByConv     = @{}
        contextEstimatedTokens  = 0
        contextOverrideK        = -1
        selectedConversationId  = "auto"
        conversationTitles      = @{}
        customAliases           = @{}
        updatedAt               = (Get-Date).ToUniversalTime().ToString("o")
    }
}

function Convert-ToStringHashtable($obj) {
    $ht = @{}
    if ($null -eq $obj) { return $ht }
    foreach ($tp in $obj.PSObject.Properties) {
        if (-not [string]::IsNullOrWhiteSpace([string]$tp.Value)) {
            $ht[$tp.Name] = [string]$tp.Value
        }
    }
    return $ht
}

function Convert-ToNumberHashtable($obj) {
    $ht = @{}
    if ($null -eq $obj) { return $ht }
    foreach ($tp in $obj.PSObject.Properties) {
        try {
            $num = [double]$tp.Value
            if ($num -gt 0) { $ht[$tp.Name] = $num }
        } catch { }
    }
    return $ht
}

function Load-State {
    $st = Get-DefaultState
    if (Test-Path $StateFile) {
        try {
            $raw = [System.IO.File]::ReadAllText($StateFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            foreach ($p in $raw.PSObject.Properties) {
                if ($p.Name -eq "conversationTitles" -and $null -ne $p.Value) {
                    $st["conversationTitles"] = Convert-ToStringHashtable $p.Value
                } elseif ($p.Name -eq "customAliases" -and $null -ne $p.Value) {
                    $st["customAliases"] = Convert-ToStringHashtable $p.Value
                } elseif ($p.Name -eq "contextLimitsByConv" -and $null -ne $p.Value) {
                    $st["contextLimitsByConv"] = Convert-ToNumberHashtable $p.Value
                } else {
                    $st[$p.Name] = $p.Value
                }
            }
        } catch { }
    }
    if (-not ($st["conversationTitles"] -is [hashtable]))  { $st["conversationTitles"]  = @{} }
    if (-not ($st["customAliases"] -is [hashtable]))       { $st["customAliases"]       = @{} }
    if (-not ($st["contextLimitsByConv"] -is [hashtable])) { $st["contextLimitsByConv"] = @{} }
    return $st
}

function Save-State([hashtable]$st) {
    $st["updatedAt"] = (Get-Date).ToUniversalTime().ToString("o")
    $json = $st | ConvertTo-Json -Depth 6
    [System.IO.File]::WriteAllText($StateFile, $json, (New-Object System.Text.UTF8Encoding($false)))
}

function Get-ConversationTranscriptInfo([string]$trPath, [bool]$hasCsEntry) {
    $info = @{
        isMain          = $hasCsEntry
        title           = ""
        estimatedTokens = 0
        cacheHitPct     = -1
        model           = ""
    }
    try {
        # Read first 4 lines for USER_EXPLICIT check & human-readable first-message title
        $headLines = Get-Content -LiteralPath $trPath -TotalCount 4 -Encoding UTF8 -ErrorAction SilentlyContinue
        foreach ($hl in @($headLines)) {
            if ([string]::IsNullOrWhiteSpace($hl)) { continue }
            $obj = $hl | ConvertFrom-Json -ErrorAction SilentlyContinue
            if ($null -eq $obj) { continue }
            if ($obj.type -eq "USER_INPUT") {
                if ($obj.source -eq "USER_EXPLICIT") { $info.isMain = $true }
                $raw = [string]$obj.content
                if ($raw -match '(?s)<USER_REQUEST>\s*(.*?)\s*</USER_REQUEST>') {
                    $info.isMain = $true
                    $reqText = $Matches[1]
                    $reqText = [regex]::Replace($reqText, '@\[[^\]]*\]', '').Trim()
                    $reqText = [regex]::Replace($reqText, '\s+', ' ')
                    if ($reqText.Length -gt 20) { $reqText = $reqText.Substring(0, 20) + "…" }
                    if (-not [string]::IsNullOrWhiteSpace($reqText)) { $info.title = $reqText }
                }
                break
            }
        }
        if (-not $info.isMain) { return $info }

        # Read tail 16 lines to get EXACT latest PLANNER_RESPONSE token & cache telemetry!
        $tailLines = Get-Content -LiteralPath $trPath -Tail 16 -Encoding UTF8 -ErrorAction SilentlyContinue
        for ($idx = $tailLines.Count - 1; $idx -ge 0; $idx--) {
            $tl = $tailLines[$idx]
            if ([string]::IsNullOrWhiteSpace($tl) -or $tl -notlike '*"PLANNER_RESPONSE"*') { continue }
            $p = $tl | ConvertFrom-Json -ErrorAction SilentlyContinue
            if ($null -eq $p) { continue }
            $inTok  = if ($p.PSObject.Properties["input_tokens"])      { [int64]$p.input_tokens } else { 0 }
            $caTok  = if ($p.PSObject.Properties["cache_read_tokens"]) { [int64]$p.cache_read_tokens } else { 0 }
            $outTok = if ($p.PSObject.Properties["output_tokens"])     { [int64]$p.output_tokens } else { 0 }
            $tot = $inTok + $caTok + $outTok
            if ($tot -gt 0) {
                $info.estimatedTokens = [int]$tot
                if (($inTok + $caTok) -gt 0) {
                    $info.cacheHitPct = [math]::Round(($caTok / [double]($inTok + $caTok)) * 100, 1)
                }
                if ($p.PSObject.Properties["model"]) { $info.model = [string]$p.model }
                break
            }
        }
        if ($info.estimatedTokens -eq 0) {
            $fi = Get-Item -LiteralPath $trPath
            $info.estimatedTokens = [int][math]::Round($fi.Length / 3.4)
        }
    } catch { }
    return $info
}

function Unescape-PbtxtString([string]$raw) {
    if ([string]::IsNullOrEmpty($raw)) { return "" }
    $bytes = New-Object System.Collections.Generic.List[byte]
    $i = 0
    while ($i -lt $raw.Length) {
        if ($raw[$i] -eq '\' -and ($i + 1) -lt $raw.Length) {
            $next = $raw[$i + 1]
            if ($next -match '[0-7]' -and ($i + 3) -lt $raw.Length -and $raw.Substring($i + 1, 3) -match '^[0-7]{3}$') {
                $bytes.Add([byte][Convert]::ToInt32($raw.Substring($i + 1, 3), 8))
                $i += 4
                continue
            }
            $ch = switch ($next) {
                'n' { "`n" }
                'r' { "`r" }
                't' { "`t" }
                '"' { '"' }
                "'" { "'" }
                '\' { '\' }
                default { $next }
            }
            $bytes.AddRange([System.Text.Encoding]::UTF8.GetBytes([string]$ch))
            $i += 2
            continue
        }
        $bytes.AddRange([System.Text.Encoding]::UTF8.GetBytes([string]$raw[$i]))
        $i += 1
    }
    return [System.Text.Encoding]::UTF8.GetString($bytes.ToArray())
}

function Get-LocalAnnotationMap {
    $annDir = Join-Path $env:USERPROFILE ".gemini\antigravity\annotations"
    $map = @{}
    $sideIds = @{}
    if (-not (Test-Path -LiteralPath $annDir)) {
        return @{ titles = $map; sideQuestionIds = $sideIds }
    }
    try {
        $files = Get-ChildItem -LiteralPath $annDir -Filter "*.pbtxt" -File -ErrorAction SilentlyContinue
        foreach ($f in @($files)) {
            try {
                $cid = [System.IO.Path]::GetFileNameWithoutExtension($f.Name)
                if ($cid -notmatch '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') { continue }
                $txt = [System.IO.File]::ReadAllText($f.FullName, [System.Text.Encoding]::UTF8)
                $title = ""
                if ($txt -match '(?:^|[\s\r\n])title\s*:\s*"((?:\\.|[^"\\])*)"') {
                    $title = Unescape-PbtxtString $Matches[1]
                }
                $archived = ($txt -match '(?:^|[\s\r\n])archived\s*:\s*true\b')
                $map[$cid] = @{ title = $title; archived = $archived }
                foreach ($m in [regex]::Matches($txt, 'side_question_cascade_ids\s*:\s*"([^"]+)"')) {
                    $sideIds[$m.Groups[1].Value] = $true
                }
            } catch { continue }
        }
    } catch { }
    return @{ titles = $map; sideQuestionIds = $sideIds }
}

function Get-ConversationListAndContext([hashtable]$savedTitles, [hashtable]$customAliases, [hashtable]$limitsByConv, [double]$defaultLimit) {
    $brainDir = Join-Path $env:USERPROFILE ".gemini\antigravity\brain"
    $csMap = @{}
    $script:LastTitleSource = "saved_cache"
    $nowUtc = (Get-Date).ToUniversalTime()

    # 1. Try official ConversationService/ListConversations if LS env is present
    if ($env:ANTIGRAVITY_LS_ADDRESS -and $env:ANTIGRAVITY_CSRF_TOKEN) {
        try {
            $hdr = @{
                "Connect-Protocol-Version" = "1"
                "x-antigravity-csrf-token" = $env:ANTIGRAVITY_CSRF_TOKEN
            }
            $resp = Invoke-WebRequest -Method Post -UseBasicParsing `
                -Uri "http://$($env:ANTIGRAVITY_LS_ADDRESS)/product.v1.ConversationService/ListConversations" `
                -ContentType "application/json; charset=utf-8" -Headers $hdr -Body '{"pageSize":50,"includeArchived":false}' -TimeoutSec 2
            $rawJson = [System.Text.Encoding]::UTF8.GetString($resp.RawContentStream.ToArray())
            $parsed = $rawJson | ConvertFrom-Json
            foreach ($c in @($parsed.conversations)) {
                if ($null -eq $c) { continue }
                $title = if ($c.annotations -and $c.annotations.title) { [string]$c.annotations.title } elseif ($c.state -and $c.state.summary) { [string]$c.state.summary } else { "" }
                $run   = if ($c.state -and $c.state.runState) { [string]$c.state.runState } else { "RUN_STATE_IDLE" }
                $csMap[$c.id] = @{ title = $title; runState = $run }
            }
            if ($csMap.Count -gt 0) { $script:LastTitleSource = "sidebar_live" }
        } catch { }
    }

    # 2. Read local annotations/*.pbtxt for real-time sidebar titles (works even when MCP has no LS env)
    $annRes = Get-LocalAnnotationMap
    $annMap = $annRes.titles
    $sideIds = $annRes.sideQuestionIds
    if ($csMap.Count -eq 0 -and $annMap.Count -gt 0) {
        $script:LastTitleSource = "annotations_live"
    }

    # 3. Inspect local brain transcripts with in-memory mtime+size cache
    $list = New-Object System.Collections.ArrayList
    if (Test-Path $brainDir) {
        $dirs = Get-ChildItem -Path $brainDir -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' }
        foreach ($d in $dirs) {
            try {
                $cid = $d.Name
                if ($csMap.Count -gt 0 -and -not $csMap.ContainsKey($cid)) { continue }
                if ($sideIds.ContainsKey($cid)) { continue }
                if ($annMap.ContainsKey($cid) -and $annMap[$cid].archived) { continue }
                $trPath = Join-Path $d.FullName ".system_generated\logs\transcript.jsonl"
                if (-not (Test-Path -LiteralPath $trPath -ErrorAction Stop)) { continue }
                $fi = Get-Item -LiteralPath $trPath -ErrorAction Stop

                $cached = $script:TranscriptCache[$trPath]
                $tinfo = $null
                if ($null -ne $cached -and $cached.ticks -eq $fi.LastWriteTimeUtc.Ticks -and $cached.length -eq $fi.Length) {
                    $tinfo = $cached.info
                } else {
                    $tinfo = Get-ConversationTranscriptInfo $trPath ($csMap.ContainsKey($cid) -or $annMap.ContainsKey($cid))
                    $script:TranscriptCache[$trPath] = @{ ticks = $fi.LastWriteTimeUtc.Ticks; length = $fi.Length; info = $tinfo }
                }
                if (-not $tinfo.isMain) { continue }

                $sidebarTitle = if ($csMap.ContainsKey($cid) -and -not [string]::IsNullOrWhiteSpace($csMap[$cid].title)) {
                    [string]$csMap[$cid].title
                } elseif ($annMap.ContainsKey($cid) -and -not [string]::IsNullOrWhiteSpace($annMap[$cid].title)) {
                    [string]$annMap[$cid].title
                } elseif ($null -ne $savedTitles -and $savedTitles.ContainsKey($cid) -and -not [string]::IsNullOrWhiteSpace($savedTitles[$cid])) {
                    [string]$savedTitles[$cid]
                } else {
                    "对话 " + $cid.Substring(0, 6)
                }

                $hasAlias = ($null -ne $customAliases -and $customAliases.ContainsKey($cid) -and -not [string]::IsNullOrWhiteSpace($customAliases[$cid]))
                $title = if ($hasAlias) { [string]$customAliases[$cid] } else { $sidebarTitle }

                $ageSec = ($nowUtc - $fi.LastWriteTimeUtc).TotalSeconds
                $runSt = if ($csMap.ContainsKey($cid)) {
                    $csMap[$cid].runState
                } elseif ($ageSec -le 18) {
                    "RUN_STATE_RUNNING"
                } else {
                    "RUN_STATE_IDLE"
                }
                $runInferred = (-not $csMap.ContainsKey($cid)) -and ($runSt -eq "RUN_STATE_RUNNING")

                $tok = [int]$tinfo.estimatedTokens
                if (-not $script:SessionBaseline.ContainsKey($cid)) {
                    $script:SessionBaseline[$cid] = $tok
                }
                $deltaTok = $tok - [int]$script:SessionBaseline[$cid]

                if (-not $script:TokenHistory.ContainsKey($cid)) {
                    $script:TokenHistory[$cid] = New-Object System.Collections.ArrayList
                }
                $hist = $script:TokenHistory[$cid]
                if ($hist.Count -eq 0 -or $hist[$hist.Count - 1] -ne $tok) {
                    [void]$hist.Add($tok)
                    while ($hist.Count -gt 16) { $hist.RemoveAt(0) }
                }

                $convLim = if ($null -ne $limitsByConv -and $limitsByConv.ContainsKey($cid)) { [double]$limitsByConv[$cid] } else { $defaultLimit }

                [void]$list.Add([pscustomobject]@{
                    id                 = $cid
                    title              = $title
                    sidebarTitle       = $sidebarTitle
                    isAliasPinned      = $hasAlias
                    runState           = $runSt
                    runStateInferred   = $runInferred
                    estimatedTokens    = $tok
                    sessionDeltaTokens = $deltaTok
                    contextLimitTokens = $convLim
                    contextHistory     = @($hist)
                    cacheHitPct        = $tinfo.cacheHitPct
                    model              = $tinfo.model
                    transcriptBytes    = $fi.Length
                    ageSeconds         = [int][math]::Max(0, [math]::Floor($ageSec))
                    updatedTs          = $fi.LastWriteTimeUtc.ToString("o")
                    sortKey            = $fi.LastWriteTimeUtc.Ticks
                })
            } catch { continue }
        }
    }

    $sorted = @($list | Sort-Object @{Expression={if($_.runState -eq 'RUN_STATE_RUNNING'){1}else{0}}; Descending=$true}, @{Expression='sortKey'; Descending=$true} | Select-Object -First 20)
    return $sorted
}

function Resolve-AgyCliPath {
    $cmd = Get-Command agy -ErrorAction SilentlyContinue
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    $fallback = @(
        (Join-Path $env:LOCALAPPDATA "agy\bin\agy.exe"),
        (Join-Path $env:USERPROFILE "AppData\Local\agy\bin\agy.exe")
    )
    foreach ($p in $fallback) {
        if (-not [string]::IsNullOrWhiteSpace($p) -and (Test-Path -LiteralPath $p)) { return $p }
    }
    return $null
}

function Parse-AgyUsagePayload($obj) {
    if ($null -eq $obj) { return $null }
    $res = @{
        fiveHourUsedPct    = $null
        fiveHourResetAtIso = $null
        weeklyUsedPct      = $null
        weeklyResetAtIso   = $null
        groups             = @()
    }
    $groups = @()
    if ($obj.PSObject.Properties["command"] -and $null -ne $obj.command -and
        $obj.command.PSObject.Properties["data"] -and $null -ne $obj.command.data -and
        $obj.command.data.PSObject.Properties["groups"]) {
        $groups = @($obj.command.data.groups)
    }

    if ($groups.Count -gt 0) {
        $parsedGroups = New-Object System.Collections.ArrayList
        foreach ($g in $groups) {
            if ($null -eq $g) { continue }
            $gName = [string]$g.name
            $gInfo = @{ name = $gName; fiveHourRemPct = $null; weeklyRemPct = $null; fiveHourReset = $null; weeklyReset = $null }
            foreach ($b in @($g.buckets)) {
                if ($null -eq $b) { continue }
                $win = [string]$b.window
                $idStr = [string]$b.id
                $frac = if ($b.PSObject.Properties["remaining_fraction"]) { [double]$b.remaining_fraction } else { $null }
                $rst = if ($b.PSObject.Properties["reset_time"] -and -not [string]::IsNullOrWhiteSpace([string]$b.reset_time)) { [string]$b.reset_time } else { $null }
                if ($null -ne $frac) {
                    $remPct = [math]::Max(0, [math]::Min(100, [math]::Round($frac * 100, 1)))
                    if ($win -eq "5h" -or $idStr -like "*-5h") {
                        $gInfo.fiveHourRemPct = $remPct
                        $gInfo.fiveHourReset = $rst
                    } elseif ($win -eq "weekly" -or $idStr -like "*-weekly") {
                        $gInfo.weeklyRemPct = $remPct
                        $gInfo.weeklyReset = $rst
                    }
                }
            }
            [void]$parsedGroups.Add($gInfo)
            if ($gName -like "*Gemini*" -and $null -eq $res.fiveHourUsedPct -and $null -eq $res.weeklyUsedPct) {
                if ($null -ne $gInfo.fiveHourRemPct) {
                    $res.fiveHourUsedPct = [math]::Round(100 - [double]$gInfo.fiveHourRemPct, 1)
                    if ($gInfo.fiveHourReset) { $res.fiveHourResetAtIso = $gInfo.fiveHourReset }
                }
                if ($null -ne $gInfo.weeklyRemPct) {
                    $res.weeklyUsedPct = [math]::Round(100 - [double]$gInfo.weeklyRemPct, 1)
                    if ($gInfo.weeklyReset) { $res.weeklyResetAtIso = $gInfo.weeklyReset }
                }
            }
        }
        $res.groups = @($parsedGroups)
        if ($null -ne $res.fiveHourUsedPct -or $null -ne $res.weeklyUsedPct) { return $res }
    }

    # Legacy flat format fallback
    if ($obj.PSObject.Properties["fiveHourUsedPct"]) { $res.fiveHourUsedPct = [double]$obj.fiveHourUsedPct }
    if ($obj.PSObject.Properties["weeklyUsedPct"])   { $res.weeklyUsedPct   = [double]$obj.weeklyUsedPct }
    if ($null -ne $res.fiveHourUsedPct -or $null -ne $res.weeklyUsedPct) { return $res }
    return $null
}

function Try-ReadOfficialAgyUsage([bool]$force = $false) {
    $nowUtc = (Get-Date).ToUniversalTime()
    if (-not $force -and $null -ne $script:AgyCache) {
        $age = ($nowUtc - $script:AgyCache.fetchedAt).TotalSeconds
        if ($age -lt $script:AgyCacheTtlSec) { return $script:AgyCache.data }
    }
    $agyExe = Resolve-AgyCliPath
    if ($null -eq $agyExe) { return $null }
    try {
        $out = & $agyExe usage --json 2>$null
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace(($out -join ""))) {
            return if ($null -ne $script:AgyCache) { $script:AgyCache.data } else { $null }
        }
        $obj = (($out -join "`n") | ConvertFrom-Json)
        $parsed = Parse-AgyUsagePayload $obj
        if ($null -ne $parsed) {
            $script:AgyCache = @{ fetchedAt = $nowUtc; data = $parsed }
            return $parsed
        }
    } catch { }
    return if ($null -ne $script:AgyCache) { $script:AgyCache.data } else { $null }
}

function Build-Telemetry([string]$requestedConvId = "", [bool]$forceAgy = $false) {
    $st = Load-State
    $defLim = [double]$st["contextLimitTokens"]
    if ($defLim -le 0) { $defLim = 1000000 }
    $convs = Get-ConversationListAndContext $st["conversationTitles"] $st["customAliases"] $st["contextLimitsByConv"] $defLim
    $selId = if (-not [string]::IsNullOrWhiteSpace($requestedConvId)) { $requestedConvId } else { [string]$st["selectedConversationId"] }
    if ([string]::IsNullOrWhiteSpace($selId)) { $selId = "auto" }

    $active = $null
    if ($selId -ne "auto") {
        $active = $convs | Where-Object { $_.id -eq $selId } | Select-Object -First 1
    }
    if ($null -eq $active -and $convs.Count -gt 0) {
        $active = $convs[0]
    }

    $st["selectedConversationId"] = $selId
    if ($null -ne $active) {
        $st["activeConversationId"]          = $active.id
        $st["activeConversationTitle"]       = $active.title
        $st["activeConversationSidebarTitle"] = $active.sidebarTitle
        $st["activeIsAliasPinned"]           = [bool]$active.isAliasPinned
        $st["activeConversationRunState"]    = $active.runState
        $st["activeRunStateInferred"]        = [bool]$active.runStateInferred
        $st["activeConversationModel"]       = [string]$active.model
        $st["activeAgeSeconds"]              = [int]$active.ageSeconds
        $st["contextEstimatedTokens"]        = $active.estimatedTokens
        $st["contextLimitTokens"]            = [double]$active.contextLimitTokens
        $st["contextHistory"]                = @($active.contextHistory)
        $st["sessionDeltaTokens"]            = [int]$active.sessionDeltaTokens
        $st["cacheHitPct"]                   = $active.cacheHitPct
    } else {
        $st["activeConversationId"]          = ""
        $st["activeConversationTitle"]       = "暂无活跃对话"
        $st["activeConversationSidebarTitle"] = ""
        $st["activeIsAliasPinned"]           = $false
        $st["activeConversationRunState"]    = "RUN_STATE_IDLE"
        $st["activeRunStateInferred"]        = $false
        $st["activeConversationModel"]       = ""
        $st["activeAgeSeconds"]              = 99999
        $st["contextEstimatedTokens"]        = 0
        $st["contextHistory"]                = @()
        $st["sessionDeltaTokens"]            = 0
        $st["cacheHitPct"]                   = -1
    }

    $validCaches = @($convs | Where-Object { $_.cacheHitPct -ge 0 } | ForEach-Object { [double]$_.cacheHitPct })
    $avgCache = if ($validCaches.Count -gt 0) { [math]::Round((($validCaches | Measure-Object -Average).Average), 1) } else { -1 }
    $totalTok = 0
    $totalDelta = 0
    foreach ($cv in $convs) {
        $totalTok += [int]$cv.estimatedTokens
        $totalDelta += [int]$cv.sessionDeltaTokens
    }
    $st["avgCacheHitPct"]     = $avgCache
    $st["totalContextTokens"] = $totalTok
    $st["totalDeltaTokens"]   = $totalDelta

    $nowUtc = (Get-Date).ToUniversalTime()
    $exp5 = $false; $expWk = $false
    try { $exp5 = ($nowUtc -ge ([DateTimeOffset]::Parse([string]$st["fiveHourResetAtIso"])).UtcDateTime) } catch { }
    try { $expWk = ($nowUtc -ge ([DateTimeOffset]::Parse([string]$st["weeklyResetAtIso"])).UtcDateTime) } catch { }
    $st["fiveHourExpired"] = $exp5
    $st["weeklyExpired"]   = $expWk

    $st["conversations"] = @($convs | ForEach-Object {
        @{
            id                 = $_.id
            title              = $_.title
            sidebarTitle       = $_.sidebarTitle
            isAliasPinned      = $_.isAliasPinned
            runState           = $_.runState
            runStateInferred   = $_.runStateInferred
            estimatedTokens    = $_.estimatedTokens
            sessionDeltaTokens = $_.sessionDeltaTokens
            contextLimitTokens = $_.contextLimitTokens
            cacheHitPct        = $_.cacheHitPct
            model              = $_.model
            ageSeconds         = $_.ageSeconds
            updatedTs          = $_.updatedTs
        }
    })

    $agy = Try-ReadOfficialAgyUsage $forceAgy
    if ($null -ne $agy) {
        $st["sourceMode"] = "agy_cli"
        if ($null -ne $agy.fiveHourUsedPct)    { $st["fiveHourUsedPct"]    = [double]$agy.fiveHourUsedPct }
        if ($null -ne $agy.weeklyUsedPct)      { $st["weeklyUsedPct"]      = [double]$agy.weeklyUsedPct }
        if ($null -ne $agy.fiveHourResetAtIso) { $st["fiveHourResetAtIso"] = [string]$agy.fiveHourResetAtIso }
        if ($null -ne $agy.weeklyResetAtIso)   { $st["weeklyResetAtIso"]   = [string]$agy.weeklyResetAtIso }
        $st["quotaGroups"] = @($agy.groups)
        $exp5 = $false; $expWk = $false
        try { $exp5 = ($nowUtc -ge ([DateTimeOffset]::Parse([string]$st["fiveHourResetAtIso"])).UtcDateTime) } catch { }
        try { $expWk = ($nowUtc -ge ([DateTimeOffset]::Parse([string]$st["weeklyResetAtIso"])).UtcDateTime) } catch { }
        $st["fiveHourExpired"] = $exp5
        $st["weeklyExpired"]   = $expWk
    } else {
        $st["sourceMode"] = "manual_calibration"
        $st["quotaGroups"] = @()
    }
    $st["serverVersion"] = $ServerVersion
    $st["titleSource"] = $script:LastTitleSource
    $st["wallpaperState"] = Get-WallpaperState
    return $st
}

function Write-Rpc([hashtable]$obj) {
    $json = $obj | ConvertTo-Json -Depth 16 -Compress
    [Console]::Out.WriteLine($json)
    [Console]::Out.Flush()
}

while ($true) {
    $line = [Console]::In.ReadLine()
    if ($null -eq $line) { break }
    if ([string]::IsNullOrWhiteSpace($line)) { continue }

    $req = $null
    try { $req = $line | ConvertFrom-Json } catch { continue }
    $id     = $req.id
    $method = $req.method
    if ($null -eq $id) { continue }

    try {
        switch ($method) {
            "initialize" {
                $pv = if ($req.params -and $req.params.protocolVersion) { [string]$req.params.protocolVersion } else { "2025-03-26" }
                Write-Rpc @{
                    jsonrpc = "2.0"; id = $id
                    result  = @{
                        protocolVersion = $pv
                        capabilities    = @{ tools = @{}; resources = @{} }
                        serverInfo      = @{ name = "prism-studio"; version = $ServerVersion }
                    }
                }
            }
            "ping" { Write-Rpc @{ jsonrpc = "2.0"; id = $id; result = @{} } }
            "resources/list" {
                Write-Rpc @{
                    jsonrpc = "2.0"; id = $id
                    result  = @{
                        resources = @(
                            @{
                                uri = "ui://prism/dashboard.html"
                                name = "Gemini 星宠"
                                description = "Interactive Gemini Starlight Cat mascot with physics drag/drop, hover telemetry HUD, and dynamic themes."
                                mimeType = "text/html;profile=mcp-app"
                                _meta = @{ ui = @{ prefersBorder = $false }; "com.google.antigravity/ui" = @{ scrollable = $false } }
                            }
                            @{
                                uri = "ui://prism/pet-inline.html"
                                name = "Gemini 星宠（对话极简卡）"
                                description = "Compact inline starlight ledge widget with draggable Gemini cat mascot and hover quota/context HUD."
                                mimeType = "text/html;profile=mcp-app"
                                _meta = @{ ui = @{ prefersBorder = $false }; "com.google.antigravity/ui" = @{ scrollable = $false } }
                            }
                        )
                    }
                }
            }
            "resources/read" {
                $uri = if ($req.params) { [string]$req.params.uri } else { "" }
                if ($uri -ne "ui://prism/dashboard.html" -and $uri -ne "ui://prism/pet-inline.html") {
                    Write-Rpc @{ jsonrpc = "2.0"; id = $id; error = @{ code = -32602; message = "Unknown resource: $uri" } }
                    break
                }
                $html = [System.IO.File]::ReadAllText($UiPath, [System.Text.Encoding]::UTF8)
                if ($uri -eq "ui://prism/pet-inline.html") {
                    $html = $html.Replace('<body data-mode="pane">', '<body data-mode="inline">')
                }
                Write-Rpc @{
                    jsonrpc = "2.0"; id = $id
                    result  = @{
                        contents = @(
                            @{
                                uri = $uri
                                mimeType = "text/html;profile=mcp-app"
                                text = $html
                                _meta = @{ ui = @{ prefersBorder = $false }; "com.google.antigravity/ui" = @{ scrollable = $false } }
                            }
                        )
                    }
                }
            }
            "tools/list" {
                Write-Rpc @{
                    jsonrpc = "2.0"; id = $id
                    result  = @{
                        tools = @(
                            @{
                                name = "open_prism_dashboard"
                                description = "Open Gemini 星宠 & 壁纸工坊 side-pane / full view with draggable pixel cat mascot, live quota HUD, and custom top-to-bottom fade wallpaper studio."
                                inputSchema = @{ type = "object"; properties = @{ conversationId = @{ type = "string" }; conversationTitles = @{ type = "object" }; tab = @{ type = "string" } } }
                                _meta = @{
                                    ui = @{ resourceUri = "ui://prism/dashboard.html" }
                                    "com.google.antigravity/ui" = @{
                                        entrypoints = @(
                                            @{ type = "aux_pane"; title = "Gemini 星宠"; hideFloatingComposer = $false }
                                            @{ type = "global";   title = "Gemini 星宠" }
                                        )
                                    }
                                }
                            }
                            @{
                                name = "summon_starlight_pet"
                                description = "Render a compact inline draggable Gemini pixel cat widget directly inside the conversation."
                                inputSchema = @{ type = "object"; properties = @{ conversationId = @{ type = "string" }; conversationTitles = @{ type = "object" } } }
                                _meta = @{
                                    ui = @{ resourceUri = "ui://prism/pet-inline.html" }
                                }
                            }
                            @{
                                name = "refresh_prism_telemetry"
                                description = "Refresh live per-conversation context occupancy and quota status."
                                inputSchema = @{ type = "object"; properties = @{ conversationId = @{ type = "string" }; forceRefreshAgy = @{ type = "boolean" } } }
                                _meta = @{ ui = @{ visibility = @("app", "model") } }
                            }
                            @{
                                name = "save_prism_quota"
                                description = "Save calibrated 5h/weekly quota percentages, reset timers, context limit, conversation title mappings, or active conversation selection."
                                inputSchema = @{
                                    type = "object"
                                    properties = @{
                                        fiveHourUsedPct        = @{ type = "number" }
                                        fiveHourResetHours     = @{ type = "number" }
                                        weeklyUsedPct          = @{ type = "number" }
                                        weeklyResetDays        = @{ type = "number" }
                                        contextLimitTokens     = @{ type = "number" }
                                        contextLimitForConv    = @{ type = "object" }
                                        contextOverrideK       = @{ type = "number" }
                                        selectedConversationId = @{ type = "string" }
                                        conversationTitles     = @{ type = "object" }
                                        customAliases          = @{ type = "object" }
                                        clearCustomAlias       = @{ type = "string" }
                                    }
                                }
                                _meta = @{ ui = @{ visibility = @("app", "model") } }
                            }
                            @{
                                name = "save_custom_wallpaper"
                                description = "Save a processed wallpaper image (with default top-to-bottom fade/blur) and register it as an Antigravity desktop theme preset."
                                inputSchema = @{
                                    type = "object"
                                    properties = @{
                                        imageBase64 = @{ type = "string" }
                                        format      = @{ type = "string" }
                                        themeLabel  = @{ type = "string" }
                                        mode        = @{ type = "string" }
                                        palette     = @{ type = "object" }
                                    }
                                    required = @("imageBase64")
                                }
                                _meta = @{ ui = @{ visibility = @("app", "model") } }
                            }
                            @{
                                name = "clear_custom_wallpaper"
                                description = "Remove the custom uploaded wallpaper theme and revert to built-in presets."
                                inputSchema = @{ type = "object"; properties = @{} }
                                _meta = @{ ui = @{ visibility = @("app", "model") } }
                            }
                        )
                    }
                }
            }
            "tools/call" {
                $tname    = if ($req.params) { [string]$req.params.name } else { "" }
                $toolArgs = if ($req.params -and $req.params.arguments) { $req.params.arguments } else { @{} }

                if ($tname -eq "open_prism_dashboard" -or $tname -eq "summon_starlight_pet" -or $tname -eq "refresh_prism_telemetry") {
                    $reqCid = if ($toolArgs.PSObject.Properties["conversationId"]) { [string]$toolArgs.conversationId } else { "" }
                    $forceAgy = if ($toolArgs.PSObject.Properties["forceRefreshAgy"]) { [bool]$toolArgs.forceRefreshAgy } else { $false }
                    $hasTitles = $toolArgs.PSObject.Properties["conversationTitles"] -and $null -ne $toolArgs.conversationTitles
                    if (-not [string]::IsNullOrWhiteSpace($reqCid) -or $hasTitles) {
                        $stTmp = Load-State
                        if (-not [string]::IsNullOrWhiteSpace($reqCid)) { $stTmp["selectedConversationId"] = $reqCid }
                        if ($hasTitles) {
                            foreach ($tp in $toolArgs.conversationTitles.PSObject.Properties) {
                                if (-not [string]::IsNullOrWhiteSpace([string]$tp.Value)) {
                                    $stTmp["conversationTitles"][$tp.Name] = [string]$tp.Value
                                }
                            }
                        }
                        Save-State $stTmp
                    }
                    $tele = Build-Telemetry $reqCid $forceAgy
                    $summary = "Gemini 星宠 [$($tele.sourceMode)] | 对话「$($tele.activeConversationTitle)」约 $($tele.contextEstimatedTokens)/$($tele.contextLimitTokens) tokens | 5h 剩 $(100-[int]$tele.fiveHourUsedPct)% | 周剩 $(100-[int]$tele.weeklyUsedPct)%"
                    Write-Rpc @{
                        jsonrpc = "2.0"; id = $id
                        result  = @{ content = @(@{ type = "text"; text = $summary }); structuredContent = $tele }
                    }
                } elseif ($tname -eq "save_prism_quota") {
                    $st = Load-State
                    if ($toolArgs.PSObject.Properties["fiveHourUsedPct"])        { $st["fiveHourUsedPct"]        = [double]$toolArgs.fiveHourUsedPct }
                    if ($toolArgs.PSObject.Properties["weeklyUsedPct"])          { $st["weeklyUsedPct"]          = [double]$toolArgs.weeklyUsedPct }
                    if ($toolArgs.PSObject.Properties["contextLimitTokens"])     { $st["contextLimitTokens"]     = [double]$toolArgs.contextLimitTokens }
                    if ($toolArgs.PSObject.Properties["contextOverrideK"])       { $st["contextOverrideK"]       = [double]$toolArgs.contextOverrideK }
                    if ($toolArgs.PSObject.Properties["selectedConversationId"]) { $st["selectedConversationId"] = [string]$toolArgs.selectedConversationId }
                    if ($toolArgs.PSObject.Properties["conversationTitles"] -and $null -ne $toolArgs.conversationTitles) {
                        foreach ($tp in $toolArgs.conversationTitles.PSObject.Properties) {
                            if (-not [string]::IsNullOrWhiteSpace([string]$tp.Value)) {
                                $st["conversationTitles"][$tp.Name] = [string]$tp.Value
                            }
                        }
                    }
                    if ($toolArgs.PSObject.Properties["customAliases"] -and $null -ne $toolArgs.customAliases) {
                        foreach ($tp in $toolArgs.customAliases.PSObject.Properties) {
                            if (-not [string]::IsNullOrWhiteSpace([string]$tp.Value)) {
                                $st["customAliases"][$tp.Name] = [string]$tp.Value
                            } else {
                                $st["customAliases"].Remove($tp.Name)
                            }
                        }
                    }
                    if ($toolArgs.PSObject.Properties["clearCustomAlias"]) {
                        $clrId = [string]$toolArgs.clearCustomAlias
                        if (-not [string]::IsNullOrWhiteSpace($clrId) -and $st["customAliases"].ContainsKey($clrId)) {
                            $st["customAliases"].Remove($clrId)
                        }
                    }
                    if ($toolArgs.PSObject.Properties["contextLimitForConv"] -and $null -ne $toolArgs.contextLimitForConv) {
                        $clc = $toolArgs.contextLimitForConv
                        $cidKey = if ($clc.PSObject.Properties["conversationId"]) { [string]$clc.conversationId } else { "" }
                        $limVal = if ($clc.PSObject.Properties["limitTokens"]) { [double]$clc.limitTokens } else { 0 }
                        if (-not [string]::IsNullOrWhiteSpace($cidKey) -and $limVal -gt 0) {
                            $st["contextLimitsByConv"][$cidKey] = $limVal
                        }
                    }
                    if ($toolArgs.PSObject.Properties["fiveHourResetHours"]) {
                        $st["fiveHourResetAtIso"] = (Get-Date).AddHours([double]$toolArgs.fiveHourResetHours).ToUniversalTime().ToString("o")
                    }
                    if ($toolArgs.PSObject.Properties["weeklyResetDays"]) {
                        $st["weeklyResetAtIso"] = (Get-Date).AddDays([double]$toolArgs.weeklyResetDays).ToUniversalTime().ToString("o")
                    }
                    Save-State $st
                    $tele = Build-Telemetry
                    Write-Rpc @{
                        jsonrpc = "2.0"; id = $id
                        result  = @{ content = @(@{ type = "text"; text = "Saved Gemini Starlight telemetry settings." }); structuredContent = $tele }
                    }
                } elseif ($tname -eq "save_custom_wallpaper") {
                    $ws = Save-CustomWallpaper $toolArgs
                    $tele = Build-Telemetry
                    Write-Rpc @{
                        jsonrpc = "2.0"; id = $id
                        result  = @{
                            content = @(@{ type = "text"; text = "已保存桌面壁纸主题「$($ws.label)」，请在 Settings → Appearance → Preset 或插件页点击 Apply 启用。" })
                            structuredContent = $tele
                        }
                    }
                } elseif ($tname -eq "clear_custom_wallpaper") {
                    $null = Clear-CustomWallpaper
                    $tele = Build-Telemetry
                    Write-Rpc @{
                        jsonrpc = "2.0"; id = $id
                        result  = @{
                            content = @(@{ type = "text"; text = "已移除自定义壁纸主题。" })
                            structuredContent = $tele
                        }
                    }
                } else {
                    Write-Rpc @{ jsonrpc = "2.0"; id = $id; error = @{ code = -32601; message = "Unknown tool: $tname" } }
                }
            }
            default {
                Write-Rpc @{ jsonrpc = "2.0"; id = $id; error = @{ code = -32601; message = "Method not found: $method" } }
            }
        }
    } catch {
        Write-Rpc @{ jsonrpc = "2.0"; id = $id; error = @{ code = -32603; message = $_.Exception.Message } }
    }
}
