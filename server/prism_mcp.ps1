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
$ServerVersion = "0.4.4"
$script:LastTitleSource = "saved_cache"

if ([string]::IsNullOrWhiteSpace($DataDir)) {
    $DataDir = Join-Path $env:LOCALAPPDATA "prism-studio"
}
if (-not (Test-Path $DataDir)) {
    New-Item -ItemType Directory -Path $DataDir -Force | Out-Null
}
$StateFile = Join-Path $DataDir "quota_state.json"

function Get-DefaultState {
    return @{
        sourceMode              = "manual_calibration"
        fiveHourUsedPct         = 14
        fiveHourResetAtIso      = (Get-Date).AddHours(3.8).ToUniversalTime().ToString("o")
        weeklyUsedPct           = 22
        weeklyResetAtIso        = (Get-Date).AddDays(4.5).ToUniversalTime().ToString("o")
        contextLimitTokens      = 1000000
        contextEstimatedTokens  = 0
        contextOverrideK        = -1
        selectedConversationId  = "auto"
        conversationTitles      = @{}
        updatedAt               = (Get-Date).ToUniversalTime().ToString("o")
    }
}

function Load-State {
    $st = Get-DefaultState
    if (Test-Path $StateFile) {
        try {
            $raw = [System.IO.File]::ReadAllText($StateFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            foreach ($p in $raw.PSObject.Properties) {
                if ($p.Name -eq "conversationTitles" -and $null -ne $p.Value) {
                    $ht = @{}
                    foreach ($tp in $p.Value.PSObject.Properties) {
                        $ht[$tp.Name] = [string]$tp.Value
                    }
                    $st["conversationTitles"] = $ht
                } else {
                    $st[$p.Name] = $p.Value
                }
            }
        } catch { }
    }
    if (-not ($st["conversationTitles"] -is [hashtable])) { $st["conversationTitles"] = @{} }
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

function Get-ConversationListAndContext([hashtable]$savedTitles) {
    $brainDir = Join-Path $env:USERPROFILE ".gemini\antigravity\brain"
    $csMap = @{}
    $script:LastTitleSource = "saved_cache"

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

    # 3. Inspect local brain transcripts for exact tokens and cache hit rate (titles strictly from sidebar)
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
                $tinfo = Get-ConversationTranscriptInfo $trPath ($csMap.ContainsKey($cid) -or $annMap.ContainsKey($cid))
                if (-not $tinfo.isMain) { continue }

                $title = if ($csMap.ContainsKey($cid) -and -not [string]::IsNullOrWhiteSpace($csMap[$cid].title)) {
                    $csMap[$cid].title
                } elseif ($annMap.ContainsKey($cid) -and -not [string]::IsNullOrWhiteSpace($annMap[$cid].title)) {
                    [string]$annMap[$cid].title
                } elseif ($null -ne $savedTitles -and $savedTitles.ContainsKey($cid) -and -not [string]::IsNullOrWhiteSpace($savedTitles[$cid])) {
                    [string]$savedTitles[$cid]
                } else {
                    "对话 " + $cid.Substring(0, 6)
                }
                $runSt = if ($csMap.ContainsKey($cid)) { $csMap[$cid].runState } else { "RUN_STATE_IDLE" }

                [void]$list.Add([pscustomobject]@{
                    id              = $cid
                    title           = $title
                    runState        = $runSt
                    estimatedTokens = $tinfo.estimatedTokens
                    cacheHitPct     = $tinfo.cacheHitPct
                    model           = $tinfo.model
                    transcriptBytes = $fi.Length
                    updatedTs       = $fi.LastWriteTimeUtc.ToString("o")
                    sortKey         = $fi.LastWriteTimeUtc.Ticks
                })
            } catch { continue }
        }
    }

    $sorted = @($list | Sort-Object @{Expression={if($_.runState -eq 'RUN_STATE_RUNNING'){1}else{0}}; Descending=$true}, @{Expression='sortKey'; Descending=$true} | Select-Object -First 8)
    return $sorted
}

function Try-ReadOfficialAgyUsage {
    $cmd = Get-Command agy -ErrorAction SilentlyContinue
    if ($null -eq $cmd) { return $null }
    try {
        $out = & agy usage --json 2>$null
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($out)) { return $null }
        return (($out -join "`n") | ConvertFrom-Json)
    } catch {
        return $null
    }
}

function Build-Telemetry([string]$requestedConvId = "") {
    $st = Load-State
    $convs = Get-ConversationListAndContext $st["conversationTitles"]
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
        $st["activeConversationId"]       = $active.id
        $st["activeConversationTitle"]    = $active.title
        $st["activeConversationRunState"] = $active.runState
        $st["contextEstimatedTokens"]     = $active.estimatedTokens
        $st["cacheHitPct"]                = $active.cacheHitPct
    } else {
        $st["activeConversationId"]       = ""
        $st["activeConversationTitle"]    = "暂无活跃对话"
        $st["activeConversationRunState"] = "RUN_STATE_IDLE"
        $st["contextEstimatedTokens"]     = 0
        $st["cacheHitPct"]                = -1
    }
    $st["conversations"] = @($convs | ForEach-Object {
        @{
            id              = $_.id
            title           = $_.title
            runState        = $_.runState
            estimatedTokens = $_.estimatedTokens
            cacheHitPct     = $_.cacheHitPct
            updatedTs       = $_.updatedTs
        }
    })

    $agy = Try-ReadOfficialAgyUsage
    if ($null -ne $agy) {
        $st["sourceMode"] = "agy_cli"
        if ($agy.PSObject.Properties["fiveHourUsedPct"]) { $st["fiveHourUsedPct"] = [double]$agy.fiveHourUsedPct }
        if ($agy.PSObject.Properties["weeklyUsedPct"])   { $st["weeklyUsedPct"]   = [double]$agy.weeklyUsedPct }
    } else {
        $st["sourceMode"] = "manual_calibration"
    }
    $st["serverVersion"] = $ServerVersion
    $st["titleSource"] = $script:LastTitleSource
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
                                description = "Open Gemini 星宠 side-pane / full view with draggable pixel cat mascot, hover quota HUD, and live per-conversation context switching."
                                inputSchema = @{ type = "object"; properties = @{ conversationId = @{ type = "string" }; conversationTitles = @{ type = "object" } } }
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
                                inputSchema = @{ type = "object"; properties = @{ conversationId = @{ type = "string" } } }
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
                                        contextOverrideK       = @{ type = "number" }
                                        selectedConversationId = @{ type = "string" }
                                        conversationTitles     = @{ type = "object" }
                                    }
                                }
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
                    $tele = Build-Telemetry $reqCid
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
