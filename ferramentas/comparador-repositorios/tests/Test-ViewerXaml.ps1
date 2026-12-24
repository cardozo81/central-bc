$ErrorActionPreference='Stop'
if([Threading.Thread]::CurrentThread.GetApartmentState() -ne [Threading.ApartmentState]::STA){throw 'STA required'}
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$path=Join-Path $PSScriptRoot '../runtime/viewer.ps1'
$tokens=$null;$errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
if($errors.Count -ne 0){throw 'Viewer parse failed'}
$assignment=$ast.Find({
    param($node)
    $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
    $node.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and $node.Left.VariablePath.UserPath -ceq 'xaml'
},$true)
if($null -eq $assignment){throw 'Static XAML missing'}
$literal=$assignment.Right.Find({param($node) $node -is [System.Management.Automation.Language.StringConstantExpressionAst]},$true)
if($null -eq $literal -or -not $literal.Value.StartsWith('<Window')){throw 'Static XAML literal missing'}
$sharedStyles=$ast.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -ceq 'Expand-BcViewerXaml'},$true)
if(-not $sharedStyles){throw 'Missing shared viewer resources.'}
. ([scriptblock]::Create($sharedStyles.Extent.Text))
$reader=[Xml.XmlReader]::Create([IO.StringReader]::new((Expand-BcViewerXaml $literal.Value)))
try{$window=[Windows.Markup.XamlReader]::Load($reader)}finally{$reader.Dispose()}
foreach($name in @('Files','Split','Unified','Export','BrowseRoot','FolderMode','ChangeNext','Raw','Folders','Overview','Members','MemberEvidence','MembersTab','MemberQuery','MemberCondition','MemberApply','MemberPrev','MemberNext','MemberInfo','DiffQuery','DiffFind','FoldContext','CopyLine','ToggleSidebar','ToggleFocus','GlobalFilters','FileColumn','DividerColumn','EvidenceColumn','NavigationPanel','EvidencePanel','WrapLines','ZoomIn','ZoomOut','ZoomReset','FilterBar','FilterInfo','IncompleteDiagnostics','ReviewNotice','ReviewInfo','SectionPrev','SectionNext','SectionPosition','MarkReviewed','ImageTab','ImageSource','ImageNotice','ImageLabelA','ImageLabelB','ImageA','ImageB')){
    if($null -eq $window.FindName($name)){throw "Missing native control $name"}
}
if($window.WindowState -ne [Windows.WindowState]::Maximized){throw 'Expected maximized startup'}
foreach($name in @('Split','Unified','WorkbookRows','Members','UuidRows')){
    $grid=$window.FindName($name)
    if([Windows.Controls.ScrollViewer]::GetHorizontalScrollBarVisibility($grid) -ne [Windows.Controls.ScrollBarVisibility]::Auto -or [Windows.Controls.ScrollViewer]::GetVerticalScrollBarVisibility($grid) -ne [Windows.Controls.ScrollBarVisibility]::Auto -or -not $grid.EnableRowVirtualization){throw "Local auto scrolling and row virtualization missing: $name"}
}
foreach($name in @('Files','Members')){
    if($null -eq $window.FindName($name).Columns[0].CellStyle){throw "Missing full path tooltip: $name"}
}
foreach($spec in @(@('Split',3,1,4),@('WordDiffRows',3,2,3),@('WordRows',4,3,4),@('WorkbookRows',4,3,4))){
    $grid=$window.FindName($spec[0])
    if(-not $grid.EnableRowVirtualization -or -not $grid.EnableColumnVirtualization -or $grid.CanUserReorderColumns){throw "Unstable bilateral columns: $($spec[0])"}
    $start=$grid.Columns[$spec[1]]
    if($start.HeaderStyle -ne $window.FindResource('BcSideHeaderBStart') -or
       $start.CellStyle -ne $window.FindResource('BcSideBoundaryCell') -or
       $grid.Columns[$spec[2]].HeaderStyle -ne $window.FindResource('BcSideHeaderA') -or
       $grid.Columns[$spec[3]].HeaderStyle -notin @($window.FindResource('BcSideHeaderB'),$window.FindResource('BcSideHeaderBStart'))){
        throw "Shared side resources were not applied consistently: $($spec[0])"
    }
    $line=$window.FindName($spec[0]+'Divider')
    if($line.Width -ne 3 -or $line.IsHitTestVisible){throw "Invalid decorative line: $($spec[0])"}
}
if([Windows.Controls.DockPanel]::GetDock($window.FindName('NoDiffPanel')) -ne [Windows.Controls.Dock]::Top){throw 'Diff notice must reserve its own layout space'}
$window.Close()
Write-Host 'PASS static WPF XAML construction (not interactive or visual homologation)'
