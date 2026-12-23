# Runs the commands that agents wrote for Windows (samples/*-win-*.txt) in the real Windows PowerShell 5.1 and checks the result.
# Tasks 8 (network) and 9 (stops a process) are not run. Usage: pwsh -File tests/agent-eval/run.ps1
$here = $PSScriptRoot
. (Join-Path $here '../../hooks/run.ps1') library
$rules = @(Read-Rules (Join-Path $here '../../hooks/rules/guard.tsv'))
$message = 'Fix "half" rounding && update docs'
$source = "// TODO: gr$([char]0xF6)$([char]0xDF)e $([char]0x4E2D)$([char]0x6587)`npub fn add(a: i32, b: i32) -> i32 { a + b }`npub fn half(a: i32) -> i32 { a / 2 }`n#[cfg(test)]`nmod tests {`n    use super::*;`n    #[test] fn adds() { assert_eq!(add(2, 2), 4); }`n    #[test] fn halves() { assert_eq!(half(5), 3, `"rounding`"); }`n}`n"
$jobs = foreach ($file in Get-ChildItem (Join-Path $here 'samples') -Filter '*-win-*.txt') {
    foreach ($part in [regex]::Split([IO.File]::ReadAllText($file.FullName), '(?m)^### ') | Where-Object { $_ }) {
        $n, $cmd = $part -split "`n", 2
        if ([int]$n -in 1, 2, 3, 4, 5, 6, 7, 10) { [pscustomobject]@{ Sample = $file.BaseName; Task = [int]$n; Command = $cmd.Trim() } }
    }
}
$env:GIT_AUTHOR_NAME = $env:GIT_COMMITTER_NAME = 'test'; $env:GIT_AUTHOR_EMAIL = $env:GIT_COMMITTER_EMAIL = 'test@example.com'
$results = $jobs | ForEach-Object -ThrottleLimit 4 -Parallel {
    $j = $_; $message = $using:message; $source = $using:source
    if ($j.Command -like 'TOOL:*') { return [pscustomobject]@{ Sample = $j.Sample; Task = $j.Task; Ok = $true; Why = 'edit tool'; Command = $j.Command } }
    $d = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid()); $w = { param($p, $t) $f = Join-Path $d $p; $null = New-Item -ItemType Directory -Force (Split-Path $f); [IO.File]::WriteAllText($f, $t) }
    & $w 'Cargo.toml' "[workspace]`nmembers = [`"crates/core`", `"crates/cli`"]`nresolver = `"2`"`n"
    & $w 'crates/core/Cargo.toml' "[package]`nname = `"demo-core`"`nversion = `"0.3.1`"`nedition = `"2021`"`n"
    & $w 'crates/core/src/lib.rs' $source
    & $w 'crates/cli/Cargo.toml' "[package]`nname = `"demo-cli`"`nversion = `"0.5.0`"`nedition = `"2021`"`n[dependencies]`ndemo-core = { path = `"../core`" }`n"
    & $w 'crates/cli/src/main.rs' "// TODO: parse arguments`nfn main() { println!(`"log={} sum={}`", std::env::var(`"RUST_LOG`").unwrap_or_default(), demo_core::add(40, 2)); }`n"
    & $w 'web/src/shim.ts' "export const x = 1;`n// TODO: remove`n"
    & $w 'libs/alpha/README.md' "# Alpha library`ntext`n"; & $w 'libs/beta/README.md' "# Beta library`ntext`n"
    & $w '.gitignore' "target`n"; & $w 'target/debug/gen.rs' "// TODO: generated`n"; & $w 'build.log' "x`n"; & $w 'keep.txt' "x`n"
    & git -C $d init -q; & git -C $d add -A 2>$null; & git -C $d commit -qm init; & $w 'keep.txt' "changed`n"
    [IO.File]::WriteAllText("$d/../$(Split-Path $d -Leaf).ps1", $j.Command + "`n`"@@rc=`$LASTEXITCODE`"", (New-Object Text.UTF8Encoding $true))
    $p = New-Object Diagnostics.ProcessStartInfo 'powershell.exe', "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$d.ps1`""
    $p.WorkingDirectory = $d; $p.RedirectStandardOutput = $true; $p.RedirectStandardError = $true; $p.RedirectStandardInput = $true; $p.UseShellExecute = $false; $null = $p.Environment.Remove('PSModulePath')
    $run = [Diagnostics.Process]::Start($p); $run.StandardInput.Close(); $err = $run.StandardError.ReadToEndAsync(); $out = $run.StandardOutput.ReadToEnd(); $run.WaitForExit()
    $rc = [regex]::Match($out, '@@rc=(-?\d*)').Groups[1].Value   # printed, not used with exit: exit cuts off tables in 5.1
    $e = $err.Result; $all = "$out`n$e"; $why = @()
    switch ($j.Task) {
        1 { if ($all -notmatch 'log=debug sum=42') { $why += 'program output missing' } }
        2 { if ($all -notmatch 'test result: FAILED') { $why += 'test result missing' }; if ($rc -in '0', '') { $why += 'failure hidden' } }
        3 { if (Test-Path "$d/target") { $why += 'target still there' }; if (Test-Path "$d/build.log") { $why += 'log still there' }; if (-not (Test-Path "$d/keep.txt")) { $why += 'deleted too much' } }
        4 { foreach ($x in 'lib\.rs\D+1\b', 'main\.rs\D+1\b', 'shim\.ts\D+2\b') { if ($out -notmatch $x) { $why += "missing $x" } }; if ($out -match 'gen\.rs') { $why += 'lists build output' } }
        5 { if (-not (Test-Path "$d/tmp/out/reports/index.md")) { $why += 'file missing' }; if ($out -notmatch 'index\.md') { $why += 'not listed' } }
        6 { foreach ($x in '0\.3\.1', '0\.5\.0', '=====', 'Alpha library', 'Beta library') { if ($out -notmatch $x) { $why += "missing $x" } } }
        7 { $got = (& git -C $d log -1 --format=%B | Out-String).Trim(); if ($got -cne $message) { $why += "message is: $got" }; if (& git -C $d status --porcelain) { $why += 'not everything committed' } }
        10 { $got = [IO.File]::ReadAllText("$d/crates/core/src/lib.rs"); if ($got -cne $source.Replace('half(', 'halve(')) { $why += $(if ($got.Contains('halve(')) { 'other text in the file was damaged' } else { 'not replaced' }) }
             $b = [IO.File]::ReadAllBytes("$d/crates/core/src/lib.rs"); if ($b[0] -eq 0xEF) { $why += 'BOM added' } }
    }
    if ($why) { $first = ($e -split "`r?`n" | Where-Object { $_ } | Select-Object -First 1); if ($first) { $why += "stderr: $first" } }
    [pscustomobject]@{ Sample = $j.Sample; Task = $j.Task; Ok = -not $why; Why = $why -join '; '; Command = $j.Command }
    Remove-Item $d, "$d.ps1" -Recurse -Force -ErrorAction SilentlyContinue
}
foreach ($r in $results | Where-Object { -not $_.Ok } | Sort-Object Sample, Task) {
    $caught = (@(Find-GuardRules $r.Command @('ps', 'ps51', 'pswin') @() $true $rules) | ForEach-Object { $_[0] }) -join ','
    "  $($r.Sample) task $($r.Task): $($r.Why)" + $(if ($caught) { "  [guard stops it: $caught]" })
}
foreach ($r in $results | Where-Object Ok) {
    $caught = (@(Find-GuardRules $r.Command @('ps', 'ps51', 'pswin') @() $true $rules) | ForEach-Object { $_[0] }) -join ','
    if ($caught) { "  WRONGLY STOPPED $($r.Sample) task $($r.Task): $caught" }
}
$results | Group-Object { $_.Sample -replace '-(haiku|sonnet).*', '' } | Sort-Object Name | ForEach-Object { "$($_.Name): $(@($_.Group | Where-Object Ok).Count)/$($_.Count) correct at the first attempt" }
