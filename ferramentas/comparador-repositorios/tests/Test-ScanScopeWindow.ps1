# Native STA interaction fixtures. No file scans are initiated.
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../runtime/scan-scope-window.ps1')
function Assert-BcScopeUi($Condition,[string]$Message){if(-not $Condition){throw $Message}}
function Invoke-BcScopeUiClick($Control){
    $Control.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent,$Control))
}
function Select-BcScopeUiChoice($Control,[string]$Key){
    foreach($item in $Control.Items){if($item.Tag -eq $Key){$Control.SelectedItem=$item;return}}
    throw ('Missing choice: '+$Key)
}
$result=Show-BcScanScopeWindow -EngineeringInteractionTest {
    param($window,$controls,$state,$categories,$formats,$components)
    Assert-BcScopeUi ($state.effective.FormatOperator -eq 'All') 'Default scope.'
    Assert-BcScopeUi (-not $controls.Formats.IsEnabled) 'All disables selection.'
    Select-BcScopeUiChoice $controls.ReviewEol 'Disregard'
    Assert-BcScopeUi ($state.effective.ReviewEol -ceq 'Disregard') 'Independent opt-in EOL policy.'
    Select-BcScopeUiChoice $controls.FormatOperator 'Only'
    Assert-BcScopeUi (-not $controls.Apply.IsEnabled) 'Empty only cannot apply.'
    $categories['Imagens'].IsChecked=$true
    Invoke-BcScopeUiClick $categories['Imagens']
    Assert-BcScopeUi ($formats.webp.IsChecked -eq $true -and $formats.svg.IsChecked -eq $true) 'Category selects children.'
    $formats.webp.IsChecked=$false
    Invoke-BcScopeUiClick $formats.webp
    Assert-BcScopeUi ($null -eq $categories['Imagens'].IsChecked) 'Mixed state.'
    $controls.Search.Text='CSS'
    Assert-BcScopeUi ($formats.svg.IsChecked -eq $true -and $formats.webp.IsChecked -eq $false) 'Search preserves selections.'
    Assert-BcScopeUi (-not $controls.Definitions.IsEnabled) 'Only images cannot apply Definition criteria.'
    Assert-BcScopeUi (-not $controls.ReviewVersion.IsEnabled -and $controls.ReviewEol.IsEnabled) 'EOL remains available independently of Definitions.'
    $formats['zip-definition'].IsChecked=$true
    Invoke-BcScopeUiClick $formats['zip-definition']
    Assert-BcScopeUi $controls.Definitions.IsEnabled 'ZIP Definitions enables tab.'
    Select-BcScopeUiChoice $controls.ComponentOperator 'Only'
    $components.History.IsChecked=$true
    Invoke-BcScopeUiClick $components.History
    Assert-BcScopeUi ($controls.HistorySection.IsEnabled -and -not $controls.VersionSection.IsEnabled -and -not $controls.CommentSection.IsEnabled) 'Component applicability.'
    Select-BcScopeUiChoice $controls.UserOperator 'Only'
    Assert-BcScopeUi (-not $controls.Apply.IsEnabled) 'Empty user criterion.'
    $controls.UserText.Text='João'
    Assert-BcScopeUi $controls.Apply.IsEnabled 'Valid criterion.'
    Invoke-BcScopeUiClick $controls.Apply
}
Assert-BcScopeUi ($null -ne $result -and $result.Effective.UserText -eq 'João') 'Applied effective state.'
Assert-BcScopeUi ('webp' -notin $result.Effective.FormatKeys -and 'svg' -in $result.Effective.FormatKeys) 'Partial selection preserved.'
$cancelled=Show-BcScanScopeWindow -PreviousDraft $result.Draft -EngineeringInteractionTest {
    param($window,$controls,$state,$categories,$formats,$components)
    Assert-BcScopeUi ($controls.UserText.Text -eq 'João') 'Reopen preserves applied draft.'
    Invoke-BcScopeUiClick $controls.Reset
    Assert-BcScopeUi (Test-BcScanScopeComplete $state.effective) 'Restore complete comparison.'
    Invoke-BcScopeUiClick $controls.Cancel
}
Assert-BcScopeUi ($null -eq $cancelled -and $result.Draft.UserText -eq 'João') 'Cancel discards changes.'
'Scan scope WPF interaction fixtures passed.'

$neutral=Show-BcScanScopeWindow -PreviousDraft $result.Draft -EngineeringInteractionTest {
    param($window,$controls,$state,$categories,$formats,$components)
    Select-BcScopeUiChoice $controls.HistorySide 'B'
    Select-BcScopeUiChoice $controls.HistoryRecords 'Different'
    Select-BcScopeUiChoice $controls.AttributeOperator 'Only'
    $controls.AttributeText.Text='Sintético'
    Select-BcScopeUiChoice $controls.UserOperator 'All'
    Assert-BcScopeUi ($state.effective.HistorySide -ceq 'B' -and $state.effective.HistoryRecords -ceq 'Different') 'Keep qualifiers while another history operator applies'
    Select-BcScopeUiChoice $controls.AttributeOperator 'All'
    Assert-BcScopeUi ($controls.HistorySide.SelectedItem.Tag -ceq 'Both' -and $controls.HistoryRecords.SelectedItem.Tag -ceq 'All') 'Clearing the last history operator resets qualifiers visibly'
    Select-BcScopeUiChoice $controls.FormatOperator 'All'
    Select-BcScopeUiChoice $controls.ComponentOperator 'All'
    Assert-BcScopeUi ($state.effective.ReviewEol -ceq 'Disregard') 'Neutralizing searches preserves independent review policy'
    Assert-BcScopeUi ((Get-BcScanCoverageKind $state.effective) -ceq 'FullWithReviewPolicy') 'Manual neutralization restores integral coverage'
    Invoke-BcScopeUiClick $controls.Apply
}
$equivalentRestore=New-BcScanScopeDraft
$equivalentRestore.ReviewEol='Disregard'
foreach($key in $equivalentRestore.Keys){
    Assert-BcScopeUi ((ConvertTo-Json -InputObject $neutral.Draft[$key] -Compress) -ceq (ConvertTo-Json -InputObject $equivalentRestore[$key] -Compress)) ('Same effective value after reset: '+$key)
}
$standalone=Show-BcScanScopeWindow -PreviousDraft $neutral.Draft -EngineeringInteractionTest {
    param($window,$controls,$state,$categories,$formats,$components)
    Assert-BcScopeUi (-not (Test-BcScanInvestigationActive $state.effective)) 'Reopen does not revive the discarded search'
    Select-BcScopeUiChoice $controls.HistoryRecords 'Different'
    Assert-BcScopeUi ((Get-BcScanCoverageKind $state.effective) -ceq 'SelectedInvestigation') 'Explicit standalone history restriction is still valid'
    Invoke-BcScopeUiClick $controls.Apply
}
$outside=Show-BcScanScopeWindow -PreviousDraft $standalone.Draft -EngineeringInteractionTest {
    param($window,$controls,$state,$categories,$formats,$components)
    Select-BcScopeUiChoice $controls.ComponentOperator 'Except'
    $components.History.IsChecked=$true
    Invoke-BcScopeUiClick $components.History
    Assert-BcScopeUi (-not $controls.HistorySection.IsEnabled -and -not (Test-BcScanInvestigationActive $state.effective)) 'Excluded component cannot restrict analysis'
    Invoke-BcScopeUiClick $controls.Apply
}
Assert-BcScopeUi ($outside.Draft.HistoryRecords -ceq 'All') 'Disabled values cannot leak into the next applied draft'
'PASS manual neutralization, valid standalone restriction and disabled fields'

$rootPolicy=Show-BcScanScopeWindow -EngineeringInteractionTest {
    param($window,$controls,$state)
    Assert-BcScopeUi ($controls.ReviewDefinitionRoot.SelectedItem.Tag -ceq 'Consider' -and
        $controls.ReviewDefinitionRoot.IsEnabled) 'Root review policy is available and off by default'
    Select-BcScopeUiChoice $controls.ReviewDefinitionRoot 'Disregard'
    Assert-BcScopeUi ($state.effective.ReviewDefinitionRoot -ceq 'Disregard' -and
        -not (Test-BcScanInvestigationActive $state.effective)) 'Review policy does not start an investigation'
    Invoke-BcScopeUiClick $controls.Apply
}
Assert-BcScopeUi ($rootPolicy.Draft.ReviewDefinitionRoot -ceq 'Disregard') 'Applied root review policy is retained'

$uuidChoice=Show-BcScanScopeWindow -PreviousDraft $rootPolicy.Draft -EngineeringInteractionTest {
    param($window,$controls,$state)
    Assert-BcScopeUi ($controls.ReviewDefinitionUuid.SelectedItem.Tag -ceq 'Consider' -and $controls.ReviewDefinitionUuid.IsEnabled) 'UUID option is independently off by default'
    Select-BcScopeUiChoice $controls.ReviewDefinitionUuid 'Disregard'
    Assert-BcScopeUi ($state.effective.ReviewDefinitionRoot -ceq 'Disregard' -and
        $state.effective.ReviewDefinitionUuid -ceq 'Disregard' -and -not (Test-BcScanInvestigationActive $state.effective)) 'Both XML review policies can be selected together'
    Invoke-BcScopeUiClick $controls.Apply
}
Assert-BcScopeUi ($uuidChoice.Draft.ReviewDefinitionUuid -ceq 'Disregard') 'UUID policy survives Apply'
