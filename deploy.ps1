$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
function Invoke-Docker {
    & docker @args
    if ($LASTEXITCODE -ne 0) { throw "Docker command failed: $LASTEXITCODE" }
}
Invoke-Docker info --format '{{.OSType}}/{{.Architecture}}'
if ((& docker info --format '{{.OSType}}') -ne 'linux') { throw 'Linux containers required.' }
if (!(Test-Path .env)) { Copy-Item .env.example .env }
if (!(Test-Path secrets)) { New-Item -ItemType Directory secrets | Out-Null }
if (!(Test-Path secrets/store_passphrase)) {
    $existing = & docker volume ls -q --filter name=neuvector_nv-state
    if ($LASTEXITCODE -ne 0) { throw 'Volume check failed.' }
    if ($existing) { throw 'Existing state volume without passphrase. Restore the original key.' }
    $bytes = New-Object byte[] 48
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
    [IO.File]::WriteAllText((Join-Path $PWD 'secrets/store_passphrase'), [Convert]::ToBase64String($bytes))
}
Invoke-Docker run --rm --mount "type=bind,source=$($PWD.Path)/secrets,target=/secrets" --mount "type=bind,source=$($PWD.Path)/scripts,target=/scripts,readonly" alpine:3.22 sh -ec 'apk add --no-cache openssl && tr -d "\r" < /scripts/init-certs.sh > /tmp/init-certs.sh && sh /tmp/init-certs.sh /secrets'
Invoke-Docker compose config -q
Invoke-Docker compose pull
Invoke-Docker compose up -d
Invoke-Docker compose ps
Start-Sleep -Seconds 20
$controllerLogs = & docker compose logs --since 20s controller 2>&1
if ($LASTEXITCODE -ne 0) { throw 'Controller log check failed.' }
if ($controllerLogs -match 'failed to reload internal certificate|Process ctrl exit status|FATA\|CTL') { throw 'Controller startup failure detected; inspect local logs.' }
Write-Host 'Check https://localhost:8443 and verify controller and scanner status. Change initial password immediately.'
