# Runs the same guard and hint cases as run.sh against the PowerShell implementation.
$root = Split-Path $PSScriptRoot
. (Join-Path $root 'hooks/run.ps1') library
$ErrorActionPreference = 'Stop'
$profiles = @{
    'ps51' = 'ps', 'ps51', 'pswin'; 'ps7' = 'ps', 'ps7', 'pswin'; 'gitbash' = 'posix', 'bash', 'gitbash'
    'macos' = 'posix', 'zsh', 'zsheq', 'bsd'; 'macos-claude' = 'posix', 'zsh', 'bsd'; 'macos-gnu' = 'posix', 'zsh', 'zsheq'; 'macos-bash' = 'posix', 'bash', 'bash32', 'bsd'; 'linux' = 'posix', 'bash'
}
function Expand($s) { return ('"' + $s.Replace('"', '\"') + '"' | ConvertFrom-Json) }
$guard = @(Read-Rules (Join-Path $root 'hooks/rules/guard.tsv')); $hints = @(Read-Rules (Join-Path $root 'hooks/rules/hints.tsv'))
$bad = 0; $total = 0
foreach ($c in Read-Rules (Join-Path $root 'tests/guard-cases.tsv')) {
    $missing = if ($c[0] -in 'macos', 'macos-claude', 'macos-bash') { 'nproc', 'timeout' } else { @() }
    $got = (@(Find-GuardRules (Expand $c[2]) $profiles[$c[0]] $missing $true $guard) | ForEach-Object { $_[0] }) -join ','
    if (-not $got) { $got = '-' }; $total++
    if ($got -cne $c[1]) { $bad++; "  FAIL [$($c[0])] want=$($c[1]) got=$got :: $($c[2])" }
}
foreach ($c in Read-Rules (Join-Path $root 'tests/hint-cases.tsv')) {
    $got = (@(Find-Hints (Expand $c[3]) ($c[1] -eq '1') $profiles[$c[0]] $hints) | ForEach-Object { $_[0] }) -join ','
    if (-not $got) { $got = '-' }; $total++
    if ($got -cne $c[2]) { $bad++; "  FAIL [$($c[0])] want=$($c[2]) got=$got :: $($c[3])" }
}
"PowerShell $($PSVersionTable.PSVersion): $($total - $bad)/$total"
if ($bad) { exit 1 }
