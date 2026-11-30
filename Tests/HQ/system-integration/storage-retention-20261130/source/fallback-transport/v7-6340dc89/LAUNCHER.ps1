$ErrorActionPreference = 'Stop'
$controller = 'C:\ProgramData\SentinelX\uploads\system-integration-fallback-review-20261130\v7-6340dc89\fallback_roundtrip_windows_v7.py'
$expected = '6340dc89f444314f2c3e55bede6f14ab00ab1ae078cbdb6dc1565f2bc7ce1f42'
if ((Get-FileHash -LiteralPath $controller -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected) {
    throw 'The reviewed diagnostic source changed'
}
& 'C:\Users\DAVID\AppData\Local\Programs\Python\Python312\python.exe' $controller
$controllerExit = $LASTEXITCODE
[Console]::Out.WriteLine(('{"launcherSchema":"otzaria.exact-python-exit/1","controllerExitCode":' + [string]$controllerExit + '}'))
exit $controllerExit
