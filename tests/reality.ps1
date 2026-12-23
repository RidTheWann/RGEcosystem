# Windows part of reality.sh: runs the ps51, ps7 or cmd rows of reality.tsv in the real shell.
# Usage: pwsh -File tests/reality.ps1 ps51|ps7|cmd
param([string]$Kind = 'ps51')
$root = Split-Path $PSScriptRoot
$exe, $arguments = switch ($Kind) {
    'cmd' { 'cmd.exe', '/d /c case.cmd' }
    'ps51' { 'powershell.exe', '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File case.ps1' }
    default { 'pwsh', '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File case.ps1' }
}
$cases = Get-Content (Join-Path $root 'tests/reality.tsv') | Where-Object { $_ -and $_ -notlike '#*' } | ForEach-Object { , $_.Split("`t") } | Where-Object { $_[0] -eq $Kind }

$env:GIT_AUTHOR_NAME = $env:GIT_COMMITTER_NAME = 'test'; $env:GIT_AUTHOR_EMAIL = $env:GIT_COMMITTER_EMAIL = 'test@example.com'
$results = $cases | ForEach-Object -ThrottleLimit 6 -Parallel {
    $c = $_; $dir = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid()); $null = New-Item -ItemType Directory "$dir/sub", "$dir/src"
    [IO.File]::WriteAllText("$dir/a.txt", "alpha`nbeta`ngamma`n"); [IO.File]::WriteAllText("$dir/sub/x.rs", "// TODO one`n"); [IO.File]::WriteAllText("$dir/j.json", '{"name":"demo"}')
    [IO.File]::WriteAllText("$dir/Cargo.toml", "[package]`nname = `"demo`"`nversion = `"0.1.0`"`nedition = `"2021`"`n")
    [IO.File]::WriteAllText("$dir/src/main.rs", 'fn main() { println!("log={} args={}", std::env::var("RUST_LOG").unwrap_or_default(), std::env::args().skip(1).collect::<Vec<_>>().join(",")); }')
    # The command goes through a script file with a BOM, so that no extra quoting layer can change it.
    if ($using:Kind -eq 'cmd') { [IO.File]::WriteAllText("$dir/case.cmd", "@echo off`r`n" + $c[3] + "`r`n") }
    else { [IO.File]::WriteAllText("$dir/case.ps1", $c[3], (New-Object Text.UTF8Encoding $true)) }
    $p = New-Object Diagnostics.ProcessStartInfo $using:exe, $using:arguments
    $p.WorkingDirectory = $dir; $p.RedirectStandardOutput = $true; $p.RedirectStandardError = $true; $p.RedirectStandardInput = $true; $p.UseShellExecute = $false
    if ($using:Kind -eq 'ps51') { $null = $p.Environment.Remove('PSModulePath') }
    & git -C $dir init -q
    $run = [Diagnostics.Process]::Start($p); $run.StandardInput.Close()
    $err = $run.StandardError.ReadToEndAsync(); $out = $run.StandardOutput.ReadToEnd(); $run.WaitForExit()
    $text = (($out + ' ' + $err.Result) -replace '\x1b\[[0-9;]*m', '') -replace '\s*\r?\n\s*\|?\s*', ' '
    $want = $c[2]; $negate = $want.StartsWith('!'); if ($negate) { $want = $want.Substring(1) }
    [pscustomobject]@{ Ok = ([regex]::IsMatch($text, $want) -ne $negate); Id = $c[1]; Command = $c[3]; Text = $text }
    Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue
}
foreach ($r in $results | Where-Object { -not $_.Ok }) { "  FAIL $($r.Id): $($r.Command)"; "       got: " + $r.Text.Substring(0, [Math]::Min(400, $r.Text.Length)) }
$good = @($results | Where-Object Ok).Count
"reality ${Kind}: $good/$(@($cases).Count)"
if ($good -ne @($cases).Count -or -not $good) { exit 1 }
