# Native WPF input shared by comparison setup and voluntary ZIP export.
# No source content reads or clipboard polling. Preferences are written only by the launcher.
# Preferences are user-local, independent of technical limits and comparison evidence.
function Get-BcComparatorPreferencesPath {
    $local=[Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
    if([string]::IsNullOrWhiteSpace($local)){throw 'LocalAppData indisponível.'}
    Join-Path (Join-Path $local 'CentralBC') 'comparador-preferencias.json'
}
function Invoke-BcPreferencesLock {
    param([scriptblock]$Action)
    $mutex=[Threading.Mutex]::new($false,'Local\CentralBC.ComparatorPreferences.v1')
    $held=$false
    try{
        try{$held=$mutex.WaitOne(2000)}catch [Threading.AbandonedMutexException]{$held=$true}
        if(-not $held){throw 'Preferências em uso por outra instância.'}
        & $Action
    }finally{if($held){$mutex.ReleaseMutex()};$mutex.Dispose()}
}
function Read-BcComparatorPreferences {
    param([string]$Path)
    try{
        if(-not $Path){$Path=Get-BcComparatorPreferencesPath}
        if(-not [IO.File]::Exists($Path)){return}
        if([IO.FileInfo]::new($Path).Length -gt 1MB){throw 'Arquivo de preferências excede o limite.'}
        $data=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($Path,[Text.Encoding]::UTF8)) -ErrorAction Stop
        if($null -eq $data -or $data.schemaVersion -notin @(0,1) -or $data.A -isnot [string] -or $data.B -isnot [string]){throw 'Esquema de preferências inválido ou não suportado.'}
        . (Join-Path $PSScriptRoot 'scan-scope.ps1')
        $draft=New-BcScanScopeDraft
        if($null -ne $data.scanScope){
            foreach($key in @($draft.Keys)){
                $property=$data.scanScope.PSObject.Properties[$key]
                if($null -ne $property){$draft[$key]=$property.Value}
            }
        }
        # Validate with the same normalizer used by the comparison. A stale draft
        # must not prevent the paths or the initial window from being restored.
        try{Resolve-BcScanScope $draft|Out-Null}catch{$draft=New-BcScanScopeDraft;Write-Warning 'Escopo salvo inválido; restaurada a configuração padrão.'}
        $selection=@{A=$data.A;B=$data.B;ScanScope=$draft}
        if($data.WorkspaceDirectory -is [string] -and -not [string]::IsNullOrWhiteSpace($data.WorkspaceDirectory)){$selection.WorkspaceDirectory=$data.WorkspaceDirectory}
        return $selection
    }catch{Write-Warning ('Preferências não restauradas: '+$_.Exception.Message)}
}
function Save-BcComparatorPreferences {
    param([Parameter(Mandatory)][hashtable]$Selection,[string]$Path)
    if(-not $Path){$Path=Get-BcComparatorPreferencesPath}
    . (Join-Path $PSScriptRoot 'scan-scope.ps1')
    $draft=New-BcScanScopeDraft
    if($Selection.ScanScope){foreach($key in @($draft.Keys)){if($Selection.ScanScope.Contains($key)){$draft[$key]=$Selection.ScanScope[$key]}}}
    Resolve-BcScanScope $draft|Out-Null
    $data=[ordered]@{schemaVersion=1;lastStartedUtc=[DateTime]::UtcNow.ToString('o');A=[string]$Selection.A;B=[string]$Selection.B;WorkspaceDirectory=[string]$Selection.WorkspaceDirectory;scanScope=$draft}
    $json=ConvertTo-Json -InputObject $data -Depth 8
    Invoke-BcPreferencesLock {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
        $temp=$Path+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
        try{
            [IO.File]::WriteAllText($temp,$json,[Text.UTF8Encoding]::new($false))
            if([IO.File]::Exists($Path)){[IO.File]::Replace($temp,$Path,[NullString]::Value)}
            else{[IO.File]::Move($temp,$Path)}
        }finally{if([IO.File]::Exists($temp)){[IO.File]::Delete($temp)}}
    }
}
function Clear-BcComparatorPreferences {
    param([string]$Path)
    if(-not $Path){$Path=Get-BcComparatorPreferencesPath}
    Invoke-BcPreferencesLock {if([IO.File]::Exists($Path)){[IO.File]::Delete($Path)}}
}

function Resolve-BcSelectedFolder {
    param([AllowEmptyString()][string]$Text,[string]$Label)
    if([string]::IsNullOrWhiteSpace($Text)){throw ('Informe '+$Label+'.')}
    # Explorer "Copy as path" may surround the literal path with double quotes.
    if($Text.Length -ge 2 -and $Text[0] -eq [char]34 -and $Text[$Text.Length-1] -eq [char]34){
        $Text=$Text.Substring(1,$Text.Length-2)
    }
    try{$path=[CentralBC.Comparator.ReadOnlyFiles]::LocalPath($Text)}
    catch{throw ($Label+': informe um caminho absoluto de unidade local, sem curingas ou segmentos ambíguos.')}
    if(-not [IO.Directory]::Exists($path)){throw ($Label+': selecione um diretório existente e acessível.')}
    return $path
}
function Select-BcNativeFolder {
    param([string]$Title,[string]$Current,$Owner)
    $initial=$null
    if($Current){try{$initial=Resolve-BcSelectedFolder $Current 'pasta inicial'}catch{}}
    # WPF OpenFolderDialog is available on newer .NET; keep Windows PowerShell 5.1 fallback.
    $modern='Microsoft.Win32.OpenFolderDialog' -as [type]
    if($null -ne $modern){
        $dialog=[Activator]::CreateInstance($modern)
        $dialog.Title=$Title;$dialog.Multiselect=$false
        if($initial){$dialog.InitialDirectory=$initial}
        if($dialog.ShowDialog($Owner) -eq $true){return $dialog.FolderName}
        return
    }
    Add-Type -AssemblyName System.Windows.Forms
    $dialog=[Windows.Forms.FolderBrowserDialog]::new()
    try{
        $dialog.Description=$Title;$dialog.ShowNewFolderButton=$false
        if($initial){$dialog.SelectedPath=$initial}
        if($dialog.ShowDialog() -eq [Windows.Forms.DialogResult]::OK){return $dialog.SelectedPath}
    }finally{$dialog.Dispose()}
}
# MiB accepts decimal point or comma, but no grouping or rounding of bytes.
function ConvertTo-BcEvidenceLimitBytes {
    param([string]$Text,[bool]$Ram)
    if($Text -notmatch '^[0-9]+([.,][0-9]+)?$'){throw 'Informe o limite em MiB, sem separador de milhares.'}
    [decimal]$mib=0
    if(-not [decimal]::TryParse($Text.Replace(',','.'),[Globalization.NumberStyles]::AllowDecimalPoint,[Globalization.CultureInfo]::InvariantCulture,[ref]$mib)){throw 'Limite inválido.'}
    $max=if($Ram){256}else{8192}
    if($mib -le 0 -or $mib -gt $max){throw ('Limite permitido: maior que zero e até '+$max+' MiB.')}
    $bytes=$mib*1048576
    if($bytes -lt 1 -or [decimal]::Truncate($bytes) -ne $bytes){throw 'O limite precisa corresponder a bytes inteiros.'}
    return [long]$bytes
}
function Format-BcEvidenceLimitMiB([long]$Bytes){
    ([decimal]$Bytes/1048576).ToString('0.####################',[Globalization.CultureInfo]::InvariantCulture)
}
function Get-BcDroppedFolder {
    param($Data)
    if(-not $Data.GetDataPresent([Windows.DataFormats]::FileDrop)){throw 'Solte um único diretório do Explorer.'}
    $paths=@($Data.GetData([Windows.DataFormats]::FileDrop))
    if($paths.Count -ne 1){throw 'Solte um único diretório do Explorer.'}
    Resolve-BcSelectedFolder ([string]$paths[0]) 'Diretório solto'
}
function Show-BcDirectorySelection {
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateSet('Compare','Export')][string]$Mode,
        [string]$RootA,[string]$RootB,[hashtable]$Limits=@{},$Owner,
        [hashtable]$PreviousSelection,[switch]$LockEvidenceLimit,
        [scriptblock]$EngineeringInteractionTest,[string]$ExportSummary,[ValidateSet('ZIP','TXT','CSV')][string]$ExportFormat='ZIP')
    if([Threading.Thread]::CurrentThread.GetApartmentState() -ne [Threading.ApartmentState]::STA){throw 'WPF requer uma sessão STA.'}
    Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
    $xaml=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Central BC" Width="820" MinWidth="620" SizeToContent="Height" WindowStartupLocation="CenterScreen" ResizeMode="CanResizeWithGrip" Background="#ffffff" Foreground="#1f2328" FontFamily="Segoe UI" FontSize="13">
 <Window.Resources>
  <Style TargetType="TextBox"><Setter Property="Padding" Value="8,6"/><Setter Property="BorderBrush" Value="#8c959f"/><Setter Property="VerticalContentAlignment" Value="Center"/><Setter Property="HorizontalScrollBarVisibility" Value="Auto"/></Style>
  <Style TargetType="Button"><Setter Property="Padding" Value="12,6"/><Setter Property="MinWidth" Value="100"/><Setter Property="Margin" Value="8,0,0,0"/></Style>
  <Style TargetType="Label"><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Padding" Value="0,0,0,5"/></Style>
 </Window.Resources>
 <DockPanel>
  <StackPanel DockPanel.Dock="Top" Margin="24,20,24,8">
   <TextBlock Name="Heading" FontSize="22" FontWeight="SemiBold"/>
   <StackPanel Name="ScanSetup" Margin="0,10,0,0">
    <Button Name="ConfigureScan" Content="_Configurações de varredura" AutomationProperties.Name="Configurações de varredura" ToolTip="Escolha os formatos, componentes e critérios antes de comparar" HorizontalAlignment="Stretch" Margin="0" Background="#ddf4ff" BorderBrush="#0969da" Foreground="#0550ae" FontWeight="SemiBold"/>
    <ScrollViewer MaxHeight="56" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Margin="0,5,0,0"><TextBlock Name="ScanSummary" Text="Comparação completa" TextWrapping="Wrap" AutomationProperties.Name="Escopo de varredura selecionado"/></ScrollViewer>
    <TextBlock Name="ScanError" Foreground="#a40e26" TextWrapping="Wrap"/>
    <Button Name="ClearPreferences" Content="Limpar preferências locais" HorizontalAlignment="Right" Margin="0,5,0,0" ToolTip="Apaga a última configuração salva e restaura os campos desta janela."/>
   </StackPanel>
  </StackPanel>
  <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><StackPanel Margin="24,0,24,24">
  <TextBlock Name="Intro" TextWrapping="Wrap" Foreground="#57606a" Margin="0,6,0,18"/>
  <StackPanel Name="Sources">
   <Label Target="{Binding ElementName=PathA}" Content="Repositório _A"/>
   <Grid Margin="0,0,0,12"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <TextBox Name="PathA" AutomationProperties.Name="Caminho do repositório A" ToolTip="Digite ou cole o caminho absoluto"/>
    <Button Name="BrowseA" Grid.Column="1" Content="Procurar..." AutomationProperties.Name="Procurar repositório A" Tag="PathA"/>
   </Grid>
   <DockPanel Margin="0,0,0,4"><Button Name="Swap" DockPanel.Dock="Right" Content="Inverter A/B" MinWidth="110"/><Label Target="{Binding ElementName=PathB}" Content="Repositório _B"/></DockPanel>
   <Grid Margin="0,0,0,12"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <TextBox Name="PathB" AutomationProperties.Name="Caminho do repositório B" ToolTip="Digite ou cole o caminho absoluto"/>
    <Button Name="BrowseB" Grid.Column="1" Content="Procurar..." AutomationProperties.Name="Procurar repositório B" Tag="PathB"/>
   </Grid>
   <TextBlock Text="Armazenamento das evidências" FontWeight="SemiBold" Margin="0,4,0,6"/>
   <WrapPanel Margin="0,0,0,12"><RadioButton Name="Disk" GroupName="Storage" Content="Arquivo temporário" IsChecked="True" Margin="0,0,24,0"/><RadioButton Name="Ram" GroupName="Storage" Content="RAM"/></WrapPanel>
   <TextBlock Name="StorageNote" TextWrapping="Wrap" Foreground="#57606a" Margin="0,0,0,8"/>
   <WrapPanel Margin="0,0,0,12"><Label Target="{Binding ElementName=Quota}" Content="Limite de evidências (MiB)" VerticalAlignment="Center" Margin="0,0,10,0"/><TextBox Name="Quota" Width="170" AutomationProperties.Name="Limite de evidências em MiB"/></WrapPanel>
  </StackPanel>
  <StackPanel Name="Destination">
   <Label Name="DestinationLabel" Target="{Binding ElementName=PathDestination}" Content="Pasta _temporária"/>
   <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <TextBox Name="PathDestination" AutomationProperties.Name="Caminho do diretório de destino" ToolTip="Digite ou cole o caminho absoluto"/>
    <Button Name="BrowseDestination" Grid.Column="1" Content="Procurar..." AutomationProperties.Name="Procurar diretório de destino" Tag="PathDestination"/>
   </Grid>
   <TextBlock Name="DestinationNote" Text="Escolha uma pasta local existente, fora de A e B." TextWrapping="Wrap" Foreground="#57606a" Margin="0,5,0,0"/><TextBlock Name="DiskSpace" TextWrapping="Wrap" Foreground="#57606a" Margin="0,4,0,0"/>
  </StackPanel>
  <TextBlock Name="Validation" AutomationProperties.Name="Validação dos caminhos" Foreground="#a40e26" TextWrapping="Wrap" Margin="0,14,0,8"/>
  <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
   <Button Name="Cancel" Content="Cancelar" IsCancel="True"/>
   <Button Name="Accept" Content="Comparar" IsDefault="True" Background="#1f883d" Foreground="White" BorderBrush="#1a7f37" FontWeight="SemiBold"/>
  </StackPanel>
 </StackPanel></ScrollViewer>
 </DockPanel>
</Window>
'@
    $reader=[Xml.XmlReader]::Create([IO.StringReader]::new($xaml))
    # The owner's callbacks can run while this ShowDialog pumps the dispatcher.
    # Keep selector variables distinct from the viewer's dynamically scoped state.
    try{$selectionWindow=[Windows.Markup.XamlReader]::Load($reader)}finally{$reader.Dispose()}
    if($null -ne $Owner){$selectionWindow.Owner=$Owner;$selectionWindow.WindowStartupLocation='CenterOwner'}
    $selectionControls=@{}
    foreach($name in @('Heading','Intro','Sources','PathA','PathB','BrowseA','BrowseB','Disk','Ram','StorageNote','Swap','Quota','DiskSpace','Destination','DestinationLabel','PathDestination','BrowseDestination','DestinationNote','Validation','Accept','Cancel','ScanSetup','ConfigureScan','ScanSummary','ScanError','ClearPreferences')){
        $selectionControls[$name]=$selectionWindow.FindName($name)
        if($null -eq $selectionControls[$name]){throw ('Controle de seleção ausente: '+$name)}
    }
    $workArea=[Windows.SystemParameters]::WorkArea
    $selectionWindow.MinWidth=[Math]::Min($selectionWindow.MinWidth,$workArea.Width)
    $selectionWindow.MaxWidth=$workArea.Width
    $selectionWindow.MaxHeight=$workArea.Height
    $selectionState=[pscustomobject]@{selection=$null;storageMode='Disk';ramText='';diskText='';scanDraft=$null;scanScope=$null}
    if($Mode -ceq 'Compare'){
        . (Join-Path $PSScriptRoot 'scan-scope-window.ps1')
        if($PreviousSelection -and $PreviousSelection.ContainsKey('ScanScope')){
            $selectionState.scanDraft=$PreviousSelection.ScanScope.Clone()
            $selectionState.scanScope=Resolve-BcScanScope $selectionState.scanDraft
            $selectionControls.ScanSummary.Text=Get-BcScanScopeSummary $selectionState.scanScope
        }
        $selectionControls.ConfigureScan.Add_Click({
            try{
                $choice=Show-BcScanScopeWindow -Owner $selectionWindow -PreviousDraft $selectionState.scanDraft
                if($null -ne $choice){
                    $selectionState.scanDraft=$choice.Draft;$selectionState.scanScope=$choice.Effective
                    $selectionControls.ScanSummary.Text=Get-BcScanScopeSummary $selectionState.scanScope
                }
                $selectionControls.ScanError.Text=''
                $selectionControls.Accept.IsEnabled=$true
            }catch{
                $selectionControls.ScanError.Text='Não foi possível abrir ou aplicar a configuração: '+$_.Exception.Message
                $selectionControls.Accept.IsEnabled=$false
            }
        })
        $selectionWindow.Title='Central BC - Nova comparação'
        $selectionControls.Heading.Text='Nova comparação A/B'
        $selectionControls.Intro.Text='Digite, cole ou arraste uma pasta do Explorer para cada campo, ou use Procurar. Os repositórios serão acessados somente para leitura.'
        $selectionControls.PathA.Text=$RootA;$selectionControls.PathB.Text=$RootB
        [Windows.Automation.AutomationProperties]::SetName($selectionControls.PathDestination,'Caminho da pasta temporária')
        $ramLimit=if($Limits.ContainsKey('MaxEvidenceBytes')){$Limits.MaxEvidenceBytes}else{67108864}
        $diskLimit=if($Limits.ContainsKey('MaxEvidenceBytes')){$Limits.MaxEvidenceBytes}else{1073741824}
        $selectionState.ramText=Format-BcEvidenceLimitMiB $ramLimit
        $selectionState.diskText=Format-BcEvidenceLimitMiB $diskLimit
        if($PreviousSelection){
            $selectionControls.PathA.Text=$PreviousSelection.A;$selectionControls.PathB.Text=$PreviousSelection.B
            if($PreviousSelection.ContainsKey('WorkspaceDirectory')){
                $selectionControls.PathDestination.Text=$PreviousSelection.WorkspaceDirectory
                if(-not $LockEvidenceLimit -and $PreviousSelection.ContainsKey('MaxEvidenceBytes')){$selectionState.diskText=Format-BcEvidenceLimitMiB $PreviousSelection.MaxEvidenceBytes}
            }else{
                $selectionControls.Ram.IsChecked=$true;$selectionControls.Destination.IsEnabled=$false;$selectionState.storageMode='RAM'
                if(-not $LockEvidenceLimit -and $PreviousSelection.ContainsKey('MaxEvidenceBytes')){$selectionState.ramText=Format-BcEvidenceLimitMiB $PreviousSelection.MaxEvidenceBytes}
            }
        }
        $selectionControls.Quota.Text=if($selectionState.storageMode -ceq 'RAM'){$selectionState.ramText}else{$selectionState.diskText}
        $selectionControls.Quota.IsReadOnly=[bool]$LockEvidenceLimit
        $selectionControls.StorageNote.Text='RAM: até 256 MiB. Arquivo temporário: até 8192 MiB físicos. O temporário é descartado ao encerrar a sessão.'
        if($LockEvidenceLimit){$selectionControls.StorageNote.Text+=' Limite fixado pelo argumento explícito de inicialização.'}
        $selectionControls.Ram.Add_Checked({
            if($selectionState.storageMode -ceq 'Disk'){$selectionState.diskText=$selectionControls.Quota.Text}
            $selectionState.storageMode='RAM';$selectionControls.Quota.Text=$selectionState.ramText
            $selectionControls.Destination.IsEnabled=$false;$selectionControls.Validation.Text='';$selectionControls.DiskSpace.Text=''
        })
        $selectionControls.Disk.Add_Checked({
            if($selectionState.storageMode -ceq 'RAM'){$selectionState.ramText=$selectionControls.Quota.Text}
            $selectionState.storageMode='Disk';$selectionControls.Quota.Text=$selectionState.diskText
            $selectionControls.Destination.IsEnabled=$true;$selectionControls.Validation.Text=''
        })
        $selectionControls.ClearPreferences.Add_Click({
            try{
                if($null -ne $EngineeringInteractionTest){throw 'Limpeza de preferências reais indisponível em teste de engenharia.'}
                Clear-BcComparatorPreferences
                $selectionControls.PathA.Text='';$selectionControls.PathB.Text='';$selectionControls.PathDestination.Text=''
                $selectionControls.Disk.IsChecked=$true
                $selectionState.scanDraft=$null;$selectionState.scanScope=$null
                $selectionControls.ScanSummary.Text='Comparação completa';$selectionControls.ScanError.Text=''
                $selectionControls.Accept.IsEnabled=$true;$selectionControls.Validation.Text='Preferências locais removidas.'
            }catch{$selectionControls.Validation.Text=$_.Exception.Message}
        })
        if($PreviousSelection){
            $missing=@(foreach($field in @($selectionControls.PathA,$selectionControls.PathB,$selectionControls.PathDestination)){if($field.Text -and -not [IO.Directory]::Exists($field.Text)){$field.Text}})
            if($missing.Count){$selectionControls.Validation.Text='Há caminhos salvos indisponíveis. Revise os campos antes de comparar.'}
        }
        $selectionControls.Swap.Add_Click({
            $first=$selectionControls.PathA.Text;$selectionControls.PathA.Text=$selectionControls.PathB.Text;$selectionControls.PathB.Text=$first;$selectionControls.Validation.Text=''
        })
    }else{
        $selectionWindow.Title='Central BC - Exportar '+$ExportFormat
        $selectionControls.Heading.Text='Exportar resultado'
        $selectionControls.Intro.Text=$ExportFormat+' pode conter dados internos. Confirme o destino autorizado; a exportação é voluntária e não sobrescreve arquivos.'+$(if($ExportSummary){[Environment]::NewLine+[Environment]::NewLine+$ExportSummary})
        $selectionControls.Sources.Visibility='Collapsed'
        $selectionControls.ScanSetup.Visibility='Collapsed'
        $selectionControls.DestinationLabel.Content='Pasta do _resultado'
        $selectionControls.Accept.Content='Exportar '+$ExportFormat
        if($PreviousSelection -and $PreviousSelection.Directory){$selectionControls.PathDestination.Text=$PreviousSelection.Directory}
    }
    function Update-BcDiskSpace {
        $selectionControls.DiskSpace.Text=''
        if($Mode -ceq 'Compare' -and $selectionControls.Ram.IsChecked){return}
        try{
            $folder=Resolve-BcSelectedFolder $selectionControls.PathDestination.Text 'Destino'
            $free=[IO.DriveInfo]::new([IO.Path]::GetPathRoot($folder)).AvailableFreeSpace
            $message=('Espaço livre observado: {0:N1} MiB.' -f ($free/1MB))
            if($Mode -ceq 'Compare'){
                $quota=ConvertTo-BcEvidenceLimitBytes $selectionControls.Quota.Text $false
                if($free -lt $quota){$message+=' Atenção: espaço livre inferior ao limite de evidências.'}
            }
            $selectionControls.DiskSpace.Text=$message
        }catch{}
    }
    foreach($name in @('PathA','PathB','PathDestination')){
        $selectionControls[$name].AllowDrop=$true
        $selectionControls[$name].Add_PreviewDragOver({
            param($sender,$e)
            $e.Effects=[Windows.DragDropEffects]::None
            if($e.Data.GetDataPresent([Windows.DataFormats]::FileDrop)){$e.Effects=[Windows.DragDropEffects]::Copy}
            $e.Handled=$true
        })
        $selectionControls[$name].Add_PreviewDrop({
            param($sender,$e)
            try{$sender.Text=Get-BcDroppedFolder $e.Data;$selectionControls.Validation.Text=''}
            catch{$selectionControls.Validation.Text=$_.Exception.Message}
            $e.Handled=$true
        })
    }
    $selectionControls.PathDestination.Add_TextChanged({Update-BcDiskSpace})
    $selectionControls.Quota.Add_TextChanged({Update-BcDiskSpace})
    $selectionControls.Disk.Add_Checked({Update-BcDiskSpace})
    Update-BcDiskSpace
    foreach($name in @('BrowseA','BrowseB','BrowseDestination')){
        $selectionControls[$name].Add_Click({
            param($sender,$eventArgs)
            try{
                $field=$selectionControls[[string]$sender.Tag]
                $title=switch([string]$sender.Tag){'PathA'{'Selecione o repositório A'} 'PathB'{'Selecione o repositório B'} default{'Selecione o diretório de destino'}}
                $chosen=Select-BcNativeFolder -Title $title -Current $field.Text -Owner $selectionWindow
                if($chosen){$field.Text=$chosen;$selectionControls.Validation.Text=''}
            }catch{$selectionControls.Validation.Text=$_.Exception.Message}
        })
    }
    $selectionControls.Accept.Add_Click({
        $selectionState.selection=$null
        $field=$null
        try{
            if($Mode -ceq 'Compare'){
                $field=$selectionControls.PathA;$a=Resolve-BcSelectedFolder $field.Text 'Repositório A'
                $field=$selectionControls.PathB;$b=Resolve-BcSelectedFolder $field.Text 'Repositório B'
                $field=$selectionControls.Quota
                $quota=ConvertTo-BcEvidenceLimitBytes $selectionControls.Quota.Text ([bool]$selectionControls.Ram.IsChecked)
                if($selectionControls.Ram.IsChecked){
                    $selectionState.selection=@{A=$a;B=$b;MaxEvidenceBytes=$quota}
                }else{
                    $field=$selectionControls.PathDestination;$dest=Resolve-BcSelectedFolder $field.Text 'Pasta temporária'
                    $check=[CentralBC.Comparator.DestinationPolicy]::Observe($a,$b,$dest)
                    if($check.Status -cne 'ObservedDisjoint'){throw ('Pasta temporária recusada: '+$check.Diagnostic)}
                    $selectionState.selection=@{A=$a;B=$b;WorkspaceDirectory=$dest;MaxEvidenceBytes=$quota}
                }
                # Preserve an explicitly applied draft even when its effective scope is complete.
                # The engine already treats explicit All as the default; untouched UI still omits ScanScope.
                if($null -ne $selectionState.scanDraft){$selectionState.selection['ScanScope']=$selectionState.scanDraft.Clone()}
            }else{
                $field=$selectionControls.PathDestination;$dest=Resolve-BcSelectedFolder $field.Text 'Pasta do resultado'
                $check=[CentralBC.Comparator.DestinationPolicy]::Observe($RootA,$RootB,$dest)
                if($check.Status -cne 'ObservedDisjoint'){throw ('Pasta do resultado recusada: '+$check.Diagnostic)}
                $selectionState.selection=@{Directory=$dest}
            }
            $selectionControls.Validation.Text=''
            if($null -eq $EngineeringInteractionTest){$selectionWindow.DialogResult=$true}
        }catch{
            $selectionState.selection=$null;$selectionControls.Validation.Text=$_.Exception.Message
            if($null -ne $field){[void]$field.Focus()}
        }
    })
    $selectionControls.Cancel.Add_Click({
        $selectionState.selection=$null
        if($null -eq $EngineeringInteractionTest){$selectionWindow.Close()}
    })
    if($null -ne $EngineeringInteractionTest){
        try{& $EngineeringInteractionTest $selectionWindow $selectionControls $selectionState|Out-Null}
        finally{$selectionWindow.Close()}
        return $selectionState.selection
    }
    $selectionWindow.Add_ContentRendered({if($Mode -ceq 'Compare'){[void]$selectionControls.PathA.Focus()}else{[void]$selectionControls.PathDestination.Focus()}})
    if($selectionWindow.ShowDialog() -eq $true){return $selectionState.selection}
}
