# Synthetic WPF event integration, no source or clipboard interaction by automation.
$ErrorActionPreference='Stop'
$runtime=Join-Path $PSScriptRoot '../runtime'
& (Join-Path $runtime 'initialize-comparator.ps1')|Out-Null
. (Join-Path $runtime 'comparison-session.ps1')
. (Join-Path $runtime 'viewer.ps1')
. (Join-Path $runtime 'current-comparison.ps1')
. (Join-Path $runtime 'comparison-worker.ps1')
. (Join-Path $runtime 'worker-progress.ps1')
function Assert-True($condition,[string]$message){if(-not $condition){throw $message}}
function Open-BcDiffCellMenuFixture($Grid,$Row,$Column){
    $Grid.ScrollIntoView($Row,$Column)
    $Grid.UpdateLayout()
    $cell=$Column.GetCellContent($Row)
    while($null -ne $cell -and $cell -isnot [Windows.Controls.DataGridCell]){
        $cell=[Windows.Media.VisualTreeHelper]::GetParent($cell)
    }
    Assert-True ($null -ne $cell) 'Diff target cell is realized'
    $menu=[Windows.Controls.ContextMenuService]::GetContextMenu($cell)
    Assert-True ($null -ne $menu) 'WPF context menu is attached to the diff cell'
    $menu.PlacementTarget=$cell
    $menu.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.ContextMenu]::OpenedEvent))
    $menu
}
function Save-BcViewerRender($Window,[string]$Name,[int]$Width,[int]$Height,[double]$Scale){
    if(-not $env:BC_VIEWER_CAPTURE_DIRECTORY){return}
    [void][IO.Directory]::CreateDirectory($env:BC_VIEWER_CAPTURE_DIRECTORY)
    $surface=$Window.Content
    $surface.Measure([Windows.Size]::new($Width/$Scale,$Height/$Scale))
    $surface.Arrange([Windows.Rect]::new(0,0,$Width/$Scale,$Height/$Scale))
    $surface.UpdateLayout()
    $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new($Width,$Height,96*$Scale,96*$Scale,[Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($surface)
    $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
    $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $destination=Join-Path $env:BC_VIEWER_CAPTURE_DIRECTORY ($Name+'.png')
    $stream=[IO.File]::Create($destination)
    try{$encoder.Save($stream)}finally{$stream.Dispose()}
}
function Assert-BcRenderedBoundary($Window,$Grid,[int]$FirstB){
    $line=$Window.FindName($Grid.Name+'Divider')
    $x=0.0
    for($column=0;$column -lt $FirstB;$column++){$x+=$Grid.Columns[$column].ActualWidth}
    $scroller=$Grid.Template.FindName('DG_ScrollViewer',$Grid)
    if($scroller){$x-=$scroller.HorizontalOffset}
    $measured=$line.RenderTransform.Value.OffsetX
    Assert-True ($Grid.ActualHeight -gt 0 -and $line.ActualHeight -gt 0 -and [Math]::Abs($x-$measured) -le 1) ("Aligned boundary for $($Grid.Name) at $measured DIP, expected $x")
}
function Get-BcRenderedWordText($Element){
    if($Element -is [Windows.Controls.TextBlock] -and $Element.ActualWidth -gt 0 -and $Element.ActualHeight -gt 0){$Element.Text;return}
    if($null -eq $Element){return}
    for($i=0;$i -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($Element);$i++){
        Get-BcRenderedWordText ([Windows.Media.VisualTreeHelper]::GetChild($Element,$i))
    }
}
function Assert-BcWordComparedText($Window,$Grid,[string]$A,[string]$B){
    $Window.Content.Measure([Windows.Size]::new(1440,900))
    $Window.Content.Arrange([Windows.Rect]::new(0,0,1440,900))
    $Window.Content.UpdateLayout()
    $row=$Grid.Items[0]
    foreach($side in 'A','B'){
        $column=@($Grid.Columns|Where-Object Header -ceq ('REPOSITÓRIO '+$side))[0]
        $Grid.ScrollIntoView($row,$column)
        $Window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::Render)
        $Grid.UpdateLayout()
        $actual=(Get-BcRenderedWordText ($column.GetCellContent($row))) -join ''
        $expected=if($side -ceq 'A'){$A}else{$B}
        Assert-True ($actual -ceq $expected) ('Word WPF '+$side+' literal renderizado: '+$actual)
    }
}
# Drive the actual owned ShowDialog from the directory selection button.
function Invoke-BcScopeModalFixture($ParentWindow,$ConfigureButton,[string]$Action){
    $modalFixture=[pscustomobject]@{Seen=$false;Error=$null}
    $modalTimer=[Windows.Threading.DispatcherTimer]::new()
    $modalTimer.Interval=[TimeSpan]::FromMilliseconds(50)
    $modalDeadline=[DateTime]::UtcNow.AddSeconds(10)
    $modalTimer.Add_Tick({
        $child=$null
        try{
            foreach($candidate in $ParentWindow.OwnedWindows){
                if($candidate.IsVisible -and $candidate.FindName('FormatOperator')){$child=$candidate;break}
            }
            if($null -eq $child){
                if([DateTime]::UtcNow -lt $modalDeadline){return}
                throw 'Owned scan scope dialog did not become visible'
            }
            $modalTimer.Stop()
            $modalFixture.Seen=$true
            if($Action -eq 'ApplyRestricted'){
                $format=$child.FindName('FormatOperator')
                foreach($item in $format.Items){if($item.Tag -eq 'Only'){$format.SelectedItem=$item;break}}
                $child.FindName('ExtraExtensions').Text='css'
                $policy=$child.FindName('ReviewEol')
                foreach($item in $policy.Items){if($item.Tag -eq 'Disregard'){$policy.SelectedItem=$item;break}}
            }else{
                $child.FindName('Reset').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            }
            $button=if($Action -eq 'CancelReset'){$child.FindName('Cancel')}else{$child.FindName('Apply')}
            if(-not $button.IsEnabled){throw 'Modal action disabled'}
            $button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            if($child.IsVisible){throw 'Modal action did not close dialog'}
        }catch{
            $modalFixture.Error=$_.Exception.Message
            $modalTimer.Stop()
            if($child -and $child.IsVisible){$child.Close()}
            else{foreach($owned in @($ParentWindow.OwnedWindows)){if($owned.IsVisible){$owned.Close()}}}
        }
    }.GetNewClosure())
    try{
        $modalTimer.Start()
        $ConfigureButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    }finally{$modalTimer.Stop()}
    Assert-True ($modalFixture.Seen -and -not $modalFixture.Error) ('Actual scan scope modal: '+$modalFixture.Error)
}
function Invoke-BcModalExportFixture($Viewer,[string]$ButtonName,[string]$Destination){
    $pickerResult=[pscustomobject]@{Accepted=$false;Error=$null}
    $pickerTimer=[Windows.Threading.DispatcherTimer]::new()
    $pickerTimer.Interval=[TimeSpan]::FromMilliseconds(50)
    $pickerDeadline=[DateTime]::UtcNow.AddSeconds(10)
    $pickerTimer.Add_Tick({
        $picker=@($Viewer.OwnedWindows | Where-Object {$_.IsVisible -and $_.FindName('PathDestination')}) | Select-Object -First 1
        if(-not $picker -and [DateTime]::UtcNow -lt $pickerDeadline){return}
        $pickerTimer.Stop()
        try{
            Assert-True ($null -ne $picker) 'The actual export destination dialog opened'
            # Force a viewer event while Show-BcDirectorySelection owns the dispatcher frame.
            $diffGrid=$Viewer.FindName('Split')
            Assert-True ($diffGrid.ActualWidth -gt 24) 'Diff grid has completed initial layout'
            $diffGrid.Tag='Pending resize'
            $diffGrid.Width=$diffGrid.ActualWidth-24
            $Viewer.UpdateLayout()
            Assert-True ($diffGrid.Tag -in @('Wrap','Scroll')) 'Viewer layout callback ran inside the destination dialog'
            $diffGrid.ClearValue([Windows.FrameworkElement]::WidthProperty)
            $picker.FindName('PathDestination').Text=$Destination
            $picker.FindName('Accept').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True (-not $picker.IsVisible) ('Destination accepted: '+$picker.FindName('Validation').Text)
            $pickerResult.Accepted=$true
        }catch{
            $pickerResult.Error=Format-BcOperationFailure -Phase 'Owned export dialog' -ErrorRecord $_
            if($picker -and $picker.IsVisible){$picker.Close()}
        }
    })
    try{
        $pickerTimer.Start()
        $Viewer.FindName('ShowExports').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $Viewer.FindName($ButtonName).RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    }finally{$pickerTimer.Stop()}
    $statusText=$Viewer.FindName('Status').Text
    $expected=if($ButtonName -eq 'Export'){'ZIP exportado:'}else{'TXT exportado:'}
    Assert-True ($pickerResult.Accepted -and $statusText.StartsWith($expected) -and $Viewer.IsVisible) "Actual $ButtonName action: $statusText `n$($pickerResult.Error)"
}
function Invoke-BcModalViewerFixture($ComparisonSession,[int]$ExpectedCount,[string]$ExportDirectory){
    $viewerResult=[pscustomobject]@{Seen=$false;Error=$null}
    $viewerTimer=[Windows.Threading.DispatcherTimer]::new()
    $viewerTimer.Interval=[TimeSpan]::FromMilliseconds(50)
    $viewerDeadline=[DateTime]::UtcNow.AddSeconds(10)
    $viewerTimer.Add_Tick({
        $resultsWindow=@([Windows.PresentationSource]::CurrentSources | ForEach-Object RootVisual |
            Where-Object {$_ -is [Windows.Window] -and $_.IsVisible -and $_.FindName('FilesHeading')}) | Select-Object -First 1
        if(-not $resultsWindow -and [DateTime]::UtcNow -lt $viewerDeadline){return}
        $viewerTimer.Stop()
        try{
            Assert-True ($null -ne $resultsWindow) 'The actual results window opened'
            Assert-True ($resultsWindow.Title.EndsWith(' · '+(Get-BcVersionLabel))) 'Results window shows the shared version'
            $filesGrid=$resultsWindow.FindName('Files')
            Assert-True ($filesGrid.Items.Count -eq $ExpectedCount -and $filesGrid.SelectedIndex -eq -1) 'Initial results list and no selection'
            if($ExpectedCount -gt 0){
                $filesGrid.SelectedIndex=0
                $tabs=$resultsWindow.FindName('EvidenceTabs')
                $tabs.SelectedItem=$resultsWindow.FindName('OverviewTab')
                $tabs.SelectedItem=$resultsWindow.FindName('DiffTab')
                $resultsWindow.UpdateLayout()
                Assert-True ($resultsWindow.FindName('Split').Items.Count -gt 0) 'Record selection and navigation loaded text evidence'
                if($ExportDirectory){
                    Invoke-BcModalExportFixture $resultsWindow 'Export' $ExportDirectory
                    Invoke-BcModalExportFixture $resultsWindow 'ExportList' $ExportDirectory
                    Assert-True (@(Get-ChildItem -LiteralPath $ExportDirectory -Filter '*.zip').Count -eq 1) 'Actual ZIP export published one file'
                    Assert-True (@(Get-ChildItem -LiteralPath $ExportDirectory -Filter '*.txt').Count -eq 1) 'Actual TXT export published one file'
                }
            }
            $viewerResult.Seen=$true
        }catch{
            $viewerResult.Error=Format-BcOperationFailure -Phase 'Results window' -ErrorRecord $_
        }finally{if($resultsWindow -and $resultsWindow.IsVisible){$resultsWindow.Close()}}
    })
    try{
        $viewerTimer.Start()
        Show-BcComparisonViewer $ComparisonSession
    }finally{$viewerTimer.Stop()}
    Assert-True ($viewerResult.Seen -and -not $viewerResult.Error) ('Actual results ShowDialog: '+$viewerResult.Error)
}
$root=Join-Path ([IO.Path]::GetTempPath()) ('bc-wpf-'+[guid]::NewGuid().ToString('N'))
$session=$null
try{
    $a=Join-Path $root 'A';$b=Join-Path $root 'B'
    foreach($dir in @($a,$b)){[void][IO.Directory]::CreateDirectory($dir)}
    # Same path input and submit handlers as the modal UI; no real clipboard access.
    $workspace=Join-Path $root 'Pasta temporaria com espacos'
    $output=Join-Path $root 'Resultado com espacos'
    foreach($dir in @($workspace,$output)){[void][IO.Directory]::CreateDirectory($dir)}
    $selection=Show-BcDirectorySelection -Mode Compare -EngineeringInteractionTest {
        param($window,$controls,$state)
        Assert-True ($controls.PathA -is [Windows.Controls.TextBox] -and -not $controls.PathA.IsReadOnly -and -not $controls.PathB.IsReadOnly -and -not $controls.PathDestination.IsReadOnly) 'All paths editable'
        Assert-True ($controls.Disk.IsChecked -and $controls.Destination.IsEnabled) 'Temporary file suggested; explicit workspace required'
        $controls.PathA.Text='"'+$a+'"'
        $controls.PathB.Text=$b
        $controls.Swap.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.PathA.Text -ceq $b -and $controls.PathB.Text -ceq ('"'+$a+'"')) 'Swap preserves literal paths'
        $controls.Swap.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $drop=[Windows.DataObject]::new();$drop.SetData([Windows.DataFormats]::FileDrop,[string[]]@($workspace))
        Assert-True ((Get-BcDroppedFolder $drop) -ceq $workspace -and $controls.PathA.AllowDrop -and $controls.PathDestination.AllowDrop) 'Single folder drop'
        $controls.PathDestination.Text=$a
        $controls.Accept.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($null -eq $state.selection -and $controls.Validation.Text.Contains('recusada')) 'Workspace overlap rejected without closing'
        $controls.PathDestination.Text='"'+$workspace+'"'
        $controls.PathB.Text='relative'
        $controls.Accept.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($null -eq $state.selection -and $controls.Validation.Text.Contains('Repositório B') -and $controls.PathA.Text -ceq ('"'+$a+'"')) 'Invalid literal B rejected; preserve other fields'
        $controls.PathB.Text=$b
        $controls.Accept.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($state.selection.WorkspaceDirectory -ceq $workspace -and $state.selection.A -ceq $a -and $state.selection.B -ceq $b -and -not $controls.Validation.Text) 'Quoted path accepted literally'
        $controls.Quota.Text='512'
        $controls.Ram.IsChecked=$true
        Assert-True (-not $controls.Destination.IsEnabled) 'RAM disables workspace'
        $controls.Accept.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($state.selection -and -not $state.selection.ContainsKey('WorkspaceDirectory') -and $state.selection.MaxEvidenceBytes -eq 64MB) 'RAM ignores disabled workspace'
        $controls.Quota.Text='257'
        $controls.Accept.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($null -eq $state.selection) 'RAM quota maximum enforced'
        $controls.Quota.Text='64'
        $controls.Disk.IsChecked=$true
        $controls.Accept.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    }
    Assert-True ($selection.WorkspaceDirectory -ceq $workspace -and $selection.A -ceq $a -and $selection.B -ceq $b -and $selection.MaxEvidenceBytes -eq 512MB) 'Compare input result and per-mode quota'
    $remembered=Show-BcDirectorySelection -Mode Compare -PreviousSelection $selection -EngineeringInteractionTest {
        param($window,$controls,$state)
        Assert-True ($controls.PathA.Text -ceq $a -and $controls.PathDestination.Text -ceq $workspace -and $controls.Quota.Text -ceq '512') 'Session-only paths and quota restored'
        $controls.Accept.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    }
    Assert-True ($remembered.MaxEvidenceBytes -eq 512MB) 'Remembered quota accepted'
    $selection=Show-BcDirectorySelection -Mode Export -RootA $a -RootB $b -EngineeringInteractionTest {
        param($window,$controls,$state)
        Assert-True ($controls.Sources.Visibility -eq [Windows.Visibility]::Collapsed -and $controls.ScanSetup.Visibility -eq [Windows.Visibility]::Collapsed -and $controls.Accept.Content -ceq 'Exportar ZIP') 'Export reuses input without A/B controls'
        $controls.PathDestination.Text=$root
        $controls.Accept.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($null -eq $state.selection -and $controls.Validation.Text.Contains('recusada')) 'Export ancestor of sources blocked'
        $controls.PathDestination.Text=$output
        $controls.Accept.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    }
    Assert-True ($selection.Directory -ceq $output) 'Export destination accepted'
    $selection=Show-BcDirectorySelection -Mode Compare -EngineeringInteractionTest {
        param($window,$controls,$state)
        $controls.Cancel.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    }
    Assert-True ($null -eq $selection -and @(Get-ChildItem -LiteralPath $workspace -Force).Count -eq 0 -and @(Get-ChildItem -LiteralPath $output -Force).Count -eq 0) 'Cancel and selection never create files'
    Write-Host 'PASS WPF editable comparison and export paths, quotes, validation, storage and cancel'
    # Check the same catalog/launcher route and setup function used by iniciar.cmd.
    $repoRoot=Join-Path $PSScriptRoot '../../..'
    $catalog=@(& (Join-Path $repoRoot 'menu-ferramentas.ps1') -ListOnly)
    $entry=@($catalog|Where-Object {$_.Id -ceq 'comparador-repositorios'})
    Assert-True ($entry.Count -eq 1 -and (Get-Item -LiteralPath $entry[0].Path).FullName -eq (Get-Item -LiteralPath (Join-Path $runtime 'iniciar-comparador.ps1')).FullName) 'Official menu resolves comparator launcher'
    [IO.File]::WriteAllText((Join-Path $a 'scope.css'),'a')
    [IO.File]::WriteAllText((Join-Path $b 'scope.css'),'b')
    [IO.File]::WriteAllText((Join-Path $a 'scope.js'),'a')
    [IO.File]::WriteAllText((Join-Path $b 'scope.js'),'b')
    $configured=Show-BcDirectorySelection -Mode Compare -RootA $a -RootB $b -EngineeringInteractionTest {
        param($window,$controls,$state)
        $window.Show();$window.UpdateLayout()
        Assert-True ($controls.ConfigureScan.IsVisible -and $controls.ConfigureScan.IsEnabled -and $controls.ScanSummary.Text -eq 'Comparação completa') 'Scope action visible before path entry'
        Invoke-BcScopeModalFixture $window $controls.ConfigureScan 'ApplyRestricted'
        Assert-True ($state.scanScope.FormatOperator -eq 'Only' -and $state.scanScope.ReviewEol -eq 'Disregard' -and $controls.ScanSummary.Text.Contains('.css')) 'Applied scope shown on setup'
        $summaryBeforeCancel=$controls.ScanSummary.Text
        Invoke-BcScopeModalFixture $window $controls.ConfigureScan 'CancelReset'
        Assert-True ($controls.ScanSummary.Text -eq $summaryBeforeCancel -and $state.scanScope.FormatOperator -eq 'Only') 'Cancel retains applied scope'
        Invoke-BcScopeModalFixture $window $controls.ConfigureScan 'ApplyReset'
        Assert-True ($controls.ScanSummary.Text -eq 'Comparação completa') 'Apply reset restores complete scope'
        Invoke-BcScopeModalFixture $window $controls.ConfigureScan 'ApplyRestricted'
        $controls.Ram.IsChecked=$true
        $controls.Accept.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    }
    Assert-True ($configured.ScanScope.FormatOperator -eq 'Only' -and $configured.ScanScope.ReviewEol -eq 'Disregard') 'Setup returns selected draft to launcher'
    $rememberedScope=Show-BcDirectorySelection -Mode Compare -PreviousSelection $configured -EngineeringInteractionTest {
        param($window,$controls,$state)
        Assert-True ($state.scanScope.FormatOperator -eq 'Only' -and $controls.ScanSummary.Text.Contains('.css')) 'New comparison restores session scope'
        $controls.Accept.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    }
    Assert-True ($rememberedScope.ScanScope.ReviewEol -eq 'Disregard') 'Session selection preserves policy'
    # Persistence exercises only a synthetic file, never the user's real preferences.
    $preferencePath=Join-Path $output 'preferences-test.json'
    try{
        Assert-True ($null -eq (Read-BcComparatorPreferences -Path $preferencePath)) 'First launch without preferences'
        $persisted=$configured.Clone();$persisted.WorkspaceDirectory=$workspace
        Save-BcComparatorPreferences $persisted -Path $preferencePath
        $loaded=Read-BcComparatorPreferences -Path $preferencePath
        Assert-True ($loaded.A -eq $a -and $loaded.B -eq $b -and $loaded.WorkspaceDirectory -eq $workspace -and $loaded.ScanScope.ReviewEol -eq 'Disregard') 'Preference round trip'
        $persisted.A=$b;Save-BcComparatorPreferences $persisted -Path $preferencePath
        Assert-True ((Read-BcComparatorPreferences -Path $preferencePath).A -eq $b) 'Atomic replacement'
        $raw=ConvertFrom-Json ([IO.File]::ReadAllText($preferencePath))
        Assert-True ($raw.schemaVersion -eq 1 -and $raw.lastStartedUtc -and -not $raw.PSObject.Properties['MaxEvidenceBytes']) 'Versioned preferences exclude technical limits'
        $raw.scanScope.HistorySide='B'
        $raw.scanScope.HistoryRecords='Different'
        [IO.File]::WriteAllText($preferencePath,(ConvertTo-Json $raw -Depth 8))
        $reopened=Read-BcComparatorPreferences -Path $preferencePath
        $reopened.ScanScope.FormatOperator='All'
        Assert-True (-not (Test-BcScanInvestigationActive (Resolve-BcScanScope $reopened.ScanScope))) 'Disabled legacy values do not reactivate after expanding a saved format scope'
        $raw.scanScope|Add-Member -NotePropertyName UnknownFutureField -NotePropertyValue 'ignored'
        [IO.File]::WriteAllText($preferencePath,(ConvertTo-Json $raw -Depth 8))
        Assert-True (-not (Read-BcComparatorPreferences -Path $preferencePath).ScanScope.ContainsKey('UnknownFutureField')) 'Unknown field ignored'
        [IO.File]::WriteAllText($preferencePath,'{broken')
        Assert-True ($null -eq (Read-BcComparatorPreferences -Path $preferencePath)) 'Corrupt preferences recover defaults'
        Clear-BcComparatorPreferences -Path $preferencePath
        Assert-True (-not [IO.File]::Exists($preferencePath)) 'Explicit clear'
    }finally{Clear-BcComparatorPreferences -Path $preferencePath}
    . (Join-Path $runtime 'scan-scope-window.ps1')
    . (Join-Path $runtime 'bundle-export.ps1')
    $neutralScan=Show-BcScanScopeWindow -PreviousDraft @{UserOperator='Only';UserText='Sintético';HistorySide='B';HistoryRecords='Different'} -EngineeringInteractionTest {
        param($window,$controls)
        $controls.UserOperator.SelectedIndex=0
        $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    }
    $neutralSession=New-BcComparisonSession -A $a -B $b -ScanScope $neutralScan.Effective
    try{
        Assert-True ($neutralSession.status -ceq 'ObservedStable' -and (Test-BcScanScopeComplete $neutralScan.Effective) -and
            $null -eq $neutralSession.initial.scanScope -and $neutralSession.observedCount -eq 2) ("Neutral dialog scan retains both non-Definition files: status=$($neutralSession.status); scope=$($neutralSession.initial.scanScope.coverage); excluded=$($neutralSession.initial.scanScope.excludedPairs); observed=$($neutralSession.observedCount); side=$($neutralScan.Effective.HistorySide); records=$($neutralScan.Effective.HistoryRecords)")
        Show-BcComparisonViewer $neutralSession -EngineeringInteractionTest {
            param($w,$c,$s)
            Assert-True ($c.InvestigationFilterPanel.Visibility -eq 'Collapsed' -and $s.total -eq 2) 'Integral result hides Correspondências with both rows retained'
            $c.ClearFilters.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($s.total -eq 2 -and $neutralSession.observedCount -eq 2) 'Result reset preserves observed population'
            $stream=[IO.MemoryStream]::new()
            try{
                Assert-True ((Write-BcComparisonListCsv $neutralSession $stream $s.appliedFilter ([Threading.CancellationToken]::None)) -eq 2) 'Result reset CSV matches the integral index'
            }finally{$stream.Dispose()}
        }
    }finally{if($neutralSession.store){$neutralSession.store.Dispose()}}
    $scopeController=New-BcCurrentComparisonController
    $scopeWorker=$null
    try{
        # Same splatting contract used by iniciar-comparador.ps1.
        $scopeWorker=Start-BcComparisonWorker -Controller $scopeController -MaxWorkers 2 -SerializationMode Workers @configured
        $scopeAttempt=Show-BcWorkerProgress $scopeWorker
        Assert-True ($scopeAttempt.replaced -and $scopeController.current.status -ceq 'ObservedStable') 'UI selected scope reaches worker'
        $scopeSession=$scopeController.current
        Assert-True ($scopeSession.observedCount -eq 1 -and $scopeSession.initial.scanScope.excludedPairs -eq 1) 'Only CSS compared; JS excluded'
        Show-BcComparisonViewer $scopeSession -EngineeringInteractionTest {
            param($w,$c)
            Assert-True ($c.Roots.Text.Contains('Escopo executado') -and $c.Files.Items.Count -eq 1) 'Results display the executed scope'
        }
        $scopeStream=[IO.MemoryStream]::new()
        try{
            $builtScope=Export-BcComparisonBundleToStream $scopeSession $scopeStream
            $verifiedScope=Test-BcComparisonBundleStream $scopeStream $scopeSession.id
            Assert-True ($builtScope.status -ceq 'BuiltExperimental' -and $verifiedScope.records -eq 1) 'Scoped result exports one record'
        }finally{$scopeStream.Dispose()}
    }finally{
        if($scopeWorker -and -not $scopeWorker.completed){
            Stop-BcComparisonWorker $scopeWorker
            [void]$scopeWorker.async.AsyncWaitHandle.WaitOne()
            try{[void](Complete-BcComparisonWorker $scopeWorker)}catch{}
        }
        Close-BcCurrentComparisonController $scopeController
        foreach($dir in @($a,$b)){foreach($name in @('scope.css','scope.js')){[IO.File]::Delete((Join-Path $dir $name))}}
    }
    Write-Host 'PASS scan scope modal, session, worker, viewer and export'
    $prefix=-join @(1..12|ForEach-Object {"common-$_"+[char]10})
    $suffix=-join @(13..24|ForEach-Object {"common-$_"+[char]10})
    [IO.File]::WriteAllText((Join-Path $a 'sample.skye'),($prefix+'before'+[char]10+$suffix))
    [IO.File]::WriteAllText((Join-Path $b 'sample.skye'),($prefix+'after'+[char]10+$suffix))
    [IO.File]::SetLastWriteTimeUtc((Join-Path $a 'sample.skye'),[DateTime]::new(2026,12,22,10,28,32,[DateTimeKind]::Utc))
    # Exercise the actual modal progress path (not just the worker or XAML).
    # Synthetic files only; no interaction, clipboard, or real repositories.
    $controller=New-BcCurrentComparisonController
    $worker=$null
    try{
        $hashA=(Get-FileHash -LiteralPath (Join-Path $a 'sample.skye')).Hash
        $hashB=(Get-FileHash -LiteralPath (Join-Path $b 'sample.skye')).Hash
        $worker=Start-BcComparisonWorker -Controller $controller -A $a -B $b -WorkspaceDirectory $workspace
        $attempt=Show-BcWorkerProgress $worker
        Assert-True ($worker.completed -and $attempt.replaced -and -not $controller.busy -and $controller.current.status -ceq 'ObservedStable') 'Actual modal comparison completes and releases worker'
        $worker=Start-BcExportWorker -Session $controller.current -Directory $output
        $export=Show-BcWorkerProgress -Worker $worker -Title 'Exportação em execução' -InitialMessage 'Preparando pacote...'
        Assert-True ($worker.completed -and $export.status -ceq 'ExportedExperimental' -and [IO.File]::Exists($export.path) -and $export.sha256 -ceq (Get-FileHash -LiteralPath $export.path).Hash.ToLowerInvariant()) 'Actual modal export completes and releases worker'
        # A deliberately invalid owner fails before the timer is created. A
        # pre-cancelled export must still be joined and disposed by the modal.
        $source=[Threading.CancellationTokenSource]::new();$source.Cancel()
        $worker=Start-BcExportWorker -Session $controller.current -Directory $output -CancellationSource $source
        $rejected=$false
        try{Show-BcWorkerProgress -Worker $worker -Owner 'invalid owner'|Out-Null}catch{$rejected=$true}
        Assert-True ($rejected -and $worker.completed -and @(Get-ChildItem -LiteralPath $output -Force).Count -eq 1) 'Modal setup failure joins worker and publishes no additional ZIP'
        $firstId=$controller.current.id
        $modalExportDirectory=Join-Path $root 'Modal exports'
        [void][IO.Directory]::CreateDirectory($modalExportDirectory)
        Invoke-BcModalViewerFixture $controller.current 1 $modalExportDirectory
        $worker=Start-BcComparisonWorker -Controller $controller -A $a -B $b -WorkspaceDirectory $workspace
        $attempt=Show-BcWorkerProgress $worker
        Assert-True ($worker.completed -and $attempt.replaced -and -not $controller.busy -and $controller.current.id -cne $firstId) 'Repeat same A/B/workspace after viewer close produces a fresh stable session'
        Invoke-BcModalViewerFixture $controller.current 1
        $identical=Join-Path $root 'Identical'
        [void][IO.Directory]::CreateDirectory($identical)
        [IO.File]::Copy((Join-Path $a 'sample.skye'),(Join-Path $identical 'sample.skye'))
        $worker=Start-BcComparisonWorker -Controller $controller -A $a -B $identical -WorkspaceDirectory $workspace
        $attempt=Show-BcWorkerProgress $worker
        Assert-True $attempt.replaced 'Identical comparison completed'
        Invoke-BcModalViewerFixture $controller.current 0
        $failureText=$null
        try{throw [IO.IOException]::new('synthetic-repeat-failure')}catch{$failureText=Format-BcOperationFailure -Phase 'Varredura' -ErrorRecord $_}
        Assert-True ($failureText.Contains('synthetic-repeat-failure') -and $failureText.Contains('Varredura') -and $failureText.Contains('IOException')) 'Unexpected worker errors have a copyable diagnostic'
        Assert-True ((Get-FileHash -LiteralPath (Join-Path $a 'sample.skye')).Hash -ceq $hashA -and (Get-FileHash -LiteralPath (Join-Path $b 'sample.skye')).Hash -ceq $hashB) 'Modal operations preserve sources'
    }finally{
        if($worker -and -not $worker.completed){
            Stop-BcComparisonWorker $worker
            [void]$worker.async.AsyncWaitHandle.WaitOne()
            try{[void](Complete-BcComparisonWorker $worker)}catch{}
        }
        Close-BcCurrentComparisonController $controller
    }
    Assert-True (@(Get-ChildItem -LiteralPath $workspace -Force).Count -eq 0) 'Modal comparison backing disposed'
    Write-Host 'PASS actual WPF modal comparison, export, initialization failure and cleanup'
    $session=New-BcComparisonSession -A $a -B $b
    Assert-True ($session.status -ceq 'ObservedStable') 'WPF fixture stable'
    $capturedCopies=[Collections.Generic.List[string]]::new()
    $clipboardProbe=@{blocked=1;attempts=0}
    $logDirectory=Join-Path $root 'session logs'
    [void][IO.Directory]::CreateDirectory($logDirectory)
    Show-BcComparisonViewer $session -EngineeringClipboard {
        param($value)
        $clipboardProbe.attempts++
        if($clipboardProbe.blocked){
            $clipboardProbe.blocked--
            throw [Runtime.InteropServices.COMException]::new('Synthetic clipboard contention',-2147221040)
        }
        $capturedCopies.Add($value)
    } -EngineeringExportSelection {param($scope) @{Directory=$logDirectory}} -EngineeringInteractionTest {
        param($window,$controls)
        Assert-True ($controls.Category.SelectedItem.Key -ceq 'ExceptEqual' -and $controls.Category.SelectedItem.Label -ceq 'Todas as divergências e pendências' -and $controls.Files.Items.Count -eq 1) 'Default ExceptEqual applied before initial display'
        Assert-True ($controls.Category.Items[1].Key -ceq 'Different' -and $controls.Category.Items[1].Label -ceq 'Arquivos diferentes') 'Translated filter label retains contract key'
        Assert-True ($controls.ContentKind.Items[5].Key -ceq 'DeclaredText' -and $controls.ContentKind.Items[5].Label -ceq 'Texto') 'Content filter label retains key'
        $controls.Category.SelectedIndex=2
        $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.Files.Items.Count -eq 0) 'Equal filter uses key, not translated value'
        $controls.Category.SelectedIndex=1
        $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.Files.Items.Count -eq 1 -and $controls.Files.Items[0].Category -ceq 'Different' -and $controls.Files.Items[0].CategoryLabel -ceq 'Arquivos diferentes') 'Localized row retains official category'
        Assert-True ($controls.Files.Items[0].ContentKindLabel -ceq 'Texto' -and $controls.Summary.Text.Contains('Arquivos diferentes: 1') -and $controls.PageInfo.Text -ceq '1-1 de 1') 'Localized summary and page range'
        $totals=$window.FindName('SessionTotals')
        Assert-True ($totals.Items.Count -eq 1 -and $totals.Items[0].CountText -ceq '1' -and $totals.Items[0].Label -ceq 'Arquivos diferentes' -and $window.FindName('FilesHeading').Text -ceq 'Arquivos (1)') 'Session cards use actual counts and list count uses applied filter'
        $pathColumn=$controls.Files.Columns[0]
        $pathWidth=$pathColumn.Width
        $pathColumn.DisplayIndex=3
        $pathColumn.Width=[Windows.Controls.DataGridLength]::new(250)
        $zipColumn=@($controls.Files.Columns | Where-Object Header -ceq 'ZIP')[0]
        $zipColumn.Visibility='Collapsed'
        $controls.ColumnChooser.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $columnsMenu=$controls.ColumnChooser.ContextMenu
        $corrColumn=@($controls.Files.Columns|Where-Object Header -ceq 'Corr.')[0]
        $corrOption=@($columnsMenu.Items|Where-Object Header -ceq 'Corr.')[0]
        Assert-True ($corrColumn.Visibility -eq 'Collapsed' -and $corrOption.IsCheckable -and -not $corrOption.IsChecked) 'Corr. is optional and initially hidden'
        $corrOption.IsChecked=$true
        $corrOption.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
        Assert-True ($corrColumn.Visibility -eq 'Visible') 'Corr. can be shown from the column chooser'
        $restore=@($columnsMenu.Items|Where-Object Header -ceq 'Restaurar padrão visual')[0]
        $restore.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
        $columnsMenu.IsOpen=$false
        for($index=0;$index -lt $controls.Files.Columns.Count;$index++){
            Assert-True ($controls.Files.Columns[$index].DisplayIndex -eq $index) 'Visual reset restores valid declarative column order'
        }
        Assert-True ($pathColumn.Width.Equals($pathWidth) -and $zipColumn.Visibility -eq 'Visible' -and $corrColumn.Visibility -eq 'Collapsed' -and
            $controls.Status.Text.Contains('restaurado')) 'Visual reset restores width and default visibility'
        $window.FindName('ExportSessionLog').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $logs=@(Get-ChildItem -LiteralPath $logDirectory -File)
        Assert-True ($logs.Count -eq 1 -and $controls.Status.Text.Contains($logs[0].FullName) -and [IO.File]::ReadAllText($logs[0].FullName).Contains($session.id)) ('Log click saves technical log in chosen directory: '+$controls.Status.Text)
        $logText=[IO.File]::ReadAllText($logs[0].FullName)
        Assert-True ($logText -match 'Log gerado em: \d{2}/\d{2}/\d{4} \d{2}:\d{2}:\d{2}\.\d{3} UTC-03:00' -and
            $logText.Contains('Início: '+(Format-BcPresentationTimestamp $session.initial.startedUtc -Milliseconds)) -and
            $logText.Contains('Conclusão: '+(Format-BcPresentationTimestamp $session.final.finishedUtc -Milliseconds))) 'Log uses São Paulo for generation and session timestamps'
        $sessionTimes=$window.FindName('SessionTimes').Text
        Assert-True ($sessionTimes.Contains((Format-BcPresentationTimestamp $session.initial.startedUtc)) -and
            $sessionTimes.Contains((Format-BcPresentationTimestamp $session.final.finishedUtc))) 'Viewer session timestamps use São Paulo'
        $controls.FolderMode.IsChecked=$true
        $controls.FolderMode.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $controls.SearchField.SelectedIndex=1;$controls.SearchMode.SelectedIndex=1;$controls.Query.Text='sample.skye'
        $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.Query.IsEnabled -and $controls.Category.IsEnabled -and $controls.Files.Items.Count -eq 1) 'Exact file-name query works together with folder and category'
        $controls.Query.Text='sample'
        $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.Files.Items.Count -eq 0) 'Exact query rejects substring'
        $controls.SearchMode.SelectedIndex=0
        Assert-True ($controls.Files.Items.Count -eq 1) 'Automatic contains search'
        $controls.ClearFilters.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.Files.Items.Count -eq 1 -and -not $controls.Query.Text) 'Clear filters preserves current directory'
        $controls.FolderMode.IsChecked=$false
        $controls.FolderMode.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $controls.Files.SelectedIndex=0
        Assert-True ($controls.Selected.Text -ceq 'sample.skye' -and $controls.Sections.Items.Count -eq 1) "Selection event: $($controls.Status.Text)"
        Assert-True (@($controls.Split.ItemsSource|Where-Object {$_.kind -ceq 'Context'}).Count -eq 2) 'Default folded equal context'
        $aligned=@($controls.Split.ItemsSource|Where-Object {$_.kind -ceq 'Aligned'})
        Assert-True ($aligned.Count -eq 1 -and $aligned[0].textA -ceq 'before' -and $aligned[0].textB -ceq 'after') 'Native split official aligned pair'
        Assert-True (-not $controls.Split.CanUserReorderColumns) 'Split columns fixed to preserve side identity'
        $metadataA=$window.FindName('SideMetadataA')
        $metadataB=$window.FindName('SideMetadataB')
        $textA=[Windows.Documents.TextRange]::new($metadataA.Document.ContentStart,$metadataA.Document.ContentEnd).Text
        $textB=[Windows.Documents.TextRange]::new($metadataB.Document.ContentStart,$metadataB.Document.ContentEnd).Text
        Assert-True ($textA.Contains('Pasta: ') -and $textB.Contains('Pasta: ') -and $textB.Contains('SHA-256:') -and
            -not $textA.Contains('sample.skye') -and -not $textB.Contains('sample.skye')) 'Bilateral fields display folders and hashes without repeating filenames'
        Assert-True ($textA.Contains('Modificado em: 22/12/2026 07:28:32 UTC-03:00')) 'Metadata file timestamp uses São Paulo'
        $themeClick=[Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent)
        $preserved=$controls.Files.SelectedItem
        $controls.ThemeToggle.RaiseEvent($themeClick)
        Assert-True ($window.Tag -ceq 'Dark' -and [object]::ReferenceEquals($preserved,$controls.Files.SelectedItem)) 'Theme keeps the selected file'
        $controls.ThemeToggle.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $header=$window.FindName('Header')
        Assert-True ($header -is [Windows.Controls.StackPanel]) 'Normal session controls have no clipping scroll container'
        $controls.ShowAdvanced.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.AdvancedPanel.Visibility -eq 'Visible') 'Advanced filters are visible on request'
        $controls.ShowExports.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.ExportPanel.Visibility -eq 'Visible' -and $controls.AdvancedPanel.Visibility -eq 'Collapsed' -and $window.FindName('ExportPopup').PlacementTarget -eq $controls.ShowExports) 'Export panel follows its trigger and replaces advanced filters'
        $window.FindName('ToggleSessionDetails').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($window.FindName('SessionDetailsPopup').PlacementTarget -eq $window.FindName('ToggleSessionDetails')) 'Session details follow the header trigger'
        $window.FindName('CopySessionDetails').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($capturedCopies[0] -ceq $controls.Roots.Text -and $clipboardProbe.attempts -eq 2) 'Session details copy selectable captured information'
        $fullA=Resolve-BcCopyAbsolutePath ([string]$session.initial.rootA) 'sample.skye'
        $fullB=Resolve-BcCopyAbsolutePath ([string]$session.initial.rootB) 'sample.skye'
        Assert-True ($metadataA.ToolTip -ceq (Split-Path -Parent $fullA) -and $metadataB.ToolTip -ceq (Split-Path -Parent $fullB)) 'Metadata tooltips show the complete containing folders'
        $metadataMenu=$metadataA.ContextMenu
        Assert-True ($metadataMenu.Items.Count -eq 5 -and $metadataMenu.Items[0].Header -ceq 'Copiar caminho completo') 'Metadata contextual copy offers physical path operations'
        $metadataMenu.PlacementTarget=$metadataA
        $metadataMenu.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.ContextMenu]::OpenedEvent))
        Assert-True ($metadataMenu.Items[0].IsEnabled -and $metadataMenu.Items[0].Tag -ceq $fullA -and $metadataMenu.Items[4].Tag.Contains('A: '+$fullA) -and $metadataMenu.Items[4].Tag.Contains('B: '+$fullB)) 'Metadata menu resolves clicked side and both complete paths'
        $copyCount=$capturedCopies.Count
        $metadataMenu.Items[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
        Assert-True ($capturedCopies.Count -eq $copyCount+1 -and $capturedCopies[$copyCount] -ceq $fullA) 'Metadata contextual copy preserves complete path literal'
        Assert-True ($metadataMenu.Items[1].Tag -ceq (Split-Path -Parent $fullA) -and $metadataMenu.Items[2].Tag -ceq 'sample.skye' -and $metadataMenu.Items[3].Tag -ceq 'sample.skye') 'Metadata menu exposes directory, relative path and filename'
        $copyCount=$capturedCopies.Count
        $metadataMenu.Items[4].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
        Assert-True ($capturedCopies.Count -eq $copyCount+1 -and $capturedCopies[$copyCount] -ceq ('A: '+$fullA+[Environment]::NewLine+'B: '+$fullB)) 'Metadata copies both sides with explicit labels'
        $capturedCopies.RemoveRange(1,2)
        Assert-True ($controls.ExportPanel.Visibility -eq 'Collapsed' -and $controls.AdvancedPanel.Visibility -eq 'Collapsed') 'Opening session details leaves both optional panels closed'
        $window.FindName('SessionDetails').IsExpanded=$false
        if($env:BC_VIEWER_CAPTURE_DIRECTORY){
            [void][IO.Directory]::CreateDirectory($env:BC_VIEWER_CAPTURE_DIRECTORY)
            [IO.File]::WriteAllText((Join-Path $env:BC_VIEWER_CAPTURE_DIRECTORY 'desempenho-volumetria.txt'),(New-BcPerformanceReport $session),[Text.UTF8Encoding]::new($false))
            $captures=@(
                @{name='claro-1366';width=1366;height=768;scale=1.0;dark=$false},
                @{name='escuro-1366';width=1366;height=768;scale=1.25;dark=$true},
                @{name='claro-1920';width=1920;height=1080;scale=1.25;dark=$false},
                @{name='escuro-2560';width=2560;height=1440;scale=1.5;dark=$true},
                @{name='claro-1366-150';width=1366;height=768;scale=1.5;dark=$false}
            )
            foreach($capture in $captures){
                Set-BcViewerTheme $window $capture.dark
                Save-BcViewerRender $window $capture.name $capture.width $capture.height $capture.scale
                Assert-BcRenderedBoundary $window $controls.Split 3
                Assert-True ($controls.Split.ActualHeight -gt 0 -and $controls.Files.ActualWidth -gt 0) "Visible evidence and file list: $($capture.name), window=$($window.Content.ActualHeight), work=$($window.FindName('WorkSurface').ActualHeight), panels=$($window.FindName('ResultsPanels').ActualHeight), tab=$($controls.EvidenceTabs.ActualHeight), toolbar=$($controls.DiffToolbar.ActualHeight), files=$($controls.Files.ActualWidth), diff=$($controls.Split.ActualHeight)"
            }
            Set-BcViewerTheme $window $false
            $window.FindName('SideMetadata').IsExpanded=$true
            Save-BcViewerRender $window 'claro-metadados' 1920 1080 1.0
            $window.FindName('SideMetadata').IsExpanded=$false
            $controls.ShowAdvanced.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Set-BcViewerTheme $window $true
            Save-BcViewerRender $window 'escuro-filtros' 1366 768 1.5
            Save-BcViewerRender ([pscustomobject]@{Content=$controls.AdvancedPanel}) 'escuro-filtros-painel' 900 260 1.5
            Assert-True ($window.FindName('Header').ActualHeight -gt 0 -and $controls.Split.ActualHeight -gt 0 -and $window.FindName('AdvancedPopup').PlacementTarget -eq $controls.ShowAdvanced) "Advanced panel remains reachable at effective 150% scale: header=$($window.FindName('Header').ActualHeight), filters=$($controls.AdvancedPanel.ActualHeight), diff=$($controls.Split.ActualHeight)"
            $controls.ShowAdvanced.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Set-BcViewerTheme $window $false
        }
        $selected=$controls.Files.SelectedItem;$source=$controls.Split.ItemsSource;$section=$controls.Sections.SelectedItem
        $controls.ToggleSidebar.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.NavigationPanel.Visibility -eq 'Collapsed' -and $controls.FileColumn.Width.Value -eq 0 -and $controls.GlobalFilters.Visibility -eq 'Visible') 'Compact layout collapses only file navigation'
        $controls.ToggleFocus.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.GlobalFilters.Visibility -eq 'Collapsed' -and $controls.HeaderDetails.Visibility -eq 'Collapsed') 'Focus removes global controls'
        $controls.ToggleFocus.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.NavigationPanel.Visibility -eq 'Collapsed' -and $controls.GlobalFilters.Visibility -eq 'Visible') 'Focus restores prior compact state'
        $controls.ToggleSidebar.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.NavigationPanel.Visibility -eq 'Visible' -and $controls.FileColumn.MinWidth -eq 200 -and [object]::ReferenceEquals($source,$controls.Split.ItemsSource) -and [object]::ReferenceEquals($selected,$controls.Files.SelectedItem) -and [object]::ReferenceEquals($section,$controls.Sections.SelectedItem)) 'Restore preserves selected file, section and evidence page'
        Assert-True ($controls.WrapLines.IsChecked -and $controls.Split.Tag -ceq 'Wrap') 'Wrap is enabled by default'
        $controls.WrapLines.IsChecked=$true;$controls.WrapLines.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.Split.Tag -ceq 'Wrap' -and $controls.Split.Columns[1].Width.IsStar -and [object]::ReferenceEquals($source,$controls.Split.ItemsSource)) 'Visual wrapping does not reproject evidence'
        $controls.WrapLines.IsChecked=$false;$controls.WrapLines.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $horizontalA=$window.FindName('SplitScrollA')
        $horizontalB=$window.FindName('SplitScrollB')
        Assert-True ($controls.Split.Columns[1].Width.IsStar -and $controls.Split.Tag -ceq 'Scroll' -and $horizontalA.Visibility -eq 'Visible') 'Independent horizontal scrolling retains bounded split columns'
        $horizontalA.Maximum=100;$horizontalB.Maximum=200
        $horizontalA.Value=25
        Assert-True ($horizontalB.Value -eq 0) 'Side B remains unchanged while synchronization is off'
        $window.FindName('SyncSplitScroll').IsChecked=$true
        $horizontalA.Value=50
        Assert-True ($horizontalB.Value -eq 100) 'A to B proportional alignment'
        $horizontalB.Value=150
        Assert-True ($horizontalA.Value -eq 75) 'B to A proportional alignment'
        $window.FindName('SyncSplitScroll').IsChecked=$false
        $controls.ZoomIn.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.Split.FontSize -eq 14 -and $controls.WorkbookRows.FontSize -eq 14 -and $controls.ConfirmedMatches.FontSize -eq 14) 'Evidence zoom applies across tabs'
        $controls.ZoomReset.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.Split.FontSize -eq 13 -and $controls.ZoomReset.Content -ceq '100%') 'Zoom reset'
        $controls.ChangeNext.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.Split.CurrentCell.IsValid -and $controls.Split.CurrentCell.Item.kind -ceq 'Aligned') "Split change navigation: $($controls.Status.Text)"
        $controls.FoldContext.IsChecked=$false
        $controls.FoldContext.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $copyRows=@($controls.Split.Items|Where-Object {$null -ne $_.lineA} | Select-Object -First 2)
        Assert-True ($copyRows.Count -eq 2) 'Representative split copy rows are available'
        # On the unshown test window, initialize the distinct WPF column slots
        # before populating SelectedCells programmatically.
        for($columnIndex=0;$columnIndex -lt $controls.Split.Columns.Count;$columnIndex++){
            $controls.Split.Columns[$columnIndex].DisplayIndex=$columnIndex
        }
        $controls.Split.SelectedCells.Clear()
        $controls.Split.SelectedCells.Add([Windows.Controls.DataGridCellInfo]::new($copyRows[1],$controls.Split.Columns[1]))
        $controls.Split.SelectedCells.Add([Windows.Controls.DataGridCellInfo]::new($copyRows[0],$controls.Split.Columns[1]))
        $controls.Split.SelectedCells.Add([Windows.Controls.DataGridCellInfo]::new($copyRows[0],$controls.Split.Columns[2]))
        $controls.CopyLine.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $literalA=(Get-BcSplitCapturedLineForCopy $copyRows[0] -Side A)+(Get-BcSplitCapturedLineForCopy $copyRows[1] -Side A)
        Assert-True ($capturedCopies.Count -eq 2 -and $capturedCopies[1] -ceq $literalA) ('Split copies each row once, in display order: '+$controls.Status.Text)
        $controls.Split.SelectedCells.Add([Windows.Controls.DataGridCellInfo]::new($copyRows[0],$controls.Split.Columns[4]))
        $controls.CopyLine.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($capturedCopies.Count -eq 2 -and $controls.Status.Text.Contains('único lado')) 'Mixed A/B selection is rejected without changing clipboard'
        $copyRowsB=@($controls.Split.Items | Where-Object {$null -ne $_.lineB} | Select-Object -First 2)
        $controls.Split.SelectedCells.Clear()
        foreach($row in $copyRowsB){$controls.Split.SelectedCells.Add([Windows.Controls.DataGridCellInfo]::new($row,$controls.Split.Columns[4]))}
        $controls.CopyLine.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $literalB=($copyRowsB|ForEach-Object {Get-BcSplitCapturedLineForCopy $_ -Side B}) -join ''
        Assert-True ($capturedCopies.Count -eq 3 -and $capturedCopies[2] -ceq $literalB -and $controls.CopyLine.Content.Contains('B')) 'Multiple captured lines from B retain the displayed order and side'
        $controls.FoldContext.IsChecked=$true
        $controls.FoldContext.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $controls.Mode.SelectedIndex=1
        Assert-True ($controls.Unified.Visibility -eq [Windows.Visibility]::Visible -and $controls.Split.Visibility -eq [Windows.Visibility]::Collapsed) 'Mode event'
        $controls.DiffQuery.Text='common-1'
        $controls.DiffFind.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True (-not $controls.FoldContext.IsChecked -and $controls.Unified.SelectedItem.original -ceq ('common-1'+[char]10)) "Search reveals hidden context: $($controls.Status.Text)"
        $controls.ChangeNext.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True ($controls.Unified.SelectedItem.original -ceq ('before'+[char]10)) 'Change navigation from search hit'
        Assert-True ((Get-BcCapturedLineForCopy $controls.Unified.SelectedItem) -ceq ('before'+[char]10)) 'Clipboard projection preserves terminator (no clipboard access)'
        $unifiedCopyRows=@($controls.Unified.Items|Where-Object {$null -ne $_.lineB} | Select-Object -First 2)
        $controls.Unified.SelectedItems.Clear()
        foreach($row in $unifiedCopyRows){[void]$controls.Unified.SelectedItems.Add($row)}
        $controls.CopyLine.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $literalUnified=($unifiedCopyRows|ForEach-Object {Get-BcCapturedLineForCopy $_}) -join ''
        Assert-True ($capturedCopies.Count -eq 4 -and $capturedCopies[3] -ceq $literalUnified) ('Unified mode preserves multiline selection: '+$controls.Status.Text)
        $controls.FoldContext.IsChecked=$true
        $controls.FoldContext.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        Assert-True (@($controls.Unified.ItemsSource|Where-Object {$_.kind -ceq 'Context'}).Count -eq 2) 'Refold context event'
        $controls.Files.SelectedIndex=-1;$controls.Files.SelectedIndex=0
        Assert-True ($controls.Mode.SelectedIndex -eq 1 -and $controls.Unified.ItemsSource.Count -gt 0) 'User diff mode survives reselection'
        $human=$window.FindName('HumanReviewFilter')
        $mark=$window.FindName('MarkFileReviewed')
        $reviewClick=[Windows.Controls.Primitives.ButtonBase]::ClickEvent
        $mark.RaiseEvent([Windows.RoutedEventArgs]::new($reviewClick))
        Assert-True ($controls.Files.SelectedItem.HumanReviewLabel -ceq 'Revisado' -and $controls.Files.SelectedItem.ReviewPriority -ceq 'ReviewHigh') 'Human review is independent of automatic priority'
        $human.SelectedValue='Pending'
        Assert-True ($controls.Files.Items.Count -eq 0) ("Reviewed file leaves the pending recorte: items={0}; active={1}; selected={2}; marked={3}; status={4}" -f $controls.Files.Items.Count,$viewerState.appliedFilter.HumanReview,$human.SelectedItem.Key,$viewerState.reviewedFiles.Count,$controls.Status.Text)
        $human.SelectedValue='Reviewed'
        Assert-True ($controls.Files.Items.Count -eq 1 -and $controls.Files.Items[0].HumanReviewLabel -ceq 'Revisado') 'Reviewed filter restores the recorded status'
        $controls.Files.SelectedIndex=0
        $mark.RaiseEvent([Windows.RoutedEventArgs]::new($reviewClick))
        Assert-True ($controls.Files.Items.Count -eq 0) 'Undo removes the reviewed row'
        $human.SelectedValue='Pending'
        Assert-True ($controls.Files.Items.Count -eq 1) 'Undone review returns to pending'
        $human.SelectedIndex=0
        if($env:GITHUB_ACTIONS -eq 'true'){
            $literal="café 漢字" + [char]9 + "     `r`n`nfinal"
            try{
                [Windows.Clipboard]::SetText($literal,[Windows.TextDataFormat]::UnicodeText)
                Assert-True ([Windows.Clipboard]::GetText([Windows.TextDataFormat]::UnicodeText) -ceq $literal) 'Windows clipboard round trip preserves Unicode, spaces and mixed terminators'
                Write-Host 'PASS native clipboard round trip'
            }catch{
                $cause=$_.Exception
                while($cause.InnerException){$cause=$cause.InnerException}
                if($cause.HResult -ne -2147221040){throw}
                Write-Host 'SKIP native clipboard round trip: Windows clipboard busy'
            }
        }
        $performanceReport=New-BcPerformanceReport $session
        $window.Show()
        $controls.Files.SelectedIndex=0
        $controls.EvidenceTabs.SelectedItem=$controls.DiffTab
        $controls.Mode.SelectedIndex=0
        $controls.WrapLines.IsChecked=$true
        $controls.WrapLines.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $window.UpdateLayout()
        $split=$controls.Split
        $changed=@($split.Items|Where-Object {$_.kind -ceq 'Aligned'})[0]
        $context=@($split.Items|Where-Object {$_.kind -ceq 'Context'})[0]
        Assert-True ($null -ne $changed -and $null -ne $context) 'Split diff has a changed row and folded context'
        $priorCell=[Windows.Controls.DataGridCellInfo]::new($context,$split.Columns[1])
        $split.SelectedCells.Clear()
        $split.SelectedCells.Add($priorCell)
        foreach($side in @('A','B')){
            $column=if($side -eq 'A'){$split.Columns[1]}else{$split.Columns[4]}
            $menu=Open-BcDiffCellMenuFixture $split $changed $column
            Assert-True ($menu.Items.Count -eq 1 -and $menu.Items[0].Header -ceq ('Copiar linha '+$side)) 'Split menu uses the clicked side of the unselected row'
            $copyCount=$capturedCopies.Count
            $menu.Items[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
            Assert-True ($capturedCopies.Count -eq $copyCount+1 -and $capturedCopies[$copyCount] -ceq (Get-BcSplitCapturedLineForCopy $changed -Side $side)) 'Split menu copies the clicked row literally'
            Assert-True ($split.SelectedCells.Count -eq 1 -and $split.SelectedCells.Contains($priorCell)) 'Context copy preserves the prior selection'
            $menu.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.ContextMenu]::ClosedEvent))
            $menu.ClearValue([Windows.Controls.ContextMenu]::PlacementTargetProperty)
        }
        $menu=Open-BcDiffCellMenuFixture $split $context $split.Columns[1]
        Assert-True ($menu.Items.Count -eq 1 -and -not $menu.Items[0].IsEnabled) 'Folded context explains why there is no copy action'
        $menu.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.ContextMenu]::ClosedEvent))
        $menu.ClearValue([Windows.Controls.ContextMenu]::PlacementTargetProperty)
        $controls.Mode.SelectedIndex=1
        $window.UpdateLayout()
        $unified=$controls.Unified
        $target=@($unified.Items|Where-Object {$_.original -ceq ('after'+[char]10)})[0]
        Assert-True ($null -ne $target) 'Unified diff has a captured addition'
        $unified.SelectedItems.Clear()
        $menu=Open-BcDiffCellMenuFixture $unified $target $unified.Columns[2]
        Assert-True ($menu.Items.Count -eq 1 -and $menu.Items[0].Header -ceq 'Copiar linha B') 'Unified menu offers the captured side only'
        $copyCount=$capturedCopies.Count
        $menu.Items[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
        Assert-True ($capturedCopies.Count -eq $copyCount+1 -and $capturedCopies[$copyCount] -ceq $target.original) 'Unified menu copies the literal addition'
        $menu.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.ContextMenu]::ClosedEvent))
        $menu.ClearValue([Windows.Controls.ContextMenu]::PlacementTargetProperty)
        Show-BcPerformanceReportWindow $session $window $performanceReport {param($value) $capturedCopies.Add($value)} {param($scope) @{Directory=$logDirectory}} {
            param($reportWindow)
            $click=[Windows.Controls.Primitives.ButtonBase]::ClickEvent
            $reportWindow.FindName('CopyReport').RaiseEvent([Windows.RoutedEventArgs]::new($click))
            Assert-True ($capturedCopies[$capturedCopies.Count-1] -ceq $performanceReport) 'Performance report copies the full session text'
            $reportWindow.FindName('ExportReport').RaiseEvent([Windows.RoutedEventArgs]::new($click))
            $status=$reportWindow.FindName('ReportStatus').Text
            $reports=@(Get-ChildItem -LiteralPath $logDirectory -File | Where-Object {$status.EndsWith($_.FullName)})
            Assert-True ($reports.Count -eq 1 -and [IO.File]::ReadAllText($reports[0].FullName) -ceq $performanceReport) "Performance report exports exact text: $status"
        }
    }
    # Isolated metadata and actual context-menu actions, without touching
    # the runner clipboard. A right-click target is intentionally not selected.
    $copyA=Join-Path $root 'copy-A';$copyB=Join-Path $root 'copy-B'
    foreach($dir in @($copyA,$copyB)){
        [void][IO.Directory]::CreateDirectory((Join-Path $dir 'nested'))
    }
    [IO.File]::WriteAllBytes((Join-Path $copyA 'nested\pair.bin'),[byte[]]@(1,2,3))
    [IO.File]::WriteAllBytes((Join-Path $copyB 'nested\pair.bin'),[byte[]]@(4,5,6))
    [IO.File]::WriteAllText((Join-Path $copyA 'only-a.txt'),'A')
    [IO.File]::WriteAllBytes((Join-Path $copyB 'only-b.png'),[byte[]]@(7,8,9))
    $copySession=New-BcComparisonSession -A $copyA -B $copyB
    $copied=[Collections.Generic.List[string]]::new()
    try{
        Assert-True ($copySession.status -ceq 'ObservedStable') 'Path-copy fixture stable'
        Show-BcComparisonViewer $copySession -EngineeringClipboard {param($value) $copied.Add($value)} -EngineeringInteractionTest {
            param($window,$controls,$viewerState)
            $menu=$controls.FilePathMenu
            $rowStyleMenu=@($controls.Files.RowStyle.Setters|Where-Object {$_.Property -eq [Windows.FrameworkElement]::ContextMenuProperty})
            Assert-True ($rowStyleMenu.Count -eq 1 -and [object]::ReferenceEquals($rowStyleMenu[0].Value,$menu)) 'File row context menu wired'
            $controls.Files.SelectedItem=@($controls.Files.Items|Where-Object {$_.Path -ceq 'only-a.txt'})[0]
            $selected=$controls.Files.SelectedItem
            $target=[Windows.Controls.DataGridRow]::new()
            $target.DataContext=@($controls.Files.Items|Where-Object {$_.Path -ceq 'nested\pair.bin'})[0]
            Assert-True ($null -ne $target.DataContext) 'Nested pair visible'
            $menu.PlacementTarget=$target
            $menu.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.ContextMenu]::OpenedEvent))
            Assert-True ($menu.Items[0].IsEnabled -and $menu.Items[1].IsEnabled -and $menu.Items[2].IsEnabled -and $menu.Items[4].IsEnabled) 'Paired path actions enabled'
            foreach($index in @(0,1,2,4)){
                $menu.Items[$index].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.MenuItem]::ClickEvent))
            }
            $expectedA=Join-Path $copyA 'nested\pair.bin'
            $expectedB=Join-Path $copyB 'nested\pair.bin'
            Assert-True ($copied.Count -eq 4 -and $copied[0] -ceq $expectedA -and $copied[1] -ceq $expectedB -and $copied[2] -ceq ($expectedA+[Environment]::NewLine+$expectedB) -and $copied[3] -ceq 'nested\pair.bin') 'Exact absolute A/B, both and relative clipboard payloads'
            Assert-True ([object]::ReferenceEquals($controls.Files.SelectedItem,$selected)) 'Context menu does not force detail selection'
            $target.DataContext=$selected
            $menu.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.ContextMenu]::OpenedEvent))
            Assert-True ($menu.Items[0].IsEnabled -and -not $menu.Items[1].IsEnabled -and -not $menu.Items[2].IsEnabled -and $null -eq $menu.Items[1].Tag) 'Only A cannot copy nonexistent B'
            $target.DataContext=@($controls.Files.Items|Where-Object {$_.Path -ceq 'only-b.png'})[0]
            $menu.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.ContextMenu]::OpenedEvent))
            Assert-True (-not $menu.Items[0].IsEnabled -and $menu.Items[1].IsEnabled -and -not $menu.Items[2].IsEnabled -and $menu.Items[1].Tag -ceq (Join-Path $copyB 'only-b.png')) 'Only B binary image path without decoding'
            $target.DataContext=$null
            $menu.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.ContextMenu]::OpenedEvent))
            Assert-True (-not $menu.Items[0].IsEnabled -and -not $menu.Items[1].IsEnabled -and -not $menu.Items[4].IsEnabled) 'No stale clipboard target'
            $metadataB=$window.FindName('SideMetadataB')
            $absentText=[Windows.Documents.TextRange]::new($metadataB.Document.ContentStart,$metadataB.Document.ContentEnd).Text
            Assert-True ($absentText.Contains('Arquivo inexistente neste lado.') -and -not $metadataB.Tag.full) 'Metadata for an absent side has no folder or file path'
            $controls.Files.SelectedItem=@($controls.Files.Items|Where-Object Path -ceq 'nested\pair.bin')[0]
            $metadataA=$window.FindName('SideMetadataA')
            $nestedText=[Windows.Documents.TextRange]::new($metadataA.Document.ContentStart,$metadataA.Document.ContentEnd).Text
            Assert-True ($nestedText -match 'Pasta: .*nested\r?\n' -and -not $nestedText.Contains('pair.bin') -and
                $metadataA.ToolTip -ceq (Join-Path $copyA 'nested') -and $metadataB.ToolTip -ceq (Join-Path $copyB 'nested') -and
                $metadataA.Tag.full -ceq $expectedA -and $metadataB.Tag.full -ceq $expectedB) 'Nested binary item shows containing folders and retains full contextual copy paths'
        }
    }finally{if($copySession.store){$copySession.store.Dispose()}}
    [IO.File]::WriteAllText((Join-Path $a 'invalid.skye'),'valid')
    [IO.File]::WriteAllBytes((Join-Path $b 'invalid.skye'),[byte[]]@(255))
    $diagnostic=New-BcComparisonSession -A $a -B $b -RetainDiagnosticPartial
    try{
        Assert-True ($diagnostic.status -ceq 'Partial' -and $diagnostic.diagnosticOnly) 'Diagnostic fixture'
        Show-BcComparisonViewer $diagnostic -EngineeringInteractionTest {
            param($window,$controls)
            Assert-True (-not $controls.Export.IsEnabled -and -not $controls.CopyLine.IsEnabled -and $controls.SessionNotice.Text.Contains('PARCIAL')) 'Diagnostic warning and action restrictions'
            Assert-True ($controls.IncompleteDiagnostics.IsEnabled) 'Incomplete summary enabled for retained partial session'
            $null=Show-BcIncompleteDiagnostics $diagnostic $null -EngineeringInteractionTest {
                param($dialog,$dc,$summary)
                Assert-True ($summary.UniqueFiles -eq 1 -and $summary.Occurrences -eq 1 -and $dc.Causes.Items.Count -eq 1 -and $dc.Paths.Items.Count -eq 1) 'Diagnostic modal counts and cause filter'
                Assert-True ($dc.ExportDiagnostic.IsEnabled) 'Explicit technical log action available'
                Set-BcViewerTheme $dialog $true
                Save-BcViewerRender $dialog 'escuro-diagnostico' 1366 768 1.0
                Assert-True ($dc.Paths.Items[0].Path -ceq 'invalid.skye' -and $dc.Causes.Items[0].Cause -cin @('Unclassified','TextEncoding')) 'Non-budget cause does not suggest increasing limits'
                $dc.Paths.SelectedIndex=0
                Assert-True ($dc.Locate.IsEnabled) 'Locate affected file available'
            }
            $controls.IncompleteOnly.IsChecked=$true
            $controls.IncompleteOnly.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($controls.Files.Items.Count -eq 1 -and $controls.Files.Items[0].Incomplete) 'Diagnostic filter event'
        }
    }finally{if($diagnostic.store){$diagnostic.store.Dispose()}}
    # Same external length, distinct ZIP timestamps, identical internal bytes.
    foreach($side in @('A','B')){
        $dir=if($side -ceq 'A'){$a}else{$b}
        $day=if($side -ceq 'A'){1}else{2}
        $stream=[IO.File]::Open((Join-Path $dir 'packaging.zip'),[IO.FileMode]::CreateNew)
        $zip=$null
        try{
            $zip=[IO.Compression.ZipArchive]::new($stream,[IO.Compression.ZipArchiveMode]::Create,$false)
            $entry=$zip.CreateEntry('same.txt');$entry.LastWriteTime=[DateTimeOffset]::new(2024,1,$day,0,0,0,[TimeSpan]::Zero)
            $data=$entry.Open();try{$data.WriteByte(65)}finally{$data.Dispose()}
            for($i=0;$i -lt 100;$i++){
                $extra=$zip.CreateEntry(('member-{0:D3}.txt' -f $i));$extra.LastWriteTime=[DateTimeOffset]::new(2024,1,$day,0,0,0,[TimeSpan]::Zero)
                $data=$extra.Open();try{$data.WriteByte(65)}finally{$data.Dispose()}
            }
            $entry=$zip.CreateEntry('Definition_Uuid.xml');$entry.LastWriteTime=[DateTimeOffset]::new(2024,1,$day,0,0,0,[TimeSpan]::Zero)
            $xml=[Text.Encoding]::UTF8.GetBytes('<Product name="Fixture" modelType="api"><UUID>literal</UUID><TargetUUID>literal</TargetUUID><TargetUUID>external</TargetUUID></Product>')
            $data=$entry.Open();try{$data.Write($xml,0,$xml.Length)}finally{$data.Dispose()}
        }finally{if($zip){$zip.Dispose()}else{$stream.Dispose()}}
        [IO.File]::Delete((Join-Path $dir 'invalid.skye'))
    }
    $zipSession=New-BcComparisonSession -A $a -B $b
    try{
        Assert-True ($zipSession.status -ceq 'ObservedStable') 'ZIP presentation fixture stable'
        Show-BcComparisonViewer $zipSession -EngineeringInteractionTest {
            param($window,$controls,$viewerState)
            $controls.Category.SelectedIndex=1
            $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $controls.ReviewFilter.SelectedValue='NoReviewTrigger'
            Assert-True ($controls.Files.Items.Count -eq 1 -and $controls.Files.Items[0].Path -ceq 'packaging.zip' -and $viewerState.appliedFilter.ReviewPriority -ceq 'NoReviewTrigger') 'Review selector applies global filter'
            $controls.ReviewFilter.SelectedValue='ReviewHigh'
            Assert-True ($controls.Files.Items.Count -eq 1 -and $controls.Files.Items[0].ReviewPriority -ceq 'ReviewHigh') 'High review selector includes standalone text'
            $controls.ReviewFilter.SelectedIndex=0
            $row=@($controls.Files.Items|Where-Object {$_.Path -ceq 'packaging.zip'})[0]
            Assert-True ($row.SizeA -eq $row.SizeB -and $row.Category -ceq 'Different' -and $row.PackageCondition -ceq 'PackagingOnly') 'Binary difference and packaging distinction'
            Assert-True ($row.DefinitionReview -ceq 'NoReviewTrigger' -and $row.ReviewPriorityLabel -ceq 'Sem prioridade de revisão' -and @($controls.Files.Columns|Where-Object {$_.Header -ceq 'Prioridade de revisão'}).Count -eq 1) 'Review classification travels through session index to the viewer'
            $controls.Files.SelectedItem=$row
            Assert-True ($controls.Overview.Text.Contains('Revisão da Definition: Sem prioridade de revisão')) 'Review detail visible'
            Assert-True ($controls.EvidenceTabs.SelectedItem -eq $controls.OverviewTab -and $controls.NoDiff.Text.Contains('Somente empacotamento') -and $controls.Overview.Text.Contains('Entradas internas - Diferente: 0')) 'No blank diff; summary explains verified member equality'
            if($env:BC_VIEWER_CAPTURE_DIRECTORY){
                $controls.EvidenceTabs.SelectedItem=$controls.DiffTab
                Save-BcViewerRender $window 'zip-aviso-sem-diff' 1366 768 1.25
                $noticeBottom=$controls.NoDiff.TranslatePoint([Windows.Point]::new(0,$controls.NoDiff.ActualHeight),$window.Content).Y
                $gridTop=$controls.Split.TranslatePoint([Windows.Point]::new(0,0),$window.Content).Y
                Assert-True ($controls.NoDiff.ActualHeight -gt 0 -and $noticeBottom -le $gridTop) 'The no-diff notice is above the grid headers'
                $controls.EvidenceTabs.SelectedItem=$controls.OverviewTab
            }
            Assert-True (-not $viewerState.uuidLoaded -and -not $viewerState.rawLoaded -and -not $viewerState.structureLoaded) 'Hidden technical tabs are not eagerly materialized'
            $window.FindName('OpenSelectedZip').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($controls.EvidenceTabs.SelectedItem -eq $controls.MembersTab -and $viewerState.memberEntries.Count -eq 102) 'Direct ZIP action uses already-observed members'
            $controls.EvidenceTabs.SelectedItem=$controls.UuidTab
            Assert-True ($viewerState.uuidLoaded -and $controls.UuidTab.Visibility -eq [Windows.Visibility]::Visible -and $controls.UuidRows.Items.Count -eq 6 -and -not $controls.OpenExport.IsEnabled) 'UUID grid and voluntary export-folder action'
            Set-BcViewerTheme $window $true
            $tabRoot=$controls.UuidInfo
            $expected=$window.Resources['BcSecondary'].Color
            Assert-True ($tabRoot.Foreground.Color -eq $expected -and $controls.RawInfo.Foreground.Color -eq $expected -and $controls.MemberInfo.Foreground.Color -eq $expected -and $controls.WorkbookInfo.Foreground.Color -eq $expected) 'Dark theme keeps evidence status text in UUID, JSON, ZIP and workbooks legible'
            Save-BcViewerRender $window 'escuro-uuid' 1600 900 1.0
            $controls.EvidenceTabs.SelectedItem=$controls.MembersTab
            Save-BcViewerRender $window 'escuro-membros-zip' 1600 900 1.0
            $controls.EvidenceTabs.SelectedItem=$controls.UuidTab
            Set-BcViewerTheme $window $false
            $controls.Files.SelectedIndex=-1
            $window.FindName('FilesPageSize').SelectedItem=25
            Assert-True ($viewerState.limit -eq 25 -and $viewerState.offset -eq 0) 'Page size applies to the preserved filter'
            $window.FindName('FilesPageSize').SelectedItem=100
            $controls.Files.SelectedItem=@($controls.Files.Items | Where-Object Path -ceq 'packaging.zip')[0]

            Assert-True ($controls.Members.Items.Count -eq 100 -and $viewerState.memberTotal -eq 102 -and $controls.MemberNext.IsEnabled) 'ZIP members bounded first page'
            $memberRow=$controls.Members.Items[0]
            $controls.Files.SelectedItem=@($controls.Files.Items|Where-Object {$_.Path -ceq 'packaging.zip'})[0]
            $controls.Members.SelectedItem=$memberRow
            $memberContainer=[Windows.Controls.DataGridRow]::new();$memberContainer.DataContext=$memberRow
            Assert-True ($null -ne $controls.Members.ContextMenu) 'ZIP member exposes contextual location actions'
            $memberMenu=$controls.Members.ContextMenu;$memberMenu.PlacementTarget=$memberContainer
            $memberMenu.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.ContextMenu]::OpenedEvent))
            $zipPhysicalA=Resolve-BcCopyAbsolutePath ([string]$zipSession.initial.rootA) 'packaging.zip'
            $zipOptions=Get-BcFilePathCopyOptions $zipSession $controls.Files.SelectedItem
            Assert-True ($zipOptions.A -ceq $zipPhysicalA -and [string]$memberRow.path -ceq 'Definition_Uuid.xml') 'ZIP member and physical archive locations remain distinct'
            $controls.MemberQuery.Text='pending-no-match'
            $controls.MemberNext.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($controls.Members.Items.Count -eq 2 -and $viewerState.memberOffset -eq 100 -and -not $viewerState.memberQuery) 'ZIP next page preserves applied filter'
            $controls.EvidenceTabs.SelectedItem=$controls.MembersTab
            $controls.Members.SelectedIndex=-1
            $controls.MemberNextItem.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($controls.Members.SelectedIndex -eq 0 -and $controls.MemberContext.Text.Contains($controls.Members.SelectedItem.path)) 'ZIP member navigation and context'
            $controls.MemberNextItem.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($controls.Members.SelectedIndex -eq 1 -and $controls.MemberPreviousItem.IsEnabled -and -not $controls.MemberNextItem.IsEnabled -and $viewerState.memberOffset -eq 100) 'ZIP member navigation stays on current page'
            $controls.MemberPreviousItem.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($controls.Members.SelectedIndex -eq 0 -and $controls.EvidenceFontPanel.Visibility -eq 'Visible') 'ZIP previous member and shared zoom'

            $controls.MemberApply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($controls.Members.Items.Count -eq 0) 'ZIP no stale members'
            $controls.MemberQuery.Text='member-099'
            $controls.MemberApply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($controls.Members.Items.Count -eq 1 -and $controls.Members.Items[0].path -ceq 'member-099.txt') 'ZIP path query'
            $controls.MemberCondition.SelectedValue='ExceptEqual'
            Assert-True ($controls.Members.Items.Count -eq 0) 'ZIP combined condition filter'
            $controls.UuidSide.SelectedValue='B';$controls.UuidResolution.SelectedValue='Missing';$controls.UuidQuery.Text='external'
            $controls.UuidApply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($controls.UuidRows.Items.Count -eq 1 -and $controls.UuidRows.Items[0].side -ceq 'B' -and $controls.UuidRows.Items[0].value -ceq 'external') 'UUID filter event uses captured literal evidence'
            Assert-True ($controls.UuidRows.Items[0].resolutionLabel -ceq 'Não localizada' -and -not $controls.UuidRows.AutoGenerateColumns) 'UUID labels localized without changing literal keys or duplicating columns'
            # Page navigation must use the last applied scope, not a pending query edit.
            $viewerState.limit=1
            $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($viewerState.total -eq 2 -and $controls.Next.IsEnabled) 'Two filtered rows span two pages'
            $controls.Query.Text='pending-no-match'
            $controls.Next.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($viewerState.total -eq 2 -and $viewerState.offset -eq 1 -and -not $viewerState.appliedFilter.Query -and $controls.Query.Text -ceq 'pending-no-match' -and $controls.Files.Items.Count -eq 1) 'Next page preserves applied filter snapshot and pending text'
            $controls.Previous.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($viewerState.offset -eq 0 -and $viewerState.total -eq 2 -and -not $viewerState.appliedFilter.Query) 'Previous page preserves applied filter snapshot'
            $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($viewerState.total -eq 0 -and $viewerState.appliedFilter.Query -ceq 'pending-no-match') 'Explicit Apply commits edited query'
            $viewerState.limit=100
            $controls.Query.Text='PACKAGING.ZIP'
            $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($viewerState.total -eq 1) 'Default case-insensitive filename search'
            $controls.CaseSensitive.IsChecked=$true
            $controls.CaseSensitive.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($viewerState.total -eq 0) 'Case-sensitive search rejects different case'
            $controls.Query.Text='packaging.zip'
            $controls.ContentKind.SelectedItem=@($controls.ContentKind.Items|Where-Object {$_.Key -ceq 'Zip'})[0]
            $controls.PackageFilter.SelectedItem=@($controls.PackageFilter.Items|Where-Object {$_.Key -ceq 'PackagingOnly'})[0]
            Assert-True ($viewerState.total -eq 1 -and $viewerState.appliedFilter.PackageCondition -ceq 'PackagingOnly' -and $viewerState.appliedFilter.ContentKind -ceq 'Zip') 'Combined case, query, content and package conditions'
        }
    }finally{if($zipSession.store){$zipSession.store.Dispose()}}
    # Multi-member review and actual TXT worker/modal handler in one fresh session.
    foreach($side in @('A','B')){
        $dir=if($side -ceq 'A'){$a}else{$b}
        $stream=[IO.File]::Open((Join-Path $dir 'review.zip'),[IO.FileMode]::CreateNew)
        $zip=$null
        try{
            $zip=[IO.Compression.ZipArchive]::new($stream,[IO.Compression.ZipArchiveMode]::Create,$false)
            foreach($name in @('one.skye','two.txt','binary.bin')){
                $entry=$zip.CreateEntry($name);$data=$entry.Open()
                try{
                    $bytes=if($name -ceq 'binary.bin'){[byte[]]@(0,255,$(if($side -ceq 'A'){1}else{2}))}else{[Text.Encoding]::UTF8.GetBytes("value=$side")}
                    $data.Write($bytes,0,$bytes.Length)
                }finally{$data.Dispose()}
            }
            if($side -ceq 'A'){$entry=$zip.CreateEntry('exclusive.txt');$data=$entry.Open();try{$data.WriteByte(65)}finally{$data.Dispose()}}
        }finally{if($zip){$zip.Dispose()}else{$stream.Dispose()}}
    }
    $reviewSession=New-BcComparisonSession -A $a -B $b -WorkspaceDirectory $workspace
    try{
        Assert-True ($reviewSession.status -ceq 'ObservedStable') 'Multi-member review fixture stable'
        $exportDir=Join-Path $root 'Review TXT';[void][IO.Directory]::CreateDirectory($exportDir)
        Show-BcComparisonViewer $reviewSession -EngineeringExportSelection {param($scope) @{Directory=$exportDir}} -EngineeringInteractionTest {
            param($window,$controls,$viewerState)
            Assert-True ([object]::ReferenceEquals($viewerState.window,$window)) 'Viewer retains its native window independently of export modal scopes'
            $controls.Query.Text='review.zip'
            $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $controls.Files.SelectedIndex=0
            Assert-True ($viewerState.memberPendingCount -eq 4 -and $viewerState.memberWithoutText -eq 1 -and $viewerState.reviewableCount -eq 3 -and $controls.SectionPosition.Text -ceq '1 de 3') "Review coverage and initial position: $($controls.ReviewInfo.Text) / $($controls.Status.Text)"
            Assert-True ($controls.Sections.SelectedItem.label -ceq 'exclusive.txt — somente A; B inexistente' -and $controls.Sections.SelectedItem.rows.Count -eq 1 -and $controls.Sections.SelectedItem.rows[0].Kind -ceq 'Remove' -and $controls.Sections.SelectedItem.rows[0].Text -ceq 'A' -and $null -eq $controls.Sections.SelectedItem.rows[0].LineB) 'Exclusive ZIP member is a reviewable unilateral section with no invented B line'
            $controls.EvidenceTabs.SelectedItem=$controls.MembersTab
            $controls.Members.SelectedItem=@($controls.Members.Items | Where-Object path -ceq 'exclusive.txt')[0]
            Assert-True ($controls.MembersTab.Header -ceq 'Conteúdo ZIP (4 observados, 4 divergentes)') 'ZIP scope counts preserve confirmed member conditions'
            Assert-True ($controls.MemberOpenDiff.IsEnabled -and $controls.MemberBackPackage.IsEnabled) 'Selected ZIP member has captured diff'
            $click=[Windows.Controls.Primitives.ButtonBase]::ClickEvent
            $controls.MemberOpenDiff.RaiseEvent([Windows.RoutedEventArgs]::new($click))
            Assert-True ($controls.EvidenceTabs.SelectedItem -eq $controls.DiffTab -and $controls.Sections.SelectedItem.memberPath -ceq 'exclusive.txt') 'Open evidence for selected member'
            $controls.EvidenceTabs.SelectedItem=$controls.MembersTab
            $controls.MemberBackPackage.RaiseEvent([Windows.RoutedEventArgs]::new($click))
            Assert-True ($controls.Members.SelectedIndex -eq -1 -and -not $controls.MemberOpenDiff.IsEnabled -and $controls.MemberContext.Text -ceq 'review.zip' -and $viewerState.appliedFilter.Query -ceq 'review.zip') 'Back to package clears member and preserves global search'
            $controls.EvidenceTabs.SelectedItem=$controls.DiffTab
            Assert-True ($viewerState.reviewed.Count -eq 0 -and $controls.SectionNext.IsEnabled) 'Selection is not a review'
            $controls.MarkReviewed.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($viewerState.reviewed.Count -eq 1 -and $controls.Sections.SelectedItem.reviewLabel.StartsWith('[Revisada]') -and $controls.ReviewInfo.Text.Contains('1/3')) 'Explicit mark and count'
            $controls.SectionNext.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($controls.SectionPosition.Text -ceq '2 de 3' -and $controls.SectionPrev.IsEnabled -and $controls.SectionNext.IsEnabled -and $viewerState.reviewed.Count -eq 1) 'Sequential navigation never marks'
            $controls.SectionNext.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($controls.SectionPosition.Text -ceq '3 de 3' -and -not $controls.SectionNext.IsEnabled -and $viewerState.reviewed.Count -eq 1) 'Third section reached without automatic review'
            $controls.SectionPrev.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $controls.Export.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $bundles=@(Get-ChildItem -LiteralPath $exportDir -Filter '*.zip')
            Assert-True ($bundles.Count -eq 1 -and $controls.Status.Text.StartsWith('ZIP exportado:') -and $controls.Export.IsEnabled -and $controls.OpenExport.IsEnabled) "Actual ZIP export action and controls restored: $($controls.Status.Text)"
            $controls.ExportList.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $txt=@(Get-ChildItem -LiteralPath $exportDir -Filter '*.txt')
            Assert-True ($txt.Count -eq 1 -and [IO.File]::ReadAllText($txt[0].FullName).Trim() -ceq 'review.zip' -and $controls.Status.Text.StartsWith('TXT exportado:') -and $controls.GlobalFilters.IsEnabled -and -not $viewerState.exportListBusy) "Actual TXT export and controls restored: $($controls.Status.Text)"
            $controls.ExportCsvFiltered.RaiseEvent([Windows.RoutedEventArgs]::new($click))
            $filteredCsv=@(Get-ChildItem -LiteralPath $exportDir -Filter '*.csv')
            Assert-True ($filteredCsv.Count -eq 1 -and $controls.Status.Text.StartsWith('CSV exportado:')) 'Export filtered CSV from the viewer'
            $csvRows=@(Import-Csv -LiteralPath $filteredCsv[0].FullName -Delimiter ';')
            Assert-True ($csvRows.Count -eq 1 -and $csvRows[0].'Nome do arquivo' -ceq 'review.zip' -and $csvRows[0].Existência -ceq 'Ambos') 'Filtered CSV matches the applied search'
            $controls.ExportCsvAll.RaiseEvent([Windows.RoutedEventArgs]::new($click))
            $allCsv=@(Get-ChildItem -LiteralPath $exportDir -Filter '*.csv'|Where-Object FullName -cne $filteredCsv[0].FullName)
            Assert-True ($allCsv.Count -eq 1 -and $controls.Status.Text.StartsWith('CSV exportado:')) 'Export complete CSV from the viewer'
            Assert-True (@(Import-Csv -LiteralPath $allCsv[0].FullName -Delimiter ';').Count -ge 3) 'Complete CSV ignores the applied search'
            $controls.Category.SelectedIndex=2
            Assert-True ($viewerState.total -eq 0 -and $controls.PageInfo.Text -ceq '0 de 0') 'Change condition immediately after TXT'
            $controls.ClearFilters.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($viewerState.total -eq 3 -and $controls.Files.Items.Count -eq 3) 'Clear filters after TXT'
            $controls.Query.Text='review.zip'
            Assert-True ($controls.FilterInfo.Text.Contains('Pesquisa editada')) 'Pending query is explicit'
            $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $controls.Files.SelectedIndex=0
            Assert-True ($controls.ReviewInfo.Text.Contains('1/3') -and $viewerState.reviewed.Count -eq 1) 'Marks survive filter and reselection'
            $controls.MarkReviewed.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($viewerState.reviewed.Count -eq 0 -and $controls.ReviewInfo.Text.Contains('0/3')) 'Review reversible'
        }
    }finally{if($reviewSession.store){$reviewSession.store.Dispose()}}
    # One page of siblings puts the internal package on the second results page.
    foreach($side in @('A','B')){
        $fixture=Join-Path $root ('nested-'+$side)
        foreach($folder in @('leaf','middle','outer','repo')){
            [void][IO.Directory]::CreateDirectory((Join-Path $fixture $folder))
        }
        [IO.File]::WriteAllText((Join-Path $fixture 'leaf/leaf.txt'),$side)
        [IO.Compression.ZipFile]::CreateFromDirectory((Join-Path $fixture 'leaf'),(Join-Path $fixture 'middle/deep.zip'))
        [IO.Compression.ZipFile]::CreateFromDirectory((Join-Path $fixture 'middle'),(Join-Path $fixture 'outer/box-z.zip'))
        $archive=Join-Path $fixture 'repo/outer.zip'
        [IO.Compression.ZipFile]::CreateFromDirectory((Join-Path $fixture 'outer'),$archive)
        $zip=[IO.Compression.ZipFile]::Open($archive,[IO.Compression.ZipArchiveMode]::Update)
        try{for($i=0;$i -lt 100;$i++){[void]$zip.CreateEntry(('box-{0:D3}.bin' -f $i))}}
        finally{$zip.Dispose()}
    }
    $nestedSession=New-BcComparisonSession -A (Join-Path $root 'nested-A/repo') -B (Join-Path $root 'nested-B/repo')
    try{
        Show-BcComparisonViewer $nestedSession -EngineeringInteractionTest {
            param($window,$controls,$viewerState)
            $click=[Windows.Controls.Primitives.ButtonBase]::ClickEvent
            $controls.Query.Text='outer.zip'
            $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new($click))
            $controls.Files.SelectedIndex=0
            $controls.EvidenceTabs.SelectedItem=$controls.MembersTab
            $controls.MemberQuery.Text='box-'
            $controls.MemberApply.RaiseEvent([Windows.RoutedEventArgs]::new($click))
            $controls.MemberNext.RaiseEvent([Windows.RoutedEventArgs]::new($click))
            $controls.Members.SelectedItem=@($controls.Members.Items|Where-Object path -ceq 'box-z.zip')[0]
            Assert-True ($viewerState.memberOffset -eq 100 -and $controls.MemberOpenPackage.Visibility -eq 'Visible') 'Open observed package on second page'
            $controls.MemberQuery.Text='edited'
            $controls.MemberOpenPackage.RaiseEvent([Windows.RoutedEventArgs]::new($click))
            Assert-True ($controls.Members.Items.Count -eq 1 -and $controls.MemberContext.Text -ceq 'outer.zip > box-z.zip') 'Only direct captured children at first nested level'
            $controls.MemberCondition.SelectedValue='Different'
            $controls.Members.SelectedIndex=0
            $controls.MemberOpenPackage.RaiseEvent([Windows.RoutedEventArgs]::new($click))
            $controls.Members.SelectedIndex=0
            Assert-True ($controls.Members.Items.Count -eq 1 -and $controls.MemberContext.Text.Contains('outer.zip > box-z.zip > deep.zip > leaf.txt') -and $controls.MemberOpenPackage.Visibility -eq 'Collapsed') 'Second nested level and leaf breadcrumb'
            Assert-True ($controls.MemberEvidence.Text.Contains('REPOSITÓRIO A') -and $controls.MemberEvidence.Text.Contains('REPOSITÓRIO B') -and $controls.MemberOpenDiff.IsEnabled) 'Sealed bilateral member evidence'
            $controls.MemberOpenDiff.RaiseEvent([Windows.RoutedEventArgs]::new($click))
            Assert-True ($controls.EvidenceTabs.SelectedItem -eq $controls.DiffTab -and $controls.Sections.SelectedItem.memberPath -ceq 'box-z.zip > deep.zip > leaf.txt') 'Open matching nested diff'
            $controls.EvidenceTabs.SelectedItem=$controls.MembersTab
            $controls.MemberBackPackage.RaiseEvent([Windows.RoutedEventArgs]::new($click))
            Assert-True ($controls.Members.SelectedItem.path -ceq 'box-z.zip > deep.zip' -and $controls.MemberCondition.SelectedValue -ceq 'Different') 'Restore parent condition and selection'
            $controls.MemberBackPackage.RaiseEvent([Windows.RoutedEventArgs]::new($click))
            Assert-True ($viewerState.memberOffset -eq 100 -and $controls.Members.SelectedItem.path -ceq 'box-z.zip' -and $viewerState.memberQuery -ceq 'box-' -and $controls.MemberQuery.Text -ceq 'edited' -and $viewerState.appliedFilter.Query -ceq 'outer.zip') 'Restore root page, applied search, pending edit and external filter'
        }
    }finally{if($nestedSession.store){$nestedSession.store.Dispose()}}
    $imageA=Join-Path $root 'image-A';$imageB=Join-Path $root 'image-B'
    foreach($dir in @($imageA,$imageB)){[void][IO.Directory]::CreateDirectory($dir)}
    $png=[Convert]::FromBase64String('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC')
    [IO.File]::WriteAllBytes((Join-Path $imageA 'a.png'),$png)
    [IO.File]::WriteAllBytes((Join-Path $imageB 'b.png'),$png)
    [IO.File]::WriteAllBytes((Join-Path $imageA 'empty.png'),[byte[]]@())
    $imageSession=New-BcComparisonSession -A $imageA -B $imageB
    try{
        Assert-True ($imageSession.status -ceq 'ObservedStable') 'Unilateral PNG session stable'
        Show-BcComparisonViewer $imageSession -EngineeringInteractionTest {
            param($window,$controls)
            $controls.Files.SelectedIndex=0
            Assert-True ($controls.EvidenceTabs.SelectedItem -eq $controls.ImageTab -and $null -ne $controls.ImageA.Source -and $null -eq $controls.ImageB.Source -and $controls.ImageLabelB.Text.Contains('inexistente')) 'PNG A displays without synthetic B'
            Save-BcViewerRender $window 'imagem-contraparte-vazia' 1366 768 1.25
            $controls.Files.SelectedIndex=1
            Assert-True ($null -eq $controls.ImageA.Source -and $null -ne $controls.ImageB.Source -and $controls.ImageLabelA.Text.Contains('inexistente')) 'Switch to B clears previous A image'
            $controls.Files.SelectedItem=@($controls.Files.Items | Where-Object Path -ceq 'empty.png')[0]
            Assert-True ($controls.ImageLabelA.Text.Contains('vazio') -and $controls.ImageLabelB.Text.Contains('inexistente') -and $null -eq $controls.ImageA.Source -and $null -eq $controls.ImageB.Source) 'Empty file and missing counterpart remain distinct'
        }
    }finally{if($imageSession.store){$imageSession.store.Dispose()}}
    # Two different valid raster bytes; normal binary comparison does not
    # embed them, WPF verifies the current disk bytes on demand.
    $gifA=[Convert]::FromBase64String('R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7')
    $gifB=[Convert]::FromBase64String('R0lGODlhAQABAIAAAAD/AP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7')
    [IO.File]::WriteAllBytes((Join-Path $imageA 'paired.gif'),$gifA)
    [IO.File]::WriteAllBytes((Join-Path $imageB 'paired.gif'),$gifB)
    # Valid raster bytes under a misleading extension and unrelated cwd.
    [IO.File]::WriteAllBytes((Join-Path $imageA 'mismatch.jpg'),$png)
    [IO.File]::WriteAllBytes((Join-Path $imageB 'mismatch.jpg'),$gifB)
    # Synthetic SVG matching the required feature families, not client content.
    $svgA='<svg xmlns="http://www.w3.org/2000/svg" width="120" height="80.5" viewBox="0 0 120 80.5"><defs><clipPath id="clip"><rect width="120" height="80.5" rx="5" fill="none" stroke="#000"/></clipPath></defs><g transform="translate(-2 -3)"><g transform="translate(2 3)" clip-path="url(#clip)" opacity="0.8"><path fill="#f00" d="M0,0H120V80.5H0Z"/><path fill="none" stroke="#123456" stroke-width="2" d="M1,2C20,40 30,10 40,20A5,5,0,0,1,50,30"/></g></g></svg>'
    $svgB=$svgA.Replace('#f00','#0f0')
    [IO.File]::WriteAllText((Join-Path $imageA 'vector.png'),$svgA)
    [IO.File]::WriteAllText((Join-Path $imageB 'vector.png'),$svgB)
    $unsafe='<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20"><script>ignored</script></svg>'
    [IO.File]::WriteAllText((Join-Path $imageA 'unsafe.svg'),$unsafe)
    [IO.File]::WriteAllText((Join-Path $imageB 'unsafe.svg'),$unsafe.Replace('ignored','blocked'))
    [IO.File]::WriteAllBytes((Join-Path $imageA 'invalid.png'),[byte[]]@(1,2,3))
    [IO.File]::WriteAllBytes((Join-Path $imageB 'invalid.png'),[byte[]]@(4,5,6))
    $imageSession=New-BcComparisonSession -A $imageA -B $imageB
    $previousLocation=Get-Location;$previousCwd=[Environment]::CurrentDirectory
    try{
        Set-Location -LiteralPath $workspace
        [Environment]::CurrentDirectory=$workspace
        Show-BcComparisonViewer $imageSession -EngineeringInteractionTest {
            param($window,$controls,$viewerState)
            $controls.Query.Text='paired.gif'
            $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $controls.Files.SelectedIndex=0
            Assert-True ($controls.EvidenceTabs.SelectedItem -eq $controls.ImageTab -and $null -ne $controls.ImageA.Source -and $null -ne $controls.ImageB.Source) ('Paired binary previews: '+$controls.ImageNotice.Text+' '+$controls.Status.Text)
            [IO.File]::WriteAllBytes((Join-Path $imageA 'paired.gif'),$gifB)
            $controls.Files.SelectedIndex=-1;$controls.Files.SelectedIndex=0
            Assert-True ($null -eq $controls.ImageA.Source -and $null -ne $controls.ImageB.Source -and $controls.ImageLabelA.Text.Contains('indisponível')) 'Changed source image not presented as session evidence'
            $controls.Query.Text='mismatch.jpg'
            $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $controls.Files.SelectedIndex=0
            Assert-True ($null -ne $controls.ImageA.Source -and $null -ne $controls.ImageB.Source -and $controls.ImageLabelA.Text.Contains('PNG') -and $controls.ImageLabelB.Text.Contains('GIF')) ('Signature dispatch and absolute preview read independent of both working directories: '+$controls.ImageNotice.Text)
            Assert-True ($controls.Files.SelectedItem.Path -ceq 'mismatch.jpg' -and $controls.Selected.Text -ceq 'mismatch.jpg') 'Preview absolute path never replaces relative identity'
            $controls.Query.Text='invalid.png'
            $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $controls.Files.SelectedIndex=0
            Assert-True ($null -eq $controls.ImageA.Source -and $null -eq $controls.ImageB.Source -and $controls.ImageWarningA.Text.Contains('Unknown') -and $controls.ImageWarningA.Visibility -eq 'Visible') 'Unrecognized content is not rendered from its extension'
            $controls.Query.Text='vector.png'
            $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $controls.Files.SelectedIndex=0
            Assert-True ($controls.Files.SelectedItem.ContentKind -ceq 'SvgXml' -and $viewerState.selectedView.detail.file.TextPolicy -ceq 'DetectedSvgContent' -and $viewerState.selectedView.detail.xmlStructure.status -ceq 'Different' -and $controls.Sections.Items.Count -gt 0) 'Detected SVG uses original text and structure engines'
            Assert-True ($controls.EvidenceTabs.SelectedItem -eq $controls.ImageTab -and $controls.ImageA.Source -is [Windows.Media.DrawingImage] -and $controls.ImageB.Source -is [Windows.Media.DrawingImage]) ('SVG vector preview: '+$controls.ImageNotice.Text)
            Assert-True ([Math]::Abs($controls.ImageA.Source.Width-120) -lt 0.01 -and [Math]::Abs($controls.ImageA.Source.Height-80.5) -lt 0.01 -and $controls.ImageA.StretchDirection -eq 'DownOnly' -and $controls.ImageB.StretchDirection -eq 'DownOnly') 'Original viewport dimensions and proportional downscale only'
            Assert-True ($controls.ImagePropertiesA.Text.Contains('SVG') -and $controls.ImagePropertiesA.Text.Contains('.png') -and $controls.ImagePropertiesB.Text.Contains('SVG') -and $controls.ImagePropertiesA.Text -match 'SHA-256: [a-f0-9]{64}') 'Separate image properties'
            Assert-True ($controls.ImageWarningA.Visibility -eq 'Visible' -and $controls.ImageWarningB.Visibility -eq 'Visible' -and $controls.ImageWarningA.Text.Contains('incompatível') -and $controls.ImageWarningA.Foreground.Color -eq $window.Resources['BcRemoveText'].Color -and $controls.ImageWarningB.Foreground.Color -eq $window.Resources['BcRemoveText'].Color) 'Mismatch highlighted separately on each side'
            Assert-True ($controls.ImagePropertiesA.Text.Contains('bytes') -and $controls.ImagePropertiesA.ToolTip.Contains('Tamanho exato:')) 'Readable byte size and detailed tooltip'
            $controls.Query.Text='unsafe.svg'
            $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $controls.Files.SelectedIndex=0
            Assert-True ($controls.ImageTab.Visibility -eq 'Visible' -and $null -eq $controls.ImageA.Source -and $null -eq $controls.ImageB.Source -and $controls.ImageWarningA.Text.Contains('script') -and $controls.ImageWarningA.Visibility -eq 'Visible') 'Active SVG unsupported; no partial rendering'
        }
    }finally{Set-Location -LiteralPath $previousLocation.Path;[Environment]::CurrentDirectory=$previousCwd;if($imageSession.store){$imageSession.store.Dispose()}}
    $excelFixture=& (Join-Path $PSScriptRoot 'New-HomologationFixture.ps1')
    $excelSession=$null
    try{
        $excelSession=New-BcComparisonSession -A $excelFixture.A -B $excelFixture.B -WorkspaceDirectory $excelFixture.workspace
        Assert-True ($excelSession.status -ceq 'ObservedStable') 'Excel preview fixture stable'
        Show-BcComparisonViewer $excelSession -EngineeringInteractionTest {
            param($window,$controls,$viewerState)
            $controls.Query.Text='valid.xlsx'
            $controls.Apply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $controls.Files.SelectedIndex=0
            Assert-True ($controls.WorkbookTab.Visibility -eq [Windows.Visibility]::Visible -and $controls.EvidenceTabs.SelectedItem -eq $controls.WorkbookTab) "Excel preview automatically visible: $($controls.Status.Text)"
            Assert-True ($controls.WorkbookCategory.SelectedValue -ceq 'Content') 'Excel defaults to confirmed content; pending count separately visible'
            $controls.WorkbookSheet.SelectedIndex=1;$controls.WorkbookQuery.Text='A1'
            $controls.WorkbookApply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($controls.WorkbookRows.Items.Count -eq 1 -and $controls.WorkbookRows.Items[0].A -ceq '1' -and $controls.WorkbookRows.Items[0].B -ceq '2') 'Excel WPF cell filter and values'
            Assert-True (@($controls.WorkbookRows.Items[0].formulaSegmentsA|Where-Object {$_.changed -and $_.text -ceq '1' -and $_.tone -ceq 'Remove'}).Count -eq 1 -and @($controls.WorkbookRows.Items[0].formulaSegmentsB|Where-Object {$_.changed -and $_.text -ceq '2' -and $_.tone -ceq 'Add'}).Count -eq 1) 'Excel WPF literal value has exact highlight on both sides'
            if($env:BC_VIEWER_CAPTURE_DIRECTORY){
                Save-BcViewerRender $window 'excel-claro-bilateral' 1600 900 1.25
                Assert-BcRenderedBoundary $window $controls.WorkbookRows 4
            }
            $controls.WorkbookCondition.SelectedValue='OnlyA'
            Assert-True ($controls.WorkbookRows.Items.Count -eq 0) 'Excel condition filter excludes Different'
            $controls.WorkbookCondition.SelectedValue='Different'
            Assert-True ($controls.WorkbookRows.Items.Count -eq 1) 'Excel condition filter restores Different'
            $controls.WorkbookQuery.Text='not-found'
            $controls.WorkbookApply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($controls.WorkbookRows.Items.Count -eq 0) 'Excel WPF no stale rows'
            if($env:BC_VIEWER_CAPTURE_DIRECTORY){
                Save-BcViewerRender $window 'excel-sem-resultados' 1366 768 1
                Assert-BcRenderedBoundary $window $controls.WorkbookRows 4
            }
            $controls.WorkbookQuery.Text='B1'
            $controls.WorkbookApply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($controls.WorkbookRows.Items.Count -eq 1 -and @($controls.WorkbookRows.Items[0].formulaSegmentsA|Where-Object {$_.changed}).Count -gt 0) 'WPF content formula has exact inline segments'
            $controls.WorkbookRows.SelectedIndex=0
            Assert-True $controls.WorkbookCellEvidence.IsEnabled 'Selected cell exposes technical evidence action'
            $controls.WorkbookCellEvidence.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($controls.WorkbookCategory.SelectedValue -ceq 'All' -and $controls.WorkbookSearchMode.SelectedValue -ceq 'Address' -and $controls.WorkbookQuery.Text -ceq 'B1') 'Cell evidence uses exact sheet/address and full technical category'
            $controls.WorkbookQuery.Text='B1'
            $controls.WorkbookApply.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $formula=@($controls.WorkbookRows.Items|Where-Object {$_.property -ceq 'Formula'})[0]
            Assert-True ($formula.A -ceq '1+1' -and $formula.B -ceq '2*1' -and $formula.displayA.Contains('=1+1') -and $formula.displayB.Contains('=2*1') -and $formula.displayA.Contains('Valor em cache (sem recálculo): 2') -and $formula.displayB.Contains('Valor em cache (sem recálculo): 2')) 'WPF formula and unchanged cache on both sides'
            Assert-True (-not $viewerState.rawLoaded -and $controls.Raw.Text -ceq '' -and $null -eq $viewerState.selectedView.json) 'Workbook selection releases raw JSON and does not populate hidden control'
            $controls.EvidenceTabs.SelectedItem=$controls.RawTab
            Assert-True ($viewerState.rawLoaded -and $controls.Raw.Text -ceq $excelSession.store.Read($controls.Files.SelectedItem.Id)) 'Deferred raw tab preserves exact sealed JSON'
            $raw=ConvertFrom-Json $controls.Raw.Text
            $rawFormula=@($raw.workbook.rows|Where-Object {$_.cell -ceq 'B1' -and $_.property -ceq 'Formula'})[0]
            Assert-True ((Format-BcWorkbookSide $rawFormula A) -ceq $formula.displayA -and (Format-BcWorkbookSide $rawFormula B) -ceq $formula.displayB) 'WPF formula matches captured JSON'
            $expectedA=$formula.displayA;$expectedB=$formula.displayB;$id=$controls.Files.SelectedItem.Id
            $stream=[IO.MemoryStream]::new();$archive=$null
            try{
                Export-BcComparisonBundleToStream $excelSession $stream -Filter @{Query='valid.xlsx';SearchMode='Exact';NameOnly=$true} -PageSize 1|Out-Null
                $verified=Test-BcComparisonBundleStream $stream $excelSession.id
                Assert-True ($verified.records -eq 1) 'Filtered workbook export integrity'
                $archive=[IO.Compression.ZipArchive]::new($stream,[IO.Compression.ZipArchiveMode]::Read,$true)
                $pages=@($archive.Entries|Where-Object {$_.FullName -cmatch ('^workbook-'+$id+'-1-[0-9]+\.html$')})
                Assert-True ($pages.Count -eq $raw.workbook.rows.Count -and $pages.Count -gt 1) 'Every workbook difference has its own page at PageSize 1'
                $html=(@(foreach($page in $pages){$reader=[IO.StreamReader]::new($page.Open());try{$reader.ReadToEnd()}finally{$reader.Dispose()}}) -join '')
                Assert-True ($html.Contains([Net.WebUtility]::HtmlEncode($expectedA)) -and $html.Contains([Net.WebUtility]::HtmlEncode($expectedB))) 'Exported HTML uses exactly WPF formula presentation'
                $contentPages=@($archive.Entries|Where-Object {$_.FullName -cmatch ('^workbook-content-'+$id+'-1-[0-9]+\.html$')})
                Assert-True ($contentPages.Count -eq $raw.workbook.contentRows.Count -and $contentPages.Count -ge 2) 'Every projected cell has an export page at PageSize 1'
                $contentHtml=(@(foreach($page in $contentPages){$reader=[IO.StreamReader]::new($page.Open());try{$reader.ReadToEnd()}finally{$reader.Dispose()}}) -join '')
                Assert-True ($contentHtml.Contains('<mark>') -and $contentHtml.Contains([Net.WebUtility]::HtmlEncode('Origem: Expressão literal armazenada'))) 'Content export shows captured inline marks and expression origin'
                $valuePageHtml=@(foreach($page in $contentPages){$reader=[IO.StreamReader]::new($page.Open());try{$pageHtml=$reader.ReadToEnd();if($pageHtml.Contains('<pre>A1</pre>')){$pageHtml}}finally{$reader.Dispose()}})
                Assert-True ($valuePageHtml.Count -eq 1 -and $valuePageHtml[0].Contains('<pre><mark>1</mark></pre>') -and $valuePageHtml[0].Contains('<pre><mark>2</mark></pre>')) 'Excel HTML literal value marks match WPF'
                $reader=[IO.StreamReader]::new($archive.GetEntry('pair-'+$id+'.html').Open())
                try{$indexHtml=$reader.ReadToEnd()}finally{$reader.Dispose()}
                foreach($page in @($pages)+@($contentPages)){Assert-True ($indexHtml.Contains('href="'+$page.FullName+'"')) 'All workbook pages reachable'}
                $reader=[IO.StreamReader]::new($archive.GetEntry('pair-'+$id+'.json').Open())
                try{$json=ConvertFrom-Json ($reader.ReadToEnd())}finally{$reader.Dispose()}
                $exported=@($json.workbook.rows|Where-Object {$_.cell -ceq 'B1' -and $_.property -ceq 'Formula'})[0]
                Assert-True ((Format-BcWorkbookSide $exported A) -ceq $expectedA -and (Format-BcWorkbookSide $exported B) -ceq $expectedB) 'Exported JSON matches WPF and HTML'
            }finally{if($archive){$archive.Dispose()};$stream.Dispose()}
        }
    }finally{
        if($excelSession -and $excelSession.store){$excelSession.store.Dispose()}
        if($excelFixture.root -and (Test-Path -LiteralPath $excelFixture.root)){Remove-Item -LiteralPath $excelFixture.root -Recurse -Force}
    }
    . (Join-Path $PSScriptRoot 'Test-WordAdvanced.ps1') -FixturesOnly
    $wordA=Join-Path $root 'WordA';$wordB=Join-Path $root 'WordB';$wordDestination=Join-Path $root 'WordExport'
    foreach($dir in @($wordA,$wordB,$wordDestination)){[void][IO.Directory]::CreateDirectory($dir)}
    [IO.File]::WriteAllBytes((Join-Path $wordA 'proposta.docx'),(New-WordFixture))
    [IO.File]::WriteAllBytes((Join-Path $wordB 'proposta.docx'),(New-WordFixture -Text 'Prazo de 24 meses' -Color 'AA0011'))
    [IO.File]::WriteAllBytes((Join-Path $wordA 'termo.doc'),(New-LegacyDocFixture -Text 'Prazo de 12 meses'))
    [IO.File]::WriteAllBytes((Join-Path $wordB 'termo.doc'),(New-LegacyDocFixture -Text 'Prazo de 24 meses' -Bold $true))
    [IO.File]::WriteAllBytes((Join-Path $wordA 'tabela.docx'),(New-WordStyledTableResidualFixture))
    [IO.File]::WriteAllBytes((Join-Path $wordB 'tabela.docx'),(New-WordStyledTableResidualFixture -Fill 'FFCCAA' -NestedText 'Revisão interna'))
    [IO.File]::WriteAllBytes((Join-Path $wordA 'grupo.doc'),(New-LegacyDocFixture -Text 'Grupo' -GroupScale 1))
    [IO.File]::WriteAllBytes((Join-Path $wordB 'grupo.doc'),(New-LegacyDocFixture -Text 'Grupo' -GroupScale 1 -GroupRotation 90))
    [IO.File]::WriteAllBytes((Join-Path $wordA 'nota.doc'),(New-LegacyDocFixture -Text 'Contrato' -Note 'Referência A'))
    [IO.File]::WriteAllBytes((Join-Path $wordB 'nota.doc'),(New-LegacyDocFixture -Text 'Contrato' -Note 'Referência B'))
    [IO.File]::WriteAllBytes((Join-Path $wordA 'W04-TCnf-primeira-coluna.doc'),(New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -StyleConditionalShade 0x332211 -ConditionalBold))
    [IO.File]::WriteAllBytes((Join-Path $wordB 'W04-TCnf-primeira-coluna.doc'),(New-LegacyDocFixture -Text 'Célula' -TableCellWidth 1500 -StyleConditionalShade 0x665544 -ConditionalBold))
    [IO.File]::WriteAllBytes((Join-Path $wordA 'W04-DrawingML-contorno-direto.docx'),(New-WordAdvancedThemeDrawing))
    [IO.File]::WriteAllBytes((Join-Path $wordB 'W04-DrawingML-contorno-direto.docx'),(New-WordAdvancedThemeDrawing -Referenced -Width 18000))
    [IO.File]::WriteAllBytes((Join-Path $wordA 'membros.zip'),(New-WordFixtureZip @{'interno.zip'=(New-WordFixtureZip @{
        'alteracao.docx'=(New-WordFixture -Text 'Antes');'termo.doc'=(New-LegacyDocFixture -Text 'Contrato antigo')})}))
    [IO.File]::WriteAllBytes((Join-Path $wordB 'membros.zip'),(New-WordFixtureZip @{'interno.zip'=(New-WordFixtureZip @{
        'alteracao.docx'=(New-WordFixture -Text 'Depois');'termo.doc'=(New-LegacyDocFixture -Text 'Contrato novo')})}))
    [IO.File]::WriteAllBytes((Join-Path $wordA 'misto.zip'),(New-WordFixtureZip @{'alteracao.docx'=(New-WordFixture -Text 'Antes');'leia.txt'='Linha original'}))
    [IO.File]::WriteAllBytes((Join-Path $wordB 'misto.zip'),(New-WordFixtureZip @{'alteracao.docx'=(New-WordFixture -Text 'Depois');'leia.txt'='Linha editada'}))
    $wordSession=New-BcComparisonSession -A $wordA -B $wordB
    try{
        Show-BcComparisonViewer $wordSession -EngineeringExportSelection { @{Directory=$wordDestination} } -EngineeringInteractionTest {
            param($viewWindow,$viewControls)
            $viewControls.Files.SelectedItem=@($viewControls.Files.Items|Where-Object Path -ceq 'proposta.docx')[0]
            Assert-True ($viewControls.EvidenceTabs.SelectedItem -eq $viewControls.WordTab -and $viewControls.WordMode.SelectedValue -ceq 'Todas' -and
                $null -eq $viewControls.WordDiffRows.ItemsSource) 'DOCX opens Documento Word with all changes and defers the text diff projection'
            Assert-True ($viewControls.WordRows.Items.Count -eq 2) ('Both Word dimensions: '+$viewControls.WordInfo.Text)
            Assert-True (($viewControls.WordRows.Items[0].displayB.text -join '') -ceq 'Prazo de 24 meses') 'Inline projection preserves visible source text'
            Assert-BcWordComparedText $viewWindow $viewControls.WordRows 'Prazo de 12 meses' 'Prazo de 24 meses'
            Save-BcViewerRender $viewWindow 'word-claro' 1440 900 1
            if($env:BC_VIEWER_CAPTURE_DIRECTORY){Assert-BcRenderedBoundary $viewWindow $viewControls.WordRows 4}
            $viewControls.ThemeToggle.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Save-BcViewerRender $viewWindow 'word-escuro' 1440 900 1
            # Changing the source after capture must not disturb already loaded views.
            [IO.File]::WriteAllText((Join-Path $wordB 'proposta.docx'),'alterado após carregar evidência')
            $viewControls.WordMode.SelectedValue='Texto'
            Assert-True ($viewControls.WordRows.Items.Count -eq 1 -and $viewControls.WordRows.Items[0].category -eq 'Texto') 'Word Text view uses captured evidence'
            $viewControls.WordMode.SelectedValue='Estrutura'
            Assert-True ($viewControls.WordRows.Items.Count -eq 1 -and $viewControls.WordRows.Items[0].category -eq 'Estrutura') 'Word Structure view uses captured evidence'
            $viewControls.WordExport.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $viewControls.WordExportAll.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $files=@(Get-ChildItem -LiteralPath $wordDestination -Filter 'documento-word-*.txt')
            Assert-True ($files.Count -eq 2) ('Word current/full export: '+$viewControls.Status.Text)
            $views=@($files|ForEach-Object {[IO.File]::ReadAllText($_.FullName)})
            Assert-True (@($views|Where-Object {$_ -match 'Modo: Somente estrutura' -and $_ -notmatch '\[Texto\]'}).Count -eq 1 -and
                @($views|Where-Object {$_ -match 'Modo: Todas as alterações' -and $_ -match '\[Texto\]'}).Count -eq 1) 'Word reports distinguish current and full scope'
            $viewControls.Files.SelectedItem=@($viewControls.Files.Items|Where-Object Path -ceq 'termo.doc')[0]
            Assert-True ($viewControls.EvidenceTabs.SelectedItem -eq $viewControls.WordTab -and $viewControls.WordMode.SelectedValue -ceq 'Todas' -and
                $viewControls.WordRows.Items.Count -eq 2 -and $viewControls.WordInfo.Text -match 'Evidência incompleta') ('DOC opens Documento Word with all changes and exposes partial coverage: '+$viewControls.WordInfo.Text)
            Save-BcViewerRender $viewWindow 'word-doc-escuro' 1280 768 1
            $viewControls.ThemeToggle.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Save-BcViewerRender $viewWindow 'word-doc-claro' 1280 768 1
            $viewControls.WordMode.SelectedValue='Texto'
            Assert-True ($viewControls.WordRows.Items.Count -eq 1 -and $viewControls.WordRows.Items[0].b -ceq 'Prazo de 24 meses') 'DOC textual projection'
            $viewControls.WordMode.SelectedValue='Estrutura'
            Assert-True ($viewControls.WordRows.Items.Count -eq 1 -and $viewControls.WordRows.Items[0].b -match 'Negrito') 'DOC structural projection'
            $viewControls.WordExport.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $viewControls.WordExportAll.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            $reports=@(Get-ChildItem -LiteralPath $wordDestination -Filter 'documento-word-*.txt'|ForEach-Object {[IO.File]::ReadAllText($_.FullName)}|Where-Object {$_ -match 'termo[.]doc'})
            Assert-True ($reports.Count -eq 2 -and @($reports|Where-Object {$_ -match 'Prazo de 24 meses'}).Count -eq 1) 'DOC full and filtered exports'
            $viewControls.Files.SelectedItem=@($viewControls.Files.Items|Where-Object Path -ceq 'nota.doc')[0]
            $viewControls.EvidenceTabs.SelectedItem=$viewControls.DiffTab
            Assert-True ($viewControls.WordDiffPanel.Visibility -eq 'Visible' -and $viewControls.DiffNativeContent.Visibility -eq 'Collapsed' -and $viewControls.WordDiffRows.Items.Count -eq 1) 'Diff shows the DOC note'
            Assert-BcWordComparedText $viewWindow $viewControls.WordDiffRows 'Referência A' 'Referência B'
            $viewControls.EvidenceTabs.SelectedItem=$viewControls.WordTab
            $viewControls.WordMode.SelectedValue='Texto'
            Assert-BcWordComparedText $viewWindow $viewControls.WordRows 'Referência A' 'Referência B'
            $viewControls.Files.SelectedItem=@($viewControls.Files.Items|Where-Object Path -ceq 'membros.zip')[0]
            Assert-True ($viewControls.EvidenceTabs.SelectedItem -eq $viewControls.DiffTab) 'Nested Word sources open Diff by default'
            Assert-True ($viewControls.WordDiffSource.SelectedItem.label -match 'alteracao[.]docx') ('Membro Word aninhado: '+$viewControls.WordDiffSource.SelectedItem.label)
            if($viewControls.WordDiffPanel.Visibility -ne 'Visible' -and $viewControls.Sections.SelectedItem -and $viewControls.WordDiffToggle.Visibility -eq 'Visible'){
                $viewControls.WordDiffToggle.IsChecked=$true
                $viewControls.WordDiffToggle.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            }
            Assert-True ($viewControls.WordDiffRows.Items.Count -eq 1) ('Diff do membro Word: '+$viewControls.WordDiffInfo.Text+' | '+$viewControls.Status.Text+' | painel '+$viewControls.WordDiffPanel.Visibility)
            Assert-BcWordComparedText $viewWindow $viewControls.WordDiffRows 'Antes' 'Depois'
            $viewControls.WordDiffSource.SelectedItem=@($viewControls.WordDiffSource.Items|Where-Object label -like '*termo.doc')[0]
            Assert-BcWordComparedText $viewWindow $viewControls.WordDiffRows 'Contrato antigo' 'Contrato novo'
            $viewControls.Files.SelectedItem=@($viewControls.Files.Items|Where-Object Path -ceq 'misto.zip')[0]
            Assert-True ($viewControls.EvidenceTabs.SelectedItem -eq $viewControls.DiffTab -and $viewControls.WordDiffToggle.Visibility -eq 'Visible' -and
                $viewControls.DiffNativeContent.Visibility -eq 'Visible' -and $viewControls.Sections.SelectedItem.memberPath -ceq 'leia.txt') 'Mixed ZIP opens its plain-text section by default'
            $viewControls.WordDiffToggle.IsChecked=$true
            $viewControls.WordDiffToggle.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-BcWordComparedText $viewWindow $viewControls.WordDiffRows 'Antes' 'Depois'
            $viewControls.WordDiffToggle.IsChecked=$false
            $viewControls.WordDiffToggle.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Assert-True ($viewControls.DiffNativeContent.Visibility -eq 'Visible' -and $viewControls.Sections.SelectedItem.memberPath -ceq 'leia.txt') 'Returning to plain-text diff preserves the selected section'
            $viewControls.Files.SelectedItem=@($viewControls.Files.Items|Where-Object Path -ceq 'tabela.docx')[0]
            $viewControls.EvidenceTabs.SelectedItem=$viewControls.WordTab
            $viewControls.WordMode.SelectedValue='Texto'
            Assert-True ($viewControls.WordRows.Items.Count -eq 1 -and $viewControls.WordRows.Items[0].location -match 'Tabela 2') 'Nested DOCX cell appears in the textual view'
            $viewControls.WordMode.SelectedValue='Estrutura'
            Assert-True ($viewControls.WordRows.Items.Count -eq 2 -and $viewControls.WordRows.Items[0].b -match 'FFCCAA') 'Effective DOCX table shading appears in the structural view'
            Save-BcViewerRender $viewWindow 'word-tabela-claro' 1280 768 1
            $viewControls.ThemeToggle.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
            Save-BcViewerRender $viewWindow 'word-tabela-escuro' 1280 768 1
            $viewControls.Files.SelectedItem=@($viewControls.Files.Items|Where-Object Path -ceq 'grupo.doc')[0]
            $viewControls.EvidenceTabs.SelectedItem=$viewControls.WordTab
            Assert-True ($viewControls.WordRows.Items.Count -eq 1 -and $viewControls.WordRows.Items[0].location -match 'Geometria efetiva') 'OfficeArt group geometry reaches the viewer'
            Save-BcViewerRender $viewWindow 'word-grupo-doc-escuro' 1280 768 1
            foreach($example in @(
                @{Path='W04-TCnf-primeira-coluna.doc';A='#112233';B='#445566'}
                @{Path='W04-DrawingML-contorno-direto.docx';A='ln.w = 9525';B='ln.w = 18000'}
            )){
                $viewControls.WordMode.SelectedValue='Texto'
                $viewControls.WordQuery.Text='filtro do documento anterior'
                $viewControls.Files.SelectedItem=@($viewControls.Files.Items|Where-Object Path -ceq $example.Path)[0]
                Assert-True ($viewControls.EvidenceTabs.SelectedItem -eq $viewControls.WordTab -and $viewControls.WordMode.SelectedValue -ceq 'Todas' -and
                    $viewControls.WordQuery.Text -ceq '') 'Standalone Word opens without filters from the previous document'
                $changes=$viewControls.WordRows.Items
                Assert-True ($changes.Count -eq 1 -and $changes[0].category -ceq 'Estrutura' -and
                    $changes[0].a.Contains($example.A) -and $changes[0].b.Contains($example.B)) ('Structural-only change is visible on selection: '+$example.Path)
                $viewControls.EvidenceTabs.SelectedItem=$viewControls.DiffTab
                Assert-True ($viewControls.WordDiffRows.Items.Count -eq 0) 'Word Diff remains limited to text'
            }
        }
    }finally{if($wordSession.store){$wordSession.store.Dispose()}}
    Write-Host 'PASS WPF localized labels, filter keys, selection, mode, search, navigation and context; no visual homologation'
}finally{
    if($session -and $session.store){$session.store.Dispose()}
    if(Test-Path -LiteralPath $root){Remove-Item -LiteralPath $root -Recurse -Force}
}
