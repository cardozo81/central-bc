# Investigation predicates over existing evidence. No source reads or new parsers.
. (Join-Path $PSScriptRoot 'scan-scope.ps1')
function Get-BcScanCriterionDecision {
    param([string]$Operator,[AllowNull()][object]$Value,[string]$Text,[bool]$EvidenceComplete=$true,[switch]$Exact)
    if($Operator -eq 'All'){return 'Match'}
    if($null -eq $Value){return 'Indeterminate'}
    $found=if($Exact){[string]::Equals([string]$Value,$Text,[StringComparison]::OrdinalIgnoreCase)}else{([string]$Value).IndexOf($Text,[StringComparison]::OrdinalIgnoreCase) -ge 0}
    if(-not $found -and -not $EvidenceComplete){return 'Indeterminate'}
    if(Test-BcScanOperatorMatch $Operator $found){'Match'}else{'NoMatch'}
}
function Get-BcScanHistoryDate {
    # Interpret the calendar date actually recorded, without converting to the
    # workstation timezone or UTC. Accept explicit formats only; do not guess
    # month-first slash dates, epoch values or malformed clocks.
    param([AllowNull()][string]$Literal)
    if([string]::IsNullOrWhiteSpace($Literal)){return}
    $value=$Literal.Trim()
    $parsed=[regex]::Match($value,'\A(?<date>[0-9]{4}-[0-9]{2}-[0-9]{2}|[0-9]{1,2}/[0-9]{1,2}/[0-9]{4})(?:(?:[Tt]| )(?<hour>[0-9]{1,2}):(?<minute>[0-9]{2})(?::(?<second>[0-9]{2})(?:[.,][0-9]+)?)?(?:[ \t]*(?<zone>[Zz]|[+-][0-9]{2}:?[0-9]{2}))?)?\z')
    if(-not $parsed.Success){return}
    $date=[DateTime]::MinValue
    if(-not [DateTime]::TryParseExact($parsed.Groups['date'].Value,[string[]]@('yyyy-MM-dd','d/M/yyyy','dd/MM/yyyy'),[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::None,[ref]$date)){return}
    if($parsed.Groups['hour'].Success){
        if([int]$parsed.Groups['hour'].Value -gt 23 -or [int]$parsed.Groups['minute'].Value -gt 59 -or
           ($parsed.Groups['second'].Success -and [int]$parsed.Groups['second'].Value -gt 59)){return}
        $zone=$parsed.Groups['zone'].Value
        if($zone -and $zone -inotmatch '^z$'){
            $offsetHour=[int]$zone.Substring(1,2);$offsetMinute=[int]$zone.Substring($zone.Length-2,2)
            if($offsetHour -gt 14 -or $offsetMinute -gt 59 -or ($offsetHour -eq 14 -and $offsetMinute -ne 0)){return}
        }
    }
    $date.Date
}
function Get-BcScanHistoryPeriodBounds {
    param($Scope)
    if($Scope.PeriodOperator -eq 'All'){return}
    [pscustomobject]@{from=(ConvertTo-BcScanDate $Scope.DateFrom 'inicial');to=(ConvertTo-BcScanDate $Scope.DateTo 'final')}
}
function Get-BcScanHistoryPeriodDecision {
    param($Scope,[AllowNull()][string]$Timestamp,$Bounds)
    if($Scope.PeriodOperator -eq 'All'){return 'Match'}
    $date=Get-BcScanHistoryDate $Timestamp
    if($null -eq $date){return 'Indeterminate'}
    if($null -eq $Bounds){$Bounds=Get-BcScanHistoryPeriodBounds $Scope}
    if(Test-BcScanOperatorMatch $Scope.PeriodOperator ($date -ge $Bounds.from -and $date -le $Bounds.to)){'Match'}else{'NoMatch'}
}
function Get-BcScanHistoryTextFields {
    param($Record,[string]$Text,[switch]$ExistsOnly)
    if(-not $Text){return}
    foreach($name in @('property','user','timestampLiteral','newValue','nodeName','nodeType','parentName')){
        $value=[string]$Record.$name
        $offset=$value.IndexOf($Text,[StringComparison]::OrdinalIgnoreCase)
        if($offset -ge 0){if($ExistsOnly){return $true};[pscustomobject]@{field=$name;value=$value;offset=$offset}}
    }
    foreach($name in @('attributes','nodeAttributes','parentAttributes')){
        foreach($attribute in $Record.$name){
            foreach($part in @('name','value')){
                $value=[string]$attribute.$part
                $offset=$value.IndexOf($Text,[StringComparison]::OrdinalIgnoreCase)
                if($offset -ge 0){if($ExistsOnly){return $true};[pscustomobject]@{field=($name+'.'+$attribute.name+'.'+$part);value=$value;offset=$offset}}
            }
        }
    }
}
function Get-BcScanHistoryFreeTextDecision {
    param($Scope,$Record)
    if($Scope.HistoryTextOperator -eq 'All'){return 'Match'}
    if($null -eq $Record){return 'Indeterminate'}
    $text=$Scope.HistoryText
    $found=[bool](Get-BcScanHistoryTextFields $Record $text -ExistsOnly)
    if(-not $found -and $Record.status -cne 'RecognizedFields'){return 'Indeterminate'}
    if(Test-BcScanOperatorMatch $Scope.HistoryTextOperator $found){'Match'}else{'NoMatch'}
}
function Get-BcScanHistoryRecordDecision {
    param($Scope,$Record,[string]$PeriodDecision='')
    if($null -eq $Record){return 'Indeterminate'}
    # All active conditions apply to this single record, not unrelated records.
    $decisions=@(
        Get-BcScanCriterionDecision $Scope.UserOperator $Record.user $Scope.UserText -Exact
        Get-BcScanCriterionDecision $Scope.AttributeOperator $Record.parentName $Scope.AttributeText
        Get-BcScanHistoryFreeTextDecision $Scope $Record
        if($PeriodDecision){$PeriodDecision}else{Get-BcScanHistoryPeriodDecision $Scope $Record.timestampLiteral}
    )
    if('NoMatch' -in $decisions){return 'NoMatch'}
    if('Indeterminate' -in $decisions){return 'Indeterminate'}
    # Partial structure may prove a positive field, but never a successful exclusion.
    if($Record.status -cne 'RecognizedFields' -and 'Except' -cin @($Scope.UserOperator,$Scope.AttributeOperator,$Scope.HistoryTextOperator,$Scope.PeriodOperator)){return 'Indeterminate'}
    'Match'
}
# Canonical projection of the root attribute. The historic spelling observed
# in exported Definitions is accepted only as an unqualified root attribute.
# Two spellings in the same root are ambiguous; retain both original attributes.
function Set-BcScanRootVersionMetadata {
    param($Definition)
    if($Definition.status -cne 'Recognized' -or $null -eq $Definition.metadata){return}
    $metadata=$Definition.metadata
    # Use CLR root attributes, never XML-adapter child properties.
    $attributes=if($null -ne $Definition.document){
        $root=$Definition.document.PSBase.DocumentElement
        if($root.PSBase.LocalName -ceq 'Product'){
            foreach($a in $root.PSBase.Attributes){[pscustomobject]@{name=$a.Name;namespaceUri=$a.NamespaceURI;value=$a.Value}}
        }
    }else{$metadata.metadata}
    $candidates=@($attributes|Where-Object {
        $_.name -cin @('skyeEditorVersion','skyeEditorVerion') -and [string]::IsNullOrEmpty([string]$_.namespaceUri)
    })
    $metadata['skyeEditorVersion']=$null
    $metadata['skyeEditorVersionAttribute']=$null
    $metadata['skyeEditorVersionAmbiguous']=$false
    if($candidates.Count -eq 1){
        $metadata['skyeEditorVersion']=[string]$candidates[0].value
        $metadata['skyeEditorVersionAttribute']=[string]$candidates[0].name
    }elseif($candidates.Count -gt 1){
        $metadata['skyeEditorVersion']=$null
        $metadata['skyeEditorVersionAmbiguous']=$true
    }
}
function Get-BcScanVersionState {
    param($Definition)
    if($Definition.status -ceq 'Absent'){return 'DefinitionAbsent'}
    if($null -eq $Definition -or $Definition.status -cne 'Recognized' -or $null -eq $Definition.metadata){return 'Inconclusive'}
    if($Definition.metadata.skyeEditorVersionAmbiguous){return 'Inconclusive'}
    $value=$Definition.metadata.skyeEditorVersion
    if($null -eq $value){return 'AttributeAbsent'}
    if([string]::IsNullOrWhiteSpace([string]$value)){return 'Empty'}
    'Present'
}
function Get-BcScanVersionChangeDecision {
    # This establishes version change only. A structural difference alone
    # cannot establish byte-level exclusivity (whitespace/BOM/EOL may differ).
    param($DefinitionA,$DefinitionB)
    $stateA=Get-BcScanVersionState $DefinitionA;$stateB=Get-BcScanVersionState $DefinitionB
    if(($stateA -ceq 'DefinitionAbsent' -and $stateB -ceq 'Present') -or ($stateB -ceq 'DefinitionAbsent' -and $stateA -ceq 'Present')){return 'NoCounterpart'}
    if($stateA -cne 'Present' -or $stateB -cne 'Present' -or
       -not [string]::Equals($DefinitionA.entry,$DefinitionB.entry,[StringComparison]::Ordinal)){return 'Indeterminate'}
    $a=$DefinitionA.metadata.skyeEditorVersion;$b=$DefinitionB.metadata.skyeEditorVersion
    if([string]::Equals($a,$b,[StringComparison]::Ordinal)){'Unchanged'}else{'Changed'}
}
function Get-BcScanVersionFilterDecision {
    param([string]$Mode,[ValidateSet('Changed','Unchanged','Indeterminate','NoCounterpart')][string]$Change,
          [ValidateSet('Proven','Disproven','Indeterminate')][string]$Exclusive='Indeterminate')
    if($Mode -eq 'All'){return 'Match'}
    if($Change -eq 'Indeterminate'){return 'Indeterminate'}
    if($Mode -ceq 'Unchanged'){if($Change -ceq 'Unchanged'){'Match'}else{'NoMatch'};return}
    if($Mode -eq 'NoCounterpart'){if($Change -eq 'NoCounterpart'){'Match'}else{'NoMatch'};return}
    if($Change -eq 'NoCounterpart'){if($Mode -in @('ExceptChanged','ExceptOnlyVersion')){'Match'}else{'NoMatch'};return}
    switch($Mode){
        'Changed'{if($Change -eq 'Changed'){'Match'}else{'NoMatch'}}
        'ExceptChanged'{if($Change -eq 'Changed'){'NoMatch'}else{'Match'}}
        'OnlyVersion'{
            if($Change -eq 'Unchanged' -or $Exclusive -eq 'Disproven'){'NoMatch'}
            elseif($Exclusive -eq 'Proven'){'Match'}else{'Indeterminate'}
        }
        'ExceptOnlyVersion'{
            if($Change -eq 'Unchanged' -or $Exclusive -eq 'Disproven'){'Match'}
            elseif($Exclusive -eq 'Proven'){'NoMatch'}else{'Indeterminate'}
        }
        default{throw 'Critério de versão inválido.'}
    }
}

# Independent investigation over captured states; no source reread.
function Get-BcScanVersionInvestigationDecision {
    param($Scope,$Evidence)
    $mode=$Scope.VersionMode
    $states=@($Evidence.versionStateA,$Evidence.versionStateB)
    switch -CaseSensitive ($mode){
        'Specific' {
            $unknown=$false
            foreach($side in @('A','B')){
                if($Scope.VersionSide -cne 'Any' -and $Scope.VersionSide -cne $side){continue}
                $state=$Evidence.('versionState'+$side)
                if($state -ceq 'Present' -and [string]::Equals([string]$Evidence.('version'+$side),[string]$Scope.VersionText,[StringComparison]::Ordinal)){return 'Match'}
                if($state -ceq 'Inconclusive'){$unknown=$true}
            }
            if($unknown){return 'Indeterminate'}
            return 'NoMatch'
        }
        'AttributeAbsent' {
            if('AttributeAbsent' -cin $states){return 'Match'}
            if('Inconclusive' -cin $states){return 'Indeterminate'}
            return 'NoMatch'
        }
        'Inconclusive' {
            if('Inconclusive' -cin $states -or 'Empty' -cin $states){return 'Match'}
            if($Evidence.change -ceq 'Indeterminate' -and $states[0] -ceq 'Present' -and $states[1] -ceq 'Present'){return 'Match'}
            return 'NoMatch'
        }
        default {return (Get-BcScanVersionFilterDecision $mode $Evidence.change $Evidence.exclusive)}
    }
}

function Find-BcScanXmlSequence([string]$Text,[int]$Start,[string]$Sequence,[Threading.CancellationToken]$Token){
    $lastStart=$Text.Length-$Sequence.Length
    for($chunk=$Start;$chunk -le $lastStart;){
        $Token.ThrowIfCancellationRequested()
        $startsToCheck=[Math]::Min(65536,$lastStart-$chunk+1)
        $searchCount=[Math]::Min($Text.Length-$chunk,$startsToCheck+$Sequence.Length-1)
        $found=$Text.IndexOf($Sequence,$chunk,$searchCount,[StringComparison]::Ordinal)
        if($found -ge 0 -and $found -lt $chunk+$startsToCheck){return $found}
        $chunk+=$startsToCheck
    }
    return -1
}
# Locate the real root start tag, skipping XML markup rather than searching
# text inside comments, declarations, processing instructions or child nodes.
function Get-BcScanRootVersionLiteral($Definition,[string]$Text,[Threading.CancellationToken]$Token){
    $Token.ThrowIfCancellationRequested()
    if($null -eq $Definition.document -or $null -eq $Definition.document.DocumentElement){return}
    $root=$Definition.document.DocumentElement
    if($root.PSBase.LocalName -cne 'Product'){return}
    $attribute=$null
    $attributeName=if($Definition.metadata.skyeEditorVersionAttribute){[string]$Definition.metadata.skyeEditorVersionAttribute}else{'skyeEditorVersion'}
    foreach($candidate in $root.PSBase.Attributes){
        if($candidate.Name -ceq $attributeName -and [string]::IsNullOrEmpty([string]$candidate.NamespaceURI)){$attribute=$candidate;break}
    }
    if($null -eq $attribute){return}
    $open=-1
    for($i=0;$i -lt $Text.Length;$i++){
        if(($i-band 4095) -eq 0){$Token.ThrowIfCancellationRequested()}
        if($Text[$i] -ceq '<'){$open=$i;break}
    }
    while($open -ge 0 -and $open -lt $Text.Length){
        $Token.ThrowIfCancellationRequested()
        if($open+3 -lt $Text.Length -and [string]::CompareOrdinal($Text,$open,'<!--',0,4) -eq 0){
            $end=Find-BcScanXmlSequence $Text ($open+4) '-->' $Token
            if($end -lt 0){return}
            $start=$end+3
        }elseif($open+1 -lt $Text.Length -and $Text[$open+1] -ceq '?'){
            $end=Find-BcScanXmlSequence $Text ($open+2) '?>' $Token
            if($end -lt 0){return}
            $start=$end+2
        }elseif($open+8 -lt $Text.Length -and [string]::CompareOrdinal($Text,$open,'<![CDATA[',0,9) -eq 0){
            $end=Find-BcScanXmlSequence $Text ($open+9) ']]>' $Token
            if($end -lt 0){return}
            $start=$end+3
        }elseif($open+1 -lt $Text.Length -and $Text[$open+1] -ceq '!'){
            $quote=$null;$brackets=0;$end=-1
            for($i=$open+2;$i -lt $Text.Length;$i++){
                if((($i-$open)-band 4095) -eq 0){$Token.ThrowIfCancellationRequested()}
                $c=$Text[$i]
                if($null -ne $quote){if($c -ceq $quote){$quote=$null}}
                elseif($c -in @([char]34,[char]39)){$quote=$c}
                elseif($c -ceq '['){$brackets++}
                elseif($c -ceq ']'){$brackets=[Math]::Max(0,$brackets-1)}
                elseif($c -ceq '>' -and $brackets -eq 0){$end=$i;break}
            }
            if($end -lt 0){return}
            $start=$end+1
        }else{
            if($open+1 -ge $Text.Length -or $Text[$open+1] -ceq '/') {return}
            $nameStart=$open+1;$nameEnd=$nameStart
            while($nameEnd -lt $Text.Length -and $Text[$nameEnd] -notin @(' ',[char]9,[char]10,[char]13,'/','>')){
                if((($nameEnd-$nameStart)-band 4095) -eq 0){$Token.ThrowIfCancellationRequested()}
                $nameEnd++
            }
            $nameLength=$nameEnd-$nameStart
            if($nameLength -ne $root.PSBase.Name.Length -or [string]::CompareOrdinal($Text,$nameStart,$root.PSBase.Name,0,$nameLength) -ne 0){return}
            $quote=$null;$tagEnd=-1
            for($i=$nameEnd;$i -lt $Text.Length;$i++){
                if((($i-$nameEnd)-band 4095) -eq 0){$Token.ThrowIfCancellationRequested()}
                $c=$Text[$i]
                if($null -ne $quote){if($c -ceq $quote){$quote=$null}}
                elseif($c -in @([char]34,[char]39)){$quote=$c}
                elseif($c -ceq '>'){$tagEnd=$i;break}
            }
            if($tagEnd -lt 0){return}
            $found=$null;$position=$nameEnd
            while($position -lt $tagEnd){
                while($position -lt $tagEnd -and $Text[$position] -in @(' ',[char]9,[char]10,[char]13,'/')){
                    if(($position-band 4095) -eq 0){$Token.ThrowIfCancellationRequested()}
                    $position++
                }
                if($position -ge $tagEnd){break}
                $attrStart=$position
                while($position -lt $tagEnd -and $Text[$position] -notin @(' ',[char]9,[char]10,[char]13,'=','/')){
                    if((($position-$attrStart)-band 4095) -eq 0){$Token.ThrowIfCancellationRequested()}
                    $position++
                }
                if($position -eq $attrStart){return}
                $attrName=$Text.Substring($attrStart,$position-$attrStart)
                while($position -lt $tagEnd -and $Text[$position] -in @(' ',[char]9,[char]10,[char]13)){
                    if(($position-band 4095) -eq 0){$Token.ThrowIfCancellationRequested()}
                    $position++
                }
                if($position -ge $tagEnd -or $Text[$position] -cne '='){return}
                $position++
                while($position -lt $tagEnd -and $Text[$position] -in @(' ',[char]9,[char]10,[char]13)){
                    if(($position-band 4095) -eq 0){$Token.ThrowIfCancellationRequested()}
                    $position++
                }
                if($position -ge $tagEnd -or $Text[$position] -notin @([char]34,[char]39)){return}
                $delimiter=$Text[$position++];$valueStart=$position
                while($position -lt $tagEnd -and $Text[$position] -cne $delimiter){
                    if((($position-$valueStart)-band 4095) -eq 0){$Token.ThrowIfCancellationRequested()}
                    $position++
                }
                if($position -ge $tagEnd){return}
                if($attrName -ceq $attributeName){
                    if($null -ne $found){return}
                    $found=[pscustomobject]@{value=[string]$attribute.Value;Index=$valueStart;Length=$position-$valueStart}
                }
                $position++
            }
            return $found
        }
        $open=-1
        for($i=$start;$i -lt $Text.Length;$i++){
            if((($i-$start)-band 4095) -eq 0){$Token.ThrowIfCancellationRequested()}
            if($Text[$i] -ceq '<'){$open=$i;break}
        }
    }
}

# Exclusivity is proved only from independently verified members and strict
# round-trip text. Structural metadata identifies the root attribute; a unique
# literal attribute replacement establishes that no other bytes have changed.
function Get-BcScanVersionEvidence {
    param($DefinitionA,$DefinitionB,$Entries,$Conflicts,[byte[]]$BytesA,[byte[]]$BytesB,[int]$MaxBytes,[Threading.CancellationToken]$Token,[switch]$AllowEol)
    $combined=$false
    $change=Get-BcScanVersionChangeDecision $DefinitionA $DefinitionB
    $exclusive='Indeterminate';$reason='Evidência insuficiente para exclusividade.'
    $stateA=Get-BcScanVersionState $DefinitionA;$stateB=Get-BcScanVersionState $DefinitionB
    if($change -ceq 'Indeterminate'){
        $reason='Versão indeterminada: A='+$stateA+'; B='+$stateB+'. A comparação exige valores presentes e caminho interno correspondente.'
    }
    if($change -eq 'NoCounterpart'){$exclusive='Disproven';$reason='Definition sem contraparte; não constitui alteração exclusiva de versão.'}
    elseif($change -eq 'Unchanged'){$exclusive='Disproven';$reason='Versão inalterada.'}
    elseif($change -eq 'Changed'){
        $other=@($Entries|Where-Object {$_.path -cne $DefinitionA.entry -and $_.condition -cne 'Equal'})
        if($other.Count -gt 0 -or @($Conflicts).Count -gt 0){$exclusive='Disproven';$reason='Outros membros ou conflitos estruturais comprovados.'}
        elseif($null -ne $BytesA -and $null -ne $BytesB){
            try{
                $Token.ThrowIfCancellationRequested()
                $a=[CentralBC.Comparator.ExactText]::Decode($BytesA,$MaxBytes,$Token)
                $b=[CentralBC.Comparator.ExactText]::Decode($BytesB,$MaxBytes,$Token)
                if($a.EncodingName -cne $b.EncodingName -or $a.HasBom -ne $b.HasBom){
                    $exclusive='Disproven';$reason='Codificação ou BOM também alterado.'
                }else{
                    $ma=Get-BcScanRootVersionLiteral $DefinitionA $a.Text $Token
                    $mb=Get-BcScanRootVersionLiteral $DefinitionB $b.Text $Token
                    if($null -eq $ma -or $null -eq $mb){
                        $reason='Versão não comprovada no atributo estrutural da raiz.'
                    }elseif($ma.value -ceq $DefinitionA.metadata.skyeEditorVersion -and $mb.value -ceq $DefinitionB.metadata.skyeEditorVersion){
                        $va=$ma;$vb=$mb
                        $endA=$va.Index+$va.Length;$endB=$vb.Index+$vb.Length
                        $tailA=$a.Text.Length-$endA;$tailB=$b.Text.Length-$endB
                        if($va.Index -eq $vb.Index -and $tailA -eq $tailB -and [string]::CompareOrdinal($a.Text,0,$b.Text,0,$va.Index) -eq 0 -and [string]::CompareOrdinal($a.Text,$endA,$b.Text,$endB,$tailA) -eq 0){
                            $exclusive='Proven';$reason='Todos os membros verificados; somente o valor literal do atributo raiz mudou.'
                        }else{
                            $exclusive='Disproven';$reason='Há outras diferenças literais no XML principal.'
                            if($AllowEol){
                                $combined=[CentralBC.Comparator.ExactText]::EqualWithNormalizedLineEndings($a.Text,0,$va.Index,$b.Text,0,$vb.Index,$Token) -and [CentralBC.Comparator.ExactText]::EqualWithNormalizedLineEndings($a.Text,$endA,$tailA,$b.Text,$endB,$tailB,$Token)
                            }
                        }
                    }
                }
            }catch{
                $Token.ThrowIfCancellationRequested()
                $cause=$_.Exception;while($cause.InnerException){$cause=$cause.InnerException}
                if($cause -is [OutOfMemoryException]){throw}
                $reason='Não foi possível comprovar exclusividade literal: '+$cause.Message
            }
        }
    }
    [pscustomobject]@{change=$change;exclusive=$exclusive;versionAndEol=$combined;reason=$reason;versionStateA=$stateA;versionStateB=$stateB;versionA=$DefinitionA.metadata.skyeEditorVersion;versionB=$DefinitionB.metadata.skyeEditorVersion}
}

function Get-BcScanCommentEvidence {
    param($Scope,[string]$Path,[string]$Side,$Verified,[bool]$Selected,[int]$MaxBytes,[Threading.CancellationToken]$Token)
    $state='Absent';$found=$false;$diagnostic=$null;$firstOffset=$null;$matchedText=$null;$occurrences=[Collections.Generic.List[object]]::new();$occurrencesTruncated=$false
    if(-not $Selected){$state='OutsideScope'}
    elseif($null -ne $Verified){
        if($null -eq $Verified.bytes){$state='Inconclusive';$diagnostic='Verified comment bytes were not captured.'}
        else{
            try{
                $decoded=[CentralBC.Comparator.ExactText]::Decode($Verified.bytes,$MaxBytes,$Token)
                $state=if($decoded.Text.Length -eq 0){'Empty'}else{'Observed'}
                $offset=$decoded.Text.IndexOf($Scope.CommentText,[StringComparison]::OrdinalIgnoreCase)
                $found=$offset -ge 0
                if($found){
                    $firstOffset=$offset;$matchedText=$decoded.Text.Substring($offset,[Math]::Min(256,$Scope.CommentText.Length))
                    if($Scope.CommentOperator -eq 'Only'){
                        while($offset -ge 0){
                            $Token.ThrowIfCancellationRequested()
                            if($occurrences.Count -ge 256){$occurrencesTruncated=$true;break}
                            $occurrences.Add([pscustomobject]@{offset=$offset;text=$decoded.Text.Substring($offset,[Math]::Min(256,$Scope.CommentText.Length))})
                            $next=$offset+[Math]::Max(1,$Scope.CommentText.Length)
                            $offset=if($next -lt $decoded.Text.Length){$decoded.Text.IndexOf($Scope.CommentText,$next,[StringComparison]::OrdinalIgnoreCase)}else{-1}
                        }
                    }
                }
            }catch{
                $Token.ThrowIfCancellationRequested()
                $cause=$_.Exception;while($cause.InnerException){$cause=$cause.InnerException}
                if($cause -is [OutOfMemoryException]){throw}
                $state='Inconclusive';$diagnostic=$cause.Message
            }
        }
    }
    [pscustomobject]@{path=$Path;side=$Side;state=$state;found=$found;diagnostic=$diagnostic;firstOffset=$firstOffset;matchedText=$matchedText;occurrences=$occurrences.ToArray();occurrencesTruncated=$occurrencesTruncated}
}
function Get-BcScanCommentSummary {
    param($Scope,$Evidence)
    $selected=@($Evidence|Where-Object {$Scope.CommentSide -eq 'Both' -or $_.side -eq $Scope.CommentSide})
    $hit=@($selected|Where-Object {$_.found}).Count -gt 0
    $uncertain=@($selected|Where-Object {$_.state -in @('Inconclusive','OutsideScope')}).Count -gt 0
    $decision=if($hit){if($Scope.CommentOperator -eq 'Only'){'Match'}else{'NoMatch'}}elseif($uncertain){'Indeterminate'}elseif(Test-BcScanOperatorMatch $Scope.CommentOperator $false){'Match'}else{'NoMatch'}
    [pscustomobject]@{decision=$decision;members=$selected;side=$Scope.CommentSide;operator=$Scope.CommentOperator;state=$(if($selected.Count -eq 0 -or @($selected|Where-Object {$_.state -ne 'Absent'}).Count -eq 0){'Absent'}elseif($uncertain){'Incomplete'}else{'Observed'})}
}
# Divergence is a multiset difference of the existing literal record
# projections, not a guess at record chronology or latest-record semantics.
function Get-BcScanHistoryRecordKey {
    param($Record,[Security.Cryptography.HashAlgorithm]$Hash)
    $projection=[ordered]@{}
    foreach($key in @('status','property','user','timestampLiteral','newValue','nodeName','nodeType','parentName','attributes','nodeAttributes','parentAttributes')){$projection[$key]=if($Record -is [Collections.IDictionary]){$Record[$key]}else{$Record.$key}}
    $literal=ConvertTo-Json -InputObject $projection -Depth 12 -Compress
    [Convert]::ToBase64String($Hash.ComputeHash([Text.Encoding]::UTF8.GetBytes($literal)))
}
function Get-BcScanHistorySummary {
    param($Scope,$Entry,[Threading.CancellationToken]$Token)
    $results=[Collections.Generic.List[object]]::new()
    $uncertain=$false;$matched=$false
    $hash=$null
    $periodBounds=Get-BcScanHistoryPeriodBounds $Scope
    try{
        if($Scope.HistoryRecords -eq 'Different' -and $Entry.condition -eq 'Different'){$hash=[Security.Cryptography.SHA256]::Create()}
        foreach($side in @('A','B')){
            if($Scope.HistorySide -ne 'Both' -and $Scope.HistorySide -ne $side){continue}
            $other=if($side -eq 'A'){'B'}else{'A'}
            $history=$Entry.('history'+$side);$opposite=$Entry.('history'+$other)
            $state=if($null -eq $Entry){'Absent'}elseif($Entry.scanDetailCoverage -eq 'OutsideScope'){'OutsideScope'}elseif(($side -eq 'A' -and $Entry.condition -eq 'OnlyB') -or ($side -eq 'B' -and $Entry.condition -eq 'OnlyA')){'Absent'}elseif($null -eq $history){'Inconclusive'}else{$history.status}
            $hits=[Collections.Generic.List[int]]::new();$unknown=0;$considered=0;$sample=$null;$periodUnknown=0
            if($state -in @('OutsideScope','Inconclusive','PartialKnownFields') -and -not ($Scope.HistoryRecords -eq 'Different' -and $Entry.condition -eq 'Equal')){$uncertain=$true}
            $counts=[Collections.Generic.Dictionary[string,int]]::new([StringComparer]::Ordinal)
            $canCompare=$null -ne $hash -and $state -eq 'ObservedKnownFields' -and $opposite.status -eq 'ObservedKnownFields'
            if($canCompare){
                foreach($record in $opposite.records){
                    $Token.ThrowIfCancellationRequested()
                    $key=Get-BcScanHistoryRecordKey $record $hash
                    if($counts.ContainsKey($key)){$counts[$key]++}else{$counts.Add($key,1)}
                }
            }
            foreach($record in $history.records){
                if($state -eq 'Absent'){break}
                $Token.ThrowIfCancellationRequested()
                if($Scope.HistoryRecords -eq 'Different'){
                    if($Entry.condition -eq 'Equal'){continue}
                    if($Entry.condition -eq 'Different'){
                        if(-not $canCompare){$unknown++;$uncertain=$true;continue}
                        $key=Get-BcScanHistoryRecordKey $record $hash
                        if($counts.ContainsKey($key) -and $counts[$key] -gt 0){$counts[$key]--;continue}
                    }
                }
                $considered++
                $periodDecision=Get-BcScanHistoryPeriodDecision $Scope $record.timestampLiteral $periodBounds
                if($periodDecision -ceq 'Indeterminate'){$periodUnknown++}
                $decision=Get-BcScanHistoryRecordDecision $Scope $record $periodDecision
                if($decision -eq 'Match'){
                    $hits.Add([int]$record.index);$matched=$true
                    if($null -eq $sample){
                        $user=[string]$record.user;$property=[string]$record.property
                        $sample=[pscustomobject]@{index=[int]$record.index;user=$user.Substring(0,[Math]::Min(128,$user.Length));property=$property.Substring(0,[Math]::Min(128,$property.Length));parentName=[string]$record.parentName;timestampLiteral=([string]$record.timestampLiteral).Substring(0,[Math]::Min(128,([string]$record.timestampLiteral).Length))}
                    }
                }
                elseif($decision -eq 'Indeterminate'){$unknown++;$uncertain=$true}
            }
            $results.Add([pscustomobject]@{side=$side;state=$state;considered=$considered;matchedIndexes=$hits.ToArray();firstMatch=$sample;indeterminateRecords=$unknown;periodUnrecognizedRecords=$periodUnknown})
        }
    }finally{if($null -ne $hash){$hash.Dispose()}}
    [pscustomobject]@{decision=$(if($matched){'Match'}elseif($uncertain){'Indeterminate'}else{'NoMatch'});coverageIncomplete=$uncertain;path='Editor/History.log';recordsMode=$Scope.HistoryRecords;userOperator=$Scope.UserOperator;attributeOperator=$Scope.AttributeOperator;textOperator=$Scope.HistoryTextOperator;periodOperator=$Scope.PeriodOperator;sides=$results.ToArray();comparisonBasis='LiteralProjectedRecordMultiset'}
}

# Project review relevance only after verified physical observations.
# Only the document element owns attributes one ordinal level below the
# document. XML declarations and root text have their own node positions.
function Get-BcDefinitionXmlReviewException($Package,$Scope,[Threading.CancellationToken]$Token){
    if($Package.packageKindA -cne 'DefinitionZip' -or $Package.packageKindB -cne 'DefinitionZip' -or
       $Package.definitionA.doctypeIgnored -or $Package.definitionB.doctypeIgnored -or
       $Package.nodeInventoryPolicy -cne 'AWithOrdinalDeltaB' -or $Package.xmlStructure.status -cne 'Different' -or
       $Package.xmlStructure.differences.Count -eq 0){return}
    $rootAttributes=$false
    $uuidPositions=[Collections.Generic.List[string]]::new()
    $oldValues=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $newValues=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach($difference in $Package.xmlStructure.differences){
        $Token.ThrowIfCancellationRequested()
        if($Scope.ReviewDefinitionRoot -ceq 'Disregard' -and $difference.position -cmatch '^/[0-9]+/@' -and
           (!$difference.A -or $difference.A.nodeType -ceq 'Attribute') -and
           (!$difference.B -or $difference.B.nodeType -ceq 'Attribute')){
            $rootAttributes=$true
        }elseif($Scope.ReviewDefinitionUuid -ceq 'Disregard' -and $difference.condition -ceq 'Different' -and
            $difference.position -cmatch '^/(?:[0-9]+/){3,}$' -and $difference.A.nodeType -cin @('Text','CDATA') -and
            $difference.A.nodeType -ceq $difference.B.nodeType -and
            ![string]::IsNullOrWhiteSpace($difference.A.value) -and ![string]::IsNullOrWhiteSpace($difference.B.value)){
            $uuidPositions.Add($difference.position)
            [void]$oldValues.Add($difference.A.value)
            [void]$newValues.Add($difference.B.value)
        }else{return}
    }
    # A value that disappeared at one candidate and reappeared at another
    # may have moved instead of being replaced in place.
    if($uuidPositions.Count -gt 0 -and ($oldValues.Overlaps($newValues) -or
        -not [CentralBC.Comparator.XmlStructuralObservation]::ProvesUuidTextCorrespondence(
            $Package.definitionA.independentNodes,$uuidPositions,$Token))){return}
    [pscustomobject]@{rootAttributes=$rootAttributes;uuidPositions=$uuidPositions.ToArray()}
}

# An optional member preview can fail without making its parent package partial.
function Test-BcXmlReviewMemberCoverage($Package,[Threading.CancellationToken]$Token){
    foreach($entry in $Package.entries){
        $Token.ThrowIfCancellationRequested()
        if($entry.textStatus -ceq 'NestedZipIncomplete' -or
           ($entry.workbook -and $entry.workbook.status -cne 'ObservedWorkbookFields') -or
           ($entry.nestedPackage -and ($entry.nestedPackage.status -cne 'ObservedInternalBytes' -or
           $entry.nestedPackage.pathConflicts.Count -gt 0 -or
           -not (Test-BcXmlReviewMemberCoverage $entry.nestedPackage $Token)))){return $false}
    }
    return $true
}

# Keep the physical triggers immutable; a recommendation requires every changed
# member to be proven cosmetic. Otherwise use the highest remaining ranked
# trigger, or retain the physical priority if unranked evidence is substantive.
function Get-BcScanCosmeticPackageReview {
    param($Package,$Scope,[Threading.CancellationToken]$CancellationToken=[Threading.CancellationToken]::None)
    if($null -eq $Scope -or ($Scope.ReviewVersion -cne 'Disregard' -and $Scope.ReviewEol -cne 'Disregard' -and $Scope.ReviewDefinitionRoot -cne 'Disregard' -and $Scope.ReviewDefinitionUuid -cne 'Disregard')){return}
    if($Package.status -cne 'ObservedInternalBytes' -or $Package.memberCoverage -cne 'VerifiedAllMembers' -or
       $Package.scanDetailCoverage -ceq 'SelectedComponents' -or @($Package.pathConflicts).Count -gt 0 -or
       $Package.definitionReview.priority -ceq 'ReviewUndetermined'){return}
    $xmlException=if($Scope.ReviewDefinitionRoot -ceq 'Disregard' -or $Scope.ReviewDefinitionUuid -ceq 'Disregard'){
        Get-BcDefinitionXmlReviewException $Package $Scope $CancellationToken
    }
    if($xmlException -and -not (Test-BcXmlReviewMemberCoverage $Package $CancellationToken)){$xmlException=$null}
    if(-not $xmlException -and $Scope.ReviewVersion -cne 'Disregard' -and $Scope.ReviewEol -cne 'Disregard'){return}
    $version=$false;$eol=$false;$changed=0;$unknownRank=$false;$remainingRank=0
    $ranks=[Collections.Generic.Dictionary[string,int]]::new([StringComparer]::Ordinal)
    foreach($trigger in @($Package.definitionReview.triggers)){if($null -ne $trigger){$ranks[$trigger.path]=[int]$trigger.rank}}
    $cosmetic=[Collections.Generic.List[object]]::new()
    $remaining=[Collections.Generic.List[object]]::new()
    foreach($entry in $Package.entries){
        if($entry.condition -ceq 'Equal'){continue}
        if($entry.condition -cnotin @('Different','OnlyA','OnlyB')){return}
        $changed++
        if($xmlException -and ($entry.path -ceq $Package.definitionA.entry -or
            $entry.path.StartsWith('Editor/',[StringComparison]::Ordinal))){
            $member=[ordered]@{path=$entry.path}
            if($xmlException.rootAttributes){$member['rootAttributes']=$true}
            if($xmlException.uuidPositions.Count){$member['uuidValues']=$true}
            $cosmetic.Add([pscustomobject]$member)
            continue
        }
        $memberVersion=$false;$memberEol=$false
        if($entry.condition -ceq 'Different'){
            if($Scope.ReviewVersion -ceq 'Disregard' -and $entry.path -ceq $Package.definitionA.entry -and
               $entry.path -ceq $Package.definitionB.entry -and $Package.scanReviewVersion.change -ceq 'Changed'){
                if($Package.scanReviewVersion.exclusive -ceq 'Proven'){$memberVersion=$true}
                elseif($Scope.ReviewEol -ceq 'Disregard' -and $Package.scanReviewVersion.versionAndEol){$memberVersion=$true;$memberEol=$true}
            }
            if($Scope.ReviewEol -ceq 'Disregard' -and $entry.scanEolOnly -eq $true){$memberEol=$true}
            $nested=$entry.nestedPackage.scanReview
            if($nested -and $nested.allChangesCosmetic -eq $true -and $nested.priority -cin @('ReviewRecommendedVersion','ReviewRecommendedEol','ReviewRecommendedVersionEol')){
                if((!$nested.version -or $Scope.ReviewVersion -ceq 'Disregard') -and (!$nested.eol -or $Scope.ReviewEol -ceq 'Disregard')){
                    $memberVersion=$memberVersion -or $nested.version;$memberEol=$memberEol -or $nested.eol
                }
            }
        }
        if($memberVersion -or $memberEol){
            $version=$version -or $memberVersion;$eol=$eol -or $memberEol
            $cosmetic.Add([pscustomobject]@{path=$entry.path;version=$memberVersion;eol=$memberEol})
        }else{
            $rank=0
            if(!$ranks.TryGetValue([string]$entry.path,[ref]$rank)){$unknownRank=$true}
            $remainingRank=[Math]::Max($remainingRank,$rank)
            $remaining.Add([pscustomobject]@{path=$entry.path;condition=$entry.condition;rank=$rank})
        }
    }
    if($changed -eq 0 -or (!$version -and !$eol -and !$xmlException)){return}
    if($remaining.Count -eq 0){
        $priority=if($xmlException.uuidPositions.Count -and $xmlException.rootAttributes){'ReviewRecommendedRootAttributesUuid'}
        elseif($xmlException.uuidPositions.Count){'ReviewRecommendedUuid'}
        elseif($xmlException.rootAttributes){'ReviewRecommendedRootAttributes'}elseif($version -and $eol){'ReviewRecommendedVersionEol'}elseif($version){'ReviewRecommendedVersion'}else{'ReviewRecommendedEol'}
    }elseif($unknownRank){$priority=$Package.definitionReview.priority;if(!$priority){return}}
    else{$priority=switch($remainingRank){3{'ReviewHigh'} 2{'ReviewIdeal'} 1{'ReviewPoint'} default{$Package.definitionReview.priority}}}
    $review=[ordered]@{priority=$priority;version=$version;eol=$eol;changedMembers=$changed;originalPriority=$Package.definitionReview.priority;
        cosmeticMembers=$cosmetic.ToArray();remainingMembers=$remaining.ToArray();allChangesCosmetic=($remaining.Count -eq 0)}
    if($xmlException.rootAttributes){$review['rootAttributes']=$true}
    if($xmlException.uuidPositions.Count){$review['uuidPositions']=$xmlException.uuidPositions}
    [pscustomobject]$review
}
