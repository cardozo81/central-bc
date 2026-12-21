param([switch]$FixturesOnly)
$ErrorActionPreference='Stop'
$loadOnly=$FixturesOnly
. (Join-Path $PSScriptRoot 'Test-WordEvidence.ps1') -FixturesOnly
if(-not $loadOnly){
    $runtime=Join-Path $PSScriptRoot '../runtime'
    . (Join-Path $runtime 'compiler-options.ps1')
    $compilerOptions=Get-BcRuntimeCompilerOptions
    Add-Type @compilerOptions -Path @((Get-ChildItem -LiteralPath $runtime -Filter '*.cs' -File | Sort-Object Name).FullName)
    Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.FileSystem
    . (Join-Path $runtime 'compare-package.ps1')
}
function New-WordResidualFixture([string]$Body,[string]$Numbering='',[string]$Styles='',[string]$Theme=''){
    $w='http://schemas.openxmlformats.org/wordprocessingml/2006/main'
    $r='http://schemas.openxmlformats.org/officeDocument/2006/relationships'
    $prefix='<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
    $rels=''
    $parts=@{
        '_rels/.rels'='<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rMain" Type="'+$r+'/officeDocument" Target="word/document.xml"/></Relationships>'
        'word/document.xml'='<w:document xmlns:w="'+$w+'" xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:wps="http://schemas.microsoft.com/office/word/2010/wordprocessingShape" xmlns:wpg="http://schemas.microsoft.com/office/word/2010/wordprocessingGroup" xmlns:v="urn:schemas-microsoft-com:vml"><w:body>'+$Body+'</w:body></w:document>'
    }
    foreach($kind in @('numbering','styles')){
        $content=if($kind -ceq 'numbering'){$Numbering}else{$Styles}
        if(-not $content){continue}
        $prefix+='<Override PartName="/word/'+$kind+'.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.'+$kind+'+xml"/>'
        $rels+='<Relationship Id="'+$kind+'" Type="'+$r+'/'+$kind+'" Target="'+$kind+'.xml"/>'
        $parts['word/'+$kind+'.xml']='<w:'+$kind+' xmlns:w="'+$w+'">'+$content+'</w:'+$kind+'>'
    }
    if($Theme){
        $prefix+='<Override PartName="/word/theme.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>'
        $rels+='<Relationship Id="theme" Type="'+$r+'/theme" Target="theme.xml"/>'
        $parts['word/theme.xml']='<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><a:themeElements>'+$Theme+'</a:themeElements></a:theme>'
    }
    $parts['[Content_Types].xml']=$prefix+'</Types>'
    if($rels){$parts['word/_rels/document.xml.rels']='<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'+$rels+'</Relationships>'}
    New-WordFixtureZip $parts
}
function New-WordChainedFixture([string]$Text='Caixa original',[int]$ChainId=3,[switch]$Reverse,[switch]$Broken,[switch]$Cycle){
    if($Cycle){
        $body='<w:p><w:r><w:pict><v:shape id="a"><v:textbox style="mso-next-textbox:#b"><w:txbxContent><w:p><w:r><w:t>A</w:t></w:r></w:p></w:txbxContent></v:textbox></v:shape><v:shape id="b"><v:textbox style="mso-next-textbox:#a"><w:txbxContent><w:p><w:r><w:t>B</w:t></w:r></w:p></w:txbxContent></v:textbox></v:shape></w:pict></w:r></w:p>'
    }else{
        $body='<w:p><w:r><w:t>Antes</w:t></w:r></w:p>'
        $left='<wps:txbx id="'+$ChainId+'"><w:txbxContent><w:p><w:r><w:t>'+$Text+'</w:t></w:r></w:p></w:txbxContent></wps:txbx>'
        $sequence=if($Broken){2}else{1}
        $right='<wps:linkedTxbx id="'+$ChainId+'" seq="'+$sequence+'"/>'
        $pieces=if($Reverse){@($right,$left)}else{@($left,$right)}
        foreach($part in $pieces){$body+='<w:p><w:r><w:drawing><wp:inline><a:graphic><a:graphicData><wps:wsp>'+$part+'</wps:wsp></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>'}
        $body+='<w:p><w:r><w:t>Depois</w:t></w:r></w:p>'
    }
    New-WordResidualFixture -Body $body
}
function New-WordNumberedResidualFixture([switch]$Restart,[switch]$SecondLevel,[int]$Id=1,[int]$MarkerStart=1,[switch]$ViaStyle,[switch]$LinkCycle){
    $abstract='<w:abstractNum w:abstractNumId="1"><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/></w:lvl><w:lvl w:ilvl="1"><w:start w:val="1"/><w:numFmt w:val="lowerLetter"/><w:lvlText w:val="%1.%2)"/></w:lvl></w:abstractNum>'
    $defs=$abstract+'<w:num w:numId="'+$Id+'"><w:abstractNumId w:val="1"/></w:num>'
    $styles=''
    if($ViaStyle){
        $target=if($LinkCycle){$Id}else{$Id+2}
        $defs=$abstract+'<w:abstractNum w:abstractNumId="2"><w:numStyleLink w:val="Referenciada"/></w:abstractNum><w:num w:numId="'+$Id+'"><w:abstractNumId w:val="2"/></w:num><w:num w:numId="'+($Id+2)+'"><w:abstractNumId w:val="1"/></w:num>'
        $styles='<w:style w:type="numbering" w:styleId="Referenciada"><w:pPr><w:numPr><w:numId w:val="'+$target+'"/></w:numPr></w:pPr></w:style>'
    }
    $last=if($Restart){$Id+1}else{$Id}
    if($Restart){$defs+='<w:num w:numId="'+$last+'"><w:abstractNumId w:val="1"/><w:lvlOverride w:ilvl="0"><w:startOverride w:val="'+$MarkerStart+'"/></w:lvlOverride></w:num>'}
    $body='<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="'+$Id+'"/></w:numPr></w:pPr><w:r><w:t>Primeiro</w:t></w:r></w:p>'
    $level=[int][bool]$SecondLevel
    $body+='<w:p><w:pPr><w:numPr><w:ilvl w:val="'+$level+'"/><w:numId w:val="'+$last+'"/></w:numPr></w:pPr><w:r><w:t>Segundo</w:t></w:r></w:p>'
    New-WordResidualFixture -Body $body -Numbering $defs -Styles $styles
}
function New-WordStyledTableResidualFixture([string]$Fill='F0F0F0',[string]$Direct='', [string]$StyleId='Regional',[string]$NestedText='Interna',[switch]$Insert,[switch]$Split,[switch]$SkipFirstCellRule,[int]$FirstWidth=1200){
    $styles='<w:style w:type="table" w:styleId="'+$StyleId+'"><w:tblStylePr w:type="firstRow"><w:tcPr><w:shd w:val="clear" w:fill="'+$Fill+'"/></w:tcPr></w:tblStylePr><w:tblStylePr w:type="band1Horz"><w:rPr><w:i/></w:rPr></w:tblStylePr></w:style>'
    $body='<w:tbl><w:tblPr><w:tblStyle w:val="'+$StyleId+'"/><w:tblLook w:firstRow="1" w:noVBand="1"/></w:tblPr><w:tblGrid><w:gridCol w:w="'+$FirstWidth+'"/><w:gridCol w:w="1000"/><w:gridCol w:w="1800"/></w:tblGrid>'
    $directShading=if($Direct){'<w:shd w:val="clear" w:fill="'+$Direct+'"/>'}
    $merge=if(-not $Split){'<w:gridSpan w:val="2"/>'}
    $firstCell=if($SkipFirstCellRule){'<w:cnfStyle w:firstRow="0"/>'}
    $body+='<w:tr><w:tc><w:tcPr>'+$directShading+$merge+$firstCell+'</w:tcPr><w:p><w:r><w:t>Identificador</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Estado</w:t></w:r></w:p></w:tc></w:tr>'
    if($Insert){$body+='<w:tr><w:trPr><w:gridBefore w:val="2"/></w:trPr><w:tc><w:p><w:r><w:t>Linha extra</w:t></w:r></w:p></w:tc></w:tr>'}
    $body+='<w:tr><w:trPr><w:gridBefore w:val="1"/></w:trPr><w:tc><w:p><w:r><w:t>Externa</w:t></w:r></w:p><w:tbl><w:tblGrid><w:gridCol w:w="800"/></w:tblGrid><w:tr><w:tc><w:p><w:r><w:t>'+$NestedText+'</w:t></w:r></w:p></w:tc></w:tr></w:tbl><w:p/></w:tc></w:tr></w:tbl>'
    New-WordResidualFixture -Body $body -Styles $styles
}
function New-WordDrawingGroupResidualFixture([int]$Scale=1,[int]$Rotation=0,[string]$Text='Forma original',[switch]$MissingExtent){
    $box='<wps:wsp><wps:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="'+(40*$Scale)+'" cy="'+(20*$Scale)+'"/></a:xfrm></wps:spPr><wps:txbx><w:txbxContent><w:p><w:r><w:t>'+$Text+'</w:t></w:r></w:p></w:txbxContent></wps:txbx></wps:wsp>'
    if($MissingExtent){$box=$box -replace '<a:ext[^>]*/>',''}
    $group='<wpg:wgp><wpg:grpSpPr><a:xfrm rot="'+($Rotation*60000)+'"><a:off x="0" y="0"/><a:ext cx="100" cy="100"/><a:chOff x="0" y="0"/><a:chExt cx="'+(100*$Scale)+'" cy="'+(100*$Scale)+'"/></a:xfrm></wpg:grpSpPr>'+$box+'</wpg:wgp>'
    New-WordResidualFixture -Body ('<w:p><w:r><w:drawing><wp:inline><wp:extent cx="100" cy="100"/><a:graphic><a:graphicData>'+$group+'</a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>')
}
if($loadOnly){return}

function Assert-WordResidual($Model,[int]$Text,[int]$Structure,[string]$Case){
    Assert-Word ($Model.text -eq $Text -and $Model.structure -eq $Structure -and
        @(Select-BcWordEvidence $Model 'Texto').Count -eq $Text -and
        @(Select-BcWordEvidence $Model 'Estrutura').Count -eq $Structure -and
        @(Select-BcWordEvidence $Model 'Todas').Count -eq ($Text+$Structure+$Model.metadata)) (
        $Case+' | '+($Model|ConvertTo-Json -Depth 5 -Compress))
}
$docx=New-WordChainedFixture
$doc=New-LegacyDocFixture -Text 'Trecho ancorado' -BoxText 'Caixa original'
Assert-WordResidual (Compare-BcCapturedWord $docx (New-WordChainedFixture -Text 'Caixa revista')) 1 0 'R01 DOCX'
Assert-WordResidual (Compare-BcCapturedWord $doc (New-LegacyDocFixture -Text 'Trecho ancorado' -BoxText 'Caixa revista') -Format doc) 1 0 'R01 DOC'
Assert-WordResidual (Compare-BcCapturedWord $docx (New-WordChainedFixture -Reverse)) 0 1 'R02 DOCX'
Assert-WordResidual (Compare-BcCapturedWord $doc (New-LegacyDocFixture -Text 'Trecho ancorado' -BoxText 'Caixa original' -BoxReverse) -Format doc) 0 1 'R02 DOC'
$missing=Compare-BcCapturedWord $docx (New-WordChainedFixture -Broken)
$cycle=Compare-BcCapturedWord (New-WordChainedFixture -Cycle) (New-WordChainedFixture -Cycle)
$brokenDoc=Compare-BcCapturedWord $doc (New-LegacyDocFixture -Text 'Trecho ancorado' -BoxText 'Caixa original' -BoxBroken) -Format doc
Assert-Word ($missing.status -ceq 'Incompleto' -and ($missing.diagnostics -join ' ') -match 'sequência ausente' -and
    ($cycle.diagnostics -join ' ') -match 'cíclico' -and ($brokenDoc.diagnostics -join ' ') -match 'sequencia invalidas') 'R03 diagnósticos de encadeamento'
Assert-WordResidual (Compare-BcCapturedWord $docx (New-WordChainedFixture -ChainId 21)) 0 0 'R16 DOCX: mudar o ID da cadeia é equivalente'
Assert-WordResidual (Compare-BcCapturedWord $doc (New-LegacyDocFixture -Text 'Trecho ancorado' -BoxText 'Caixa original' -ShapeId 54) -Format doc) 0 0 'R16 DOC: mudar o ID da forma é equivalente'
$chainHead='Início da cadeia'+[char]13
$chainA=New-LegacyDocFixture -Text 'Trecho ancorado' -BoxText ($chainHead+'Segunda caixa') -BoxBreak $chainHead.Length -BoxGroup
$chainB=New-LegacyDocFixture -Text 'Trecho ancorado' -BoxText ($chainHead+'Segunda caixa revista') -BoxBreak $chainHead.Length -BoxGroup
$segment=Compare-BcCapturedWord $chainA $chainB -Format doc
Assert-WordResidual $segment 1 0 'R01/R12 DOC: texto de uma continuação dentro do grupo'
Assert-Word ($segment.rows[0].location -match 'posição 2.*elemento 2') 'DOC: quebra e âncora identificam a segunda caixa do grupo'
$withReusable=New-LegacyDocFixture -Text 'Trecho ancorado' -BoxText ($chainHead+'Segunda caixa') -BoxBreak $chainHead.Length -BoxGroup -ReusableBoxSentinel
Assert-WordResidual (Compare-BcCapturedWord $chainA $withReusable -Format doc) 0 0 'R16 DOC: registro reutilizável com CP terminal global não muda a cadeia'
$emptyTailA=New-LegacyDocFixture -Text 'Trecho ancorado' -BoxText 'Somente primeira' -BoxBreak 'Somente primeira'.Length
$emptyTailB=New-LegacyDocFixture -Text 'Trecho ancorado' -BoxText 'Somente original' -BoxBreak 'Somente original'.Length
$emptyTail=Compare-BcCapturedWord $emptyTailA $emptyTailB -Format doc
Assert-WordResidual $emptyTail 1 0 'R01 DOC: continuação vazia preserva o texto da primeira caixa'
Assert-Word (($emptyTail.diagnostics -join ' ') -notmatch 'referencias ou sequencia invalidas' -and $emptyTail.rows[0].location -match 'posição 1') 'DOC: limite no fim da cadeia é válido e não cria conteúdo na continuação'
Write-Host 'PASS R01–R03/R16 DOCX e DOC: caixas, âncoras, ordem, diagnósticos e equivalência'

$docx=New-WordNumberedResidualFixture
Assert-WordResidual (Compare-BcCapturedWord $docx (New-WordNumberedResidualFixture -Restart)) 0 1 'R04 reinício DOCX'
Assert-WordResidual (Compare-BcCapturedWord $docx (New-WordNumberedResidualFixture -SecondLevel)) 0 1 'R05 nível e marcador DOCX'
Assert-WordResidual (Compare-BcCapturedWord $docx (New-WordNumberedResidualFixture -Id 59)) 0 0 'R07 ID DOCX'
$doc=New-LegacyDocFixture -Text 'Item de lista' -ListStart 1
Assert-WordResidual (Compare-BcCapturedWord $doc (New-LegacyDocFixture -Text 'Item de lista' -ListStart 3) -Format doc) 0 1 'R04 DOC: sobrescrita do início'
Assert-WordResidual (Compare-BcCapturedWord $doc (New-LegacyDocFixture -Text 'Item de lista' -ListStart 1 -ListMarker 4) -Format doc) 0 1 'R05 DOC: formato efetivo do marcador'
Assert-WordResidual (Compare-BcCapturedWord $docx (New-WordNumberedResidualFixture -ViaStyle)) 0 0 'R07 lista por estilo equivale à definição direta'
$loop=Compare-BcCapturedWord $docx (New-WordNumberedResidualFixture -ViaStyle -LinkCycle)
Assert-Word ($loop.status -ceq 'Incompleto' -and ($loop.diagnostics -join ' ') -match 'cíclica') 'R03 referência cíclica de numeração'
Write-Host 'PASS R04/R05/R07 listas DOCX e sobrescrita e formato DOC'

$docx=New-WordStyledTableResidualFixture
$conditional=Compare-BcCapturedWord $docx (New-WordStyledTableResidualFixture -Fill 'FFCCAA')
Assert-WordResidual $conditional 0 2 'R06 estilo da primeira linha'
Assert-Word ($conditional.rows[0].b -match 'FFCCAA') 'R06 cor efetiva'
Assert-WordResidual (Compare-BcCapturedWord $docx (New-WordStyledTableResidualFixture -StyleId 'Renomeado')) 0 0 'R07 mesmo estilo com ID diferente'
Assert-WordResidual (Compare-BcCapturedWord (New-WordStyledTableResidualFixture -Direct '00BB22') (
    New-WordStyledTableResidualFixture -Fill 'AA4433' -Direct '00BB22')) 0 1 'R07 propriedade direta vence a condicional somente na célula correspondente'
Assert-WordResidual (Compare-BcCapturedWord (New-WordStyledTableResidualFixture -SkipFirstCellRule) (
    New-WordStyledTableResidualFixture -Fill 'AA4433' -SkipFirstCellRule)) 0 1 'R06: a célula pode desabilitar uma condição herdada da linha'
$irregular=Compare-BcCapturedWord $docx (New-WordStyledTableResidualFixture -Insert)
Assert-Word ($irregular.text -eq 1 -and @($irregular.rows|Where-Object category -CEQ 'Texto')[0].b -ceq 'Linha extra') 'R08 inserção em tabela irregular'
$nested=Compare-BcCapturedWord $docx (New-WordStyledTableResidualFixture -NestedText 'Interna alterada')
Assert-WordResidual $nested 1 0 'R09 alteração apenas na tabela interna'
Assert-Word ($nested.rows[0].location -match 'Tabela 2') 'R09 localização da tabela interna'
Assert-WordResidual (Compare-BcCapturedWord $docx (New-WordStyledTableResidualFixture -Split)) 0 1 'R10 divisão de célula em grade irregular sem alterações textuais'
$implicitMerge='<w:tbl><w:tblGrid><w:gridCol w:w="1200"/></w:tblGrid><w:tr><w:tc><w:tcPr><w:vMerge w:val="restart"/></w:tcPr><w:p><w:r><w:t>Texto</w:t></w:r></w:p></w:tc></w:tr><w:tr><w:tc><w:tcPr><w:vMerge/></w:tcPr><w:p/></w:tc></w:tr></w:tbl>'
$explicitMerge=$implicitMerge.Replace('<w:vMerge/>','<w:gridSpan w:val="1"/><w:vMerge w:val="continue"/>')
Assert-WordResidual (Compare-BcCapturedWord (New-WordResidualFixture -Body $implicitMerge) (
    New-WordResidualFixture -Body $explicitMerge)) 0 0 'R07 explícito e implícito na mesma mesclagem vertical'
$gridChange=Compare-BcCapturedWord $docx (New-WordStyledTableResidualFixture -FirstWidth 1250)
Assert-WordResidual $gridChange 0 1 'R08 largura da primeira coluna sem perder as seguintes'
Assert-Word ($gridChange.rows[0].b -match '1250 / 1000 / 1800') 'R08 todas as colunas são preservadas na evidência da grade'
$inherited=Compare-BcCapturedWord (New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -StyleRowHeight 220) (
    New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -StyleRowHeight 360) -Format doc
Assert-WordResidual $inherited 0 2 'R06 DOC: altura herdada nas duas células'
Assert-Word ($inherited.rows[0].b -match '360 twips') 'R06 DOC: valor efetivo do estilo de tabela'
Assert-WordResidual (Compare-BcCapturedWord (New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -StyleRowHeight 220 -DirectRowHeight 400) (
    New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -StyleRowHeight 360 -DirectRowHeight 400) -Format doc) 0 0 'R07 DOC: altura direta prevalece'
$shade=Compare-BcCapturedWord (New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -FirstCellShade 0x332211) (
    New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -FirstCellShade 0x665544) -Format doc
Assert-WordResidual $shade 0 1 'R06 DOC: sombreamento na célula correspondente'
Assert-Word ($shade.rows[0].b -match '#445566') 'R06 DOC: representação da cor de fundo'
Write-Host 'PASS R06–R10 tabelas DOCX e formatação efetiva de tabela DOC'

$drawing=New-WordDrawingGroupResidualFixture
Assert-WordResidual (Compare-BcCapturedWord $drawing (New-WordDrawingGroupResidualFixture -Scale 2)) 0 0 'R07 desenho equivalente DOCX'
Assert-WordResidual (Compare-BcCapturedWord $drawing (New-WordDrawingGroupResidualFixture -Rotation 90)) 0 1 'R11 rotação DOCX'
Assert-WordResidual (Compare-BcCapturedWord $drawing (New-WordDrawingGroupResidualFixture -Text 'Forma revista')) 1 0 'R12 texto dentro do grupo DOCX'
Assert-WordResidual (Compare-BcCapturedWord $drawing (New-WordDrawingGroupResidualFixture -Text 'Forma revista' -Rotation 90)) 1 1 'R13 alteração mista DOCX'
$docGroup=New-LegacyDocFixture -Text 'Grupo' -GroupScale 1
Assert-WordResidual (Compare-BcCapturedWord $docGroup (New-LegacyDocFixture -Text 'Grupo' -GroupScale 2) -Format doc) 0 0 'R07 grupo OfficeArt equivalente'
Assert-WordResidual (Compare-BcCapturedWord $docGroup (New-LegacyDocFixture -Text 'Grupo' -GroupScale 1 -GroupRotation 90) -Format doc) 0 1 'R11 rotação OfficeArt'
$missingGeometry=Compare-BcCapturedWord $drawing (New-WordDrawingGroupResidualFixture -MissingExtent)
Assert-Word ($missingGeometry.status -ceq 'Incompleto' -and $missingGeometry.structure -gt 0 -and
    ($missingGeometry.diagnostics -join ' ') -match 'Transformação de desenho') 'R15 geometria ausente mantém a diferença técnica e sinaliza cobertura parcial'
$cellA=New-LegacyDocFixture -Text 'Plano mensal' -TableCellWidth 1500
$cellB=New-LegacyDocFixture -Text 'Plano anual' -TableCellWidth 2100 -MergedCell
Assert-WordResidual (Compare-BcCapturedWord $cellA $cellB -Format doc) 1 1 'R13 DOC: alteração mista em célula'
Write-Host 'PASS R07/R11–R13 transformações compostas, equivalência, texto e alteração mista'

foreach($format in 'doc','docx'){
    $pair=if($format -ceq 'doc'){,@($docGroup,(New-LegacyDocFixture -Text 'Grupo' -GroupScale 1 -GroupRotation 90))}
        else{,@($drawing,(New-WordDrawingGroupResidualFixture -Rotation 90))}
    $name='documento.'+$format
    $a=New-WordFixtureZip @{'interno.zip'=(New-WordFixtureZip @{$name=$pair[0]})}
    $b=New-WordFixtureZip @{'interno.zip'=(New-WordFixtureZip @{$name=$pair[1]})}
    $token=[Threading.CancellationToken]::None
    $verifiedA=Read-BcWordMemberChain $a @('interno.zip',$name) A (New-BcWordLimits) $token
    $verifiedB=Read-BcWordMemberChain $b @('interno.zip',$name) B (New-BcWordLimits) $token
    $direct=Compare-BcCapturedWord $pair[0] $pair[1] -Format $format
    $fromZip=Compare-BcCapturedWord $verifiedA $verifiedB -Format $format
    Assert-Word (($direct.rows|ConvertTo-Json -Compress) -ceq ($fromZip.rows|ConvertTo-Json -Compress)) ('R14 '+$format)
    $broken=Compare-BcCapturedWord $verifiedA ([byte[]]@(1,2,3)) -Format $format
    Assert-Word ($broken.status -ceq 'Incompleto' -and $broken.diagnostics.Count -gt 0) ('R15 '+$format)
}
Write-Host 'PASS R14/R15 DOC e DOCX: pacote aninhado e evidência incompleta'
