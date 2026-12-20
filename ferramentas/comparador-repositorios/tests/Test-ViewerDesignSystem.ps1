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
$sizeFunction=$ast.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -ceq 'Format-BcViewerSize'},$true)
if(-not $sizeFunction){throw 'Missing size formatter.'}
. ([scriptblock]::Create($sizeFunction.Extent.Text))
foreach($case in @(@{value=$null;expected='—'},@{value=0;expected='0 B'},@{value=1023;expected='1.023 B'},@{value=1024;expected='1 KB'},@{value=1536;expected='1,5 KB'},@{value=1048576;expected='1 MB'})){
    if((Format-BcViewerSize $case.value) -cne $case.expected){throw "Size formatting failed: $($case.value)"}
}
if((Format-BcViewerSize 1536 -Exact) -cne '1.536 bytes' -or (Format-BcViewerSize $null -Exact) -cne '—'){throw 'Exact size hints failed.'}
function Get-ViewerContrast($First,$Second){
    $luminance=@(foreach($brush in @($First,$Second)){
        $c=@(foreach($channel in @($brush.Color.R,$brush.Color.G,$brush.Color.B)){
            $s=$channel/255.0
            if($s -le 0.04045){$s/12.92}else{[Math]::Pow(($s+0.055)/1.055,2.4)}
        })
        0.2126*$c[0]+0.7152*$c[1]+0.0722*$c[2]
    })
    ([Math]::Max($luminance[0],$luminance[1])+0.05)/([Math]::Min($luminance[0],$luminance[1])+0.05)
}
function Assert-ViewerContrast($Window){
    if([Windows.SystemParameters]::HighContrast){return}
    foreach($pair in @(@('BcText','BcSurface'),@('BcText','BcHeader'),@('BcSecondary','BcSurface'),@('BcSelectionText','BcSelection'),@('BcRemoveText','BcRemove'),@('BcAddText','BcAdd'),@('BcAttentionText','BcAttention'),@('BcMatchText','BcMatch'),@('BcUnknownText','BcUnknown'),@('BcText','BcHover'),@('BcNavigationText','BcNavigation'),@('BcNavigationText','BcNavigationActive'),@('BcAccentText','BcAccent'),@('BcSideAText','BcSideA'),@('BcSideBText','BcSideB'),@('BcSideHeaderText','BcSideAHeader'),@('BcSideHeaderText','BcSideBHeader'))){
        if((Get-ViewerContrast $Window.Resources[$pair[0]] $Window.Resources[$pair[1]]) -lt 4.5){throw "Text contrast: $($pair -join '/')"}
    }
    foreach($pair in @(@('BcDivider','BcSurface'),@('BcAction','BcSurface'))){
        if((Get-ViewerContrast $Window.Resources[$pair[0]] $Window.Resources[$pair[1]]) -lt 3){throw "Control contrast: $($pair -join '/')"}
    }
}
$sharedStyles=$ast.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -ceq 'Expand-BcViewerXaml'},$true)
if(-not $sharedStyles){throw 'Missing shared viewer resources.'}
. ([scriptblock]::Create($sharedStyles.Extent.Text))
$source=[IO.File]::ReadAllText($viewer)
$xamlBlocks=[regex]::Matches($source,'(?ms)^\s*\$(?:xaml|diagnosticXaml)=@''\r?\n(?<body>.*?)\r?\n''@')
if($xamlBlocks.Count -ne 2){throw 'Expected main and diagnostics XAML.'}
$mainNames=@('ToggleSidebar','ToggleFocus','HeaderDetails','Roots','Summary','SessionNotice','FilterBar','FilterInfo','GlobalFilters','Category','ContentKind','PackageFilter','ReviewFilter','InvestigationFilterPanel','InvestigationFilter','SearchField','SearchMode','Query','Apply','CaseSensitive','IncompleteOnly','ClearFilters','IncompleteDiagnostics','Export','ExportList','OpenExport','Status','FileColumn','DividerColumn','EvidenceColumn','NavigationPanel','BrowseRoot','BrowseUp','Directory','FolderMode','Folders','Previous','Next','PageInfo','Files','PanelDivider','EvidencePanel','Selected','ReviewNotice','ReviewInfo','SectionPrev','SectionPosition','SectionNext','MarkReviewed','Sections','Mode','DiffPrev','DiffNext','ChangePrev','ChangeNext','DiffQuery','DiffFind','FilterHighlights','FoldContext','CopyLine','WrapLines','ZoomOut','ZoomReset','ZoomIn','DiffInfo','EvidenceTabs','NoDiff','Split','Unified','WorkbookTab','WorkbookNotice','WorkbookSource','WorkbookSheet','WorkbookCategory','WorkbookCondition','WorkbookSearchMode','WorkbookQuery','WorkbookApply','WorkbookCellEvidence','WorkbookPrev','WorkbookNext','WorkbookInfo','WorkbookRows','ImageTab','ImageSource','ImageNotice','ImageLabelA','ImagePropertiesA','ImageWarningA','ImageA','ImageLabelB','ImagePropertiesB','ImageWarningB','ImageB','ConfirmedMatchesTab','ConfirmedMatchesNotice','MatchesPrev','MatchesNext','MatchesPage','ConfirmedMatches','OverviewTab','Overview','MembersTab','MemberQuery','MemberCondition','MemberApply','MemberPrev','MemberNext','MemberInfo','Members','MemberEvidence','StructureTab','Structure','UuidTab','UuidQuery','UuidSide','UuidResolution','UuidApply','UuidPrev','UuidNext','UuidInfo','UuidRows','RawTab','RawSource','RawPrev','RawNext','RawPage','RawGo','RawInfo','Raw','ThemeToggle','ToggleListWide','ColumnChooser','FitColumns','ShowAdvanced','AdvancedPanel','ShowExports','ExportPanel','FolderTreePanel','DiffToolbar','DiffTab','MemberContext','MemberOpenDiff','EvidenceFontPanel','MemberPreviousItem','MemberNextItem','MemberOpenWorkbook','MemberOpenImage','MemberBackPackage')
$diagnosticNames=@('Totals','Causes','Affected','Paths','CauseDetail','ExportDiagnostic','Locate','Close')
for($i=0;$i -lt $xamlBlocks.Count;$i++){
    $xaml=Expand-BcViewerXaml $xamlBlocks[$i].Groups['body'].Value
    [xml]$document=$xaml
    $reader=[Xml.XmlReader]::Create([IO.StringReader]::new($xaml))
    try{$window=[Windows.Markup.XamlReader]::Load($reader)}finally{$reader.Dispose()}
    try{
        Set-BcViewerTheme $window $false
        Assert-ViewerContrast $window
        $required=if($i -eq 0){$mainNames}else{$diagnosticNames}
        foreach($name in $required){if($null -eq $window.FindName($name)){throw "Missing baseline or new control: $name"}}
        foreach($match in [regex]::Matches($xaml,'DynamicResource (Bc\w+)')){
            if(-not $window.Resources.Contains($match.Groups[1].Value)){throw "Missing resource: $($match.Groups[1].Value)"}
        }
        $before=$window.Resources['BcWindow'].Color.ToString()
        Set-BcViewerTheme $window $true
        Assert-ViewerContrast $window
        $after=$window.Resources['BcWindow'].Color.ToString()
        if(-not [Windows.SystemParameters]::HighContrast -and ($before -ceq $after -or $after -cne '#FF0F172A')){throw 'Dark palette not applied.'}
        if($i -eq 0){
            $combo=$window.FindName('Category')
            $combo.ApplyTemplate() | Out-Null
            foreach($part in @('PART_Popup','DropSurface','DropToggle','PART_EditableTextBox')){
                if(-not $combo.Template.FindName($part,$combo)){throw "Missing combo template part: $part"}
            }
            $popupBorder=$combo.Template.FindName('DropSurface',$combo)
            if($popupBorder.Background.Color -ne $window.Resources['BcSurface'].Color){throw 'Popup chrome did not resolve the active palette.'}
            $tab=$window.FindName('DiffTab')
            $tab.ApplyTemplate() | Out-Null
            if(-not $tab.Template.FindName('Tab',$tab)){throw 'Missing themed tab template.'}
            $toggle=$window.FindName('WrapLines')
            $toggle.ApplyTemplate() | Out-Null
            if(-not $toggle.Template.FindName('Mark',$toggle)){throw 'Missing native checkbox visual.'}
        }
        Set-BcViewerTheme $window $false
        if($window.Resources['BcWindow'].Color.ToString() -cne $before){throw 'Light palette not restored.'}
        if($i -eq 0){
            if($window.WindowState -ne [Windows.WindowState]::Maximized){throw 'Viewer does not start maximized.'}
            $files=$window.FindName('Files')
            if(-not $files.EnableRowVirtualization -or -not $files.EnableColumnVirtualization){throw 'Lost file-list virtualization.'}
            if($files.Columns.Count -ne 10){throw 'File column inventory changed.'}
            foreach($g in @($files,$window.FindName('Members'))){
                foreach($side in @('A','B')){
                    $column=@($g.Columns|Where-Object Header -ceq ('Tamanho '+$side))[0]
                    if(-not $column -or $column.Binding.Path.Path -cne ('ViewerSize'+$side) -or -not $column.CellStyle){throw "Missing size presentation or exact byte hint: $side"}
                    $hint=@($column.CellStyle.Setters|Where-Object Property -eq ([Windows.FrameworkElement]::ToolTipProperty))[0]
                    if($hint.Value.Path.Path -cne ('ViewerBytes'+$side)){throw "Wrong exact hint: $side"}
                    if($column.SortMemberPath -ine ('Size'+$side)){throw "Size sorting must use numeric bytes: $side"}
                }
            }
            if(-not $window.Resources.Contains('BcEvidenceCell')){throw 'Missing shared accessible cell style.'}
            foreach($name in @('Selected','MemberContext','ImagePropertiesA','ImagePropertiesB','Roots')){
                $field=$window.FindName($name)
                if($field -isnot [Windows.Controls.TextBox] -or -not $field.IsReadOnly -or -not $field.Focusable){throw "Integral context not keyboard accessible: $name"}
            }
            foreach($name in @('MemberOpenWorkbook','MemberOpenImage','MemberBackPackage')){
                if($window.FindName($name).IsEnabled){throw "Member action available without selection: $name"}
            }
            foreach($name in @('SideMetadataA','SideMetadataB')){
                if($window.FindName($name) -isnot [Windows.Controls.RichTextBox] -or -not $window.FindName($name).IsReadOnly){throw "Selectable metadata missing: $name"}
            }
            if($window.FindName('AdvancedPanel').Visibility -ne [Windows.Visibility]::Collapsed){throw 'Advanced filters not collapsed initially.'}
            if($window.FindName('Split').Columns.Count -ne 6){throw 'Split diff contract changed.'}
            foreach($side in @('A','B')){
                $image=$window.FindName('Image'+$side)
                if($image.Stretch -ne [Windows.Media.Stretch]::None){throw "Image must preserve original scale: $side"}
                if([Windows.Automation.AutomationProperties]::GetName($image) -notmatch $side){throw "Missing image side label: $side"}
            }
            if($xaml -notmatch 'ViewerFileName' -or $xaml -notmatch 'Sem linha correspondente neste lado'){throw 'Missing file or bilateral context.'}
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
