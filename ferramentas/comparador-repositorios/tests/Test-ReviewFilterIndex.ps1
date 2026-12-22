$ErrorActionPreference='Stop'
$runtime=Join-Path $PSScriptRoot '../runtime'
if(-not ('CentralBC.Comparator.IndexedEvidenceStore' -as [type])){
    . (Join-Path $runtime 'compiler-options.ps1')
    $options=Get-BcRuntimeCompilerOptions
    Add-Type @options -Path @((Get-ChildItem -LiteralPath $runtime -Filter '*.cs' -File|Sort-Object Name).FullName)
}
. (Join-Path $runtime 'presentation.ps1')
$store=[CentralBC.Comparator.IndexedEvidenceStore]::new([IO.MemoryStream]::new(),10MB,5000)
try{
    # Exercise the authentic index predicate with stable ids. Classification
    # producers are covered separately by the format and scan-scope fixtures.
    $fixtures=@(
        @('equal.txt','Equal','DeclaredText','',$false,''),
        @('lf.txt','Different','DeclaredText','ReviewIdeal',$false,''),
        @('eol-and-text.txt','Different','DeclaredText','ReviewHigh',$false,''),
        @('text.txt','Different','DeclaredText','ReviewHigh',$false,''),
        @('version.zip','Different','Zip','ReviewRecommendedVersion',$false,'InternalContentDifferent'),
        @('version-and-text.zip','Different','Zip','ReviewHigh',$false,'InternalContentDifferent'),
        @('a.txt','OnlyA','DeclaredText','',$false,''),
        @('b.txt','OnlyB','DeclaredText','',$false,''),
        @('package.zip','Different','Zip','NoReviewTrigger',$false,'PackagingOnly'),
        @('history.zip','Different','Zip','ReviewIdeal',$false,'InternalContentDifferent'),
        @('unknown.zip','Inconclusive','Zip','ReviewUndetermined',$true,'NotEstablished'),
        @('eol-policy.txt','Different','DeclaredText','ReviewRecommendedEol',$false,''),
        @('version-eol.zip','Different','Zip','ReviewRecommendedVersionEol',$false,'InternalContentDifferent'),
        @('point.zip','Different','Zip','ReviewPoint',$false,'InternalContentDifferent')
    )
    foreach($f in $fixtures){$store.Append($f[0],'',$f[1],$f[2],$f[4],'{}',$null,$null,$false,$f[5],$f[3])}
    $store.Seal($fixtures.Count)
    $expected=[ordered]@{
        ReviewStandaloneEolOnly='2,12'
        ReviewRelevant='1,2,3,4,6,7,8,9,10,11,14'
        ReviewDisregarded='5,12,13'
        ReviewHigh='3,4,6'
        ReviewIdeal='2,10'
        ReviewPoint='14'
        ReviewRecommendedVersion='5'
        ReviewRecommendedEol='12'
        ReviewRecommendedVersionEol='13'
        NoReviewTrigger='9'
        ReviewUndetermined='11'
    }
    foreach($key in $expected.Keys){
        $page=$store.QueryPage('','','',$false,'',$false,'',$false,'Contains',$false,0,50,$key,'')
        $count=$store.QueryCount('','','',$false,'',$false,'',$false,'Contains',$false,$key,'')
        if(($page.Id -join ',') -cne $expected[$key] -or $count -ne ($expected[$key] -split ',').Count){throw "Filter mismatch: $key"}
        Write-Output ("{0} | {1} | expected {2} | actual {3} | count {4}" -f $key,(Get-BcPresentationLabel $key),$expected[$key],($page.Id -join ','),$count)
    }
    $marked=[Collections.Generic.HashSet[int]]::new()
    [void]$marked.Add(2);[void]$marked.Add(3);[void]$marked.Add(9)
    $filtered=$store.QueryHumanReviewCounts('Different','txt','DeclaredText',$false,'',$false,'',$false,'Ends',$false,'ReviewStandaloneEolOnly','','Pending',$marked)
    if(($filtered -join ',') -ne '1,1,0'){throw 'Combined pending count'}
    $page=$store.QueryPage('Different','','DeclaredText',$false,'',$false,'',$false,'Contains',$false,1,1,'','','Reviewed',$marked)
    if($page[0].Id -ne 3){throw 'Review filtering must precede pagination'}
    $paths=$store.ChangedPaths('Different','Different','','Zip',$false,'PackagingOnly',$false,'',$false,'Contains',$false,'NoReviewTrigger','','Reviewed',$marked)
    if(($paths -join ',') -cne 'package.zip'){throw 'TXT export must preserve the captured human filter'}
    $paths=$store.ChangedPaths('Different','Different','','DeclaredText',$false,'',$false,'',$false,'Contains',$false,'ReviewStandaloneEolOnly','','Pending',$marked)
    if(($paths -join ',') -cne 'eol-policy.txt'){throw 'EOL and pending filters must apply to export'}
    $incomplete=$store.QueryHumanReviewCounts('Inconclusive','','',$true,'',$false,'',$false,'Contains',$false,'ReviewUndetermined','','Pending',$marked)
    if($incomplete[0] -ne 0){throw 'Incomplete files cannot be marked reviewed'}
    Write-Output 'PASS review index, policy, pagination and TXT selection'
}finally{$store.Dispose()}

. (Join-Path $runtime 'bundle-export.ps1')
$store=[CentralBC.Comparator.IndexedEvidenceStore]::new([IO.MemoryStream]::new(),10MB,5000)
try{
    for($i=0;$i -lt 220;$i++){
        $priority=if($i -ge 215){'ReviewHigh'}else{'ReviewPoint'}
        $category=if($i -ge 215){'OnlyA'}else{'Different'}
        $path=if($i -eq 219){'=último;teste.txt'}else{"item-$i.txt"}
        $store.Append($path,'',$category,'DeclaredText',$false,'{}',$null,$null,$false,'',$priority)
    }
    $store.Seal(220)
    $session=[pscustomobject]@{id='csv-test';status='ObservedStable';store=$store;initial=@{rootA='A';rootB='B'}}
    $page=Get-BcPresentationPage $session -PrioritizeReview -Limit 2
    $next=Get-BcPresentationPage $session -PrioritizeReview -Limit 2 -Offset 4
    if($page.total -ne 220 -or ($page.rows.Id -join ',') -cne '216,217' -or ($next.rows.Id -join ',') -cne '220,1'){throw 'Priority must precede pagination with stable ties'}
    foreach($fixture in @(@{filter=@{};count=220},@{filter=@{Category='OnlyA';ReviewPriority='ReviewHigh';Query='.txt';SearchMode='Ends'};count=5},@{filter=@{Query='absent'};count=0})){
        $stream=[IO.MemoryStream]::new()
        try{
            $count=Write-BcComparisonListCsv $session $stream $fixture.filter ([Threading.CancellationToken]::None)
            $bytes=$stream.ToArray()
            $csv=[Text.Encoding]::UTF8.GetString($bytes,3,$bytes.Length-3)
            $rows=@($csv | ConvertFrom-Csv -Delimiter ';' | Where-Object {$_})
            if($count -ne $fixture.count -or $rows.Count -ne $count -or [BitConverter]::ToString($bytes,0,3) -cne 'EF-BB-BF'){throw 'CSV count, delimiter or BOM'}
            if($count -eq 5 -and ($rows[-1].'Caminho B' -cne '' -or $rows[-1].Existência -cne 'Somente A' -or $rows[-1].'Nome do arquivo' -cne "'=último;teste.txt")){throw 'CSV escaping or missing side'}
        }finally{$stream.Dispose()}
    }
    Write-Output 'PASS priority ordering and complete, filtered and empty CSV'
}finally{$store.Dispose()}
