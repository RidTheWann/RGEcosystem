# Prints a short description of the machine, the shells and the project toolchain, for an AI agent to read.
# PowerShell version of env-card.sh, for Windows without Git Bash. Works in Windows PowerShell 5.1 and PowerShell 7+.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File env-card.ps1 [-Agent claude|codex|generic] [-NoProject] [-Write FILE]
#
# -Write FILE keeps the card inside a marked block of an instruction file that the agent always loads.
# Use a personal file, not one shared through git: the card describes this machine only.
param([string]$Agent = 'generic', [switch]$NoProject, [string]$Write = '')

$here = if ($PSScriptRoot) { $PSScriptRoot } else { $env:RGECOSYSTEM_SCRIPTS }
$utf8 = New-Object System.Text.UTF8Encoding $false

function Card($name) {
    foreach ($line in [IO.File]::ReadAllLines((Join-Path $here "cards/$name.md"), $utf8)) { if ($line) { "  $line" } }
}
# A program counts as installed only when it is not a Microsoft Store shortcut (pwsh from the Store is a real one).
function Has($name) {
    $c = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    return [bool]($c -and ($name -eq 'pwsh' -or $c.Source -notmatch 'WindowsApps'))
}
function Test-Any($names) { foreach ($n in $names) { if (Test-Path -LiteralPath $n) { return $true } }; return $false }

function Get-Shells {
    $tool = if ($Agent -eq 'codex') { 'Shell tool' } else { 'PowerShell tool' }
    if (Has 'pwsh') { "${tool}: runs PowerShell 7 or later (pwsh)."; Card 'ps7' }
    else { "${tool}: runs Windows PowerShell 5.1."; Card 'ps51' }
    if ($Agent -eq 'generic') {
        $git = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($git) {
            $root = Split-Path (Split-Path $git.Source)
            if (Test-Path -LiteralPath (Join-Path $root 'bin/bash.exe')) { 'A tool that runs bash on this machine uses Git Bash on Windows.'; Card 'gitbash'; Card 'pipe' }
        }
    }
}

function Get-Project {
    $dir = if ($env:CLAUDE_PROJECT_DIR) { $env:CLAUDE_PROJECT_DIR } else { (Get-Location).Path }
    $known = 'Cargo.toml', 'package.json', 'pyproject.toml', 'go.mod', 'pom.xml', 'build.gradle', 'build.gradle.kts', 'CMakeLists.txt', 'pubspec.yaml', 'composer.json'
    while ($true) {
        if (Test-Any ($known | ForEach-Object { Join-Path $dir $_ })) { break }
        if (Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.sln', '.slnx', '.csproj' } | Select-Object -First 1) { break }
        $parent = Split-Path $dir
        if ((Test-Path -LiteralPath (Join-Path $dir '.git')) -or -not $parent) { return }
        $dir = $parent
    }
    Set-Location -LiteralPath $dir
    if (Test-Path Cargo.toml) {
        $triple = ''
        if (Has 'rustc') {
            $env:RUSTUP_AUTO_INSTALL = '0'
            $line = & rustc -vV 2>$null | Where-Object { $_ -like 'host: *' }
            if ($line) { $triple = '; host ' + "$line".Substring(6) }
        }
        "Project: Rust (Cargo.toml in $dir$triple)."; Card 'rust'
        if (Test-Any 'rust-toolchain.toml', 'rust-toolchain') { '  - The toolchain is pinned by the rust-toolchain file; leave it as it is.' }
        if (Test-Path .config/nextest.toml) { '  - Tests run with: cargo nextest run' }
    }
    if (Test-Path package.json) {
        $pm = 'npm'
        if (Test-Path pnpm-lock.yaml) { $pm = 'pnpm' }; if (Test-Path yarn.lock) { $pm = 'yarn' }; if (Test-Any 'bun.lock', 'bun.lockb') { $pm = 'bun' }
        "Project: Node (package.json). Package manager: $pm. Run scripts with: $pm run NAME"
        if ($windows) { '  - From PowerShell call npm.cmd and npx.cmd, so that script policy and -- arguments do not get in the way.' }
    }
    if (Test-Any 'pyproject.toml', 'requirements.txt') {
        $pm = "the project's virtual environment"
        if (Test-Path poetry.lock) { $pm = 'poetry run' }; if (Test-Path uv.lock) { $pm = 'uv run' }
        "Project: Python. Run things with: $pm"
        if (Test-Path .venv) { if ($windows) { '  - Interpreter: .venv\Scripts\python.exe' } else { '  - Interpreter: .venv/bin/python' } }
    }
    if (Test-Path go.mod) { 'Project: Go (go.mod). Use go build ./..., go test ./..., go run .' }
    if (Test-Path gradlew) { 'Project: Gradle. Use the wrapper: ' + $(if ($windows) { '.\gradlew.bat' } else { './gradlew' }) + ' TASK' }
    elseif (Test-Path pom.xml) { 'Project: Maven. Use ' + $(if (Test-Path mvnw) { if ($windows) { '.\mvnw.cmd' } else { './mvnw' } } else { 'mvn' }) + ' GOAL' }
    $net = Get-ChildItem -File | Where-Object { $_.Extension -in '.sln', '.slnx', '.csproj' } | Select-Object -First 1
    if ($net) { "Project: .NET ($($net.Name)). Use dotnet build, dotnet test, dotnet run" }
    if (Test-Path CMakeLists.txt) { 'Project: CMake. Use cmake -S . -B build, cmake --build build, ctest --test-dir build' }
    $tasks = 'justfile', 'Makefile', 'Taskfile.yml', 'mise.toml', '.tool-versions', '.devcontainer/devcontainer.json', 'flake.nix' | Where-Object { Test-Path $_ }
    if ($tasks) { 'Project commands and tool versions are defined in: ' + ($tasks -join ' ') }
}

function Get-EnvironmentCard {
    'Facts about this machine, detected by RGEcosystem:'
    if ($windows) {
        $build = [Environment]::OSVersion.Version.Build
        "OS: Windows $(if ($build -ge 22000) { 11 } else { 10 }) (build $build), native, $env:PROCESSOR_ARCHITECTURE"
    } else { "OS: $([Environment]::OSVersion.VersionString)" }
    Get-Shells
    $names = 'git', 'rg', 'cargo', 'node', 'python', 'py', 'uv', 'pnpm', 'bun', 'just', 'make', 'jq', 'docker', 'gh'
    'Installed: ' + (($names | Where-Object { Has $_ }) -join ' ')
    $absent = 'rg', 'jq', 'make', 'python3' | Where-Object { -not (Has $_) }
    if ($absent) { 'Not installed: ' + ($absent -join ' ') }
    if (-not $NoProject -and -not $Write) { Get-Project }
    'Full command tables for this shell: skill run-commands-for-this-os-and-shell.'
}

$windows = $PSVersionTable.PSEdition -ne 'Core' -or $IsWindows
$place = Get-Location
$card = @(Get-EnvironmentCard)
Set-Location $place
if (-not $Write) { $card; return }

$path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Write)
$null = New-Item -ItemType Directory -Force (Split-Path $path)
$kept = @(); $skip = $false
if (Test-Path -LiteralPath $path) {
    foreach ($line in [IO.File]::ReadAllLines($path, $utf8)) {
        if ($line -like '<!-- rgecosystem:start*') { $skip = $true }
        if (-not $skip) { $kept += $line }
        if ($line -like '<!-- rgecosystem:end*') { $skip = $false }
    }
}
$all = $kept + '<!-- rgecosystem:start (this machine only; refresh with env-card --write) -->' + $card + '<!-- rgecosystem:end -->'
[IO.File]::WriteAllText($path, ($all -join "`n") + "`n", $utf8)
"Environment card written to $path"
