[CmdletBinding()]
param(
    [string]$Runtime=(Join-Path $PSScriptRoot '../runtime'),
    [Parameter(Mandatory)][string]$Fixture,
    [ValidateRange(1,10)][int]$Cycles=3,
    [switch]$Portable,
    [switch]$ReuseFixture
)
$ErrorActionPreference='Stop'
$Runtime=[IO.Path]::GetFullPath($Runtime)
. (Join-Path $PSScriptRoot 'Test-WordAdvanced.ps1') -FixturesOnly
if($Portable){
    . (Join-Path $Runtime 'compiler-options.ps1')
    $compilerOptions=Get-BcRuntimeCompilerOptions
    Add-Type @compilerOptions -Path @((Get-ChildItem -LiteralPath $Runtime -Filter '*.cs' -File | Sort-Object Name).FullName)
    Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.FileSystem
    . (Join-Path $Runtime 'compare-package.ps1')
}else{
    $null=& (Join-Path $Runtime 'initialize-comparator.ps1')
    . (Join-Path $Runtime 'comparison-session.ps1')
    . (Join-Path $Runtime 'presentation.ps1')
}
$png='iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNgqDgBAAG8AUGYBKi+AAAAAElFTkSuQmCC'
$context=@(('Cláusula padrão com conteúdo repetido. '*24))*100
$legacyContext=([string][char]13)+($context -join [string][char]13)
$modernA=New-WordFixture -ContextParagraphs $context
$modernB=New-WordFixture -Text 'Prazo de 24 meses' -ContextParagraphs $context
$legacyA=New-LegacyDocFixture -Text ('Prazo de 12 meses'+$legacyContext) -Note 'Nota'
$legacyB=New-LegacyDocFixture -Text ('Prazo de 24 meses'+$legacyContext) -Note 'Nota'
$shapeA=New-LegacyDocFixture -Text 'Imagem' -ShapeX 100 -Picture64 $png -AnchoredPicture
$shapeB=New-LegacyDocFixture -Text 'Imagem' -ShapeX 120 -Picture64 $png -AnchoredPicture
$boxHead='Primeira caixa'+[char]13
$corpus=@(
    @{Name='00-text.docx';A=$modernA;B=$modernB},
    @{Name='01-text.doc';A=$legacyA;B=$legacyB},
    @{Name='02-images.doc';A=$shapeA;B=$shapeB},
    @{Name='03-identical.docx';A=$modernA;B=$modernA},
    @{Name='04-protected.doc';A=(New-LegacyDocFixture -Text 'Protegido' -Protected $true);B=$legacyB},
    @{Name='05-invalid.docx';A=[byte[]]@(1,2,3);B=$modernB},
    @{Name='06-nested.zip';A=(New-WordFixtureZip @{'inner.zip'=(New-WordFixtureZip @{'nested.docx'=$modernA;'nested.doc'=$shapeA})});
        B=(New-WordFixtureZip @{'inner.zip'=(New-WordFixtureZip @{'nested.docx'=$modernB;'nested.doc'=$shapeB})})},
    @{Name='07-table.doc';A=(New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -StyleConditionalShade 0x332211);
        B=(New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1900 -StyleConditionalShade 0x665544 -ConditionalBold)},
    @{Name='08-drawing.docx';A=(New-WordDrawingFixture);B=(New-WordDrawingFixture -X 98000)},
    @{Name='09-other.txt';A=[Text.Encoding]::UTF8.GetBytes('linha A');B=[Text.Encoding]::UTF8.GetBytes('linha B')},
    @{Name='10-boxes.docx';A=(New-WordChainedFixture);B=(New-WordChainedFixture -Reverse)},
    @{Name='11-boxes.doc';A=(New-LegacyDocFixture -Text 'Trecho ancorado' -BoxText ($boxHead+'Texto A') -BoxBreak $boxHead.Length -BoxGroup);
        B=(New-LegacyDocFixture -Text 'Trecho ancorado' -BoxText ($boxHead+'Texto B') -BoxBreak $boxHead.Length -BoxGroup -ReusableBoxSentinel)},
    @{Name='12-table.docx';A=(New-WordAdvancedGrid);B=(New-WordAdvancedGrid -Changed)},
    @{Name='13-group.doc';A=(New-LegacyDocFixture -Text 'Grupo' -GroupScale 1);B=(New-LegacyDocFixture -Text 'Grupo' -GroupScale 1 -GroupRotation 45)}
)
$process=[Diagnostics.Process]::GetCurrentProcess()
try{
    foreach($volume in @(36,100,500,1000)){
        $root=Join-Path $Fixture ([string]$volume)
        foreach($side in @('A','B')){
            $sideRoot=Join-Path $root $side
            if($ReuseFixture){
                if(-not [IO.Directory]::Exists($sideRoot) -or [IO.Directory]::GetFiles($sideRoot).Length -ne $volume){
                    throw "Missing or incorrect baseline fixture in $sideRoot"
                }
            }else{
                [void][IO.Directory]::CreateDirectory($sideRoot)
                for($i=0;$i -lt $volume;$i++){
                    $sample=$corpus[$i % $corpus.Count]
                    [IO.File]::WriteAllBytes((Join-Path $sideRoot ('{0:D4}-{1}' -f $i,$sample.Name)),$sample[$side])
                }
            }
        }
        for($cycle=1;$cycle -le $Cycles;$cycle++){
            $session=$null;$scanMs=$null
            $models=[Collections.Generic.List[object]]::new()
            try{
                if($Portable){
                    $clock=[Diagnostics.Stopwatch]::StartNew()
                    foreach($sample in $corpus){
                        $format=[IO.Path]::GetExtension($sample.Name).TrimStart('.')
                        if($format -in @('doc','docx')){
                            $models.Add((Compare-BcCapturedWord $sample.A $sample.B -Format $format))
                        }elseif($format -ceq 'zip'){
                            foreach($member in @('nested.docx','nested.doc')){
                                $chain=@('inner.zip',$member)
                                $a=Read-BcWordMemberChain $sample.A $chain A (New-BcWordLimits) ([Threading.CancellationToken]::None)
                                $b=Read-BcWordMemberChain $sample.B $chain B (New-BcWordLimits) ([Threading.CancellationToken]::None)
                                $models.Add((Compare-BcCapturedWord $a $b -Format ([IO.Path]::GetExtension($member).TrimStart('.'))))
                            }
                        }
                    }
                }else{
                    $clock=[Diagnostics.Stopwatch]::StartNew()
                    $session=New-BcComparisonSession -A (Join-Path $root 'A') -B (Join-Path $root 'B') -MaxWorkers 2
                    $scanMs=$clock.Elapsed.TotalMilliseconds
                    if($session.status -cne 'ObservedStable' -or $session.observedCount -ne $volume){throw "Unexpected scan status or volume $($session.status) / $($session.observedCount)"}
                    $clock.Restart()
                    $page=Get-BcPresentationPage -Session $session -Limit $corpus.Count
                    foreach($row in $page.rows){
                        $view=Get-BcPresentationDetail -Session $session -Id $row.Id -OmitRawJson -LazySupplementary
                        foreach($source in @(Get-BcWordSources $view.detail)){
                            $models.Add((Get-BcWordSourceEvidence $session $source))
                        }
                    }
                }
                $detailsMs=$clock.Elapsed.TotalMilliseconds
                if($models.Count -ne $corpus.Count -or @($models|Where-Object {$_.status -ceq 'Incompleto'}).Count -lt 2 -or
                    @($models|Where-Object {$_.text -gt 0}).Count -lt 3){throw 'Word load did not exercise the expected sources and diagnostics.'}
                $extraction=0.0;$comparison=0.0
                $clock.Restart()
                foreach($model in $models){
                    $extraction+=$model.extractionMs;$comparison+=$model.comparisonMs
                    foreach($mode in @('Todas','Texto','Estrutura')){$null=Select-BcWordEvidence $model $mode}
                }
                $filtersMs=$clock.Elapsed.TotalMilliseconds
            }finally{
                if($session -and $session.store){$session.store.Dispose()}
                $session=$null;$view=$null;$page=$null;$model=$null
                $models.Clear()
            }
            [GC]::Collect()
            [GC]::WaitForPendingFinalizers()
            $process.Refresh()
            [pscustomobject]@{
                volume=$volume;cycle=$cycle;scanMs=$scanMs;detailsMs=[Math]::Round($detailsMs,1)
                extractionMs=[Math]::Round($extraction,1);comparisonMs=[Math]::Round($comparison,1);filtersMs=[Math]::Round($filtersMs,1)
                retainedMiB=[Math]::Round([GC]::GetTotalMemory($false)/1MB,1);processPeakMiB=[Math]::Round($process.PeakWorkingSet64/1MB,1)
            }|ConvertTo-Json -Compress
        }
    }
    if(-not $Portable){
        $cancel=[Threading.CancellationTokenSource]::new()
        try{
            $cancel.CancelAfter(25)
            $root=Join-Path $Fixture '1000'
            $result=New-BcComparisonSession -A (Join-Path $root 'A') -B (Join-Path $root 'B') -MaxWorkers 2 -CancellationToken $cancel.Token
            if($result.status -cne 'Cancelled' -or $result.store){throw 'Word load did not cancel and release the comparison session.'}
        }finally{
            if($result -and $result.store){$result.store.Dispose()}
            $cancel.Dispose()
        }
    }
}finally{$process.Dispose()}
