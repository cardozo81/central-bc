[CmdletBinding()]
param([Parameter(Mandatory)][string]$Runtime,[Parameter(Mandatory)][string]$Fixture,[switch]$CreateFixture,[switch]$WordFixture,[ValidateRange(1,8)][int]$Workers=2)
$ErrorActionPreference='Stop'
if($env:BC_BENCHMARK_WORD_FIXTURE -eq '1'){$WordFixture=$true}
$a=Join-Path $Fixture 'A'
$b=Join-Path $Fixture 'B'
if($CreateFixture){
    if($WordFixture){. (Join-Path $PSScriptRoot 'Test-WordEvidence.ps1') -FixturesOnly}
    foreach($root in @($a,$b)){
        [void][IO.Directory]::CreateDirectory($root)
        for($i=0;$i -lt 24;$i++){[IO.File]::WriteAllText((Join-Path $root "$i.txt"),"line ${i} ${root}")}
        if($WordFixture){
            $wordText=if($root -ceq $a){'Prazo de 12 meses'}else{'Prazo de 24 meses'}
            $document=New-WordFixture -Text $wordText
            $legacy=New-LegacyDocFixture -Text $wordText -Note 'Nota' -TableCellWidth 1600
            for($i=0;$i -lt 4;$i++){
                [IO.File]::WriteAllBytes((Join-Path $root "Documento$i.docx"),$document)
                [IO.File]::WriteAllBytes((Join-Path $root "Documento$i.doc"),$legacy)
            }
        }
        for($i=0;$i -lt 4;$i++){
            $file=[IO.File]::Create((Join-Path $root "$i.zip"))
            $zip=[IO.Compression.ZipArchive]::new($file,[IO.Compression.ZipArchiveMode]::Create)
            try{
                foreach($side in @(0,1,2,3)){
                    $entry=$zip.CreateEntry("$side.txt")
                    $writer=[IO.StreamWriter]::new($entry.Open())
                    try{$writer.Write(("a synthetic line $side " * 16));$writer.Write($root)}finally{$writer.Dispose()}
                }
            }finally{$zip.Dispose()}
        }
    }
}
$null=& (Join-Path $Runtime 'initialize-comparator.ps1')
. (Join-Path $Runtime 'comparison-session.ps1')
$expected=if($WordFixture){36}else{28}
$samples=foreach($i in 0..5){
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $session=New-BcComparisonSession -A $a -B $b -MaxWorkers $Workers
    $elapsed=$clock.Elapsed.TotalMilliseconds
    try{
        if($session.status -cne 'ObservedStable' -or $session.observedCount -ne $expected){throw "Unexpected benchmark input or result: $($session.status) / $($session.observedCount)"}
        if($session.final.sourceVolume){
            $zip=$session.final.timings.workerStageTotalsMs
            if($session.final.sourceVolume.A.files -ne $expected -or $session.final.sourceVolume.B.files -ne $expected -or $zip.zipMembersA -ne 16 -or $zip.zipMembersB -ne 16){throw 'Unexpected per-side benchmark counters'}
        }
        if($i -gt 0){[Math]::Round($elapsed,2)}
    }finally{if($session.store){$session.store.Dispose()}}
}
[ordered]@{workers=$Workers;filesPerSide=$expected;medianMs=@($samples|Sort-Object)[2];samplesMs=@($samples);peakWorkingSetBytes=([Diagnostics.Process]::GetCurrentProcess().PeakWorkingSet64)}|ConvertTo-Json -Compress
