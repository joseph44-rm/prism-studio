$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$PluginRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$ServerPath = Join-Path $PluginRoot "server\prism_mcp.ps1"
$UiPath     = Join-Path $PluginRoot "ui\dashboard.html"
$PluginJson = Join-Path $PluginRoot "plugin.json"
$McpJson    = Join-Path $PluginRoot "mcp_config.json"

$failures = New-Object System.Collections.Generic.List[string]
function Assert-True([bool]$cond, [string]$msg) {
    if ($cond) { Write-Host "[PASS] $msg" -ForegroundColor Green }
    else {
        Write-Host "[FAIL] $msg" -ForegroundColor Red
        [void]$failures.Add($msg)
    }
}

# 1. UTF-8 BOM check for PowerShell 5.1 compatibility
$bytes = [System.IO.File]::ReadAllBytes($ServerPath)
Assert-True ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191) "prism_mcp.ps1 has UTF-8 BOM"

# 2. PowerShell AST syntax check
$tokens = $null; $errors = $null
[System.Management.Automation.Language.Parser]::ParseFile($ServerPath, [ref]$tokens, [ref]$errors) | Out-Null
Assert-True ($errors.Count -eq 0) "prism_mcp.ps1 parses with 0 syntax errors"

# 3. Validate JSON files
$jsonFiles = @($PluginJson, $McpJson) + (Get-ChildItem (Join-Path $PluginRoot "themes") -Filter "*.json" | Select-Object -ExpandProperty FullName)
foreach ($jf in $jsonFiles) {
    $leaf = Split-Path $jf -Leaf
    try {
        [System.IO.File]::ReadAllText($jf, [System.Text.Encoding]::UTF8) | ConvertFrom-Json | Out-Null
        Assert-True $true "Valid JSON: $leaf"
    } catch {
        Assert-True $false "Valid JSON: $leaf ($($_.Exception.Message))"
    }
}

# 4. Validate UI HTML structure
$html = [System.IO.File]::ReadAllText($UiPath, [System.Text.Encoding]::UTF8)
Assert-True ($html.Contains('<body data-mode="pane">')) "dashboard.html contains pane data-mode marker"
Assert-True ($html.Contains('id="convSelect"')) "dashboard.html contains convSelect"
Assert-True ($html.Contains('id="btnRename"')) "dashboard.html contains btnRename"
Assert-True ($html.Contains('id="renameBar"')) "dashboard.html contains inline renameBar (no window.prompt)"
Assert-True (-not $html.Contains('window.prompt(')) "dashboard.html does not use window.prompt"
Assert-True ($html.Contains('id="ctxSpark"')) "dashboard.html contains ctxSpark sparkline"
Assert-True ($html.Contains('id="btnCopy"')) "dashboard.html contains btnCopy"
Assert-True ($html.Contains('id="compactBadge"')) "dashboard.html contains compactBadge"
Assert-True ($html.Contains('id="btnAutoMood"')) "dashboard.html contains btnAutoMood"
Assert-True ($html.Contains('id="btnSkin"')) "dashboard.html contains btnSkin"
Assert-True ($html.Contains('id="btnSound"')) "dashboard.html contains btnSound"
Assert-True ($html.Contains('POSE_WORK')) "dashboard.html contains POSE_WORK"
Assert-True ($html.Contains('POSE_SWEAT')) "dashboard.html contains POSE_SWEAT"
Assert-True ($html.Contains('id="wpPanel"')) "dashboard.html contains minimal wpPanel Wallpaper Studio"
Assert-True ($html.Contains('id="wpPreviewCanvas"')) "dashboard.html contains live wpPreviewCanvas"
Assert-True ($html.Contains('id="wpApplyBtn"')) "dashboard.html contains wpApplyBtn"

# 5. Unit test Unescape-PbtxtString
$src = [System.IO.File]::ReadAllText($ServerPath, [System.Text.Encoding]::UTF8)
if ($src -match '(?s)(function Unescape-PbtxtString.*?\n\})') {
    Invoke-Expression $Matches[1]
    $esc = Unescape-PbtxtString '\344\270\255\346\226\207 \"hi\" \\end'
    Assert-True ($esc -eq '中文 "hi" \end') "Unescape-PbtxtString decodes octal UTF-8 & escapes ($esc)"
} else {
    Assert-True $false "Unescape-PbtxtString function found"
}

# 5b. Unit test Parse-AgyUsagePayload with real agy usage --json shape
if ($src -match '(?s)(function Parse-AgyUsagePayload.*?\n\})') {
    Invoke-Expression $Matches[1]
    $mockJson = '{"command":{"name":"usage","data":{"groups":[{"name":"Gemini Models","buckets":[{"id":"gemini-weekly","window":"weekly","remaining_fraction":0.84,"reset_time":"2026-12-29T13:26:03Z"},{"id":"gemini-5h","window":"5h","remaining_fraction":0.82,"reset_time":"2026-12-26T12:36:02Z"}]},{"name":"Claude and GPT models","buckets":[{"id":"3p-weekly","window":"weekly","remaining_fraction":1},{"id":"3p-5h","window":"5h","remaining_fraction":1}]}]}}}' | ConvertFrom-Json
    $pg = Parse-AgyUsagePayload $mockJson
    Assert-True ($null -ne $pg -and $pg.fiveHourUsedPct -eq 18 -and $pg.weeklyUsedPct -eq 16 -and $pg.groups.Count -eq 2) "Parse-AgyUsagePayload parses real agy usage --json schema"
} else {
    Assert-True $false "Parse-AgyUsagePayload function found"
}

# 6. End-to-end MCP stdio test WITHOUT LS env vars
$tmpDir = Join-Path $env:TEMP ("prism-smoke-" + [guid]::NewGuid().ToString("N").Substring(0,8))
$oldAddr = $env:ANTIGRAVITY_LS_ADDRESS
$oldCsrf = $env:ANTIGRAVITY_CSRF_TOKEN
$env:ANTIGRAVITY_LS_ADDRESS = ""
$env:ANTIGRAVITY_CSRF_TOKEN = ""

try {
    $reqs = @(
        '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26"}}',
        '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}',
        '{"jsonrpc":"2.0","id":3,"method":"resources/list","params":{}}',
        '{"jsonrpc":"2.0","id":4,"method":"resources/read","params":{"uri":"ui://prism/dashboard.html"}}',
        '{"jsonrpc":"2.0","id":5,"method":"resources/read","params":{"uri":"ui://prism/pet-inline.html"}}',
        '{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"save_prism_quota","arguments":{"customAliases":{"test-conv-id":"置顶别名"},"contextLimitForConv":{"conversationId":"test-conv-id","limitTokens":200000},"fiveHourResetHours":2.5,"weeklyResetDays":3}}}',
        '{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"refresh_prism_telemetry","arguments":{}}}',
        '{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"save_prism_quota","arguments":{"clearCustomAlias":"test-conv-id"}}}'
    ) -join "`n"

    $out = $reqs | & powershell -NoProfile -ExecutionPolicy Bypass -File $ServerPath "--data-dir=$tmpDir" 2>&1
    $exitCode = $LASTEXITCODE
    Assert-True ($exitCode -eq 0) "MCP server exited cleanly with code 0"

    $lines = @($out | ForEach-Object { [string]$_ } | Where-Object { $_.Trim().StartsWith('{') })
    Assert-True ($lines.Count -eq 8) "MCP server returned 8 JSON-RPC responses (got $($lines.Count))"

    if ($lines.Count -eq 8) {
        $r1 = $lines[0] | ConvertFrom-Json
        $r2 = $lines[1] | ConvertFrom-Json
        $r3 = $lines[2] | ConvertFrom-Json
        $r5 = $lines[4] | ConvertFrom-Json
        $r6 = $lines[5] | ConvertFrom-Json
        $r7 = $lines[6] | ConvertFrom-Json
        $r8 = $lines[7] | ConvertFrom-Json

        $manifestVer = ([System.IO.File]::ReadAllText($PluginJson, [System.Text.Encoding]::UTF8) | ConvertFrom-Json).version
        Assert-True ($r1.result.serverInfo.version -eq $manifestVer) "serverInfo.version matches plugin.json ($($r1.result.serverInfo.version) == $manifestVer)"
        Assert-True (@($r2.result.tools).Count -eq 6) "tools/list returns 6 tools"
        Assert-True (@($r3.result.resources).Count -eq 2) "resources/list returns 2 resources"
        Assert-True ($r5.result.contents[0].text.Contains('<body data-mode="inline">')) "pet-inline.html injects inline mode"
        Assert-True ($r6.result.structuredContent.customAliases.'test-conv-id' -eq '置顶别名') "save_prism_quota persists customAliases"
        Assert-True ($r6.result.structuredContent.contextLimitsByConv.'test-conv-id' -eq 200000) "save_prism_quota persists contextLimitsByConv"
        Assert-True ($null -ne $r7.result.structuredContent.titleSource) "refresh_prism_telemetry exposes titleSource"
        Assert-True ($r7.result.structuredContent.fiveHourExpired -eq $false) "fiveHourExpired is false after resetting to +2.5h"
        Assert-True ($r7.result.structuredContent.weeklyExpired -eq $false) "weeklyExpired is false after resetting to +3d"
        Assert-True ($null -eq $r8.result.structuredContent.customAliases.PSObject.Properties['test-conv-id']) "clearCustomAlias removes pinned alias"
    }
} finally {
    $env:ANTIGRAVITY_LS_ADDRESS = $oldAddr
    $env:ANTIGRAVITY_CSRF_TOKEN = $oldCsrf
    if (Test-Path $tmpDir) { Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue }
}

# 7. Verify Almond Blossom preset asset size (< 4 MiB) & chatColumn veil SVG
$abImg = Join-Path $PluginRoot "assets\wallpaper-almond-blossom.jpg"
$abVeil = Join-Path $PluginRoot "assets\chat-column-veil-almond.svg"
Assert-True (Test-Path -LiteralPath $abImg) "assets/wallpaper-almond-blossom.jpg exists"
Assert-True (Test-Path -LiteralPath $abVeil) "assets/chat-column-veil-almond.svg exists"
if (Test-Path -LiteralPath $abImg) {
    $sz = (Get-Item -LiteralPath $abImg).Length
    Assert-True ($sz -gt 1024 -and $sz -le 4194304) "Almond Blossom wallpaper size within 4 MiB ($sz bytes)"
}
$abJson = [System.IO.File]::ReadAllText((Join-Path $PluginRoot "themes\almond-blossom.json"), [System.Text.Encoding]::UTF8) | ConvertFrom-Json
Assert-True ($null -ne $abJson.wallpapers.chatColumn -and $abJson.wallpapers.chat.opacity -le 0.5) "Almond Blossom uses chatColumn veil and softer chat opacity"

# 8. Test save_custom_wallpaper & clear_custom_wallpaper round-trip (cleans up automatically)
$tmpDir2 = Join-Path $env:TEMP ("prism-wp-" + [guid]::NewGuid().ToString("N").Substring(0,8))
$tinyPng = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
try {
    $wpReqs = @(
        ('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"save_custom_wallpaper","arguments":{"imageBase64":"' + $tinyPng + '","format":"png","themeLabel":"Smoke Test WP","mode":"dark"}}}'),
        '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"clear_custom_wallpaper","arguments":{}}}'
    ) -join "`n"
    $wpOut = $wpReqs | & powershell -NoProfile -ExecutionPolicy Bypass -File $ServerPath "--data-dir=$tmpDir2" 2>&1
    $wpLines = @($wpOut | ForEach-Object { [string]$_ } | Where-Object { $_.Trim().StartsWith('{') })
    Assert-True ($wpLines.Count -eq 2) "Wallpaper round-trip returned 2 responses"
    if ($wpLines.Count -eq 2) {
        $w1 = $wpLines[0] | ConvertFrom-Json
        $w2 = $wpLines[1] | ConvertFrom-Json
        Assert-True ($w1.result.structuredContent.wallpaperState.hasCustom -eq $true) "save_custom_wallpaper creates custom theme"
        Assert-True ($w1.result.structuredContent.wallpaperState.label -eq "Smoke Test WP") "save_custom_wallpaper stores label"
        Assert-True ($w2.result.structuredContent.wallpaperState.hasCustom -eq $false) "clear_custom_wallpaper removes custom theme"
    }
} finally {
    $customTheme = Join-Path $PluginRoot "themes\custom-wallpaper.json"
    if (Test-Path -LiteralPath $customTheme) { Remove-Item -LiteralPath $customTheme -Force -ErrorAction SilentlyContinue }
    Get-ChildItem (Join-Path $PluginRoot "assets") -Filter "custom-wallpaper.*" -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    $customVeil = Join-Path $PluginRoot "assets\custom-chat-column.svg"
    if (Test-Path -LiteralPath $customVeil) { Remove-Item -LiteralPath $customVeil -Force -ErrorAction SilentlyContinue }
    if (Test-Path $tmpDir2) { Remove-Item -Recurse -Force $tmpDir2 -ErrorAction SilentlyContinue }
}

if ($failures.Count -gt 0) {
    Write-Host "`nSmoke tests FAILED: $($failures.Count) failure(s)" -ForegroundColor Red
    exit 1
}
Write-Host "`nAll smoke tests PASSED!" -ForegroundColor Green
exit 0
