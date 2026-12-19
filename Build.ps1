<#
.SYNOPSIS
    Unified PowerShell build entrypoint for libmcp2221a_hid (CMakePresets-based).
.EXAMPLE
    .\Build.ps1 all
    .\Build.ps1 utest -Preset msvc-x64 -Config Debug
    .\Build.ps1 all utest -Preset mingw64-release
    .\Build.ps1 list-presets
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
    [string[]]$Tasks,

    [string]$Preset = "",

    [ValidateSet("Debug", "Release", "RelWithDebInfo", "MinSizeRel", "")]
    [string]$Config = ""
)

$ErrorActionPreference = "Stop"
$RootDir = $PSScriptRoot
$ToolsDir = Join-Path $RootDir "tools"
$DescriptionFile = Join-Path $RootDir "Description.xml"
$DependenciesScript = Join-Path $ToolsDir "Dependencies.py"

function Invoke-Python {
    param([string[]]$Arguments)
    if (Get-Command python -ErrorAction SilentlyContinue) {
        & python @Arguments
    } elseif (Get-Command py -ErrorAction SilentlyContinue) {
        & py -3 @Arguments
    } elseif (Get-Command python3 -ErrorAction SilentlyContinue) {
        & python3 @Arguments
    } else {
        throw "Python 3 is required but was not found in PATH."
    }
    if ($LASTEXITCODE -ne 0) { throw "Python command failed with exit code $LASTEXITCODE" }
}

function Find-CMake {
    if (Get-Command cmake -ErrorAction SilentlyContinue) { return "cmake" }
    $candidates = @(
        "$env:ProgramFiles\CMake\bin\cmake.exe",
        "${env:ProgramFiles(x86)}\CMake\bin\cmake.exe"
    )
    foreach ($c in $candidates) {
        if ($c -and (Test-Path $c)) { return $c }
    }
    throw "CMake was not found in PATH or Program Files."
}

function Resolve-Description {
    if (-not (Test-Path $DescriptionFile) -or -not (Test-Path $DependenciesScript)) { return }
    $lines = Invoke-Python -Arguments @($DependenciesScript, "-d", $DescriptionFile, "resolve", "--shell", "powershell")
    foreach ($line in $lines) {
        if ($line -match '^\$env:([A-Za-z0-9_]+)\s*=\s*''(.*)''$') {
            $name = $Matches[1]
            $val = $Matches[2].Replace("''", "'")
            Set-Item -Path "Env:$name" -Value $val
        }
    }
    Write-Host "[INFO] Description resolve: BUILD_TARGET=$($env:BUILD_TARGET) VARIANT_ID=$($env:VARIANT_ID) ENV=$($env:VARIANT_ENV) ENV_VERSION=$($env:ENV_VERSION)"
}

function Get-EffectiveConfig {
    if ($Config) { return $Config }
    if ($env:BUILD_CONFIG) { return $env:BUILD_CONFIG }
    return "Release"
}

function Get-MsvcConfigurePreset {
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    if (Test-Path $vswhere) {
        $ver = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationVersion 2>$null
        if ($ver -match '^18\.') {
            $cmake = Find-CMake
            $helpText = (& $cmake --help 2>$null) -join "`n"
            if ($helpText -match 'Visual Studio 18 2026') {
                return "msvc2026-x64"
            }
        }
    }
    return "msvc-x64"
}

function Resolve-Presets {
    param([string]$Cfg)
    if ($Preset) {
        if ($Preset -like "mingw64*") {
            $msys = if ($env:MSYS2_ROOT) { $env:MSYS2_ROOT } else { "C:\msys64" }
            $ucrtBin = Join-Path $msys "ucrt64\bin"
            if (Test-Path $ucrtBin) { $env:PATH = "$ucrtBin;$env:PATH" }
        }
        $cfgPreset = $Preset
        $buildPreset = $Preset
        $testPreset = $Preset
        if ($Preset -in @("msvc-x64", "msvc2026-x64")) {
            $suffix = if ($Cfg -eq "Debug") { "debug" } else { "release" }
            $buildPreset = "$Preset-$suffix"
            $testPreset = "$Preset-$suffix"
        }
        return @{ Configure = $cfgPreset; Build = $buildPreset; Test = $testPreset }
    }

    $target = $env:BUILD_TARGET
    if (-not $target) {
        $target = "msvc-latest-x86_64"
        $env:BUILD_TARGET = $target
    }

    if ($target -eq "mingw64") {
        $msys = if ($env:MSYS2_ROOT) { $env:MSYS2_ROOT } else { "C:\msys64" }
        $ucrtBin = Join-Path $msys "ucrt64\bin"
        if (Test-Path $ucrtBin) { $env:PATH = "$ucrtBin;$env:PATH" }
        $p = if ($Cfg -eq "Debug") { "mingw64-debug" } else { "mingw64-release" }
        return @{ Configure = $p; Build = $p; Test = $p }
    }

    if ($target -like "msvc*") {
        $cfgPreset = Get-MsvcConfigurePreset
        $suffix = if ($Cfg -eq "Debug") { "debug" } else { "release" }
        return @{ Configure = $cfgPreset; Build = "$cfgPreset-$suffix"; Test = "$cfgPreset-$suffix" }
    }

    throw "Unsupported BUILD_TARGET '$target' for Windows. Pass -Preset explicitly."
}

function Get-PresetBinaryDir {
    param([string]$ConfigurePreset)
    if ($ConfigurePreset -eq "linux-gcc-coverage") { return (Join-Path $RootDir "build-cov") }
    if ($ConfigurePreset -eq "linux-gcc-perf") { return (Join-Path $RootDir "build-perf") }
    return (Join-Path $RootDir "build\$ConfigurePreset")
}

function Invoke-Fetch {
    Resolve-Description
    if ((Test-Path $DescriptionFile) -and (Test-Path $DependenciesScript)) {
        Invoke-Python -Arguments @($DependenciesScript, "-d", $DescriptionFile, "fetch")
    }
}

function Invoke-Gen {
    Resolve-Description
    $cfg = Get-EffectiveConfig
    $presets = Resolve-Presets -Cfg $cfg
    $cmake = Find-CMake
    $binDir = Get-PresetBinaryDir -ConfigurePreset $presets.Configure

    $distDir = Join-Path $RootDir "dist"
    if (-not (Test-Path $distDir)) { New-Item -ItemType Directory -Path $distDir | Out-Null }

    Write-Host "[INFO] Configure preset: $($presets.Configure) (Config: $cfg)"
    & $cmake --preset $presets.Configure
    if ($LASTEXITCODE -ne 0) { throw "CMake configure failed ($LASTEXITCODE)" }

    Write-Host "[INFO] Build preset: $($presets.Build)"
    & $cmake --build --preset $presets.Build --target libmcp2221a_hid --parallel
    if ($LASTEXITCODE -ne 0) { throw "CMake build failed ($LASTEXITCODE)" }

    Write-Host "[INFO] Install from: $binDir"
    & $cmake --install $binDir --config $cfg
    if ($LASTEXITCODE -ne 0) { throw "CMake install failed ($LASTEXITCODE)" }
}

function Invoke-UTest {
    Resolve-Description
    $cfg = Get-EffectiveConfig
    $presets = Resolve-Presets -Cfg $cfg
    $cmake = Find-CMake
    $binDir = Get-PresetBinaryDir -ConfigurePreset $presets.Configure

    if (-not (Test-Path (Join-Path $binDir "CMakeCache.txt"))) {
        Invoke-Gen
    } else {
        & $cmake --build --preset $presets.Build --target libmcp2221a_hid_utests --parallel
        if ($LASTEXITCODE -ne 0) { throw "Building libmcp2221a_hid_utests failed ($LASTEXITCODE)" }
    }

    if ($env:BUILD_TARGET -like "msvc*") {
        $env:PATH = "$(Join-Path $RootDir "dist\$($env:BUILD_TARGET)");$env:PATH"
    }

    $logFile = Join-Path $binDir "libmcp2221a_hid_utests.log"
    Push-Location $RootDir
    try {
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        & ctest --preset $presets.Test --verbose 2>&1 | Tee-Object -FilePath $logFile
        $testExit = $LASTEXITCODE
        $ErrorActionPreference = $prevEap
    } finally {
        Pop-Location
    }

    $targetName = if ($env:BUILD_TARGET) { $env:BUILD_TARGET } else { $presets.Configure }
    Invoke-Python -Arguments @(
        (Join-Path $ToolsDir "UTestSummary.py"),
        "--log", $logFile,
        "--target", $targetName,
        "--artifact-name", "libmcp2221a_hid-$targetName-utest",
        "--exit-code", "$testExit"
    )
    if ($testExit -ne 0) { throw "Unit tests failed with exit code $testExit" }
}

function Invoke-Check {
    Resolve-Description
    if ((Test-Path $DescriptionFile) -and (Test-Path $DependenciesScript)) {
        Invoke-Python -Arguments @($DependenciesScript, "-d", $DescriptionFile, "check")
    }

    $cfg = Get-EffectiveConfig
    $presets = Resolve-Presets -Cfg $cfg
    $cmake = Find-CMake
    $binDir = Get-PresetBinaryDir -ConfigurePreset $presets.Configure
    if (-not (Test-Path (Join-Path $binDir "CMakeCache.txt"))) {
        & $cmake --preset $presets.Configure
        if ($LASTEXITCODE -ne 0) { throw "CMake configure failed ($LASTEXITCODE)" }
    }

    $cppcheckDir = Join-Path $RootDir "build-check\cppcheck"
    $distDir = Join-Path $RootDir "dist"
    New-Item -ItemType Directory -Force -Path $cppcheckDir, $distDir | Out-Null

    $cppcheck = (Get-Command cppcheck -ErrorAction SilentlyContinue).Source
    if (-not $cppcheck) {
        foreach ($p in @("$env:ProgramFiles\Cppcheck\cppcheck.exe", "${env:ProgramFiles(x86)}\Cppcheck\cppcheck.exe", "$env:ProgramData\chocolatey\bin\cppcheck.exe")) {
            if ($p -and (Test-Path $p)) { $cppcheck = $p; break }
        }
    }
    if (-not $cppcheck) { throw "cppcheck.exe not found in PATH, Program Files or Chocolatey." }

    $msys = if ($env:MSYS2_ROOT) { $env:MSYS2_ROOT } else { "C:\msys64" }
    $choco = if ($env:ChocolateyInstall) { $env:ChocolateyInstall } else { "C:\ProgramData\chocolatey" }
    $cppcheckBinDir = Split-Path -Parent $cppcheck
    $cfgCandidates = @(
        (Join-Path $choco "lib\cppcheck\tools\cfg"),
        (Join-Path $cppcheckBinDir "cfg"),
        "$env:ProgramFiles\Cppcheck\cfg",
        "${env:ProgramFiles(x86)}\Cppcheck\cfg",
        (Join-Path $msys "ucrt64\share\Cppcheck\cfg")
    )
    $cppcheckCfgDir = $cfgCandidates | Where-Object { $_ -and (Test-Path (Join-Path $_ "std.cfg")) } | Select-Object -First 1
    if (-not $cppcheckCfgDir -and (Test-Path (Join-Path $choco "lib\cppcheck"))) {
        $foundStd = Get-ChildItem -Path (Join-Path $choco "lib\cppcheck") -Filter "std.cfg" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($foundStd) { $cppcheckCfgDir = $foundStd.DirectoryName }
    }

    $cppcheckArgs = @("-j$env:NUMBER_OF_PROCESSORS", "--cppcheck-build-dir=$cppcheckDir")
    if ($presets.Configure -like "mingw64*") {
        $ccJson = Join-Path $binDir "compile_commands.json"
        if (-not (Test-Path $ccJson)) { throw "compile_commands.json not found in $binDir" }
        $cppcheckArgs += "--project=$ccJson"
        if ($cppcheckCfgDir) {
            $cppcheckArgs += @(
                "--library=$(Join-Path $cppcheckCfgDir 'std.cfg')",
                "--library=$(Join-Path $cppcheckCfgDir 'boost.cfg')"
            )
        } else {
            $cppcheckArgs += "--library=boost"
        }
    } else {
        $vcxproj = Join-Path $binDir "libmcp2221a_hid.vcxproj"
        $cppcheckArgs += @("--project=$vcxproj", "--project-configuration=$cfg|x64")
        if ($cppcheckCfgDir) {
            $cppcheckArgs += @(
                "--library=$(Join-Path $cppcheckCfgDir 'std.cfg')",
                "--library=$(Join-Path $cppcheckCfgDir 'windows.cfg')",
                "--library=$(Join-Path $cppcheckCfgDir 'boost.cfg')"
            )
        } else {
            $cppcheckArgs += @("--library=windows", "--library=boost")
        }
    }

    $xmlOut = Join-Path $distDir "cppcheck-result.xml"
    $cppcheckArgs += @(
        "-i$(Join-Path $RootDir 'lib')", "--suppress=*:*lib/*",
        "-i*_linux*", "--suppress=*:*_linux*/*",
        "--enable=all", "--suppress=missingIncludeSystem", "--inconclusive", "--inline-suppr",
        "--xml", "--xml-version=2"
    )
    & $cppcheck @cppcheckArgs 2> $xmlOut
    if ($LASTEXITCODE -ne 0) { throw "cppcheck failed ($LASTEXITCODE)" }

    $summaryScript = Join-Path $ToolsDir "CppcheckSummary.py"
    if (Test-Path $summaryScript) {
        $targetName = if ($env:BUILD_TARGET) { $env:BUILD_TARGET } else { $presets.Configure }
        Invoke-Python -Arguments @(
            $summaryScript,
            "--xml", $xmlOut,
            "--root", $RootDir,
            "--artifact-name", "libmcp2221a_hid-$targetName-cppcheck"
        )
    }
}

function Invoke-Doc {
    $msys = if ($env:MSYS2_ROOT) { $env:MSYS2_ROOT } else { "C:\msys64" }
    foreach ($dotDir in @((Join-Path $msys "ucrt64\bin"), "$env:ProgramFiles\Graphviz\bin", "${env:ProgramFiles(x86)}\Graphviz\bin")) {
        if ($dotDir -and (Test-Path (Join-Path $dotDir "dot.exe"))) { $env:PATH = "$dotDir;$env:PATH" }
    }
    if (-not (Get-Command doxygen -ErrorAction SilentlyContinue)) { throw "doxygen not found in PATH." }
    if (-not (Get-Command dot -ErrorAction SilentlyContinue)) { throw "Graphviz dot.exe not found in PATH." }

    Push-Location $RootDir
    try {
        & doxygen Doxyfile
        if ($LASTEXITCODE -ne 0) { throw "Doxygen failed ($LASTEXITCODE)" }
    } finally {
        Pop-Location
    }
}

function Invoke-Clean {
    Resolve-Description
    if ((Test-Path $DescriptionFile) -and (Test-Path $DependenciesScript)) {
        Invoke-Python -Arguments @($DependenciesScript, "-d", $DescriptionFile, "clean")
    }
    foreach ($dir in @("build", "build-cov", "build-check", "build-perf", "dist")) {
        $full = Join-Path $RootDir $dir
        if (Test-Path $full) {
            Write-Host "Deleting $full"
            Remove-Item -Recurse -Force $full
        }
    }
}

# --- Entrypoint ---
$pause = $false
if (-not $Tasks -or $Tasks.Count -eq 0) {
    $pause = $true
    Write-Host "--------------------"
    Write-Host "-> Select service <-"
    Write-Host "--------------------"
    Write-Host "[ ] - all          (fetch + gen)"
    Write-Host "[1] - fetch        (retrieve all dependencies)"
    Write-Host "[2] - gen          (configure + build + install via CMakePresets)"
    Write-Host "[3] - check        (run cppcheck)"
    Write-Host "[4] - doc          (generate Doxygen documentation)"
    Write-Host "[5] - utest        (build and run unit tests via ctest)"
    Write-Host "[6] - list-presets (show available CMake presets)"
    Write-Host "[9] - clean"
    Write-Host "[0] - Quit"
    $choice = Read-Host "Enter your choice"
    $Tasks = switch ($choice) {
        "0" { exit 0 }
        "1" { @("fetch") }
        "2" { @("gen") }
        "3" { @("check") }
        "4" { @("doc") }
        "5" { @("utest") }
        "6" { @("list-presets") }
        "9" { @("clean") }
        ""  { @("all") }
        default { throw "Invalid choice: $choice" }
    }
}

foreach ($t in $Tasks) {
    switch ($t.ToLowerInvariant()) {
        "all"          { Invoke-Fetch; Invoke-Gen }
        "fetch"        { Invoke-Fetch }
        "gen"          { Invoke-Gen }
        "utest"        { Invoke-UTest }
        "check"        { Invoke-Check }
        "doc"          { Invoke-Doc }
        "clean"        { Invoke-Clean }
        "list-presets" { & (Find-CMake) --list-presets=all }
        default        { throw "Unknown task '$t'. Valid: all, fetch, gen, utest, check, doc, clean, list-presets." }
    }
}

if ($pause) { Read-Host "Press Enter to continue" | Out-Null }
