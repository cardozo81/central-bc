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
function New-WordFixture([string]$Text='Prazo de 12 meses',[string]$Color='000000',[string]$Margin='1134',[string]$Author='Autor A',[switch]$Split,[switch]$Extra,[switch]$Unsupported,[string[]]$ContextParagraphs=@(),[switch]$EditProtected){
    $w='http://schemas.openxmlformats.org/wordprocessingml/2006/main'
    $r='http://schemas.openxmlformats.org/officeDocument/2006/relationships'
    $runs=if($Split){'<w:r><w:t xml:space="preserve">Prazo de </w:t></w:r><w:r><w:t>12 meses</w:t></w:r>'}else{'<w:r><w:t>'+$Text+'</w:t></w:r>'}
    $tail=if($Extra){'<w:p><w:r><w:t>Parágrafo novo</w:t></w:r></w:p>'}else{''}
    foreach($contextParagraph in $ContextParagraphs){$tail+='<w:p><w:r><w:t>'+$contextParagraph+'</w:t></w:r></w:p>'}
    if($Unsupported){$tail+='<w:altChunk r:id="rId9"/>'}
    $parts=[ordered]@{
        '[Content_Types].xml'='<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>'
        '_rels/.rels'='<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="doc" Type="'+$r+'/officeDocument" Target="word/document.xml"/><Relationship Id="meta" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/></Relationships>'
        'word/_rels/document.xml.rels'='<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="styles" Type="'+$r+'/styles" Target="styles.xml"/></Relationships>'
        'word/document.xml'='<w:document xmlns:w="'+$w+'" xmlns:r="'+$r+'"><w:body><w:tbl><w:tr><w:tc><w:p><w:pPr><w:pStyle w:val="Body"/></w:pPr>'+$runs+'</w:p></w:tc></w:tr></w:tbl>'+$tail+'<w:sectPr><w:pgMar w:left="'+$Margin+'"/></w:sectPr></w:body></w:document>'
        'word/styles.xml'='<w:styles xmlns:w="'+$w+'"><w:style w:styleId="Base" w:type="paragraph"><w:rPr><w:color w:val="'+$Color+'"/></w:rPr></w:style><w:style w:styleId="Body" w:type="paragraph"><w:basedOn w:val="Base"/></w:style></w:styles>'
        'docProps/core.xml'='<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:creator>'+$Author+'</dc:creator></cp:coreProperties>'
    }
    if($EditProtected){
        $parts['[Content_Types].xml']=$parts['[Content_Types].xml'].Replace('</Types>','<Override PartName="/word/settings.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"/></Types>')
        $parts['word/_rels/document.xml.rels']=$parts['word/_rels/document.xml.rels'].Replace('</Relationships>','<Relationship Id="settings" Type="'+$r+'/settings" Target="settings.xml"/></Relationships>')
        $parts['word/settings.xml']='<w:settings xmlns:w="'+$w+'"><w:documentProtection w:edit="readOnly" w:enforcement="1"/></w:settings>'
    }
    New-WordFixtureZip $parts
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
function New-LegacyDocFixture([string]$Text,[bool]$Protected=$false,[string]$Note='',[string]$Header='',
    [string]$Comment='',[int]$Margin=1134,[bool]$Bold=$false,[string]$Author='Autor A',[switch]$Deleted,[switch]$Table,[int]$ShapeX=0,[int]$ShapeId=1000,[string]$Picture64='',[switch]$EncryptedOpenXml,[int]$TableCellWidth=0,[switch]$MergedCell,[switch]$AnchoredPicture,[int]$InheritedFontHalfPoints=0,[string]$FontFamily='',[int]$FontIndex=0,[int]$WmfMapMode=0,[int]$ListStart=-1,[byte]$ListMarker=0,[string]$BoxText='',[int]$BoxBreak=-1,[switch]$BoxGroup,[switch]$ReusableBoxSentinel,[switch]$BoxReverse,[switch]$BoxBroken,[int]$GroupScale=0,[int]$GroupRotation=0,[int]$StyleRowHeight=0,[int]$DirectRowHeight=0,[int]$FirstCellShade=-1,
    [int]$StyleConditionalShade=-1,[uint16]$TableCondition=4,[uint16]$TableLook=0x0680,[switch]$ConditionalBold,[int]$GroupFill=-1,[switch]$NoGroupFill,
    [byte]$FirstCellBorderColor=0){
    $inlinePicture=($Picture64 -and -not $AnchoredPicture) -or $WmfMapMode
    if($inlinePicture){$Text+=[char]1}
    $firstCellLength=$Text.Length+1
    if($TableCellWidth){$Text+=([string][char]7)+'Outra célula'+[char]7+[char]7}
    $storyText=$Text+$Note+$Header+$Comment+$BoxText
    $textOffset=if($storyText.Length -le 400){1000}else{3072}
    $wordSectors=[int][Math]::Max(8,[Math]::Ceiling(($textOffset+2*$storyText.Length)/512.0))
    $dataSectors=1+$wordSectors+16
    $fatSectors=[int][Math]::Ceiling($dataSectors/127.0)
    if($fatSectors -gt 109){throw 'Fixture DOC acima do limite do DIFAT no cabeçalho.'}
    $wordStart=1+$fatSectors
    $tableStart=$wordStart+$wordSectors
    $summaryStart=$tableStart+8
    $raw=[byte[]]::new((1+$dataSectors+$fatSectors)*512)
    function Write-WordU16([int]$Offset,[int]$Value){[BitConverter]::GetBytes([uint16]$Value).CopyTo($raw,$Offset)}
    function Write-WordI32([int]$Offset,[int]$Value){[BitConverter]::GetBytes($Value).CopyTo($raw,$Offset)}
    ([byte[]]@(208,207,17,224,161,177,26,225)).CopyTo($raw,0)
    Write-WordU16 26 3;Write-WordU16 28 65534;Write-WordU16 30 9;Write-WordU16 32 6
    Write-WordI32 44 $fatSectors;Write-WordI32 48 0;Write-WordI32 56 4096;Write-WordI32 60 -2;Write-WordI32 68 -2
    for($j=0;$j -lt 109;$j++){Write-WordI32 (76+4*$j) -1}
    $fatEntries=[int[]]::new(128*$fatSectors)
    for($j=0;$j -lt $fatEntries.Length;$j++){$fatEntries[$j]=-1}
    $fatEntries[0]=-2
    for($j=0;$j -lt $fatSectors;$j++){
        Write-WordI32 (76+4*$j) (1+$j)
        $fatEntries[1+$j]=-3
    }
    for($j=$wordStart;$j -lt ($summaryStart+8);$j++){
        $fatEntries[$j]=if($j -in @(($tableStart-1),($summaryStart-1),($summaryStart+7))){-2}else{$j+1}
    }
    for($j=0;$j -lt $fatEntries.Length;$j++){Write-WordI32 (1024+4*$j) $fatEntries[$j]}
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
    $firstStream=if($EncryptedOpenXml){'EncryptedPackage'}else{'WordDocument'}
    $secondStream=if($EncryptedOpenXml){'EncryptionInfo'}else{'0Table'}
    Write-CompoundDirectory 1 $firstStream 2 2 -1 $wordStart ($wordSectors*512)
    Write-CompoundDirectory 2 $secondStream 2 3 -1 $tableStart 4096
    $assetStream=if($inlinePicture){'Data'}else{([string][char]5)+'SummaryInformation'}
    Write-CompoundDirectory 3 $assetStream 2 -1 -1 $summaryStart 4096
    $wordOffset=($wordStart+1)*512
    $tableOffset=($tableStart+1)*512
    Write-WordU16 $wordOffset 42476;Write-WordU16 ($wordOffset+2) 193
    if($Protected){Write-WordU16 ($wordOffset+10) 256}
    Write-WordU16 ($wordOffset+32) 14;Write-WordU16 ($wordOffset+62) 22
    Write-WordI32 ($wordOffset+76) $Text.Length
    Write-WordU16 ($wordOffset+152) 93
    Write-WordI32 ($wordOffset+418) 0;Write-WordI32 ($wordOffset+422) 21
    $raw[$tableOffset]=2;Write-WordI32 ($tableOffset+1) 16
    Write-WordI32 ($tableOffset+9) $Text.Length
    Write-WordI32 ($tableOffset+15) $textOffset
    Write-WordI32 ($wordOffset+80) $Note.Length
    Write-WordI32 ($wordOffset+84) $Header.Length
    Write-WordI32 ($wordOffset+92) $Comment.Length
    Write-WordI32 ($wordOffset+100) $BoxText.Length
    Write-WordI32 ($tableOffset+9) $storyText.Length
    [Text.Encoding]::Unicode.GetBytes($storyText).CopyTo($raw,$wordOffset+$textOffset)
    function Write-FibPair([int]$Index,[int]$Fc,[int]$Lcb){
        Write-WordI32 ($wordOffset+154+8*$Index) $Fc
        Write-WordI32 ($wordOffset+158+8*$Index) $Lcb
    }
    if($Note){
        Write-FibPair 2 320 10
        Write-WordI32 ($tableOffset+320) 2
        Write-WordI32 ($tableOffset+324) $Text.Length
        Write-FibPair 3 64 8
        Write-WordI32 ($tableOffset+64) 0
        Write-WordI32 ($tableOffset+68) $Note.Length
    }
    if($Header){
        Write-FibPair 11 80 36
        # Six separator boundaries precede the first page-header boundary.
        Write-WordI32 ($tableOffset+108) $Header.Length
        Write-WordI32 ($tableOffset+112) ($Header.Length+2)
    }
    if($Comment){
        Write-FibPair 5 120 8
        Write-WordI32 ($tableOffset+124) $Comment.Length
    }
    Write-FibPair 6 144 20
    Write-WordI32 ($tableOffset+148) $Text.Length
    Write-WordI32 ($tableOffset+154) 1950
    Write-WordU16 ($wordOffset+1950) 4
    Write-WordU16 ($wordOffset+1952) 0xb021
    Write-WordU16 ($wordOffset+1954) $Margin
    Write-FibPair 12 192 12
    Write-WordI32 ($tableOffset+192) $textOffset
    Write-WordI32 ($tableOffset+196) ($textOffset+2*$storyText.Length)
    Write-WordI32 ($tableOffset+200) 4
    $page=$wordOffset+2048
    Write-WordI32 $page $textOffset
    Write-WordI32 ($page+4) ($textOffset+2*$storyText.Length)
    $raw[$page+8]=120
    $raw[$page+240]=if($Deleted){6}elseif($inlinePicture){9}elseif($FontFamily){7}else{3}
    Write-WordU16 ($page+241) 0x0835
    $raw[$page+243]=[byte]$Bold
    $raw[$page+511]=1
    if($Deleted){Write-WordU16 ($page+244) 0x0800;$raw[$page+246]=1}
    if($inlinePicture){Write-WordU16 ($page+244) 0x6a03;Write-WordI32 ($page+246) 0}
    if($FontFamily){
        Write-WordU16 ($page+244) 0x4a4f;Write-WordU16 ($page+246) $FontIndex
        $fontTable=$tableOffset+1536
        Write-WordU16 $fontTable ($FontIndex+1)
        $entry=$fontTable+4
        for($font=0;$font -le $FontIndex;$font++){
            $name=if($font -eq $FontIndex){$FontFamily}else{'Outra fonte'}
            $fontBytes=[Text.Encoding]::Unicode.GetBytes($name+[char]0)
            $raw[$entry]=[byte](39+$fontBytes.Length)
            $fontBytes.CopyTo($raw,$entry+40)
            $entry+=40+$fontBytes.Length
        }
        Write-FibPair 15 1536 ($entry-$fontTable)
    }
    if($Table -or $TableCellWidth){
        Write-FibPair 13 224 12
        Write-WordI32 ($tableOffset+224) $textOffset
        Write-WordI32 ($tableOffset+228) ($textOffset+2*$storyText.Length)
        Write-WordI32 ($tableOffset+232) 5
        $pap=$wordOffset+2560
        Write-WordI32 $pap $textOffset
        Write-WordI32 ($pap+4) ($textOffset+2*$storyText.Length)
        $raw[$pap+8]=120
        $raw[$pap+240]=3
        Write-WordU16 ($pap+241) 0
        Write-WordU16 ($pap+243) 0x2416
        $raw[$pap+245]=1
        $raw[$pap+511]=1
        if($TableCellWidth){
            Write-WordI32 ($pap+4) ($textOffset+2*$firstCellLength)
            Write-WordI32 ($pap+8) ($textOffset+2*($Text.Length-1))
            Write-WordI32 ($pap+12) ($textOffset+2*$Text.Length)
            $raw[$pap+16]=120
            $raw[$pap+29]=120
            $raw[$pap+42]=150
            $raw[$pap+300]=30
            Write-WordU16 ($pap+303) 0x2416
            $raw[$pap+305]=1
            Write-WordU16 ($pap+306) 0x2417
            $raw[$pap+308]=1
            Write-WordU16 ($pap+309) 0xd608
            Write-WordU16 ($pap+311) 48
            $raw[$pap+313]=2
            Write-WordU16 ($pap+316) $TableCellWidth
            Write-WordU16 ($pap+318) ($TableCellWidth+900)
            if($MergedCell){Write-WordU16 ($pap+320) 64}
            if($FirstCellBorderColor){
                ([byte[]]@(8,1,$FirstCellBorderColor,0)).CopyTo($raw,$pap+324)
            }
            if($StyleRowHeight -or $DirectRowHeight -or $FirstCellShade -ge 0 -or $StyleConditionalShade -ge 0){
                $extra=[Collections.Generic.List[byte]]::new()
                if($StyleRowHeight -or $StyleConditionalShade -ge 0){
                    $styleBytes=[Collections.Generic.List[byte]]::new()
                    if($StyleRowHeight){
                        $styleBytes.AddRange([byte[]]@(0x07,0x94))
                        $styleBytes.AddRange([BitConverter]::GetBytes([uint16]$StyleRowHeight))
                    }
                    if($StyleConditionalShade -ge 0){
                        $region=[Collections.Generic.List[byte]]::new()
                        $region.AddRange([BitConverter]::GetBytes($TableCondition))
                        $region.AddRange([byte[]]@(0x87,0xd6,10,255,255,255,255))
                        $region.AddRange([BitConverter]::GetBytes($StyleConditionalShade))
                        $region.AddRange([byte[]]@(0,0))
                        if($ConditionalBold){$region.AddRange([byte[]]@(0x35,0x08,1))}
                        $styleBytes.AddRange([byte[]]@(0x6a,0xd6,$region.Count))
                        $styleBytes.AddRange($region.ToArray())
                        $extra.AddRange([byte[]]@(0x0a,0x74,0,0))
                        $extra.AddRange([BitConverter]::GetBytes($TableLook))
                    }
                    $paddedStyle=$styleBytes.Count+($styleBytes.Count%2)
                    Write-FibPair 1 1024 (40+$paddedStyle)
                    $sheet=$tableOffset+1024
                    Write-WordU16 $sheet 18
                    Write-WordU16 ($sheet+2) 2
                    Write-WordU16 ($sheet+4) 10
                    Write-WordU16 ($sheet+22) (16+$paddedStyle)
                    Write-WordU16 ($sheet+26) 65523
                    Write-WordU16 ($sheet+28) 1
                    Write-WordU16 ($sheet+38) $styleBytes.Count
                    $styleBytes.ToArray().CopyTo($raw,$sheet+40)
                    $extra.AddRange([byte[]]@(0x3a,0x56,1,0))
                }
                if($DirectRowHeight){
                    $extra.AddRange([byte[]]@(0x07,0x94))
                    $extra.AddRange([BitConverter]::GetBytes([uint16]$DirectRowHeight))
                }
                if($FirstCellShade -ge 0){
                    $extra.AddRange([byte[]]@(0x12,0xd6,10,255,255,255,255))
                    $extra.AddRange([BitConverter]::GetBytes($FirstCellShade))
                    $extra.AddRange([byte[]]@(0,0))
                }
                $original=[byte[]]$raw[($pap+301)..($pap+359)]
                $newLength=$original.Length+$extra.Count
                $payload=$pap+301
                if($newLength % 2){
                    $raw[$pap+300]=[byte](($newLength+1)/2)
                }else{
                    $raw[$pap+300]=0
                    $raw[$pap+301]=[byte]($newLength/2)
                    $payload++
                }
                $original.CopyTo($raw,$payload)
                $extra.ToArray().CopyTo($raw,$payload+$original.Length)
            }
            $raw[$pap+511]=3
        }
    }
    if($ShapeX){
        Write-FibPair 40 256 34
        Write-WordI32 ($tableOffset+260) $Text.Length
        Write-WordI32 ($tableOffset+264) $ShapeId
        Write-WordI32 ($tableOffset+268) $ShapeX
        Write-WordI32 ($tableOffset+272) 200
        Write-WordI32 ($tableOffset+276) ($ShapeX+300)
        Write-WordI32 ($tableOffset+280) 600
    }
    if($InheritedFontHalfPoints){
        # Default paragraph style inherits the character UPX from its parent.
        Write-FibPair 1 1024 68
        $sheet=$tableOffset+1024
        Write-WordU16 $sheet 18
        Write-WordU16 ($sheet+2) 2
        Write-WordU16 ($sheet+4) 10
        Write-WordU16 ($sheet+20) 20
        Write-WordU16 ($sheet+24) 17
        Write-WordU16 ($sheet+26) 2
        Write-WordU16 ($sheet+36) 2
        Write-WordU16 ($sheet+42) 24
        Write-WordU16 ($sheet+44) 4094
        Write-WordU16 ($sheet+46) 65521
        Write-WordU16 ($sheet+48) 2
        Write-WordU16 ($sheet+58) 2
        Write-WordU16 ($sheet+62) 4
        Write-WordU16 ($sheet+64) 0x4a43
        Write-WordU16 ($sheet+66) $InheritedFontHalfPoints
    }
    function New-OfficeArtFixtureRecord([int]$Id,[int]$Options,[byte[]]$Payload){
        $record=[byte[]]::new(8+$Payload.Length)
        [BitConverter]::GetBytes([uint16]$Options).CopyTo($record,0)
        [BitConverter]::GetBytes([uint16]$Id).CopyTo($record,2)
        [BitConverter]::GetBytes([int]$Payload.Length).CopyTo($record,4)
        $Payload.CopyTo($record,8)
        return ,$record
    }
    if($AnchoredPicture){
        $png=[Convert]::FromBase64String($Picture64)
        $tags=[byte[]]::new(17);$tags[16]=255
        $blip=New-OfficeArtFixtureRecord 0xf01e 0x6e00 ($tags+$png)
        $store=New-OfficeArtFixtureRecord 0xf007 0x0062 ([byte[]]::new(36)+$blip)
        $group=New-OfficeArtFixtureRecord 0xf000 15 (New-OfficeArtFixtureRecord 0xf001 31 $store)
        $shapeHeader=New-OfficeArtFixtureRecord 0xf00a 2 ([BitConverter]::GetBytes($ShapeId)+[byte[]]::new(4))
        $binding=New-OfficeArtFixtureRecord 0xf00b 19 ([byte[]]@(4,65,1,0,0,0))
        $shape=New-OfficeArtFixtureRecord 0xf004 15 ($shapeHeader+$binding)
        $drawing=New-OfficeArtFixtureRecord 0xf002 15 $shape
        $officeArt=[byte[]]($group+[byte]0+$drawing)
        Write-FibPair 50 512 $officeArt.Length
        $officeArt.CopyTo($raw,$tableOffset+512)
    }
    if($ListStart -ge 0){
        Write-FibPair 73 1792 30
        $list=$tableOffset+1792
        Write-WordU16 $list 1
        Write-WordI32 ($list+2) 427
        $raw[$list+28]=1
        Write-WordI32 ($list+30) 1
        $raw[$list+34]=$ListMarker
        $raw[$list+36]=1
        Write-WordU16 ($list+58) 2
        Write-WordU16 ($list+62) 46
        Write-FibPair 74 1920 32
        $lfo=$tableOffset+1920
        Write-WordI32 $lfo 1
        Write-WordI32 ($lfo+4) 427
        $raw[$lfo+16]=1
        Write-WordI32 ($lfo+24) $ListStart
        Write-WordI32 ($lfo+28) 16
        Write-FibPair 13 224 12
        Write-WordI32 ($tableOffset+224) $textOffset
        Write-WordI32 ($tableOffset+228) ($textOffset+2*$storyText.Length)
        Write-WordI32 ($tableOffset+232) 5
        $pap=$wordOffset+2560
        Write-WordI32 $pap $textOffset
        Write-WordI32 ($pap+4) ($textOffset+2*$storyText.Length)
        $raw[$pap+8]=120
        $raw[$pap+240]=5
        Write-WordU16 ($pap+243) 0x460b
        Write-WordU16 ($pap+245) 1
        Write-WordU16 ($pap+247) 0x260a
        $raw[$pap+511]=1
    }
    if($BoxText -or $GroupScale){
        $art=New-OfficeArtFixtureRecord 0xf000 15 ([byte[]]@())
        $children=[Collections.Generic.List[byte]]::new()
        $base=$tableOffset+2576
        $shapeCount=if($BoxText){2}else{1}
        Write-FibPair 40 2576 (4+30*$shapeCount)
        Write-WordI32 ($base+4*$shapeCount) $Text.Length
        if($BoxText){
            if($ReusableBoxSentinel){
                Write-FibPair 56 2304 56
                Write-WordI32 ($tableOffset+2312) ($BoxText.Length+25)
                Write-WordI32 ($tableOffset+2316) 2
                Write-WordI32 ($tableOffset+2330) $ShapeId
                Write-WordI32 ($tableOffset+2338) -1
            }else{
                Write-FibPair 56 2304 30
                Write-WordI32 ($tableOffset+2312) 2
                Write-WordI32 ($tableOffset+2326) $ShapeId
            }
            Write-WordI32 ($tableOffset+2308) $BoxText.Length
            if($BoxBreak -ge 0){
                Write-FibPair 75 2368 24
                Write-WordI32 ($tableOffset+2372) $BoxBreak
                Write-WordI32 ($tableOffset+2376) $BoxText.Length
            }
        }
        for($i=0;$i -lt $shapeCount;$i++){
            $cp=2+2*$i
            $id=$ShapeId+$i
            $record=$base+4*($shapeCount+1)+26*$i
            Write-WordI32 ($base+4*$i) $cp
            Write-WordI32 $record $id
            Write-WordI32 ($record+4) (100+300*$i)
            Write-WordI32 ($record+8) 200
            Write-WordI32 ($record+12) (400+300*$i)
            Write-WordI32 ($record+16) 600
            $shapeHeader=New-OfficeArtFixtureRecord 0xf00a 2 ([BitConverter]::GetBytes($id)+[byte[]]::new(4))
            $properties=[byte[]]::new(6)
            if($BoxText){
                $seq=if($BoxReverse){1-$i}elseif($BoxBroken -and $i){3}else{$i}
                [BitConverter]::GetBytes([uint16]128).CopyTo($properties,0)
                [BitConverter]::GetBytes([int](65536+$seq)).CopyTo($properties,2)
                $option=New-OfficeArtFixtureRecord 0xf00b 19 $properties
                if($BoxGroup){
                    $rectangle=[byte[]]::new(16)
                    [BitConverter]::GetBytes([int](50*$i)).CopyTo($rectangle,0)
                    [BitConverter]::GetBytes([int](50*($i+1))).CopyTo($rectangle,8)
                    [BitConverter]::GetBytes([int]100).CopyTo($rectangle,12)
                    $option+=New-OfficeArtFixtureRecord 0xf00f 0 $rectangle
                }
                $children.AddRange([byte[]](New-OfficeArtFixtureRecord 0xf004 15 ($shapeHeader+$option)))
            }else{
                $rect=[byte[]]::new(16)
                [BitConverter]::GetBytes([int](100*$GroupScale)).CopyTo($rect,8)
                [BitConverter]::GetBytes([int](100*$GroupScale)).CopyTo($rect,12)
                $groupBounds=New-OfficeArtFixtureRecord 0xf009 1 $rect
                [BitConverter]::GetBytes([uint16]4).CopyTo($properties,0)
                [BitConverter]::GetBytes([int]($GroupRotation*65536)).CopyTo($properties,2)
                $option=New-OfficeArtFixtureRecord 0xf00b 19 $properties
                $rootShape=New-OfficeArtFixtureRecord 0xf004 15 ($groupBounds+$shapeHeader+$option)
                $childHead=New-OfficeArtFixtureRecord 0xf00a 2 ([BitConverter]::GetBytes([int]($id+1))+[byte[]]::new(4))
                [BitConverter]::GetBytes([int](50*$GroupScale)).CopyTo($rect,8)
                $childAnchor=New-OfficeArtFixtureRecord 0xf00f 0 $rect
                $childOptions=[byte[]]@()
                if($GroupFill -ge 0){
                    $fill=[byte[]](@(0x81,0x01)+[BitConverter]::GetBytes($GroupFill))
                    if($NoGroupFill){$fill+=[byte[]]@(0xbf,0x01,0,0,16,0)}
                    $childOptions=New-OfficeArtFixtureRecord 0xf00b (($fill.Length/6)*16+3) $fill
                }
                $childShape=New-OfficeArtFixtureRecord 0xf004 15 ($childHead+$childOptions+$childAnchor)
                $children.AddRange([byte[]](New-OfficeArtFixtureRecord 0xf003 15 ($rootShape+$childShape)))
            }
        }
        $shapes=$children.ToArray()
        if($BoxGroup){
            $groupId=[int]($ShapeId+100)
            Write-FibPair 40 2576 34
            Write-WordI32 ($base+4) $Text.Length
            Write-WordI32 ($base+8) $groupId
            Write-WordI32 ($base+12) 100
            Write-WordI32 ($base+16) 200
            Write-WordI32 ($base+20) 400
            Write-WordI32 ($base+24) 600
            $rectangle=[byte[]]::new(16)
            [BitConverter]::GetBytes([int]100).CopyTo($rectangle,8)
            [BitConverter]::GetBytes([int]100).CopyTo($rectangle,12)
            $coordinates=New-OfficeArtFixtureRecord 0xf009 1 $rectangle
            $top=New-OfficeArtFixtureRecord 0xf00a 2 ([BitConverter]::GetBytes($groupId)+[byte[]]::new(4))
            $group=New-OfficeArtFixtureRecord 0xf004 15 ($coordinates+$top)
            $shapes=New-OfficeArtFixtureRecord 0xf003 15 ($group+$shapes)
        }
        $drawing=New-OfficeArtFixtureRecord 0xf002 15 $shapes
        $officeArt=[byte[]]($art+[byte]0+$drawing)
        Write-FibPair 50 512 $officeArt.Length
        $officeArt.CopyTo($raw,$tableOffset+512)
    }
    $assetOffset=($summaryStart+1)*512
    if($inlinePicture){
        $blipPayload=if($WmfMapMode){
            # METAHEADER followed by META_SETMAPMODE and META_EOF.
            $metafile=[Collections.Generic.List[byte]]::new()
            foreach($value in @(1,9,768,16,0,0,4,0,0,4,0,259,$WmfMapMode,3,0,0)){
                $metafile.AddRange([BitConverter]::GetBytes([uint16]$value))
            }
            $metaHeader=[byte[]]::new(50)
            [BitConverter]::GetBytes([int]$metafile.Count).CopyTo($metaHeader,16)
            [BitConverter]::GetBytes([int]$metafile.Count).CopyTo($metaHeader,44)
            $metaHeader[48]=254;$metaHeader[49]=254
            ,([byte[]]($metaHeader+$metafile.ToArray()))
        }else{
            $tags=[byte[]]::new(17);$tags[16]=255
            ,([byte[]]($tags+[Convert]::FromBase64String($Picture64)))
        }
        Write-WordI32 $assetOffset (84+$blipPayload.Length)
        Write-WordU16 ($assetOffset+4) 68
        Write-WordU16 ($assetOffset+6) 100
        Write-WordU16 ($assetOffset+28) 450
        Write-WordU16 ($assetOffset+30) 600
        Write-WordU16 ($assetOffset+32) 1000
        Write-WordU16 ($assetOffset+34) 1000
        Write-WordU16 ($assetOffset+68) 15
        Write-WordU16 ($assetOffset+70) 0xf004
        if($WmfMapMode){
            Write-WordU16 ($assetOffset+76) 0x2160
            Write-WordU16 ($assetOffset+78) 0xf01b
        }else{
            Write-WordU16 ($assetOffset+76) 0x6e00
            Write-WordU16 ($assetOffset+78) 0xf01e
        }
        Write-WordI32 ($assetOffset+80) $blipPayload.Length
        $blipPayload.CopyTo($raw,$assetOffset+84)
    }else{
        $authorBytes=[Text.Encoding]::Unicode.GetBytes($Author+[char]0)
        Write-WordU16 $assetOffset 65534;Write-WordI32 ($assetOffset+24) 1;Write-WordI32 ($assetOffset+44) 48
        Write-WordI32 ($assetOffset+48) (24+$authorBytes.Length)
        Write-WordI32 ($assetOffset+52) 1
        Write-WordI32 ($assetOffset+56) 4;Write-WordI32 ($assetOffset+60) 16
        Write-WordI32 ($assetOffset+64) 31;Write-WordI32 ($assetOffset+68) ($Author.Length+1)
        $authorBytes.CopyTo($raw,$assetOffset+72)
    }
    return ,$raw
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
$encryptedDocx=Compare-BcCapturedWord $base (New-LegacyDocFixture 'Envelope DOCX' -EncryptedOpenXml)
Assert-Word ($encryptedDocx.status -ceq 'Incompleto' -and $encryptedDocx.rows.Count -eq 0 -and ($encryptedDocx.diagnostics -join '') -match 'DOCX criptografado') 'Encrypted DOCX envelope is recognized explicitly without opening its payload'
$editableComparison=Compare-BcCapturedWord $base (New-WordFixture -Text 'Prazo de 24 meses' -EditProtected)
Assert-Word ($editableComparison.status -ceq 'Disponível' -and $editableComparison.text -eq 1 -and
    @($editableComparison.rows|Where-Object {$_.category -ceq 'Metadados' -and $_.location -ceq 'Proteção de edição' -and $_.b -ceq 'readOnly'}).Count -eq 1) 'Edit restriction is metadata and keeps text comparison complete'
$workbookLimits=New-BcWordLimits
$envelope=New-LegacyDocFixture 'Envelope' -EncryptedOpenXml
$token=[Threading.CancellationToken]::None
$encryptedWorkbook=Compare-BcCapturedWorkbook -Path 'locked.xlsx' -A $envelope -B $envelope -Limits $workbookLimits -CancellationToken $token
Assert-Word ($encryptedWorkbook.status -ceq 'Inconclusive' -and $encryptedWorkbook.blockingSide -ceq 'A/B' -and
    $encryptedWorkbook.diagnostic.StartsWith('OfficeProtected:') -and $encryptedWorkbook.rows.Count -eq 0) 'Protected XLSX envelope is detected by its two streams'
$emptyDocx=Compare-BcCapturedWord $base ([byte[]]@())
Assert-Word ($emptyDocx.status -ceq 'Incompleto' -and ($emptyDocx.diagnostics -join '') -match 'B:.*vazios') 'Empty DOCX is unavailable with an explicit reason'
$outer=New-WordFixtureZip @{ 'interno.zip'=(New-WordFixtureZip @{'teste.docx'=$base}) }
$extracted=Read-BcWordMemberChain $outer @('interno.zip','teste.docx') 'A' (New-BcWordLimits) ([Threading.CancellationToken]::None)
Assert-Word ([Convert]::ToBase64String($extracted) -ceq [Convert]::ToBase64String($base)) 'DOCX dentro de ZIP aninhado'
Write-Host 'PASS DOCX verified OPC reading, runs, text, tables, inherited styles, margins, modes, metadata, unilateral, partial and nested ZIP'

$docA=New-LegacyDocFixture 'Prazo de 12 meses'
$docB=New-LegacyDocFixture 'Prazo de 24 meses'
$doc=Compare-BcCapturedWord -A $docA -B $docB -Format doc
Assert-Word ($doc.text -eq 1 -and $doc.structure -eq 0 -and $doc.status -ceq 'Incompleto') ('DOC projections: '+($doc.diagnostics -join '; '))
$protected=Compare-BcCapturedWord -A (New-LegacyDocFixture 'Protegido' $true) -B $docB -Format doc
Assert-Word ($protected.status -ceq 'Incompleto' -and $protected.rows.Count -eq 0) 'Encrypted legacy DOC unavailable rather than equal'
$nestedDoc=New-WordFixtureZip @{ 'interno.zip'=(New-WordFixtureZip @{'teste.doc'=$docA}) }
$docFromZip=Read-BcWordMemberChain $nestedDoc @('interno.zip','teste.doc') 'A' (New-BcWordLimits) ([Threading.CancellationToken]::None)
Assert-Word ((Compare-BcCapturedWord $docFromZip $docB -Format doc).text -eq 1) 'DOC inside nested ZIP uses verified legacy extraction'
Assert-Word ((Compare-BcCapturedWord -A $docA -HasB $false -Format doc).text -eq 1) 'One-sided legacy DOC keeps available text'
Assert-Word ((Compare-BcCapturedWord $docA ([byte[]]@(1,2,3)) -Format doc).rows.Count -eq 0) 'Corrupt DOC does not create evidence of equality'
Write-Host 'PASS DOC legacy piece table, encrypted and corrupt DOC rejection, unilateral evidence and nested ZIP'

function New-WordNoteFixture([int]$Id,[string]$Note,[switch]$Broken){
    $w='http://schemas.openxmlformats.org/wordprocessingml/2006/main'
    $r='http://schemas.openxmlformats.org/officeDocument/2006/relationships'
    $reference=if($Broken){$Id+1}else{$Id}
    New-WordFixtureZip @{
        '[Content_Types].xml'='<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/footnotes.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footnotes+xml"/></Types>'
        '_rels/.rels'='<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="doc" Type="'+$r+'/officeDocument" Target="word/document.xml"/></Relationships>'
        'word/_rels/document.xml.rels'='<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="notes" Type="'+$r+'/footnotes" Target="footnotes.xml"/></Relationships>'
        'word/document.xml'='<w:document xmlns:w="'+$w+'"><w:body><w:p><w:r><w:t>Texto</w:t><w:footnoteReference w:id="'+$reference+'"/></w:r></w:p></w:body></w:document>'
        'word/footnotes.xml'='<w:footnotes xmlns:w="'+$w+'"><w:footnote w:type="separator" w:id="-1"><w:p><w:r><w:separator/></w:r></w:p></w:footnote><w:footnote w:id="'+$Id+'"><w:p><w:r><w:footnoteRef/><w:t>'+$Note+'</w:t></w:r></w:p></w:footnote></w:footnotes>'
    }
}
$noteA=New-WordNoteFixture 1 'Primeira nota'
$noteDiff=Compare-BcCapturedWord $noteA (New-WordNoteFixture 3 'Segunda nota')
Assert-Word ($noteDiff.text -eq 1 -and $noteDiff.structure -eq 0 -and $noteDiff.rows[0].location -match 'referência em Corpo 1 / parágrafo 1') 'DOCX notes keep reference context independently of XML IDs'
Assert-Word ((Compare-BcCapturedWord $noteA (New-WordNoteFixture 3 'Primeira nota')).rows.Count -eq 0) 'Note renumbering is equivalent'
Assert-Word ((Compare-BcCapturedWord $noteA (New-WordNoteFixture 3 'Primeira nota' -Broken)).status -ceq 'Incompleto') 'Unresolved note reference is diagnosed'
Write-Host 'PASS DOCX note reference, meaningful content change, identifier normalization and dangling reference'

$drawingBase=New-WordDrawingFixture
$geometry=Compare-BcCapturedWord $drawingBase (New-WordDrawingFixture -X 92000)
Assert-Word ($geometry.text -eq 0 -and $geometry.structure -eq 1 -and $geometry.rows[0].previewA -and $geometry.rows[0].previewB) ('Position and verified PNG preview: '+($geometry.diagnostics -join '; '))
$caption=Compare-BcCapturedWord $drawingBase (New-WordDrawingFixture -Caption 'Rótulo B')
Assert-Word ($caption.text -eq 1 -and $caption.structure -eq 0) 'Text inside shape without shifting its geometry'
$link=Compare-BcCapturedWord $drawingBase (New-WordDrawingFixture -Link 'https://example.invalid/b')
Assert-Word ($link.text -eq 0 -and $link.structure -eq 1 -and $link.rows[0].b -match 'invalid/b') 'External link is compared as a literal destination'
Write-Host 'PASS Word shape movement, embedded text, verified image preview and inert hyperlink destination'

$regionA=New-LegacyDocFixture -Text 'Texto igual' -Note 'Nota A' -Header 'Cabeçalho A' -Comment 'Comentário A'
$regionB=New-LegacyDocFixture -Text 'Texto igual' -Note 'Nota B' -Header 'Cabeçalho B' -Comment 'Comentário B'
$regions=Compare-BcCapturedWord $regionA $regionB -Format doc
Assert-Word ($regions.text -eq 2 -and $regions.metadata -eq 1 -and $regions.structure -eq 0) ('DOC stories/comments: '+($regions.diagnostics -join '; '))
$onlyMargin=Compare-BcCapturedWord $docA (New-LegacyDocFixture -Text 'Prazo de 12 meses' -Margin 1701) -Format doc
Assert-Word ($onlyMargin.structure -eq 1 -and $onlyMargin.text -eq 0 -and $onlyMargin.rows[0].b -match '1701') 'DOC section margin'
$onlyBold=Compare-BcCapturedWord $docA (New-LegacyDocFixture -Text 'Prazo de 12 meses' -Bold $true) -Format doc
Assert-Word ($onlyBold.structure -eq 1 -and $onlyBold.text -eq 0 -and $onlyBold.rows[0].b -match 'Negrito: sim') 'DOC CHPX formatting'
$authorOnly=Compare-BcCapturedWord $docA (New-LegacyDocFixture -Text 'Prazo de 12 meses' -Author 'Autor B') -Format doc
Assert-Word ($authorOnly.metadata -eq 1 -and $authorOnly.structure -eq 0 -and $authorOnly.text -eq 0) 'DOC author is administrative'
$legacyMixed=Compare-BcCapturedWord $docA (New-LegacyDocFixture -Text 'Prazo de 24 meses' -Bold $true) -Format doc
Assert-Word (@(Select-BcWordEvidence $legacyMixed 'Texto').Count -eq 1 -and @(Select-BcWordEvidence $legacyMixed 'Estrutura').Count -eq 1) 'DOC mixed changes use shared modes'
Assert-Word (@($regions.rows|Where-Object {$_.location -match 'referência no caractere 3 do corpo'}).Count -eq 1) 'DOC footnote reference preserves body CP'
Write-Host 'PASS DOC auxiliary stories, notes, comments, headers, SEPX margins, CHPX formatting, summary metadata and shared modes'

$revisionView=[CentralBC.Comparator.LegacyWord]::Observe((New-LegacyDocFixture -Text 'Rascunho excluído' -Deleted),16MB,[Threading.CancellationToken]::None)
Assert-Word ($revisionView.Stories[0].Text -eq '' -and $revisionView.Metadata['Revisoes registradas'] -match 'Rascunho excluído') 'DOC tracked deletion excluded from visible text'
$fldA=[string][char]19+' HYPERLINK "https://example.invalid/a" '+[char]20+'Consulta'+[char]21
$fldB=$fldA.Replace('invalid/a','invalid/b')
$docLink=Compare-BcCapturedWord (New-LegacyDocFixture -Text $fldA) (New-LegacyDocFixture -Text $fldB) -Format doc
Assert-Word ($docLink.text -eq 0 -and $docLink.structure -eq 1 -and $docLink.rows[0].b -match 'invalid/b') 'DOC field result and literal hyperlink destination'
$docTable=Compare-BcCapturedWord $docA (New-LegacyDocFixture -Text 'Prazo de 12 meses' -Table) -Format doc
Assert-Word ($docTable.structure -eq 1 -and $docTable.text -eq 0 -and $docTable.rows[0].b -match 'Em tabela') 'DOC paragraph table flag is structural'

$docCells=New-LegacyDocFixture -Text 'Prazo de 12 meses' -TableCellWidth 1600
$cellOnly=Compare-BcCapturedWord $docCells (New-LegacyDocFixture -Text 'Prazo de 24 meses' -TableCellWidth 1600) -Format doc
Assert-Word ($cellOnly.text -eq 1 -and $cellOnly.structure -eq 0 -and
    $cellOnly.rows[0].location -match 'Tabela 1 / Linha 1 / Coluna 1') 'DOC cell text keeps row and column context'
$geometryOnly=Compare-BcCapturedWord $docCells (New-LegacyDocFixture -Text 'Prazo de 12 meses' -TableCellWidth 2400 -MergedCell) -Format doc
Assert-Word ($geometryOnly.text -eq 0 -and $geometryOnly.structure -eq 1 -and
    $geometryOnly.rows[0].b -match '2400 twips' -and $geometryOnly.rows[0].b -match 'Mesclagem vertical: início') 'DOC cell geometry and vertical merge are structural'
Write-Host 'PASS DOC table cell identity, width and vertical merge'

$inheritedA=New-LegacyDocFixture -Text 'Prazo de 12 meses' -InheritedFontHalfPoints 22
$inheritedB=New-LegacyDocFixture -Text 'Prazo de 12 meses' -InheritedFontHalfPoints 28
$inheritedModel=Compare-BcCapturedWord $inheritedA $inheritedB -Format doc
Assert-Word ($inheritedModel.text -eq 0 -and $inheritedModel.structure -eq 1 -and
    $inheritedModel.rows[0].a -match '11 pt' -and $inheritedModel.rows[0].b -match '14 pt') ('DOC inherited character style: '+($inheritedModel.diagnostics -join '; '))
Write-Host 'PASS DOC inherited character style changes without textual differences'

$namedFont=New-LegacyDocFixture -Text 'Prazo de 12 meses' -FontFamily 'Fonte A'
$renumberedFont=Compare-BcCapturedWord $namedFont (
    New-LegacyDocFixture -Text 'Prazo de 12 meses' -FontFamily 'Fonte A' -FontIndex 1) -Format doc
$changedFont=Compare-BcCapturedWord $namedFont (
    New-LegacyDocFixture -Text 'Prazo de 12 meses' -FontFamily 'Fonte B') -Format doc
Assert-Word ($renumberedFont.rows.Count -eq 0 -and $changedFont.structure -eq 1 -and $changedFont.text -eq 0 -and
    $changedFont.rows[0].b -match 'Fonte B') 'DOC font names resolve independently of internal IDs'

$docShapeA=New-LegacyDocFixture -Text 'Rótulo' -ShapeX 100
$docShapeMove=Compare-BcCapturedWord $docShapeA (New-LegacyDocFixture -Text 'Rótulo' -ShapeX 220) -Format doc
Assert-Word ($docShapeMove.structure -eq 1 -and $docShapeMove.text -eq 0 -and $docShapeMove.rows[0].b -match 'X: 220; Y: 200; largura: 300') 'DOC shape movement with unchanged visible text'
$docShapeRenumber=Compare-BcCapturedWord $docShapeA (New-LegacyDocFixture -Text 'Rótulo' -ShapeX 100 -ShapeId 2000) -Format doc
Assert-Word ($docShapeRenumber.rows.Count -eq 0 -and $docShapeRenumber.status -ceq 'Incompleto') 'DOC shape ID changes preserve observed bounds without asserting completeness'
Write-Host 'PASS DOC anchored shape bounds and stable comparison across internal identifiers'

$imageA='iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNgqDgBAAG8AUGYBKi+AAAAAElFTkSuQmCC'
$imageB='iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGPYEsUAAALUAQ8nbtEJAAAAAElFTkSuQmCC'
$inlineDocA=New-LegacyDocFixture -Text 'Logotipo' -Picture64 $imageA
$inlineDocB=New-LegacyDocFixture -Text 'Logotipo' -Picture64 $imageB
$inlinePicture=Compare-BcCapturedWord $inlineDocA $inlineDocB -Format doc
Assert-Word ($inlinePicture.structure -eq 1 -and $inlinePicture.text -eq 0 -and $inlinePicture.rows[0].a -match '450' -and
    $inlinePicture.rows[0].previewA -ceq $imageA -and $inlinePicture.rows[0].previewB -ceq $imageB) ('Verified legacy inline image diff: '+($inlinePicture.diagnostics -join '; '))
Write-Host 'PASS DOC inline image content, dimensions and verified bilateral PNG preview'

$anchoredA=New-LegacyDocFixture -Text 'Imagem' -ShapeX 100 -Picture64 $imageA -AnchoredPicture
$anchoredB=New-LegacyDocFixture -Text 'Imagem' -ShapeX 100 -ShapeId 2000 -Picture64 $imageB -AnchoredPicture
$anchoredModel=Compare-BcCapturedWord $anchoredA $anchoredB -Format doc
Assert-Word ($anchoredModel.text -eq 0 -and $anchoredModel.structure -eq 1 -and
    $anchoredModel.rows[0].location -match 'Forma 1 / Imagem' -and
    $anchoredModel.rows[0].previewA -ceq $imageA -and $anchoredModel.rows[0].previewB -ceq $imageB) 'DOC floating image is bound to its shape, independent of internal IDs'
$anchoredMove=Compare-BcCapturedWord $anchoredA (
    New-LegacyDocFixture -Text 'Imagem' -ShapeX 220 -Picture64 $imageA -AnchoredPicture) -Format doc
Assert-Word ($anchoredMove.text -eq 0 -and $anchoredMove.structure -eq 1 -and
    $anchoredMove.rows[0].location -match 'Posicao e dimensoes' -and $anchoredMove.rows[0].previewB -ceq $imageA) 'DOC shape movement keeps image preview'
Write-Host 'PASS DOC floating image content, shape movement, verified preview and stable IDs'

$wmfA=New-LegacyDocFixture -Text 'Metarquivo' -WmfMapMode 1
$wmfB=New-LegacyDocFixture -Text 'Metarquivo' -WmfMapMode 8
$vectorDiff=Compare-BcCapturedWord $wmfA $wmfB -Format doc
Assert-Word ($vectorDiff.structure -eq 1 -and $vectorDiff.text -eq 0 -and
    $vectorDiff.rows[0].a -match 'Imagem WMF SHA-256:' -and -not $vectorDiff.rows[0].previewA) 'DOC WMF difference is preserved without a native preview'
Write-Host 'PASS DOC metafile payload evidence without rendering'

function New-WordSemanticFixture([int]$ListId=1,[int]$AbstractId=1,[string]$HeaderPart='header1.xml',[string]$HeaderText='Cabeçalho A',
    [string]$CellText='Prazo de 12 meses',[int]$Span=2,[switch]$ExtraRow){
    $word='http://schemas.openxmlformats.org/wordprocessingml/2006/main'
    $rel='http://schemas.openxmlformats.org/officeDocument/2006/relationships'
    $cell='<w:tc><w:tcPr><w:gridSpan w:val="'+$Span+'"/></w:tcPr><w:p><w:r><w:t>'+$CellText+'</w:t></w:r></w:p></w:tc>'
    $row=if($ExtraRow){'<w:tr><w:tc><w:p><w:r><w:t>Linha nova</w:t></w:r></w:p></w:tc></w:tr>'}else{''}
    $parts=[ordered]@{
        '[Content_Types].xml'='<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/'+$HeaderPart+'" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/><Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/></Types>'
        '_rels/.rels'='<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="doc" Type="'+$rel+'/officeDocument" Target="word/document.xml"/></Relationships>'
        'word/_rels/document.xml.rels'='<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="n" Type="'+$rel+'/numbering" Target="numbering.xml"/><Relationship Id="h" Type="'+$rel+'/header" Target="'+$HeaderPart+'"/></Relationships>'
        'word/numbering.xml'='<w:numbering xmlns:w="'+$word+'"><w:abstractNum w:abstractNumId="'+$AbstractId+'"><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/></w:lvl></w:abstractNum><w:num w:numId="'+$ListId+'"><w:abstractNumId w:val="'+$AbstractId+'"/></w:num></w:numbering>'
        'word/document.xml'='<w:document xmlns:w="'+$word+'" xmlns:r="'+$rel+'"><w:body><w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="'+$ListId+'"/></w:numPr></w:pPr><w:r><w:t>Primeiro item</w:t></w:r></w:p><w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="2000"/><w:gridCol w:w="2000"/></w:tblGrid>'+$row+'<w:tr>'+$cell+'</w:tr></w:tbl><w:sectPr><w:headerReference w:type="default" r:id="h"/></w:sectPr></w:body></w:document>'
    }
    $parts['word/'+$HeaderPart]='<w:hdr xmlns:w="'+$word+'"><w:p><w:r><w:t>'+$HeaderText+'</w:t></w:r></w:p></w:hdr>'
    New-WordFixtureZip $parts
}
function New-WordAlternateFixture([string]$Choice,[string]$Fallback,[switch]$Unknown){
    $namespace=if($Unknown){'urn:exemplo:desconhecido'}else{'http://schemas.microsoft.com/office/word/2010/wordprocessingShape'}
    $text='</w:t></w:r><mc:AlternateContent xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006" xmlns:cap="'+$namespace+'"><mc:Choice Requires="cap"><w:r><w:t>'+
        $Choice+'</w:t></w:r></mc:Choice><mc:Fallback><w:r><w:t>'+$Fallback+'</w:t></w:r></mc:Fallback></mc:AlternateContent><w:r><w:t>'
    New-WordFixture -Text $text
}
$alternate=New-WordAlternateFixture 'Visível' 'Reserva A'
$ignoredFallback=Compare-BcCapturedWord $alternate (New-WordAlternateFixture 'Visível' 'Reserva B')
Assert-Word ($ignoredFallback.status -ceq 'Disponível' -and $ignoredFallback.rows.Count -eq 0) 'DOCX ignores fallback when the supported choice is used'
$usedFallback=Compare-BcCapturedWord (New-WordAlternateFixture 'Ignorado' 'Reserva A' -Unknown) (
    New-WordAlternateFixture 'Ignorado' 'Reserva B' -Unknown)
Assert-Word ($usedFallback.text -eq 1 -and $usedFallback.structure -eq 0 -and $usedFallback.rows[0].b -ceq 'Reserva B') 'DOCX uses only the compatible fallback'

$semanticA=New-WordSemanticFixture
$semanticRename=Compare-BcCapturedWord $semanticA (New-WordSemanticFixture -ListId 15 -AbstractId 22 -HeaderPart 'header9.xml')
Assert-Word ($semanticRename.rows.Count -eq 0 -and $semanticRename.status -ceq 'Disponível') ('Renumbered lists or moved header parts generated a false change: '+($semanticRename.diagnostics -join '; '))
$headerOnly=Compare-BcCapturedWord $semanticA (New-WordSemanticFixture -HeaderText 'Cabeçalho B')
Assert-Word ($headerOnly.text -eq 1 -and $headerOnly.structure -eq 0 -and $headerOnly.rows[0].location -match 'Cabeçalho') 'DOCX header is separately located'
$mergedCell=Compare-BcCapturedWord $semanticA (New-WordSemanticFixture -CellText 'Prazo de 24 meses' -Span 1)
Assert-Word ($mergedCell.text -eq 1 -and $mergedCell.structure -eq 1 -and $mergedCell.rows[0].location -match 'Tabela 1 / Linha 1 / Coluna 1') 'Merged table geometry and literal cell text'
$rowInsertion=Compare-BcCapturedWord $semanticA (New-WordSemanticFixture -ExtraRow)
Assert-Word ($rowInsertion.text -eq 1 -and @($rowInsertion.rows|Where-Object { $_.category -eq 'Texto' -and $_.b -eq 'Linha nova' }).Count -eq 1) 'Inserted row preserves alignment of unchanged paragraph'
Assert-Word ($rowInsertion.structure -eq 0) 'Insertion does not shift the properties of the following merged cell'
Write-Host 'PASS DOC revisions, fields, hyperlinks and table flags; DOCX list normalization, headers, merged cells and inserted rows'

$moveContext=@('Contexto A','Contexto B')
$moveDocx=Compare-BcCapturedWord (New-WordFixture -Text 'Destino único' -ContextParagraphs $moveContext) (
    New-WordFixture -Text 'Contexto A' -ContextParagraphs @('Contexto B','Destino único'))
$paragraphBreak=[string][char]13
$moveDoc=Compare-BcCapturedWord (New-LegacyDocFixture -Text (@('Destino único')+$moveContext -join $paragraphBreak)) (
    New-LegacyDocFixture -Text ($moveContext+@('Destino único') -join $paragraphBreak)) -Format doc
foreach($moves in @($moveDocx,$moveDoc)){
    Assert-Word (@($moves.rows|Where-Object {$_.category -ceq 'Texto' -and $_.change -ceq 'Deslocado' -and $_.a -ceq 'Destino único'}).Count -eq 1) 'Unique Word block displacement'
}
Write-Host 'PASS unique DOCX and DOC displacement using the shared alignment'

$repeatText='Cláusula padrão para todos os contratos'
$editedRepeat='Cláusula padrão para todos os aditivos'
$original='Revisar o prazo mensal do contrato em 12 meses'
$modified='Revisar o prazo mensal do contrato em 24 meses'
$anchor1='Referência inicial do documento'
$anchor2='Encerramento da primeira parte'
$anchor3='Encerramento da segunda parte'
$anchor4='Apêndice com informações adicionais'
foreach($format in @('docx','doc')){
    function New-WordAlignmentFixture([string[]]$Paragraphs){
        if($format -ceq 'doc'){
            return ,(New-LegacyDocFixture -Text ($Paragraphs -join [string][char]13))
        }
        return ,(New-WordFixture -Text $Paragraphs[0] -ContextParagraphs @($Paragraphs|Select-Object -Skip 1))
    }
    $repeatA=New-WordAlignmentFixture @($anchor1,$repeatText,$anchor2,$repeatText,$anchor3)
    $repeatB=New-WordAlignmentFixture @($anchor1,$repeatText,$anchor2,$editedRepeat,$anchor3)
    $aligned=Compare-BcCapturedWord $repeatA $repeatB -Format $format
    Assert-Word ($aligned.text -eq 1 -and $aligned.rows[0].location -match 'parágrafo 4' -and
        $aligned.rows[0].change -ceq 'Substituído') ('Repeated occurrence ' + $format)
    $identical=Compare-BcCapturedWord $repeatA $repeatA -Format $format
    Assert-Word ($identical.rows.Count -eq 0) ('Identical repetitions ' + $format)
    $moveA=New-WordAlignmentFixture @($anchor1,$original,$anchor2,$anchor3,$anchor4)
    $moveB=New-WordAlignmentFixture @($anchor1,$anchor2,$anchor3,$modified,$anchor4)
    $aligned=Compare-BcCapturedWord $moveA $moveB -Format $format
    Assert-Word ($aligned.text -eq 1 -and $aligned.rows[0].change -ceq 'Deslocado' -and
        $aligned.rows[0].a -ceq $original -and $aligned.rows[0].b -ceq $modified) ('Moved and edited ' + $format)
    $secondOriginal='Enviar os relatórios trimestrais para revisão no dia 15'
    $secondModified='Enviar os relatórios trimestrais para revisão no dia 22'
    $moveA=New-WordAlignmentFixture @($anchor1,$original,$secondOriginal,$anchor4)
    $moveB=New-WordAlignmentFixture @($anchor1,$secondModified,$modified,$anchor4)
    $aligned=Compare-BcCapturedWord $moveA $moveB -Format $format
    Assert-Word ($aligned.text -eq 2 -and @($aligned.rows|Where-Object {$_.change -ceq 'Deslocado'}).Count -eq 2) (
        'Two edited paragraphs reordered between the same anchors ' + $format)
    $long=@($anchor1)+(@($repeatText)*350)+@($anchor4)
    $longA=New-WordAlignmentFixture $long
    $long[175]=$editedRepeat
    $longB=New-WordAlignmentFixture $long
    Assert-Word ((Compare-BcCapturedWord $longA $longB -Format $format).text -eq 1) ('Long repeated document ' + $format)
}
$wholeWord=[CentralBC.Comparator.WordAlignment]::WordSpans('Prazo trimestral','Prazo semestral',$true)
Assert-Word ($wholeWord.Count -eq 1 -and $wholeWord[0].Start -eq 6 -and $wholeWord[0].Length -eq 10) 'Inline highlight retains the whole edited word'
Write-Host 'PASS repeated occurrence, moved-and-edited blocks, long repeated documents and word-level highlights'

# Build both sides before timing to exclude fixture generation from extraction.
$process=[Diagnostics.Process]::GetCurrentProcess()
try{
    foreach($format in @('docx','doc')){
        foreach($characters in @(48,8000,80000)){
            $context=@()
            for($remaining=$characters;$remaining -gt 0;$remaining-=1000){$context+='z'*[Math]::Min($remaining,1000)}
            if($format -ceq 'doc'){
                $payload=([string][char]13)+($context -join [string][char]13)
                $a=New-LegacyDocFixture -Text ('Prazo de 12 meses'+$payload) -Note 'Nota' -Header 'Cabeçalho' -Table
                $b=New-LegacyDocFixture -Text ('Prazo de 24 meses'+$payload) -Note 'Nota' -Header 'Cabeçalho' -Table -Bold $true
            }else{
                $a=New-WordFixture -Extra -ContextParagraphs $context
                $b=New-WordFixture -Text 'Prazo de 24 meses' -Extra -Color 'AA0011' -ContextParagraphs $context
            }
            $model=Compare-BcCapturedWord $a $b -Format $format
            Assert-Word ($model.text -eq 1 -and $model.structure -ge 1) ('Word benchmark fixture '+$format+' '+$characters+': '+($model.diagnostics -join '; '))
            $filterClock=[Diagnostics.Stopwatch]::StartNew()
            for($iteration=0;$iteration -lt 10;$iteration++){
                foreach($mode in @('Todas','Texto','Estrutura')){ $null=Select-BcWordEvidence $model $mode }
            }
            $filterClock.Stop()
            $process.Refresh()
            $phaseData=[ordered]@{
                format=$format;characters=$characters;combinedBytes=$a.Length+$b.Length
                extractionMs=[Math]::Round($model.extractionMs,2);comparisonMs=[Math]::Round($model.comparisonMs,2)
                projections30Ms=[Math]::Round($filterClock.Elapsed.TotalMilliseconds,2)
                processPeakMiB=[Math]::Round($process.PeakWorkingSet64/1MB,1)
            }|ConvertTo-Json -Compress
            if($env:GITHUB_ACTIONS){Write-Host "::notice title=Word documentary benchmark::$phaseData"}
            else{Write-Host "Word benchmark $phaseData"}
        }
    }
}finally{$process.Dispose()}
