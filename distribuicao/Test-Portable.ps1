param([Parameter(Mandatory)][string]$Root,[Parameter(Mandatory)][string]$SourceSha)
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path -LiteralPath $Root).Path
if (Test-Path -LiteralPath (Join-Path $Root '.git')) { throw 'Git checkout is not a portable package.' }
$manifest = Get-Content -Raw -LiteralPath (Join-Path $Root 'versao.json') | ConvertFrom-Json
. (Join-Path $Root 'compartilhado/apresentacao/versao.ps1')
if ($manifest.sourceCommit -cne $SourceSha -or $manifest.tag -cne 'v0.0.1' -or
    (Get-BcVersionLabel) -cne $manifest.tag -or $manifest.version -cne '0.0.1') { throw 'Version or source mismatch' }
$listed = @(Get-Content -LiteralPath (Join-Path $Root 'manifesto.sha256'))
$prefix = $Root.TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
$actual = @(Get-ChildItem -LiteralPath $Root -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($prefix.Length).Replace([char]92,[char]47) } |
    Where-Object { $_ -cne 'manifesto.sha256' })
$manifestPaths = @(foreach ($line in $listed) {
    if ($line -cnotmatch '^([0-9a-f]{64})  ([A-Za-z0-9_./-]+)$') { throw 'Invalid file manifest' }
    $expected = $Matches[1]
    $relative = $Matches[2]
    if ($relative -cnotin $actual -or (Get-FileHash -LiteralPath (Join-Path $Root $relative)).Hash -ine $expected) {
        throw "Manifest mismatch: $relative"
    }
    $relative
})
if (($manifestPaths | Sort-Object -Unique).Count -ne $actual.Count -or $manifestPaths.Count -ne $actual.Count) { throw 'File inventory mismatch' }
$cmdOutput = & (Join-Path $Root 'iniciar.cmd') -ListOnly | Out-String
if ($LASTEXITCODE -ne 0 -or $cmdOutput -notmatch 'comparador-repositorios' -or $cmdOutput -notmatch 'verificador-mock') {
    throw 'iniciar.cmd failed to list the tools'
}
$catalog = @(& (Join-Path $Root 'menu-ferramentas.ps1') -ListOnly)
foreach ($id in @('portal','comparador-repositorios','verificador-mock')) {
    if (@($catalog | Where-Object { $_.Id -eq $id }).Count -ne 1) { throw "Missing launcher: $id" }
}
foreach ($f in Get-ChildItem -LiteralPath $Root -Recurse -File | Where-Object { $_.Extension -in @('.ps1','.psd1') }) {
    $tokens = $null; $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName,[ref]$tokens,[ref]$errors)
    if ($errors.Count -gt 0) { throw "Parse failure: $($f.FullName): $errors" }
}
$work = Join-Path ([IO.Path]::GetTempPath()) ('bc-package-smoke-' + [guid]::NewGuid().ToString('N'))
$cfg = Join-Path $Root 'configuracoes/ambientes.psd1'
$reports = Join-Path $Root 'ferramentas/verificador-mock/runtime/relatorios'
if ((Test-Path -LiteralPath $cfg) -or (Test-Path -LiteralPath $reports)) { throw 'Unexpected local state in package.' }
New-Item -ItemType Directory -Path $work | Out-Null
try {
    $new = Join-Path $work 'instalacao nova'
    Copy-Item -LiteralPath $Root -Destination $new -Recurse
    $a = Join-Path $work 'a'; $b = Join-Path $work 'b'; $defs = Join-Path $work 'defs'; $resources = Join-Path $work 'resources'
    New-Item -ItemType Directory -Path $a,$b,$defs,$resources | Out-Null
    [IO.File]::WriteAllText((Join-Path $a 'sample.txt'),'left')
    [IO.File]::WriteAllText((Join-Path $b 'sample.txt'),'right')
    $runtime = Join-Path $Root 'ferramentas/comparador-repositorios/runtime'
    & (Join-Path $runtime 'initialize-comparator.ps1') | Out-Null
    $r = & (Join-Path $runtime 'comparar-repositorios.ps1') -A $a -B $b -NoProgress
    if ($r.code -ne 0 -or @($r.rows).Count -ne 1) { throw "Comparison failed: $($r.diagnostic)" }
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::Open((Join-Path $defs 'Synthetic.zip'),[IO.Compression.ZipArchiveMode]::Create)
    try {
        $entry = $zip.CreateEntry('Definition_fixture.xml')
        $writer = New-Object IO.StreamWriter($entry.Open(),[Text.Encoding]::UTF8)
        try { $writer.Write('<Product name="SyntheticMock" modelType="api"><ProductPolicyAttribute name="Mock"><InputType>HiddenField</InputType><DefaultValue>ALL</DefaultValue></ProductPolicyAttribute><ProductPolicyAttribute name="HealthMock" type="RESTEndpoint"><ProductBackendInfo name="Skye.restEndpoint.servicePath"><Info>/health/mock</Info></ProductBackendInfo></ProductPolicyAttribute></Product>') } finally { $writer.Dispose() }
    } finally { $zip.Dispose() }
    $escapedDefs = $defs.Replace("'","''"); $escapedResources = $resources.Replace("'","''")
    $configText = "@{ environments = @{ SYNTH = @{ definitions = @('$escapedDefs'); resources = @('$escapedResources') } } }"
    [IO.File]::WriteAllText($cfg,$configText,[Text.Encoding]::UTF8)
    $exe = (Get-Process -Id $PID).Path
    & $exe -NoProfile -File (Join-Path $Root 'ferramentas/verificador-mock/runtime/verificar-mock.ps1') -Environment SYNTH -Scope Ambos -NoOpen
    if ($LASTEXITCODE -ne 0) { throw "Mock audit failed: $LASTEXITCODE" }
    $html = @(Get-ChildItem -LiteralPath $reports -Recurse -File -Filter '*.html')
    if ($html.Count -ne 1) { throw "Expected one audit report; observed $($html.Count)" }
    $report = Get-Content -Raw -LiteralPath $html[0].FullName
    if ($report -notmatch 'v0\.0\.1') { throw 'Report version missing' }
    $old = Join-Path $work 'instalacao anterior'
    [void][IO.Directory]::CreateDirectory($old)
    foreach ($relative in @('configuracoes/ambientes.psd1',
            'ferramentas/verificador-mock/runtime/config.psd1',
            'ferramentas/comparador-repositorios/runtime/config.psd1')) {
        if ($relative -cin $actual) { throw "Local configuration packaged: $relative" }
        $original = Join-Path $old $relative
        $destination = Join-Path $new $relative
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $original))
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $destination))
        if ($relative -ceq 'configuracoes/ambientes.psd1') { Copy-Item -LiteralPath $cfg -Destination $original }
        else { Copy-Item -LiteralPath (Join-Path $Root ($relative.Replace('config.psd1','config.example.psd1'))) -Destination $original }
        $hash = (Get-FileHash -LiteralPath $original).Hash
        Copy-Item -LiteralPath $original -Destination $destination
        if ((Get-FileHash -LiteralPath $original).Hash -ne $hash -or
            (Get-FileHash -LiteralPath $destination).Hash -ne $hash) { throw "Upgrade configuration mismatch: $relative" }
        Import-PowerShellDataFile -LiteralPath $destination | Out-Null
    }
    Write-Host "PASS portable package, $($PSVersionTable.PSVersion)"
} finally {
    if (Test-Path -LiteralPath $cfg) { Remove-Item -LiteralPath $cfg -Force }
    if (Test-Path -LiteralPath $reports) { Remove-Item -LiteralPath $reports -Recurse -Force }
    Remove-Item -LiteralPath $work -Recurse -Force
}
