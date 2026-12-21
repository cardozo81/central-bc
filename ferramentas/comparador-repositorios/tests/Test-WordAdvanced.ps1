param([switch]$FixturesOnly)
$ErrorActionPreference='Stop'
$advancedFixturesOnly=$FixturesOnly
. (Join-Path $PSScriptRoot 'Test-WordResidual.ps1') -FixturesOnly

function New-WordAdvancedGrid([switch]$Changed,[switch]$Ambiguous){
    if($Ambiguous){
        $rows=@('Identificador|Estado','Igual|Ativo','Igual|Ativo')
        if($Changed){$rows+='Igual|Ativo'}
    }elseif($Changed){
        $rows=@('Estado|Cliente|Saldo|Grupo','Ativo|C3|30|G3','Ativo|C4|80|G4','Rever|C1|50|G1')
    }else{
        $rows=@('Cliente|Nome|Estado|Saldo','C1|Alfa|Ativo|50','C2|Beta|Ativo|70','C3|Gama|Ativo|30')
    }
    $grid='<w:gridCol w:w="1000"/>'*(($rows[0] -split '\|').Count)
    $body='<w:tbl><w:tblGrid>'+$grid+'</w:tblGrid>'
    foreach($row in $rows){
        $body+='<w:tr>'
        foreach($cell in $row -split '\|'){
            $run=if($cell -ceq 'Rever'){'<w:rPr><w:b/></w:rPr>'}else{''}
            $body+='<w:tc><w:p><w:r>'+$run+'<w:t>'+$cell+'</w:t></w:r></w:p></w:tc>'
        }
        $body+='</w:tr>'
    }
    New-WordResidualFixture -Body ($body+'</w:tbl>')
}

function New-WordAdvancedMerge([switch]$Legacy){
    $body='<w:tbl><w:tblGrid><w:gridCol w:w="600"/><w:gridCol w:w="600"/><w:gridCol w:w="900"/></w:tblGrid><w:tr>'
    if($Legacy){
        $body+='<w:tc><w:tcPr><w:tcW w:w="600" w:type="dxa"/><w:hMerge w:val="restart"/></w:tcPr><w:p><w:r><w:t>Unida</w:t></w:r></w:p></w:tc><w:tc><w:tcPr><w:tcW w:w="600" w:type="dxa"/><w:hMerge/></w:tcPr><w:p/></w:tc>'
    }else{
        $body+='<w:tc><w:tcPr><w:tcW w:w="1200" w:type="dxa"/><w:gridSpan w:val="2"/></w:tcPr><w:p><w:r><w:t>Unida</w:t></w:r></w:p></w:tc>'
    }
    $body+='<w:tc><w:p><w:r><w:t>Ao lado</w:t></w:r></w:p></w:tc></w:tr></w:tbl>'
    New-WordResidualFixture -Body $body
}

function New-WordAdvancedVml([int]$Scale=1,[string]$Width='72pt',[int]$Rotation=0){
    $body='<w:p><w:r><w:pict><v:group style="width:'+$Width+';height:1in;rotation:'+$Rotation+'" coordsize="'+(100*$Scale)+','+(100*$Scale)+'">'
    $body+='<v:group style="left:0;top:0;width:'+(60*$Scale)+';height:'+(60*$Scale)+'" coordsize="200,200">'
    $body+='<v:rect style="left:10;top:20;width:100;height:80" fillcolor="#123456"/></v:group></v:group></w:pict></w:r></w:p>'
    New-WordResidualFixture -Body $body
}

function New-WordAdvancedStyle([switch]$ParagraphOverride,[string]$Fill='225588'){
    $styles='<w:style w:type="table" w:styleId="Base"><w:tblStylePr w:type="firstRow"><w:rPr><w:b/></w:rPr></w:tblStylePr><w:tblStylePr w:type="seCell"><w:tcPr><w:shd w:val="clear" w:fill="'+$Fill+'"/></w:tcPr></w:tblStylePr></w:style>'
    $styles+='<w:style w:type="table" w:styleId="Derivado"><w:basedOn w:val="Base"/><w:tblStylePr w:type="firstRow"><w:rPr><w:i/></w:rPr></w:tblStylePr></w:style>'
    $body='<w:tbl><w:tblPr><w:tblStyle w:val="Derivado"/><w:tblLook w:firstRow="1" w:firstColumn="1" w:lastRow="1" w:lastColumn="1"/></w:tblPr><w:tblGrid><w:gridCol w:w="600"/><w:gridCol w:w="600"/></w:tblGrid><w:tr><w:tc><w:p>'
    if($ParagraphOverride){$body+='<w:pPr><w:cnfStyle w:firstRow="0"/></w:pPr>'}
    $body+='<w:r><w:t>Cabeçalho A</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:rPr><w:b w:val="0"/></w:rPr><w:t>Cabeçalho B</w:t></w:r></w:p></w:tc></w:tr>'
    $body+='<w:tr><w:tc><w:p><w:r><w:t>Rodapé A</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Rodapé B</w:t></w:r></w:p></w:tc></w:tr></w:tbl>'
    New-WordResidualFixture -Body $body -Styles $styles
}

function New-WordAdvancedThemeDrawing([switch]$Referenced,[int]$Width=9525,[int]$FillIndex=1){
    $transform='<a:xfrm><a:off x="0" y="0"/><a:ext cx="90000" cy="90000"/></a:xfrm>'
    $theme='<a:clrScheme name="Sintético"><a:accent1><a:srgbClr val="225588"/></a:accent1></a:clrScheme><a:fmtScheme name="Sintético">'
    $theme+='<a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst><a:lnStyleLst><a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst></a:fmtScheme>'
    if($Referenced){
        $shape='<wps:spPr>'+$transform+'<a:ln w="'+$Width+'"/></wps:spPr><wps:style><a:fillRef idx="'+$FillIndex+'"><a:schemeClr val="accent1"/></a:fillRef><a:lnRef idx="1"><a:schemeClr val="accent1"/></a:lnRef></wps:style>'
    }else{
        $color='<a:solidFill><a:srgbClr val="225588"/></a:solidFill>'
        $shape='<wps:spPr>'+$transform+$color+'<a:ln w="'+$Width+'">'+$color+'</a:ln></wps:spPr>'
    }
    New-WordResidualFixture -Theme $theme -Body ('<w:p><w:r><w:drawing><wp:inline><wp:extent cx="90000" cy="90000"/><a:graphic><a:graphicData><wps:wsp>'+$shape+'</wps:wsp></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>')
}

if($advancedFixturesOnly){return}
$runtime=Join-Path $PSScriptRoot '../runtime'
. (Join-Path $runtime 'compiler-options.ps1')
$compilerOptions=Get-BcRuntimeCompilerOptions
Add-Type @compilerOptions -Path @((Get-ChildItem -LiteralPath $runtime -Filter '*.cs' -File | Sort-Object Name).FullName)
Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.FileSystem
. (Join-Path $runtime 'compare-package.ps1')

$docxA=New-WordAdvancedGrid
$docxB=New-WordAdvancedGrid -Changed
$grid=Compare-BcCapturedWord $docxA $docxB
$reverse=Compare-BcCapturedWord $docxB $docxA
$edit=@($grid.rows|Where-Object {$_.category -ceq 'Texto' -and $_.a -ceq 'Ativo' -and $_.b -ceq 'Rever'})
Assert-Word ($edit.Count -eq 1 -and $edit[0].location -match 'Linha 2 / Coluna 3.*Linha 4 / Coluna 1') 'W05 DOCX edicao entre linhas e colunas deslocadas'
Assert-Word (@($reverse.rows|Where-Object {$_.category -ceq 'Texto' -and $_.a -ceq 'Rever' -and $_.b -ceq 'Ativo'}).Count -eq 1) 'W05 correspondencia simetrica'
Assert-Word (@($grid.rows|Where-Object {$_.category -ceq 'Estrutura' -and $_.location -ceq $edit[0].location -and $_.b -match 'Negrito'}).Count -eq 1) 'W05 formato segue a celula correspondente'
Assert-Word (@($grid.rows|Where-Object {$_.category -ceq 'Estrutura' -and $_.location -match 'Ordem de (linhas|colunas)'}).Count -eq 2) 'W05 movimento de eixos como estrutura'
$ambiguous=Compare-BcCapturedWord (New-WordAdvancedGrid -Ambiguous) (New-WordAdvancedGrid -Ambiguous -Changed)
Assert-Word ($ambiguous.status -ceq 'Incompleto' -and ($ambiguous.diagnostics -join '') -match 'correspondência indeterminada' -and
    @($ambiguous.rows|Where-Object {$_.change -ceq 'Removido' -and $_.a -ceq 'Ativo'}).Count -eq 2) 'W05 empate preserva as ocorrencias tecnicas'
$merge=Compare-BcCapturedWord (New-WordAdvancedMerge) (New-WordAdvancedMerge -Legacy)
Assert-Word ($merge.text -eq 0 -and $merge.structure -eq 0) 'W05 hMerge e gridSpan equivalentes'
Write-Host 'PASS W05 Word: linhas e colunas reordenadas, duplicadas, mistas e mescladas'

$style=New-WordAdvancedStyle
$styleChange=Compare-BcCapturedWord $style (New-WordAdvancedStyle -Fill 'EE7733')
Assert-Word ($styleChange.text -eq 0 -and $styleChange.structure -eq 1 -and $styleChange.rows[0].location -match 'Linha 2 / Coluna 2') 'W04 DOCX regra condicional de canto herdada'
$paragraph=Compare-BcCapturedWord $style (New-WordAdvancedStyle -ParagraphOverride)
Assert-Word ($paragraph.text -eq 0 -and $paragraph.structure -eq 1 -and $paragraph.rows[0].location -match 'Linha 1 / Coluna 1') 'W04 DOCX condicional do paragrafo'
$docA=New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -StyleConditionalShade 0x332211 -ConditionalBold
$docB=New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -StyleConditionalShade 0x665544 -ConditionalBold
$native=Compare-BcCapturedWord $docA $docB -Format doc
Assert-Word ($native.text -eq 0 -and $native.structure -eq 1 -and $native.rows[0].location -match 'Coluna 1' -and $native.rows[0].b -match '#445566' -and
    ($native.diagnostics -join '') -notmatch 'condição de tabela parcialmente') 'W04 DOC TCnf binario aplicado apenas a primeira coluna'
$direct=Compare-BcCapturedWord (New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -StyleConditionalShade 0x332211 -FirstCellShade 0x111111) (
    New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -StyleConditionalShade 0x665544 -FirstCellShade 0x111111) -Format doc
Assert-Word ($direct.text -eq 0 -and $direct.structure -eq 0) 'W04 DOC sombreamento direto prevalece'
$bad=Compare-BcCapturedWord $docA (New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -StyleConditionalShade 0x332211 -TableCondition 3) -Format doc
Assert-Word (($bad.diagnostics -join '') -match 'condição de tabela parcialmente') 'W04 DOC diagnostica seletor binario invalido'
$border=Compare-BcCapturedWord (New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -FirstCellBorderColor 1) (
    New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -FirstCellBorderColor 6) -Format doc
Assert-Word ($border.text -eq 0 -and $border.structure -eq 1 -and $border.rows[0].b -match 'Borda superior.*#FF0000') 'W04 DOC cor de borda da celula TC80'
Write-Host 'PASS W04 Word: regras condicionais, herança, precedência e seletor TCnf inválido'

$vmlA=New-WordAdvancedVml
$vmlEquivalent=Compare-BcCapturedWord $vmlA (New-WordAdvancedVml -Scale 2 -Width '1in')
Assert-Word ($vmlEquivalent.text -eq 0 -and $vmlEquivalent.structure -eq 0) 'W04/W05 VML unidade e escala hierarquica equivalentes'
$vmlRotated=Compare-BcCapturedWord $vmlA (New-WordAdvancedVml -Rotation 90)
Assert-Word ($vmlRotated.text -eq 0 -and $vmlRotated.structure -eq 1 -and $vmlRotated.rows[0].b -match 'Geometria efetiva') 'W04/W05 VML rotacao hierarquica'
$officeArtA=New-LegacyDocFixture -Text 'Forma' -GroupScale 1 -GroupFill 0x332211
$officeArtB=New-LegacyDocFixture -Text 'Forma' -GroupScale 2 -GroupFill 0x665544
$officeArt=Compare-BcCapturedWord $officeArtA $officeArtB -Format doc
Assert-Word ($officeArt.text -eq 0 -and $officeArt.structure -eq 1 -and $officeArt.rows[0].b -match '#445566') 'W04/W05 OfficeArt cor efetiva dentro de um grupo'
$officeArtHidden=Compare-BcCapturedWord (New-LegacyDocFixture -Text 'Forma' -GroupScale 1 -GroupFill 0x332211 -NoGroupFill) (
    New-LegacyDocFixture -Text 'Forma' -GroupScale 2 -GroupFill 0x665544 -NoGroupFill) -Format doc
Assert-Word ($officeArtHidden.text -eq 0 -and $officeArtHidden.structure -eq 0) 'W04 OfficeArt normaliza cor inacessivel sem preenchimento'
$drawingDirect=New-WordAdvancedThemeDrawing
$drawingEquivalent=Compare-BcCapturedWord $drawingDirect (New-WordAdvancedThemeDrawing -Referenced)
Assert-Word ($drawingEquivalent.status -ceq 'Disponível' -and $drawingEquivalent.structure -eq 0) 'W04 DrawingML normaliza preenchimento e contorno herdados do tema'
$drawingStroke=Compare-BcCapturedWord $drawingDirect (New-WordAdvancedThemeDrawing -Referenced -Width 18000)
Assert-Word ($drawingStroke.text -eq 0 -and $drawingStroke.structure -eq 1 -and $drawingStroke.rows[0].b -match '18000') 'W04 DrawingML contorno direto mantém a cor herdada'
$drawingInvalid=Compare-BcCapturedWord $drawingDirect (New-WordAdvancedThemeDrawing -Referenced -FillIndex 4)
Assert-Word ($drawingInvalid.status -ceq 'Incompleto' -and ($drawingInvalid.diagnostics -join '') -match 'ausente no tema') 'W04 DrawingML alerta sobre índice ausente'
foreach($model in @($grid,$reverse,$ambiguous,$merge,$styleChange,$paragraph,$native,$direct,$bad,$border,$vmlEquivalent,$vmlRotated,$officeArt,$officeArtHidden,$drawingEquivalent,$drawingStroke,$drawingInvalid)){
    Assert-Word (@(Select-BcWordEvidence $model 'Texto').Count -eq $model.text -and
        @(Select-BcWordEvidence $model 'Estrutura').Count -eq $model.structure -and
        @(Select-BcWordEvidence $model 'Todas').Count -eq $model.text+$model.structure+$model.metadata) 'Word os tres modos preservam as categorias'
}
Write-Host 'PASS W04/W05 VML e OfficeArt: equivalência, geometria composta, aparência e categorias nos três modos'
