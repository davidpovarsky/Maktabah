$ErrorActionPreference = 'Stop'
$controller = 'C:\ProgramData\SentinelX\uploads\system-integration-fallback-review-20261130\v8-3606fd4e\fallback_roundtrip_windows_v8.py'
$expected = '3606fd4ebf0ddc8abaaa3c64fb91f33cfc12a8d0649df869389fc8b67761ce62'
if ((Get-FileHash -LiteralPath $controller -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected) {
    throw 'The reviewed diagnostic source changed'
}
& 'C:\Users\DAVID\AppData\Local\Programs\Python\Python312\python.exe' $controller
$controllerExit = $LASTEXITCODE
[Console]::Out.WriteLine(('{"launcherSchema":"otzaria.exact-python-exit/1","controllerExitCode":' + [string]$controllerExit + '}'))
exit $controllerExit
