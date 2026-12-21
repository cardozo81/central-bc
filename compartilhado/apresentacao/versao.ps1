function Get-BcVersionLabel {
    # Read the same local metadata as the offline portal, without executing JavaScript.
    $path = Join-Path $PSScriptRoot '../../portal/versao.js'
    $source = [IO.File]::ReadAllText([IO.Path]::GetFullPath($path))
    if ($source -notmatch "(?m)^window\.BC_VERSAO = '([0-9]+\.[0-9]+\.[0-9]+)';\r?$") {
        throw 'Metadados de versao da Central BC invalidos.'
    }
    return 'v' + $Matches[1]
}
