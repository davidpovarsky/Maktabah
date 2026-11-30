$ErrorActionPreference = 'Stop'
$controller = 'C:\ProgramData\SentinelX\uploads\system-integration-fallback-review-20261130\v6-06cda5bf\fallback_diagnostic_windows_v6.py'
$expected = '06cda5bfb384040193f9c87af99c59508b07c7b6435022609265b5828984dd34'
if ((Get-FileHash -LiteralPath $controller -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected) {
    throw 'The reviewed diagnostic source changed'
}
& 'C:\Users\DAVID\AppData\Local\Programs\Python\Python312\python.exe' $controller
$controllerExit = $LASTEXITCODE
[Console]::Out.WriteLine(('{"launcherSchema":"otzaria.exact-python-exit/1","controllerExitCode":' + [string]$controllerExit + '}'))
exit $controllerExit
