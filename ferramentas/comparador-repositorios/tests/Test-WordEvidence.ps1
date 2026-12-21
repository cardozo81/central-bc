param([switch]$FixturesOnly)
$ErrorActionPreference='Stop'
if(-not $FixturesOnly){
    $runtime=Join-Path $PSScriptRoot '../runtime'
    . (Join-Path $runtime 'compiler-options.ps1')
    $compilerOptions=Get-BcRuntimeCompilerOptions
    Add-Type @compilerOptions -Path @((Get-ChildItem -LiteralPath $runtime -Filter '*.cs' -File | Sort-Object Name).FullName)
    Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.FileSystem
    . (Join-Path $runtime 'compare-package.ps1')
}
function Assert-Word($Condition,[string]$Message){if(-not $Condition){throw $Message}}
function New-WordFixtureZip($Parts){
    $memory=[IO.MemoryStream]::new()
    try{
        $zip=[IO.Compression.ZipArchive]::new($memory,[IO.Compression.ZipArchiveMode]::Create,$true)
        try{
            foreach($key in $Parts.Keys){
                $entry=$zip.CreateEntry($key)
                $stream=$entry.Open()
                try{
                    $bytes=if($Parts[$key] -is [byte[]]){,$Parts[$key]}else{,[Text.Encoding]::UTF8.GetBytes([string]$Parts[$key])}
                    $stream.Write($bytes,0,$bytes.Length)
                }finally{$stream.Dispose()}
            }
        }finally{$zip.Dispose()}
        return ,$memory.ToArray()
    }finally{$memory.Dispose()}
}
function New-WordFixture([string]$Text='Prazo de 12 meses',[string]$Color='000000',[string]$Margin='1134',[string]$Author='Autor A',[switch]$Split,[switch]$Extra,[switch]$Unsupported){
    $w='http://schemas.openxmlformats.org/wordprocessingml/2006/main'
    $r='http://schemas.openxmlformats.org/officeDocument/2006/relationships'
    $runs=if($Split){'<w:r><w:t xml:space="preserve">Prazo de </w:t></w:r><w:r><w:t>12 meses</w:t></w:r>'}else{'<w:r><w:t>'+$Text+'</w:t></w:r>'}
    $tail=if($Extra){'<w:p><w:r><w:t>Parágrafo novo</w:t></w:r></w:p>'}else{''}
    if($Unsupported){$tail+='<w:altChunk r:id="rId9"/>'}
    New-WordFixtureZip ([ordered]@{
        '[Content_Types].xml'='<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>'
        '_rels/.rels'='<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="doc" Type="'+$r+'/officeDocument" Target="word/document.xml"/><Relationship Id="meta" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/></Relationships>'
        'word/_rels/document.xml.rels'='<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="styles" Type="'+$r+'/styles" Target="styles.xml"/></Relationships>'
        'word/document.xml'='<w:document xmlns:w="'+$w+'" xmlns:r="'+$r+'"><w:body><w:tbl><w:tr><w:tc><w:p><w:pPr><w:pStyle w:val="Body"/></w:pPr>'+$runs+'</w:p></w:tc></w:tr></w:tbl>'+$tail+'<w:sectPr><w:pgMar w:left="'+$Margin+'"/></w:sectPr></w:body></w:document>'
        'word/styles.xml'='<w:styles xmlns:w="'+$w+'"><w:style w:styleId="Base" w:type="paragraph"><w:rPr><w:color w:val="'+$Color+'"/></w:rPr></w:style><w:style w:styleId="Body" w:type="paragraph"><w:basedOn w:val="Base"/></w:style></w:styles>'
        'docProps/core.xml'='<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:creator>'+$Author+'</dc:creator></cp:coreProperties>'
    })
}
function New-WordDrawingFixture([int]$X=84000,[string]$Caption='Rótulo A',[string]$Link='https://example.invalid/a'){
    $w='http://schemas.openxmlformats.org/wordprocessingml/2006/main'
    $r='http://schemas.openxmlformats.org/officeDocument/2006/relationships'
    $wp='http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing'
    $a='http://schemas.openxmlformats.org/drawingml/2006/main'
    $drawing='<w:r><w:drawing><wp:anchor><wp:positionH relativeFrom="page"><wp:posOffset>'+$X+'</wp:posOffset></wp:positionH><wp:extent cx="914400" cy="457200"/><a:graphic><a:graphicData><a:blip r:embed="image"/><w:txbxContent><w:p><w:r><w:t>'+$Caption+'</w:t></w:r></w:p></w:txbxContent></a:graphicData></a:graphic></wp:anchor></w:drawing></w:r>'
    New-WordFixtureZip ([ordered]@{
        '[Content_Types].xml'='<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>'
        '_rels/.rels'='<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="doc" Type="'+$r+'/officeDocument" Target="word/document.xml"/></Relationships>'
        'word/_rels/document.xml.rels'='<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="image" Type="'+$r+'/image" Target="media/teste.png"/><Relationship Id="link" Type="'+$r+'/hyperlink" TargetMode="External" Target="'+$Link+'"/></Relationships>'
        'word/document.xml'='<w:document xmlns:w="'+$w+'" xmlns:r="'+$r+'" xmlns:wp="'+$wp+'" xmlns:a="'+$a+'"><w:body><w:p>'+$drawing+'</w:p><w:p><w:hyperlink r:id="link"><w:r><w:t>Referência</w:t></w:r></w:hyperlink></w:p></w:body></w:document>'
        'word/media/teste.png'=[Convert]::FromBase64String('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC')
    })
}
if($FixturesOnly){return}
$base=New-WordFixture
$initial=Compare-BcCapturedWord $base (New-WordFixture -Split)
Assert-Word ($initial.status -ceq 'Disponível' -and $initial.rows.Count -eq 0) ('Fragmentação de runs gerou divergência: '+($initial.diagnostics -join '; '))

$text=Compare-BcCapturedWord $base (New-WordFixture -Text 'Prazo de 24 meses')
Assert-Word ($text.text -eq 1 -and $text.structure -eq 0 -and $text.rows[0].b -eq 'Prazo de 24 meses') 'Prazo: alteração exclusivamente textual'
$margin=Compare-BcCapturedWord $base (New-WordFixture -Margin '1701')
Assert-Word ($margin.structure -eq 1 -and $margin.text -eq 0) 'Margem: alteração exclusivamente estrutural'
$mixed=Compare-BcCapturedWord $base (New-WordFixture -Text 'Prazo de 24 meses' -Color 'AA0011')
Assert-Word ($mixed.text -eq 1 -and $mixed.structure -eq 1) 'Texto e cor herdada na mesma célula'
Assert-Word (@(Select-BcWordEvidence $mixed 'Texto').Count -eq 1 -and @(Select-BcWordEvidence $mixed 'Estrutura').Count -eq 1 -and @(Select-BcWordEvidence $mixed).Count -eq 2) 'Modos: nenhuma duplicação'
$meta=Compare-BcCapturedWord $base (New-WordFixture -Author 'Autor B')
Assert-Word ($meta.metadata -eq 1 -and $meta.text -eq 0 -and $meta.structure -eq 0) 'Autor separado'
$added=Compare-BcCapturedWord $base (New-WordFixture -Extra)
Assert-Word ($added.text -eq 1 -and @($added.rows|Where-Object change -CEQ 'Adicionado').Count -eq 1) 'Inserção de parágrafo'
$exclusive=Compare-BcCapturedWord -A $base -HasB $false
Assert-Word ($exclusive.status -ceq 'Unilateral' -and $exclusive.text -eq 1) ('Lado ausente: '+($exclusive.diagnostics -join '; '))
foreach($invalid in @(,([byte[]]@(1,2,3)); ,(New-WordFixture -Unsupported))){
    $partial=Compare-BcCapturedWord $base $invalid
    Assert-Word ($partial.status -ceq 'Incompleto' -and $partial.diagnostics.Count) 'DOCX ilegível ou parcialmente interpretado'
}
$outer=New-WordFixtureZip @{ 'interno.zip'=(New-WordFixtureZip @{'teste.docx'=$base}) }
$extracted=Read-BcWordMemberChain $outer @('interno.zip','teste.docx') 'A' (New-BcWordLimits) ([Threading.CancellationToken]::None)
Assert-Word ([Convert]::ToBase64String($extracted) -ceq [Convert]::ToBase64String($base)) 'DOCX dentro de ZIP aninhado'
Write-Host 'PASS DOCX verified OPC reading, runs, text, tables, inherited styles, margins, modes, metadata, unilateral, partial and nested ZIP'

function New-LegacyDocFixture([string]$Text,[bool]$Protected=$false){
    $raw=[byte[]]::new(19*512)
    function Write-WordU16([int]$Offset,[int]$Value){[BitConverter]::GetBytes([uint16]$Value).CopyTo($raw,$Offset)}
    function Write-WordI32([int]$Offset,[int]$Value){[BitConverter]::GetBytes($Value).CopyTo($raw,$Offset)}
    ([byte[]]@(208,207,17,224,161,177,26,225)).CopyTo($raw,0)
    Write-WordU16 26 3;Write-WordU16 28 65534;Write-WordU16 30 9;Write-WordU16 32 6
    Write-WordI32 44 1;Write-WordI32 48 0;Write-WordI32 56 4096;Write-WordI32 60 -2;Write-WordI32 68 -2
    for($j=0;$j -lt 109;$j++){Write-WordI32 (76+4*$j) -1}
    Write-WordI32 76 1
    for($j=0;$j -lt 128;$j++){Write-WordI32 (1024+4*$j) -1}
    Write-WordI32 1024 -2;Write-WordI32 1028 -3
    for($j=2;$j -le 17;$j++){
        $next=if($j -in @(9,17)){-2}else{$j+1}
        Write-WordI32 (1024+4*$j) $next
    }
    function Write-CompoundDirectory([int]$Id,[string]$Name,[byte]$Kind,[int]$Right,[int]$Child,[int]$Start,[int]$Bytes){
        $o=512+128*$Id
        $n=[Text.Encoding]::Unicode.GetBytes($Name+[char]0)
        $n.CopyTo($raw,$o)
        Write-WordU16 ($o+64) $n.Length
        $raw[$o+66]=$Kind
        Write-WordI32 ($o+68) -1;Write-WordI32 ($o+72) $Right;Write-WordI32 ($o+76) $Child
        Write-WordI32 ($o+116) $Start;Write-WordI32 ($o+120) $Bytes
    }
    Write-CompoundDirectory 0 'Root Entry' 5 -1 1 -2 0
    Write-CompoundDirectory 1 'WordDocument' 2 2 -1 2 4096
    Write-CompoundDirectory 2 '0Table' 2 -1 -1 10 4096
    $wordOffset=1536;$tableOffset=5632
    $textOffset=1000
    Write-WordU16 $wordOffset 42476;Write-WordU16 ($wordOffset+2) 193
    if($Protected){Write-WordU16 ($wordOffset+10) 256}
    Write-WordU16 ($wordOffset+32) 14;Write-WordU16 ($wordOffset+62) 22
    Write-WordI32 ($wordOffset+76) $Text.Length
    Write-WordU16 ($wordOffset+152) 93
    Write-WordI32 ($wordOffset+418) 0;Write-WordI32 ($wordOffset+422) 21
    $raw[$tableOffset]=2;Write-WordI32 ($tableOffset+1) 16
    Write-WordI32 ($tableOffset+9) $Text.Length
    Write-WordI32 ($tableOffset+15) $textOffset
    [Text.Encoding]::Unicode.GetBytes($Text).CopyTo($raw,$wordOffset+$textOffset)
    return ,$raw
}
$docA=New-LegacyDocFixture 'Prazo de 12 meses'
$docB=New-LegacyDocFixture 'Prazo de 24 meses'
$doc=Compare-BcCapturedWord -A $docA -B $docB -Format doc
Assert-Word ($doc.text -eq 1 -and $doc.structure -eq 0 -and $doc.status -ceq 'Incompleto') ('DOC projections: '+($doc.diagnostics -join '; '))
$protected=Compare-BcCapturedWord -A (New-LegacyDocFixture 'Protegido' $true) -B $docB -Format doc
Assert-Word ($protected.status -ceq 'Incompleto' -and $protected.rows.Count -eq 0) 'Encrypted legacy DOC unavailable rather than equal'
Write-Host 'PASS DOC legacy piece table with explicit coverage and encrypted DOC rejection'

$drawingBase=New-WordDrawingFixture
$geometry=Compare-BcCapturedWord $drawingBase (New-WordDrawingFixture -X 92000)
Assert-Word ($geometry.text -eq 0 -and $geometry.structure -eq 1 -and $geometry.rows[0].previewA -and $geometry.rows[0].previewB) ('Position and verified PNG preview: '+($geometry.diagnostics -join '; '))
$caption=Compare-BcCapturedWord $drawingBase (New-WordDrawingFixture -Caption 'Rótulo B')
Assert-Word ($caption.text -eq 1 -and $caption.structure -eq 0) 'Text inside shape without shifting its geometry'
$link=Compare-BcCapturedWord $drawingBase (New-WordDrawingFixture -Link 'https://example.invalid/b')
Assert-Word ($link.text -eq 0 -and $link.structure -eq 1 -and $link.rows[0].b -match 'invalid/b') 'External link is compared as a literal destination'
Write-Host 'PASS Word shape movement, embedded text, verified image preview and inert hyperlink destination'
