# PowerShell version of the session, pretool and posttool hooks, for Windows machines without Git Bash and for Codex.
# It reads the same rule files as hook.awk. Works in Windows PowerShell 5.1 and PowerShell 7+.
#
#   run.ps1 session|pretool|posttool claude|codex [SessionStart|SubagentStart|silent]
#
# Any problem ends quietly with exit code 0, so a fault in this script never stops the agent's work.
param([string]$Mode = '', [string]$Agent = 'claude', [string]$Extra = '')

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding $false
$single = [Text.RegularExpressions.RegexOptions]::Singleline

function ConvertTo-Pattern([string]$p) {
    $p = $p.Replace('@C', '(^[ \t]*|[;&|({`\n][ \t]*|(^|[ \t;\n])(then|do|else)[ \t]+)')
    $p = $p.Replace('@S', '(^[ \t]*|[;&|\n][ \t]*)')
    return $p.Replace('@E', '([ \t;|&)}\n]|$)')
}
function Test-Pattern([string]$text, [string]$p) { return [regex]::IsMatch($text, (ConvertTo-Pattern $p), $single) }

function Read-Rules([string]$file) {
    foreach ($line in [IO.File]::ReadAllLines($file, $utf8)) { if ($line -and $line[0] -ne '#') { , $line.Split("`t") } }
}
function Test-Scope([string]$list, [string[]]$classes) {
    foreach ($s in $list.Split(',')) { if ($s -eq 'any' -or $classes -ccontains $s) { return $true } }
    return $false
}

# Quoted text, heredoc bodies and comments are data: replace them before judging the command.
function Hide-Quoted([string]$s, [bool]$isPowerShell) {
    $out = New-Object Text.StringBuilder
    $delim = ''
    $token = if ($isPowerShell) { "@['""][ \t]*\n|<#|['""``#]" } else { "['""\\#\n]|<<" }
    while ($true) {
        $m = [regex]::Match($s, $token)
        if (-not $m.Success) { $null = $out.Append($s); break }
        $null = $out.Append($s.Substring(0, $m.Index)); $t = $m.Value; $s = $s.Substring($m.Index + $m.Length)
        $atStart = $out.Length -eq 0 -or " `t`n;(|&{".IndexOf($out[$out.Length - 1]) -ge 0
        if ($t[0] -eq '@') {
            $q = $t[1]; $i = ("`n" + $s).IndexOf("`n$q@")
            $null = $out.Append("'Q'"); if ($i -lt 0) { break }
            $s = $s.Substring($i + 2)
        } elseif ($t -eq '<#') {
            $i = $s.IndexOf('#>'); $s = if ($i -ge 0) { $s.Substring($i + 2) } else { '' }
        } elseif ($t -eq '#') {
            if (-not $atStart) { $null = $out.Append('#'); continue }
            $i = $s.IndexOf("`n"); $s = if ($i -ge 0) { $s.Substring($i) } else { '' }
        } elseif ($t -eq "'" -or $t -eq '"') {
            $body = if ($t -eq "'") { if ($isPowerShell) { "^([^']|'')*'" } else { "^[^']*'" } }
                    else { if ($isPowerShell) { '^([^"`]|`.|"")*"' } else { '^([^"\\]|\\.)*"' } }
            $b = [regex]::Match($s, $body, $single)
            if (-not $b.Success) { $null = $out.Append("${t}Q"); break }
            $null = $out.Append($(if ($b.Length -gt 1) { "${t}Q$t" } else { "$t$t" })); $s = $s.Substring($b.Length)
        } elseif ($t -eq '\' -or $t -eq '`') {
            $null = $out.Append($(if ($s.StartsWith("`n")) { ' ' } elseif ($t -eq '\') { '\Q' } else { 'Q' }))
            if ($s) { $s = $s.Substring(1) }
        } elseif ($t -eq '<<') {
            if ($s.StartsWith('<')) { $null = $out.Append('<<<'); $s = $s.Substring(1); continue }
            $d = [regex]::Match($s, "^-?[ \t]*['""\\]?[A-Za-z0-9_]+['""]?")
            if (-not $d.Success) { $null = $out.Append('<<'); continue }
            $delim = $d.Value -replace '[^A-Za-z0-9_]', ''
            $null = $out.Append('<<H'); $s = $s.Substring($d.Length)
        } else {
            $null = $out.Append("`n")
            while ($delim -and $s) {
                $i = $s.IndexOf("`n")
                $line = if ($i -ge 0) { $s.Substring(0, $i) } else { $s }
                $s = if ($i -ge 0) { $s.Substring($i + 1) } else { '' }
                if ($line.TrimStart("`t") -ceq $delim) { $delim = '' }
            }
            $delim = ''
        }
    }
    return $out.ToString()
}

function Find-GuardRules([string]$raw, [string[]]$classes, [string[]]$missing, [bool]$pathconv, $rules) {
    if (-not $raw -or $raw.Length -gt 20000 -or $raw.Contains('rgecosystem:allow')) { return }
    $raw = $raw.Replace("`r", '')
    $code = Hide-Quoted $raw ($classes -ccontains 'ps')
    $count = 0
    foreach ($r in $rules) {
        if ($count -ge 3) { break }
        if (-not (Test-Scope $r[1] $classes)) { continue }
        if ($r[2].StartsWith('missing:') -and $missing -cnotcontains $r[2].Substring(8)) { continue }
        if ($r[2] -eq 'pathconv' -and -not $pathconv) { continue }
        $text = if ($r[3] -eq 'raw') { $raw } else { $code }
        if (-not (Test-Pattern $text $r[4])) { continue }
        if ($r[5] -ne '-' -and (Test-Pattern $text $r[5])) { continue }
        $count++; , $r
    }
}

function Find-Hints([string]$output, [bool]$failed, [string[]]$classes, $rules) {
    $count = 0
    foreach ($r in $rules) {
        if ($count -ge 2) { break }
        if (-not (Test-Scope $r[1] $classes)) { continue }
        if (-not $failed -and $r[2] -ne '1') { continue }
        if ($r[0] -eq 'ps-not-found' -and $count) { continue }
        if (-not (Test-Pattern $output $r[3])) { continue }
        $count++; , $r
    }
}

function Get-Strings($value) {
    if ($value -is [string]) { return $value }
    if ($value -is [Collections.IEnumerable]) { foreach ($v in $value) { Get-Strings $v }; return }
    if ($value -is [Management.Automation.PSCustomObject]) { foreach ($p in $value.PSObject.Properties) { Get-Strings $p.Value } }
}

function Write-Reply([hashtable]$fields) {
    [Console]::Out.WriteLine((ConvertTo-Json -Compress -InputObject @{ hookSpecificOutput = $fields }))
}

function Get-Classes([string]$tool) {
    $onWindows = $PSVersionTable.PSEdition -ne 'Core' -or $IsWindows
    if ($Agent -eq 'claude' -and $tool -eq 'Bash') {
        if ($onWindows) { return 'posix', 'bash', 'gitbash' } else { return 'posix', 'bash' }
    }
    $edition = if (Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue) { 'ps7' } else { 'ps51' }
    if ($onWindows) { return 'ps', $edition, 'pswin' } else { return 'ps', $edition }
}

if ($Mode -eq 'library') { return }

try {
    $root = if ($PSScriptRoot) { Split-Path $PSScriptRoot } elseif ($env:PLUGIN_ROOT) { $env:PLUGIN_ROOT } else { $env:CLAUDE_PLUGIN_ROOT }
    if ($Mode -eq 'session') {
        $env:RGECOSYSTEM_SCRIPTS = Join-Path $root 'skills/run-commands-for-this-os-and-shell/scripts'
        # Loaded as text, so that a machine-wide script policy cannot stop it.
        $code = [IO.File]::ReadAllText((Join-Path $env:RGECOSYSTEM_SCRIPTS 'env-card.ps1'), $utf8)
        $ErrorActionPreference = 'Continue'
        $card = & ([scriptblock]::Create($code)) -Agent $Agent
        if ($card) { Write-Reply @{ hookEventName = $(if ($Extra) { $Extra } else { 'SessionStart' }); additionalContext = ($card -join "`n") } }
        exit 0
    }

    $reader = New-Object IO.StreamReader ([Console]::OpenStandardInput()), $utf8
    $data = $reader.ReadToEnd() | ConvertFrom-Json
    $classes = Get-Classes $data.tool_name
    if ($Mode -eq 'pretool') {
        $pathconv = -not (Test-Path Env:MSYS_NO_PATHCONV) -and $env:MSYS2_ARG_CONV_EXCL -ne '*'
        $found = @(Find-GuardRules ([string]$data.tool_input.command) $classes @() $pathconv (Read-Rules (Join-Path $root 'hooks/rules/guard.tsv')))
        if ($found) {
            $list = ($found | ForEach-Object { "`n- " + $_[6] }) -join ''
            Write-Reply @{ hookEventName = 'PreToolUse'; permissionDecision = 'deny'; permissionDecisionReason =
                "Not run: this command does not fit the shell it would run in.$list`nSend the corrected command. If the original really is right here, add the comment # rgecosystem:allow to it." }
        }
    } elseif ($Mode -eq 'posttool') {
        $text = ((@($data.error) + @(Get-Strings $data.tool_response)) -join "`n").Replace("`r", '')
        $failed = $data.hook_event_name -eq 'PostToolUseFailure' -or $text -cmatch '([Ee]xit code:? |exited with code )[1-9]'
        $found = @(Find-Hints $text $failed $classes (Read-Rules (Join-Path $root 'hooks/rules/hints.tsv')))
        if ($found) { Write-Reply @{ hookEventName = [string]$data.hook_event_name; additionalContext = 'About that error: ' + (($found | ForEach-Object { $_[4] }) -join "`n") } }
    }
} catch { }
exit 0
