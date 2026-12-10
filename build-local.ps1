param(
    [switch]$PrepareOnly,
    [switch]$Run,
    [switch]$ShortcutOnly,
    [switch]$Fast,
    [switch]$Full
)

$ErrorActionPreference = 'Stop'
# Check exit codes explicitly, including tools that write progress to stderr.
$PSNativeCommandUseErrorActionPreference = $false
Set-Location (Join-Path $PSScriptRoot 'deskmint')

$toolDirs = @(
    'E:\data\tools\flutter\bin',
    (Join-Path $env:USERPROFILE '.cargo\bin'),
    'E:\data\tools\rust-bridge-tools\bin'
) | Where-Object { Test-Path -LiteralPath $_ }
$env:PATH = ($toolDirs -join ';') + ';' + $env:PATH
if (!$env:PUB_CACHE -and (Test-Path 'E:\data\tools\pub-cache')) {
    $env:PUB_CACHE = 'E:\data\tools\pub-cache'
}

function Invoke-Checked {
    param([string]$Command, [string[]]$Arguments)
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command failed (exit $LASTEXITCODE)." }
}

function Test-InputsNewer {
    param([string[]]$Paths, [string]$OutputFile)
    if (!(Test-Path -LiteralPath $OutputFile -PathType Leaf)) { return $true }
    $outTime = (Get-Item -LiteralPath $OutputFile).LastWriteTimeUtc
    foreach ($p in $Paths) {
        if (!(Test-Path -LiteralPath $p)) { continue }
        $items = if (Test-Path -LiteralPath $p -PathType Container) {
            Get-ChildItem -LiteralPath $p -Recurse -File
        } else {
            @(Get-Item -LiteralPath $p)
        }
        foreach ($item in $items) {
            if ($item.LastWriteTimeUtc -gt $outTime) { return $true }
        }
    }
    return $false
}

function Update-DesktopShortcut {
    param([string]$ReleasePath)

    $exe = Join-Path $ReleasePath 'deskmint.exe'
    if (!(Test-Path -LiteralPath $exe -PathType Leaf)) {
        throw "DeskMint executable missing: $exe"
    }
    $desktop = [Environment]::GetFolderPath('DesktopDirectory')
    if (!$desktop -or !(Test-Path -LiteralPath $desktop -PathType Container)) {
        throw 'Could not locate the current Windows desktop.'
    }
    $path = Join-Path $desktop 'DeskMint.lnk'
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($path)
    $shortcut.TargetPath = $exe
    $shortcut.WorkingDirectory = $ReleasePath
    $shortcut.Arguments = ''
    $shortcut.IconLocation = "$exe,0"
    $shortcut.Description = 'Open the latest local DeskMint build'
    $shortcut.Save()
    Write-Output "Desktop shortcut: $path"
}

if ($ShortcutOnly) {
    Update-DesktopShortcut (Resolve-Path 'build/windows/x64/runner/Release').Path
    return
}

if (!(Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw 'Flutter is missing. Add the Flutter SDK bin directory to PATH.'
}

if (!$PrepareOnly) {
    if (!(Get-Command cl.exe -ErrorAction SilentlyContinue)) {
        $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
        if (!(Test-Path -LiteralPath $vswhere)) { throw 'Visual Studio Installer is missing.' }
        $vsPath = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 Microsoft.VisualStudio.Component.VC.CMake.Project Microsoft.VisualStudio.Component.Windows11SDK.26100 -property installationPath
        if (!$vsPath) {
            throw 'Install Visual Studio Desktop development with C++, MSVC x64/x86 tools, CMake and Windows 11 SDK 26100, then rerun this script.'
        }
        Import-Module (Join-Path $vsPath 'Common7\Tools\Microsoft.VisualStudio.DevShell.dll')
        Enter-VsDevShell -VsInstallPath $vsPath -SkipAutomaticLocation -DevCmdArguments '-arch=x64 -host_arch=x64'
    }
    foreach ($tool in @('cargo', 'rustup', 'cargo-expand', 'flutter_rust_bridge_codegen', 'cl.exe')) {
        if (!(Get-Command $tool -ErrorAction SilentlyContinue)) { throw "Missing build tool: $tool" }
    }
    $env:RUSTUP_TOOLCHAIN = 'stable-x86_64-pc-windows-msvc'
    $env:CARGO_BUILD_TARGET = 'x86_64-pc-windows-msvc'
}

if (!(Test-Path 'windows/runner/CMakeLists.txt')) {
    Invoke-Checked flutter @('create', '--no-pub', '--platforms=windows', '.')
    # flutter create produces a Material counter test, while this app uses widgets.
    $counterTest = 'test/widget_test.dart'
    if ((Test-Path $counterTest) -and (Get-Content $counterTest -Raw) -match 'Counter increments smoke test') {
        Remove-Item -LiteralPath $counterTest
    }
}
Copy-Item -LiteralPath 'assets/deskmint_icon.ico' -Destination 'windows/runner/resources/app_icon.ico' -Force

$runnerPath = 'windows/runner/CMakeLists.txt'
$runner = Get-Content $runnerPath -Raw
if (!$runner.Contains('/MANIFESTUAC:')) {
    Add-Content -LiteralPath $runnerPath -Value @'

# Keep Explorer drag-and-drop available at the caller's privilege level.
if(MSVC)
  target_link_options(${BINARY_NAME} PRIVATE "/MANIFESTUAC:level='asInvoker'")
endif()
'@
}

$cmakePath = 'windows/CMakeLists.txt'
$cmake = Get-Content $cmakePath -Raw
if (!$cmake.Contains('set(DESKMINT_NATIVE_DLL ')) {
    $anchor = 'set(INSTALL_BUNDLE_LIB_DIR "${CMAKE_INSTALL_PREFIX}")'
    if (!$cmake.Contains($anchor)) { throw 'Unexpected Flutter CMake template; inspect DLL packaging configuration.' }
    $nativeInstall = @'


# Install the Rust bridge beside the executable for both flutter run and release.
set(DESKMINT_NATIVE_DLL "${CMAKE_CURRENT_SOURCE_DIR}/../rust/target/x86_64-pc-windows-msvc/release/deskmint_native.dll")
if(NOT EXISTS "${DESKMINT_NATIVE_DLL}")
  message(FATAL_ERROR "Build the Rust bridge first: cargo build --manifest-path rust/Cargo.toml --release --target x86_64-pc-windows-msvc")
endif()
install(FILES "${DESKMINT_NATIVE_DLL}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
'@
    Set-Content -LiteralPath $cmakePath -Value $cmake.Replace($anchor, $anchor + $nativeInstall) -Encoding UTF8
}

$needPubGet = $Full -or (Test-InputsNewer @('pubspec.yaml', 'pubspec.lock') '.dart_tool/package_config.json')
if ($needPubGet) {
    Invoke-Checked flutter @('pub', 'get')
}
if ($PrepareOnly) {
    Write-Output 'Windows runner and Dart dependencies are prepared; native compilation has not run.'
    return
}

$targetStd = Join-Path $env:USERPROFILE '.rustup\toolchains\stable-x86_64-pc-windows-msvc\lib\rustlib\x86_64-pc-windows-msvc'
if ($Full -or !(Test-Path -LiteralPath $targetStd)) {
    Invoke-Checked rustup @('target', 'add', 'x86_64-pc-windows-msvc')
}

$frbOutput = 'lib/src/rust/frb_generated.dart'
if ($Full -or (Test-InputsNewer @('rust/src', 'rust/Cargo.toml') $frbOutput)) {
    $codegenVersion = & flutter_rust_bridge_codegen --version
    if ($LASTEXITCODE -ne 0 -or $codegenVersion -notmatch '\b2\.11\.1\b') {
        throw 'flutter_rust_bridge_codegen 2.11.1 is required.'
    }
    Invoke-Checked flutter_rust_bridge_codegen @('generate')
}

$cargoHome = if ($env:CARGO_HOME) { $env:CARGO_HOME } else { Join-Path $env:USERPROFILE '.cargo' }
$rustBuildFlags = @(
    "--remap-path-prefix=$($PWD.Path)=/src/deskmint",
    "--remap-path-prefix=$PSScriptRoot=/src",
    "--remap-path-prefix=$cargoHome=/.cargo",
    "--remap-path-prefix=$env:USERPROFILE=/user"
)
$env:CARGO_ENCODED_RUSTFLAGS = $rustBuildFlags -join [char]31
$cargoArgs = @('build', '--manifest-path', 'rust/Cargo.toml', '--release', '--target', 'x86_64-pc-windows-msvc')
Invoke-Checked cargo $cargoArgs

if (!$Fast) {
    Invoke-Checked flutter @('analyze', '--no-pub')
    Invoke-Checked flutter @('test')
}
$flutterArgs = @('build', 'windows', '--release', '--no-pub')
Invoke-Checked flutter $flutterArgs
$release = (Resolve-Path 'build/windows/x64/runner/Release').Path
if (!(Test-Path (Join-Path $release 'deskmint_native.dll'))) { throw 'Native DLL missing from release bundle.' }
# The SDK still injects these stock effects with Material disabled.
foreach ($name in @('ink_sparkle.frag', 'stretch_effect.frag')) {
    $effect = Join-Path $release "data/flutter_assets/shaders/$name"
    if (Test-Path -LiteralPath $effect -PathType Leaf) {
        Remove-Item -LiteralPath $effect
    }
}
Write-Output "Built DeskMint: $release"
Update-DesktopShortcut $release
if ($Run) {
    # The visible application is intentional when -Run is requested.
    Start-Process -FilePath (Join-Path $release 'deskmint.exe') -WorkingDirectory $release
}
