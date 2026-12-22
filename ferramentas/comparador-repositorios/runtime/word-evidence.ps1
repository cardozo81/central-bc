# WordprocessingML evidence. Reuses the verified OPC package reader used by Excel.
function Test-BcWordPath([string]$Path) {
    $Path.EndsWith('.doc',[StringComparison]::OrdinalIgnoreCase) -or $Path.EndsWith('.docx',[StringComparison]::OrdinalIgnoreCase)
}
function New-BcWordLimits {
    @{MaxZipEntries=4096;MaxZipEntryBytes=16MB;MaxZipTotalBytes=64MB;MaxXmlBytes=8MB;MaxXmlCharacters=8MB;ZipBudget=@{entriesA=4096;entriesB=4096;bytesA=96MB;bytesB=96MB}}
}
function Get-BcWordPropertyText($Node,$Palette,$Warnings) {
    if ($null -eq $Node) { return }
    if($Node.NamespaceURI -ceq 'http://schemas.openxmlformats.org/drawingml/2006/main' -and
        $Node.LocalName -cin @('srgbClr','schemeClr','sysClr')){
        $rgb=switch -CaseSensitive ($Node.LocalName){
            'srgbClr' {$Node.GetAttribute('val')}
            'schemeClr' {if($Palette){$Palette[$Node.GetAttribute('val')]}}
            'sysClr' {$Node.GetAttribute('lastClr')}
        }
        if($rgb -match '^[0-9A-Fa-f]{6}$'){
            'Cor.rgb = '+$rgb.ToUpperInvariant()
            foreach($modifier in $Node.ChildNodes){
                if($modifier -is [Xml.XmlElement]){Get-BcWordPropertyText $modifier $Palette $Warnings}
            }
            return
        }
        if($null -ne $Warnings){[void]$Warnings.Add('Referência de cor sem valor efetivo verificável.')}
    }
    if($Node.LocalName -cin @('b','bCs','i','iCs','strike','dstrike','caps','smallCaps','vanish','rtl','keepNext','keepLines','pageBreakBefore','widowControl')){
        $value=$Node.GetAttribute('val',$Node.NamespaceURI)
        $state=if($value -cin @('0','false','off')){'0'}else{'1'}
        '{0}.val = {1}' -f $Node.LocalName,$state
        return
    }
    if($Node.LocalName -cin @('vMerge','hMerge')){
        $value=$Node.GetAttribute('val',$Node.NamespaceURI)
        if(-not $value){$value='continue'}
        '{0}.val = {1}' -f $Node.LocalName,$value
        return
    }
    if($Node.LocalName -ceq 'gridSpan'){
        $span=0
        if([int]::TryParse($Node.GetAttribute('val',$Node.NamespaceURI),[ref]$span)){
            if($span -ne 1){'gridSpan.val = {0}' -f $span}
            return
        }
    }
    foreach ($attribute in @($Node.Attributes | Sort-Object LocalName)) {
        if ($attribute.LocalName -notmatch '^(rsid|paraId|textId|id$)' -and $attribute.NamespaceURI -ne 'http://www.w3.org/2000/xmlns/') {
            '{0} = {1}' -f ($Node.LocalName+'.'+$attribute.LocalName),$attribute.Value
        }
    }
    $children=@($Node.ChildNodes | Where-Object {$_ -is [Xml.XmlElement] -and $_.LocalName -notmatch '(Change$|^rStyle$|^pStyle$|^tblStyle$|^tblLook$|^cnfStyle$|^numId$|^numPr$|^abstractNumId$|^nfcMacAtCleanup$)'})
    if ($Node.LocalName -notin @('tblGrid','cols','tabs')) { $children=@($children | Sort-Object LocalName) }
    if (-not $Node.Attributes.Count -and -not $children.Count) { $Node.LocalName }
    foreach ($child in $children) {
        foreach ($property in @(Get-BcWordPropertyText $child $Palette $Warnings)) { $Node.LocalName+'/'+$property }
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

function Get-BcWordTextBoxOrder($Document,$Ns,$Warnings,[Threading.CancellationToken]$Token) {
    $boxes=[Collections.Generic.Dictionary[Xml.XmlNode,object]]::new()
    $chains=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $vml=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $entries=[Collections.Generic.List[object]]::new()
    $xpath='//wps:wsp[wps:txbx or wps:linkedTxbx] | //v:*[v:textbox]'
    foreach($shape in $Document.SelectNodes($xpath,$Ns)){
        $Token.ThrowIfCancellationRequested()
        if($shape.SelectSingleNode('ancestor::w:del | ancestor::w:moveFrom',$Ns)){continue}
        if($entries.Count -ge 12000){throw 'Limite de caixas de texto do DOCX excedido.'}
        $content=$shape.SelectSingleNode('wps:txbx/w:txbxContent | v:textbox/w:txbxContent',$Ns)
        $anchor=$shape.SelectSingleNode('ancestor::w:p[1]',$Ns)
        $entry=[pscustomobject]@{number=$entries.Count+1;content=$content;anchor=$anchor;chain=$null;sequence=0;next='';vmlId=''}
        $entries.Add($entry)
        if($content){$boxes.Add($content,$entry)}
        $root=$shape.SelectSingleNode('wps:txbx',$Ns)
        $link=$shape.SelectSingleNode('wps:linkedTxbx',$Ns)
        if($link -or ($root -and $root.HasAttribute('id'))){
            $definition=if($link){$link}else{$root}
            $id=$definition.GetAttribute('id')
            $seq=0
            if(-not $id -or ($link -and (-not [int]::TryParse($link.GetAttribute('seq'),[ref]$seq) -or $seq -lt 1 -or $seq -gt 12000))){
                [void]$Warnings.Add('Referência de caixa de texto inválida.');continue
            }
            if(-not $chains.ContainsKey($id)){$chains.Add($id,[Collections.Generic.List[object]]::new())}
            $entry.sequence=$seq
            $chains[$id].Add($entry)
            continue
        }
        if($shape.GetAttribute('id') -and $shape.NamespaceURI -ceq 'urn:schemas-microsoft-com:vml'){
            $entry.vmlId=$shape.GetAttribute('id')
            if($vml.ContainsKey($entry.vmlId)){[void]$Warnings.Add('Identificador de caixa VML repetido.');continue}
            $vml.Add($entry.vmlId,$entry)
            $style=$shape.SelectSingleNode('v:textbox',$Ns).GetAttribute('style')+';'+$shape.GetAttribute('style')
            if($style -match '(?:^|;)\s*mso-next-textbox\s*:\s*["'']?#?([^;\s"'']+)'){$entry.next=$Matches[1]}
        }
    }
    $linked=[Collections.Generic.List[object]]::new()
    foreach($members in $chains.Values){
        if($members.Count -eq 1 -and $members[0].sequence -eq 0){continue}
        $sorted=@($members|Sort-Object sequence)
        $valid=$true
        for($i=0;$i -lt $sorted.Count;$i++){
            if($sorted[$i].sequence -ne $i){$valid=$false;break}
        }
        if(-not $valid){[void]$Warnings.Add('Encadeamento DrawingML sem início ou com sequência ausente ou repetida.');continue}
        $linked.Add($sorted)
    }
    if($vml.Count){
        $incoming=[Collections.Generic.Dictionary[string,int]]::new([StringComparer]::Ordinal)
        foreach($entry in $vml.Values){
            if(-not $entry.next){continue}
            if(-not $vml.ContainsKey($entry.next)){[void]$Warnings.Add('Caixa VML aponta para referência ausente.');continue}
            if($incoming.ContainsKey($entry.next)){$incoming[$entry.next]++}
            else{$incoming.Add($entry.next,1)}
        }
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach($root in $entries){
            if(-not $root.vmlId -or -not $root.next -or $incoming.ContainsKey($root.vmlId)){continue}
            $route=[Collections.Generic.List[object]]::new()
            $entry=$root
            while($entry){
                $Token.ThrowIfCancellationRequested()
                if(-not $seen.Add($entry.vmlId)){[void]$Warnings.Add('Referência de caixa VML repetida ou cíclica.');break}
                $entry.sequence=$route.Count
                $route.Add($entry)
                if(-not $entry.next -or -not $vml.ContainsKey($entry.next)){break}
                if($incoming[$entry.next] -gt 1){[void]$Warnings.Add('Caixa VML recebe mais de uma referência.');break}
                $entry=$vml[$entry.next]
            }
            if($route.Count -gt 1){$linked.Add($route.ToArray())}
        }
        foreach($entry in $vml.Values){
            if($entry.next -and -not $seen.Contains($entry.vmlId)){
                [void]$Warnings.Add('Encadeamento VML cíclico ou sem início identificável.');break
            }
        }
    }
    $byAnchor=[Collections.Generic.Dictionary[Xml.XmlNode,object]]::new()
    $chainsOrdered=@($linked | Sort-Object {$_[0].number})
    $facts=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    for($i=0;$i -lt $chainsOrdered.Count;$i++){
        $route=$chainsOrdered[$i]
        $start=$route[0].anchor
        if(-not $start){[void]$Warnings.Add('Caixa de texto encadeada sem âncora em parágrafo.');continue}
        # A malformed shape can place the chain's own anchor in a textbox.
        if($start.SelectSingleNode('ancestor::w:txbxContent',$Ns)){
            [void]$Warnings.Add('Âncora interna de caixa encadeada não resolvida.');continue
        }
        if(-not $byAnchor.ContainsKey($start)){$byAnchor.Add($start,[Collections.Generic.List[object]]::new())}
        $number=$i+1
        $facts.Add(('Caixas encadeadas '+$number),('Ordem das caixas ancoradas: '+(@($route|ForEach-Object number) -join ' → ')))
        foreach($entry in $route){
            $entry.chain=$number
            $byAnchor[$start].Add($entry)
        }
    }
    [pscustomobject]@{boxes=$boxes;byAnchor=$byAnchor;facts=$facts}
}

function Get-BcWordOrderedParagraph($Paragraphs,$BoxOrder,$Ns) {
    foreach($p in $Paragraphs){
        $container=$p.SelectSingleNode('ancestor::w:txbxContent[1]',$Ns)
        if($container -and $BoxOrder.boxes.ContainsKey($container) -and $BoxOrder.boxes[$container].chain){continue}
        $p
        if($BoxOrder.byAnchor.ContainsKey($p)){
            foreach($box in $BoxOrder.byAnchor[$p]){
                if(-not $box.content){continue}
                foreach($text in $box.content.SelectNodes('.//w:p[not(ancestor::w:del or ancestor::w:moveFrom)]',$Ns)){
                    if([object]::ReferenceEquals($box.content,$text.SelectSingleNode('ancestor::w:txbxContent[1]',$Ns))){$text}
                }
            }
        }
    }
}

function Get-BcWordNumbering($Document,$Styles,$Ns,$Warnings,[Threading.CancellationToken]$Token) {
    $word=$Ns.LookupNamespace('w')
    $abstract=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $instances=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach($definition in $Document.SelectNodes('/w:numbering/w:abstractNum',$Ns)){
        $id=$definition.GetAttribute('abstractNumId',$word)
        if(-not $id -or $abstract.ContainsKey($id)){[void]$Warnings.Add('Modelo de lista duplicado ou sem índice.');continue}
        $abstract.Add($id,$definition)
    }
    $sources=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach($list in $Document.SelectNodes('/w:numbering/w:num',$Ns)){
        $Token.ThrowIfCancellationRequested()
        $id=$list.GetAttribute('numId',$word)
        if(-not $id -or $sources.ContainsKey($id)){[void]$Warnings.Add('Instância de lista ausente ou repetida.');continue}
        $sources.Add($id,$list)
    }
    foreach($id in $sources.Keys){
        $Token.ThrowIfCancellationRequested()
        $definition=$null
        $route=[Collections.Generic.Stack[object]]::new()
        $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $current=$id
        while($current){
            $Token.ThrowIfCancellationRequested()
            if(-not $sources.ContainsKey($current) -or -not $seen.Add($current) -or $seen.Count -gt 32){break}
            $list=$sources[$current]
            $target=$list.SelectSingleNode('w:abstractNumId',$Ns)
            if(-not $target -or -not $abstract.ContainsKey($target.GetAttribute('val',$word))){break}
            $route.Push($list)
            $candidate=$abstract[$target.GetAttribute('val',$word)]
            $link=$candidate.SelectSingleNode('w:numStyleLink',$Ns)
            if(-not $link){$definition=$candidate;break}
            $styleId=$link.GetAttribute('val',$word)
            $current=''
            foreach($style in (Get-BcWordStyleChain $Styles $styleId $Ns $Warnings)){
                $instance=$style.SelectSingleNode('w:pPr/w:numPr/w:numId',$Ns)
                if($instance){$current=$instance.GetAttribute('val',$word)}
            }
        }
        if(-not $definition){[void]$Warnings.Add('Referência de lista ausente, inválida ou cíclica.');continue}
        $levels=[object[]]::new(9)
        $starts=[int[]]::new(9);$restarts=[int[]]::new(9);$formats=[string[]]::new(9)
        $levelOverrides=@{};$startOverrides=@{}
        foreach($list in $route){
            foreach($override in $list.SelectNodes('w:lvlOverride',$Ns)){
                $level=0
                if(-not [int]::TryParse($override.GetAttribute('ilvl',$word),[ref]$level) -or $level -notin 0..8){
                    [void]$Warnings.Add('Sobrescrita de nível de lista inválida.');continue
                }
                $overrideNode=$override.SelectSingleNode('w:lvl',$Ns)
                if($overrideNode){$levelOverrides[$level]=$overrideNode}
                $overrideStart=$override.SelectSingleNode('w:startOverride',$Ns)
                if($overrideStart){$startOverrides[$level]=$overrideStart}
            }
        }
        $baseByLevel=@{}
        foreach($node in $definition.SelectNodes('w:lvl',$Ns)){
            $level=0
            if([int]::TryParse($node.GetAttribute('ilvl',$word),[ref]$level) -and $level -in 0..8){
                $baseByLevel[$level]=$node
            }
        }
        for($level=0;$level -lt 9;$level++){
            $node=if($levelOverrides.ContainsKey($level)){$levelOverrides[$level]}else{$baseByLevel[$level]}
            $starts[$level]=1;$restarts[$level]=$level-1;$formats[$level]='decimal'
            if(-not $node){continue}
            $start=$startOverrides[$level]
            if(-not $start){$start=$node.SelectSingleNode('w:start',$Ns)}
            if($start){$value=0;if([int]::TryParse($start.GetAttribute('val',$word),[ref]$value)){$starts[$level]=$value}}
            $restart=$node.SelectSingleNode('w:lvlRestart',$Ns)
            if($restart){$value=0;if([int]::TryParse($restart.GetAttribute('val',$word),[ref]$value) -and $value -ge 0 -and $value -le $level){$restarts[$level]=$value-1}}
            $format=$node.SelectSingleNode('w:numFmt',$Ns)
            if($format){$formats[$level]=$format.GetAttribute('val',$word)}
            $pattern=$node.SelectSingleNode('w:lvlText',$Ns)
            $suffix=$node.SelectSingleNode('w:suff',$Ns)
            $justify=$node.SelectSingleNode('w:lvlJc',$Ns)
            $levels[$level]=[pscustomobject]@{
                pattern=$(if($pattern){$pattern.GetAttribute('val',$word)}else{''})
                suffix=$(if($suffix){$suffix.GetAttribute('val',$word)}else{'tab'})
                alignment=$(if($justify){$justify.GetAttribute('val',$word)}else{'left'})
                paragraph=$node.SelectSingleNode('w:pPr',$Ns)
                marker=(@(Get-BcWordPropertyText ($node.SelectSingleNode('w:rPr',$Ns))) -join '; ')
            }
        }
        $instances.Add($id,[pscustomobject]@{levels=$levels;starts=$starts;restarts=$restarts;formats=$formats})
    }
    return ,$instances
}

function Get-BcWordTableConditions($Look,$Word,[int]$Row,[int]$LastRow,[int]$Column,[int]$EndColumn,[int]$LastColumn,[int]$RowBand,[int]$ColBand,$RowFlags,$CellFlags,$ParagraphFlags) {
    $mask=0
    if($Look){[void][int]::TryParse($Look.GetAttribute('val',$Word),[Globalization.NumberStyles]::HexNumber,[Globalization.CultureInfo]::InvariantCulture,[ref]$mask)}
    $enabled=@{}
    $bits=@{firstRow=0x0020;lastRow=0x0040;firstColumn=0x0080;lastColumn=0x0100;noHBand=0x0200;noVBand=0x0400}
    foreach($key in $bits.Keys){
        $value=if($Look){$Look.GetAttribute($key,$Word)}
        $enabled[$key]=if($value){$value -in @('1','true','on')}else{($mask -band $bits[$key]) -ne 0}
    }
    $regions=@('firstRow','lastRow','firstCol','lastCol','band1Vert','band2Vert','band1Horz','band2Horz','nwCell','neCell','swCell','seCell')
    $names=@('firstRow','lastRow','firstColumn','lastColumn','oddVBand','evenVBand','oddHBand','evenHBand',
        'firstRowFirstColumn','firstRowLastColumn','lastRowFirstColumn','lastRowLastColumn')
    $active=@{
        firstRow=($Row -eq 1 -and $enabled.firstRow)
        lastRow=($Row -eq $LastRow -and $enabled.lastRow)
        firstCol=($Column -eq 1 -and $enabled.firstColumn)
        lastCol=($LastColumn -gt 0 -and $EndColumn -eq $LastColumn -and $enabled.lastColumn)
    }
    if(-not ($enabled.noVBand -or $active.firstCol -or $active.lastCol)){
        $index=[Math]::Max(0,$Column-1-[int]$enabled.firstColumn)
        if([Math]::Floor($index/$ColBand)%2){$active.band2Vert=$true}else{$active.band1Vert=$true}
    }
    if(-not ($enabled.noHBand -or $active.firstRow -or $active.lastRow)){
        $index=[Math]::Max(0,$Row-1-[int]$enabled.firstRow)
        if([Math]::Floor($index/$RowBand)%2){$active.band2Horz=$true}else{$active.band1Horz=$true}
    }
    $overridden=@{}
    foreach($flags in @($RowFlags,$CellFlags,$ParagraphFlags)){
        if(-not $flags){continue}
        $vector=$flags.GetAttribute('val',$Word)
        $validVector=$vector -match '^[01]{12}$'
        for($i=0;$i -lt $regions.Count;$i++){
            if($validVector){$active[$regions[$i]]=$vector[$i] -eq '1';$overridden[$regions[$i]]=$true}
            if($flags.HasAttribute($names[$i],$Word)){
                $active[$regions[$i]]=$flags.GetAttribute($names[$i],$Word) -in @('1','true','on')
                $overridden[$regions[$i]]=$true
            }
        }
    }
    if(-not $overridden.ContainsKey('nwCell')){$active.nwCell=$active.firstRow -and $active.firstCol}
    if(-not $overridden.ContainsKey('neCell')){$active.neCell=$active.firstRow -and $active.lastCol}
    if(-not $overridden.ContainsKey('swCell')){$active.swCell=$active.lastRow -and $active.firstCol}
    if(-not $overridden.ContainsKey('seCell')){$active.seCell=$active.lastRow -and $active.lastCol}
    'wholeTable'
    foreach($region in @(4,5,6,7,2,3,0,1,8,9,10,11)){
        if($active[$regions[$region]]){$regions[$region]}
    }
}

function Get-BcWordRowCells($Row,$Ns,$Warnings,$IgnoredCells,[ref]$GeometryCount,[Threading.CancellationToken]$Token) {
    $word=$Ns.LookupNamespace('w')
    $spanRoot=$null
    foreach($cell in $Row.SelectNodes('w:tc | w:sdt/w:sdtContent/w:tc | w:customXml/w:tc',$Ns)){
        $Token.ThrowIfCancellationRequested()
        if(++$GeometryCount.Value -gt 20000){throw 'Limite de estrutura do DOCX excedido.'}
        $span=1
        $spanNode=$cell.SelectSingleNode('w:tcPr/w:gridSpan',$Ns)
        if($spanNode -and (-not [int]::TryParse($spanNode.GetAttribute('val',$word),[ref]$span) -or $span -lt 1 -or $span -gt 1024)){
            [void]$Warnings.Add('Junção horizontal de célula inválida.');$span=1
        }
        $merge=$cell.SelectSingleNode('w:tcPr/w:hMerge',$Ns)
        $mergeType=if($merge){$merge.GetAttribute('val',$word)}
        $widthNode=$cell.SelectSingleNode('w:tcPr/w:tcW',$Ns)
        $width=0
        $hasWidth=$widthNode -and $widthNode.GetAttribute('type',$word) -eq 'dxa' -and
            [int]::TryParse($widthNode.GetAttribute('w',$word),[ref]$width) -and $width -ge 0
        if($merge -and (-not $mergeType -or $mergeType -ceq 'continue')){
            if($spanRoot -and -not $cell.SelectSingleNode('.//w:t | .//w:tab | .//w:br | .//w:drawing | .//w:pict | .//w:tbl | .//w:fldSimple | .//w:hyperlink',$Ns)){
                $spanRoot.span+=$span
                if($spanRoot.hasWidth -and $hasWidth){$spanRoot.width+=[long]$width}else{$spanRoot.hasWidth=$false}
                [void]$IgnoredCells.Add($cell)
                continue
            }
            [void]$Warnings.Add('Continuação de mesclagem horizontal sem origem ou com conteúdo próprio.')
        }
        $entry=[pscustomobject]@{node=$cell;span=$span;hasWidth=$hasWidth;width=[long]$width;mergeRoot=($mergeType -ceq 'restart')}
        $spanRoot=if($entry.mergeRoot){$entry}
        $entry
    }
}

function Get-BcWordTableStyleLayers($Chain,$Conditions,$Ns) {
    foreach($style in $Chain){$style}
    foreach($condition in $Conditions){
        foreach($style in $Chain){
            $rule=$style.SelectSingleNode("w:tblStylePr[@w:type='$condition']",$Ns)
            if($rule){$rule}
        }
    }
}

function Resolve-BcWordDrawingStyleReference($Reference,$Theme,$Ns,$Warnings) {
    $drawingNs=$Ns.LookupNamespace('a')
    $kind=$Reference.LocalName
    $idx=0
    if(-not [int]::TryParse($reference.GetAttribute('idx'),[ref]$idx) -or $idx -lt 0){
        [void]$Warnings.Add('Índice de estilo gráfico inválido.');return
    }
    if($idx -eq 0){return}
    if(-not $Theme){[void]$Warnings.Add('Estilo gráfico referenciado sem tema verificável.');return}
    $sourceList=switch($kind){
        'fillRef' {if($idx -ge 1001){$idx-=1000;'a:bgFillStyleLst'}else{'a:fillStyleLst'}}
        'lnRef' {'a:lnStyleLst'}
        'effectRef' {'a:effectStyleLst'}
    }
    $format=$Theme.SelectSingleNode('/a:theme/a:themeElements/a:fmtScheme/'+$sourceList+'/a:*['+$idx+']',$Ns)
    if(-not $format){[void]$Warnings.Add('Estilo gráfico referenciado ausente no tema.');return}
    if($format.OuterXml.Length -gt 32768){[void]$Warnings.Add('Estilo gráfico acima do limite de interpretação.');return}
    if($kind -ceq 'effectRef'){
        $format=$format.SelectSingleNode('a:effectLst | a:effectDag',$Ns)
        if(-not $format){return}
    }
    if($format.SelectSingleNode('.//a:schemeClr[@val="phClr"]',$Ns)){
        $color=$reference.SelectSingleNode('a:*[1]',$Ns)
        if(-not $color -or $color.NamespaceURI -cne $drawingNs){[void]$Warnings.Add('Estilo gráfico sem cor de referência verificável.');return}
        $format=$format.CloneNode($true)
        foreach($placeholder in @($format.SelectNodes('.//a:schemeClr[@val="phClr"]',$Ns))){
            $effective=$format.OwnerDocument.ImportNode($color,$true)
            foreach($modifier in $placeholder.ChildNodes){[void]$effective.AppendChild($modifier.CloneNode($true))}
            [void]$placeholder.ParentNode.ReplaceChild($effective,$placeholder)
        }
    }
    $format
}

function Get-BcWordEffectiveDrawingStyle($Drawing,$Theme,$Ns,$Palette,$Warnings,[ref]$Budget,[Threading.CancellationToken]$Token) {
    foreach($shape in $Drawing.SelectNodes('.//*[local-name()="spPr" or local-name()="grpSpPr" or local-name()="style"]/..',$Ns)){
        $Token.ThrowIfCancellationRequested()
        $direct=$shape.SelectSingleNode('*[local-name()="spPr" or local-name()="grpSpPr"]',$Ns)
        $style=$shape.SelectSingleNode('*[local-name()="style"]',$Ns)
        foreach($kind in @('fillRef','lnRef','effectRef')){
            if($Budget.Value -le 0){[void]$Warnings.Add('Limite de propriedades gráficas do documento excedido.');return}
            $property=if($direct){
                switch($kind){
                    'fillRef' {$direct.SelectSingleNode('a:noFill | a:solidFill | a:gradFill | a:pattFill | a:blipFill | a:grpFill',$Ns)}
                    'lnRef' {$direct.SelectSingleNode('a:ln',$Ns)}
                    'effectRef' {$direct.SelectSingleNode('a:effectLst | a:effectDag',$Ns)}
                }
            }
            $reference=if($style){$style.SelectSingleNode('a:'+$kind,$Ns)}
            if($reference -and (-not $property -or $kind -ceq 'lnRef')){
                $base=Resolve-BcWordDrawingStyleReference $reference $Theme $Ns $Warnings
                if($base -and $property -and $kind -ceq 'lnRef'){
                    $line=$base.CloneNode($true)
                    foreach($attribute in $property.Attributes){$line.SetAttribute($attribute.Name,$attribute.Value)}
                    foreach($child in $property.ChildNodes){
                        if($child -isnot [Xml.XmlElement]){continue}
                        $existing=switch -Regex ($child.LocalName){
                            '^(noFill|solidFill|gradFill|pattFill)$' {$line.SelectSingleNode('a:noFill | a:solidFill | a:gradFill | a:pattFill',$Ns);break}
                            '^(prstDash|custDash)$' {$line.SelectSingleNode('a:prstDash | a:custDash',$Ns);break}
                            '^(round|bevel|miter)$' {$line.SelectSingleNode('a:round | a:bevel | a:miter',$Ns);break}
                            default {$line.SelectSingleNode('a:'+$child.LocalName,$Ns)}
                        }
                        $override=$line.OwnerDocument.ImportNode($child,$true)
                        if($existing){[void]$line.ReplaceChild($override,$existing)}else{[void]$line.AppendChild($override)}
                    }
                    $property=$line
                }elseif(-not $property){$property=$base}
            }
            foreach($value in @(Get-BcWordPropertyText $property $Palette $Warnings)){
                $Budget.Value-=$value.Length+1
                if($Budget.Value -le 0){[void]$Warnings.Add('Limite de propriedades gráficas do documento excedido.');return}
                $value
            }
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
        $ns.AddNamespace('wps','http://schemas.microsoft.com/office/word/2010/wordprocessingShape')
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
        $defaults=$null;$defaultStyle='';$defaultTableStyle='';$textUnits=0
        $drawingColors=@{}
        $drawingTheme=$null
        $drawingBudget=2MB
        $colorMap=@{bg1='lt1';tx1='dk1';bg2='lt2';tx2='dk2'}
        $numbering=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
        $numberingDocument=$null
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
                        if($style.GetAttribute('default',$word) -in @('1','true')){
                            if($style.GetAttribute('type',$word) -ceq 'paragraph'){$defaultStyle=$id}
                            if($style.GetAttribute('type',$word) -ceq 'table'){$defaultTableStyle=$id}
                        }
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
                'numbering' { $numberingDocument=$partDoc }
                'settings' {
                    $editProtection=$partDoc.SelectSingleNode('/w:settings/w:documentProtection',$ns)
                    if($editProtection -and $editProtection.GetAttribute('enforcement',$word) -in @('1','true','on')){
                        # The OPC payload is already readable. Record the editing
                        # restriction without changing the completeness of extraction.
                        $metadata['Proteção de edição']=$editProtection.GetAttribute('edit',$word)
                    }
                    $mapping=$partDoc.SelectSingleNode('/w:settings/w:clrSchemeMapping',$ns)
                    if($mapping){
                        $names=@{light1='lt1';light2='lt2';dark1='dk1';dark2='dk2';hyperlink='hlink';followedHyperlink='folHlink'}
                        foreach($attribute in $mapping.Attributes){
                            if($attribute.NamespaceURI -cne $word){continue}
                            $name=switch($attribute.LocalName){'t1'{'tx1'} 't2'{'tx2'} 'hyperlink'{'hlink'} 'followedHyperlink'{'folHlink'} default{$attribute.LocalName}}
                            $colorMap[$name]=if($names.ContainsKey($attribute.Value)){$names[$attribute.Value]}else{$attribute.Value}
                        }
                    }
                }
                'theme' {
                    $drawingTheme=$partDoc
                    $themeText=@($partDoc.SelectNodes('//*[local-name()="clrScheme" or local-name()="fontScheme"]') |
                        ForEach-Object { Get-BcWordPropertyText $_ })
                    $facts['Paleta e fontes do tema']=$themeText -join "`n"
                    foreach($slot in $partDoc.SelectNodes('/a:theme/a:themeElements/a:clrScheme/a:*',$ns)){
                        $rgb=$slot.SelectSingleNode('a:srgbClr',$ns);$system=$slot.SelectSingleNode('a:sysClr',$ns)
                        if($rgb){$drawingColors[$slot.LocalName]=$rgb.GetAttribute('val')}
                        elseif($system){$drawingColors[$slot.LocalName]=$system.GetAttribute('lastClr')}
                    }
                }
            }
        }
        $palette=$drawingColors.Clone()
        foreach($slot in $colorMap.Keys){$palette[$slot]=$drawingColors[$colorMap[$slot]]}
        if($numberingDocument){$numbering=Get-BcWordNumbering $numberingDocument $styles $ns $warnings $Token}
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
        $hasTables=$false
        foreach($story in $storyOrder){
            $Token.ThrowIfCancellationRequested()
            $partCounts[$story.label]=1+[int]$partCounts[$story.label]
            $storyLabel=$story.label+' '+$partCounts[$story.label]
            $storyRels=if($story.name -ceq $main){$rels}else{Get-BcWordPartRels $story.name}
            $geometryIndex=0;$sectionIndex=0;$tableIndex=0
            $cellPaths=[Collections.Generic.Dictionary[Xml.XmlNode,string]]::new()
            $cellGeometry=[Collections.Generic.Dictionary[Xml.XmlNode,string]]::new()
            $cellDimensions=[Collections.Generic.Dictionary[Xml.XmlNode,string]]::new()
            $seenCell=[Collections.Generic.HashSet[Xml.XmlNode]]::new()
            $cellStyles=[Collections.Generic.Dictionary[Xml.XmlNode,object]]::new()
            $ignoredCells=[Collections.Generic.HashSet[Xml.XmlNode]]::new()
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
                $hasTables=$true
                $tableIndex++
                $tableKey='Tabela '+$tableIndex
                $tableStyle=$item.SelectSingleNode('w:tblPr/w:tblStyle',$ns)
                $tableStyleId=if($tableStyle){$tableStyle.GetAttribute('val',$word)}else{$defaultTableStyle}
                $tableChain=@(Get-BcWordStyleChain $styles $tableStyleId $ns $warnings)
                $tableGeometry=@{}
                foreach($style in $tableChain){Add-BcWordProperties $tableGeometry ($style.SelectSingleNode('w:tblPr',$ns))}
                Add-BcWordProperties $tableGeometry ($item.SelectSingleNode('w:tblPr',$ns))
                $gridColumns=$item.SelectNodes('w:tblGrid/w:gridCol',$ns)
                if($gridColumns.Count){
                    $widths=@(foreach($gridColumn in $gridColumns){
                        $width=0
                        if($gridColumn.HasAttribute('w',$word)){
                            if([int]::TryParse($gridColumn.GetAttribute('w',$word),[ref]$width) -and $width -ge 0){$width}
                            else{[void]$warnings.Add('Largura de coluna da grade inválida.');'inválida'}
                        }else{'automática'}
                    })
                    $tableGeometry['Grade de colunas (twips)']=$widths -join ' / '
                }
                $facts[$storyLabel+' / '+$tableKey]=Format-BcWordProperties $tableGeometry
                $rowBand=1;$colBand=1
                $bandValue=0
                if([int]::TryParse([string]$tableGeometry['tblPr/tblStyleRowBandSize.val'],[ref]$bandValue) -and $bandValue -gt 0){$rowBand=$bandValue}
                if([int]::TryParse([string]$tableGeometry['tblPr/tblStyleColBandSize.val'],[ref]$bandValue) -and $bandValue -gt 0){$colBand=$bandValue}
                $look=$item.SelectSingleNode('w:tblPr/w:tblLook',$ns)
                $lastColumn=$gridColumns.Count
                $tableRows=$item.SelectNodes('w:tr | w:sdt/w:sdtContent/w:tr | w:customXml/w:tr',$ns)
                $rowIndex=0
                foreach($row in $tableRows){
                    if(++$geometryIndex -gt 20000){throw 'Limite de estrutura do DOCX excedido.'}
                    $rowIndex++
                    $rowKey=$tableKey+' / Linha '+$rowIndex
                    $rowFlags=$row.SelectSingleNode('w:trPr/w:cnfStyle',$ns)
                    $skip=$row.SelectSingleNode('w:trPr/w:gridBefore',$ns)
                    $column=1
                    if($skip){
                        $gridBefore=0
                        if([int]::TryParse($skip.GetAttribute('val',$word),[ref]$gridBefore) -and $gridBefore -ge 0 -and $gridBefore -lt 1024){$column+=$gridBefore}
                    }
                    foreach($entryCell in @(Get-BcWordRowCells $row $ns $warnings $ignoredCells ([ref]$geometryIndex) $Token)){
                        $cell=$entryCell.node;$span=$entryCell.span
                        $cellKey=$rowKey+' / Coluna '+$column
                        $cellPaths.Add($cell,$cellKey)
                        $layers=@();$cellFlags=$null
                        if($tableChain.Count){
                            $cellFlags=$cell.SelectSingleNode('w:tcPr/w:cnfStyle',$ns)
                            $conditions=@(Get-BcWordTableConditions $look $word $rowIndex $tableRows.Count $column ($column+$span-1) $lastColumn $rowBand $colBand $rowFlags $cellFlags)
                            $layers=@(Get-BcWordTableStyleLayers $tableChain $conditions $ns)
                            $cellStyles.Add($cell,@{layers=$layers;chain=$tableChain;look=$look;row=$rowIndex;rows=$tableRows.Count;
                                column=$column;end=$column+$span-1;columns=$lastColumn;rowBand=$rowBand;colBand=$colBand;rowFlags=$rowFlags;cellFlags=$cellFlags})
                        }
                        $effective=@{}
                        foreach($layer in $layers){
                            Add-BcWordProperties $effective ($layer.SelectSingleNode('w:trPr',$ns))
                            Add-BcWordProperties $effective ($layer.SelectSingleNode('w:tcPr',$ns))
                        }
                        Add-BcWordProperties $effective ($row.SelectSingleNode('w:tblPrEx',$ns))
                        Add-BcWordProperties $effective ($row.SelectSingleNode('w:trPr',$ns))
                        Add-BcWordProperties $effective ($cell.SelectSingleNode('w:tcPr',$ns))
                        if($entryCell.mergeRoot){
                            $effective.Remove('tcPr/hMerge.val')
                            if($span -gt 1){$effective['tcPr/gridSpan.val']=[string]$span}
                            if($entryCell.hasWidth){$effective['tcPr/tcW.w']=[string]$entryCell.width}
                            elseif($span -gt 1 -and $effective.ContainsKey('tcPr/tcW.w')){
                                [void]$warnings.Add('Largura de célula mesclada parcialmente interpretada.')
                            }
                        }
                        $cellGeometry.Add($cell,(Format-BcWordProperties $effective))
                        $cellDimensions.Add($cell,(@($span,$effective['tcPr/tcW.w'],$effective['tcPr/vMerge.val']) -join '/'))
                        $column+=$span
                    }
                }
            }
            $listCounters=[Collections.Generic.Dictionary[string,CentralBC.Comparator.WordListCounter]]::new([StringComparer]::Ordinal)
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
            $boxOrder=Get-BcWordTextBoxOrder $story.doc $ns $warnings $Token
            foreach($key in $boxOrder.facts.Keys){$facts[$storyLabel+' / '+$key]=$boxOrder.facts[$key]}
            if($boxOrder.byAnchor.Count){$paragraphs=@(Get-BcWordOrderedParagraph $paragraphs $boxOrder $ns)}
            foreach($p in $paragraphs){
                $Token.ThrowIfCancellationRequested()
                if($blocks.Count -ge 12000){throw 'Limite de parágrafos do DOCX excedido.'}
                $paragraphIndex++
                $regionKey=$storyLabel
                if($noteKind){
                    $note=$p.SelectSingleNode("ancestor::w:${noteKind}[1]",$ns)
                    if($note -and $noteLocations.ContainsKey($note)){$regionKey+=' / '+$noteLocations[$note]}
                }
                $blockStory=$storyLabel
                $chained=$false
                $box=if($boxOrder.boxes.Count){$p.SelectSingleNode('ancestor::w:txbxContent[1]',$ns)}
                if($box -and $boxOrder.boxes.ContainsKey($box)){
                    $boxInfo=$boxOrder.boxes[$box]
                    $chained=[bool]$boxInfo.chain
                    $blockStory=if($boxInfo.chain){$storyLabel+' / Caixas encadeadas '+$boxInfo.chain}
                        else{$storyLabel+' / Caixa de texto '+$boxInfo.number}
                    $regionKey+=' / '+$(if($boxInfo.chain){'Caixas encadeadas '+$boxInfo.chain+' / posição '+($boxInfo.sequence+1)}else{'Caixa de texto '+$boxInfo.number})
                }
                $cell=if($cellPaths.Count){$p.SelectSingleNode('ancestor::w:tc[1]',$ns)}
                if($cell -and $ignoredCells.Contains($cell)){continue}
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
                if($cell -and $cellStyles.ContainsKey($cell)){
                    $styleContext=$cellStyles[$cell];$paragraphLayers=$styleContext.layers
                    $paragraphFlags=$p.SelectSingleNode('w:pPr/w:cnfStyle',$ns)
                    if($paragraphFlags){
                        $conditions=@(Get-BcWordTableConditions $styleContext.look $word $styleContext.row $styleContext.rows $styleContext.column `
                            $styleContext.end $styleContext.columns $styleContext.rowBand $styleContext.colBand $styleContext.rowFlags $styleContext.cellFlags $paragraphFlags)
                        $paragraphLayers=@(Get-BcWordTableStyleLayers $styleContext.chain $conditions $ns)
                    }
                    foreach($layer in $paragraphLayers){
                        Add-BcWordProperties $paragraphProps ($layer.SelectSingleNode('w:pPr',$ns))
                        Add-BcWordProperties $baseRun ($layer.SelectSingleNode('w:rPr',$ns))
                    }
                }
                foreach($style in $chain){
                    Add-BcWordProperties $paragraphProps ($style.SelectSingleNode('w:pPr',$ns))
                    Add-BcWordProperties $baseRun ($style.SelectSingleNode('w:rPr',$ns))
                }
                if($numbering.Count){
                    $num=$null;$ilvl=$null
                    foreach($source in @($chain)+@($p)){
                        $candidate=$source.SelectSingleNode('w:pPr/w:numPr/w:numId',$ns)
                        if($candidate){$num=$candidate}
                        $candidate=$source.SelectSingleNode('w:pPr/w:numPr/w:ilvl',$ns)
                        if($candidate){$ilvl=$candidate}
                    }
                    if($num){
                        $id=$num.GetAttribute('val',$word)
                        $level=0
                        if($id -ne '0'){
                            if($ilvl -and (-not [int]::TryParse($ilvl.GetAttribute('val',$word),[ref]$level) -or $level -notin 0..8)){
                                [void]$warnings.Add('Nível de lista aplicado inválido.')
                            }elseif(-not $numbering.ContainsKey($id) -or -not $numbering[$id].levels[$level]){
                                [void]$warnings.Add('Lista aplicada sem modelo verificável.')
                            }else{
                                if(-not $listCounters.ContainsKey($id)){$listCounters.Add($id,[CentralBC.Comparator.WordListCounter]::new())}
                                $list=$numbering[$id];$definition=$list.levels[$level]
                                $label=$listCounters[$id].Advance($level,$list.starts,$list.restarts,$list.formats,$definition.pattern)
                                $paragraphProps['Lista']=('Nível {0} · {1} · {2} · separador {3} · alinhamento {4}' -f ($level+1),$list.formats[$level],$label,$definition.suffix,$definition.alignment)
                                if($definition.marker){$paragraphProps['Formatação do marcador']=$definition.marker}
                                Add-BcWordProperties $paragraphProps $definition.paragraph
                            }
                        }
                    }
                }
                Add-BcWordProperties $paragraphProps ($p.SelectSingleNode('w:pPr',$ns))
                $text=[Text.StringBuilder]::new()
                $runs=[Collections.Generic.List[object]]::new()
                $layout=[Collections.Generic.List[string]]::new()
                if($cell -and $cellGeometry.ContainsKey($cell) -and $seenCell.Add($cell) -and $cellGeometry[$cell]){
                    $layout.Add($cellGeometry[$cell])
                }
                $objectCount=0;$preview=$null
                foreach($node in $p.SelectNodes('.//w:t | .//a:t | .//w:tab | .//w:br | .//w:cr | .//w:drawing | .//w:pict | .//w:hyperlink',$ns)){
                    $owner=$node.SelectSingleNode('ancestor::w:p[1]',$ns)
                    if(-not [object]::ReferenceEquals($p,$owner) -or $node.SelectSingleNode('ancestor::w:del | ancestor::w:moveFrom',$ns)){continue}
                    if($node.LocalName -in @('drawing','pict','hyperlink')){
                        $objectCount++
                        $shape=if($node.LocalName -eq 'hyperlink'){'Hyperlink'}else{'Objeto'}
                        $effectiveGeometry=@()
                        if($node.LocalName -cin @('drawing','pict')){
                            try{
                                $effectiveGeometry=if($node.LocalName -ceq 'drawing'){@([CentralBC.Comparator.WordDrawingGeometry]::Resolve($node,$Token))}
                                    else{@([CentralBC.Comparator.WordDrawingGeometry]::ResolveVml($node,$Token))}
                            }catch{$Token.ThrowIfCancellationRequested();[void]$warnings.Add('Transformação de desenho parcialmente interpretada.')}
                        }
                        $props=@($node.SelectNodes('.//wp:anchor | .//wp:inline | .//a:xfrm | .//a:prstGeom | .//a:custGeom | .//a:srcRect | .//v:shape | .//v:group | .//v:rect | .//v:roundrect | .//v:oval',$ns) | ForEach-Object {
                            # Effective geometry supersedes the serialized transformations when available.
                            if($_.LocalName -ceq 'xfrm' -and $effectiveGeometry.Count){return}
                            if($_.NamespaceURI -eq $ns.LookupNamespace('a') -and $_.LocalName -ne 'xfrm'){Get-BcWordPropertyText $_ $palette $warnings}
                            foreach($name in @('rot','flipH','flipV','behindDoc','relativeHeight','layoutInCell','allowOverlap')){
                                if($_.HasAttribute($name)){$name+' = '+$_.GetAttribute($name)}
                            }
                            if($_.NamespaceURI -eq 'urn:schemas-microsoft-com:vml'){
                                Get-BcWordPropertyText ($_.SelectSingleNode('v:fill',$ns))
                                Get-BcWordPropertyText ($_.SelectSingleNode('v:stroke',$ns))
                                foreach($property in @('filled','fillcolor','stroked','strokecolor','strokeweight','path','adj')){
                                    if($_.HasAttribute($property)){$property+' = '+$_.GetAttribute($property)}
                                }
                                if(-not $effectiveGeometry.Count){
                                    foreach($property in @('coordsize','coordorigin')){if($_.HasAttribute($property)){$property+' = '+$_.GetAttribute($property)}}
                                }
                                @($_.GetAttribute('style') -split ';'|ForEach-Object {$_.Trim()}|
                                    Where-Object {$_ -match '^(position|z-index):' -or (-not $effectiveGeometry.Count -and $_ -match '^(left|top|width|height|rotation|flip|margin-left|margin-top):')}|Sort-Object)
                            }
                            @($_.SelectNodes('wp:positionH | wp:positionV | wp:extent | wp:effectExtent | a:off | a:ext',$ns) |
                                ForEach-Object {Get-BcWordPropertyText $_; if($_.InnerText.Trim()){$_.InnerText.Trim()}})
                        })
                        if($node.LocalName -ceq 'drawing'){
                            $props+=@(Get-BcWordEffectiveDrawingStyle $node $drawingTheme $ns $palette $warnings ([ref]$drawingBudget) $Token)
                        }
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
                        $layout.Add((@($shape+' '+$objectCount)+$props+$effectiveGeometry+$targets+@($anchor) -join '; '))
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
                $geometry=if($cell -and $cellDimensions.ContainsKey($cell)){$cellDimensions[$cell]}
                $blocks.Add([pscustomobject]@{location=$position;story=$blockStory;chained=$chained;text=$text.ToString();format=$format;
                    runs=$runs.ToArray();objects=($layout -join "`n");preview=$preview;geometry=[string]$geometry})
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
        [pscustomobject]@{blocks=$blocks.ToArray();hasTables=$hasTables;facts=$facts;factPreviews=$null;metadata=$metadata;warnings=@($warnings)}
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
        if($line -notmatch '^(pPr|rPr|pgSz|tblPr|tcPr|trPr|tblGrid)[/.]'){$line;continue}
        $tokens=$line -split '(?=[/\.])|(?<=[/\.])'
        for($i=0;$i -lt $tokens.Count;$i++){if($names.ContainsKey($tokens[$i])){$tokens[$i]=$names[$tokens[$i]]}}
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
    if(($Change -eq 'Deslocado' -and -not ($A.chained -and $B.chained)) -or [string]$A.text -cne [string]$B.text){
        $row=New-BcWordRow 'Texto' $Change $location $A.text $B.text
        $Rows.Add($row)
    }
    if($A -and $B){
        if($A.runs.Count -le 1 -and $B.runs.Count -le 1 -and $A.format -ceq $B.format -and $A.objects -ceq $B.objects -and
            [string]$A.runs[0].format -ceq [string]$B.runs[0].format){return}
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
function Compare-BcWordInventory($A,$B,[Threading.CancellationToken]$Token,$Diagnostics) {
    $rows=[Collections.Generic.List[object]]::new()
    $blocksA=@(foreach($block in $A.blocks){if($null -ne $block){$block}})
    $blocksB=@(foreach($block in $B.blocks){if($null -ne $block){$block}})
    $rebasedTables=$null
    if($A.hasTables -and $B.hasTables){
        $tables=[CentralBC.Comparator.WordTableAlignment]::Compare(
            [string[]]@($blocksA|ForEach-Object location),[string[]]@($blocksA|ForEach-Object story),[string[]]@($blocksA|ForEach-Object text),
            [string[]]@($blocksA|ForEach-Object geometry),[string[]]@($blocksB|ForEach-Object location),[string[]]@($blocksB|ForEach-Object story),
            [string[]]@($blocksB|ForEach-Object text),[string[]]@($blocksB|ForEach-Object geometry),$Token)
        $rebasedTables=$tables.RebasedTables
        foreach($item in $tables.Diagnostics){$Diagnostics.Add($item)}
        foreach($pair in $tables.Cells){
            $left=if($pair.A -ge 0){$blocksA[$pair.A]}
            $right=if($pair.B -ge 0){$blocksB[$pair.B]}
            Add-BcWordBlockPair $rows $left $right $pair.Change
            if((-not $left -or -not $right) -and -not ($left.objects -or $right.objects)){
                $cell=if($left){$left}else{$right}
                if($cell.format){Add-BcWordStructuralRow $rows $pair.Change $cell.location $left.format $right.format $null $null}
            }
        }
        foreach($order in $tables.Orders){Add-BcWordStructuralRow $rows 'Deslocado' $order.Location $order.A $order.B $null $null}
        $blocksA=@(foreach($index in $tables.OtherA){$blocksA[$index]})
        $blocksB=@(foreach($index in $tables.OtherB){$blocksB[$index]})
    }
    $rolesA=[string[]]::new($blocksA.Count);$rolesB=[string[]]::new($blocksB.Count)
    if([bool]$A.hasTables -ne [bool]$B.hasTables){
        if($A.hasTables){for($i=0;$i -lt $blocksA.Count;$i++){if($blocksA[$i].location -match ' / Tabela '){$rolesA[$i]='Célula'}}}
        if($B.hasTables){for($i=0;$i -lt $blocksB.Count;$i++){if($blocksB[$i].location -match ' / Tabela '){$rolesB[$i]='Célula'}}}
    }
    $pairs=[CentralBC.Comparator.WordAlignment]::Align(
        [string[]]@($blocksA|ForEach-Object story),[string[]]@($blocksA|ForEach-Object text),$rolesA,
        [string[]]@($blocksB|ForEach-Object story),[string[]]@($blocksB|ForEach-Object text),$rolesB,$Token)
    foreach($pair in $pairs){
        $left=if($pair.A -ge 0){$blocksA[$pair.A]}
        $right=if($pair.B -ge 0){$blocksB[$pair.B]}
        Add-BcWordBlockPair $rows $left $right $pair.Change
    }
    foreach($dimension in @('facts','metadata')){
        $category=if($dimension -eq 'facts'){'Estrutura'}else{'Metadados'}
        $mapA=$A.$dimension;$mapB=$B.$dimension
        if($dimension -eq 'facts' -and $rebasedTables -and $mapB -and @($rebasedTables.GetEnumerator()|Where-Object {$_.Key -cne $_.Value}).Count){
            $aligned=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
            $destinations=[Collections.Generic.HashSet[string]]::new($rebasedTables.Values,[StringComparer]::Ordinal)
            foreach($key in $mapB.Keys){
                $target=$key
                if($rebasedTables.ContainsKey($key)){$target=$rebasedTables[$key]}
                elseif($destinations.Contains($key)){$target=$key+' (B)'}
                $aligned[$target]=$mapB[$key]
            }
            $mapB=$aligned
        }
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
                $blockCount=0;$hasTables=$false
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
                        $location=if($paragraph.TableLocation){$hasTables=$true;$label+' / '+$paragraph.TableLocation+' / parágrafo '+$index}
                            else{$label+' / parágrafo '+$index}
                        if($legacyStory.ReferenceCharacter){$location+=' · referência no caractere '+$legacyStory.ReferenceCharacter+' do corpo'}
                        if($paragraph.TextBoxLocation){$location+=' · '+$paragraph.TextBoxLocation}
                        elseif($legacyStory.Anchor){$location+=' · '+$legacyStory.Anchor}
                        [pscustomobject]@{location=$location;story=$label;text=$paragraph.Text;format=$paragraph.Format;
                            runs=@($paragraph.Runs);objects=$paragraph.Objects;preview=$paragraph.Preview;geometry=[string]$paragraph.TableGeometry}
                    }
                })
                $legacyFacts=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
                foreach($key in $legacy.Sections.Keys){
                    $last=$key.LastIndexOf(' / ',[StringComparison]::Ordinal)
                    $legacyFacts[$key]=($key.Substring($last+3)+' = '+$legacy.Sections[$key])
                }
                $sides[$side]=[pscustomobject]@{blocks=$legacyBlocks;hasTables=$hasTables;facts=$legacyFacts;factPreviews=$legacy.ShapePreviews;metadata=$legacyMetadata;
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
        try{$rows=@(Compare-BcWordInventory $sides.A $sides.B $Token $diagnostics);if($diagnostics.Count){$status='Incompleto'}}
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
    # The display label can include " > " separators that are invalid path characters on .NET Framework.
    $name=if($Source.chain.Count){[string]$Source.chain[-1]}else{[string]$Source.label}
    $format=if($name.EndsWith('.doc',[StringComparison]::OrdinalIgnoreCase)){'doc'}else{'docx'}
    $result=Compare-BcCapturedWord -A $bytes.A -B $bytes.B -HasA $hasA -HasB $hasB -Format $format -Token $Token
    $result.diagnostics+=@($errors.ToArray())
    $result
}
