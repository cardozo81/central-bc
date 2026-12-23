# Integration fixtures for the early plan and sealed session.
param([string]$ManifestPath,[string]$ExpectedManifestSha256)
$ErrorActionPreference='Stop'
$runtime=Join-Path $PSScriptRoot '../runtime'
# Prepare the same verified runtime required by the real isolated producer.
# Build before selecting fixtures, then load once in a fresh host.
if(-not $ManifestPath){
    $buildDirectory=Join-Path ([IO.Path]::GetTempPath()) ('bc-scope-runtime-'+[guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($buildDirectory)
    try{
        $built=& (Join-Path $PSScriptRoot 'Build-ComparatorRuntime.ps1') -Directory $buildDirectory
        $hostExe=(Get-Process -Id $PID).Path
        & $hostExe -NoProfile -STA -File $PSCommandPath -ManifestPath $built.manifestPath -ExpectedManifestSha256 $built.manifestSha256
        if($LASTEXITCODE -ne 0){throw 'Verified scan scope fixture failed.'}
    }finally{if([IO.Directory]::Exists($buildDirectory)){[IO.Directory]::Delete($buildDirectory,$true)}}
    return
}
& (Join-Path $runtime 'initialize-comparator.ps1') -RuntimeManifest $ManifestPath -ExpectedManifestSha256 $ExpectedManifestSha256|Out-Null
. (Join-Path $runtime 'comparison-session.ps1')
. (Join-Path $runtime 'presentation.ps1')
. (Join-Path $runtime 'bundle-export.ps1')
. (Join-Path $runtime 'scan-investigation.ps1')
. (Join-Path $runtime 'scan-plan.ps1')
function Read-BcScopeBundleEntry($Archive,[string]$Name){
    $entry=$Archive.GetEntry($Name)
    if(!$entry){throw ('Missing bundle entry: '+$Name)}
    $reader=[IO.StreamReader]::new($entry.Open())
    try{return $reader.ReadToEnd()}finally{$reader.Dispose()}
}
function Assert-BcEarly($condition,[string]$message){if(-not $condition){throw $message}}
$root=Join-Path ([IO.Path]::GetTempPath()) ('bc-scope-'+[guid]::NewGuid().ToString('N'))
try{
    $a=Join-Path $root 'A';$b=Join-Path $root 'B'
    foreach($dir in @($a,$b)){[void][IO.Directory]::CreateDirectory($dir)}
    [IO.File]::WriteAllText((Join-Path $a 'style.css'),'a{}')
    [IO.File]::WriteAllText((Join-Path $b 'style.css'),'b{}')
    [IO.File]::WriteAllText((Join-Path $a 'only-a.css'),'a{}')
    [IO.File]::WriteAllText((Join-Path $b 'only-b.css'),'b{}')
    [IO.File]::WriteAllText((Join-Path $a 'script.js'),'a')
    [IO.File]::WriteAllText((Join-Path $b 'script.js'),'b')
    [IO.File]::WriteAllText((Join-Path $a 'not-a-valid.zip'),'bad')
    [IO.File]::WriteAllText((Join-Path $b 'not-a-valid.zip'),'other bad')
    $events=@(Invoke-BcRepositoryObservation $a $b -ScanScope @{FormatOperator='Only';FormatKeys=@('css')})
    Assert-BcEarly ($events[0].scanScope.coverage -eq 'SelectedFormats') 'Restricted coverage is explicit.'
    Assert-BcEarly ($events[0].scanScope.excludedPairs -eq 2) 'Excluded pairs counted.'
    Assert-BcEarly ($events[0].pairCount -eq 3 -and $events[-1].status -eq 'ObservedStable') 'Only selected pair and exclusives observed.'
    Assert-BcEarly ($events[-1].revalidatedFiles -eq 4) 'Only eligible file contents revalidated.'
    $pairs=@($events|Where-Object {$_.event -eq 'Pair'})
    Assert-BcEarly (@($pairs|Where-Object {$_.identity.Condition -eq 'PairedFile'}).Count -eq 1) 'Original pairing preserved.'
    Assert-BcEarly (@($pairs|Where-Object {$_.identity.Condition -eq 'OnlyA'}).Count -eq 1) 'Only A retained.'
    Assert-BcEarly (@($pairs|Where-Object {$_.identity.Condition -eq 'OnlyB'}).Count -eq 1) 'Only B retained.'
    $events=@(Invoke-BcRepositoryObservation $a $b -ScanScope @{FormatOperator='Except';FormatKeys=@('js');ExtraExtensions=@('zip')})
    Assert-BcEarly ($events[0].scanScope.excludedPairs -eq 2 -and $events[-1].status -eq 'ObservedStable') 'Except formats work.'
    $session=New-BcComparisonSession -A $a -B $b -ScanScope @{FormatOperator='Only';FormatKeys=@('css')}
    try{
        Assert-BcEarly ($session.status -eq 'ObservedStable' -and $session.store.IsSealed) 'Selected scope seals a stable session.'
        Assert-BcEarly ($session.observedCount -eq 3 -and $session.initial.scanScope.selectedCommonPairs -eq 1) 'Selected counts preserved.'
        Assert-BcEarly ($session.initial.scanScope.excludedPairs -eq 2 -and $session.final.revalidatedFiles -eq 4) 'Coverage and revalidation recorded.'
        Assert-BcEarly ($session.initial.scanScope.earlyExcludedPairs -eq 2 -and $session.initial.scanScope.retainedPairs -eq 3 -and $session.initial.scanScope.observedCandidatePairs -eq 3) 'Early exclusion, observation and retention separated.'
    }finally{if($session.store){$session.store.Dispose()}}
    # Independent existence filters operate on nominal file pairs, not source inventories.
    $rawPlan=[CentralBC.Comparator.Pairing]::Plan([CentralBC.Comparator.Discovery]::Inventory($a,1000,[Threading.CancellationToken]::None),[CentralBC.Comparator.Discovery]::Inventory($b,1000,[Threading.CancellationToken]::None))
    foreach($fixture in @(@{mode='Both';count=1;conditions=@('PairedFile')},@{mode='OnlyA';count=1;conditions=@('OnlyA')},@{mode='OnlyB';count=1;conditions=@('OnlyB')},@{mode='Exclusive';count=2;conditions=@('OnlyA','OnlyB')})){
        $selected=Select-BcScanEarlyPlan $rawPlan (Resolve-BcScanScope @{FormatOperator='Only';FormatKeys=@('css');ExistenceMode=$fixture.mode})
        Assert-BcEarly ($selected.plan.Count -eq $fixture.count -and @($selected.plan|Where-Object {$_.Condition -cnotin $fixture.conditions}).Count -eq 0) ('Existence selection: '+$fixture.mode)
    }
    $ordinary=@(Invoke-BcRepositoryObservation $a $b)
    $explicit=@(Invoke-BcRepositoryObservation $a $b -ScanScope @{FormatOperator='All'})
    Assert-BcEarly ($null -eq $ordinary[0].scanScope -and $null -eq $explicit[0].scanScope) 'Complete contract remains unchanged.'
    Assert-BcEarly ($ordinary[0].pairCount -eq $explicit[0].pairCount -and $ordinary[-1].status -eq $explicit[-1].status) 'Default and explicit All equivalent.'
    $events=@(Invoke-BcRepositoryObservation $a $b -ScanScope @{FormatOperator='Only';FormatKeys=@('zip-definition')})
    Assert-BcEarly ($events[-1].status -eq 'Partial' -and $events[-1].scanScope.indeterminateZipPairs -eq 1) 'Corrupt ZIP classification is indeterminate, not excluded.'
    foreach($dir in @($a,$b)){[IO.File]::Delete((Join-Path $dir 'not-a-valid.zip'))}
    function New-BcScopeZip([string]$Path,[Collections.IDictionary]$Entries){
        $stream=[IO.File]::Create($Path)
        try{
            $archive=[IO.Compression.ZipArchive]::new($stream,[IO.Compression.ZipArchiveMode]::Create,$true)
            try{
                foreach($name in $Entries.Keys){
                    $entry=$archive.CreateEntry($name)
                    $entry.LastWriteTime=[DateTimeOffset]::new(2020,1,1,0,0,0,[TimeSpan]::Zero)
                    $writer=[IO.StreamWriter]::new($entry.Open(),[Text.UTF8Encoding]::new($false))
                    try{$writer.Write([string]$Entries[$name])}finally{$writer.Dispose()}
                }
            }finally{$archive.Dispose()}
        }finally{$stream.Dispose()}
    }
    $definition=[ordered]@{'Definition_Synthetic.xml'='<Product name="Synthetic" modelType="api" skyeEditorVersion="1"><Item>same</Item></Product>'; 'Editor/Comment.txt'='comment'; 'data.txt'='same'}
    $generic=[ordered]@{'data.txt'='generic'}
    New-BcScopeZip (Join-Path $a 'definition.zip') $definition
    [IO.File]::Copy((Join-Path $a 'definition.zip'),(Join-Path $b 'definition.zip'))
    New-BcScopeZip (Join-Path $a 'mixed.zip') $definition
    New-BcScopeZip (Join-Path $b 'mixed.zip') $generic
    New-BcScopeZip (Join-Path $a 'generic.zip') $generic
    [IO.File]::Copy((Join-Path $a 'generic.zip'),(Join-Path $b 'generic.zip'))
    New-BcScopeZip (Join-Path $a 'only-generic.zip') $generic
    New-BcScopeZip (Join-Path $b 'only-definition.zip') $definition
    $events=@(Invoke-BcRepositoryObservation $a $b -ScanScope @{FormatOperator='Only';FormatKeys=@('zip-definition')})
    Assert-BcEarly ($events[-1].scanScope.structurallyExcludedPairs -eq 2) 'Generic equal pair and exclusive generic excluded.'
    Assert-BcEarly ($events[-1].scanScope.selectedPairCount -eq 3 -and $events[-1].scanScope.indeterminateZipPairs -eq 0) 'Equal, mixed and exclusive Definition retained.'
    $definition['Editor/History.log']='not valid history'
    New-BcScopeZip (Join-Path $a 'components.zip') $definition
    $definition['data.txt']='changed outside detailed scope'
    New-BcScopeZip (Join-Path $b 'components.zip') $definition
    $events=@(Invoke-BcRepositoryObservation $a $b -ScanScope @{FormatOperator='Only';FormatKeys=@('zip-definition');ComponentOperator='Only';ComponentKeys=@('Main')})
    Assert-BcEarly ($events[-1].scanScope.selectedPairCount -eq 4 -and $events[-1].scanScope.indeterminateZipPairs -eq 0) 'Component selection preserves classified pairs.'

    # Independent fixtures for strict literal version proof and indexed investigation.
    $va=Join-Path $root 'VersionA';$vb=Join-Path $root 'VersionB'
    foreach($dir in @($va,$vb)){[void][IO.Directory]::CreateDirectory($dir)}
    $xml1='<Product name="Synthetic" modelType="api" skyeEditorVersion="1.2"><Item>same</Item></Product>'
    $xml2=$xml1.Replace('skyeEditorVersion="1.2"','skyeEditorVersion="1.2.0"')
    $history='<History><Entry Prop="DefaultValue" User="Ana" Timestamp="2026-12-18T12:00:00Z" NewStr="cliente"><Node Name="Field" Type="Attribute"><Parent Name="Synthetic"/></Node></Entry></History>'
    $packA=[ordered]@{'Definition_Synthetic.xml'=$xml1;'Editor/Comment.txt'='Cliente';'Editor/History.log'=$history}
    $packB=[ordered]@{'Definition_Synthetic.xml'=$xml2;'Editor/Comment.txt'='Cliente';'Editor/History.log'=$history}
    $legacyA=[ordered]@{'Definition_Synthetic.xml'=$xml1.Replace('skyeEditorVersion','skyeEditorVerion');'Editor/Comment.txt'='Cliente';'Editor/History.log'=$history}
    $legacyB=[ordered]@{'Definition_Synthetic.xml'=$xml2.Replace('skyeEditorVersion','skyeEditorVerion');'Editor/Comment.txt'='Cliente';'Editor/History.log'=$history}
    New-BcScopeZip (Join-Path $va 'version.zip') $legacyA
    New-BcScopeZip (Join-Path $vb 'version.zip') $legacyB
    New-BcScopeZip (Join-Path $va 'other.zip') $packA
    $packB['Editor/Comment.txt']='Outro'
    New-BcScopeZip (Join-Path $vb 'other.zip') $packB
    New-BcScopeZip (Join-Path $va 'equal.zip') $packA
    [IO.File]::Copy((Join-Path $va 'equal.zip'),(Join-Path $vb 'equal.zip'))
    $scope=@{FormatOperator='Only';FormatKeys=@('zip-definition');VersionMode='OnlyVersion'}
    $session=New-BcComparisonSession -A $va -B $vb -ScanScope $scope
    try{
        Assert-BcEarly ($session.status -ceq 'ObservedStable') ('Version investigation sealed. Status={0}; diagnostic={1}; failureKind={2}; phase={3}; final={4}; incomplete={5}' -f $session.status,$session.diagnostic,$session.failureKind,$session.failurePhase,$session.final.status,(ConvertTo-Json -InputObject $session.incompleteDiagnostics -Depth 8 -Compress))
        $page=Get-BcPresentationPage $session -ScanInvestigation Match
        Assert-BcEarly ($page.total -eq 1 -and $page.rows[0].Path -ceq 'version.zip') 'Only literal version change matches; concurrent comment change does not.'
        $view=Get-BcPresentationDetail $session $page.rows[0].Id -OmitRawJson -LazySupplementary
        Assert-BcEarly ($view.detail.package.scanVersion.exclusive -ceq 'Proven') 'Verified exclusive change.'
        Assert-BcEarly ($view.detail.package.scanVersion.versionA -ceq '1.2' -and $view.detail.package.scanVersion.versionB -ceq '1.2.0') 'No numeric normalization.'
        Assert-BcEarly ($view.detail.package.definitionReview.priority -ceq 'ReviewHigh') 'Investigation must not alter revision priority.'
    }finally{if($session.store){$session.store.Dispose()}}
    $versionXmlA="<!-- comment > <Product skyeEditorVersion=`"comment`"/> -->`r`n<ns:Product xmlns:ns=`"urn:synthetic`" name=`"Synthetic`" ns:skyeEditorVersion=`"qualified`" note=`"literal skyeEditorVersion='fake'`" skyeEditorVersion=`"1`"><ns:Child><ns:Value>same</ns:Value></ns:Child></ns:Product>`r`n"
    $versionXmlB=$versionXmlA.Replace('skyeEditorVersion="1"','skyeEditorVersion="2"').Replace("`r`n","`n")
    $versionDefinitionA=[pscustomobject]@{status='Recognized';entry='Definition_Synthetic.xml';metadata=@{skyeEditorVersion='1'};document=[xml]$versionXmlA}
    $versionDefinitionB=[pscustomobject]@{status='Recognized';entry='Definition_Synthetic.xml';metadata=@{skyeEditorVersion='2'};document=[xml]$versionXmlB}
    $utf8NoBom=[Text.UTF8Encoding]::new($false)
    $versionBytesA=$utf8NoBom.GetBytes($versionXmlA);$versionBytesB=$utf8NoBom.GetBytes($versionXmlB)
    $versionEvidence=Get-BcScanVersionEvidence $versionDefinitionA $versionDefinitionB @() @() $versionBytesA $versionBytesB 1048576 ([Threading.CancellationToken]::None) -AllowEol
    Assert-BcEarly ($versionEvidence.exclusive -ceq 'Disproven' -and $versionEvidence.versionAndEol) 'Version and EOL combination proves the true namespaced root attribute despite comments and attribute-like text.'
    $substantiveXmlB=$versionXmlB.Replace('<ns:Value>same</ns:Value>','<ns:Value>changed</ns:Value>')
    $substantiveDefinitionB=[pscustomobject]@{status='Recognized';entry='Definition_Synthetic.xml';metadata=@{skyeEditorVersion='2'};document=[xml]$substantiveXmlB}
    $substantiveBytesB=$utf8NoBom.GetBytes($substantiveXmlB)
    $substantiveEvidence=Get-BcScanVersionEvidence $versionDefinitionA $substantiveDefinitionB @() @() $versionBytesA $substantiveBytesB 1048576 ([Threading.CancellationToken]::None) -AllowEol
    Assert-BcEarly (-not $substantiveEvidence.versionAndEol -and $substantiveEvidence.exclusive -ceq 'Disproven') 'A substantive nested XML change remains above version and EOL review policies.'
    $scope.VersionMode='ExceptOnlyVersion'
    $events=@(Invoke-BcRepositoryObservation $va $vb -ScanScope $scope)
    Assert-BcEarly ($events[-1].scanScope.investigationExcludedPairs -eq 1 -and $events[-1].scanScope.investigationMatchedPairs -eq 2) 'Except exclusive version keeps equal and other-change cases.'
    $scope=@{FormatOperator='Only';FormatKeys=@('zip-definition');UserOperator='Only';UserText='ANA';AttributeOperator='Only';AttributeText='Synthetic';PeriodOperator='Only';DateFrom='18/12/2026';DateTo='18/12/2026'}
    $events=@(Invoke-BcRepositoryObservation $va $vb -ScanScope $scope)
    Assert-BcEarly ($events[-1].scanScope.investigationMatchedPairs -eq 3) 'Equal ZIP/history also investigated.'
    $scope.HistoryRecords='Different'
    $events=@(Invoke-BcRepositoryObservation $va $vb -ScanScope $scope)
    Assert-BcEarly ($events[-1].scanScope.investigationMatchedPairs -eq 0 -and $events[-1].scanScope.investigationExcludedPairs -eq 3) 'Identical history yields no divergent records.'
    # Homologation reproducer: exact history user, unrelated fields and comments.
    $ha=Join-Path $root 'HistoryA';$hb=Join-Path $root 'HistoryB'
    foreach($dir in @($ha,$hb)){[void][IO.Directory]::CreateDirectory($dir)}
    $record='<History><Entry Prop="DefaultValue" User="jrcardozo" Timestamp="2026-12-18T12:00:00Z" NewStr="cliente"><Node Name="Field" Type="Attribute"><Parent Name="Synthetic"/></Node></Entry></History>'
    $wrong=$record.Replace('User="jrcardozo"','User="other"').Replace('Prop="DefaultValue"','Prop="jrcardozo"').Replace('<History>','<History><!-- jrcardozo -->')
    $fixture=@(
        @{name='positive-a.zip';a=$record;b=$wrong},
        @{name='positive-b.zip';a=$wrong;b=$record.Replace('jrcardozo','JRCARDOZO')},
        @{name='prefix.zip';a=$record.Replace('jrcardozo','ajrcardozo');b=$wrong},
        @{name='suffix.zip';a=$wrong;b=$record.Replace('jrcardozo','jrcardozo2')},
        @{name='wrong-field.zip';a=$wrong;b=$wrong}
    )
    foreach($item in $fixture){
        New-BcScopeZip (Join-Path $ha $item.name) ([ordered]@{'Definition_Synthetic.xml'=$xml1;'Editor/Comment.txt'='cliente';'Editor/History.log'=$item.a})
        New-BcScopeZip (Join-Path $hb $item.name) ([ordered]@{'Definition_Synthetic.xml'=$xml1;'Editor/Comment.txt'='cliente';'Editor/History.log'=$item.b})
    }
    foreach($mode in @('Coordinator','Workers')){
        $exactSession=New-BcComparisonSession -A $ha -B $hb -MaxWorkers 2 -SerializationMode $mode -ScanScope @{FormatOperator='Only';FormatKeys=@('zip-definition');UserOperator='Only';UserText='jrcardozo'}
        try{
            Assert-BcEarly ($exactSession.status -ceq 'ObservedStable') ('Exact-user session '+$mode)
            $exactPage=Get-BcPresentationPage $exactSession -ScanInvestigation Match
            Assert-BcEarly ($exactPage.total -eq 2) ('Only two exact user matches: '+$mode)
            foreach($side in @('A','B')){
                $hit=@($exactPage.rows|Where-Object {$_.Path -ceq ('positive-'+$side.ToLowerInvariant()+'.zip')})[0]
                Assert-BcEarly ($hit.ScanCorrespondence -match ('· '+$side+' · 1 registro')) ('Indexed side and count '+$mode+' '+$side)
                $hitView=Get-BcPresentationDetail $exactSession $hit.Id -OmitRawJson -LazySupplementary
                $matches=@(Get-BcConfirmedMatchRows $hitView $exactSession)
                $positiveMatches=@($matches|Where-Object {$_.highlight})
                Assert-BcEarly ($positiveMatches.Count -eq 1 -and $positiveMatches[0].side -ceq $side -and $positiveMatches[0].value -ieq 'jrcardozo') 'Structured evidence uses actual matching record only.'
                Assert-BcEarly (@($matches|Where-Object {$_.side -cne $side -or $_.record -cne $positiveMatches[0].record}).Count -eq 0) 'Context belongs only to the same confirmed record and side.'
                Assert-BcEarly (@($matches|Where-Object {$_.field -ceq 'Timestamp original' -and $_.value -ceq '2026-12-18T12:00:00Z' -and -not $_.highlight}).Count -eq 1) 'Original timestamp remains visible even without date criterion.'
            }
        }finally{if($exactSession.store){$exactSession.store.Dispose()}}
    }
    # Small real Definition ZIPs: symmetric unilateral presence, exact user,
    # Parent/@Name (not Prop), equal history and incomplete projection.
    $ua=Join-Path $root 'UnilateralA';$ub=Join-Path $root 'UnilateralB'
    foreach($dir in @($ua,$ub)){[void][IO.Directory]::CreateDirectory($dir)}
    $positive='<History><Entry Prop="Other" User="Ana" Timestamp="2026-12-18T12:00:00Z" NewStr="needle"><Node Name="Field" Type="Attribute"><Parent Name="TargetAttribute"/></Node></Entry></History>'
    $propertyOnly=$positive.Replace('Prop="Other"','Prop="TargetAttribute"').Replace('Parent Name="TargetAttribute"','Parent Name="Other"')
    $similar=$positive.Replace('User="Ana"','User="Ana2"')
    $ambiguous=$positive.Replace('<Parent Name="TargetAttribute"/>','<Parent Name="First"/><Parent Name="Second"/>')
    $blankXml=$xml1.Replace('skyeEditorVersion="1.2"','skyeEditorVersion="   "')
    foreach($item in @(
        @{dir=$ua;name='only-a.zip';xml=$xml1.Replace('skyeEditorVersion','skyeEditorVerion');history=$positive},
        @{dir=$ub;name='only-b.zip';xml=$xml2;history=$positive},
        @{dir=$ua;name='equal.zip';xml=$xml1;history=$positive},
        @{dir=$ub;name='equal.zip';xml=$xml1;history=$positive},
        @{dir=$ua;name='property.zip';xml=$xml1;history=$propertyOnly},
        @{dir=$ub;name='similar.zip';xml=$xml1;history=$similar},
        @{dir=$ua;name='ambiguous.zip';xml=$xml1;history=$ambiguous},
        @{dir=$ub;name='blank.zip';xml=$blankXml;history=$propertyOnly}
    )){
        New-BcScopeZip (Join-Path $item.dir $item.name) ([ordered]@{'Definition_Synthetic.xml'=$item.xml;'Editor/History.log'=$item.history})
    }
    foreach($mode in @('Coordinator','Workers')){
        $unilateralScope=@{FormatOperator='Only';FormatKeys=@('zip-definition');ExistenceMode='Exclusive';VersionMode='NoCounterpart';UserOperator='Only';UserText='ANA';AttributeOperator='Only';AttributeText='targetattribute';HistoryTextOperator='Only';HistoryText='needle'}
        $unilateralSession=New-BcComparisonSession -A $ua -B $ub -MaxWorkers 2 -SerializationMode $mode -ScanScope $unilateralScope
        try{
            Assert-BcEarly ($unilateralSession.status -ceq 'ObservedStable') ('Unilateral session stable: '+$unilateralSession.status+' | '+$unilateralSession.diagnostic)
            $unilateralPage=Get-BcPresentationPage $unilateralSession -ScanInvestigation Match
            Assert-BcEarly ($unilateralPage.total -eq 2) ('Only symmetric unilateral matches: '+$mode)
            foreach($side in @('A','B')){
                $hit=@($unilateralPage.rows|Where-Object {$_.Path -ceq ('only-'+$side.ToLowerInvariant()+'.zip')})[0]
                Assert-BcEarly ($hit.Category -ceq ('Only'+$side)) ('Unilateral physical category preserved: '+$side)
                $detail=Get-BcPresentationDetail $unilateralSession $hit.Id -OmitRawJson -LazySupplementary
                Assert-BcEarly ($detail.detail.package.scanVersion.change -ceq 'NoCounterpart' -and $detail.detail.package.scanVersion.exclusive -ceq 'Disproven') 'Unilateral is not exclusive version change.'
                $opposite=if($side -ceq 'A'){'B'}else{'A'}
                Assert-BcEarly ($detail.detail.package.scanVersion.('versionState'+$side) -ceq 'Present' -and $detail.detail.package.scanVersion.('versionState'+$opposite) -ceq 'DefinitionAbsent') 'Version evidence states survive coordinator/worker serialization.'
                $rows=@(Get-BcConfirmedMatchRows $detail $unilateralSession)
                Assert-BcEarly (@($rows|Where-Object {$_.side -ceq $side -and $_.field -like 'Atributo*' -and $_.value -ceq 'TargetAttribute'}).Count -eq 1) 'Actual Parent field survives serialization and indexing.'
                Assert-BcEarly (@($rows|Where-Object {$_.side -ceq $side -and $_.field -ceq 'skyeEditorVersion'}).Count -eq 1) 'Existing side version is presented.'
            }
        }finally{if($unilateralSession.store){$unilateralSession.store.Dispose()}}
    }
    # Reuse small unilateral fixtures to exercise index, diagnostics and
    # export for an empty version without treating absence as a match.
    $versionSession=New-BcComparisonSession -A $ua -B $ub -ScanScope @{FormatOperator='Only';FormatKeys=@('zip-definition');VersionMode='NoCounterpart'}
    try{
        Assert-BcEarly ($versionSession.status -ceq 'ObservedStable') 'Version-state-only session is physically stable.'
        $blankPage=Get-BcPresentationPage $versionSession -Query 'blank.zip' -ScanInvestigation Indeterminate -IncompleteOnly
        Assert-BcEarly ($blankPage.total -eq 1 -and $blankPage.rows[0].InvestigationIncomplete -and -not $blankPage.rows[0].Incomplete) 'Blank unilateral version is independently queryable as semantic uncertainty.'
        Assert-BcEarly ($blankPage.rows[0].ScanCorrespondence.Contains('A=DefinitionAbsent') -and $blankPage.rows[0].ScanCorrespondence.Contains('B=Empty')) 'Index distinguishes absent side and blank attribute.'
        $blankDetail=Get-BcPresentationDetail $versionSession $blankPage.rows[0].Id -OmitRawJson -LazySupplementary
        Assert-BcEarly ($blankDetail.detail.package.scanVersion.versionStateA -ceq 'DefinitionAbsent' -and $blankDetail.detail.package.scanVersion.versionStateB -ceq 'Empty') 'Detailed evidence retains both states.'
        $events=@($versionSession.supplementaryDiagnostics|Where-Object {$_.kind -ceq 'InvestigationCoverageIncomplete' -and $_.path -ceq 'blank.zip'})
        Assert-BcEarly ($events.Count -eq 1 -and ($events[0].details -join ' ').Contains('B=Empty')) 'Technical diagnostic distinguishes version state.'
        $versionStream=[IO.MemoryStream]::new()
        try{
            $built=Export-BcComparisonBundleToStream $versionSession $versionStream -Filter @{Query='blank.zip';ScanInvestigation='Indeterminate';IncompleteOnly=$true}
            $verified=Test-BcComparisonBundleStream $versionStream $versionSession.id
            Assert-BcEarly ($built.status -ceq 'BuiltExperimental' -and $verified.records -eq 1) 'Version-state export retains filtered evidence.'
            $archive=[IO.Compression.ZipArchive]::new($versionStream,[IO.Compression.ZipArchiveMode]::Read,$true)
            try{
                $csv=@(Read-BcScopeBundleEntry $archive 'inventory.csv'|ConvertFrom-Csv)
                $json=Read-BcScopeBundleEntry $archive ('pair-'+$blankPage.rows[0].Id+'.json')|ConvertFrom-Json
                Assert-BcEarly ($csv.Count -eq 1 -and $csv[0].scanCorrespondence.Contains('B=Empty') -and $json.exclusiveFile.packagePreview.scanVersion.versionStateB -ceq 'Empty') 'CSV and JSON agree on empty version state.'
            }finally{$archive.Dispose()}
        }finally{$versionStream.Dispose()}
    }finally{if($versionSession.store){$versionSession.store.Dispose()}}
    $equalScope=@{FormatOperator='Only';FormatKeys=@('zip-definition');UserOperator='Only';UserText='Ana';AttributeOperator='Only';AttributeText='TargetAttribute';HistoryTextOperator='Only';HistoryText='needle'}
    $equalSession=New-BcComparisonSession -A $ua -B $ub -ScanScope $equalScope
    try{
        Assert-BcEarly ($equalSession.status -ceq 'ObservedStable') ('Equal session stable: '+$equalSession.status+' | '+$equalSession.diagnostic)
        $equalPage=Get-BcPresentationPage $equalSession -Category Equal -ScanInvestigation Match
        Assert-BcEarly ($equalPage.total -eq 1) 'Identical Definition remains a confirmed investigation result.'
        $equalDetail=Get-BcPresentationDetail $equalSession $equalPage.rows[0].Id -OmitRawJson -LazySupplementary
        $literalSections=@($equalDetail.diffSections|Where-Object {$_.memberPath -ceq 'Editor/History.log' -and $_.status -ceq 'LiteralPreview'})
        Assert-BcEarly ($literalSections.Count -eq 2) 'Equal history has two bounded original views, not fabricated differences.'
        foreach($section in $literalSections){
            Assert-BcEarly (Test-BcSectionHasPositiveInvestigation $section $equalDetail.detail.package $equalSession.initial.scanScope.effective) 'Positive evidence section must remain unfolded.'
            Assert-BcEarly ((Get-BcNextDifference -Rows $section.rows) -eq -1) 'Original-only lines are not differences.'
            $splitIndex=@(Get-BcSplitIndex -Rows $section.rows)
            Assert-BcEarly ((Get-BcProjectedDifference -Rows $section.rows -Index $splitIndex) -eq -1) 'Split original-only lines are not differences.'
        }
        $unrelatedSection=[pscustomobject]@{memberPath='unrelated.txt'}
        Assert-BcEarly (-not (Test-BcSectionHasPositiveInvestigation $unrelatedSection $equalDetail.detail.package $equalSession.initial.scanScope.effective)) 'Unrelated sections retain context folding.'
        $dateRows=ConvertFrom-BcEvidenceArrayJson '[{"timestampLiteral":"2026-12-18T12:00:00-03:00","newValue":"2026-12-18T12:00:00Z"}]' 1
        Assert-BcEarly ($dateRows[0].timestampLiteral -is [string] -and $dateRows[0].timestampLiteral -ceq '2026-12-18T12:00:00-03:00' -and $dateRows[0].newValue -ceq '2026-12-18T12:00:00Z') 'Presentation preserves ISO literals on host with or without DateKind.'
        if($PSVersionTable.PSEdition -ceq 'Core'){
            $legacyLiteral=ConvertFrom-BcLegacyCoreLiteralJson '{"items":[{"timestampLiteral":"2026-12-18T12:00:00-03:00","newValue":"2026-12-18T12:00:00Z","empty":[],"one":[1],"missing":null,"flag":true}]}'
            $item=$legacyLiteral.items[0]
            Assert-BcEarly ($legacyLiteral.items -is [array] -and $legacyLiteral.items.Count -eq 1 -and $item.timestampLiteral -is [string] -and $item.timestampLiteral -ceq '2026-12-18T12:00:00-03:00' -and $item.newValue -ceq '2026-12-18T12:00:00Z' -and $item.empty -is [array] -and $item.empty.Count -eq 0 -and $item.one -is [array] -and $item.one.Count -eq 1 -and $null -eq $item.missing -and $item.flag -eq $true) 'Legacy Core fallback preserves literal dates and nested array/null/Boolean shapes.'
        }
        $equalBundle=[IO.MemoryStream]::new()
        try{
            $built=Export-BcComparisonBundleToStream $equalSession $equalBundle -Filter @{Category='Equal';ScanInvestigation='Match'}
            $verified=Test-BcComparisonBundleStream $equalBundle $equalSession.id
            Assert-BcEarly ($built.status -ceq 'BuiltExperimental' -and $verified.records -eq 1) 'Equal investigated original views export without fabricated changes.'
            $archive=[IO.Compression.ZipArchive]::new($equalBundle,[IO.Compression.ZipArchiveMode]::Read,$true)
            try{
                $csv=@(Read-BcScopeBundleEntry $archive 'inventory.csv'|ConvertFrom-Csv)
                $html=[System.Net.WebUtility]::HtmlDecode((Read-BcScopeBundleEntry $archive ('pair-'+$equalPage.rows[0].Id+'.html')))
                Assert-BcEarly ($csv.Count -eq 1 -and $csv[0].scanCorrespondence.Contains('TargetAttribute')) 'Export includes actual indexed correspondence.'
                Assert-BcEarly ($html.Contains('Parent/@Name') -and $html.Contains('TargetAttribute') -and $html.Contains('class="filter-hit"')) 'Offline evidence displays verified structured fields.'
                $literalFiles=@($archive.Entries|Where-Object {$_.FullName -like 'diff-*.html'})
                Assert-BcEarly ($literalFiles.Count -eq 2) 'Both equal original views exported.'
                foreach($file in $literalFiles){
                    $raw=Read-BcScopeBundleEntry $archive $file.FullName
                    Assert-BcEarly ($raw.Contains('class="filter-hit"') -and $raw.Contains('TargetAttribute')) 'Original offline diff highlights the confirmed literals.'
                }
            }finally{$archive.Dispose()}
        }finally{$equalBundle.Dispose()}
        $uncertainPage=Get-BcPresentationPage $equalSession -ScanInvestigation Indeterminate
        Assert-BcEarly (@($uncertainPage.rows|Where-Object {$_.Path -ceq 'ambiguous.zip'}).Count -eq 1) 'Ambiguous Parent is not a negative attribute proof.'
    }finally{if($equalSession.store){$equalSession.store.Dispose()}}
    # Unresolved main XML structure is not a proven generic ZIP, even when
    # all formats are selected. Negative equal history must not retain a preview.
    $pa=Join-Path $root 'PreviewA';$pb=Join-Path $root 'PreviewB'
    foreach($dir in @($pa,$pb)){[void][IO.Directory]::CreateDirectory($dir)}
    $multiple=[ordered]@{'Definition_One.xml'=$xml1;'Definition_Two.xml'=$xml1;'Editor/History.log'=$positive}
    $negative=[ordered]@{'Definition_Synthetic.xml'=$xml1;'Editor/History.log'=$propertyOnly}
    New-BcScopeZip (Join-Path $pa 'multiple.zip') $multiple
    New-BcScopeZip (Join-Path $pb 'multiple.zip') $multiple
    New-BcScopeZip (Join-Path $pa 'negative.zip') $negative
    New-BcScopeZip (Join-Path $pb 'negative.zip') $negative
    $previewScope=@{FormatOperator='All';AttributeOperator='Only';AttributeText='TargetAttribute'}
    $previewEvents=@(Invoke-BcRepositoryObservation $pa $pb -ScanScope $previewScope)
    $multipleEvent=@($previewEvents|Where-Object {$_.event -ceq 'Pair' -and $_.file.RelativePath -ceq 'multiple.zip'})[0]
    Assert-BcEarly ($multipleEvent.scanInvestigationDecision -ceq 'Indeterminate' -and $multipleEvent.file.BinaryStatus -ceq 'Equal') 'Unresolved Definition kept as indeterminate independently of physical equality.'
    # Keep a negative result using another uncertain criterion? No: a proven
    # negative is excluded by policy. Use the same existing package motor
    # directly to assert that it does not allocate the optional literal preview.
    $negativeBytes=[IO.File]::ReadAllBytes((Join-Path $pa 'negative.zip'))
    $negativeCapture=[pscustomobject]@{Evidence=[pscustomobject]@{BinaryStatus='Equal';RelativePath='negative.zip'};Left=[pscustomobject]@{Bytes=$negativeBytes};Right=[pscustomobject]@{Bytes=$negativeBytes}}
    $negativePackage=Compare-BcCapturedPackage -Captured $negativeCapture -ScanScope (Resolve-BcScanScope $previewScope)
    $negativeHistory=@($negativePackage.entries|Where-Object {$_.path -ceq 'Editor/History.log'})[0]
    Assert-BcEarly ($negativePackage.scanHistory.decision -ceq 'NoMatch' -and $null -ne $negativeHistory -and $null -eq $negativeHistory.literalPreview) 'Negative equal history does not consume optional literal preview.'
    # Small real ZIPs with heterogeneous timestamp representations. A date-only
    # search must not rely on the user entering the same string as the XML.
    $dateA=Join-Path $root 'DateA';$dateB=Join-Path $root 'DateB'
    foreach($dir in @($dateA,$dateB)){[void][IO.Directory]::CreateDirectory($dir)}
    foreach($item in @(
        @{dir=$dateA;name='iso-space.zip';stamp='2026-12-18 23:59:59.999'},
        @{dir=$dateB;name='br-clock.zip';stamp='18/12/2026 09:30:00'},
        @{dir=$dateA;name='offset.zip';stamp='2026-12-18T23:59:59-03:00'},
        @{dir=$dateB;name='outside.zip';stamp='2026-12-19T00:00:00+14:00'},
        @{dir=$dateB;name='invalid.zip';stamp='2026-12-18 25:00:00'}
    )){
        New-BcScopeZip (Join-Path $item.dir $item.name) ([ordered]@{'Definition_Synthetic.xml'=$xml1;'Editor/History.log'=$positive.Replace('2026-12-18T12:00:00Z',$item.stamp)})
    }
    $periodEqual=[ordered]@{'Definition_Synthetic.xml'=$xml1;'Editor/History.log'=$positive.Replace('2026-12-18T12:00:00Z','2026-12-18 12:00:00')}
    New-BcScopeZip (Join-Path $dateA 'equal-date.zip') $periodEqual
    New-BcScopeZip (Join-Path $dateB 'equal-date.zip') $periodEqual
    foreach($mode in @('Coordinator','Workers')){
        $dateScope=@{FormatOperator='Only';FormatKeys=@('zip-definition');PeriodOperator='Only';DateFrom='2026-12-18';DateTo='18/12/2026'}
        $dateSession=New-BcComparisonSession -A $dateA -B $dateB -MaxWorkers 2 -SerializationMode $mode -ScanScope $dateScope
        try{
            Assert-BcEarly ($dateSession.status -ceq 'ObservedStable') ('Period session stable: '+$dateSession.status+' | '+$dateSession.diagnostic)
            $datePage=Get-BcPresentationPage $dateSession -ScanInvestigation Match
            Assert-BcEarly ($datePage.total -eq 4) ('Three literal formats and equal pair match same calendar day: '+$mode)
            foreach($hit in $datePage.rows){
                $dateDetail=Get-BcPresentationDetail $dateSession $hit.Id -OmitRawJson -LazySupplementary
                $dateFields=@(Get-BcConfirmedMatchRows $dateDetail $dateSession|Where-Object {$_.field -ceq 'Timestamp original'})
                $expectedSides=if($hit.Path -ceq 'equal-date.zip'){2}else{1}
                Assert-BcEarly ($dateFields.Count -eq $expectedSides -and $dateFields[0].highlight -and $hit.ScanCorrespondence.Contains($dateFields[0].value)) 'Original timestamp in correspondence and file index.'
                if($hit.Path -ceq 'equal-date.zip'){
                    $sections=@($dateDetail.diffSections|Where-Object {$_.memberPath -ceq 'Editor/History.log' -and $_.status -ceq 'LiteralPreview'})
                    Assert-BcEarly ($sections.Count -eq 2) 'Period-only equality has two literal views.'
                    foreach($section in $sections){
                        Assert-BcEarly (Test-BcSectionHasPositiveInvestigation $section $dateDetail.detail.package $dateSession.initial.scanScope.effective) 'Period-only section is prioritized.'
                        $page=Get-BcDiffPresentationPage -Rows $section.rows -Offset 0 -Limit 100
                        Set-BcHistoryTextHighlights $page $section $dateDetail.detail.package $dateSession.initial.scanScope.effective $false
                        Assert-BcEarly ((@($page.rows|ForEach-Object {$_.segments}|Where-Object {$_.filterHit}|ForEach-Object {$_.text}) -join '') -ceq '2026-12-18 12:00:00') 'Period-only original view highlights the timestamp.'
                    }
                }
            }
            $unknownPage=Get-BcPresentationPage $dateSession -ScanInvestigation Indeterminate
            Assert-BcEarly ($unknownPage.total -eq 1 -and $unknownPage.rows[0].Path -ceq 'invalid.zip') 'Invalid date retained as uncertainty.'
            $incompleteDatePage=Get-BcPresentationPage $dateSession -IncompleteOnly -ScanInvestigation Indeterminate
            Assert-BcEarly ($dateSession.status -ceq 'ObservedStable' -and $incompleteDatePage.total -eq 1 -and $incompleteDatePage.rows[0].Path -ceq 'invalid.zip' -and $incompleteDatePage.rows[0].InvestigationIncomplete -and -not $incompleteDatePage.rows[0].Incomplete) 'Semantic incompleteness remains queryable in a stable physically complete session.'
            Assert-BcEarly (@($dateSession.supplementaryDiagnostics|Where-Object {$_.kind -ceq 'InvestigationCoverageIncomplete' -and $_.path -ceq 'invalid.zip'}).Count -eq 1) 'Semantic incompleteness has its own diagnostic without invalidating the physical session.'
            $unknownDetail=Get-BcPresentationDetail $dateSession $unknownPage.rows[0].Id -OmitRawJson -LazySupplementary
            Assert-BcEarly (@($unknownDetail.detail.package.scanHistory.sides|Where-Object {$_.periodUnrecognizedRecords -eq 1}).Count -eq 1) 'Unknown date count survives serialization.'
        }finally{if($dateSession.store){$dateSession.store.Dispose()}}
    }
    $periodPaint=Resolve-BcScanScope @{PeriodOperator='Only';DateFrom='18/12/2026';DateTo='18/12/2026'}
    $line='<Entry Timestamp="2026-12-18 14:30:00" NewStr="2026-12-18 14:30:00"/><Entry Timestamp="2026-12-19T00:00:00Z"/>'
    $segments=@([pscustomobject]@{text=$line.Substring(0,25);tone='Remove';changed=$true},[pscustomobject]@{text=$line.Substring(25);tone='Equal';changed=$false})
    $painted=@(Get-BcHistoryPeriodHighlightSegments $segments $periodPaint (Get-BcScanHistoryPeriodBounds $periodPaint))
    Assert-BcEarly ((($painted|ForEach-Object {$_.text}) -join '') -ceq $line) 'Period paint preserves text and segment boundaries.'
    Assert-BcEarly ((($painted|Where-Object {$_.filterHit}|ForEach-Object {$_.text}) -join '') -ceq '2026-12-18 14:30:00') 'Only the valid Timestamp attribute is highlighted, not same literal in other fields or outside date.'
    $periodPaint.PeriodOperator='Except'
    Assert-BcEarly (-not @((Get-BcHistoryPeriodHighlightSegments $segments $periodPaint)|Where-Object {$_.filterHit}).Count) 'Period exclusion does not highlight.'
    $blankDefinition=[pscustomobject]@{status='Recognized';metadata=@{skyeEditorVersion='   '}}
    $absentDefinition=[pscustomobject]@{status='Absent';metadata=$null}
    Assert-BcEarly ((Get-BcScanVersionChangeDecision $blankDefinition $absentDefinition) -ceq 'Indeterminate') 'Blank unilateral version is not available.'
    $parsedAmbiguous=[CentralBC.Comparator.HistoryObservation]::ObserveCaptured([Text.Encoding]::UTF8.GetBytes($ambiguous),10,4096,[Threading.CancellationToken]::None)
    $exclusionScope=Resolve-BcScanScope @{HistoryTextOperator='Except';HistoryText='Second'}
    Assert-BcEarly ($parsedAmbiguous.status -ceq 'PartialKnownFields' -and (Get-BcScanHistoryRecordDecision $exclusionScope $parsedAmbiguous.records[0]) -ceq 'Indeterminate') 'Ambiguous parent cannot prove a free-text exclusion.'
    $segments=@([pscustomobject]@{text='cli';tone='Remove';changed=$true},[pscustomobject]@{text='ente demais';tone='Equal';changed=$false})
    $painted=@(Get-BcFilterHighlightSegments $segments 'CLIENTE')
    Assert-BcEarly ((($painted|ForEach-Object {$_.text}) -join '') -ceq 'cliente demais') 'Filter highlight preserves literal text.'
    Assert-BcEarly ((($painted|Where-Object {$_.filterHit}|ForEach-Object {$_.text}) -join '') -ceq 'cliente' -and $painted[0].tone -ceq 'Remove') 'Match crosses segments without rewriting diff tones.'
    $historyPaintScope=Resolve-BcScanScope @{UserOperator='Only';UserText='ana';AttributeOperator='Only';AttributeText='Synthetic';HistoryTextOperator='Only';HistoryText='cliente'}
    $historyPaintPackage=[pscustomobject]@{scanInvestigationDecision='Match';scanHistory=[pscustomobject]@{decision='Match';sides=@([pscustomobject]@{side='A';matchedIndexes=@(1)},[pscustomobject]@{side='B';matchedIndexes=@()})}}
    $historyPaintSection=[pscustomobject]@{memberPath='Editor/History.log'}
    $literal='<Entry User="ana" Prop="Synthetic" NewStr="cliente"><Node Name="Synthetic"><Parent Name="Synthetic"/></Node></Entry><Entry User="anabel" NewStr="ana"/>'
    $historyPaintPage=[pscustomobject]@{rows=@([pscustomobject]@{segmentsA=@([pscustomobject]@{text=$literal;tone='Remove';changed=$true});segmentsB=@([pscustomobject]@{text=$literal;tone='Add';changed=$true})})}
    Set-BcHistoryTextHighlights $historyPaintPage $historyPaintSection $historyPaintPackage $historyPaintScope $true
    Assert-BcEarly ((($historyPaintPage.rows[0].segmentsA|Where-Object {$_.filterHit}|ForEach-Object {$_.text}) -join '|') -ceq 'ana|cliente|Synthetic') 'Only exact User, Parent Name and free text are highlighted; Prop, Node Name and other users are not.'
    Assert-BcEarly (-not @($historyPaintPage.rows[0].segmentsB|Where-Object {$_.filterHit}).Count) 'Unmatched side remains unpainted.'
    $historyPaintPage=[pscustomobject]@{rows=@([pscustomobject]@{kind='Remove';segments=@([pscustomobject]@{text=$literal;tone='Remove';changed=$true})})}
    Set-BcHistoryTextHighlights $historyPaintPage $historyPaintSection $historyPaintPackage $historyPaintScope $false
    Assert-BcEarly ((($historyPaintPage.rows[0].segments|Where-Object {$_.filterHit}|ForEach-Object {$_.text}) -join '|') -ceq 'ana|cliente|Synthetic') 'Unified history highlight.'
    $historyPaintPackage.scanInvestigationDecision='Indeterminate'
    $historyPaintPage=[pscustomobject]@{rows=@([pscustomobject]@{kind='Remove';segments=@([pscustomobject]@{text=$literal;tone='Remove';changed=$true})})}
    Set-BcHistoryTextHighlights $historyPaintPage $historyPaintSection $historyPaintPackage $historyPaintScope $false
    Assert-BcEarly (-not @($historyPaintPage.rows[0].segments|Where-Object {$_.filterHit}).Count) 'Incomplete combined investigation does not paint positive record terms.'
    $escapedScope=Resolve-BcScanScope @{UserOperator='Only';UserText='Ana & Bia';AttributeOperator='Only';AttributeText='A&B';PeriodOperator='Only';DateFrom='18/12/2026';DateTo='18/12/2026'}
    $escaped='<Entry User="Ana &amp; Bia" Timestamp="2026-12-18" NewStr="User=''Ana &amp; Bia'' Timestamp=''2026-12-18''"><Node Name="A&amp;B"><Parent Name="A&amp;B"/></Node></Entry>'
    $segments=@([pscustomobject]@{text=$escaped;tone='Equal';changed=$false})
    $painted=@(Get-BcHistoryStructuredHighlightSegments $segments $escapedScope (Get-BcScanHistoryPeriodBounds $escapedScope))
    Assert-BcEarly ((($painted|ForEach-Object {$_.text}) -join '') -ceq $escaped) 'Escaped structured values preserve raw text.'
    Assert-BcEarly ((($painted|Where-Object {$_.filterHit}|ForEach-Object {$_.text}) -join '|') -ceq 'Ana &amp; Bia|2026-12-18|A&amp;B') 'Only correct escaped XML attributes are highlighted.'
    # Multiline start tags are projected independently on each side; the
    # original row text and tones must survive unchanged, even across a diff.
    $multiScope=Resolve-BcScanScope @{UserOperator='Only';UserText='ana';AttributeOperator='Only';AttributeText='Synthetic';PeriodOperator='Only';DateFrom='18/12/2026';DateTo='18/12/2026'}
    $historyPaintPackage.scanInvestigationDecision='Match'
    $multiLines=@('<Entry',' User="ana"',' Timestamp="2026-12-18">','<Node><Parent',' Name="Synthetic"/>','</Node></Entry>')
    $multiRows=@(for($i=0;$i -lt $multiLines.Count;$i++){
        [pscustomobject]@{kind='Equal';lineA=$i+1;lineB=$i+1;segmentsA=@([pscustomobject]@{text=$multiLines[$i];tone='Equal';changed=$false});segmentsB=@([pscustomobject]@{text=$multiLines[$i];tone='Equal';changed=$false});segments=@([pscustomobject]@{text=$multiLines[$i];tone='Equal';changed=$false})}
    })
    $multiPage=[pscustomobject]@{rows=$multiRows}
    Set-BcHistoryTextHighlights $multiPage $historyPaintSection $historyPaintPackage $multiScope $true
    Assert-BcEarly ((($multiRows|ForEach-Object {$_.segmentsA}|Where-Object {$_.filterHit}|ForEach-Object {$_.text}) -join '|') -ceq 'ana|2026-12-18|Synthetic') 'Split highlights complete multiline tags on confirmed side.'
    Assert-BcEarly (-not @($multiRows|ForEach-Object {$_.segmentsB}|Where-Object {$_.filterHit}).Count) 'Multiline unmatched side remains unpainted.'
    for($i=0;$i -lt $multiLines.Count;$i++){
        Assert-BcEarly ((($multiRows[$i].segmentsA|ForEach-Object {$_.text}) -join '') -ceq $multiLines[$i]) 'Multiline projection preserves original row.'
    }
    Set-BcHistoryTextHighlights $multiPage $historyPaintSection $historyPaintPackage $multiScope $false
    Assert-BcEarly ((($multiRows|ForEach-Object {$_.segments}|Where-Object {$_.filterHit}|ForEach-Object {$_.text}) -join '|') -ceq 'ana|2026-12-18|Synthetic') 'Unified highlights complete multiline tags.'
    $gapPage=[pscustomobject]@{rows=@(
        [pscustomobject]@{kind='Equal';lineA=1;segmentsA=@([pscustomobject]@{text='<Entry';tone='Equal';changed=$false})},
        [pscustomobject]@{kind='Equal';lineA=3;segmentsA=@([pscustomobject]@{text=' User="ana"/>';tone='Equal';changed=$false})}
    )}
    Set-BcHistoryTextHighlights $gapPage $historyPaintSection $historyPaintPackage $multiScope $true
    Assert-BcEarly (-not @($gapPage.rows|ForEach-Object {$_.segmentsA}|Where-Object {$_.filterHit}).Count) 'Do not manufacture a complete tag across a missing source line.'
    # SKYE externo is an existing literal text format, not a ZIP alias.
    $sa=Join-Path $root 'SkyeA';$sb=Join-Path $root 'SkyeB'
    foreach($dir in @($sa,$sb)){[void][IO.Directory]::CreateDirectory($dir)}
    [IO.File]::WriteAllText((Join-Path $sa 'literal.skye'),'old')
    [IO.File]::WriteAllText((Join-Path $sb 'literal.skye'),'new')
    $skyeSession=New-BcComparisonSession -A $sa -B $sb -ScanScope @{FormatOperator='Only';FormatKeys=@('skye')}
    try{
        Assert-BcEarly ($skyeSession.status -ceq 'ObservedStable') 'External SKYE remains a literal text format.'
        $skyePage=Get-BcPresentationPage $skyeSession
        Assert-BcEarly ($skyePage.total -eq 1 -and $skyePage.rows[0].Category -ceq 'Different' -and $skyePage.rows[0].ContentKind -ceq 'DeclaredText') 'SKYE text retains existing engine.'
    }finally{if($skyeSession.store){$skyeSession.store.Dispose()}}
    $utf8=[Text.UTF8Encoding]::new($false)
    [IO.File]::WriteAllText((Join-Path $va 'eol.txt'),"one`r`ntwo`r`n",$utf8)
    [IO.File]::WriteAllText((Join-Path $vb 'eol.txt'),"one`ntwo`n",$utf8)
    [IO.File]::WriteAllText((Join-Path $va 'terminal.txt'),"same`n",$utf8)
    [IO.File]::WriteAllText((Join-Path $vb 'terminal.txt'),'same',$utf8)
    [IO.File]::WriteAllText((Join-Path $va 'mixed-eol.txt'),"one`r`ntwo`rthree`n",$utf8)
    [IO.File]::WriteAllText((Join-Path $vb 'mixed-eol.txt'),"one`ntwo`r`nthree`r",$utf8)
    [IO.File]::WriteAllText((Join-Path $va 'space.txt'),"one `r`ntwo`n",$utf8)
    [IO.File]::WriteAllText((Join-Path $vb 'space.txt'),"one`ntwo`n",$utf8)
    [IO.File]::WriteAllText((Join-Path $va 'blank.txt'),"one`r`n`r`ntwo`n",$utf8)
    [IO.File]::WriteAllText((Join-Path $vb 'blank.txt'),"one`ntwo`n",$utf8)
    [IO.File]::WriteAllText((Join-Path $va 'bom.txt'),"one`r`ntwo`n",[Text.UTF8Encoding]::new($true))
    [IO.File]::WriteAllText((Join-Path $vb 'bom.txt'),"one`ntwo`n",$utf8)
    [IO.File]::WriteAllText((Join-Path $va 'encoding.txt'),"one`r`ntwo`n",[Text.UnicodeEncoding]::new($false,$true))
    [IO.File]::WriteAllText((Join-Path $vb 'encoding.txt'),"one`ntwo`n",$utf8)
    $packB['Editor/Comment.txt']='Cliente'
    $packA['Definition_Synthetic.xml']=$xml1.Replace('<Item>',"`r`n<Item>")
    $packB['Definition_Synthetic.xml']=$xml2.Replace('<Item>',"`n<Item>")
    New-BcScopeZip (Join-Path $va 'combined.zip') $packA
    New-BcScopeZip (Join-Path $vb 'combined.zip') $packB
    $packA['Definition_Synthetic.xml']=$xml1
    $packB['Definition_Synthetic.xml']=$xml2.Replace('>same<','>changed<')
    New-BcScopeZip (Join-Path $va 'substantive.zip') $packA
    New-BcScopeZip (Join-Path $vb 'substantive.zip') $packB
    $packB['Definition_Synthetic.xml']=$xml2
    $packB['Editor/History.log']=$history.Replace('User="Ana"','User="Bia"')
    New-BcScopeZip (Join-Path $va 'history-change.zip') $packA
    New-BcScopeZip (Join-Path $vb 'history-change.zip') $packB
    $reviewScope=@{ReviewVersion='Disregard';ReviewEol='Disregard'}
    $session=New-BcComparisonSession -A $va -B $vb -ScanScope $reviewScope
    try{
        Assert-BcEarly ($session.status -ceq 'ObservedStable' -and $session.initial.scanScope.coverage -ceq 'FullWithReviewPolicy') ('Review-only policy preserves full coverage. Status={0}; diagnostic={1}; incomplete={2}' -f $session.status,$session.diagnostic,(ConvertTo-Json -InputObject $session.incompleteDiagnostics -Depth 8 -Compress))
        Assert-BcEarly ($session.initial.scanScope.excludedPairs -eq 0) 'No paths excluded by review.'
        $versionPage=Get-BcPresentationPage $session -ReviewPriority ReviewRecommendedVersion
        $eolPage=Get-BcPresentationPage $session -ReviewPriority ReviewRecommendedEol
        $combinedPage=Get-BcPresentationPage $session -ReviewPriority ReviewRecommendedVersionEol
        $disregarded=Get-BcPresentationPage $session -ReviewPriority ReviewDisregarded
        $relevant=Get-BcPresentationPage $session -ReviewPriority ReviewRelevant
        $allReviews=Get-BcPresentationPage $session
        Assert-BcEarly ($disregarded.total -eq ($versionPage.total+$eolPage.total+$combinedPage.total)) 'Disregarded filter covers all proven cosmetic priorities in fixture.'
        Assert-BcEarly (($relevant.total+$disregarded.total) -eq $allReviews.total) 'Review filters partition evidence without dropping physical rows.'
        Assert-BcEarly ($versionPage.total -eq 1 -and $versionPage.rows[0].Path -ceq 'version.zip') 'Version-only review indexed.'
        Assert-BcEarly ($eolPage.total -eq 2 -and @($eolPage.rows|Where-Object {$_.Path -cin @('eol.txt','mixed-eol.txt')}).Count -eq 2) 'Mixed EOL is eligible; BOM, encoding, spaces, blank lines and terminal changes are not.'
        foreach($row in $eolPage.rows){Assert-BcEarly ($row.Category -ceq 'Different') 'EOL policy does not rewrite binary condition.'}
        Assert-BcEarly ($combinedPage.total -eq 1 -and $combinedPage.rows[0].Path -ceq 'combined.zip') 'Combined proof indexed.'
        $detail=Get-BcPresentationDetail $session $combinedPage.rows[0].Id -OmitRawJson -LazySupplementary
        Assert-BcEarly ($detail.detail.package.definitionReview.priority -ceq 'ReviewHigh' -and $detail.detail.package.scanReview.priority -ceq 'ReviewRecommendedVersionEol') 'Original physical priority and configured priority are both retained.'
        Assert-BcEarly ((Get-BcPresentationPage $session -ReviewPriority ReviewPoint -Query 'other.zip').total -eq 1) 'Substantive comment retains point priority, not a cosmetic recommendation.'
        Assert-BcEarly ((Get-BcPresentationPage $session -ReviewPriority ReviewIdeal -Query 'history-change.zip').total -eq 1) 'Substantive history retains ideal priority.'
        Assert-BcEarly ((Get-BcPresentationPage $session -ReviewPriority ReviewHigh -Query 'substantive.zip').total -eq 1) 'Substantive main XML remains high priority.'
        $other=Get-BcPresentationPage $session -ReviewPriority ReviewPoint -Query 'other.zip'
        $otherDetail=Get-BcPresentationDetail $session $other.rows[0].Id -OmitRawJson -LazySupplementary
        Assert-BcEarly ($otherDetail.detail.package.definitionReview.priority -ceq 'ReviewHigh' -and !$otherDetail.detail.package.scanReview.allChangesCosmetic -and @($otherDetail.detail.package.scanReview.remainingMembers).Count -eq 1) 'Physical triggers and relevant member trace both preserved.'
        # The filtered bundle is a projection of sealed evidence, not a new scan.
        $stream=[IO.MemoryStream]::new()
        try{
            $built=Export-BcComparisonBundleToStream $session $stream -Filter @{ReviewPriority='ReviewPoint';Query='other.zip'}
            $verified=Test-BcComparisonBundleStream $stream $session.id
            Assert-BcEarly ($built.status -ceq 'BuiltExperimental' -and $verified.records -eq 1) 'Scoped filtered bundle integrity verified.'
            $archive=[IO.Compression.ZipArchive]::new($stream,[IO.Compression.ZipArchiveMode]::Read,$true)
            try{
                $manifest=Read-BcScopeBundleEntry $archive 'manifest.json'|ConvertFrom-Json
                $csv=@(Read-BcScopeBundleEntry $archive 'inventory.csv'|ConvertFrom-Csv)
                $html=[System.Net.WebUtility]::HtmlDecode((Read-BcScopeBundleEntry $archive 'list-1.html'))
                $json=Read-BcScopeBundleEntry $archive ('pair-'+$other.rows[0].Id+'.json')|ConvertFrom-Json
                Assert-BcEarly ($manifest.initial.scanScope.coverage -ceq 'FullWithReviewPolicy' -and $manifest.filter.ReviewPriority -ceq 'ReviewPoint') 'Manifest retains executed scope and later filter.'
                Assert-BcEarly ($csv.Count -eq 1 -and $csv[0].category -ceq 'Different' -and $csv[0].reviewPriority -ceq 'ReviewPoint' -and $csv[0].originalReviewPriority -ceq 'ReviewHigh' -and $csv[0].memberCoverage -ceq 'VerifiedAllMembers' -and $csv[0].sha256A -cne $csv[0].sha256B) 'CSV retains both physical identity and projected review.'
                Assert-BcEarly ($html.Contains('Revisão pontual') -and $html.Contains('Investigação')) 'HTML projects the same scoped classification.'
                Assert-BcEarly ($json.package.definitionReview.priority -ceq 'ReviewHigh' -and $json.package.scanReview.priority -ceq 'ReviewPoint') 'JSON preserves original and projected review.'
            }finally{$archive.Dispose()}
        }finally{$stream.Dispose()}
        # Temporarily hide source roots: query/filter must still use captured index.
        $movedA=$va+'-hidden';$movedB=$vb+'-hidden'
        [IO.Directory]::Move($va,$movedA)
        try{
            [IO.Directory]::Move($vb,$movedB)
            try{Assert-BcEarly ((Get-BcPresentationPage $session -ReviewPriority ReviewPoint -Query 'other.zip').total -eq 1) 'Posterior filtering needs no source reads.'}
            finally{[IO.Directory]::Move($movedB,$vb)}
        }finally{[IO.Directory]::Move($movedA,$va)}
    }finally{if($session.store){$session.store.Dispose()}}
    foreach($policy in @(@{ReviewVersion='Disregard'},@{ReviewEol='Disregard'})){
        $independent=New-BcComparisonSession -A $va -B $vb -ScanScope $policy
        try{
            Assert-BcEarly ($independent.status -ceq 'ObservedStable') 'Independent policy session stable.'
            Assert-BcEarly ((Get-BcPresentationPage $independent -ReviewPriority ReviewHigh -Query 'combined.zip').total -eq 1) 'Neither option alone ignores combined XML changes.'
            if($policy.ReviewVersion){
                Assert-BcEarly ((Get-BcPresentationPage $independent -ReviewPriority ReviewRecommendedVersion -Query 'version.zip').total -eq 1) 'Version-only policy works.'
                Assert-BcEarly ((Get-BcPresentationPage $independent -ReviewPriority ReviewRecommendedEol).total -eq 0) 'EOL opt-in independent.'
            }else{
                Assert-BcEarly ((Get-BcPresentationPage $independent -ReviewPriority ReviewRecommendedEol).total -eq 2) 'EOL-only policy works.'
                Assert-BcEarly ((Get-BcPresentationPage $independent -ReviewPriority ReviewRecommendedVersion).total -eq 0) 'Version opt-in independent.'
            }
        }finally{if($independent.store){$independent.store.Dispose()}}
    }
    # Measured restriction: identical fixture, complete vs selected text.
    $measure=@()
    foreach($mode in @('Full','Restricted')){
        $timer=[Diagnostics.Stopwatch]::StartNew()
        $params=@{A=$va;B=$vb;MaxWorkers=2}
        if($mode -ceq 'Restricted'){$params.ScanScope=@{FormatOperator='Only';FormatKeys=@('txt')}}
        $sample=New-BcComparisonSession @params
        $timer.Stop()
        try{
            Assert-BcEarly ($sample.status -ceq 'ObservedStable') ('Benchmark fixture stable: mode={0}; status={1}; diagnostic={2}; final={3}; incomplete={4}' -f $mode,$sample.status,$sample.diagnostic,$sample.final.status,(ConvertTo-Json -InputObject $sample.incompleteDiagnostics -Depth 8 -Compress))
            if($mode -ceq 'Full'){
                $defaultPage=Get-BcPresentationPage $sample -Query 'version.zip'
                Assert-BcEarly ($defaultPage.total -eq 1 -and $defaultPage.rows[0].ReviewPriority -ceq 'ReviewHigh' -and $defaultPage.rows[0].ScanCorrespondence.Contains('1.2.0')) 'Default scan preserves confirmed version review and index evidence.'
                $defaultBundle=[IO.MemoryStream]::new()
                try{
                    $built=Export-BcComparisonBundleToStream $sample $defaultBundle -Filter @{Query='version.zip'}
                    Assert-BcEarly ($built.status -ceq 'BuiltExperimental' -and (Test-BcComparisonBundleStream $defaultBundle $sample.id).records -eq 1) 'Default version evidence export verified.'
                    $archive=[IO.Compression.ZipArchive]::new($defaultBundle,[IO.Compression.ZipArchiveMode]::Read,$true)
                    try{
                        $html=Read-BcScopeBundleEntry $archive ('pair-'+$defaultPage.rows[0].Id+'.html')
                        Assert-BcEarly ($html.Contains('skyeEditorVersion') -and $html.Contains('class="version-change">1.2.0</mark>')) 'Default offline detail highlights confirmed root version without requiring a filter.'
                    }finally{$archive.Dispose()}
                }finally{$defaultBundle.Dispose()}
            }
            $measure+= [pscustomobject]@{mode=$mode;elapsedMs=$timer.ElapsedMilliseconds;observed=$sample.observedCount;sourceBytes=$sample.final.timings.observedSourceBytes;revalidatedFiles=$sample.final.revalidatedFiles;logicalEvidenceBytes=$sample.logicalPayloadBytes;memorySamples=$sample.final.timings.serializationMemorySamples}
        }finally{if($sample.store){$sample.store.Dispose()}}
    }
    Assert-BcEarly ($measure[1].sourceBytes -lt $measure[0].sourceBytes -and $measure[1].revalidatedFiles -lt $measure[0].revalidatedFiles -and $measure[1].observed -lt $measure[0].observed) 'Restricted scan reduces observed source work.'
    Write-Host ('BC_SCAN_SCOPE_BENCHMARK '+(ConvertTo-Json -InputObject $measure -Depth 8 -Compress))

    # Reproduce nominal pairing with synthetic ZIPs.
    $versionRootA=Join-Path $root 'version-search-a';$versionRootB=Join-Path $root 'version-search-b'
    [void][IO.Directory]::CreateDirectory($versionRootA);[void][IO.Directory]::CreateDirectory($versionRootB)
    $oldXml='<Product name="Synthetic" modelType="api" skyeEditorVersion="10.13.1.2241"><Attributes/><Item>same</Item></Product>'
    $newXml=$oldXml.Replace('10.13.1.2241','11.0.1.0000')
    foreach($name in @('ProductOne.zip','ProductTwo.zip')){
        foreach($dir in @($versionRootA,$versionRootB)){
            New-BcScopeZip (Join-Path $dir $name) ([ordered]@{'Definition_Synthetic.xml'=$oldXml;'Editor/History.log'=$positive})
        }
    }
    New-BcScopeZip (Join-Path $versionRootB 'ProductTwo - Copy.zip') ([ordered]@{'Definition_Synthetic.xml'=$newXml;'Editor/History.log'=$positive})
    foreach($workers in @(1,2)){
        foreach($case in @(
            @{mode='Specific';side='Any';exists='All';expected=1},
            @{mode='Specific';side='B';exists='OnlyB';expected=1},
            @{mode='Specific';side='A';exists='All';expected=0},
            @{mode='Changed';side='Any';exists='All';expected=0},
            @{mode='Unchanged';side='Any';exists='All';expected=2}
        )){
            $scope=@{FormatOperator='Only';FormatKeys=@('zip-definition');VersionMode=$case.mode;VersionSide=$case.side;VersionText='11.0.1.0000';ExistenceMode=$case.exists}
            $sample=New-BcComparisonSession -A $versionRootA -B $versionRootB -MaxWorkers $workers -ScanScope $scope
            try{
                $page=Get-BcPresentationPage $sample -ScanInvestigation Match
                Assert-BcEarly ($page.total -eq $case.expected) ('Version investigation: '+$case.mode+'/'+$case.side+'/'+$case.exists+' workers='+$workers)
                if($case.mode -ceq 'Specific' -and $case.expected -eq 1){
                    Assert-BcEarly ($page.rows[0].Path -ceq 'ProductTwo - Copy.zip') 'Nominal pairing unchanged.'
                    $detail=Get-BcPresentationDetail $sample $page.rows[0].Id -OmitRawJson -LazySupplementary
                    $matches=@(Get-BcConfirmedMatchRows $detail $sample)
                    Assert-BcEarly (@($matches|Where-Object {$_.side -ceq 'B' -and $_.value -ceq '11.0.1.0000' -and $_.versionMatch}).Count -eq 1) 'Version match without paired diff is displayed.'
                }
            }finally{if($sample.store){$sample.store.Dispose()}}
        }
    }


    # V05/V10-V14/V16-V17: real ZIP observations and local preference roundtrip.
    $stateA=Join-Path $root 'version-state-a';$stateB=Join-Path $root 'version-state-b'
    foreach($dir in @($stateA,$stateB)){[void][IO.Directory]::CreateDirectory($dir)}
    foreach($fixture in @(
        @{dir=$stateA;name='legacy.zip';xml=$newXml.Replace('skyeEditorVersion','skyeEditorVerion')},
        @{dir=$stateB;name='missing.zip';xml=$newXml.Replace(' skyeEditorVersion="11.0.1.0000"','')},
        @{dir=$stateB;name='invalid.zip';xml='<Product name="Synthetic" skyeEditorVersion="11.0.1.0000">'},
        @{dir=$stateB;name='ambiguous.zip';xml=$newXml.Replace('skyeEditorVersion="11.0.1.0000"','skyeEditorVersion="11.0.1.0000" skyeEditorVerion="10.13.1.2241"')}
    )){
        New-BcScopeZip (Join-Path $fixture.dir $fixture.name) ([ordered]@{'Definition_Synthetic.xml'=$fixture.xml;'Editor/History.log'=$positive})
    }
    foreach($case in @(
        @{mode='Specific';side='A';existence='OnlyA';expected=@('legacy.zip');state='Present'},
        @{mode='AttributeAbsent';side='Any';existence='OnlyB';expected=@('missing.zip');state='AttributeAbsent'},
        @{mode='Inconclusive';side='Any';existence='OnlyB';expected=@('ambiguous.zip','invalid.zip');state='Inconclusive'}
    )){
        $scope=@{FormatOperator='Only';FormatKeys=@('zip-definition');VersionMode=$case.mode;VersionText='11.0.1.0000';VersionSide=$case.side;ExistenceMode=$case.existence;ReviewVersion='Disregard'}
        $sample=New-BcComparisonSession -A $stateA -B $stateB -ScanScope $scope
        try{
            $page=Get-BcPresentationPage $sample -ScanInvestigation Match
            Assert-BcEarly ($page.total -eq $case.expected.Count) ('Version state count: '+$case.mode)
            foreach($row in $page.rows){
                Assert-BcEarly ($row.Path -cin $case.expected -and $row.Category -ceq $case.existence) ('Nominal existence preserved: '+$row.Path)
                $detail=Get-BcPresentationDetail $sample $row.Id -OmitRawJson -LazySupplementary
                $side=if($case.existence -ceq 'OnlyA'){'A'}else{'B'}
                Assert-BcEarly ($detail.detail.package.scanVersion.('versionState'+$side) -ceq $case.state) ('Version evidence: '+$row.Path)
            }
        }finally{if($sample.store){$sample.store.Dispose()}}
    }
    $scope=@{FormatOperator='Only';FormatKeys=@('zip-definition');VersionMode='Specific';VersionText='10.13.1.2241';VersionSide='A';ExistenceMode='Both'}
    $isolationWorkspace=Join-Path $root 'version-isolation-workspace'
    [void][IO.Directory]::CreateDirectory($isolationWorkspace)
    $sample=New-BcComparisonSession -A $versionRootA -B $versionRootB -WorkspaceDirectory $isolationWorkspace -IsolationMode IsolatedZip -ScanScope $scope
    try{
        Assert-BcEarly ($sample.status -ceq 'ObservedStable') ('V14 isolated session: '+$sample.status+' | '+$sample.diagnostic)
        $page=Get-BcPresentationPage $sample -ScanInvestigation Match
        Assert-BcEarly ($page.total -eq 2) 'V14 isolated producer preserves both nominal pairs.'
        foreach($row in $page.rows){
            $detail=Get-BcPresentationDetail $sample $row.Id -OmitRawJson -LazySupplementary
            Assert-BcEarly ($detail.detail.package.scanVersion.versionA -ceq '10.13.1.2241' -and $detail.detail.package.scanVersion.versionB -ceq '10.13.1.2241') 'V14 isolated values preserved.'
        }
    }finally{if($sample.store){$sample.store.Dispose()}}
    $scope.VersionText='11.0.1.0000';$scope.VersionSide='B';$scope.ExistenceMode='OnlyB'
    $sample=New-BcComparisonSession -A $versionRootA -B $versionRootB -ScanScope $scope
    try{
        $page=Get-BcPresentationPage $sample -ScanInvestigation Match
        Assert-BcEarly ($page.total -eq 1) 'V16 export source has one match.'
        $stream=[IO.MemoryStream]::new()
        try{
            $built=Export-BcComparisonBundleToStream $sample $stream -Filter @{ScanInvestigation='Match'}
            Assert-BcEarly ($built.status -ceq 'BuiltExperimental' -and (Test-BcComparisonBundleStream $stream $sample.id).records -eq 1) 'V16 bundle verification.'
            $archive=[IO.Compression.ZipArchive]::new($stream,[IO.Compression.ZipArchiveMode]::Read,$true)
            try{
                $csv=@(Read-BcScopeBundleEntry $archive 'inventory.csv'|ConvertFrom-Csv)
                $html=Read-BcScopeBundleEntry $archive ('pair-'+$page.rows[0].Id+'.html')
                $json=Read-BcScopeBundleEntry $archive ('pair-'+$page.rows[0].Id+'.json')|ConvertFrom-Json
                Assert-BcEarly ($csv.Count -eq 1 -and $csv[0].scanCorrespondence.Contains('11.0.1.0000') -and $html.Contains('class="filter-hit">11.0.1.0000</mark>') -and $json.exclusiveFile.packagePreview.scanVersion.versionB -ceq '11.0.1.0000') 'V16 CSV/HTML/JSON agree with exact search.'
            }finally{$archive.Dispose()}
        }finally{$stream.Dispose()}
    }finally{if($sample.store){$sample.store.Dispose()}}
    . (Join-Path $runtime 'directory-selection.ps1')
    $preferences=Join-Path $root 'version-preferences.json'
    Save-BcComparatorPreferences -Selection @{A=$versionRootA;B=$versionRootB;WorkspaceDirectory=$root;ScanScope=$scope} -Path $preferences
    $reopened=Read-BcComparatorPreferences -Path $preferences
    $restored=Resolve-BcScanScope $reopened.ScanScope
    Assert-BcEarly ($reopened.A -ceq $versionRootA -and $reopened.B -ceq $versionRootB -and $reopened.WorkspaceDirectory -ceq $root -and $restored.VersionMode -ceq 'Specific' -and $restored.VersionText -ceq '11.0.1.0000' -and $restored.VersionSide -ceq 'B' -and $restored.ExistenceMode -ceq 'OnlyB') 'V17 saved version and existence filters restored.'
    $policyA=Join-Path $root 'RootPolicyA';$policyB=Join-Path $root 'RootPolicyB'
    foreach($directory in @($policyA,$policyB)){[void][IO.Directory]::CreateDirectory($directory)}
    New-BcScopeZip (Join-Path $policyA 'root-policy.zip') ([ordered]@{
        'Definition_Root.xml'='<Product name="A" modelType="api"><Metadata/></Product>'
        'Editor/Comments.xml'='<Comments/>'
        'Editor/sub/value.txt'='antes'
    })
    New-BcScopeZip (Join-Path $policyB 'root-policy.zip') ([ordered]@{
        'Definition_Root.xml'='<Product name="B" modelType="api"><Metadata/></Product>'
        'Editor/Comments.xml'='<Comments><Comment Uuid="a"><Content>Sintético</Content></Comment></Comments>'
        'Editor/sub/value.txt'='depois'
    })
    $settings=Join-Path $root 'root-policy-preferences.json'
    Save-BcComparatorPreferences -Selection @{A=$policyA;B=$policyB;ScanScope=@{ReviewDefinitionRoot='Disregard'}} -Path $settings
    $savedPolicy=(Read-BcComparatorPreferences -Path $settings).ScanScope
    Assert-BcEarly ($savedPolicy.ReviewDefinitionRoot -ceq 'Disregard') 'Definition root review policy persists by itself'
    $rootSession=New-BcComparisonSession -A $policyA -B $policyB -ScanScope $savedPolicy
    try{
        $physical=Get-BcPresentationPage $rootSession -Category Different
        $ignored=Get-BcPresentationPage $rootSession -ReviewPriority ReviewDisregarded
        $relevant=Get-BcPresentationPage $rootSession -ReviewPriority ReviewRelevant
        Assert-BcEarly ($physical.total -eq 1 -and $physical.rows[0].ReviewPriority -ceq 'ReviewRecommendedRootAttributes' -and
            $ignored.total -eq 1 -and $relevant.total -eq 0 -and $rootSession.initial.scanScope.coverage -ceq 'FullWithReviewPolicy') 'Effective review reaches the index without changing physical classification or scan coverage'
        $stream=[IO.MemoryStream]::new()
        try{
            $csvCount=Write-BcComparisonListCsv $rootSession $stream @{ReviewPriority='ReviewDisregarded'} ([Threading.CancellationToken]::None)
            $csv=[Text.Encoding]::UTF8.GetString($stream.ToArray())
            Assert-BcEarly ($csvCount -eq 1 -and $csv.Contains((Get-BcPresentationLabel 'ReviewRecommendedRootAttributes'))) 'CSV reports the effective priority'
        }finally{$stream.Dispose()}
        $package=(Get-BcPresentationDetail $rootSession $physical.rows[0].Id -OmitRawJson).detail.package
        Assert-BcEarly ($package.definitionReview.priority -ceq 'ReviewHigh' -and $package.scanReview.rootAttributes -and
            $package.entries.Count -eq 3 -and $package.entries[0].sha256A -and $package.entries[0].sha256B) 'Original priority, reason, member inventory and hashes remain sealed'
    }finally{if($rootSession.store){$rootSession.store.Dispose()}}
    foreach($side in @(@{root=$policyA;value='antes'},@{root=$policyB;value='depois'})){
        New-BcScopeZip (Join-Path $side.root 'uuid-policy.zip') ([ordered]@{
            'Definition_Uuid.xml'=('<Product name="'+$side.value+'" modelType="api"><Entity><DefinitionValueUUID>'+$side.value+'</DefinitionValueUUID></Entity></Product>')
            'Editor/sub/value.txt'=$side.value
        })
    }
    Save-BcComparatorPreferences -Selection @{A=$policyA;B=$policyB;ScanScope=@{
        ReviewDefinitionRoot='Disregard';ReviewDefinitionUuid='Disregard'}} -Path $settings
    $savedUuid=(Read-BcComparatorPreferences -Path $settings).ScanScope
    Assert-BcEarly ($savedUuid.ReviewDefinitionUuid -ceq 'Disregard' -and $savedUuid.ReviewDefinitionRoot -ceq 'Disregard') 'Both Definition review policies survive persistence'
    $uuidSession=New-BcComparisonSession -A $policyA -B $policyB -ScanScope $savedUuid
    try{
        $physical=Get-BcPresentationPage $uuidSession -Category Different
        $combined=Get-BcPresentationPage $uuidSession -ReviewPriority ReviewRecommendedRootAttributesUuid
        $disregarded=Get-BcPresentationPage $uuidSession -ReviewPriority ReviewDisregarded
        Assert-BcEarly ($physical.total -eq 2 -and $combined.total -eq 1 -and $disregarded.total -eq 2 -and
            $combined.rows[0].Path -ceq 'uuid-policy.zip') 'Effective UUID review and physical differences remain coherent'
        $stream=[IO.MemoryStream]::new()
        try{
            $csvCount=Write-BcComparisonListCsv $uuidSession $stream @{ReviewPriority='ReviewRecommendedRootAttributesUuid'} ([Threading.CancellationToken]::None)
            Assert-BcEarly ($csvCount -eq 1 -and [Text.Encoding]::UTF8.GetString($stream.ToArray()).Contains(
                (Get-BcPresentationLabel 'ReviewRecommendedRootAttributesUuid'))) 'CSV uses the combined effective priority'
        }finally{$stream.Dispose()}
        $detail=(Get-BcPresentationDetail $uuidSession $combined.rows[0].Id -OmitRawJson).detail
        Assert-BcEarly ($detail.package.definitionReview.priority -ceq 'ReviewHigh' -and $detail.package.scanReview.uuidPositions.Count -eq 1 -and
            $detail.package.xmlStructure.differences.Count -eq 2 -and $detail.package.entries.Count -eq 2) 'Original evidence and UUID justification remain sealed'
    }finally{if($uuidSession.store){$uuidSession.store.Dispose()}}
    Write-Host 'V05/V10/V11/V12/V13/V14/V16/V17 integration fixtures passed.'

}finally{
    if([IO.Directory]::Exists($root)){[IO.Directory]::Delete($root,$true)}
}
'Scan early observation fixtures passed.'
