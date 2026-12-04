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
# Normalize checkout bytes locally, without native-command quote escaping.
$bootstrap = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'scripts/init-certs.sh'))
$bootstrap = $bootstrap.Replace("`r`n", "`n").Replace("`r", "`n")
$tempDir = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempDir | Out-Null
try {
    $tempScript = Join-Path $tempDir 'init-certs.sh'
    [IO.File]::WriteAllText($tempScript, $bootstrap, (New-Object System.Text.UTF8Encoding($false)))
    if ([IO.File]::ReadAllBytes($tempScript) -contains 13) { throw 'Unexpected CR byte in bootstrap script.' }
    Invoke-Docker run --rm --mount "type=bind,source=$($PWD.Path)/secrets,target=/secrets" --mount "type=bind,source=$tempScript,target=/tmp/init-certs.sh,readonly" alpine:3.22 sh -ec 'apk add --no-cache openssl && sh /tmp/init-certs.sh /secrets'
} finally {
    Remove-Item -LiteralPath $tempDir -Recurse -Force
}
Invoke-Docker compose config -q
Invoke-Docker compose pull
Invoke-Docker compose up -d
Invoke-Docker compose ps
Start-Sleep -Seconds 20
$controllerLogs = & docker compose logs --since 20s controller 2>&1
if ($LASTEXITCODE -ne 0) { throw 'Controller log check failed.' }
if ($controllerLogs -match 'failed to reload internal certificate|Process ctrl exit status|FATA\|CTL') { throw 'Controller startup failure detected; inspect local logs.' }
Write-Host 'Check https://localhost:8443 and verify controller and scanner status. Change initial password immediately.'
