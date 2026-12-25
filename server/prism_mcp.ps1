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
        fiveHourUsedPct         = 18
        fiveHourResetAtIso      = (Get-Date).AddHours(3.5).ToUniversalTime().ToString("o")
        weeklyUsedPct           = 24
        weeklyResetAtIso        = (Get-Date).AddDays(4.2).ToUniversalTime().ToString("o")
        contextLimitTokens      = 1000000
        contextEstimatedTokens  = 0
        contextOverrideK        = -1
        contextSource           = "transcript_estimate"
        updatedAt               = (Get-Date).ToUniversalTime().ToString("o")
    }
}

function Load-State {
    $st = Get-DefaultState
    if (Test-Path $StateFile) {
        try {
            $raw = [System.IO.File]::ReadAllText($StateFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            foreach ($p in $raw.PSObject.Properties) {
                $st[$p.Name] = $p.Value
            }
        } catch { }
    }
    return $st
}

function Save-State([hashtable]$st) {
    $st["updatedAt"] = (Get-Date).ToUniversalTime().ToString("o")
    $json = $st | ConvertTo-Json -Depth 5
    [System.IO.File]::WriteAllText($StateFile, $json, (New-Object System.Text.UTF8Encoding($false)))
}

function Estimate-LatestTranscriptTokens {
    $brainDir = Join-Path $env:USERPROFILE ".gemini\antigravity\brain"
    if (-not (Test-Path $brainDir)) { return 0 }
    try {
        $latest = Get-ChildItem -Path $brainDir -Filter "transcript.jsonl" -Recurse -Depth 3 -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending |
            Select-Object -First 1
        if ($null -ne $latest) {
            # Rough conservative character-to-token approximation (~3.5 chars/token for mixed CJK/EN/JSON)
            return [int][math]::Round($latest.Length / 3.5)
        }
    } catch { }
    return 0
}

function Try-ReadOfficialAgyUsage {
    $cmd = Get-Command agy -ErrorAction SilentlyContinue
    if ($null -eq $cmd) { return $null }
    try {
        $out = & agy usage --json 2>$null
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($out)) { return $null }
        $parsed = ($out -join "`n") | ConvertFrom-Json
        return $parsed
    } catch {
        return $null
    }
}

function Build-Telemetry {
    $st = Load-State
    $st["contextEstimatedTokens"] = Estimate-LatestTranscriptTokens
    $agy = Try-ReadOfficialAgyUsage
    if ($null -ne $agy) {
        $st["sourceMode"] = "agy_cli"
        $st["agyRaw"] = $agy
        # Map common official quota keys if present
        if ($agy.PSObject.Properties["fiveHourUsedPct"]) { $st["fiveHourUsedPct"] = [double]$agy.fiveHourUsedPct }
        if ($agy.PSObject.Properties["weeklyUsedPct"])   { $st["weeklyUsedPct"]   = [double]$agy.weeklyUsedPct }
    } else {
        $st["sourceMode"] = "manual_calibration"
    }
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
    try {
        $req = $line | ConvertFrom-Json
    } catch {
        continue
    }

    $id     = $req.id
    $method = $req.method

    # Notifications (no id) require no response
    if ($null -eq $id) { continue }

    try {
        switch ($method) {
            "initialize" {
                $pv = if ($req.params -and $req.params.protocolVersion) { [string]$req.params.protocolVersion } else { "2025-03-26" }
                Write-Rpc @{
                    jsonrpc = "2.0"
                    id      = $id
                    result  = @{
                        protocolVersion = $pv
                        capabilities    = @{
                            tools     = @{}
                            resources = @{}
                        }
                        serverInfo = @{
                            name    = "prism-studio"
                            version = "0.1.0"
                        }
                    }
                }
            }
            "ping" {
                Write-Rpc @{ jsonrpc = "2.0"; id = $id; result = @{} }
            }
            "resources/list" {
                Write-Rpc @{
                    jsonrpc = "2.0"
                    id      = $id
                    result  = @{
                        resources = @(
                            @{
                                uri         = "ui://prism/dashboard.html"
                                name        = "Prism Telemetry Dashboard"
                                description = "ChatGPT-inspired circular ring gauges for 5h/weekly quota and context occupancy."
                                mimeType    = "text/html;profile=mcp-app"
                                _meta       = @{
                                    ui = @{ prefersBorder = $false }
                                    "com.google.antigravity/ui" = @{ scrollable = $false }
                                }
                            }
                        )
                    }
                }
            }
            "resources/read" {
                $uri = if ($req.params) { [string]$req.params.uri } else { "" }
                if ($uri -ne "ui://prism/dashboard.html") {
                    Write-Rpc @{ jsonrpc = "2.0"; id = $id; error = @{ code = -32602; message = "Unknown resource: $uri" } }
                    break
                }
                $html = [System.IO.File]::ReadAllText($UiPath, [System.Text.Encoding]::UTF8)
                Write-Rpc @{
                    jsonrpc = "2.0"
                    id      = $id
                    result  = @{
                        contents = @(
                            @{
                                uri      = "ui://prism/dashboard.html"
                                mimeType = "text/html;profile=mcp-app"
                                text     = $html
                                _meta    = @{
                                    ui = @{ prefersBorder = $false }
                                    "com.google.antigravity/ui" = @{ scrollable = $false }
                                }
                            }
                        )
                    }
                }
            }
            "tools/list" {
                Write-Rpc @{
                    jsonrpc = "2.0"
                    id      = $id
                    result  = @{
                        tools = @(
                            @{
                                name        = "open_prism_dashboard"
                                description = "Open the ChatGPT-style circular ring dashboard showing 5h quota, weekly quota, and context occupancy."
                                inputSchema = @{
                                    type       = "object"
                                    properties = @{}
                                }
                                _meta = @{
                                    ui = @{ resourceUri = "ui://prism/dashboard.html" }
                                    "com.google.antigravity/ui" = @{
                                        entrypoints = @(
                                            @{ type = "aux_pane"; title = "Prism Rings"; hideFloatingComposer = $false }
                                            @{ type = "global";   title = "Prism Rings" }
                                        )
                                    }
                                }
                            }
                            @{
                                name        = "refresh_prism_telemetry"
                                description = "Refresh quota (via official agy CLI if installed, otherwise saved calibration) and local context transcript estimate."
                                inputSchema = @{
                                    type       = "object"
                                    properties = @{}
                                }
                                _meta = @{
                                    ui = @{ visibility = @("app", "model") }
                                }
                            }
                            @{
                                name        = "save_prism_quota"
                                description = "Save calibrated 5h quota %, weekly quota %, reset timers, and context limit to local plugin storage."
                                inputSchema = @{
                                    type       = "object"
                                    properties = @{
                                        fiveHourUsedPct    = @{ type = "number" }
                                        fiveHourResetHours = @{ type = "number" }
                                        weeklyUsedPct      = @{ type = "number" }
                                        weeklyResetDays    = @{ type = "number" }
                                        contextLimitTokens = @{ type = "number" }
                                        contextOverrideK   = @{ type = "number" }
                                    }
                                }
                                _meta = @{
                                    ui = @{ visibility = @("app", "model") }
                                }
                            }
                        )
                    }
                }
            }
            "tools/call" {
                $tname = if ($req.params) { [string]$req.params.name } else { "" }
                $toolArgs = if ($req.params -and $req.params.arguments) { $req.params.arguments } else { @{} }

                if ($tname -eq "open_prism_dashboard" -or $tname -eq "refresh_prism_telemetry") {
                    $tele = Build-Telemetry
                    $summary = "Prism Telemetry [$($tele.sourceMode)]: 5h used $($tele.fiveHourUsedPct)% (left $(100 - [int]$tele.fiveHourUsedPct)%), Weekly used $($tele.weeklyUsedPct)% (left $(100 - [int]$tele.weeklyUsedPct)%), Context est $($tele.contextEstimatedTokens) / $($tele.contextLimitTokens) tokens."
                    Write-Rpc @{
                        jsonrpc = "2.0"
                        id      = $id
                        result  = @{
                            content           = @(@{ type = "text"; text = $summary })
                            structuredContent = $tele
                        }
                    }
                } elseif ($tname -eq "save_prism_quota") {
                    $st = Load-State
                    if ($toolArgs.PSObject.Properties["fiveHourUsedPct"])    { $st["fiveHourUsedPct"]    = [double]$toolArgs.fiveHourUsedPct }
                    if ($toolArgs.PSObject.Properties["weeklyUsedPct"])      { $st["weeklyUsedPct"]      = [double]$toolArgs.weeklyUsedPct }
                    if ($toolArgs.PSObject.Properties["contextLimitTokens"]) { $st["contextLimitTokens"] = [double]$toolArgs.contextLimitTokens }
                    if ($toolArgs.PSObject.Properties["contextOverrideK"])   { $st["contextOverrideK"]   = [double]$toolArgs.contextOverrideK }
                    if ($toolArgs.PSObject.Properties["fiveHourResetHours"]) {
                        $st["fiveHourResetAtIso"] = (Get-Date).AddHours([double]$toolArgs.fiveHourResetHours).ToUniversalTime().ToString("o")
                    }
                    if ($toolArgs.PSObject.Properties["weeklyResetDays"]) {
                        $st["weeklyResetAtIso"] = (Get-Date).AddDays([double]$toolArgs.weeklyResetDays).ToUniversalTime().ToString("o")
                    }
                    Save-State $st
                    $tele = Build-Telemetry
                    Write-Rpc @{
                        jsonrpc = "2.0"
                        id      = $id
                        result  = @{
                            content           = @(@{ type = "text"; text = "Saved calibrated Prism quota state." })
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
        Write-Rpc @{
            jsonrpc = "2.0"
            id      = $id
            error   = @{ code = -32603; message = $_.Exception.Message }
        }
    }
}
