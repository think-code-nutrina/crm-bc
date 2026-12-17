# Compiles both extensions inside a Business Central container, with that container's own AL compiler
# (C:\Run\ALLanguage.vsix) and Microsoft's symbol packages from its own file system. No sign-in to
# the service is needed, which is why this is used rather than BcContainerHelper's
# Compile-AppInBcContainer: that one downloads symbols from the development endpoint as a user.
#
# From this repository's root, on the machine that runs the container (the Magic CRM repository's
# docs/erp-bc-container.md, step 9):
#   docker exec bctest powershell -NoProfile -Command "Remove-Item C:\magiccrm\app -Recurse -Force -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force C:\magiccrm | Out-Null"
#   docker cp . bctest:C:\magiccrm\app
#   docker exec bctest powershell -NoProfile -ExecutionPolicy Bypass -File C:\magiccrm\app\compile.ps1
# The .app files are C:\magiccrm\out\MagicCRMSync.app (push) and MagicCRMApi.app (pull) inside the
# container. Each build is assembled from src\core and its own folder, as compile.sh does it.
#
# Rejected: running scripts/policy.mjs and scripts/contract.mjs here - the container has no Node.js.
# Run them, or compile.sh, on the machine first.
$ErrorActionPreference = 'Stop'
$work = 'C:\magiccrm'
$alc = Join-Path $work 'alc'
if (-not (Test-Path (Join-Path $alc 'extension'))) {
    New-Item -ItemType Directory -Force $alc | Out-Null
    Copy-Item C:\Run\ALLanguage.vsix (Join-Path $work 'al.zip')
    Expand-Archive (Join-Path $work 'al.zip') -DestinationPath $alc -Force
}

# The platform's System.app, and the four Microsoft apps "application" in app.json depends on.
$cache = Join-Path $work 'symbols'
New-Item -ItemType Directory -Force $cache | Out-Null
$system = Get-ChildItem 'C:\Program Files\Microsoft Dynamics NAV' -Recurse -Filter System.app |
    Where-Object { $_.DirectoryName -like '*AL Development Environment' } | Select-Object -First 1
Copy-Item $system.FullName $cache -Force
foreach ($p in 'C:\Applications\Application\Source\Microsoft_Application.app',
               'C:\Applications\BaseApp\Source\Microsoft_Base Application.app',
               'C:\Applications\BusinessFoundation\Source\Microsoft_Business Foundation.app',
               'C:\Applications\System Application\Source\Microsoft_System Application.app') {
    Copy-Item $p $cache -Force
}

$exe = Get-ChildItem (Join-Path $alc 'extension\bin') -Recurse -Filter alc.exe |
    Where-Object { $_.DirectoryName -match 'win32' } | Select-Object -First 1
if (-not $exe) { $exe = Get-ChildItem (Join-Path $alc 'extension\bin') -Recurse -Filter alc.exe | Select-Object -First 1 }
$out = Join-Path $work 'out'
New-Item -ItemType Directory -Force $out | Out-Null
foreach ($b in @(@{ Name = 'push'; App = 'MagicCRMSync.app' }, @{ Name = 'api'; App = 'MagicCRMApi.app' })) {
    $dir = Join-Path $work ('build\' + $b.Name)
    Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force (Join-Path $dir 'src') | Out-Null
    Copy-Item (Join-Path $work ('app\' + $b.Name + '\app.json')) $dir
    Copy-Item (Join-Path $work 'app\src\core') (Join-Path $dir 'src\core') -Recurse
    Copy-Item (Join-Path $work ('app\src\' + $b.Name)) (Join-Path $dir ('src\' + $b.Name)) -Recurse
    & $exe.FullName /project:"$dir" /packagecachepath:"$cache" /out:"$out\$($b.App)"
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
exit 0
