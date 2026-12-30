# Claude Notifier - hook entry point.
# Claude Code runs this from hooks (Notification / PreToolUse AskUserQuestion / Stop).
# It reads the hook JSON from stdin, builds a payload, then launches popup.ps1 detached
# so the hook returns in well under a second.
#
#   -Type input   : Claude needs Yui's input (permission, question)
#   -Type done    : Claude finished a task
#   -Message "x"  : manual test, skips stdin
param(
    [ValidateSet('input', 'done')][string]$Type = 'done',
    [string]$Message,
    [string]$Project
)
$ErrorActionPreference = 'SilentlyContinue'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$tmp = Join-Path $env:TEMP 'claude-notifier'
New-Item -ItemType Directory -Force -Path $tmp | Out-Null

function Write-NotifierLog([string]$line) {
    $log = Join-Path $root 'notifier.log'
    try {
        if ((Test-Path $log) -and (Get-Item $log).Length -gt 200KB) { Remove-Item $log -Force }
        Add-Content -Path $log -Value ("{0}  {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $line) -Encoding UTF8
    } catch {}
}

. (Join-Path $root 'common.ps1')
$cfg = Get-NotifierConfig $root
$txt = Get-NotifierText $root $cfg
if (-not $cfg.enabled) { exit 0 }
$tcfg = $cfg.$Type
if ($tcfg -and $tcfg.enabled -eq $false) { exit 0 }

# ---- read hook input ----
$data = $null
if (-not $Message) {
    try {
        if ([Console]::IsInputRedirected) {
            $reader = New-Object System.IO.StreamReader([Console]::OpenStandardInput(), [Text.Encoding]::UTF8)
            $raw = $reader.ReadToEnd()
            if ($raw) { $data = $raw | ConvertFrom-Json }
        }
    } catch {}
}

$hookEvent = if ($data) { [string]$data.hook_event_name } else { 'Manual' }
$sid = if ($data -and $data.session_id) { [string]$data.session_id } else { 'manual' }
$body = $Message
$kind = $Type

if ($data) {
    if ($data.cwd -and -not $Project) { $Project = Split-Path -Leaf ([string]$data.cwd) }

    switch ($hookEvent) {
        'Notification' {
            $nt = [string]$data.notification_type
            if ($nt -eq 'idle_prompt' -and $cfg.input.ignoreIdlePrompt) { exit 0 }
            $body = [string]$data.message
        }
        'PreToolUse' {
            try { $body = [string]$data.tool_input.questions[0].question } catch {}
            if (-not $body) { $body = [string]$txt.input.defaultBody }
        }
        'Stop' {
            if ($data.stop_hook_active) { exit 0 }
            $body = [string]$data.last_assistant_message
            $startedAt = $null
            # Walk the tail of the transcript: last assistant text + when the user's prompt came in.
            if ($data.transcript_path -and (Test-Path ([string]$data.transcript_path))) {
                $lines = Get-Content -Path ([string]$data.transcript_path) -Tail 120 -Encoding UTF8
                for ($i = $lines.Count - 1; $i -ge 0; $i--) {
                    $e = $null
                    try { $e = $lines[$i] | ConvertFrom-Json } catch { continue }
                    if (-not $e) { continue }
                    if (-not $body -and $e.type -eq 'assistant') {
                        foreach ($c in @($e.message.content)) {
                            if ($c.type -eq 'text' -and $c.text) { $body = [string]$c.text; break }
                        }
                    }
                    if ($e.type -eq 'user' -and -not $e.isMeta) {
                        $content = $e.message.content
                        $isToolResult = $false
                        if ($content -is [array]) { foreach ($c in $content) { if ($c.type -eq 'tool_result') { $isToolResult = $true } } }
                        if (-not $isToolResult -and $e.timestamp) { $startedAt = [datetime]$e.timestamp; break }
                    }
                }
            }
            # Skip quick back-and-forth replies; only long tasks get a "done" popup.
            $min = [double]$cfg.done.minTaskSeconds
            if ($startedAt -and $min -gt 0) {
                $elapsed = ((Get-Date).ToUniversalTime() - $startedAt.ToUniversalTime()).TotalSeconds
                if ($elapsed -lt $min) { Write-NotifierLog "skip done ($([int]$elapsed)s < $min s) $Project"; exit 0 }
            }
        }
    }
}

# ---- skip "done" when Claude window is already in front (optional) ----
if ($kind -eq 'done' -and $cfg.done.skipWhenClaudeFocused) {
    Add-Type -Namespace CN -Name Fg -MemberDefinition '[DllImport("user32.dll")] public static extern System.IntPtr GetForegroundWindow(); [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(System.IntPtr h, out uint pid);'
    $fpid = 0; [void][CN.Fg]::GetWindowThreadProcessId([CN.Fg]::GetForegroundWindow(), [ref]$fpid)
    $fp = Get-Process -Id $fpid
    if ($fp -and $cfg.focusProcessNames -contains $fp.ProcessName) { exit 0 }
}

# ---- dedupe (Notification + AskUserQuestion can fire together) ----
$dedupe = [double]$cfg.dedupeSeconds
$stamp = Join-Path $tmp ("last-{0}-{1}.txt" -f $kind, ($sid -replace '[^\w-]', ''))
if ($dedupe -gt 0 -and (Test-Path $stamp)) {
    $age = ((Get-Date) - (Get-Item $stamp).LastWriteTime).TotalSeconds
    if ($age -lt $dedupe) { exit 0 }
}
Set-Content -Path $stamp -Value (Get-Date).Ticks

# ---- clean body text ----
if (-not $body) { $body = [string]$txt.$kind.defaultBody }
$body = ($body -replace '[`*#>_]', '' -replace '\s+', ' ').Trim()
$maxLen = 160
if ($body.Length -gt $maxLen) { $body = $body.Substring(0, $maxLen).TrimEnd() + '...' }
if (-not $Project) { $Project = 'Claude Code' }

$payload = [ordered]@{
    type    = $kind
    title   = [string]$txt.$kind.title
    label   = [string]$txt.$kind.label
    project = $Project
    body    = $body
    event   = $hookEvent
    time    = (Get-Date -Format 'HH:mm')
    session = $sid
    cwd     = $(if ($data -and $data.cwd) { [string]$data.cwd } else { '' })
}
# ---- Claude Island: kalau tengah jalan, notification keluar dalam Island, bukan popup berasingan ----
if ($cfg.islandInbox -and (Get-Process -Name ClaudeIsland -ErrorAction SilentlyContinue)) {
    try {
        $sdir = Join-Path $root "sounds\$kind"
        $snd = [string]$tcfg.sound
        $file = ''
        if ($snd -ne 'none') {
            if ($snd -and $snd -ne 'auto') {
                $c = if ([IO.Path]::IsPathRooted($snd)) { $snd } else { Join-Path $sdir $snd }
                if (Test-Path $c) { $file = $c }
            }
            if (-not $file) { $file = [string](Get-ChildItem $sdir -File | Where-Object { $_.Extension -match '^\.(wav|mp3|m4a|wma|aac)$' } | Sort-Object Name | Select-Object -First 1).FullName }
            if (-not $file) { $file = [string]$tcfg.fallbackSound }
        }
        $payload.sound = $file
        $payload.volume = $cfg.volume
        $payload.repeatSeconds = $tcfg.repeatSeconds
        $payload.maxRepeats = $tcfg.maxRepeats
        $payload.viewText = [string]$txt.buttons.view
        $payload.dismissText = [string]$txt.buttons.dismiss
        New-Item -ItemType Directory -Force -Path $cfg.islandInbox -ErrorAction Stop | Out-Null
        $name = '{0:yyyyMMddHHmmssfff}-{1}' -f (Get-Date), [guid]::NewGuid().ToString('N')
        $part = Join-Path $cfg.islandInbox "$name.part"
        [IO.File]::WriteAllText($part, ($payload | ConvertTo-Json -Compress), [Text.Encoding]::UTF8)
        Rename-Item -LiteralPath $part -NewName "$name.json" -ErrorAction Stop
        Write-NotifierLog "$kind via $hookEvent : $Project (island)"
        exit 0
    } catch { Write-NotifierLog "island failed, guna popup: $($_.Exception.Message)" }
}

$pfile = Join-Path $tmp ("payload-{0}.json" -f [guid]::NewGuid().ToString('N'))
[IO.File]::WriteAllText($pfile, ($payload | ConvertTo-Json -Compress), [Text.Encoding]::UTF8)

$popup = Join-Path $root 'popup.ps1'
Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
    '-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
    '-File', "`"$popup`"", '-Payload', "`"$pfile`""
)
Write-NotifierLog "$kind via $hookEvent : $Project"
exit 0
