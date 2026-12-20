# Read only sealed session scalars. No evidence records or source paths are read.
function ConvertTo-BcReportBytes($Value){
    if($null -eq $Value -or $Value -lt 0){return 'N/D'}
    $culture=[Globalization.CultureInfo]::GetCultureInfo('pt-BR')
    $size=[decimal]$Value
    if($size -lt 1KB){return $size.ToString('N0',$culture)+' B'}
    foreach($unit in @(@('TiB',1TB),@('GiB',1GB),@('MiB',1MB),@('KiB',1KB))){
        if($size -ge $unit[1]){return ($size/$unit[1]).ToString('N2',$culture)+' '+$unit[0]}
    }
}
function ConvertTo-BcReportDuration($Milliseconds){
    if($null -eq $Milliseconds -or $Milliseconds -lt 0){return 'N/D'}
    $culture=[Globalization.CultureInfo]::GetCultureInfo('pt-BR')
    if($Milliseconds -lt 1000){return ([double]$Milliseconds).ToString('N2',$culture)+' ms'}
    if($Milliseconds -lt 60000){return ([double]$Milliseconds/1000).ToString('N3',$culture)+' s'}
    $span=[TimeSpan]::FromMilliseconds($Milliseconds)
    if($span.TotalHours -lt 1){return '{0} min {1:00} s' -f $span.Minutes,$span.Seconds}
    '{0} h {1:00} min {2:00} s' -f [Math]::Floor($span.TotalHours),$span.Minutes,$span.Seconds
}
function New-BcPerformanceReport([Parameter(Mandatory)]$Session){
    $initial=$Session.initial;$final=$Session.final;$timing=$final.timings;$workers=$timing.workerStageTotalsMs
    $inventory=$initial.inventorySummary;$source=$final.sourceVolume;$limits=$initial.parameters
    $elapsed=$final.sessionClock.elapsedMs
    if($null -eq $elapsed){$elapsed=$timing.totalMs}
    $seconds=if($elapsed -gt 0){[decimal]$elapsed/1000}else{$null}
    $culture=[Globalization.CultureInfo]::GetCultureInfo('pt-BR')
    $out=[Collections.Generic.List[string]]::new()
    function Add-Section([string]$Title){
        $out.Add('');$out.Add($Title);$out.Add(('-'*80))
    }
    function Format-Quantity($Value,[string]$Kind){
        if($null -eq $Value -or ($Kind -in @('Bytes','Time','Count','Ratio') -and $Value -lt 0)){return 'N/D'}
        switch($Kind){
            Bytes {ConvertTo-BcReportBytes $Value}
            Time {ConvertTo-BcReportDuration $Value}
            Count {([decimal]$Value).ToString('N0',$culture)}
            Ratio {([decimal]$Value).ToString('N2',$culture)}
            Date {([datetime]$Value).ToUniversalTime().ToString('dd/MM/yyyy HH:mm:ss.fff',$culture)+' UTC'}
            default {[string]$Value}
        }
    }
    function Add-Field($Label,$Value,[string]$Kind){
        $out.Add(('{0,-44} {1}' -f $Label,(Format-Quantity $Value $Kind)))
    }
    function Get-Sum($A,$B){
        if($null -ne $A -and $null -ne $B){[decimal]$A+[decimal]$B}
    }
    function Add-Volume($Label,$A,$B,[string]$Kind){
        $out.Add(('{0,-47} {1,14} {2,14} {3,14}' -f $Label,(Format-Quantity $A $Kind),(Format-Quantity $B $Kind),(Format-Quantity (Get-Sum $A $B) $Kind)))
    }
    function Add-VolumeHeading{
        $out.Add(('{0,-47} {1,14} {2,14} {3,14}' -f 'Indicador','A','B','A+B'))
    }
    function Add-Rate($Label,$Value,[switch]$Bytes){
        if($null -eq $seconds -or $null -eq $Value){Add-Field $Label $null;return}
        $rate=[decimal]$Value/$seconds
        $formatted=if($Bytes){(ConvertTo-BcReportBytes $rate)+'/s'}else{(Format-Quantity $rate Ratio)+'/s'}
        Add-Field $Label $formatted
    }
    $out.Add('CENTRAL BC')
    $out.Add('RELATÓRIO DE DESEMPENHO E VOLUMETRIA')
    Add-Section '01. IDENTIFICAÇÃO'
    Add-Field 'Sessão' $Session.id
    Add-Field 'Runtime carregado' $initial.runtimeIdentity.assembly
    Add-Field 'Versão do programa' $initial.programVersion
    Add-Field 'Início' $(if($final.sessionClock){$final.sessionClock.startedUtc}else{$initial.startedUtc}) Date
    Add-Field 'Conclusão' $(if($final.sessionClock){$final.sessionClock.finishedUtc}else{$final.finishedUtc}) Date
    Add-Field 'Estado final' $Session.status
    Add-Field 'Duração real medida' $elapsed Time
    Add-Section '02. ORIGINAIS'
    Add-VolumeHeading
    Add-Volume 'Arquivos inventariados' $inventory.filesA $inventory.filesB Count
    Add-Volume 'Originais com leitura confirmada' $source.A.files $source.B.files Count
    Add-Volume 'Volume inventariado' $inventory.bytesA $inventory.bytesB Bytes
    Add-Volume 'Volume original lido e confirmado' $source.A.bytes $source.B.bytes Bytes
    Add-Volume 'Arquivos na revalidação, fora do volume principal' $source.A.revalidatedFiles $source.B.revalidatedFiles Count
    Add-Volume 'Volume da revalidação' $source.A.revalidatedBytes $source.B.revalidatedBytes Bytes
    Add-Section '03. CONTEÚDO INTERNO — MOTOR ZIP'
    Add-VolumeHeading
    Add-Volume 'Pacotes abertos e indexados' $workers.zipPackagesA $workers.zipPackagesB Count
    Add-Volume 'Membros identificados' $workers.zipIdentifiedA $workers.zipIdentifiedB Count
    Add-Volume 'Membros lidos e verificados' $workers.zipMembersA $workers.zipMembersB Count
    Add-Volume 'Volume expandido, lido e verificado' $workers.zipMemberBytesA $workers.zipMemberBytesB Bytes
    Add-Volume 'Volume adicional de recapturas verificadas' $workers.zipExtraBytesA $workers.zipExtraBytesB Bytes
    Add-Volume 'Descompactações sem verificação concluída' $null $null Count
    Add-Section '04. PROCESSAMENTO CONSOLIDADO — COBERTURA MEDIDA'
    Add-VolumeHeading
    $filesA=Get-Sum $source.A.files $workers.zipMembersA
    $filesB=Get-Sum $source.B.files $workers.zipMembersB
    $bytesA=Get-Sum $source.A.bytes $workers.zipMemberBytesA
    $bytesB=Get-Sum $source.B.bytes $workers.zipMemberBytesB
    Add-Volume 'Originais + membros ZIP confirmados' $filesA $filesB Count
    Add-Volume 'Volume original + interno' $bytesA $bytesB Bytes
    $originalBytes=Get-Sum $source.A.bytes $source.B.bytes
    $internalBytes=Get-Sum $workers.zipMemberBytesA $workers.zipMemberBytesB
    if($originalBytes -gt 0 -and $null -ne $internalBytes){
        Add-Field 'Volume interno / volume original' ($internalBytes/$originalBytes) Ratio
        Add-Field 'Volume acumulado / volume original' (($internalBytes+$originalBytes)/$originalBytes) Ratio
    }else{Add-Field 'Fatores de expansão e volume' $(if($originalBytes -eq 0){'N/A'}else{'N/D'})}
    Add-Section '05. TEMPOS'
    foreach($item in ([ordered]@{'Inventário inicial'='inventoryMs';'Pareamento e escopo'='pairingMs';'Comparação e consumo (tempo decorrido)'='comparisonAndConsumerMs';'Revalidação de conteúdo'='rehashMs';'Inventário e revalidação finais'='finalInventoryMs';'Serialização e projeção (host)'='serializationMs';'Gravação, incluindo compressão'='storeAppendIncludingCompressionMs'}).GetEnumerator()){
        Add-Field $item.Key $timing.($item.Value) Time
    }
    $out.Add('Tempos acumulados de workers, potencialmente sobrepostos:')
    foreach($item in ([ordered]@{'Leitura original'='sourceStreamReadMs';'Hash dos originais'='sourceShaMs';'Abertura e validação ZIP'='zipOpenAndValidateMs';'Leitura e expansão ZIP'='zipReadAndDecompressMs';'CRC dos membros'='zipCrcMs';'Hash dos membros'='zipShaMs';'Diff textual de membros'='zipTextDiffMs';'XML externo, análise e diferença'='standaloneXmlParseAndDiffMs'}).GetEnumerator()){
        Add-Field $item.Key $workers.($item.Value) Time
    }
    Add-Section '06. TAXAS GLOBAIS — TEMPO REAL DA EXECUÇÃO'
    Add-Rate 'Originais lidos/s' (Get-Sum $source.A.files $source.B.files)
    Add-Rate 'Membros ZIP verificados/s' (Get-Sum $workers.zipMembersA $workers.zipMembersB)
    Add-Rate 'Arquivos confirmados/s' (Get-Sum $filesA $filesB)
    Add-Rate 'Pares com revalidação/s' $final.revalidatedPairs
    Add-Rate 'Volume original/s' $originalBytes -Bytes
    Add-Rate 'Volume interno/s' $internalBytes -Bytes
    Add-Rate 'Volume acumulado/s' (Get-Sum $bytesA $bytesB) -Bytes
    Add-Section '07. RECURSOS E CONCORRÊNCIA'
    Add-Field 'Sistema operacional' $initial.operatingSystem
    Add-Field 'Arquitetura do processo' $initial.runtimeIdentity.processArchitecture
    Add-Field 'Versão do PowerShell' $initial.hostVersion
    Add-Field 'Runtime CLR' $initial.runtimeIdentity.clrVersion
    Add-Field 'Processadores lógicos' $initial.processorCount Count
    Add-Field 'Memória física disponível no início' $initial.availablePhysicalBytes Bytes
    Add-Field 'Memória privada na amostra inicial' $initial.memoryAtStart.privateBytes Bytes
    Add-Field 'Working set na amostra inicial' $initial.memoryAtStart.workingSetBytes Bytes
    Add-Field 'Memória gerenciada na amostra inicial' $initial.memoryAtStart.managedBytes Bytes
    Add-Field 'Maior reserva estimada de admissão' $timing.peakEstimatedReservationBytes Bytes
    Add-Field 'Workers configurados' $limits.maxWorkers Count
    Add-Field 'Limite inicial efetivo de workers' $initial.initialWorkerLimit Count
    Add-Field 'Pico observado de workers ativos' $timing.peakActiveWorkers Count
    Add-Field 'Limite máximo usado na revalidação' $timing.rehashWorkerLimit Count
    Add-Field 'Adiamentos por pressão de memória' $timing.memoryAdmissionDeferrals Count
    Add-Field 'Recuperações de memória' $timing.totalMemoryRecoveredPairs Count
    Add-Section '08. PARÂMETROS HISTÓRICOS'
    Add-Field 'Origens' 'A e B (caminhos omitidos para compartilhamento)'
    Add-Field 'Modo de isolamento' $limits.isolationMode
    Add-Field 'Política de pareamento' $initial.policyVersion
    Add-Field 'Cobertura do escopo de entrada' $initial.scanScope.coverage
    foreach($key in @('FormatOperator','TextOperator','ComponentOperator','ReviewEol','ReviewVersion')){
        Add-Field ('Solicitado / efetivo — '+$key) ((Format-Quantity $initial.scanScope.requested.$key)+' / '+(Format-Quantity $initial.scanScope.effective.$key))
    }
    Add-Field 'Filtros posteriores' 'Excluídos deste relatório de execução'
    Add-Section '09. LIMITES EFETIVOS REGISTRADOS'
    Add-Field 'Entradas de inventário' $limits.maxEntries Count
    Add-Field 'Captura original' $limits.maxCaptureBytes Bytes
    Add-Field 'Linhas de texto' $limits.maxLines Count
    Add-Field 'Células de comparação' $limits.maxCells Count
    Add-Field 'Base estimada de memória por worker' $limits.workerMemoryBasisBytes Bytes
    foreach($key in @('MaxZipEntries','MaxZipEntryBytes','MaxZipTotalBytes','MaxNestedZipDepth','MaxXmlBytes','MaxXmlCharacters','MaxHistoryXmlCharacters','MaxXmlNodes','MaxHistoryRecords','MaxPackageRows')){
        Add-Field $key $limits.packageLimits.$key $(if($key -like '*Bytes'){'Bytes'}else{'Count'})
    }
    Add-Section '10. ARMAZENAMENTO DE EVIDÊNCIAS'
    Add-Field 'Modo' $Session.storageMode
    Add-Field 'Quota' $Session.maxEvidenceBytes Bytes
    Add-Field 'Serialização nos workers' $initial.serializationInWorker
    Add-Field 'Volume lógico' $Session.logicalPayloadBytes Bytes
    Add-Field 'Volume físico' $Session.payloadBytes Bytes
    if($null -ne $Session.logicalPayloadBytes -and $null -ne $Session.payloadBytes){
        $savings=$Session.logicalPayloadBytes-$Session.payloadBytes
        Add-Field 'Redução líquida do volume' $(if($savings -ge 0){ConvertTo-BcReportBytes $savings}else{'+'+(ConvertTo-BcReportBytes (-$savings))+' de sobrecarga'})
        if($Session.logicalPayloadBytes -gt 0){
            Add-Field 'Volume físico / lógico' ((Format-Quantity (100*[decimal]$Session.payloadBytes/$Session.logicalPayloadBytes) Ratio)+'%')
        }
    }
    Add-Field 'Registros armazenados' $Session.observedCount Count
    Add-Field 'Frames de evidência' $timing.evidenceFrames Count
    Add-Field 'Segmentos indexados' $timing.indexedEvidenceSegments Count
    Add-Section '11. RESULTADO E LIMITAÇÕES'
    Add-Field 'Pares revalidados' $final.revalidatedPairs Count
    Add-Field 'Arquivos revalidados' $final.revalidatedFiles Count
    foreach($item in ([ordered]@{'Iguais'='Equal';'Diferentes'='Different';'Exclusivos de A'='OnlyA';'Exclusivos de B'='OnlyB'}).GetEnumerator()){
        Add-Field $item.Key $(if($Session.counts){$Session.counts[$item.Value]}) Count
    }
    Add-Field 'Registros com análise incompleta' $Session.incompleteCount Count
    Add-Field 'Avisos e limitações complementares' @($Session.supplementaryDiagnostics | Where-Object {$_}).Count Count
    Add-Section '12. METODOLOGIA'
    $out.Add('Indicadores operacionais da execução. Este relatório não constitui certificação.')
    $out.Add('Originais confirmados são os arquivos com observação suficiente para revalidação;')
    $out.Add('leituras sem confirmação e bytes parciais de tentativas malsucedidas são N/D.')
    $out.Add('Somente o motor ZIP é medido por lado. Leituras internas de outros leitores são N/D.')
    $out.Add('Em ZIP aninhado, o arquivo do contêiner conta como membro do pai e seus próprios')
    $out.Add('membros contam no nível filho. Isso representa trabalho de leitura, não volume único.')
    $out.Add('Volume principal soma primeiras leituras verificadas, sem recapturas e revalidação.')
    $out.Add('Tempos acumulados se sobrepõem. Consultas da interface ficam fora do tempo de execução.')
    $out.Add('Os valores de memória são amostras ou reservas estimadas, conforme o rótulo.')
    $out.Add('N/D = indisponível. N/A = não aplicável. 1 KiB = 1.024 bytes.')
    $out.Add('');$out.Add('FIM DO RELATÓRIO')
    $out -join [Environment]::NewLine
}
function Export-BcPerformanceReport($Session,[string]$Directory,[string]$Text){
    Assert-BcReadablePresentationSession $Session
    $bytes=[Text.UTF8Encoding]::new($false).GetBytes($Text)
    $stream=[IO.MemoryStream]::new($bytes,$false)
    try{
        [CentralBC.Comparator.TemporaryWorkspace]::PublishVerifiedText($stream,$Session.initial.rootA,$Session.initial.rootIdentityA,$Session.initial.rootB,$Session.initial.rootIdentityB,$Directory,[Threading.CancellationToken]::None)
    }finally{$stream.Dispose()}
}
