# WordprocessingML evidence. Reuses the verified OPC package reader used by Excel.
function Test-BcWordPath([string]$Path) {
    [IO.Path]::GetExtension($Path) -iin @('.doc','.docx')
}
function New-BcWordLimits {
    @{MaxZipEntries=4096;MaxZipEntryBytes=16MB;MaxZipTotalBytes=64MB;MaxXmlBytes=8MB;MaxXmlCharacters=8MB;ZipBudget=@{entriesA=4096;entriesB=4096;bytesA=96MB;bytesB=96MB}}
}
function Get-BcWordPropertyText($Node) {
    if ($null -eq $Node) { return }
    if($Node.LocalName -cin @('b','bCs','i','iCs','strike','dstrike','caps','smallCaps','vanish','rtl','keepNext','keepLines','pageBreakBefore','widowControl')){
        $value=$Node.GetAttribute('val',$Node.NamespaceURI)
        $state=if($value -cin @('0','false','off')){'0'}else{'1'}
        '{0}.val = {1}' -f $Node.LocalName,$state
        return
    }
    foreach ($attribute in @($Node.Attributes | Sort-Object LocalName)) {
        if ($attribute.LocalName -notmatch '^(rsid|paraId|textId|id$)' -and $attribute.NamespaceURI -ne 'http://www.w3.org/2000/xmlns/') {
            '{0} = {1}' -f ($Node.LocalName+'.'+$attribute.LocalName),$attribute.Value
        }
    }
    $children=@($Node.ChildNodes | Where-Object {$_ -is [Xml.XmlElement] -and $_.LocalName -notmatch '(Change$|^rStyle$|^pStyle$|^numId$|^abstractNumId$|^nfcMacAtCleanup$)'})
    if ($Node.LocalName -notin @('tblGrid','cols','tabs')) { $children=@($children | Sort-Object LocalName) }
    if (-not $Node.Attributes.Count -and -not $children.Count) { $Node.LocalName }
    foreach ($child in $children) {
        foreach ($property in @(Get-BcWordPropertyText $child)) { $Node.LocalName+'/'+$property }
    }
}
function Add-BcWordProperties($Map,$Node) {
    foreach($property in @(Get-BcWordPropertyText $Node)){
        $separator=$property.IndexOf(' = ',[StringComparison]::Ordinal)
        if($separator -lt 0){$Map[$property]='sim'}
        else{$Map[$property.Substring(0,$separator)]=$property.Substring($separator+3)}
    }
}
function Get-BcWordStyleChain($Styles,[string]$Id,$Ns,$Warnings) {
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $chain=[Collections.Generic.Stack[object]]::new()
    while($Id){
        if(-not $seen.Add($Id) -or $seen.Count -gt 32 -or -not $Styles.ContainsKey($Id)){
            [void]$Warnings.Add('Estilo herdado indisponível ou cíclico.');break
        }
        $style=$Styles[$Id]
        $chain.Push($style)
        $base=$style.SelectSingleNode('w:basedOn',$Ns)
        $Id=if($base){$base.GetAttribute('val',$Ns.LookupNamespace('w'))}else{''}
    }
    $chain.ToArray()
}
function Format-BcWordProperties($Map) {
    (@($Map.Keys | Sort-Object | ForEach-Object {$_ + ': ' + $Map[$_]}) -join "`n")
}
function Select-BcWordMarkupBranch($Document,$Namespaces,$Warnings,[Threading.CancellationToken]$Token) {
    $supported=@(
        'http://schemas.openxmlformats.org/wordprocessingml/2006/main',
        'http://schemas.openxmlformats.org/drawingml/2006/main',
        'http://schemas.openxmlformats.org/drawingml/2006/picture',
        'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing',
        'http://schemas.microsoft.com/office/word/2010/wordprocessingShape',
        'http://schemas.microsoft.com/office/word/2010/wordprocessingGroup'
    )
    foreach($alternate in @($Document.SelectNodes('//mc:AlternateContent',$Namespaces))){
        $Token.ThrowIfCancellationRequested()
        if($alternate.SelectSingleNode('ancestor::*[last()]') -ne $Document.DocumentElement){continue}
        $selected=$null
        foreach($choice in $alternate.SelectNodes('mc:Choice',$Namespaces)){
            $required=$choice.GetAttribute('Requires').Trim()
            if(-not $required){continue}
            $unknown=@($required -split '\s+' | Where-Object { $choice.GetNamespaceOfPrefix($_) -cnotin $supported })
            if(-not $unknown.Count){$selected=$choice;break}
        }
        if($null -eq $selected){$selected=$alternate.SelectSingleNode('mc:Fallback',$Namespaces)}
        if($null -eq $selected){[void]$Warnings.Add('Conteúdo alternativo sem representação compatível.')}
        foreach($branch in @($alternate.ChildNodes)){
            if($branch -ne $selected){[void]$alternate.RemoveChild($branch)}
        }
    }
}

function Read-BcWordSide([byte[]]$Bytes,$Limits,[Threading.CancellationToken]$Token,[string]$Side) {
    if([CentralBC.Comparator.LegacyWord]::IsEncryptedOpenXml($Bytes,16MB,$Token)){
        throw 'DOCX criptografado ou protegido por senha de abertura.'
    }
    $package=Open-BcComparisonPackage $Bytes $Limits.MaxZipEntries $Limits.MaxZipEntryBytes $Limits.MaxZipTotalBytes $Limits.ZipBudget $Side $Token
    try {
        $word='http://schemas.openxmlformats.org/wordprocessingml/2006/main'
        $rel='http://schemas.openxmlformats.org/officeDocument/2006/relationships'
        $types=Read-BcWorkbookXml $package '[Content_Types].xml' $Limits $Token
        $rootRels=Get-BcWorkbookRels (Read-BcWorkbookXml $package '_rels/.rels' $Limits $Token) ''
        $office=@($rootRels.Values | Where-Object type -CEQ ($rel+'/officeDocument'))
        if($office.Count -ne 1){throw 'O pacote deve conter uma relação única de documento Word.'}
        $main=Get-BcWorkbookRelatedPart $office[0] 'officeDocument'
        $mainType=@($types.DocumentElement.ChildNodes | Where-Object {
            $_ -is [Xml.XmlElement] -and $_.LocalName -ceq 'Override' -and $_.GetAttribute('PartName') -ceq ('/'+$main) -and
              $_.GetAttribute('ContentType') -ceq 'application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml'})
        if($mainType.Count -ne 1){throw 'Tipo de documento DOCX não reconhecido ou ambíguo.'}
        $doc=Read-BcWorkbookXml $package $main $Limits $Token
        if($doc.DocumentElement.NamespaceURI -cne $word -or $doc.DocumentElement.LocalName -cne 'document'){throw 'WordprocessingML não reconhecido.'}
        $ns=[Xml.XmlNamespaceManager]::new($doc.NameTable)
        $ns.AddNamespace('w',$word);$ns.AddNamespace('r',$rel)
        $ns.AddNamespace('wp','http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing')
        $ns.AddNamespace('a','http://schemas.openxmlformats.org/drawingml/2006/main')
        $ns.AddNamespace('mc','http://schemas.openxmlformats.org/markup-compatibility/2006')
        $ns.AddNamespace('v','urn:schemas-microsoft-com:vml')
        $ns.AddNamespace('asvg','http://schemas.microsoft.com/office/drawing/2016/SVG/main')
        $warnings=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $blocks=[Collections.Generic.List[object]]::new()
        $facts=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
        $metadata=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
        $styles=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        $assets=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        $previewBudget=1MB
        $parts=[Collections.Generic.List[object]]::new()
        $parts.Add([pscustomobject]@{name=$main;label='Corpo';doc=$doc})

        function Get-BcWordPartRels([string]$Part){
            $slash=$Part.LastIndexOf('/')
            $path=if($slash -ge 0){$Part.Substring(0,$slash+1)+'_rels/'+$Part.Substring($slash+1)+'.rels'}else{'_rels/'+$Part+'.rels'}
            if($package.index.ContainsKey($path)){return ,(Get-BcWorkbookRels (Read-BcWorkbookXml $package $path $Limits $Token) $Part)}
            return ,([Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal))
        }

        $rels=Get-BcWordPartRels $main
        $defaults=$null;$defaultStyle='';$textUnits=0
        $numbering=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
        $loadedParts=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        [void]$loadedParts.Add($main)
        foreach($entry in @($rels.Values | Sort-Object type,target)){
            $kind=$entry.type.Substring($entry.type.LastIndexOf('/')+1)
            if($kind -notin @('styles','header','footer','footnotes','endnotes','comments','numbering','settings','theme')){continue}
            try{
                $part=Get-BcWorkbookRelatedPart $entry $kind
                if(-not $loadedParts.Add($part)){continue}
                if($loadedParts.Count -gt 256){throw 'Limite de partes documentais.'}
                $partDoc=Read-BcWorkbookXml $package $part $Limits $Token
            }
            catch{[void]$warnings.Add(('Parte '+$kind+' indisponível.'));continue}
            switch($kind){
                'styles' {
                    $defaults=$partDoc.SelectSingleNode('/w:styles/w:docDefaults',$ns)
                    foreach($style in $partDoc.SelectNodes('/w:styles/w:style',$ns)){
                        $id=$style.GetAttribute('styleId',$word)
                        if(-not $id -or $styles.ContainsKey($id)){[void]$warnings.Add('Identificador de estilo ausente ou repetido.');continue}
                        $styles.Add($id,$style)
                        if($style.GetAttribute('default',$word) -in @('1','true') -and $style.GetAttribute('type',$word) -eq 'paragraph'){$defaultStyle=$id}
                    }
                }
                {$_ -in @('header','footer','footnotes','endnotes')} {
                    $label=switch($kind){'header'{'Cabeçalho'} 'footer'{'Rodapé'} 'footnotes'{'Notas de rodapé'} 'endnotes'{'Notas finais'}}
                    # Header/footer attachment is described separately by section.
                    $parts.Add([pscustomobject]@{name=$part;label=$label;doc=$partDoc})
                }
                'comments' {
                    $metadata['Comentários registrados']=(@($partDoc.SelectNodes('//w:comment',$ns) | ForEach-Object {
                        $_.GetAttribute('author',$word)+': '+(@($_.SelectNodes('.//w:t',$ns)|ForEach-Object InnerText) -join '')
                    }) -join "`n")
                }
                'numbering' {
                    $abstract=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
                    foreach($definition in $partDoc.SelectNodes('/w:numbering/w:abstractNum',$ns)){
                        $id=$definition.GetAttribute('abstractNumId',$word)
                        if(-not $id -or $abstract.ContainsKey($id)){[void]$warnings.Add('Modelo de lista duplicado ou sem índice.');continue}
                        $abstract.Add($id,(@($definition.SelectNodes('w:lvl',$ns) | ForEach-Object {Get-BcWordPropertyText $_}) -join '; '))
                    }
                    foreach($list in $partDoc.SelectNodes('/w:numbering/w:num',$ns)){
                        $id=$list.GetAttribute('numId',$word)
                        $target=$list.SelectSingleNode('w:abstractNumId',$ns)
                        if(-not $id -or $numbering.ContainsKey($id) -or -not $target -or -not $abstract.ContainsKey($target.GetAttribute('val',$word))){
                            [void]$warnings.Add('Referência de lista inválida ou não resolvida.');continue
                        }
                        $overrides=@($list.SelectNodes('w:lvlOverride',$ns) | ForEach-Object {Get-BcWordPropertyText $_})
                        $numbering.Add($id,(@($abstract[$target.GetAttribute('val',$word)])+$overrides -join '; '))
                    }
                }
                'settings' {
                    if($partDoc.SelectSingleNode('//w:documentProtection',$ns)){[void]$warnings.Add('Documento com proteção registrada.')}
                }
                'theme' {
                    $themeText=@($partDoc.SelectNodes('//*[local-name()="clrScheme" or local-name()="fontScheme"]') |
                        ForEach-Object { Get-BcWordPropertyText $_ })
                    $facts['Paleta e fontes do tema']=$themeText -join "`n"
                }
            }
        }
        foreach($entry in $rootRels.Values){
            if($entry.type -notmatch '/(core-properties|extended-properties|custom-properties)$' -or $entry.mode -eq 'External'){continue}
            try{
                $metaPath=Resolve-BcWorkbookPart '' $entry.target
                $meta=Read-BcWorkbookXml $package $metaPath $Limits $Token
                foreach($property in $meta.DocumentElement.ChildNodes){
                    if($property -is [Xml.XmlElement]){$metadata[$property.LocalName]=$property.InnerText}
                }
            }catch{[void]$warnings.Add('Metadados administrativos incompletos.')}
        }

        foreach($story in $parts){ Select-BcWordMarkupBranch $story.doc $ns $warnings $Token }
        $partCounts=@{}
        $noteReferences=@{
            footnote=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
            endnote=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        }
        $noteOrder=@{
            footnote=[Collections.Generic.List[string]]::new()
            endnote=[Collections.Generic.List[string]]::new()
        }
        $resolvedNotes=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $storyOrder=@($parts|Where-Object {$_.doc.DocumentElement.LocalName -cnotin @('footnotes','endnotes')})+
            @($parts|Where-Object {$_.doc.DocumentElement.LocalName -cin @('footnotes','endnotes')})
        foreach($story in $storyOrder){
            $Token.ThrowIfCancellationRequested()
            $partCounts[$story.label]=1+[int]$partCounts[$story.label]
            $storyLabel=$story.label+' '+$partCounts[$story.label]
            $storyRels=if($story.name -ceq $main){$rels}else{Get-BcWordPartRels $story.name}
            $geometryIndex=0;$sectionIndex=0;$tableIndex=0
            $cellPaths=[Collections.Generic.Dictionary[Xml.XmlNode,string]]::new()
            $cellGeometry=[Collections.Generic.Dictionary[Xml.XmlNode,string]]::new()
            $seenCell=[Collections.Generic.HashSet[Xml.XmlNode]]::new()
            foreach($item in $story.doc.SelectNodes('//w:sectPr[not(ancestor::w:sectPrChange)] | //w:tbl',$ns)){
                $Token.ThrowIfCancellationRequested()
                if(++$geometryIndex -gt 20000){throw 'Limite de estrutura do DOCX excedido.'}
                if($item.LocalName -ceq 'sectPr'){
                    $sectionIndex++
                    $sectionKey=$storyLabel+' / Seção '+$sectionIndex
                    foreach($property in @($item.SelectNodes('w:*[not(self::w:headerReference or self::w:footerReference or self::w:sectPrChange)]',$ns))){
                        $facts[$sectionKey+' / '+$property.LocalName]=(@(Get-BcWordPropertyText $property) -join "`n")
                    }
                    foreach($reference in $item.SelectNodes('w:headerReference | w:footerReference',$ns)){
                        $id=$reference.GetAttribute('id',$rel)
                        if(-not $storyRels.ContainsKey($id)){[void]$warnings.Add('Cabeçalho ou rodapé sem relacionamento válido.');continue}
                        $binding=$storyRels[$id]
                        if($binding.mode -eq 'External'){[void]$warnings.Add('Cabeçalho ou rodapé externo não consultado.');continue}
                        $target=Resolve-BcWorkbookPart $binding.base $binding.target
                        $region=@($parts | Where-Object name -CEQ $target)
                        if($region.Count -ne 1){[void]$warnings.Add('Cabeçalho ou rodapé não encontrado.');continue}
                        # Associate the role to the same numbered story shown in the comparison.
                        $peerNumber=0
                        foreach($peer in $parts){
                            if($peer.label -ceq $region[0].label){$peerNumber++}
                            if($peer.name -ceq $target){break}
                        }
                        $facts[$sectionKey+' / '+$region[0].label+' '+$reference.GetAttribute('type',$word)]=$region[0].label+' '+$peerNumber
                    }
                    continue
                }
                $tableIndex++
                $tableKey='Tabela '+$tableIndex
                $geometry=@($item.SelectNodes('w:tblPr | w:tblGrid',$ns) | ForEach-Object {Get-BcWordPropertyText $_})
                $facts[$storyLabel+' / '+$tableKey]=$geometry -join "`n"
                $rowIndex=0
                foreach($row in $item.SelectNodes('w:tr',$ns)){
                    if(++$geometryIndex -gt 20000){throw 'Limite de estrutura do DOCX excedido.'}
                    $rowIndex++
                    $rowKey=$tableKey+' / Linha '+$rowIndex
                    $rowGeometry=@(Get-BcWordPropertyText ($row.SelectSingleNode('w:trPr',$ns)))
                    $skip=$row.SelectSingleNode('w:trPr/w:gridBefore',$ns)
                    $column=1
                    if($skip){
                        $gridBefore=0
                        if([int]::TryParse($skip.GetAttribute('val',$word),[ref]$gridBefore) -and $gridBefore -ge 0 -and $gridBefore -lt 1024){$column+=$gridBefore}
                    }
                    foreach($cell in $row.SelectNodes('w:tc',$ns)){
                        if(++$geometryIndex -gt 20000){throw 'Limite de estrutura do DOCX excedido.'}
                        $cellKey=$rowKey+' / Coluna '+$column
                        $cellPaths.Add($cell,$cellKey)
                        $properties=@(Get-BcWordPropertyText ($cell.SelectSingleNode('w:tcPr',$ns)))
                        $cellGeometry.Add($cell,(($rowGeometry+$properties) -join "`n"))
                        $spanNode=$cell.SelectSingleNode('w:tcPr/w:gridSpan',$ns)
                        $span=1
                        if($spanNode -and (-not [int]::TryParse($spanNode.GetAttribute('val',$word),[ref]$span) -or $span -lt 1 -or $span -gt 1024)){
                            [void]$warnings.Add('Junção horizontal de célula inválida.');$span=1
                        }
                        $column+=$span
                    }
                }
            }
            $paragraphIndex=0
            $paragraphs=$story.doc.SelectNodes('//w:p[not(ancestor::w:del or ancestor::w:moveFrom)]',$ns)
            $noteKind=switch($story.doc.DocumentElement.LocalName){ 'footnotes'{'footnote'} 'endnotes'{'endnote'} }
            $noteLocations=[Collections.Generic.Dictionary[Xml.XmlNode,string]]::new()
            if($noteKind){
                $definitions=[Collections.Generic.Dictionary[string,Xml.XmlNode]]::new([StringComparer]::Ordinal)
                foreach($definition in $story.doc.SelectNodes("/w:${noteKind}s/w:$noteKind",$ns)){
                    $type=$definition.GetAttribute('type',$word)
                    if($type -and $type -cne 'normal'){continue}
                    $id=$definition.GetAttribute('id',$word)
                    if(-not $id -or $definitions.ContainsKey($id)){
                        [void]$warnings.Add('Identificador de nota ausente ou repetido.');continue
                    }
                    $definitions.Add($id,$definition)
                }
                $paragraphs=@(foreach($id in $noteOrder[$noteKind]){
                    if(-not $definitions.ContainsKey($id)){continue}
                    $definition=$definitions[$id]
                    $reference=$noteReferences[$noteKind][$id]
                    [void]$resolvedNotes.Add($noteKind+'/'+$id)
                    $noteLocations.Add($definition,('Nota {0} · referência em {1}' -f $reference.number,$reference.position))
                    foreach($paragraph in $definition.SelectNodes('.//w:p[not(ancestor::w:del or ancestor::w:moveFrom)]',$ns)){$paragraph}
                })
            }
            foreach($p in $paragraphs){
                $Token.ThrowIfCancellationRequested()
                if($blocks.Count -ge 12000){throw 'Limite de parágrafos do DOCX excedido.'}
                $paragraphIndex++
                $regionKey=$storyLabel
                if($noteKind){
                    $note=$p.SelectSingleNode("ancestor::w:${noteKind}[1]",$ns)
                    if($note -and $noteLocations.ContainsKey($note)){$regionKey+=' / '+$noteLocations[$note]}
                }
                $cell=$p.SelectSingleNode('ancestor::w:tc[1]',$ns)
                if($cell -and $cellPaths.ContainsKey($cell)){$regionKey+=' / '+$cellPaths[$cell]}
                $position=$regionKey+' / parágrafo '+$paragraphIndex
                if(-not $noteKind){
                    foreach($reference in $p.SelectNodes('.//w:footnoteReference | .//w:endnoteReference',$ns)){
                        if(-not [object]::ReferenceEquals($p,$reference.SelectSingleNode('ancestor::w:p[1]',$ns)) -or
                            $reference.SelectSingleNode('ancestor::w:del | ancestor::w:moveFrom',$ns)){continue}
                        $kind=$reference.LocalName.Replace('Reference','')
                        $id=$reference.GetAttribute('id',$word)
                        if(-not $id){[void]$warnings.Add('Referência de nota sem identificador.');continue}
                        if(-not $noteReferences[$kind].ContainsKey($id)){
                            $noteOrder[$kind].Add($id)
                            $noteReferences[$kind].Add($id,[pscustomobject]@{number=$noteOrder[$kind].Count;position=$position})
                        }
                    }
                }
                $pStyle=$p.SelectSingleNode('w:pPr/w:pStyle',$ns)
                $styleId=if($pStyle){$pStyle.GetAttribute('val',$word)}else{$defaultStyle}
                $chain=@(Get-BcWordStyleChain $styles $styleId $ns $warnings)
                $paragraphProps=@{};$baseRun=@{}
                if($defaults){
                    Add-BcWordProperties $paragraphProps ($defaults.SelectSingleNode('w:pPrDefault/w:pPr',$ns))
                    Add-BcWordProperties $baseRun ($defaults.SelectSingleNode('w:rPrDefault/w:rPr',$ns))
                }
                foreach($style in $chain){
                    Add-BcWordProperties $paragraphProps ($style.SelectSingleNode('w:pPr',$ns))
                    Add-BcWordProperties $baseRun ($style.SelectSingleNode('w:rPr',$ns))
                }
                Add-BcWordProperties $paragraphProps ($p.SelectSingleNode('w:pPr',$ns))
                $listProperties=$p.SelectSingleNode('w:pPr/w:numPr',$ns)
                if(-not $listProperties){
                    foreach($style in $chain){
                        $candidate=$style.SelectSingleNode('w:pPr/w:numPr',$ns)
                        if($candidate){$listProperties=$candidate}
                    }
                }
                if($listProperties){
                    $num=$listProperties.SelectSingleNode('w:numId',$ns)
                    if($num){
                        $listId=$num.GetAttribute('val',$word)
                        if($numbering.ContainsKey($listId)){$paragraphProps['Lista']=$numbering[$listId]}
                        elseif($listId -ne '0'){[void]$warnings.Add('Lista aplicada sem modelo verificável.')}
                    }
                }
                $text=[Text.StringBuilder]::new()
                $runs=[Collections.Generic.List[object]]::new()
                $layout=[Collections.Generic.List[string]]::new()
                if($cell -and $cellGeometry.ContainsKey($cell) -and $seenCell.Add($cell) -and $cellGeometry[$cell]){
                    $layout.Add($cellGeometry[$cell])
                }
                $objectCount=0;$preview=$null
                foreach($node in $p.SelectNodes('.//w:t | .//w:tab | .//w:br | .//w:cr | .//w:drawing | .//w:pict | .//w:hyperlink',$ns)){
                    $owner=$node.SelectSingleNode('ancestor::w:p[1]',$ns)
                    if(-not [object]::ReferenceEquals($p,$owner) -or $node.SelectSingleNode('ancestor::w:del | ancestor::w:moveFrom',$ns)){continue}
                    if($node.LocalName -in @('drawing','pict','hyperlink')){
                        $objectCount++
                        $shape=if($node.LocalName -eq 'hyperlink'){'Hyperlink'}else{'Objeto'}
                        $props=@($node.SelectNodes('.//wp:anchor | .//wp:inline | .//a:xfrm | .//a:solidFill | .//a:ln | .//a:prstGeom | .//a:srcRect | .//v:shape | .//v:rect | .//v:oval',$ns) | ForEach-Object {
                            # Keep geometry, excluding object identifiers and embedded DrawingML text.
                            if($_.NamespaceURI -eq $ns.LookupNamespace('a') -and $_.LocalName -ne 'xfrm'){Get-BcWordPropertyText $_}
                            foreach($name in @('rot','flipH','flipV','behindDoc','relativeHeight','layoutInCell','allowOverlap')){
                                if($_.HasAttribute($name)){$name+' = '+$_.GetAttribute($name)}
                            }
                            if($_.NamespaceURI -eq 'urn:schemas-microsoft-com:vml'){
                                @($_.GetAttribute('style') -split ';'|ForEach-Object {$_.Trim()}|
                                    Where-Object {$_ -match '^(left|top|width|height|position|rotation|z-index|margin-left|margin-top):'}|Sort-Object)
                            }
                            @($_.SelectNodes('wp:positionH | wp:positionV | wp:extent | wp:effectExtent | a:off | a:ext',$ns) |
                                ForEach-Object {Get-BcWordPropertyText $_; if($_.InnerText.Trim()){$_.InnerText.Trim()}})
                        })
                        $targets=@(foreach($linked in @($node)+@($node.SelectNodes('.//a:blip | .//asvg:svgBlip | .//v:imagedata',$ns))){
                            $linkId=$linked.GetAttribute('id',$rel)
                            if(-not $linkId){$linkId=$linked.GetAttribute('embed',$rel)}
                            if(-not $linkId){$linkId=$linked.GetAttribute('link',$rel)}
                            if(-not $linkId){continue}
                            if(-not $storyRels.ContainsKey($linkId)){[void]$warnings.Add('Relacionamento de objeto não resolvido.');continue}
                            $binding=$storyRels[$linkId]
                            if($binding.mode -eq 'External'){$binding.target;continue}
                            try{
                                $asset=Resolve-BcWorkbookPart $binding.base $binding.target
                                if($binding.type.EndsWith('/image')){
                                    if(-not $assets.ContainsKey($asset)){
                                        if(-not $package.index.ContainsKey($asset)){throw 'Imagem ausente.'}
                                        $imageEntry=$package.index[$asset]
                                        $capture=[CentralBC.Comparator.RasterPreview]::IsCandidate($asset) -and $imageEntry.record.Length -le [Math]::Min($previewBudget,128KB)
                                        $image=Read-BcVerifiedPackageEntry $imageEntry $Limits.MaxZipEntryBytes $Token $capture
                                        $raster=if($capture){
                                            $previewBudget-=$image.bytes.Length
                                            [CentralBC.Comparator.RasterPreview]::Capture($image.bytes,$Side,128KB,$Token)
                                        }
                                        $assets.Add($asset,[pscustomobject]@{hash=$image.sha256;raster=$raster})
                                    }
                                    $assetEvidence=$assets[$asset]
                                    if($null -eq $preview -and $assetEvidence.raster.status -ceq 'Captured'){
                                        $preview=$assetEvidence.raster.base64
                                    }
                                    'Imagem '+[IO.Path]::GetExtension($asset).TrimStart('.').ToUpperInvariant()+' SHA-256: '+$assetEvidence.hash
                                }else{$asset}
                            }catch{[void]$warnings.Add('Imagem ou vínculo interno indisponível.')}
                        })
                        $anchor=if($node.LocalName -eq 'hyperlink'){$node.GetAttribute('anchor',$word)}else{''}
                        $layout.Add((@($shape+' '+$objectCount)+$props+$targets+@($anchor) -join '; '))
                        continue
                    }
                    $value=switch($node.LocalName){'tab'{"`t"} 'br'{"`n"} 'cr'{"`n"} default {$node.InnerText}}
                    if(-not $value.Length){continue}
                    $run=$node.SelectSingleNode('ancestor::w:r[1]',$ns)
                    $map=$baseRun.Clone()
                    if($run){
                        $rStyle=$run.SelectSingleNode('w:rPr/w:rStyle',$ns)
                        if($rStyle){
                            foreach($style in @(Get-BcWordStyleChain $styles ($rStyle.GetAttribute('val',$word)) $ns $warnings)){
                                Add-BcWordProperties $map ($style.SelectSingleNode('w:rPr',$ns))
                            }
                        }
                        Add-BcWordProperties $map ($run.SelectSingleNode('w:rPr',$ns))
                    }
                    $hidden=($map['rPr/vanish'] -eq 'sim') -or ($map['rPr/vanish.val'] -in @('1','true','on'))
                    if($hidden){continue}
                    $signature=Format-BcWordProperties $map
                    if($runs.Count -and $runs[$runs.Count-1].format -ceq $signature){$runs[$runs.Count-1].length+=$value.Length}
                    else{$runs.Add([pscustomobject]@{start=$text.Length;length=$value.Length;format=$signature})}
                    [void]$text.Append($value)
                    if($text.Length -gt 65536){throw 'Limite de texto por parágrafo excedido.'}
                }
                $textUnits+=$text.Length
                if($textUnits -gt 2MB){throw 'Limite cumulativo de texto do DOCX excedido.'}
                $format=Format-BcWordProperties $paragraphProps
                $blocks.Add([pscustomobject]@{location=$position;story=$storyLabel;text=$text.ToString();format=$format;runs=$runs.ToArray();objects=($layout -join "`n");preview=$preview})
            }
            $recorded=@($story.doc.SelectNodes('//w:del | //w:ins | //w:moveFrom | //w:moveTo',$ns))
            if($recorded.Count){
                $metadata['Revisões / '+$storyLabel]=(@($recorded | ForEach-Object {
                    $_.LocalName+' · '+$_.GetAttribute('author',$word)+' · '+(@($_.SelectNodes('.//w:t | .//w:delText',$ns)|ForEach-Object InnerText) -join '')
                }) -join "`n")
            }
            if($story.doc.SelectSingleNode('//w:altChunk | //w:object | //w:subDoc | //w:control | //w:pict | //w:smartTag | //*[local-name()="chart" or local-name()="oMath"] | //w:dataBinding',$ns)){
                [void]$warnings.Add('O documento contém objetos legados, conteúdo vinculado ou controles com interpretação limitada.')
            }
        }
        if($resolvedNotes.Count -ne ($noteOrder.footnote.Count+$noteOrder.endnote.Count)){
            [void]$warnings.Add('Uma ou mais referências de nota não apontam para conteúdo legível.')
        }
        [pscustomobject]@{blocks=$blocks.ToArray();facts=$facts;factPreviews=$null;metadata=$metadata;warnings=@($warnings)}
    } finally {$package.archive.Dispose()}
}

function ConvertTo-BcWordPropertyLabel([string]$Value) {
    $names=@{
        pgMar='Margens';left='esquerda';right='direita';top='superior';bottom='inferior'
        pgSz='Página';orient='orientação';cols='Colunas';jc='Alinhamento';spacing='Espaçamento'
        rFonts='Fontes';color='Cor';sz='Tamanho da fonte';b='Negrito';i='Itálico'
        pBdr='Borda do parágrafo';tblBorders='Borda da tabela';tcBorders='Borda da célula'
        shd='Sombreamento';tblW='Largura da tabela';tcW='Largura da célula';extent='Dimensões'
        positionH='Posição horizontal';positionV='Posição vertical';posOffset='Deslocamento'
    }
    $lines=foreach($line in ($Value -split "`n")){
        if($line -match '^(pgMar|pgSz)\.([A-Za-z]+) = (-?\d+)$'){
            $property=$Matches[1];$key=$Matches[2];$twips=$Matches[3]
            $label=if($names.ContainsKey($key)){$names[$key]}else{$key}
            '{0} · {1}: {2:0.##} cm ({3} twips)' -f $names[$property],$label,([double]$twips*2.54/1440),$twips
            continue
        }
        $tokens=$line -split '(?=[/\.])|(?<=[/\.])'
        if($line -match '^(pPr|rPr|pgSz|tblPr|tcPr|trPr|tblGrid)[/.]'){
            for($i=0;$i -lt $tokens.Count;$i++){if($names.ContainsKey($tokens[$i])){$tokens[$i]=$names[$tokens[$i]]}}
        }
        $tokens -join ''
    }
    $lines -join "`n"
}
function New-BcWordRow([string]$Category,[string]$Change,[string]$Location,[string]$A,[string]$B) {
    if($Category -ceq 'Estrutura'){$A=ConvertTo-BcWordPropertyLabel $A;$B=ConvertTo-BcWordPropertyLabel $B}
    [pscustomobject]@{category=$Category;change=$Change;location=$Location;a=$A;b=$B}
}
function Add-BcWordStructuralRow($Rows,[string]$Change,[string]$Location,[string]$A,[string]$B,$PreviewA,$PreviewB) {
    $row=New-BcWordRow 'Estrutura' $Change $Location $A $B
    $row | Add-Member -NotePropertyMembers @{previewA=$PreviewA;previewB=$PreviewB}
    $Rows.Add($row)
}
function Add-BcWordBlockPair($Rows,$A,$B,[string]$Change) {
    $location=if($A -and $B -and $A.location -cne $B.location){$A.location+' ↔ '+$B.location}
        elseif($A){$A.location}else{$B.location}
    if($Change -eq 'Deslocado' -or [string]$A.text -cne [string]$B.text){
        $row=New-BcWordRow 'Texto' $Change $location $A.text $B.text
        $Rows.Add($row)
    }
    if($A -and $B){
        $runA=if($A.runs.Count -le 1){[string]$A.runs[0].format}else{(@($A.runs|ForEach-Object {"$($_.start)–$($_.start+$_.length): $($_.format)"}) -join "`n")}
        $runB=if($B.runs.Count -le 1){[string]$B.runs[0].format}else{(@($B.runs|ForEach-Object {"$($_.start)–$($_.start+$_.length): $($_.format)"}) -join "`n")}
        # Position ranges compare formatting of stable text. When text changes,
        # use ordered effective styles to avoid flagging a length change as styling.
        if($A.text -cne $B.text){
            $runA=(@($A.runs|ForEach-Object format) -join "`n")
            $runB=(@($B.runs|ForEach-Object format) -join "`n")
        }
        $valueA=(@($A.format,$runA,$A.objects) -join "`n").Trim()
        $valueB=(@($B.format,$runB,$B.objects) -join "`n").Trim()
        if($valueA -cne $valueB){Add-BcWordStructuralRow $Rows 'Alterado' $location $valueA $valueB $A.preview $B.preview}
    }else{
        $block=if($A){$A}else{$B}
        if($block.objects){
            Add-BcWordStructuralRow $Rows $Change $location $A.objects $B.objects $A.preview $B.preview
        }
    }
}
function Compare-BcWordInventory($A,$B,[Threading.CancellationToken]$Token) {
    $rows=[Collections.Generic.List[object]]::new()
    $blocksA=@($A.blocks | Where-Object {$null -ne $_})
    $blocksB=@($B.blocks | Where-Object {$null -ne $_})
    $rolesA=@(foreach($block in $blocksA){if($block.location -match ' / Tabela '){'Célula'}else{'Parágrafo'}})
    $rolesB=@(foreach($block in $blocksB){if($block.location -match ' / Tabela '){'Célula'}else{'Parágrafo'}})
    $pairs=[CentralBC.Comparator.WordAlignment]::Align(
        [string[]]@($blocksA|ForEach-Object story),[string[]]@($blocksA|ForEach-Object text),[string[]]$rolesA,
        [string[]]@($blocksB|ForEach-Object story),[string[]]@($blocksB|ForEach-Object text),[string[]]$rolesB,$Token)
    foreach($pair in $pairs){
        $left=if($pair.A -ge 0){$blocksA[$pair.A]}
        $right=if($pair.B -ge 0){$blocksB[$pair.B]}
        Add-BcWordBlockPair $rows $left $right $pair.Change
    }
    foreach($dimension in @('facts','metadata')){
        $category=if($dimension -eq 'facts'){'Estrutura'}else{'Metadados'}
        $mapA=$A.$dimension;$mapB=$B.$dimension
        $keys=@(@($mapA.Keys)+@($mapB.Keys)|Where-Object {$_}|Sort-Object -CaseSensitive -Unique)
        foreach($key in $keys){
            $vA=if($mapA -and $mapA.ContainsKey($key)){[string]$mapA[$key]}else{$null}
            $vB=if($mapB -and $mapB.ContainsKey($key)){[string]$mapB[$key]}else{$null}
            if($vA -cne $vB){
                if($dimension -eq 'facts'){
                    $previewA=if($A.factPreviews -and $A.factPreviews.ContainsKey($key)){$A.factPreviews[$key]}
                    $previewB=if($B.factPreviews -and $B.factPreviews.ContainsKey($key)){$B.factPreviews[$key]}
                    Add-BcWordStructuralRow $rows 'Alterado' $key $vA $vB $previewA $previewB
                }else{$rows.Add((New-BcWordRow $category 'Alterado' $key $vA $vB))}
            }
        }
    }
    $rows.ToArray()
}

function Compare-BcCapturedWord {
    param([byte[]]$A,[byte[]]$B,[bool]$HasA=$true,[bool]$HasB=$true,[string]$Format='docx',
        [Threading.CancellationToken]$Token=[Threading.CancellationToken]::None)
    $limits=New-BcWordLimits
    $extractionClock=[Diagnostics.Stopwatch]::StartNew()
    $diagnostics=[Collections.Generic.List[string]]::new()
    $sides=@{}
    $sameCapture=$HasA -and $HasB -and [CentralBC.Comparator.WordAlignment]::SameCapture($A,$B,$Token)
    foreach($side in @('A','B')){
        $exists=if($side -eq 'A'){$HasA}else{$HasB}
        if(-not $exists){continue}
        $bytes=if($side -eq 'A'){,$A}else{,$B}
        if($null -eq $bytes -or $bytes.Length -eq 0 -or $bytes.Length -gt 16MB){$diagnostics.Add($side+': bytes indisponíveis, vazios ou acima de 16 MiB.');continue}
        try{
            if($side -ceq 'B' -and $sameCapture -and $sides.ContainsKey('A')){
                $sides.B=$sides.A
            }elseif($Format -ieq 'doc'){
                $legacy=[CentralBC.Comparator.LegacyWord]::Observe($bytes,16MB,$Token)
                $legacyMetadata=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
                foreach($key in $legacy.Metadata.Keys){$legacyMetadata.Add($key,$legacy.Metadata[$key])}
                $counts=@{}
                $blockCount=0
                $legacyBlocks=@(foreach($legacyStory in $legacy.Stories){
                    if($legacyStory.Administrative){
                        $legacyMetadata[$legacyStory.Label]=$legacyStory.Text
                        continue
                    }
                    $counts[$legacyStory.Label]=1+[int]$counts[$legacyStory.Label]
                    $label=$legacyStory.Label+' '+$counts[$legacyStory.Label]
                    $index=0
                    foreach($paragraph in $legacyStory.Paragraphs){
                        $blockCount++
                        if($blockCount -gt 12000){throw 'Limite de parágrafos do DOC excedido.'}
                        $index++
                        $location=if($paragraph.TableLocation){$label+' / '+$paragraph.TableLocation+' / parágrafo '+$index}
                            else{$label+' / parágrafo '+$index}
                        if($legacyStory.ReferenceCharacter){$location+=' · referência no caractere '+$legacyStory.ReferenceCharacter+' do corpo'}
                        [pscustomobject]@{location=$location;story=$label;text=$paragraph.Text;format=$paragraph.Format;runs=@($paragraph.Runs);objects=$paragraph.Objects;preview=$paragraph.Preview}
                    }
                })
                $legacyFacts=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
                foreach($key in $legacy.Sections.Keys){
                    $last=$key.LastIndexOf(' / ',[StringComparison]::Ordinal)
                    $legacyFacts[$key]=($key.Substring($last+3)+' = '+$legacy.Sections[$key])
                }
                $sides[$side]=[pscustomobject]@{blocks=$legacyBlocks;facts=$legacyFacts;factPreviews=$legacy.ShapePreviews;metadata=$legacyMetadata;
                    warnings=@($legacy.Diagnostics)+@('DOC legado: propriedades e objetos sem interpretação integral; evidência parcial.')}
            }else{$sides[$side]=Read-BcWordSide $bytes $limits $Token $side}
            foreach($warning in $sides[$side].warnings){$diagnostics.Add($side+': '+$warning)}
        }catch{$Token.ThrowIfCancellationRequested();$diagnostics.Add($side+': '+$_.Exception.Message)}
    }
    $extractionClock.Stop()
    $comparisonClock=[Diagnostics.Stopwatch]::StartNew()
    $status=if($diagnostics.Count){'Incompleto'}elseif(-not $HasA -or -not $HasB){'Unilateral'}else{'Disponível'}
    $rows=@()
    if(-not $sameCapture -and ((-not $HasA) -or $sides.ContainsKey('A')) -and ((-not $HasB) -or $sides.ContainsKey('B'))){
        try{$rows=@(Compare-BcWordInventory $sides.A $sides.B $Token)}
        catch{$Token.ThrowIfCancellationRequested();$diagnostics.Add($_.Exception.Message);$status='Incompleto'}
    }
    [pscustomobject]@{status=$status;diagnostics=$diagnostics.ToArray();rows=$rows;extractionMs=$extractionClock.Elapsed.TotalMilliseconds;comparisonMs=$comparisonClock.Elapsed.TotalMilliseconds;
        text=@($rows|Where-Object category -CEQ 'Texto').Count;
        structure=@($rows|Where-Object category -CEQ 'Estrutura').Count;
        metadata=@($rows|Where-Object category -CEQ 'Metadados').Count}
}

function Select-BcWordEvidence($Evidence,[string]$Mode='Todas',[string]$Query='') {
    foreach($row in $Evidence.rows){
        if($Mode -ne 'Todas' -and $row.category -cne $Mode){continue}
        if($Query -and (@($row.location,$row.a,$row.b) -join "`n").IndexOf($Query,[StringComparison]::OrdinalIgnoreCase) -lt 0){continue}
        $row
    }
}

function Get-BcWordMemberSources($Package,[string[]]$Parents=@()) {
    foreach($entry in $Package.entries){
        if($null -eq $entry){continue}
        $chain=@($Parents)+@([string]$entry.path)
        if((Test-BcWordPath $entry.path) -and $entry.condition -cin @('Different','Equal','OnlyA','OnlyB')){
            [pscustomobject]@{label=$chain -join ' > ';chain=$chain;condition=$entry.condition}
        }
        if($entry.nestedPackage -and $chain.Count -lt 8){Get-BcWordMemberSources $entry.nestedPackage $chain}
    }
}

function Get-BcWordSources($Detail) {
    $sources=@{}
    $file=$Detail.file
    $exclusive=$Detail.exclusiveFile
    if($file -and $file.BinaryStatus -cin @('Equal','Different') -and [IO.Path]::GetExtension($file.RelativePath) -in @('.doc','.docx','.zip')){
        foreach($side in @('A','B')){
            $entries=@($Detail.identity.$side)
            if($entries.Count -eq 1 -and $entries[0].Kind -ceq 'File'){
                $sources[$side]=[pscustomobject]@{path=$entries[0].RelativePath;size=$file.('Size'+$side);sha256=$file.('Sha256'+$side)}
            }
        }
    }elseif($exclusive -and $exclusive.side -cin @('A','B')){
        $sources[$exclusive.side]=[pscustomobject]@{path=$exclusive.path;size=$exclusive.size;sha256=$exclusive.sha256}
    }
    if(-not $sources.Count){return}
    $root=if($file){$file.RelativePath}else{$exclusive.path}
    if(Test-BcWordPath $root){
        [pscustomobject]@{label=$root;chain=@();sources=$sources;condition=$(if($file){$file.BinaryStatus}elseif($exclusive.side -eq 'A'){'OnlyA'}else{'OnlyB'})}
    }
    foreach($member in @(Get-BcWordMemberSources $Detail.package)){
        [pscustomobject]@{label=$member.label;chain=$member.chain;sources=$sources;condition=$member.condition}
    }
}

function Read-BcWordMemberChain([byte[]]$Bytes,[string[]]$Chain,[string]$Side,$Limits,[Threading.CancellationToken]$Token) {
    $budget=@{entriesA=$Limits.MaxZipEntries;entriesB=$Limits.MaxZipEntries;bytesA=$Limits.MaxZipTotalBytes;bytesB=$Limits.MaxZipTotalBytes}
    foreach($member in $Chain){
        $container=Open-BcComparisonPackage $Bytes $Limits.MaxZipEntries $Limits.MaxZipEntryBytes $Limits.MaxZipTotalBytes $budget $Side $Token
        try{
            if(-not $container.index.ContainsKey($member)){throw 'Membro registrado não encontrado no pacote verificado.'}
            $Bytes=(Read-BcVerifiedPackageEntry $container.index[$member] $Limits.MaxZipEntryBytes $Token).bytes
        }finally{$container.archive.Dispose()}
    }
    return ,$Bytes
}

function Get-BcWordSourceEvidence($Session,$Source,[Threading.CancellationToken]$Token=[Threading.CancellationToken]::None) {
    $bytes=@{};$errors=[Collections.Generic.List[string]]::new()
    $hasA=$Source.condition -cne 'OnlyB';$hasB=$Source.condition -cne 'OnlyA'
    $limit=16MB
    if($Session.initial.parameters.maxCaptureBytes){$limit=[int][Math]::Min($limit,$Session.initial.parameters.maxCaptureBytes)}
    $limits=New-BcWordLimits
    foreach($side in @('A','B')){
        if(($side -eq 'A' -and -not $hasA) -or ($side -eq 'B' -and -not $hasB)){continue}
        if(-not $Source.sources.ContainsKey($side)){continue}
        try{
            $outer=Get-BcVerifiedLocalSourceBytes $Session $Source.sources[$side] $side $limit
            $bytes[$side]=Read-BcWordMemberChain $outer $Source.chain $side $limits $Token
        }catch{$Token.ThrowIfCancellationRequested();$errors.Add($side+': '+$_.Exception.Message)}
    }
    $result=Compare-BcCapturedWord -A $bytes.A -B $bytes.B -HasA $hasA -HasB $hasB -Format ([IO.Path]::GetExtension($Source.label).TrimStart('.')) -Token $Token
    $result.diagnostics+=@($errors.ToArray())
    $result
}
