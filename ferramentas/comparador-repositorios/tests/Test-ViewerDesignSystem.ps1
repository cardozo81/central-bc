# Focused UI regression: no comparison, repository I/O or workflow dispatch.
# Windows only; launch with powershell.exe -NoProfile -STA or pwsh -NoProfile -STA.
$ErrorActionPreference='Stop'
if([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT){throw 'Windows/WPF is required.'}
if([Threading.Thread]::CurrentThread.GetApartmentState() -ne [Threading.ApartmentState]::STA){throw 'Use an STA PowerShell host.'}
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$viewer=Join-Path (Split-Path -Parent $PSScriptRoot) 'runtime/viewer.ps1'
$tokens=$null;$errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($viewer,[ref]$tokens,[ref]$errors)
if($errors.Count){throw ($errors | Out-String)}
$theme=$ast.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -ceq 'Set-BcViewerTheme'},$true)
if(-not $theme){throw 'Missing local theme function.'}
. ([scriptblock]::Create($theme.Extent.Text))
$source=[IO.File]::ReadAllText($viewer)
$matches=[regex]::Matches($source,'(?ms)^\s*\$(?:xaml|diagnosticXaml)=@''\r?\n(?<body>.*?)\r?\n''@')
if($matches.Count -ne 2){throw 'Expected main and diagnostics XAML.'}
$mainNames=@('ToggleSidebar','ToggleFocus','HeaderDetails','Roots','Summary','SessionNotice','FilterBar','FilterInfo','GlobalFilters','Category','ContentKind','PackageFilter','ReviewFilter','InvestigationFilterPanel','InvestigationFilter','SearchField','SearchMode','Query','Apply','CaseSensitive','IncompleteOnly','ClearFilters','IncompleteDiagnostics','Export','ExportList','OpenExport','Status','FileColumn','DividerColumn','EvidenceColumn','NavigationPanel','BrowseRoot','BrowseUp','Directory','FolderMode','Folders','Previous','Next','PageInfo','Files','PanelDivider','EvidencePanel','Selected','ReviewNotice','ReviewInfo','SectionPrev','SectionPosition','SectionNext','MarkReviewed','Sections','Mode','DiffPrev','DiffNext','ChangePrev','ChangeNext','DiffQuery','DiffFind','FilterHighlights','FoldContext','CopyLine','WrapLines','ZoomOut','ZoomReset','ZoomIn','DiffInfo','EvidenceTabs','NoDiff','Split','Unified','WorkbookTab','WorkbookNotice','WorkbookSource','WorkbookSheet','WorkbookCategory','WorkbookCondition','WorkbookSearchMode','WorkbookQuery','WorkbookApply','WorkbookCellEvidence','WorkbookPrev','WorkbookNext','WorkbookInfo','WorkbookRows','ImageTab','ImageSource','ImageNotice','ImageLabelA','ImagePropertiesA','ImageWarningA','ImageA','ImageLabelB','ImagePropertiesB','ImageWarningB','ImageB','ConfirmedMatchesTab','ConfirmedMatchesNotice','MatchesPrev','MatchesNext','MatchesPage','ConfirmedMatches','OverviewTab','Overview','MembersTab','MemberQuery','MemberCondition','MemberApply','MemberPrev','MemberNext','MemberInfo','Members','MemberEvidence','StructureTab','Structure','UuidTab','UuidQuery','UuidSide','UuidResolution','UuidApply','UuidPrev','UuidNext','UuidInfo','UuidRows','RawTab','RawSource','RawPrev','RawNext','RawPage','RawGo','RawInfo','Raw','ThemeToggle','ToggleListWide','ColumnChooser','FitColumns','ShowAdvanced','AdvancedPanel','ShowExports','ExportPanel','FolderTreePanel','DiffToolbar','DiffTab','MemberContext','MemberOpenDiff')
$diagnosticNames=@('Totals','Causes','Affected','Paths','CauseDetail','ExportDiagnostic','Locate','Close')
for($i=0;$i -lt $matches.Count;$i++){
    $xaml=$matches[$i].Groups['body'].Value
    [xml]$document=$xaml
    $reader=[Xml.XmlReader]::Create([IO.StringReader]::new($xaml))
    try{$window=[Windows.Markup.XamlReader]::Load($reader)}finally{$reader.Dispose()}
    try{
        Set-BcViewerTheme $window $false
        $required=if($i -eq 0){$mainNames}else{$diagnosticNames}
        foreach($name in $required){if($null -eq $window.FindName($name)){throw "Missing baseline or new control: $name"}}
        foreach($match in [regex]::Matches($xaml,'DynamicResource (Bc\w+)')){
            if(-not $window.Resources.Contains($match.Groups[1].Value)){throw "Missing resource: $($match.Groups[1].Value)"}
        }
        $before=$window.Resources['BcWindow'].Color.ToString()
        Set-BcViewerTheme $window $true
        $after=$window.Resources['BcWindow'].Color.ToString()
        if(-not [Windows.SystemParameters]::HighContrast -and ($before -ceq $after -or $after -cne '#FF0F172A')){throw 'Dark palette not applied.'}
        Set-BcViewerTheme $window $false
        if($window.Resources['BcWindow'].Color.ToString() -cne $before){throw 'Light palette not restored.'}
        if($i -eq 0){
            if($window.WindowState -ne [Windows.WindowState]::Maximized){throw 'Viewer does not start maximized.'}
            $files=$window.FindName('Files')
            if(-not $files.EnableRowVirtualization -or -not $files.EnableColumnVirtualization){throw 'Lost file-list virtualization.'}
            if($files.Columns.Count -ne 10){throw 'File column inventory changed.'}
            if($window.FindName('AdvancedPanel').Visibility -ne [Windows.Visibility]::Collapsed){throw 'Advanced filters not collapsed initially.'}
            if($window.FindName('Split').Columns.Count -ne 6){throw 'Split diff contract changed.'}
            foreach($gridName in @('Files','Split','Unified','Members','WorkbookRows','UuidRows','ConfirmedMatches')){
                $grid=$window.FindName($gridName)
                if(-not $grid.EnableRowVirtualization){throw "Lost virtualization: $gridName"}
                if([Windows.Controls.ScrollViewer]::GetHorizontalScrollBarVisibility($grid) -ne [Windows.Controls.ScrollBarVisibility]::Auto){throw "Horizontal scroll: $gridName"}
                if([Windows.Controls.ScrollViewer]::GetVerticalScrollBarVisibility($grid) -ne [Windows.Controls.ScrollBarVisibility]::Auto){throw "Vertical scroll: $gridName"}
            }
            if(-not [object]::ReferenceEquals($files,$window.FindName('Files'))){throw 'Theme replaced file controls.'}
        }
    }finally{$window.Close()}
}
Write-Output 'PASS: PowerShell parse, WPF XAML load, baseline controls, themes, virtualization and scroll. Runtime interaction and visual homologation are separate.'
