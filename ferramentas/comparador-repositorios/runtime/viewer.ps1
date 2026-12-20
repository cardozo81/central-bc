# Native WPF candidate. Sealed evidence; only explicit raster previews may reread hash-verified local sources.
. (Join-Path $PSScriptRoot 'presentation.ps1')
. (Join-Path $PSScriptRoot 'svg-preview.ps1')
. (Join-Path $PSScriptRoot 'bundle-export.ps1')
. (Join-Path $PSScriptRoot 'comparison-worker.ps1')
. (Join-Path $PSScriptRoot 'worker-progress.ps1')
. (Join-Path $PSScriptRoot 'directory-selection.ps1')
# Local WPF resources only; never accesses the comparison session.
function Set-BcViewerTheme($Target,[bool]$Dark){
    $palette=@{
        Window=@('#E2E8F0','#0F172A')
        Surface=@('#F1F5F9','#1E293B')
        Header=@('#E2E8F0','#334155')
        Text=@('#1F2937','#E5E7EB')
        Secondary=@('#475569','#CBD5E1')
        Divider=@('#64748B','#94A3B8')
        Action=@('#1D4ED8','#93C5FD')
        Selection=@('#DBEAFE','#1E3A5F')
        SelectionText=@('#1E40AF','#DBEAFE')
        Remove=@('#FEE2E2','#49252B')
        RemoveText=@('#991B1B','#FECACA')
        Add=@('#DCFCE7','#193D32')
        AddText=@('#166534','#BBF7D0')
        Attention=@('#FEF3C7','#42351D')
        AttentionText=@('#854D0E','#FDE68A')
        Match=@('#EDE9FE','#3B2B57')
        MatchText=@('#5B21B6','#E9D5FF')
        Unknown=@('#E2E8F0','#334155')
        UnknownText=@('#374151','#CBD5E1')
    }
    $index=if($Dark){1}else{0}
    $high=[Windows.SystemParameters]::HighContrast
    foreach($key in $palette.Keys){
        if($high){
            $brush=switch -Regex ($key){
                '^Selection$' {[Windows.SystemColors]::HighlightBrush;break}
                '^SelectionText$' {[Windows.SystemColors]::HighlightTextBrush;break}
                'Text$|^Secondary$|^Divider$|^Action$' {[Windows.SystemColors]::WindowTextBrush;break}
                default {[Windows.SystemColors]::WindowBrush}
            }
        }else{
            $brush=[Windows.Media.SolidColorBrush]::new([Windows.Media.ColorConverter]::ConvertFromString($palette[$key][$index]))
            $brush.Freeze()
        }
        $Target.Resources['Bc'+$key]=$brush
    }
    if($high){
        foreach($key in @([Windows.SystemColors]::WindowBrushKey,[Windows.SystemColors]::WindowTextBrushKey,[Windows.SystemColors]::ControlBrushKey,[Windows.SystemColors]::ControlTextBrushKey,[Windows.SystemColors]::HighlightBrushKey,[Windows.SystemColors]::HighlightTextBrushKey)){
            $Target.Resources.Remove($key)
        }
    }else{
        $Target.Resources[[Windows.SystemColors]::WindowBrushKey]=$Target.Resources['BcSurface']
        $Target.Resources[[Windows.SystemColors]::WindowTextBrushKey]=$Target.Resources['BcText']
        $Target.Resources[[Windows.SystemColors]::ControlBrushKey]=$Target.Resources['BcHeader']
        $Target.Resources[[Windows.SystemColors]::ControlTextBrushKey]=$Target.Resources['BcText']
        $Target.Resources[[Windows.SystemColors]::HighlightBrushKey]=$Target.Resources['BcSelection']
        $Target.Resources[[Windows.SystemColors]::HighlightTextBrushKey]=$Target.Resources['BcSelectionText']
    }
    $Target.Tag=if($Dark){'Dark'}else{'Light'}
}
function Expand-BcViewerXaml([string]$Markup){
    $styles=@'
  <Style x:Key="BcKeyboardFocus" TargetType="Control"><Setter Property="Template"><Setter.Value><ControlTemplate><Border BorderBrush="{DynamicResource BcAction}" BorderThickness="2" Margin="-2" IsHitTestVisible="False"/></ControlTemplate></Setter.Value></Setter></Style>
  <Style TargetType="CheckBox"><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/></Style>
  <Style TargetType="Expander"><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/></Style>
  <Style TargetType="ContextMenu"><Setter Property="Background" Value="{DynamicResource BcSurface}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/></Style>
  <Style TargetType="MenuItem"><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/><Style.Triggers><Trigger Property="IsHighlighted" Value="True"><Setter Property="Foreground" Value="{DynamicResource BcSelectionText}"/><Setter Property="Background" Value="{DynamicResource BcSelection}"/></Trigger></Style.Triggers></Style>
  <Style TargetType="ToolTip"><Setter Property="Background" Value="{DynamicResource BcSurface}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/><Setter Property="Padding" Value="8,4"/></Style>
  <Style TargetType="TextBox"><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/><Setter Property="Background" Value="{DynamicResource BcSurface}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/><Setter Property="Padding" Value="4"/></Style>
  <Style TargetType="ComboBox"><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="Background" Value="{DynamicResource BcSurface}"/><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/><Setter Property="Padding" Value="4"/><Setter Property="MinHeight" Value="26"/></Style>
  <Style TargetType="TreeView"><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/><Setter Property="Background" Value="{DynamicResource BcSurface}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/></Style>
  <Style TargetType="TabControl"><Setter Property="Background" Value="{DynamicResource BcSurface}"/><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/><Setter Property="Padding" Value="2"/></Style>
  <Style TargetType="TabItem"><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="Background" Value="{DynamicResource BcHeader}"/><Setter Property="Padding" Value="8,4"/></Style>
  <Style TargetType="DataGridColumnHeader"><Setter Property="Background" Value="{DynamicResource BcHeader}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/><Setter Property="Padding" Value="6,4"/><Setter Property="FontWeight" Value="SemiBold"/></Style>
  <Style TargetType="Button"><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/><Setter Property="Padding" Value="8,4"/><Setter Property="Margin" Value="2"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="Background" Value="{DynamicResource BcSurface}"/><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/><Style.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource BcAction}"/></Trigger><Trigger Property="IsKeyboardFocused" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource BcAction}"/><Setter Property="BorderThickness" Value="2"/></Trigger><Trigger Property="IsPressed" Value="True"><Setter Property="Background" Value="{DynamicResource BcSelection}"/><Setter Property="Foreground" Value="{DynamicResource BcSelectionText}"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter Property="Foreground" Value="{DynamicResource BcSecondary}"/></Trigger></Style.Triggers></Style>
  <Style TargetType="DataGrid"><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/><Setter Property="Background" Value="{DynamicResource BcSurface}"/><Setter Property="RowBackground" Value="{DynamicResource BcSurface}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/><Setter Property="HorizontalGridLinesBrush" Value="{DynamicResource BcHeader}"/><Setter Property="CanUserResizeColumns" Value="True"/><Setter Property="AutoGenerateColumns" Value="False"/><Setter Property="IsReadOnly" Value="True"/><Setter Property="CanUserAddRows" Value="False"/><Setter Property="CanUserDeleteRows" Value="False"/><Setter Property="CanUserSortColumns" Value="False"/><Setter Property="EnableRowVirtualization" Value="True"/><Setter Property="EnableColumnVirtualization" Value="True"/><Setter Property="ScrollViewer.HorizontalScrollBarVisibility" Value="Auto"/><Setter Property="ScrollViewer.VerticalScrollBarVisibility" Value="Auto"/><Setter Property="ScrollViewer.CanContentScroll" Value="True"/><Setter Property="GridLinesVisibility" Value="Horizontal"/><Setter Property="HeadersVisibility" Value="Column"/></Style>
  <Style x:Key="BcEvidenceCell" TargetType="DataGridCell"><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/><Style.Triggers><Trigger Property="IsSelected" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource BcAction}"/><Setter Property="FontWeight" Value="SemiBold"/></Trigger><Trigger Property="IsKeyboardFocusWithin" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource BcAction}"/></Trigger></Style.Triggers></Style>
  <Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"/>
  <Style TargetType="TreeViewItem"><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/></Style>
  <Style TargetType="ComboBoxItem"><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="Background" Value="{DynamicResource BcSurface}"/><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/></Style>
'@
    if(([regex]::Matches($Markup,'<!-- BcSharedStyles -->')).Count -ne 1){throw 'Expected one shared viewer resource marker.'}
    return $Markup.Replace('<!-- BcSharedStyles -->',$styles)
}
# Presentation only; the raw byte count remains authoritative.
function Format-BcViewerSize($Bytes,[switch]$Exact){
    if($null -eq $Bytes){return '—'}
    $n=[decimal]$Bytes
    if($n -lt 0){return '—'}
    $culture=[Globalization.CultureInfo]::GetCultureInfo('pt-BR')
    if($Exact){return $n.ToString('N0',$culture)+' bytes'}
    if($n -lt 1KB){return $n.ToString('N0',$culture)+' B'}
    if($n -lt 1MB){return ($n/1KB).ToString('0.##',$culture)+' KB'}
    return ($n/1MB).ToString('0.##',$culture)+' MB'
}
function Show-BcComparisonViewer {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Session,[scriptblock]$EngineeringInteractionTest,[scriptblock]$EngineeringExportSelection,[scriptblock]$EngineeringClipboard,[hashtable]$ExportLimits=@{MaxUncompressedBytes=[long]1073741824;MaxEntries=100000})
    if(($EngineeringExportSelection -or $EngineeringClipboard) -and -not $EngineeringInteractionTest){throw 'Engineering overrides are restricted to interaction tests.'}
    Assert-BcReadablePresentationSession $Session
    $diagnosticOnly=$Session.status -ceq 'Partial'
    if([Threading.Thread]::CurrentThread.GetApartmentState() -ne [Threading.ApartmentState]::STA){throw 'WPF requires an STA host.'}
    Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
    $xaml=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Central BC - Comparador experimental" Width="1200" Height="780" MinWidth="800" MinHeight="420" WindowState="Maximized" Background="{DynamicResource BcWindow}" Foreground="{DynamicResource BcText}" FontFamily="Segoe UI" FontSize="13">
 <Window.Resources>
  <!-- BcSharedStyles -->
  <ContextMenu x:Key="FilePathMenu"><MenuItem Header="Copiar caminho absoluto — A" IsEnabled="False"/><MenuItem Header="Copiar caminho absoluto — B" IsEnabled="False"/><MenuItem Header="Copiar caminhos absolutos — A e B" IsEnabled="False"/><Separator/><MenuItem Header="Copiar caminho relativo da listagem" IsEnabled="False"/></ContextMenu>
  <ItemsPanelTemplate x:Key="DiffSegmentsPanel"><StackPanel Orientation="Horizontal"/></ItemsPanelTemplate>
  <ItemsPanelTemplate x:Key="DiffWrappedPanel"><WrapPanel Orientation="Horizontal"/></ItemsPanelTemplate>
  <Style x:Key="DiffSegmentsStyle" TargetType="ItemsControl">
   <Setter Property="ItemsPanel" Value="{StaticResource DiffSegmentsPanel}"/>
   <Style.Triggers><DataTrigger Binding="{Binding Tag,RelativeSource={RelativeSource AncestorType={x:Type DataGrid}}}" Value="Wrap"><Setter Property="ItemsPanel" Value="{StaticResource DiffWrappedPanel}"/><Setter Property="MaxWidth" Value="{Binding ActualWidth,RelativeSource={RelativeSource AncestorType={x:Type DataGridCell}}}"/></DataTrigger></Style.Triggers>
  </Style>
  <DataTemplate x:Key="DiffSegmentTemplate"><TextBlock Text="{Binding text}" FontFamily="Consolas"><TextBlock.Style><Style TargetType="TextBlock"><Style.Triggers><DataTrigger Binding="{Binding Tag,RelativeSource={RelativeSource AncestorType={x:Type DataGrid}}}" Value="Wrap"><Setter Property="TextWrapping" Value="Wrap"/><Setter Property="MaxWidth" Value="{Binding ActualWidth,RelativeSource={RelativeSource AncestorType={x:Type DataGridCell}}}"/></DataTrigger><DataTrigger Binding="{Binding tone}" Value="Remove"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding tone}" Value="Add"><Setter Property="Background" Value="{DynamicResource BcAdd}"/><Setter Property="Foreground" Value="{DynamicResource BcAddText}"/></DataTrigger><DataTrigger Binding="{Binding filterHit}" Value="True"><Setter Property="TextDecorations" Value="Underline"/><Setter Property="FontWeight" Value="Bold"/><Setter Property="Background" Value="{DynamicResource BcMatch}"/><Setter Property="Foreground" Value="{DynamicResource BcMatchText}"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock></DataTemplate>
  <DataTemplate x:Key="WorkbookFormulaSegmentTemplate"><TextBlock Text="{Binding text}" FontFamily="Consolas" TextWrapping="Wrap" MaxWidth="{Binding ActualWidth,RelativeSource={RelativeSource AncestorType={x:Type DataGridCell}}}"><TextBlock.Style><Style TargetType="TextBlock"><Style.Triggers><DataTrigger Binding="{Binding tone}" Value="Remove"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding tone}" Value="Add"><Setter Property="Background" Value="{DynamicResource BcAdd}"/><Setter Property="Foreground" Value="{DynamicResource BcAddText}"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock></DataTemplate>
 </Window.Resources>
 <DockPanel Margin="8">
  <ScrollViewer Name="HeaderScroll" DockPanel.Dock="Top" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><StackPanel>
   <DockPanel LastChildFill="True"><WrapPanel DockPanel.Dock="Right" MaxWidth="580"><Button Name="ThemeToggle" Content="Tema escuro" ToolTip="Alternar aparência técnica clara/escura" AutomationProperties.Name="Alternar tema"/><Button Name="ToggleListWide" Content="Lista ampla" ToolTip="Ampliar lista de arquivos" AutomationProperties.Name="Lista ampla"/><Button Name="ToggleSidebar" Content="Recolher arquivos" ToolTip="Ocultar ou restaurar a navegação" AutomationProperties.Name="Recolher arquivos"/><Button Name="ToggleFocus" Content="Expandir visualização" ToolTip="F11: alternar modo foco; Esc: restaurar" AutomationProperties.Name="Expandir visualização"/></WrapPanel><TextBlock FontSize="18" FontWeight="SemiBold" Text="Comparador de Repositórios" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/></DockPanel>
   <StackPanel Name="HeaderDetails"><TextBlock Name="Summary" TextWrapping="Wrap" Margin="0,2"/><Expander Header="Detalhes da sessão" IsExpanded="False"><ScrollViewer MaxHeight="160" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto"><TextBlock Name="Roots" TextWrapping="Wrap" Margin="4"/></ScrollViewer></Expander></StackPanel>
   <StackPanel Name="FilterBar"><TextBlock Name="FilterInfo" Margin="0,2" Foreground="{DynamicResource BcSecondary}" TextWrapping="Wrap" AutomationProperties.Name="Situação dos filtros aplicados"/>
   <StackPanel Name="GlobalFilters" Margin="0,2"><WrapPanel><StackPanel Orientation="Horizontal"><TextBox Name="Query" AutomationProperties.Name="Pesquisar arquivo" Width="200" Margin="6,0"/><Button Name="Apply" Content="Filtrar" AutomationProperties.Name="Filtrar"/></StackPanel><StackPanel Orientation="Horizontal"><TextBlock Text="Condição" VerticalAlignment="Center"/><ComboBox Name="Category" DisplayMemberPath="Label" SelectedValuePath="Key" AutomationProperties.Name="Condição dos arquivos" Width="230" ToolTip="Todas as divergências e pendências: inclui arquivos diferentes, exclusivos A/B, conflito de tipo e inconclusivos; exclui iguais e diretórios comuns. Arquivos diferentes: somente pares A/B com diferença binária comprovada." Margin="6,0"/></StackPanel><StackPanel Orientation="Horizontal"><TextBlock Text="Revisão" VerticalAlignment="Center"/><ComboBox Name="ReviewFilter" ToolTip="Prioridade calculada; não altera classificação nem revisão humana." DisplayMemberPath="Label" SelectedValuePath="Key" AutomationProperties.Name="Prioridade de revisão" Width="190" Margin="6,0"/></StackPanel><StackPanel Name="InvestigationFilterPanel" Orientation="Horizontal" Visibility="Collapsed"><TextBlock Text="Investigação" VerticalAlignment="Center"/><ComboBox Name="InvestigationFilter" DisplayMemberPath="Label" SelectedValuePath="Key" Width="190" Margin="6,0" AutomationProperties.Name="Correspondência de investigação" ToolTip="Filtra somente a evidência já capturada. Para alterar os critérios executados, inicie nova varredura."/></StackPanel><Button Name="ClearFilters" Content="Limpar filtros" ToolTip="Restaurar os seletores padrão, mantendo o diretório atual." AutomationProperties.Name="Limpar filtros"/><Button Name="ShowAdvanced" Content="Filtros avançados ▾" ToolTip="Abrir ou recolher os demais filtros" AutomationProperties.Name="Filtros avançados ▾"/><Button Name="IncompleteDiagnostics" Content="Diagnóstico de incompletudes" IsEnabled="False" ToolTip="Consolidar causas dos arquivos incompletos da sessão atual" AutomationProperties.Name="Diagnóstico de incompletudes"/><Button Name="ShowExports" Content="Exportar…" AutomationProperties.Name="Opções de exportação"/></WrapPanel><Border Name="AdvancedPanel" Visibility="Collapsed" Background="{DynamicResource BcSurface}" BorderBrush="{DynamicResource BcDivider}" BorderThickness="1" Padding="4"><ScrollViewer MaxHeight="150" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><WrapPanel><StackPanel Orientation="Horizontal"><TextBlock Text="Arquivos • tipo" VerticalAlignment="Center"/><ComboBox Name="ContentKind" ToolTip="Tipo de conteúdo identificado na sessão, sem nova varredura." DisplayMemberPath="Label" SelectedValuePath="Key" AutomationProperties.Name="Tipo de conteúdo" Width="200" Margin="6,0"/></StackPanel><StackPanel Orientation="Horizontal"><TextBlock Text="ZIP • condição" VerticalAlignment="Center"/><ComboBox AutomationProperties.Name="Condição do conteúdo ZIP" Name="PackageFilter" ToolTip="Condição do conteúdo ZIP, distinta da condição binária." DisplayMemberPath="Label" SelectedValuePath="Key" Width="165" Margin="6,0"/></StackPanel><StackPanel Orientation="Horizontal"><TextBlock Text="Pesquisa • campo e modo" VerticalAlignment="Center"/><ComboBox AutomationProperties.Name="Campo da pesquisa global" Name="SearchField" ToolTip="Pesquisar caminho completo ou apenas nome." Width="125" Margin="4,0"/><ComboBox AutomationProperties.Name="Modo da pesquisa global" Name="SearchMode" ToolTip="Modo de correspondência do texto no campo escolhido." Width="115" Margin="4,0"/></StackPanel><StackPanel Orientation="Horizontal"><CheckBox Name="CaseSensitive" ToolTip="Considerar diferenças entre letras maiúsculas e minúsculas." Content="Distinguir caixa" VerticalAlignment="Center" Margin="4,0"/><CheckBox Name="IncompleteOnly" ToolTip="Exibir somente registros com cobertura incompleta." Content="Cobertura: somente incompletas" VerticalAlignment="Center" Margin="6,0"/></StackPanel></WrapPanel></ScrollViewer></Border><WrapPanel Name="ExportPanel" Visibility="Collapsed"><StackPanel Orientation="Horizontal"><Button Name="Export" Content="Exportar ZIP" AutomationProperties.Name="Exportar ZIP"/><Button Name="ExportList" Content="Exportar lista TXT" AutomationProperties.Name="Exportar lista TXT"/><Button Name="OpenExport" Content="Abrir pasta exportada" IsEnabled="False" AutomationProperties.Name="Abrir pasta exportada"/></StackPanel></WrapPanel></StackPanel></StackPanel>
  </StackPanel></ScrollViewer>
   <TextBlock Name="SessionNotice" DockPanel.Dock="Top" TextWrapping="Wrap" Text="Experimental - evidência da sessão; prévias locais verificam o SHA-256." Foreground="{DynamicResource BcSecondary}" Margin="0,4"/>
  <TextBlock Name="Status" DockPanel.Dock="Bottom" TextWrapping="Wrap" Margin="0,6" Foreground="{DynamicResource BcSecondary}"/>
  <Grid>
   <Grid.ColumnDefinitions><ColumnDefinition Name="FileColumn" Width="3*" MinWidth="200"/><ColumnDefinition Name="DividerColumn" Width="6"/><ColumnDefinition Name="EvidenceColumn" Width="7*" MinWidth="360"/></Grid.ColumnDefinitions>
   <DockPanel Name="NavigationPanel" Grid.Column="0">
    <StackPanel DockPanel.Dock="Top"><WrapPanel><TextBlock Text="Arquivos" FontWeight="SemiBold" FontSize="15" VerticalAlignment="Center" Margin="4"/><Button Name="ColumnChooser" Content="Colunas…" ToolTip="Personalizar colunas visíveis" AutomationProperties.Name="Colunas…"/><Button Name="FitColumns" Content="Ajustar colunas" ToolTip="Ajustar às células da página atual" AutomationProperties.Name="Ajustar colunas"/></WrapPanel><Expander Name="FolderTreePanel" Header="Pastas" IsExpanded="False"><StackPanel><WrapPanel><Button Name="BrowseRoot" Content="Raiz" AutomationProperties.Name="Raiz"/><Button Name="BrowseUp" Content="Subir" AutomationProperties.Name="Subir"/><TextBlock Name="Directory" VerticalAlignment="Center" TextWrapping="Wrap"/></WrapPanel><CheckBox Name="FolderMode" Content="Navegar por diretório" Margin="4"/><TreeView Name="Folders" AutomationProperties.Name="Árvore de diretórios" Height="165" Margin="0,4" VirtualizingStackPanel.IsVirtualizing="True" VirtualizingStackPanel.VirtualizationMode="Recycling" ScrollViewer.HorizontalScrollBarVisibility="Auto" ScrollViewer.VerticalScrollBarVisibility="Auto"/></StackPanel></Expander></StackPanel><WrapPanel DockPanel.Dock="Bottom"><Button Name="Previous" Content="Anterior" AutomationProperties.Name="Anterior"/><Button Name="Next" Content="Próxima" AutomationProperties.Name="Próxima"/><TextBlock Name="PageInfo" VerticalAlignment="Center"/></WrapPanel>
    <DataGrid Name="Files" SelectionMode="Single" AutomationProperties.Name="Arquivos comparados"><DataGrid.RowStyle><Style TargetType="DataGridRow"><Setter Property="ContextMenu" Value="{StaticResource FilePathMenu}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Style.Triggers><DataTrigger Binding="{Binding Category}" Value="Equal"><Setter Property="Background" Value="{DynamicResource BcSurface}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/></DataTrigger><DataTrigger Binding="{Binding Category}" Value="Different"><Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="Foreground" Value="{DynamicResource BcAttentionText}"/></DataTrigger><DataTrigger Binding="{Binding Category}" Value="OnlyA"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding Category}" Value="OnlyB"><Setter Property="Background" Value="{DynamicResource BcSelection}"/><Setter Property="Foreground" Value="{DynamicResource BcSelectionText}"/></DataTrigger><DataTrigger Binding="{Binding Category}" Value="Inconclusive"><Setter Property="Background" Value="{DynamicResource BcUnknown}"/><Setter Property="Foreground" Value="{DynamicResource BcUnknownText}"/></DataTrigger><DataTrigger Binding="{Binding PackageCondition}" Value="PackagingOnly"><Setter Property="Background" Value="{DynamicResource BcMatch}"/><Setter Property="Foreground" Value="{DynamicResource BcMatchText}"/></DataTrigger><Trigger Property="IsSelected" Value="True"><Setter Property="FontWeight" Value="SemiBold"/></Trigger></Style.Triggers></Style></DataGrid.RowStyle><DataGrid.Columns><DataGridTextColumn Header="Caminho" Binding="{Binding Path}" Width="*" MinWidth="100"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip"><Setter.Value><ToolTip MaxWidth="720"><TextBlock Text="{Binding PlacementTarget.DataContext.Path,RelativeSource={RelativeSource AncestorType={x:Type ToolTip}}}" TextWrapping="Wrap"/></ToolTip></Setter.Value></Setter><Setter Property="ToolTipService.ShowDuration" Value="30000"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Condição binária" Binding="{Binding CategoryLabel}" Width="120" MinWidth="90"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding CategoryLabel}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Conteúdo ZIP" Binding="{Binding PackageConditionLabel}" Width="110" Visibility="Collapsed"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding PackageConditionLabel}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Prioridade de revisão" Binding="{Binding ReviewPriorityLabel}" Width="135" MinWidth="90"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding ReviewPriorityLabel}"/><Style.Triggers><DataTrigger Binding="{Binding ReviewPriority}" Value="ReviewHigh"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/><Setter Property="FontWeight" Value="SemiBold"/></DataTrigger><DataTrigger Binding="{Binding ReviewPriority}" Value="ReviewIdeal"><Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="Foreground" Value="{DynamicResource BcAttentionText}"/><Setter Property="FontWeight" Value="SemiBold"/></DataTrigger><DataTrigger Binding="{Binding ReviewPriority}" Value="ReviewPoint"><Setter Property="Background" Value="{DynamicResource BcSelection}"/><Setter Property="Foreground" Value="{DynamicResource BcSelectionText}"/></DataTrigger><DataTrigger Binding="{Binding ReviewPriority}" Value="ReviewUndetermined"><Setter Property="Background" Value="{DynamicResource BcUnknown}"/><Setter Property="Foreground" Value="{DynamicResource BcUnknownText}"/></DataTrigger><DataTrigger Binding="{Binding IsSelected,RelativeSource={RelativeSource AncestorType={x:Type DataGridRow}}}" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource BcAction}"/><Setter Property="BorderThickness" Value="1"/></DataTrigger></Style.Triggers></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Tipo" Binding="{Binding ContentKindLabel}" Width="145" Visibility="Collapsed"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding ContentKindLabel}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Investigação" Binding="{Binding ScanInvestigationLabel}" Width="165" Visibility="Collapsed"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding ScanInvestigationLabel}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Correspondências" Binding="{Binding CorrespondenceLabel}" Width="250" Visibility="Collapsed"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding CorrespondenceLabel}"/><Style.Triggers><DataTrigger Binding="{Binding ScanInvestigation}" Value="Match"><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Background" Value="{DynamicResource BcMatch}"/><Setter Property="Foreground" Value="{DynamicResource BcMatchText}"/></DataTrigger><Trigger Property="IsSelected" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource BcAction}"/><Setter Property="BorderThickness" Value="1"/></Trigger></Style.Triggers></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridCheckBoxColumn Header="Incompleto" Binding="{Binding Incomplete,Mode=OneWay}" Width="85"/><DataGridTextColumn Header="Tamanho A" Binding="{Binding ViewerSizeA}" SortMemberPath="SizeA" Width="100" Visibility="Collapsed"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding ViewerBytesA}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Tamanho B" Binding="{Binding ViewerSizeB}" SortMemberPath="SizeB" Width="100" Visibility="Collapsed"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding ViewerBytesB}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn></DataGrid.Columns></DataGrid>
   </DockPanel>
   <GridSplitter Name="PanelDivider" AutomationProperties.Name="Redimensionar lista de arquivos e evidências" Grid.Column="1" HorizontalAlignment="Stretch" ResizeDirection="Columns" ResizeBehavior="PreviousAndNext" Background="{DynamicResource BcDivider}"/>
   <DockPanel Name="EvidencePanel" Grid.Column="2" Margin="8,0,0,0">
    <Border DockPanel.Dock="Top" Background="{DynamicResource BcHeader}" BorderBrush="{DynamicResource BcDivider}" BorderThickness="0,0,0,1" Padding="6"><StackPanel><DockPanel LastChildFill="True"><StackPanel Name="EvidenceFontPanel" Orientation="Horizontal" DockPanel.Dock="Right" AutomationProperties.Name="Zoom do conteúdo da evidência"><Button AutomationProperties.Name="Reduzir fonte da evidência" Name="ZoomOut" Content="−" ToolTip="Reduzir fonte"/><Button AutomationProperties.Name="Restaurar zoom da evidência" Name="ZoomReset" Content="100%" ToolTip="Restaurar fonte"/><Button AutomationProperties.Name="Ampliar fonte da evidência" Name="ZoomIn" Content="+" ToolTip="Ampliar fonte"/></StackPanel><StackPanel><DockPanel LastChildFill="True"><TextBlock DockPanel.Dock="Left" Margin="0,0,4,0" FontFamily="Segoe MDL2 Assets" ToolTip="{Binding SelectedItem.ContentKindLabel,ElementName=Files}" AutomationProperties.Name="{Binding SelectedItem.ContentKindLabel,ElementName=Files}"><TextBlock.Style><Style TargetType="TextBlock"><Setter Property="Text" Value="&#xE7C3;"/><Style.Triggers><DataTrigger Binding="{Binding SelectedItem.ContentKind,ElementName=Files}" Value="Zip"><Setter Property="Text" Value="&#xE7B8;"/></DataTrigger><DataTrigger Binding="{Binding SelectedItem,ElementName=Files}" Value="{x:Null}"><Setter Property="Visibility" Value="Collapsed"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock><TextBlock FontSize="15" FontWeight="SemiBold" TextTrimming="CharacterEllipsis" Text="{Binding SelectedItem.ViewerFileName,ElementName=Files}" AutomationProperties.Name="Arquivo selecionado"/></DockPanel><TextBox Name="Selected" FontSize="12" Foreground="{DynamicResource BcSecondary}" IsReadOnly="True" BorderThickness="0" Padding="0" Background="{DynamicResource BcHeader}" HorizontalScrollBarVisibility="Auto" TextWrapping="NoWrap" AutomationProperties.Name="Caminho relativo integral (selecionável para cópia)" ToolTip="{Binding Text,RelativeSource={RelativeSource Self}}"/></StackPanel></DockPanel><WrapPanel DataContext="{Binding SelectedItem,ElementName=Files}"><TextBlock Text="Cobertura incompleta" Foreground="{DynamicResource BcRemoveText}" FontWeight="SemiBold" Margin="0,2,12,0"><TextBlock.Style><Style TargetType="TextBlock"><Setter Property="Visibility" Value="Collapsed"/><Style.Triggers><DataTrigger Binding="{Binding Incomplete}" Value="True"><Setter Property="Visibility" Value="Visible"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock><TextBlock Text="{Binding CategoryLabel}" FontWeight="SemiBold" Margin="0,2,12,0"/><TextBlock Text="{Binding ReviewPriorityLabel}" FontWeight="SemiBold" Margin="0,2,12,0"/></WrapPanel></StackPanel></Border>
    <StackPanel DockPanel.Dock="Top" Margin="0,3"><Border Name="ReviewNotice" Visibility="Collapsed" Background="{DynamicResource BcAttention}" BorderBrush="{DynamicResource BcDivider}" BorderThickness="1" CornerRadius="4" Padding="6" Margin="0,2"><TextBlock Name="ReviewInfo" TextWrapping="Wrap" Foreground="{DynamicResource BcAttentionText}" AutomationProperties.Name="Cobertura e revisão humana das diferenças"/></Border><ScrollViewer Name="DiffToolbar" MaxHeight="136" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><StackPanel><WrapPanel><StackPanel Orientation="Horizontal"><Button AutomationProperties.Name="Seção anterior" Name="SectionPrev" Content="← Seção" ToolTip="Seção de diff anterior" IsEnabled="False"/><TextBlock Name="SectionPosition" Text="0 de 0" VerticalAlignment="Center" Margin="4"/><Button AutomationProperties.Name="Próxima seção" Name="SectionNext" Content="Seção →" ToolTip="Próxima seção de diff" IsEnabled="False"/></StackPanel><Button Name="MarkReviewed" Content="Marcar como revisada" IsEnabled="False" ToolTip="Confirmação humana local e reversível; não altera a evidência nem o aceite" AutomationProperties.Name="Marcar como revisada"/></WrapPanel><WrapPanel><StackPanel Orientation="Horizontal"><TextBlock Text="Seção" VerticalAlignment="Center"/><ComboBox Name="Sections" AutomationProperties.Name="Seção de evidência" Width="220" Margin="4"><ComboBox.ItemTemplate><DataTemplate><TextBlock Text="{Binding reviewLabel}" ToolTip="{Binding label}" TextTrimming="CharacterEllipsis"/></DataTemplate></ComboBox.ItemTemplate></ComboBox></StackPanel><StackPanel Orientation="Horizontal"><ComboBox Name="Mode" AutomationProperties.Name="Modo de comparação" Width="115" Margin="4"/></StackPanel><StackPanel Orientation="Horizontal"><Button Name="DiffPrev" Content="← Pág. diff" ToolTip="Página anterior do diff" AutomationProperties.Name="Página anterior do diff"/><Button Name="DiffNext" Content="Pág. diff →" ToolTip="Próxima página do diff" AutomationProperties.Name="Próxima página do diff"/></StackPanel><StackPanel Orientation="Horizontal"><Button AutomationProperties.Name="Alteração anterior" Name="ChangePrev" Content="Alt. anterior" ToolTip="Alteração anterior"/><Button AutomationProperties.Name="Próxima alteração" Name="ChangeNext" Content="Próx. alteração" ToolTip="Próxima alteração"/></StackPanel><StackPanel Orientation="Horizontal"><TextBox Name="DiffQuery" AutomationProperties.Name="Pesquisar texto na seção" Width="120" Margin="4" ToolTip="Pesquisar texto literal na seção atual"/><Button AutomationProperties.Name="Localizar próxima ocorrência no diff" Name="DiffFind" Content="Próx. ocorrência" ToolTip="Localizar a próxima ocorrência literal na seção atual"/></StackPanel><StackPanel Orientation="Horizontal"><CheckBox Name="FilterHighlights" AutomationProperties.Name="Realces do filtro de investigação" Content="Realces do filtro" IsChecked="True" VerticalAlignment="Center" Margin="6" Visibility="Collapsed" ToolTip="Destaca ocorrências literais dos critérios positivos nos lados com correspondências. Consulte Correspondências para os registros confirmados."/></StackPanel><StackPanel Orientation="Horizontal"><CheckBox Name="FoldContext" AutomationProperties.Name="Recolher contexto de linhas iguais" Content="Recolher contexto" IsChecked="True" VerticalAlignment="Center" Margin="6"/><Button AutomationProperties.Name="Copiar linha capturada" Name="CopyLine" Content="Copiar linha" ToolTip="Copia a linha capturada selecionada, incluindo terminador"/></StackPanel><StackPanel Orientation="Horizontal"><CheckBox Name="WrapLines" AutomationProperties.Name="Quebra visual das linhas" IsChecked="True" Content="Quebrar linhas" VerticalAlignment="Center" Margin="6" ToolTip="Quebra apenas visual, preserva a linha original"/></StackPanel></WrapPanel><TextBlock Name="DiffInfo" TextWrapping="Wrap" Foreground="{DynamicResource BcSecondary}"/></StackPanel></ScrollViewer></StackPanel>
    <TabControl Name="EvidenceTabs" AutomationProperties.Name="Evidências disponíveis para o arquivo selecionado">
      <TabControl.Template><ControlTemplate TargetType="TabControl"><DockPanel KeyboardNavigation.TabNavigation="Local"><ScrollViewer DockPanel.Dock="Top" HorizontalScrollBarVisibility="Auto" VerticalScrollBarVisibility="Disabled" Focusable="False" CanContentScroll="False"><TabPanel IsItemsHost="True" KeyboardNavigation.TabNavigation="Once" KeyboardNavigation.DirectionalNavigation="Contained"/></ScrollViewer><Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" Padding="{TemplateBinding Padding}"><ContentPresenter x:Name="PART_SelectedContentHost" ContentSource="SelectedContent" KeyboardNavigation.TabNavigation="Local"/></Border></DockPanel></ControlTemplate></TabControl.Template>
     <TabItem Name="DiffTab" Header="Diff"><Grid>
       <TextBlock Name="NoDiff" AutomationProperties.Name="Estado da evidência textual" Visibility="Collapsed" TextWrapping="Wrap" Margin="20" Foreground="{DynamicResource BcSecondary}" FontSize="14" Panel.ZIndex="2"/>
       <DataGrid Name="Split" GridLinesVisibility="All" VerticalGridLinesBrush="{DynamicResource BcDivider}" FontFamily="Consolas" Tag="Scroll" SelectionMode="Single" SelectionUnit="CellOrRowHeader" CanUserReorderColumns="False" AutomationProperties.Name="Comparação lado a lado A e B">
        <DataGrid.RowStyle><Style TargetType="DataGridRow"><Style.Triggers><DataTrigger Binding="{Binding kind}" Value="Remove"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding kind}" Value="Add"><Setter Property="Background" Value="{DynamicResource BcAdd}"/><Setter Property="Foreground" Value="{DynamicResource BcAddText}"/></DataTrigger></Style.Triggers></Style></DataGrid.RowStyle>
        <DataGrid.Columns><DataGridTextColumn Header="A" Binding="{Binding lineA}" Width="40"/><DataGridTemplateColumn Header="REPOSITÓRIO A" Width="SizeToCells" MinWidth="140"><DataGridTemplateColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Style.Triggers><DataTrigger Binding="{Binding toneA}" Value="Remove"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger></Style.Triggers></Style></DataGridTemplateColumn.CellStyle><DataGridTemplateColumn.CellTemplate><DataTemplate><Grid><DockPanel><TextBlock DockPanel.Dock="Left" Text="−" Margin="0,0,4,0" FontWeight="Bold" AutomationProperties.Name="Remoção"><TextBlock.Style><Style TargetType="TextBlock"><Setter Property="Visibility" Value="Collapsed"/><Style.Triggers><DataTrigger Binding="{Binding toneA}" Value="Remove"><Setter Property="Visibility" Value="Visible"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock><ItemsControl ItemsSource="{Binding segmentsA}" Style="{StaticResource DiffSegmentsStyle}" ItemTemplate="{StaticResource DiffSegmentTemplate}"/></DockPanel><TextBlock Text="—" AutomationProperties.Name="Sem linha correspondente neste lado" ToolTip="Sem linha correspondente neste lado" Foreground="{DynamicResource BcSecondary}"><TextBlock.Style><Style TargetType="TextBlock"><Setter Property="Visibility" Value="Collapsed"/><Style.Triggers><DataTrigger Binding="{Binding lineA}" Value="{x:Null}"><Setter Property="Visibility" Value="Visible"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock></Grid></DataTemplate></DataGridTemplateColumn.CellTemplate></DataGridTemplateColumn><DataGridTextColumn Header="EOL A" Binding="{Binding endingA}" Width="55"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Style.Triggers><DataTrigger Binding="{Binding eolOnly}" Value="True"><Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="ToolTip" Value="Somente a quebra de linha mudou"/><Setter Property="Foreground" Value="{DynamicResource BcAttentionText}"/></DataTrigger></Style.Triggers></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="B" Binding="{Binding lineB}" Width="40"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/><Setter Property="BorderThickness" Value="3,0,0,0"/></Style></DataGridTextColumn.CellStyle><DataGridTextColumn.HeaderStyle><Style TargetType="DataGridColumnHeader" BasedOn="{StaticResource {x:Type DataGridColumnHeader}}"><Setter Property="BorderThickness" Value="3,0,0,1"/></Style></DataGridTextColumn.HeaderStyle></DataGridTextColumn><DataGridTemplateColumn Header="REPOSITÓRIO B" Width="SizeToCells" MinWidth="140"><DataGridTemplateColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Style.Triggers><DataTrigger Binding="{Binding toneB}" Value="Add"><Setter Property="Background" Value="{DynamicResource BcAdd}"/><Setter Property="Foreground" Value="{DynamicResource BcAddText}"/></DataTrigger></Style.Triggers></Style></DataGridTemplateColumn.CellStyle><DataGridTemplateColumn.CellTemplate><DataTemplate><Grid><DockPanel><TextBlock DockPanel.Dock="Left" Text="+" Margin="0,0,4,0" FontWeight="Bold" AutomationProperties.Name="Adição"><TextBlock.Style><Style TargetType="TextBlock"><Setter Property="Visibility" Value="Collapsed"/><Style.Triggers><DataTrigger Binding="{Binding toneB}" Value="Add"><Setter Property="Visibility" Value="Visible"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock><ItemsControl ItemsSource="{Binding segmentsB}" Style="{StaticResource DiffSegmentsStyle}" ItemTemplate="{StaticResource DiffSegmentTemplate}"/></DockPanel><TextBlock Text="—" AutomationProperties.Name="Sem linha correspondente neste lado" ToolTip="Sem linha correspondente neste lado" Foreground="{DynamicResource BcSecondary}"><TextBlock.Style><Style TargetType="TextBlock"><Setter Property="Visibility" Value="Collapsed"/><Style.Triggers><DataTrigger Binding="{Binding lineB}" Value="{x:Null}"><Setter Property="Visibility" Value="Visible"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock></Grid></DataTemplate></DataGridTemplateColumn.CellTemplate></DataGridTemplateColumn><DataGridTextColumn Header="EOL B" Binding="{Binding endingB}" Width="55"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Style.Triggers><DataTrigger Binding="{Binding eolOnly}" Value="True"><Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="ToolTip" Value="Somente a quebra de linha mudou"/><Setter Property="Foreground" Value="{DynamicResource BcAttentionText}"/></DataTrigger></Style.Triggers></Style></DataGridTextColumn.CellStyle></DataGridTextColumn></DataGrid.Columns>
       </DataGrid>
       <DataGrid Name="Unified" FontFamily="Consolas" Tag="Scroll" Visibility="Collapsed" SelectionMode="Single" AutomationProperties.Name="Comparação unificada">
        <DataGrid.RowStyle><Style TargetType="DataGridRow"><Style.Triggers><DataTrigger Binding="{Binding kind}" Value="Remove"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding kind}" Value="Add"><Setter Property="Background" Value="{DynamicResource BcAdd}"/><Setter Property="Foreground" Value="{DynamicResource BcAddText}"/></DataTrigger></Style.Triggers></Style></DataGrid.RowStyle>
        <DataGrid.Columns><DataGridTextColumn Header="A" Binding="{Binding lineA}" Width="40"/><DataGridTextColumn Header="B" Binding="{Binding lineB}" Width="40"/><DataGridTextColumn Header="Tipo" Binding="{Binding kindLabel}" Width="85"/><DataGridTemplateColumn Header="Texto" Width="SizeToCells" MinWidth="140"><DataGridTemplateColumn.CellTemplate><DataTemplate><ItemsControl ItemsSource="{Binding segments}" Style="{StaticResource DiffSegmentsStyle}" ItemTemplate="{StaticResource DiffSegmentTemplate}"/></DataTemplate></DataGridTemplateColumn.CellTemplate></DataGridTemplateColumn><DataGridTextColumn Header="EOL" Binding="{Binding ending}" Width="50"/></DataGrid.Columns>
       </DataGrid></Grid></TabItem>
     <TabItem Name="WorkbookTab" Header="Planilhas" Visibility="Collapsed"><DockPanel>
       <ScrollViewer DockPanel.Dock="Top" MaxHeight="150" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><StackPanel><TextBlock Name="WorkbookNotice" TextWrapping="Wrap" Margin="4"/><WrapPanel><StackPanel Orientation="Horizontal"><ComboBox Name="WorkbookSource" DisplayMemberPath="label" Width="165" Margin="4" AutomationProperties.Name="Arquivo Excel"/><ComboBox Name="WorkbookSheet" DisplayMemberPath="label" SelectedValuePath="key" Width="150" Margin="4" AutomationProperties.Name="Planilha"/></StackPanel><StackPanel Orientation="Horizontal"><ComboBox Name="WorkbookCategory" DisplayMemberPath="Label" SelectedValuePath="Key" Width="245" Margin="4" AutomationProperties.Name="Categoria de diferenças Excel"/></StackPanel><StackPanel Orientation="Horizontal"><ComboBox Name="WorkbookCondition" DisplayMemberPath="Label" SelectedValuePath="Key" Width="120" Margin="4" AutomationProperties.Name="Condição da planilha"/><ComboBox Name="WorkbookSearchMode" DisplayMemberPath="Label" SelectedValuePath="Key" Width="115" Margin="4" AutomationProperties.Name="Modo de pesquisa Excel"/></StackPanel><StackPanel Orientation="Horizontal"><TextBox Name="WorkbookQuery" Width="145" Margin="4" AutomationProperties.Name="Pesquisar célula ou conteúdo"/><Button Name="WorkbookApply" Content="Filtrar" AutomationProperties.Name="Filtrar"/></StackPanel><StackPanel Orientation="Horizontal"><Button Name="WorkbookCellEvidence" Content="Evidência da célula" IsEnabled="False" ToolTip="Exibe todas as diferenças técnicas da célula selecionada" AutomationProperties.Name="Evidência da célula"/></StackPanel><StackPanel Orientation="Horizontal"><Button Name="WorkbookPrev" Content="← Pág. células" AutomationProperties.Name="Página anterior de diferenças de planilha"/><Button Name="WorkbookNext" Content="Pág. células →" AutomationProperties.Name="Próxima página de diferenças de planilha"/><TextBlock Name="WorkbookInfo" VerticalAlignment="Center"/></StackPanel></WrapPanel></StackPanel></ScrollViewer>
       <DataGrid Name="WorkbookRows" Tag="Wrap" AutomationProperties.Name="Diferenças de planilha" SelectionMode="Single"><DataGrid.RowStyle><Style TargetType="DataGridRow"><Style.Triggers><DataTrigger Binding="{Binding condition}" Value="Different"><Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="Foreground" Value="{DynamicResource BcAttentionText}"/></DataTrigger><DataTrigger Binding="{Binding condition}" Value="OnlyA"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding condition}" Value="OnlyB"><Setter Property="Background" Value="{DynamicResource BcSelection}"/><Setter Property="Foreground" Value="{DynamicResource BcSelectionText}"/></DataTrigger><Trigger Property="IsSelected" Value="True"><Setter Property="FontWeight" Value="SemiBold"/></Trigger></Style.Triggers></Style></DataGrid.RowStyle><DataGrid.Columns><DataGridTextColumn Header="Planilha" Binding="{Binding sheet}" Width="100"/><DataGridTextColumn Header="Célula / parte" Binding="{Binding cell}" Width="120"/><DataGridTextColumn Header="Propriedade" Binding="{Binding propertyLabel}" Width="160"/><DataGridTemplateColumn Header="REPOSITÓRIO A" ClipboardContentBinding="{Binding displayA}" Width="*"><DataGridTemplateColumn.CellTemplate><DataTemplate><StackPanel VerticalAlignment="Top"><ItemsControl ItemsSource="{Binding formulaSegmentsA}" Style="{StaticResource DiffSegmentsStyle}" ItemTemplate="{StaticResource WorkbookFormulaSegmentTemplate}"/><TextBlock Text="{Binding displayDetailA}" TextWrapping="Wrap"/></StackPanel></DataTemplate></DataGridTemplateColumn.CellTemplate></DataGridTemplateColumn><DataGridTemplateColumn Header="REPOSITÓRIO B" ClipboardContentBinding="{Binding displayB}" Width="*"><DataGridTemplateColumn.HeaderStyle><Style TargetType="DataGridColumnHeader" BasedOn="{StaticResource {x:Type DataGridColumnHeader}}"><Setter Property="BorderThickness" Value="3,0,0,1"/></Style></DataGridTemplateColumn.HeaderStyle><DataGridTemplateColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/><Setter Property="BorderThickness" Value="3,0,0,0"/></Style></DataGridTemplateColumn.CellStyle><DataGridTemplateColumn.CellTemplate><DataTemplate><StackPanel VerticalAlignment="Top"><ItemsControl ItemsSource="{Binding formulaSegmentsB}" Style="{StaticResource DiffSegmentsStyle}" ItemTemplate="{StaticResource WorkbookFormulaSegmentTemplate}"/><TextBlock Text="{Binding displayDetailB}" TextWrapping="Wrap"/></StackPanel></DataTemplate></DataGridTemplateColumn.CellTemplate></DataGridTemplateColumn><DataGridTextColumn Header="Condição" Binding="{Binding conditionLabel}" Width="90"/></DataGrid.Columns></DataGrid>
      </DockPanel></TabItem>
      <TabItem Name="ImageTab" Header="Imagem" Visibility="Collapsed"><DockPanel><StackPanel DockPanel.Dock="Top"><ComboBox Name="ImageSource" DisplayMemberPath="label" AutomationProperties.Name="Imagem capturada" Margin="8,4"/><TextBlock Name="ImageNotice" TextWrapping="Wrap" Margin="8" Foreground="{DynamicResource BcSecondary}"/></StackPanel><Grid><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="6"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions><GridSplitter Grid.Column="1" HorizontalAlignment="Stretch" VerticalAlignment="Stretch" ResizeDirection="Columns" ResizeBehavior="PreviousAndNext" Background="{DynamicResource BcDivider}" AutomationProperties.Name="Redimensionar comparação de imagens"/><DockPanel Margin="6"><TextBlock Name="ImageLabelA" AutomationProperties.Name="Estado da imagem do repositório A" Background="{DynamicResource BcHeader}" Padding="6" DockPanel.Dock="Top" FontWeight="SemiBold" TextWrapping="Wrap"/><StackPanel DockPanel.Dock="Top" Margin="0,4,0,8"><TextBox Name="ImagePropertiesA" AutomationProperties.Name="Propriedades técnicas da imagem A" IsReadOnly="True" MaxHeight="90" VerticalScrollBarVisibility="Auto" TextWrapping="Wrap" Foreground="{DynamicResource BcSecondary}" ToolTipService.ShowDuration="30000"/><TextBlock Name="ImageWarningA" TextWrapping="Wrap" Foreground="{DynamicResource BcRemoveText}" FontWeight="SemiBold" Visibility="Collapsed"/></StackPanel><ScrollViewer HorizontalScrollBarVisibility="Auto" VerticalScrollBarVisibility="Auto" AutomationProperties.Name="Visualização da imagem A"><Image Name="ImageA" Stretch="None" StretchDirection="DownOnly" HorizontalAlignment="Center" VerticalAlignment="Center" AutomationProperties.Name="Imagem capturada do repositório A"/></ScrollViewer></DockPanel><DockPanel Grid.Column="2" Margin="6"><TextBlock Name="ImageLabelB" AutomationProperties.Name="Estado da imagem do repositório B" Background="{DynamicResource BcHeader}" Padding="6" DockPanel.Dock="Top" FontWeight="SemiBold" TextWrapping="Wrap"/><StackPanel DockPanel.Dock="Top" Margin="0,4,0,8"><TextBox Name="ImagePropertiesB" AutomationProperties.Name="Propriedades técnicas da imagem B" IsReadOnly="True" MaxHeight="90" VerticalScrollBarVisibility="Auto" TextWrapping="Wrap" Foreground="{DynamicResource BcSecondary}" ToolTipService.ShowDuration="30000"/><TextBlock Name="ImageWarningB" TextWrapping="Wrap" Foreground="{DynamicResource BcRemoveText}" FontWeight="SemiBold" Visibility="Collapsed"/></StackPanel><ScrollViewer HorizontalScrollBarVisibility="Auto" VerticalScrollBarVisibility="Auto" AutomationProperties.Name="Visualização da imagem B"><Image Name="ImageB" Stretch="None" StretchDirection="DownOnly" HorizontalAlignment="Center" VerticalAlignment="Center" AutomationProperties.Name="Imagem capturada do repositório B"/></ScrollViewer></DockPanel></Grid></DockPanel></TabItem>
      <TabItem Name="ConfirmedMatchesTab" Header="Correspondências" Visibility="Collapsed"><DockPanel><TextBlock Name="ConfirmedMatchesNotice" DockPanel.Dock="Top" TextWrapping="Wrap" Margin="8" Foreground="{DynamicResource BcSecondary}"/><StackPanel DockPanel.Dock="Top" Orientation="Horizontal" Margin="8,0,8,4"><Button Name="MatchesPrev" Content="← Pág. registros" AutomationProperties.Name="Página anterior de correspondências" IsEnabled="False"/><Button Name="MatchesNext" Content="Pág. registros →" AutomationProperties.Name="Próxima página de correspondências" IsEnabled="False" Margin="6,0,0,0"/><TextBlock Name="MatchesPage" Margin="8,0,0,0" VerticalAlignment="Center"/></StackPanel><DataGrid Name="ConfirmedMatches" AutomationProperties.Name="Campos confirmados pela investigação"><DataGrid.Columns><DataGridTextColumn Header="Lado" Binding="{Binding side}" Width="55"/><DataGridTextColumn Header="Documento" Binding="{Binding path}" Width="180"/><DataGridTextColumn Header="Registro / posição" Binding="{Binding record}" Width="115"/><DataGridTextColumn Header="Campo" Binding="{Binding field}" Width="175"/><DataGridTextColumn Header="Evidência" Binding="{Binding value}" Width="*" MinWidth="120"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding value}"/><Setter Property="ToolTipService.ShowDuration" Value="30000"/><Style.Triggers><DataTrigger Binding="{Binding highlight}" Value="True"><Setter Property="Background" Value="{DynamicResource BcMatch}"/><Setter Property="Foreground" Value="{DynamicResource BcMatchText}"/><Setter Property="FontWeight" Value="SemiBold"/></DataTrigger><DataTrigger Binding="{Binding versionChanged}" Value="True"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding versionMatch}" Value="True"><Setter Property="Background" Value="{DynamicResource BcMatch}"/><Setter Property="Foreground" Value="{DynamicResource BcMatchText}"/></DataTrigger><MultiDataTrigger><MultiDataTrigger.Conditions><Condition Binding="{Binding versionMatch}" Value="True"/><Condition Binding="{Binding versionChanged}" Value="True"/></MultiDataTrigger.Conditions><Setter Property="BorderBrush" Value="{DynamicResource BcRemoveText}"/><Setter Property="BorderThickness" Value="2"/></MultiDataTrigger><Trigger Property="IsSelected" Value="True"><Setter Property="FontWeight" Value="SemiBold"/></Trigger></Style.Triggers></Style></DataGridTextColumn.CellStyle></DataGridTextColumn></DataGrid.Columns></DataGrid></DockPanel></TabItem><TabItem Name="OverviewTab" Header="Resumo"><TextBox Name="Overview" AutomationProperties.Name="Resumo da evidência" IsReadOnly="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" AcceptsReturn="True" HorizontalScrollBarVisibility="Auto"/></TabItem>
     <TabItem Name="MembersTab" Header="Conteúdo ZIP" Visibility="Collapsed"><DockPanel><ScrollViewer DockPanel.Dock="Top" MaxHeight="120" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><WrapPanel Margin="0,4"><StackPanel Orientation="Horizontal"><TextBox Name="MemberQuery" Width="190" Margin="4" AutomationProperties.Name="Pesquisar caminho interno ZIP"/><ComboBox Name="MemberCondition" DisplayMemberPath="Label" SelectedValuePath="Key" Width="120" Margin="4" AutomationProperties.Name="Condição do membro ZIP"/></StackPanel><StackPanel Orientation="Horizontal"><Button Name="MemberApply" Content="Filtrar" AutomationProperties.Name="Filtrar"/><Button Name="MemberPrev" Content="← Página ZIP" AutomationProperties.Name="Página anterior de membros ZIP"/><Button Name="MemberNext" Content="Página ZIP →" AutomationProperties.Name="Próxima página de membros ZIP"/><TextBlock Name="MemberInfo" VerticalAlignment="Center"/></StackPanel></WrapPanel></ScrollViewer><StackPanel DockPanel.Dock="Top" Margin="4"><WrapPanel><Button Name="MemberPreviousItem" Content="← Membro" ToolTip="Membro anterior na página atual" IsEnabled="False" AutomationProperties.Name="← Membro"/><Button Name="MemberNextItem" Content="Membro →" ToolTip="Próximo membro na página atual" IsEnabled="False" AutomationProperties.Name="Membro →"/><Button Name="MemberOpenDiff" Content="Abrir diff do membro" IsEnabled="False" ToolTip="Selecionar seção de diff já capturada deste membro" AutomationProperties.Name="Abrir diff do membro"/><Button Name="MemberOpenWorkbook" Content="Planilha do membro" IsEnabled="False" AutomationProperties.Name="Abrir planilha capturada do membro"/><Button Name="MemberOpenImage" Content="Imagem do membro" IsEnabled="False" AutomationProperties.Name="Abrir imagem capturada do membro"/><Button Name="MemberOpenPackage" Content="Abrir ZIP interno" Visibility="Collapsed" AutomationProperties.Name="Abrir membros observados do ZIP interno"/><Button Name="MemberBackPackage" Content="Voltar ao pacote" IsEnabled="False" AutomationProperties.Name="Limpar seleção do membro e voltar ao pacote"/></WrapPanel><TextBox Name="MemberContext" AutomationProperties.Name="Pacote e membro selecionado (caminho integral)" IsReadOnly="True" BorderThickness="0" HorizontalScrollBarVisibility="Auto" TextWrapping="NoWrap" ToolTip="{Binding Text,RelativeSource={RelativeSource Self}}" VerticalAlignment="Center"/></StackPanel><Grid><Grid.RowDefinitions><RowDefinition Height="*" MinHeight="60"/><RowDefinition Height="5"/><RowDefinition Height="*" MinHeight="60"/></Grid.RowDefinitions>
       <DataGrid Name="Members" AutomationProperties.Name="Entradas do ZIP"><DataGrid.Columns><DataGridTextColumn Header="Entrada" Binding="{Binding path}" Width="*" MinWidth="100"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip"><Setter.Value><ToolTip MaxWidth="720"><TextBlock Text="{Binding PlacementTarget.DataContext.path,RelativeSource={RelativeSource AncestorType={x:Type ToolTip}}}" TextWrapping="Wrap"/></ToolTip></Setter.Value></Setter><Setter Property="ToolTipService.ShowDuration" Value="30000"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Papel" Binding="{Binding roleLabel}" Width="110"/><DataGridTextColumn Header="Condição" Binding="{Binding conditionLabel}" Width="100"/><DataGridTextColumn Header="Tamanho A" Binding="{Binding ViewerSizeA}" SortMemberPath="SizeA" Width="100"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding ViewerBytesA}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Tamanho B" Binding="{Binding ViewerSizeB}" SortMemberPath="SizeB" Width="100"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding ViewerBytesB}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn></DataGrid.Columns></DataGrid>
       <GridSplitter Grid.Row="1" VerticalAlignment="Stretch" HorizontalAlignment="Stretch" Background="{DynamicResource BcDivider}" ResizeDirection="Rows" ResizeBehavior="PreviousAndNext" AutomationProperties.Name="Redimensionar navegador de membros ZIP"/><TextBox Name="MemberEvidence" Grid.Row="2" AutomationProperties.Name="Evidência da entrada ZIP" IsReadOnly="True" FontFamily="Consolas" TextWrapping="NoWrap" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" AcceptsReturn="True"/></Grid></DockPanel></TabItem>
     <TabItem Name="StructureTab" Header="Estrutura XML" Visibility="Collapsed"><TextBox Name="Structure" AutomationProperties.Name="Estrutura XML e comentários" IsReadOnly="True" TextWrapping="NoWrap" HorizontalScrollBarVisibility="Auto" VerticalScrollBarVisibility="Auto" AcceptsReturn="True"/></TabItem><TabItem Name="UuidTab" Header="UUID" Visibility="Collapsed"><DockPanel>
       <ScrollViewer DockPanel.Dock="Top" MaxHeight="120" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><WrapPanel Margin="0,4"><StackPanel Orientation="Horizontal"><TextBlock Text="Valor, campo ou posição" VerticalAlignment="Center"/><TextBox Name="UuidQuery" Width="175" Margin="4" AutomationProperties.Name="Pesquisar UUID"/></StackPanel><StackPanel Orientation="Horizontal"><ComboBox Name="UuidSide" Width="85" DisplayMemberPath="Label" SelectedValuePath="Key" Margin="4" AutomationProperties.Name="Lado UUID"/><ComboBox Name="UuidResolution" Width="160" DisplayMemberPath="Label" SelectedValuePath="Key" Margin="4" AutomationProperties.Name="Resolução candidata"/></StackPanel><StackPanel Orientation="Horizontal"><Button Name="UuidApply" Content="Filtrar" AutomationProperties.Name="Filtrar"/><Button Name="UuidPrev" Content="← Pág. UUID" AutomationProperties.Name="Página anterior de UUID"/><Button Name="UuidNext" Content="Pág. UUID →" AutomationProperties.Name="Próxima página de UUID"/><TextBlock Name="UuidInfo" VerticalAlignment="Center"/></StackPanel></WrapPanel></ScrollViewer>
       <TextBlock DockPanel.Dock="Top" Text="Ocorrências literais candidatas; não são erros nem pareamento de arquivos." TextWrapping="Wrap" Margin="4"/>
       <DataGrid Name="UuidRows" AutomationProperties.Name="Inventário de UUIDs" IsReadOnly="True" AutoGenerateColumns="False" EnableRowVirtualization="True"><DataGrid.Columns><DataGridTextColumn Header="Lado" Binding="{Binding side}" Width="48"/><DataGridTextColumn Header="Campo" Binding="{Binding name}" Width="110"/><DataGridTextColumn Header="Valor" Binding="{Binding value}" Width="*"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding value}"/><Setter Property="ToolTipService.ShowDuration" Value="30000"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Posição" Binding="{Binding position}" Width="125"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding position}"/><Setter Property="ToolTipService.ShowDuration" Value="30000"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Contexto" Binding="{Binding ownerPosition}" Width="125"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding ownerPosition}"/><Setter Property="ToolTipService.ShowDuration" Value="30000"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Resolução" Binding="{Binding resolutionLabel}" Width="95"/><DataGridTextColumn Header="Declarações" Binding="{Binding declarationCount}" Width="85"/><DataGridTextColumn Header="Declaração única" Binding="{Binding uniqueDeclarationPosition}" Width="125"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding uniqueDeclarationPosition}"/><Setter Property="ToolTipService.ShowDuration" Value="30000"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn></DataGrid.Columns></DataGrid>
     </DockPanel></TabItem><TabItem Name="RawTab" Header="Evidência JSON"><DockPanel><StackPanel DockPanel.Dock="Top" Margin="4"><WrapPanel><ComboBox Name="RawSource" DisplayMemberPath="label" Width="240" Margin="4" AutomationProperties.Name="Origem da evidência JSON"/><Button Name="RawPrev" Content="← Pág. JSON" AutomationProperties.Name="Página anterior do JSON" IsEnabled="False"/><Button Name="RawNext" Content="Pág. JSON →" AutomationProperties.Name="Próxima página do JSON" IsEnabled="False"/><TextBox Name="RawPage" Width="75" Margin="4" AutomationProperties.Name="Número da página JSON"/><Button Name="RawGo" Content="Ir à página" IsEnabled="False" AutomationProperties.Name="Ir à página"/></WrapPanel><TextBlock Name="RawInfo" TextWrapping="Wrap" Margin="4"/></StackPanel><TextBox Name="Raw" AutomationProperties.Name="Evidência JSON integral" IsReadOnly="True" TextWrapping="NoWrap" FontFamily="Consolas" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" AcceptsReturn="True"/></DockPanel></TabItem>
    </TabControl>
   </DockPanel>
  </Grid>
 </DockPanel>
</Window>
'@
    $reader=[Xml.XmlReader]::Create([IO.StringReader]::new((Expand-BcViewerXaml $xaml)))
    try{$window=[Windows.Markup.XamlReader]::Load($reader)}finally{$reader.Dispose()}
    Set-BcViewerTheme $window $false
    $controls=@{}
    foreach($name in @('Roots','Summary','Category','ContentKind','Query','Apply','Status','Previous','Next','PageInfo','Files','Selected','Sections','Mode','DiffPrev','DiffNext','DiffInfo','Split','Unified','Raw','RawTab','RawSource','RawPrev','RawNext','RawPage','RawGo','RawInfo','Export','BrowseRoot','BrowseUp','Directory','FolderMode','ChangePrev','ChangeNext','Folders','Overview','Members','MemberEvidence','MembersTab','MemberQuery','MemberCondition','MemberApply','MemberPrev','MemberNext','MemberInfo','DiffQuery','DiffFind','FilterHighlights','FoldContext','CopyLine','IncompleteOnly','IncompleteDiagnostics','SessionNotice','StructureTab','Structure','EvidenceTabs','OverviewTab','ConfirmedMatchesTab','ConfirmedMatches','ConfirmedMatchesNotice','MatchesPrev','MatchesNext','MatchesPage','NoDiff','UuidTab','UuidQuery','UuidSide','UuidResolution','UuidApply','UuidPrev','UuidNext','UuidInfo','UuidRows','OpenExport','PackageFilter','ReviewFilter','InvestigationFilterPanel','InvestigationFilter','SearchField','SearchMode','CaseSensitive','ClearFilters','ExportList','WorkbookTab','WorkbookNotice','WorkbookSource','WorkbookSheet','WorkbookCategory','WorkbookCondition','WorkbookSearchMode','WorkbookQuery','WorkbookApply','WorkbookCellEvidence','WorkbookPrev','WorkbookNext','WorkbookInfo','WorkbookRows','ToggleSidebar','ToggleFocus','HeaderDetails','GlobalFilters','FileColumn','DividerColumn','EvidenceColumn','NavigationPanel','PanelDivider','EvidencePanel','WrapLines','ZoomOut','ZoomReset','ZoomIn','FilterBar','FilterInfo','ReviewNotice','ReviewInfo','SectionPrev','SectionNext','SectionPosition','MarkReviewed','ImageTab','ImageSource','ImageNotice','ImageLabelA','ImageLabelB','ImagePropertiesA','ImagePropertiesB','ImageWarningA','ImageWarningB','ImageA','ImageB','ThemeToggle','ToggleListWide','ColumnChooser','FitColumns','ShowAdvanced','AdvancedPanel','ShowExports','ExportPanel','FolderTreePanel','DiffToolbar','DiffTab','MemberContext','MemberOpenDiff','EvidenceFontPanel','MemberPreviousItem','MemberNextItem','MemberOpenWorkbook','MemberOpenImage','MemberOpenPackage','MemberBackPackage')){
        $controls[$name]=$window.FindName($name)
        if($null -eq $controls[$name]){throw "Missing viewer control: $name"}
    }
    $controls.FilePathMenu=$window.FindResource('FilePathMenu')
    foreach($entry in @(@{Column=$controls.Split.Columns[1];Root=$Session.initial.rootA},@{Column=$controls.Split.Columns[4];Root=$Session.initial.rootB},@{Column=$controls.WorkbookRows.Columns[3];Root=$Session.initial.rootA},@{Column=$controls.WorkbookRows.Columns[4];Root=$Session.initial.rootB})){
        $headerType=[Windows.Controls.Primitives.DataGridColumnHeader]
        $parentStyle=if($entry.Column.HeaderStyle){$entry.Column.HeaderStyle}else{$window.FindResource($headerType)}
        $headerStyle=[Windows.Style]::new($headerType,$parentStyle)
        [void]$headerStyle.Setters.Add([Windows.Setter]::new([Windows.FrameworkElement]::ToolTipProperty,[string]$entry.Root))
        $entry.Column.HeaderStyle=$headerStyle
    }
    $state=[pscustomobject]@{offset=0;diffOffset=0;limit=100;total=0;diffTotal=0;directory='';changeIndex=-1;contextIndex=$null;splitFolded=$null;splitFull=$null;noTextDiffMessage='Selecione um arquivo para consultar a evidência.';package=$null;uuidOffset=0;uuidTotal=0;lastExportDirectory=$null;workbookOffset=0;workbookTotal=0;workbookQuery='';workbookSearchMode='Auto';workbookRefreshing=$false;appliedFilter=$null;memberEntries=@();memberParent='';memberContainer=$null;memberHistory=[Collections.Generic.Stack[object]]::new();restoringMemberPage=$false;memberOffset=0;memberTotal=0;memberQuery='';memberCondition='';sidebarHidden=$false;focusMode=$false;listWide=$false;layoutMode='Balanced';navigationWidth=[Windows.GridLength]::new(3,[Windows.GridUnitType]::Star);evidenceWidth=[Windows.GridLength]::new(7,[Windows.GridUnitType]::Star);evidenceFont=13.0;reviewRecordId=0;reviewed=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);reviewRefresh=$false;loadingRecord=$false;selectedView=$null;matchesOffset=0;loadedDiffSection=$null;pagedDiffReady=$false;switchingDiffMode=$false;rawLoaded=$false;rawUpdating=$false;rawPageIndex=0;rawPageCount=0;structureLoaded=$false;uuidLoaded=$false;reviewableCount=0;memberPendingCount=0;memberWithoutText=0;exportListBusy=$false;resettingFilters=$false}
    $presentationMetrics=[pscustomobject]@{selections=0;selectionTotalMs=0.0;selectionMaxMs=0.0;storeReadMs=0.0;jsonParseMs=0.0;projectionMs=0.0;remainingUiMs=0.0;largestRawUtf16Chars=0;selectionAttempts=0;selectionFailures=0;lastSelectionFailurePhase='';lastSelectionFailureType='';lastSelectionRecordLogicalBytes=0L;lastSelectionProjectedBytes=0L;largestProjectedBytes=0L;rawTabReads=0;rawTabTotalMs=0.0;xmlTabLoads=0;xmlTabTotalMs=0.0;uuidTabLoads=0;uuidTabTotalMs=0.0;diffPagedReads=0;diffPagedTotalMs=0.0;diffPagedMaxMs=0.0}
    function Format-BcViewerUtc($Value){
        if($null -eq $Value -or [string]::IsNullOrWhiteSpace([string]$Value)){return 'indisponível'}
        $parsed=[DateTimeOffset]::MinValue
        if([DateTimeOffset]::TryParse([string]$Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal,[ref]$parsed)){
            return $parsed.UtcDateTime.ToString('dd/MM/yyyy HH:mm:ss',[Globalization.CultureInfo]::InvariantCulture)+' UTC'
        }
        return [string]$Value
    }
    $controls.Roots.Text="A: $($Session.initial.rootA)"+[Environment]::NewLine+"B: $($Session.initial.rootB)"+[Environment]::NewLine+"Sessão: $($Session.id)"
    $controls.Summary.Text=(@($Session.counts.Keys|Sort-Object|ForEach-Object {"$(Get-BcFileConditionLabel $_): $($Session.counts[$_])"}) -join ' | ')
    if($Session.initial.scanScope){
        $controls.Roots.Text+=[Environment]::NewLine+('Escopo executado: '+$Session.initial.scanScope.summary)
        $controls.Summary.Text+=' | '+(Get-BcExecutedScanCoverageText $Session)
    }
    if(-not $diagnosticOnly){
        $controls.Roots.Text+=[Environment]::NewLine+$controls.SessionNotice.Text
        $controls.SessionNotice.Text='Comparação concluída'
    }
    if($diagnosticOnly){
        $window.Title='Central BC - DIAGNÓSTICO PARCIAL - não homologado'
        $controls.SessionNotice.Text='DIAGNÓSTICO PARCIAL: evidências observadas, comparação incompleta; não substitui a sessão válida. Exportação ZIP e cópia de conteúdo desabilitadas; cópia de caminhos observados disponível. TXT somente de registros completos, marcado como diagnóstico.'
        $controls.SessionNotice.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty,'BcRemoveText')
        $controls.Export.IsEnabled=$false;$controls.CopyLine.IsEnabled=$false
        $controls.Summary.Text='Pares incompletos: '+$Session.incompleteCount+' | Contagens diagnósticas: '+$controls.Summary.Text
    }
    $controls.IncompleteDiagnostics.IsEnabled=$true
    if(-not $diagnosticOnly){$controls.IncompleteDiagnostics.Content='Execução e log técnico';$controls.IncompleteDiagnostics.ToolTip='Consultar métricas e exportar log técnico da sessão'}
    $controls.Roots.Text+=[Environment]::NewLine+('Início: {0} | Término: {1}' -f (Format-BcViewerUtc $Session.initial.startedUtc),(Format-BcViewerUtc $Session.final.finishedUtc))
    if($Session.final.timings -and $null -ne $Session.final.timings.totalMs){
        $duration=[TimeSpan]::FromMilliseconds([double]$Session.final.timings.totalMs)
        $controls.Summary.Text+=' | Tempo: '+([TimeSpan]::FromSeconds([Math]::Floor($duration.TotalSeconds))).ToString('c')
        $controls.Roots.Text+=[Environment]::NewLine+('Itens: {0} | Pares revalidados: {1} | Workers solicitados/iniciais/pico: {2}/{3}/{4} | Serialização: {5} | Armazenamento: {6}' -f $Session.observedCount,$Session.final.revalidatedPairs,$Session.initial.parameters.maxWorkers,$Session.initial.initialWorkerLimit,$Session.final.timings.peakActiveWorkers,$(if($Session.initial.serializationInWorker){'Workers'}else{'Coordinator'}),$Session.storageMode)
    }
    if(-not $Session.final.timings -or $null -eq $Session.final.timings.totalMs){$controls.Summary.Text+=' | Tempo: indisponível'}
    $controls.ThemeToggle.Add_Click({
        $dark=$window.Tag -ne 'Dark'
        Set-BcViewerTheme $window $dark
        $controls.ThemeToggle.Content=if($dark){'Tema claro'}else{'Tema escuro'}
    })
    $controls.ShowAdvanced.Add_Click({
        $controls.AdvancedPanel.Visibility=if($controls.AdvancedPanel.Visibility -eq 'Visible'){'Collapsed'}else{'Visible'}
        Update-BcFilterInfo
    })
    $controls.ShowExports.Add_Click({
        $controls.ExportPanel.Visibility=if($controls.ExportPanel.Visibility -eq 'Visible'){'Collapsed'}else{'Visible'}
    })
    # Layout-only state. Never rebuild the evidence or replace ItemsSource here.
    function Update-BcEvidenceLayout {
        $mode=if($state.focusMode -or $state.sidebarHidden){'Evidence'}elseif($state.listWide){'List'}else{'Balanced'}
        if($state.layoutMode -eq 'Balanced' -and $mode -ne 'Balanced'){
            $state.navigationWidth=$controls.FileColumn.Width;$state.evidenceWidth=$controls.EvidenceColumn.Width
        }
        $controls.FileColumn.MinWidth=if($mode -eq 'Evidence'){0}else{200}
        $controls.EvidenceColumn.MinWidth=if($mode -eq 'List'){0}else{360}
        $controls.NavigationPanel.Visibility=if($mode -eq 'Evidence'){'Collapsed'}else{'Visible'}
        $controls.EvidencePanel.Visibility=if($mode -eq 'List'){'Collapsed'}else{'Visible'}
        $controls.PanelDivider.Visibility=if($mode -eq 'Balanced'){'Visible'}else{'Collapsed'}
        $controls.DividerColumn.Width=[Windows.GridLength]::new($(if($mode -eq 'Balanced'){6}else{0}))
        switch($mode){
            'Evidence' {
                $controls.FileColumn.Width=[Windows.GridLength]::new(0)
                $controls.EvidenceColumn.Width=[Windows.GridLength]::new(1,[Windows.GridUnitType]::Star)
                $controls.EvidencePanel.Margin=[Windows.Thickness]::new(0)
            }
            'List' {
                $controls.FileColumn.Width=[Windows.GridLength]::new(1,[Windows.GridUnitType]::Star)
                $controls.EvidenceColumn.Width=[Windows.GridLength]::new(0)
            }
            default {
                $controls.FileColumn.Width=$state.navigationWidth;$controls.EvidenceColumn.Width=$state.evidenceWidth
                $controls.EvidencePanel.Margin=[Windows.Thickness]::new(8,0,0,0)
            }
        }
        $state.layoutMode=$mode
        $controls.HeaderDetails.Visibility=if($state.focusMode){'Collapsed'}else{'Visible'}
        $controls.FilterBar.Visibility=if($state.focusMode){'Collapsed'}else{'Visible'}
        $controls.GlobalFilters.Visibility=if($state.focusMode){'Collapsed'}else{'Visible'}
        # Never hide a diagnostic-only session warning.
        $controls.SessionNotice.Visibility=if($state.focusMode -and -not $diagnosticOnly){'Collapsed'}else{'Visible'}
        $controls.ToggleListWide.IsEnabled=-not ($state.focusMode -or $state.sidebarHidden)
        $controls.ToggleListWide.Content=if($state.listWide){'Restaurar painéis'}else{'Lista ampla'}
        $controls.ToggleSidebar.IsEnabled=-not $state.focusMode
        $controls.ToggleSidebar.Content=if($state.sidebarHidden){'Mostrar arquivos'}else{'Recolher arquivos'}
        $controls.ToggleFocus.Content=if($state.focusMode){'Restaurar visualização'}else{'Expandir visualização'}
    }
    function Update-BcDiffColumnLayout {
        foreach($grid in @($controls.Split,$controls.Unified)){
            $columns=if($grid -eq $controls.Split){@($grid.Columns[1],$grid.Columns[4])}else{@($grid.Columns[3])}
            $fixed=if($grid -eq $controls.Split){190}else{215}
            $min=[Math]::Max(140,[Math]::Floor(($grid.ActualWidth-$fixed-28)/$columns.Count))
            foreach($column in $columns){
                if($controls.WrapLines.IsChecked){
                    $column.MinWidth=140;$column.Width=[Windows.Controls.DataGridLength]::new(1,[Windows.Controls.DataGridLengthUnitType]::Star)
                }else{
                    $column.MinWidth=$min;$column.Width=[Windows.Controls.DataGridLength]::new(1,[Windows.Controls.DataGridLengthUnitType]::SizeToCells)
                }
            }
            $grid.Tag=if($controls.WrapLines.IsChecked){'Wrap'}else{'Scroll'}
        }
    }
    function Set-BcEvidenceFont([double]$Size){
        $state.evidenceFont=[Math]::Max(10,[Math]::Min(24,$Size))
        foreach($control in @($controls.Split,$controls.Unified,$controls.WorkbookRows,$controls.Members,$controls.MemberEvidence,$controls.UuidRows,$controls.ConfirmedMatches,$controls.Overview,$controls.Structure,$controls.Raw)){$control.FontSize=$state.evidenceFont}
        $controls.ZoomReset.Content=('{0:0}%' -f (100*$state.evidenceFont/13))
    }
    $controls.ToggleListWide.Add_Click({
        if($state.focusMode -or $state.sidebarHidden){return}
        $state.listWide=-not $state.listWide
        Update-BcEvidenceLayout
    })
    $controls.ToggleSidebar.Add_Click({$state.sidebarHidden=-not $state.sidebarHidden;Update-BcEvidenceLayout})
    $controls.ToggleFocus.Add_Click({$state.focusMode=-not $state.focusMode;Update-BcEvidenceLayout})
    $window.Add_PreviewKeyDown({param($sender,$e)
        if($e.Key -eq [Windows.Input.Key]::F11 -or ($state.focusMode -and $e.Key -eq [Windows.Input.Key]::Escape)){
            $state.focusMode=if($e.Key -eq [Windows.Input.Key]::Escape){$false}else{-not $state.focusMode};Update-BcEvidenceLayout;$e.Handled=$true
        }
    })
    $headerScroll=$window.FindName('HeaderScroll')
    $window.Content.Add_SizeChanged({
        param($sender,$eventArgs)
        $height=$eventArgs.NewSize.Height
        $headerScroll.MaxHeight=[Math]::Max(68,[Math]::Floor($height*0.28))
        $controls.DiffToolbar.MaxHeight=[Math]::Max(40,[Math]::Min(136,[Math]::Floor($height*0.14)))
    })
    Update-BcDiffColumnLayout
    $controls.WrapLines.Add_Click({Update-BcDiffColumnLayout})
    $controls.Split.Add_SizeChanged({Update-BcDiffColumnLayout})
    $controls.Unified.Add_SizeChanged({Update-BcDiffColumnLayout})
    $controls.ZoomOut.Add_Click({Set-BcEvidenceFont ($state.evidenceFont-1)})
    $controls.ZoomIn.Add_Click({Set-BcEvidenceFont ($state.evidenceFont+1)})
    $controls.ZoomReset.Add_Click({Set-BcEvidenceFont 13})
    $controls.EvidencePanel.Add_PreviewMouseWheel({param($sender,$e)
        if(([Windows.Input.Keyboard]::Modifiers -band [Windows.Input.ModifierKeys]::Control) -ne 0){
            Set-BcEvidenceFont ($state.evidenceFont+[Math]::Sign($e.Delta));$e.Handled=$true
        }
    })
    # Review marks are UI state only, not official evidence.
    function Get-BcReviewKey($Section){return ('{0}/{1}' -f $state.reviewRecordId,$Section.id)}
    function Update-BcReviewNotice {
        $count=$controls.Sections.Items.Count;$index=$controls.Sections.SelectedIndex;$section=$controls.Sections.SelectedItem
        $marked=0
        foreach($item in $controls.Sections.Items){if($item.reviewable -and $state.reviewed.Contains((Get-BcReviewKey $item))){$marked++}}
        $controls.SectionPosition.Text=if($index -ge 0){('{0} de {1}' -f ($index+1),$count)}else{('0 de {0}' -f $count)}
        $controls.SectionPrev.IsEnabled=$index -gt 0
        $controls.SectionNext.IsEnabled=$index -ge 0 -and ($index+1) -lt $count
        $controls.MarkReviewed.IsEnabled=$null -ne $section -and $section.reviewable -and (-not $section.lazyKey -or $null -ne $section.rows -or ($state.pagedDiffReady -and (Test-BcViewerPagedDiff $section)))
        $controls.MarkReviewed.Content=if($null -ne $section -and $state.reviewed.Contains((Get-BcReviewKey $section))){'Desmarcar revisão'}else{'Marcar como revisada'}
        $controls.ReviewNotice.Visibility=if($null -ne $state.package -or $count -gt 0){'Visible'}else{'Collapsed'}
        $message=if($null -ne $state.package){'Membros ZIP não iguais/pendentes capturados (inclui contêineres aninhados): '+$state.memberPendingCount+' | Sem diff textual consultável: '+$state.memberWithoutText+' (consulte ZIP e demais abas). '}else{''}
        $message+='Revisadas manualmente: '+$marked+'/'+$state.reviewableCount+'.'
        if($state.reviewableCount -gt $marked){$message+=' Restam '+($state.reviewableCount-$marked)+' seções com diferenças textuais para revisar.'}
        $controls.ReviewInfo.Text=$message+' Marcas locais não equivalem a aceite.'
    }
    function Initialize-BcReviewSections($View){
        $state.reviewableCount=0;$state.memberPendingCount=0;$state.memberWithoutText=0
        $ids=[Collections.Generic.HashSet[int]]::new()
        foreach($section in @($View.diffSections)){
            $reviewable=$false
            if($section.lazyKey){$reviewable=[bool]$section.indexedReviewable}
            elseif($section.status -cne 'LiteralPreview'){foreach($line in $section.rows){if($null -ne $line -and $line.Kind -cne 'Equal'){$reviewable=$true;break}}}
            $section|Add-Member -NotePropertyName reviewable -NotePropertyValue $reviewable -Force
            if($reviewable){$state.reviewableCount++;[void]$ids.Add([int]$section.id)}
            $prefix=if($section.status -ceq 'LiteralPreview'){'[Prévia sem diff] '}elseif(-not $reviewable){'[Sem diff] '}elseif($state.reviewed.Contains((Get-BcReviewKey $section))){'[Revisada] '}else{'[Pendente] '}
            $section|Add-Member -NotePropertyName reviewLabel -NotePropertyValue ($prefix+$section.label) -Force
        }
        $confirmedDifferences=0
        for($i=0;$i -lt $state.memberEntries.Count;$i++){
            $condition=$state.memberEntries[$i].condition
            if($condition -ceq 'Equal'){continue}
            if($condition -cin @('Different','OnlyA','OnlyB')){$confirmedDifferences++}
            $state.memberPendingCount++
            if(-not $ids.Contains($i+1)){$state.memberWithoutText++}
        }
        $controls.MembersTab.Header=if($state.memberEntries.Count){
            'Conteúdo ZIP ({0} observados, {1} divergentes)' -f $state.memberEntries.Count,$confirmedDifferences
        }else{'Conteúdo ZIP'}
        $controls.Sections.ItemsSource=@($View.diffSections)
        Update-BcReviewNotice
    }
    $controls.SectionPrev.Add_Click({if($controls.Sections.SelectedIndex -gt 0){$controls.Sections.SelectedIndex--}})
    $controls.SectionNext.Add_Click({if($controls.Sections.SelectedIndex -ge 0 -and $controls.Sections.SelectedIndex+1 -lt $controls.Sections.Items.Count){$controls.Sections.SelectedIndex++}})
    $controls.MarkReviewed.Add_Click({
        try{
            $section=$controls.Sections.SelectedItem
            if($null -eq $section -or -not $section.reviewable){return}
            $key=Get-BcReviewKey $section
            if($section.lazyKey -and $null -eq $section.rows){
                if(-not $state.pagedDiffReady -or -not (Test-BcViewerPagedDiff $section)){return}
                if(-not $state.reviewed.Contains($key) -and (Find-BcDeferredDiffMatch $Session ([int]$state.reviewRecordId) $section -Change) -lt 0){throw 'Deferred member reviewability mismatch.'}
            }
            if($state.reviewed.Contains($key)){[void]$state.reviewed.Remove($key);$section.reviewLabel='[Pendente] '+$section.label}
            else{[void]$state.reviewed.Add($key);$section.reviewLabel='[Revisada] '+$section.label}
            $index=$controls.Sections.SelectedIndex;$state.reviewRefresh=$true
            try{$controls.Sections.Items.Refresh();$controls.Sections.SelectedIndex=$index}finally{$state.reviewRefresh=$false}
            Update-BcReviewNotice
        }catch{$controls.Status.Text=$_.Exception.Message}
    })
    # Keep filter keys independent of the translated labels and never alter evidence.
    function New-BcViewerChoices([string[]]$Keys){
        [pscustomobject]@{Key='';Label='Todos'}
        foreach($key in $Keys){[pscustomobject]@{Key=$key;Label=(Get-BcPresentationLabel $key)}}
    }
    function Format-BcViewerRange([int]$Offset,[int]$Count,[int]$Total){
        if($Count -le 0){return "0 de $Total"}
        "$($Offset+1)-$($Offset+$Count) de $Total"
    }
    $controls.Category.ItemsSource=@(New-BcViewerChoices @('Different','Equal','OnlyA','OnlyB','Directory','TypeConflict','Inconclusive','ExceptEqual')|ForEach-Object {
        if($_.Key){$_.Label=Get-BcFileConditionLabel $_.Key};$_
    })
    $controls.ContentKind.ItemsSource=@(New-BcViewerChoices @('BinaryImage','SvgXml','BinaryDocument','Zip','DeclaredText','ExtensionlessCandidate','UnclassifiedBinary','Directory','Unclassified'))
    $controls.PackageFilter.ItemsSource=@(New-BcViewerChoices @('PackagingOnly','InternalContentDifferent','NotEstablished'))
    $controls.PackageFilter.SelectedIndex=0
    $controls.ReviewFilter.ItemsSource=@(New-BcViewerChoices @('ReviewRelevant','ReviewDisregarded','ReviewHigh','ReviewIdeal','ReviewPoint','ReviewRecommendedVersion','ReviewRecommendedEol','ReviewRecommendedVersionEol','ReviewUndetermined','NoReviewTrigger'))
    $controls.ReviewFilter.SelectedIndex=0
    if($Session.initial.scanScope.coverage -cne 'SelectedInvestigation' -and ($Session.initial.scanScope.effective.ReviewEol -ceq 'Disregard' -or $Session.initial.scanScope.effective.ReviewVersion -ceq 'Disregard')){$controls.ReviewFilter.SelectedValue='ReviewRelevant'}
    $controls.InvestigationFilter.ItemsSource=@(New-BcViewerChoices @('Match','NoMatch','Indeterminate','NotApplicable'))
    $controls.InvestigationFilter.SelectedIndex=0
    if($Session.initial.scanScope.coverage -ceq 'SelectedInvestigation'){
        $controls.InvestigationFilterPanel.Visibility='Visible'
        $controls.InvestigationFilter.SelectedValue='Match'
        foreach($column in $controls.Files.Columns){if($column.Header -ceq 'Investigação'){$column.Visibility='Visible'}}
    }
    if($Session.initial.scanScope.coverage -ceq 'SelectedInvestigation' -or $Session.initial.scanScope.effective.ReviewEol -ceq 'Disregard' -or $Session.initial.scanScope.effective.ReviewVersion -ceq 'Disregard'){
        foreach($column in $controls.Files.Columns){if($column.Header -ceq 'Correspondências'){$column.Visibility='Visible'}}
    }
    $columnDefaults=@{}
    foreach($column in $controls.Files.Columns){$columnDefaults[[string]$column.Header]=@{Visibility=$column.Visibility;Width=$column.Width;DisplayIndex=$column.DisplayIndex}}
    $controls.ColumnChooser.Add_Click({
        $menu=[Windows.Controls.ContextMenu]::new()
        $menu.PlacementTarget=$controls.ColumnChooser
        foreach($column in $controls.Files.Columns){
            $item=[Windows.Controls.MenuItem]::new();$item.Header=$column.Header
            $item.IsCheckable=$true;$item.IsChecked=$column.Visibility -eq 'Visible';$item.Tag=$column
            $item.Add_Click({param($sender,$e)
                $sender.Tag.Visibility=if($sender.IsChecked){'Visible'}else{'Collapsed'}
            })
            if($column.Header -cin @('Caminho','Condição binária','Prioridade de revisão','Incompleto')){$item.IsEnabled=$false}
            [void]$menu.Items.Add($item)
        }
        [void]$menu.Items.Add([Windows.Controls.Separator]::new())
        $all=[Windows.Controls.MenuItem]::new();$all.Header='Mostrar todas'
        $all.Add_Click({foreach($column in $controls.Files.Columns){$column.Visibility='Visible'}})
        [void]$menu.Items.Add($all)
        $reset=[Windows.Controls.MenuItem]::new();$reset.Header='Restaurar padrão visual'
        $reset.Add_Click({foreach($column in $controls.Files.Columns){$saved=$columnDefaults[[string]$column.Header];$column.Visibility=$saved.Visibility;$column.Width=$saved.Width;$column.DisplayIndex=$saved.DisplayIndex}})
        [void]$menu.Items.Add($reset)
        $menu.IsOpen=$true
    })
    $controls.FitColumns.Add_Click({
        foreach($column in $controls.Files.Columns){
            if($column.Visibility -eq 'Visible'){$column.Width=[Windows.Controls.DataGridLength]::new(1,[Windows.Controls.DataGridLengthUnitType]::SizeToCells)}
        }
    })
    $controls.SearchField.ItemsSource=@('Caminho','Nome do arquivo');$controls.SearchField.SelectedIndex=0
    $controls.SearchMode.ItemsSource=@('Contém','Exatamente','Começa com','Termina com');$controls.SearchMode.SelectedIndex=0
    $controls.Mode.ItemsSource=@('Lado a lado','Unificado')
    $controls.Category.SelectedIndex=if($Session.initial.scanScope.coverage -ceq 'SelectedInvestigation'){0}else{$controls.Category.Items.Count-1};$controls.ContentKind.SelectedIndex=0;$controls.Mode.SelectedIndex=0
    $controls.UuidSide.ItemsSource=@([pscustomobject]@{Key='Both';Label='Ambos'},[pscustomobject]@{Key='A';Label='A'},[pscustomobject]@{Key='B';Label='B'})
    $controls.UuidResolution.ItemsSource=@(
        [pscustomobject]@{Key='All';Label='Todas'},
        [pscustomobject]@{Key='Unique';Label='Única'},
        [pscustomobject]@{Key='Missing';Label='Não localizada'},
        [pscustomobject]@{Key='Ambiguous';Label='Ambígua'},
        [pscustomobject]@{Key='Empty';Label='Vazia'}
    )
    $controls.UuidSide.SelectedIndex=0;$controls.UuidResolution.SelectedIndex=0
    function Update-BcUuidPage {
        if($null -eq $state.package){$controls.UuidRows.ItemsSource=$null;$controls.UuidInfo.Text='';$state.uuidTotal=0;return}
        $page=Get-BcUuidEvidencePage -Package $state.package -Query $controls.UuidQuery.Text -Side ([string]$controls.UuidSide.SelectedValue) -Resolution ([string]$controls.UuidResolution.SelectedValue) -Offset $state.uuidOffset -Limit 100 -Session $Session -Id ([int]$state.reviewRecordId)
        $state.uuidTotal=$page.total
        $controls.UuidRows.ItemsSource=@($page.rows|Select-Object *,@{Name='resolutionLabel';Expression={switch -CaseSensitive ($_.resolution){'Unique'{'Única'} 'Missing'{'Não localizada'} 'Ambiguous'{'Ambígua'} 'Empty'{'Vazia'} default{$_.resolution}}}})
        $controls.UuidInfo.Text=Format-BcViewerRange $page.offset $page.rows.Count $page.total
        $controls.UuidPrev.IsEnabled=$state.uuidOffset -gt 0
        $controls.UuidNext.IsEnabled=($state.uuidOffset+100) -lt $state.uuidTotal
    }
    $controls.UuidApply.Add_Click({try{$state.uuidOffset=0;Update-BcUuidPage}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.UuidPrev.Add_Click({try{$state.uuidOffset=[Math]::Max(0,$state.uuidOffset-100);Update-BcUuidPage}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.UuidNext.Add_Click({try{if($state.uuidOffset+100 -lt $state.uuidTotal){$state.uuidOffset+=100;Update-BcUuidPage}}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.MemberCondition.ItemsSource=@(New-BcViewerChoices @('Different','Equal','OnlyA','OnlyB','ExceptEqual'))
    $controls.MemberCondition.SelectedIndex=0
    function Reset-BcMemberSelection {
        $controls.MemberEvidence.Text=if($state.memberTotal){'Selecione um membro para consultar a evidência capturada.'}else{'Nenhum membro no recorte atual.'}
        $controls.MemberContext.Text=if($state.memberParent){$controls.Selected.Text+' > '+$state.memberParent}else{$controls.Selected.Text}
        foreach($action in @('MemberOpenDiff','MemberOpenWorkbook','MemberOpenImage')){
            $controls[$action].IsEnabled=$false
            $controls[$action].Tag=$null
        }
        $controls.MemberOpenPackage.Visibility='Collapsed'
        $controls.MemberBackPackage.IsEnabled=$state.memberHistory.Count -gt 0
    }
    function Update-BcMemberPage {
        $entries=$state.memberEntries
        if($state.memberContainer){$entries=$state.memberContainer.nestedPackage.entries}
        $page=Get-BcPackageMemberPage -Entries $entries -Query $state.memberQuery -Condition $state.memberCondition -Offset $state.memberOffset -ParentPath $state.memberParent -ParentKey $state.memberContainer.evidenceSegmentKey
        $state.memberTotal=$page.total
        $controls.Members.ItemsSource=@($page.rows|Select-Object *,@{Name='roleLabel';Expression={Get-BcPresentationLabel $_.role}},@{Name='conditionLabel';Expression={Get-BcPresentationLabel $_.condition}},@{Name='ViewerSizeA';Expression={Format-BcViewerSize $_.sizeA}},@{Name='ViewerBytesA';Expression={Format-BcViewerSize $_.sizeA -Exact}},@{Name='ViewerSizeB';Expression={Format-BcViewerSize $_.sizeB}},@{Name='ViewerBytesB';Expression={Format-BcViewerSize $_.sizeB -Exact}})
        Reset-BcMemberSelection
        $controls.MemberInfo.Text=Format-BcViewerRange $page.offset $page.rows.Count $page.total
        $controls.MemberPrev.IsEnabled=$state.memberOffset -gt 0
        $controls.MemberNext.IsEnabled=$state.memberOffset+100 -lt $page.total
        $controls.MemberPreviousItem.IsEnabled=$false
        $controls.MemberNextItem.IsEnabled=$controls.Members.Items.Count -gt 0
    }
    function Apply-BcMemberFilter {
        if($state.restoringMemberPage){return}
        $state.memberOffset=0;$state.memberQuery=$controls.MemberQuery.Text
        $state.memberCondition=[string]$controls.MemberCondition.SelectedItem.Key
        Update-BcMemberPage
    }
    $controls.MemberApply.Add_Click({try{Apply-BcMemberFilter}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.MemberCondition.Add_SelectionChanged({try{Apply-BcMemberFilter}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.MemberQuery.Add_KeyDown({param($sender,$e) if($e.Key -eq [Windows.Input.Key]::Enter){try{Apply-BcMemberFilter;$e.Handled=$true}catch{$controls.Status.Text=$_.Exception.Message}}})
    $controls.MemberPrev.Add_Click({try{$state.memberOffset=[Math]::Max(0,$state.memberOffset-100);Update-BcMemberPage}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.MemberNext.Add_Click({try{if($state.memberOffset+100 -lt $state.memberTotal){$state.memberOffset+=100;Update-BcMemberPage}}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.WorkbookCondition.ItemsSource=@(New-BcViewerChoices @('Different','OnlyA','OnlyB','Inconclusive'));$controls.WorkbookCondition.SelectedIndex=0
    $controls.WorkbookSearchMode.ItemsSource=@([pscustomobject]@{Key='Auto';Label='Automático'},[pscustomobject]@{Key='Address';Label='Endereço exato'},[pscustomobject]@{Key='Text';Label='Texto'})
    $controls.WorkbookSearchMode.SelectedValue='Auto'
    function Update-BcWorkbookCategories([string]$Preferred){
        $source=$controls.WorkbookSource.SelectedItem
        if($null -eq $source){$controls.WorkbookCategory.ItemsSource=$null;return}
        $prior=$state.workbookRefreshing;$state.workbookRefreshing=$true
        try{
            $choices=@(Get-BcWorkbookCategoryChoices $source.evidence ([string]$controls.WorkbookSheet.SelectedValue))
            $controls.WorkbookCategory.ItemsSource=$choices
            if(-not $Preferred){$Preferred=if($source.evidence.contentStatus -ceq 'Observed'){'Content'}else{'All'}}
            $controls.WorkbookCategory.SelectedValue=$Preferred
            $controls.WorkbookNotice.ToolTip=$source.evidence.diagnostic
            if($source.evidence.contentStatus -cne 'Observed'){
                $controls.WorkbookNotice.Text='Projeção de conteúdo indisponível; evidência técnica preservada. '+$source.evidence.contentDiagnostic
            }else{
                $pending=@($choices|Where-Object {$_.Key -ceq 'Pending'})[0]
                $controls.WorkbookNotice.Text='Conteúdo e cache separados; sem recálculo. Pendências de interpretação: '+$pending.Count+'. Contadores da planilha selecionada (ou arquivo inteiro), antes da pesquisa/condição; conteúdo em células, técnica em campos.'
                if($source.evidence.exclusiveSide -cin @('A','B')){
                    $otherSide=if($source.evidence.exclusiveSide -ceq 'A'){'B'}else{'A'}
                    $controls.WorkbookNotice.Text=('Presente apenas em {0}; lado {1} ausente. ' -f $source.evidence.exclusiveSide,$otherSide)+$controls.WorkbookNotice.Text
                }
            }
        }finally{$state.workbookRefreshing=$prior}
    }
    function Update-BcWorkbookPage {
        $source=$controls.WorkbookSource.SelectedItem
        if($null -eq $source){$controls.WorkbookRows.ItemsSource=$null;$controls.WorkbookInfo.Text='';$state.workbookTotal=0;return}
        $page=Get-BcWorkbookPage -Evidence $source.evidence -Sheet ([string]$controls.WorkbookSheet.SelectedValue) -Query $state.workbookQuery -Offset $state.workbookOffset -Condition ([string]$controls.WorkbookCondition.SelectedItem.Key) -Category $(if($controls.WorkbookCategory.SelectedValue){[string]$controls.WorkbookCategory.SelectedValue}else{'All'}) -ExactCell:($state.workbookSearchMode -ceq 'Address' -or ($state.workbookSearchMode -ceq 'Auto' -and $state.workbookQuery -match '^\$?[A-Za-z]{1,3}\$?[1-9][0-9]{0,6}$'))
        $state.workbookTotal=$page.total;$controls.WorkbookRows.ItemsSource=@($page.rows)
        $controls.WorkbookInfo.Text=Format-BcViewerRange $page.offset $page.rows.Count $page.total
        $controls.WorkbookPrev.IsEnabled=$state.workbookOffset -gt 0;$controls.WorkbookNext.IsEnabled=$state.workbookOffset+100 -lt $page.total
    }
    $controls.WorkbookSource.Add_SelectionChanged({
        try{
            $state.workbookRefreshing=$true;$state.workbookOffset=0;$source=$controls.WorkbookSource.SelectedItem
            $choices=New-Object 'System.Collections.Generic.List[object]';$choices.Add([pscustomobject]@{key='';label='Todas as planilhas / partes'})
            if($source){
                $names=[Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
                foreach($row in $source.evidence.rows){if($row.sheet){[void]$names.Add([string]$row.sheet)}}
                foreach($row in $source.evidence.contentRows){if($row.sheet){[void]$names.Add([string]$row.sheet)}}
                foreach($name in $names){$choices.Add([pscustomobject]@{key=$name;label=$name})}
            }else{$controls.WorkbookNotice.Text='';$controls.WorkbookNotice.ToolTip=$null}
            $controls.WorkbookSheet.ItemsSource=$choices.ToArray();$controls.WorkbookSheet.SelectedIndex=0
            Update-BcWorkbookCategories ''
        }catch{$controls.Status.Text=$_.Exception.Message}
        finally{$state.workbookRefreshing=$false}
        try{Update-BcWorkbookPage}catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.WorkbookCategory.Add_SelectionChanged({if($state.workbookRefreshing){return};try{$state.workbookOffset=0;Update-BcWorkbookPage}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.WorkbookCondition.Add_SelectionChanged({if($state.workbookRefreshing){return};try{$state.workbookOffset=0;Update-BcWorkbookPage}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.WorkbookSheet.Add_SelectionChanged({
        if($state.workbookRefreshing){return}
        try{$state.workbookOffset=0;Update-BcWorkbookCategories ([string]$controls.WorkbookCategory.SelectedValue);Update-BcWorkbookPage}catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.WorkbookRows.Add_SelectionChanged({
        $row=$controls.WorkbookRows.SelectedItem
        $controls.WorkbookCellEvidence.IsEnabled=[bool]($row -and $row.sheet -and $row.cell -cmatch '^[A-Z]{1,3}[1-9][0-9]{0,6}$')
    })
    $controls.WorkbookCellEvidence.Add_Click({
        try{
            $row=$controls.WorkbookRows.SelectedItem
            if(-not $row -or -not $row.sheet -or $row.cell -cnotmatch '^[A-Z]{1,3}[1-9][0-9]{0,6}$'){return}
            $state.workbookRefreshing=$true
            try{
                $controls.WorkbookSheet.SelectedValue=$row.sheet
                Update-BcWorkbookCategories 'All'
                $controls.WorkbookCondition.SelectedValue=''
                $controls.WorkbookSearchMode.SelectedValue='Address';$state.workbookSearchMode='Address'
                $controls.WorkbookQuery.Text=$row.cell;$state.workbookQuery=$row.cell;$state.workbookOffset=0
            }finally{$state.workbookRefreshing=$false}
            Update-BcWorkbookPage
        }catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.WorkbookApply.Add_Click({try{$state.workbookQuery=$controls.WorkbookQuery.Text;$state.workbookSearchMode=[string]$controls.WorkbookSearchMode.SelectedValue;$state.workbookOffset=0;Update-BcWorkbookPage}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.WorkbookQuery.Add_KeyDown({param($sender,$e) if($e.Key -eq [Windows.Input.Key]::Enter){try{$state.workbookQuery=$controls.WorkbookQuery.Text;$state.workbookSearchMode=[string]$controls.WorkbookSearchMode.SelectedValue;$state.workbookOffset=0;Update-BcWorkbookPage;$e.Handled=$true}catch{$controls.Status.Text=$_.Exception.Message}}})
    $controls.WorkbookPrev.Add_Click({try{$state.workbookOffset=[Math]::Max(0,$state.workbookOffset-100);Update-BcWorkbookPage}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.WorkbookNext.Add_Click({try{if($state.workbookOffset+100 -lt $state.workbookTotal){$state.workbookOffset+=100;Update-BcWorkbookPage}}catch{$controls.Status.Text=$_.Exception.Message}})
    function Test-BcViewerPagedDiff($section){
        return ($null -ne $section -and $section.lazyKey -and
            $null -ne (Get-BcDeferredDiffIndexInfo $Session ([int]$state.reviewRecordId) $section))
    }
    function Test-BcViewerFoldContext($section){
        return ($controls.FoldContext.IsChecked -and -not ($controls.FilterHighlights.IsChecked -and
            (Test-BcSectionHasPositiveInvestigation $section $state.package $Session.initial.scanScope.effective)))
    }
    function Get-BcActiveDiffIndex($section){
        if(Test-BcViewerPagedDiff $section){
            $id=[int]$state.reviewRecordId
            if(Test-BcViewerFoldContext $section){
                if($controls.Mode.SelectedIndex -eq 1){
                    if($null -eq $state.contextIndex){$state.contextIndex=New-BcDeferredDiffLayout $Session $id $section -Fold}
                    return $state.contextIndex
                }
                if($null -eq $state.splitFolded){$state.splitFolded=New-BcDeferredDiffLayout $Session $id $section -Fold -Split}
                return $state.splitFolded
            }
            if($controls.Mode.SelectedIndex -eq 1){return $null}
            if($null -eq $state.splitFull){$state.splitFull=New-BcDeferredDiffLayout $Session $id $section -Split}
            return $state.splitFull
        }
        if(Test-BcViewerFoldContext $section){
            if($null -eq $state.contextIndex){$state.contextIndex=@(Get-BcDiffContextIndex -Rows $section.rows)}
            if($controls.Mode.SelectedIndex -eq 1){return ,$state.contextIndex}
            if($null -eq $state.splitFolded){$state.splitFolded=@(Get-BcSplitIndex -Rows $section.rows -ContextIndex $state.contextIndex)}
            return ,$state.splitFolded
        }
        if($controls.Mode.SelectedIndex -eq 1){return $null}
        if($null -eq $state.splitFull){$state.splitFull=@(Get-BcSplitIndex -Rows $section.rows)}
        return ,$state.splitFull
    }
    function Update-BcViewerDiff {
        $section=$controls.Sections.SelectedItem
        $state.pagedDiffReady=$false
        $positive=$null -ne $section -and $controls.FilterHighlights.IsChecked -and (Test-BcSectionHasPositiveInvestigation $section $state.package $Session.initial.scanScope.effective)
        $controls.FoldContext.IsEnabled=-not $positive
        $controls.FoldContext.ToolTip=if($positive){'Contexto aberto para não ocultar correspondências do filtro.'}else{'Recolher linhas iguais fora do contexto de alterações.'}
        $controls.ChangePrev.IsEnabled=$null -ne $section -and $section.status -cne 'LiteralPreview'
        $controls.ChangeNext.IsEnabled=$controls.ChangePrev.IsEnabled
        if($null -ne $state.loadedDiffSection -and -not [object]::ReferenceEquals($section,$state.loadedDiffSection)){
            $state.loadedDiffSection.rows=$null;$state.loadedDiffSection=$null
            $controls.Split.ItemsSource=$null;$controls.Unified.ItemsSource=$null
        }
        if($null -eq $section){
            $controls.Split.ItemsSource=$null;$controls.Unified.ItemsSource=$null
            $controls.DiffInfo.Text='Sem diff textual';$state.diffTotal=0
            $controls.NoDiff.Text=$state.noTextDiffMessage;$controls.NoDiff.Visibility='Visible'
            $controls.DiffPrev.IsEnabled=$false;$controls.DiffNext.IsEnabled=$false;return
        }
        if(Test-BcViewerPagedDiff $section){
            if($state.loadedDiffSection){
                $state.loadedDiffSection.rows=$null;$state.loadedDiffSection=$null
                $state.contextIndex=$null;$state.splitFolded=$null;$state.splitFull=$null
            }
            $controls.Split.ItemsSource=$null;$controls.Unified.ItemsSource=$null
            $state.diffTotal=0;$controls.DiffPrev.IsEnabled=$false;$controls.DiffNext.IsEnabled=$false
            $timer=[Diagnostics.Stopwatch]::StartNew()
            try{
                $layout=Get-BcActiveDiffIndex $section
                $page=if($null -eq $layout){Get-BcDeferredDiffPage $Session ([int]$state.reviewRecordId) $section -Offset $state.diffOffset -Limit $state.limit}
                    else{Get-BcDeferredProjectedDiffPage $Session ([int]$state.reviewRecordId) $section $layout -Split:($controls.Mode.SelectedIndex -eq 0) -Offset $state.diffOffset -Limit $state.limit}
                if($controls.FilterHighlights.IsChecked){Set-BcConfirmedCommentHighlights $page $section $state.package $Session.initial.scanScope.effective ($controls.Mode.SelectedIndex -eq 0);Set-BcHistoryTextHighlights $page $section $state.package $Session.initial.scanScope.effective ($controls.Mode.SelectedIndex -eq 0);Set-BcVersionTextHighlights $page $section $state.package $Session.initial.scanScope.effective ($controls.Mode.SelectedIndex -eq 0)}
                if($controls.Mode.SelectedIndex -eq 1){
                    $controls.Unified.ItemsSource=@($page.rows|Select-Object *,@{Name='kindLabel';Expression={if($_.eolOnly){'Somente EOL'}else{Get-BcPresentationLabel $_.kind}}})
                }else{$controls.Split.ItemsSource=@($page.rows)}
                $controls.NoDiff.Visibility='Collapsed';$state.diffTotal=$page.total;$state.pagedDiffReady=$true
                $controls.DiffInfo.Text=(Format-BcViewerRange $page.offset $page.rows.Count $page.total)+" itens | $($section.rowCount) linhas de evidência | consulta paginada | "+(Get-BcInlinePresentationLabel $section.inlineStatus)
                $controls.DiffPrev.IsEnabled=$state.diffOffset -gt 0
                $controls.DiffNext.IsEnabled=($state.diffOffset+$state.limit) -lt $state.diffTotal
                $elapsed=$timer.Elapsed.TotalMilliseconds
                $presentationMetrics.diffPagedReads++;$presentationMetrics.diffPagedTotalMs+=$elapsed
                $presentationMetrics.diffPagedMaxMs=[Math]::Max($presentationMetrics.diffPagedMaxMs,$elapsed)
            }catch{
                $controls.NoDiff.Text='Não foi possível consultar a página da evidência. Ausência de linhas não comprova igualdade.'
                $controls.NoDiff.Visibility='Visible';Update-BcReviewNotice;throw
            }
            Update-BcReviewNotice
            return
        }
        if($section.lazyKey -and $null -eq $section.rows){
            $controls.Split.ItemsSource=$null;$controls.Unified.ItemsSource=$null
            $state.diffTotal=0;$controls.DiffPrev.IsEnabled=$false;$controls.DiffNext.IsEnabled=$false
            $controls.DiffInfo.Text='Carregando evidência do membro...'
            try{
                $section.rows=Get-BcDeferredMemberDiffRows $Session ([int]$state.reviewRecordId) $section
                $state.loadedDiffSection=$section
            }catch{
                $controls.NoDiff.Text='Não foi possível consultar a evidência deste membro. Ausência de linhas não comprova igualdade.'
                $controls.NoDiff.Visibility='Visible';Update-BcReviewNotice
                throw
            }
        }
        $controls.NoDiff.Visibility='Collapsed'
        $index=Get-BcActiveDiffIndex $section
        if($controls.Mode.SelectedIndex -eq 1){
            if(Test-BcViewerFoldContext $section){$page=Get-BcDiffContextPage -Rows $section.rows -Index $index -Offset $state.diffOffset -Limit $state.limit}
            else{$page=Get-BcDiffPresentationPage -Rows $section.rows -Offset $state.diffOffset -Limit $state.limit}
            if($controls.FilterHighlights.IsChecked){Set-BcConfirmedCommentHighlights $page $section $state.package $Session.initial.scanScope.effective $false;Set-BcHistoryTextHighlights $page $section $state.package $Session.initial.scanScope.effective $false;Set-BcVersionTextHighlights $page $section $state.package $Session.initial.scanScope.effective $false}
            $controls.Unified.ItemsSource=@($page.rows|Select-Object *,@{Name='kindLabel';Expression={if($_.eolOnly){'Somente EOL'}else{Get-BcPresentationLabel $_.kind}}});$controls.Split.ItemsSource=$null
        }else{
            $page=Get-BcSplitPresentationPage -Rows $section.rows -Index $index -Offset $state.diffOffset -Limit $state.limit
            if($controls.FilterHighlights.IsChecked){Set-BcConfirmedCommentHighlights $page $section $state.package $Session.initial.scanScope.effective $true;Set-BcHistoryTextHighlights $page $section $state.package $Session.initial.scanScope.effective $true;Set-BcVersionTextHighlights $page $section $state.package $Session.initial.scanScope.effective $true}
            $controls.Split.ItemsSource=@($page.rows);$controls.Unified.ItemsSource=$null
        }
        $state.diffTotal=$page.total
        $controls.DiffInfo.Text=(Format-BcViewerRange $page.offset $page.rows.Count $page.total)+" itens | $($section.rows.Count) linhas de evidência | "+$(if($section.status -ceq 'LiteralPreview'){'Prévia literal; alinhamento indisponível'}else{Get-BcInlinePresentationLabel $section.inlineStatus})
        $controls.DiffPrev.IsEnabled=$state.diffOffset -gt 0
        $controls.DiffNext.IsEnabled=($state.diffOffset+$state.limit) -lt $state.diffTotal
    }
    function Move-BcViewerToOriginal([int]$Index){
        $section=$controls.Sections.SelectedItem
        if($null -eq $section -or $Index -lt 0){return}
        $paged=Test-BcViewerPagedDiff $section
        if(-not $paged -and $section.lazyKey -and $null -eq $section.rows){$state.diffOffset=0;Update-BcViewerDiff}
        $count=if($paged){[int]$section.rowCount}else{$section.rows.Count}
        if($Index -ge $count){return}
        $state.changeIndex=$Index;$displayIndex=$Index
        $projection=Get-BcActiveDiffIndex $section
        if($null -ne $projection){
            $j=if($paged){$projection.Find($Index)}else{Find-BcProjectedIndex -Index $projection -OriginalIndex $Index}
            if($j -lt 0){throw 'Original line is missing from the projection.'}
            $entry=if($paged){$projection.Get($j)}else{$projection[$j]}
            if($entry.kind -ceq 'Context'){
                $controls.FoldContext.IsChecked=$false
                $projection=Get-BcActiveDiffIndex $section
                if($null -ne $projection){
                    $displayIndex=if($paged){$projection.Find($Index)}else{Find-BcProjectedIndex -Index $projection -OriginalIndex $Index}
                    if($displayIndex -lt 0){throw 'Original line is missing from the expanded projection.'}
                }
            }else{$displayIndex=$j}
        }
        $state.diffOffset=[int]([Math]::Floor($displayIndex/$state.limit)*$state.limit)
        Update-BcViewerDiff
        $active=if($controls.Mode.SelectedIndex -eq 1){$controls.Unified}else{$controls.Split}
        $position=$displayIndex-$state.diffOffset
        if($position -ge 0 -and $position -lt $active.Items.Count){
            $item=$active.Items[$position]
            if($controls.Mode.SelectedIndex -eq 0){
                $kind=if($paged){(Get-BcDeferredDiffPage $Session ([int]$state.reviewRecordId) $section -Offset $Index -Limit 1).rows[0].kind}else{$section.rows[$Index].Kind}
                $column=if($kind -cin @('Add','LiteralB')){$active.Columns[4]}else{$active.Columns[1]}
                $active.CurrentCell=[Windows.Controls.DataGridCellInfo]::new($item,$column)
                $active.SelectedCells.Clear();$active.SelectedCells.Add($active.CurrentCell)
                $active.ScrollIntoView($item,$column)
            }else{$active.SelectedIndex=$position;$active.ScrollIntoView($item)}
        }
    }
    function Get-BcViewerFilter {
        @{
            Category=[string]$controls.Category.SelectedItem.Key;ContentKind=[string]$controls.ContentKind.SelectedItem.Key
            PackageCondition=[string]$controls.PackageFilter.SelectedItem.Key;ReviewPriority=[string]$controls.ReviewFilter.SelectedItem.Key;ScanInvestigation=[string]$controls.InvestigationFilter.SelectedItem.Key;Query=$controls.Query.Text
            IncompleteOnly=[bool]$controls.IncompleteOnly.IsChecked;FolderOnly=[bool]$controls.FolderMode.IsChecked;Directory=$state.directory
            NameOnly=($controls.SearchField.SelectedIndex -eq 1);SearchMode=@('Contains','Exact','Starts','Ends')[$controls.SearchMode.SelectedIndex]
            CaseSensitive=[bool]$controls.CaseSensitive.IsChecked
        }
    }
    function Update-BcFilterInfo {
        if($null -eq $state.appliedFilter){return}
        $controls.FilterInfo.Text=(Get-BcExportFilterSummary $state.appliedFilter $state.total) -replace '^Filtro aplicado: \d+ registros \(todas as páginas\)\.\s*','Filtro aplicado: '
        $filter=$state.appliedFilter
        $advancedCount=@(if($filter.ContentKind){1};if($filter.PackageCondition){1};if($filter.NameOnly){1};if($filter.SearchMode -and $filter.SearchMode -cne 'Contains'){1};if($filter.CaseSensitive){1};if($filter.IncompleteOnly){1}).Count
        $arrow=if($controls.AdvancedPanel.Visibility -eq 'Visible'){' ▴'}else{' ▾'}
        $controls.ShowAdvanced.Content=$(if($advancedCount){'Filtros avançados ('+$advancedCount+')'}else{'Filtros avançados'})+$arrow
        if($controls.Query.Text -cne [string]$state.appliedFilter.Query){$controls.FilterInfo.Text+=' | Pesquisa editada: clique Filtrar ou pressione Enter para aplicar.'}
    }
    function Update-BcViewerList {
        param([switch]$UseAppliedFilter)
        if($state.exportListBusy -or $state.resettingFilters){return}
        $filter=if($UseAppliedFilter -and $state.appliedFilter){$state.appliedFilter.Clone()}else{Get-BcViewerFilter}
        $controls.Directory.Text=if($filter.FolderOnly){if($state.directory){$state.directory}else{'Raiz'}}else{'Pesquisa global'}
        $page=Get-BcPresentationPage $Session @filter -Offset $state.offset -Limit $state.limit
        $state.total=$page.total;$state.appliedFilter=$filter.Clone()
        $controls.Files.ItemsSource=@($page.rows|Select-Object *,@{Name='ViewerFileName';Expression={[IO.Path]::GetFileName($_.Path)}},@{Name='ViewerSizeA';Expression={Format-BcViewerSize $_.SizeA}},@{Name='ViewerBytesA';Expression={Format-BcViewerSize $_.SizeA -Exact}},@{Name='ViewerSizeB';Expression={Format-BcViewerSize $_.SizeB}},@{Name='ViewerBytesB';Expression={Format-BcViewerSize $_.SizeB -Exact}},@{Name='CategoryLabel';Expression={Get-BcFileConditionLabel $_.Category}},@{Name='ContentKindLabel';Expression={Get-BcPresentationLabel $_.ContentKind}},@{Name='PackageConditionLabel';Expression={Get-BcPresentationLabel $_.PackageCondition}},@{Name='ReviewPriorityLabel';Expression={Get-BcPresentationLabel $_.ReviewPriority}},@{Name='ScanInvestigationLabel';Expression={Get-BcPresentationLabel $_.ScanInvestigation}},@{Name='CorrespondenceLabel';Expression={
            $parts=@(if($_.ScanCorrespondence){$_.ScanCorrespondence};switch($_.ReviewPriority){'ReviewRecommendedVersion'{'Somente versão'} 'ReviewRecommendedEol'{'Somente EOL'} 'ReviewRecommendedVersionEol'{'Versão + EOL'}})
            $parts -join ' | '
        }})
        $controls.PageInfo.Text=Format-BcViewerRange $page.offset $page.rows.Count $page.total
        $controls.Next.IsEnabled=($state.offset+$state.limit) -lt $state.total
        $controls.Previous.IsEnabled=$state.offset -gt 0
        Update-BcFilterInfo
    }
    function New-BcTreeFolder([string]$Directory,[string]$Label){
        $node=[Windows.Controls.TreeViewItem]::new()
        $node.Header=$Label;$node.Tag=[pscustomobject]@{kind='Folder';directory=$Directory;loaded=$false}
        $placeholder=[Windows.Controls.TreeViewItem]::new();$placeholder.Header='...';$placeholder.IsEnabled=$false
        [void]$node.Items.Add($placeholder)
        $node.Add_Expanded({
            param($sender,$eventArgs)
            if(-not [object]::ReferenceEquals($eventArgs.OriginalSource,$sender) -or $sender.Tag.loaded){return}
            try{
                $sender.Items.Clear()
                Add-BcTreeFolderPage $sender 0
                $sender.Tag.loaded=$true
            }catch{$controls.Status.Text=$_.Exception.Message}
        })
        $node
    }
    function Add-BcTreeFolderPage($Parent,[int]$Offset){
        $page=Get-BcFolderPresentationPage $Session -Directory $Parent.Tag.directory -Offset $Offset -Limit 100
        foreach($row in $page.rows){
            $last=$row.Path.LastIndexOf([char]92)
            $label=$row.Path.Substring($last+1)
            [void]$Parent.Items.Add((New-BcTreeFolder $row.Path $label))
        }
        $next=$Offset+$page.rows.Count
        if($next -lt $page.total){
            $more=[Windows.Controls.TreeViewItem]::new()
            $more.Header='Carregar mais...';$more.Tag=[pscustomobject]@{kind='More';parent=$Parent;offset=$next}
            [void]$Parent.Items.Add($more)
        }
    }
    $controls.Folders.Add_SelectedItemChanged({
        try{
            $node=$controls.Folders.SelectedItem
            if($null -eq $node -or $null -eq $node.Tag){return}
            if($node.Tag.kind -ceq 'More'){
                $parent=$node.Tag.parent;$offset=$node.Tag.offset
                Add-BcTreeFolderPage $parent $offset
                $parent.Items.Remove($node);return
            }
            if($node.Tag.kind -ceq 'Folder'){
                $state.directory=$node.Tag.directory;$state.offset=0;$controls.FolderMode.IsChecked=$true;Update-BcViewerList
            }
        }catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.FolderMode.Add_Click({try{$state.offset=0;Update-BcViewerList}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.BrowseRoot.Add_Click({try{$state.directory='';$state.offset=0;$controls.FolderMode.IsChecked=$true;Update-BcViewerList}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.BrowseUp.Add_Click({try{$index=$state.directory.LastIndexOf([char]92);$state.directory=if($index -ge 0){$state.directory.Substring(0,$index)}else{''};$state.offset=0;$controls.FolderMode.IsChecked=$true;Update-BcViewerList}catch{$controls.Status.Text=$_.Exception.Message}})
    # The placement target is the row actually clicked, even if another
    # file was selected. No diff projection or file read is required.
    $controls.FilePathMenu.Add_Opened({
        param($sender,$e)
        foreach($item in $sender.Items){if($item -is [Windows.Controls.MenuItem]){$item.Tag=$null;$item.IsEnabled=$false}}
        try{
            $target=$sender.PlacementTarget
            if($target -isnot [Windows.Controls.DataGridRow] -or $null -eq $target.DataContext -or
               -not $controls.Files.Items.Contains($target.DataContext)){return}
            $choices=Get-BcFilePathCopyOptions $Session $target.DataContext
            $sender.Items[0].Tag=$choices.A
            $sender.Items[1].Tag=$choices.B
            $sender.Items[2].Tag=$choices.Both
            $sender.Items[4].Tag=$choices.Relative
            foreach($item in $sender.Items){if($item -is [Windows.Controls.MenuItem]){$item.IsEnabled=-not [string]::IsNullOrEmpty([string]$item.Tag)}}
        }catch{$controls.Status.Text='Não foi possível preparar a cópia do caminho: '+$_.Exception.Message}
    })
    foreach($item in $controls.FilePathMenu.Items){
        if($item -isnot [Windows.Controls.MenuItem]){continue}
        $item.Add_Click({
            param($sender,$e)
            if(-not $sender.IsEnabled -or [string]::IsNullOrEmpty([string]$sender.Tag)){return}
            try{
                $literal=[string]$sender.Tag
                if($EngineeringClipboard){& $EngineeringClipboard $literal}
                else{[Windows.Clipboard]::SetText($literal,[Windows.TextDataFormat]::UnicodeText)}
                $controls.Status.Text='Caminho copiado para a área de transferência.'
            }catch{$controls.Status.Text='Falha ao copiar o caminho: '+$_.Exception.Message}
        })
    }
    $controls.Files.Add_MouseDoubleClick({
        try{
            $row=$controls.Files.SelectedItem
            if($null -ne $row -and $row.HasDirectory){
                $state.directory=$row.Path;$state.offset=0;$controls.FolderMode.IsChecked=$true;Update-BcViewerList
            }
        }catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.Export.Add_Click({
        if($diagnosticOnly){return}
        # Explicit destination and warning; never automatic or inside a source.
        try{
            $filter=$state.appliedFilter.Clone()
            $scope=Get-BcExportFilterSummary $filter $state.total
            $selection=Show-BcDirectorySelection -Mode Export -ExportSummary $scope -RootA $Session.initial.rootA -RootB $Session.initial.rootB -Owner $window -PreviousSelection $(if($state.lastExportDirectory){@{Directory=$state.lastExportDirectory}})
            if($null -eq $selection){return}
            $dest=$selection.Directory
            $controls.Export.IsEnabled=$false
            $worker=Start-BcExportWorker -Session $Session -Directory $dest -Filter $filter @ExportLimits
            $result=Show-BcWorkerProgress -Worker $worker -Title 'Exportação em execução' -InitialMessage 'Preparando pacote...' -Owner $window
            if($result.status -ceq 'ExportedExperimental'){$controls.Status.Text='ZIP exportado: '+$result.path+' | Sessão: '+$Session.id+' | SHA-256: '+$result.sha256;$state.lastExportDirectory=[IO.Path]::GetDirectoryName($result.path);$controls.OpenExport.IsEnabled=$true}
            else{$controls.Status.Text='Exportação não concluída: '+(Get-BcPresentationLabel $result.status)+' | '+$result.diagnostic}
        }catch{$controls.Status.Text=$_.Exception.Message}
        finally{$controls.Export.IsEnabled=$true}
    })
    $controls.OpenExport.Add_Click({
        if($diagnosticOnly -or -not $state.lastExportDirectory){return}
        try{
            $dest=Resolve-BcSelectedFolder $state.lastExportDirectory 'Pasta exportada'
            $check=[CentralBC.Comparator.DestinationPolicy]::Observe($Session.initial.rootA,$Session.initial.rootB,$dest)
            if($check.Status -cne 'ObservedDisjoint'){throw 'Destino não está mais validado.'}
            $info=[Diagnostics.ProcessStartInfo]::new();$info.FileName=$dest;$info.UseShellExecute=$true
            $opened=[Diagnostics.Process]::Start($info);if($opened){$opened.Dispose()}
        }catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.DiffFind.Add_Click({
        try{
            $section=$controls.Sections.SelectedItem
            if($null -eq $section -or [string]::IsNullOrEmpty($controls.DiffQuery.Text)){return}
            $index=if(Test-BcViewerPagedDiff $section){Find-BcDeferredDiffMatch $Session ([int]$state.reviewRecordId) $section -Query $controls.DiffQuery.Text -Index $state.changeIndex}else{Find-BcDiffLine -Rows $section.rows -Query $controls.DiffQuery.Text -After $state.changeIndex}
            if($index -lt 0){$controls.Status.Text='Nenhuma ocorrência posterior nesta seção.';return}
            Move-BcViewerToOriginal $index
        }catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.DiffQuery.Add_TextChanged({$state.changeIndex=-1})
    $controls.FoldContext.Add_Click({try{$state.diffOffset=0;Update-BcViewerDiff;Update-BcReviewNotice}catch{$controls.Status.Text=$_.Exception.Message}})
    function Show-BcClickedDiffCopyMenu($Grid,$Cell){
        if($diagnosticOnly -or $null -eq $Cell -or $null -eq $Cell.Column){return}
        $row=$Cell.DataContext
        if($null -eq $row -or -not $Grid.Items.Contains($row)){return}
        $menu=[Windows.Controls.ContextMenu]::new()
        $menu.PlacementTarget=$Cell
        $menu.Background=$window.Resources['BcSurface'];$menu.Foreground=$window.Resources['BcText']
        $index=$Grid.Columns.IndexOf($Cell.Column)
        $sides=if($Grid -eq $controls.Split){if($index -lt 3){'A'}else{'B'}}else{
            if($index -eq 0){'A'}elseif($index -eq 1){'B'}else{@('A','B')}
        }
        foreach($side in @($sides)){
            try{
                if($Grid -eq $controls.Split){$literal=Get-BcSplitCapturedLineForCopy $row -Side $side}
                else{
                    if($null -eq $row.('line'+$side) -or [string]::IsNullOrEmpty([string]$row.('line'+$side))){continue}
                    $literal=Get-BcCapturedLineForCopy $row
                }
                if([string]::IsNullOrEmpty([string]$literal)){continue}
                $item=[Windows.Controls.MenuItem]::new();$item.Header='Copiar linha '+$side;$item.Tag=[string]$literal
                $item.Add_Click({param($sender,$e)
                    if($diagnosticOnly){return}
                    try{
                        if($EngineeringClipboard){& $EngineeringClipboard ([string]$sender.Tag)}
                        else{[Windows.Clipboard]::SetText([string]$sender.Tag,[Windows.TextDataFormat]::UnicodeText)}
                        $controls.Status.Text='Linha capturada copiada. O aplicativo de destino pode normalizar terminadores.'
                    }catch{$controls.Status.Text=$_.Exception.Message}
                })
                [void]$menu.Items.Add($item)
            }catch{continue}
        }
        if($menu.Items.Count){$menu.IsOpen=$true}
    }
    foreach($grid in @($controls.Split,$controls.Unified)){
        $grid.Add_PreviewMouseRightButtonDown({param($sender,$e)
            if($diagnosticOnly){return}
            $node=$e.OriginalSource
            while($null -ne $node -and $node -isnot [Windows.Controls.DataGridCell]){
                if($node -is [Windows.Media.Visual] -or $node -is [Windows.Media.Media3D.Visual3D]){$node=[Windows.Media.VisualTreeHelper]::GetParent($node)}
                elseif($node -is [Windows.FrameworkContentElement]){$node=$node.Parent}
                else{$node=$null}
            }
            if($node -is [Windows.Controls.DataGridCell]){Show-BcClickedDiffCopyMenu $sender $node;$e.Handled=$true}
        })
    }
    $controls.CopyLine.Add_Click({
        if($diagnosticOnly){return}
        try{
            $active=if($controls.Mode.SelectedIndex -eq 1){$controls.Unified}else{$controls.Split}
            $literal=if($controls.Mode.SelectedIndex -eq 1){
                if($null -eq $active.SelectedItem){throw 'Selecione uma linha de evidência.'}
                Get-BcCapturedLineForCopy $active.SelectedItem
            }else{
                if(-not $active.CurrentCell.IsValid -or $active.SelectedCells.Count -ne 1){throw 'Selecione uma célula A ou B.'}
                $side=if($active.Columns.IndexOf($active.CurrentCell.Column) -lt 3){'A'}else{'B'}
                Get-BcSplitCapturedLineForCopy $active.CurrentCell.Item -Side $side
            }
            if($literal.Length -eq 0){throw 'Linha sem conteúdo copiável.'}
            if($EngineeringClipboard){& $EngineeringClipboard $literal}
            else{[Windows.Clipboard]::SetText($literal,[Windows.TextDataFormat]::UnicodeText)}
            $controls.Status.Text='Linha capturada copiada. O aplicativo de destino pode normalizar terminadores.'
        }catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.ChangePrev.Add_Click({
        try{$section=$controls.Sections.SelectedItem;if($section){
            $index=if(Test-BcViewerPagedDiff $section){
                if($controls.Mode.SelectedIndex -eq 0){(Get-BcActiveDiffIndex $section).NextChanged($state.changeIndex,$true,[Threading.CancellationToken]::None)}
                else{Find-BcDeferredDiffMatch $Session ([int]$state.reviewRecordId) $section -Index $state.changeIndex -Change -Previous}
            }elseif($controls.Mode.SelectedIndex -eq 0){Get-BcProjectedDifference -Rows $section.rows -Index (Get-BcActiveDiffIndex $section) -OriginalIndex $state.changeIndex -Previous}else{Get-BcNextDifference -Rows $section.rows -Index $state.changeIndex -Previous}
            if($index -ge 0){Move-BcViewerToOriginal $index}
        }}catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.ChangeNext.Add_Click({
        try{$section=$controls.Sections.SelectedItem;if($section){
            $index=if(Test-BcViewerPagedDiff $section){
                if($controls.Mode.SelectedIndex -eq 0){(Get-BcActiveDiffIndex $section).NextChanged($state.changeIndex,$false,[Threading.CancellationToken]::None)}
                else{Find-BcDeferredDiffMatch $Session ([int]$state.reviewRecordId) $section -Index $state.changeIndex -Change}
            }elseif($controls.Mode.SelectedIndex -eq 0){Get-BcProjectedDifference -Rows $section.rows -Index (Get-BcActiveDiffIndex $section) -OriginalIndex $state.changeIndex}else{Get-BcNextDifference -Rows $section.rows -Index $state.changeIndex}
            if($index -ge 0){Move-BcViewerToOriginal $index}
        }}catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.Query.Add_TextChanged({Update-BcFilterInfo})
    $controls.Query.Add_KeyDown({param($sender,$e) if($e.Key -eq [Windows.Input.Key]::Enter){try{$state.offset=0;Update-BcViewerList;$e.Handled=$true}catch{$controls.Status.Text=$_.Exception.Message}}})
    $controls.IncompleteDiagnostics.Add_Click({
        try{
            $path=Show-BcIncompleteDiagnostics $Session $window -PresentationMetrics $presentationMetrics -AppliedFilter $state.appliedFilter
            if($path){
                $state.resettingFilters=$true
                try{
                    $controls.Category.SelectedIndex=0;$controls.ContentKind.SelectedIndex=0;$controls.PackageFilter.SelectedIndex=0;$controls.ReviewFilter.SelectedIndex=0;$controls.InvestigationFilter.SelectedIndex=0
                    $controls.SearchField.SelectedIndex=0;$controls.SearchMode.SelectedIndex=1;$controls.Query.Text=$path
                    $controls.CaseSensitive.IsChecked=$true;$controls.IncompleteOnly.IsChecked=$true;$controls.FolderMode.IsChecked=$false
                }finally{$state.resettingFilters=$false}
                $state.offset=0;Update-BcViewerList
                if($controls.Files.Items.Count -eq 1){$controls.Files.SelectedIndex=0}
            }
        }catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.IncompleteOnly.Add_Click({try{$state.offset=0;Update-BcViewerList}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.Apply.Add_Click({try{$state.offset=0;Update-BcViewerList}catch{$controls.Status.Text=$_.Exception.Message}})
    foreach($selector in @($controls.Category,$controls.ContentKind,$controls.PackageFilter,$controls.ReviewFilter,$controls.InvestigationFilter,$controls.SearchField,$controls.SearchMode)){
        $selector.Add_SelectionChanged({try{$state.offset=0;Update-BcViewerList}catch{$controls.Status.Text=$_.Exception.Message}})
    }
    $controls.CaseSensitive.Add_Click({try{$state.offset=0;Update-BcViewerList}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.ClearFilters.Add_Click({
        try{
            $state.resettingFilters=$true
            try{
                $controls.Category.SelectedIndex=0;$controls.ContentKind.SelectedIndex=0;$controls.PackageFilter.SelectedIndex=0;$controls.ReviewFilter.SelectedIndex=0;$controls.InvestigationFilter.SelectedIndex=0
                $controls.SearchField.SelectedIndex=0;$controls.SearchMode.SelectedIndex=0;$controls.Query.Clear()
                $controls.CaseSensitive.IsChecked=$false;$controls.IncompleteOnly.IsChecked=$false
            }finally{$state.resettingFilters=$false}
            $state.offset=0;Update-BcViewerList
        }catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.ExportList.Add_Click({
        if($state.exportListBusy){return}
        $wasEnabled=$controls.GlobalFilters.IsEnabled
        try{
            $filter=$state.appliedFilter.Clone()
            $scope=(Get-BcExportFilterSummary $filter $state.total)+' TXT: somente registros completos das condições Arquivos diferentes/Somente A/Somente B; demais itens não são incluídos.'
            $selection=if($EngineeringExportSelection){& $EngineeringExportSelection $scope}else{Show-BcDirectorySelection -Mode Export -ExportFormat TXT -ExportSummary $scope -RootA $Session.initial.rootA -RootB $Session.initial.rootB -Owner $window}
            if($null -eq $selection){return}
            $state.exportListBusy=$true;$controls.GlobalFilters.IsEnabled=$false
            $worker=Start-BcListExportWorker -Session $Session -Directory $selection.Directory -Filter $filter
            $owner=if($window.IsVisible){$window}else{$null}
            $result=Show-BcWorkerProgress -Worker $worker -Title 'Exportação TXT em execução' -InitialMessage 'Preparando lista filtrada...' -Owner $owner
            if($result.status -ceq 'ListExported'){$controls.Status.Text='TXT exportado: '+$result.path+' | Arquivos: '+$result.records}
            else{$controls.Status.Text='Exportação TXT não concluída: '+(Get-BcPresentationLabel $result.status)+' | '+$result.diagnostic}
        }catch{$controls.Status.Text='Falha na exportação TXT: '+$_.Exception.Message}
        finally{
            $state.exportListBusy=$false;$controls.GlobalFilters.IsEnabled=$wasEnabled
            Update-BcFilterInfo
            if($window.IsVisible){[void]$controls.Apply.Focus()}
        }
    })
    $controls.Previous.Add_Click({try{$state.offset=[Math]::Max(0,$state.offset-$state.limit);Update-BcViewerList -UseAppliedFilter}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.Next.Add_Click({try{if(($state.offset+$state.limit) -lt $state.total){$state.offset+=$state.limit;Update-BcViewerList -UseAppliedFilter}}catch{$controls.Status.Text=$_.Exception.Message}})
    function Assert-BcImageDimensions([int]$Width,[int]$Height){
        if($Width -lt 1 -or $Height -lt 1 -or $Width -gt 4096 -or $Height -gt 4096 -or ([long]$Width*$Height) -gt 16777216L){
            throw [ArgumentOutOfRangeException]::new('dimensions','Dimensões acima do limite seguro de prévia.')
        }
    }
    function Convert-BcWicImageFrame([byte[]]$Bytes){
        $stream=[IO.MemoryStream]::new($Bytes,$false)
        try{
            $opts=[Windows.Media.Imaging.BitmapCreateOptions]::IgnoreColorProfile
            $decoder=[Windows.Media.Imaging.BitmapDecoder]::Create($stream,$opts,[Windows.Media.Imaging.BitmapCacheOption]::OnDemand)
            if($decoder.Frames.Count -lt 1 -or $decoder.Frames.Count -gt 256){throw [ArgumentOutOfRangeException]::new('frames','Quantidade de quadros fora do limite de prévia.')}
            $frame=$decoder.Frames[0]
            Assert-BcImageDimensions $frame.PixelWidth $frame.PixelHeight
            # Preserve native pixel format (including indexed PNG palettes).
            $native=$frame.Format
            $stride=[int][Math]::Ceiling(([long]$frame.PixelWidth*$native.BitsPerPixel)/8.0)
            if($stride -lt 1 -or ([long]$stride*$frame.PixelHeight) -gt 134217728L){throw [ArgumentOutOfRangeException]::new('pixels','Formato de pixel fora do limite de prévia.')}
            $pixels=[byte[]]::new($stride*$frame.PixelHeight)
            $frame.CopyPixels($pixels,$stride,0)
            $image=[Windows.Media.Imaging.BitmapSource]::Create($frame.PixelWidth,$frame.PixelHeight,96,96,$native,$frame.Palette,$pixels,$stride)
            $image.Freeze();return $image
        }finally{$stream.Dispose()}
    }
    # Alternative local decoder for traditional rasters. No external
    # processes, codec installation, source writes or unverified bytes.
    function Convert-BcDrawingImageFrame([byte[]]$Bytes){
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
        $stream=[IO.MemoryStream]::new($Bytes,$false)
        $original=$null;$bitmap=$null;$graphics=$null;$locked=$null
        try{
            $original=[Drawing.Image]::FromStream($stream,$false,$false)
            Assert-BcImageDimensions $original.Width $original.Height
            foreach($dimension in $original.FrameDimensionsList){
                if($original.GetFrameCount([Drawing.Imaging.FrameDimension]::new($dimension)) -gt 256){throw [ArgumentOutOfRangeException]::new('frames','Quantidade de quadros fora do limite de prévia.')}
            }
            $format=[Drawing.Imaging.PixelFormat]::Format32bppArgb
            $bitmap=[Drawing.Bitmap]::new($original.Width,$original.Height,$format)
            $graphics=[Drawing.Graphics]::FromImage($bitmap)
            $graphics.CompositingMode=[Drawing.Drawing2D.CompositingMode]::SourceCopy
            $graphics.DrawImage($original,0,0,$original.Width,$original.Height)
            $graphics.Dispose();$graphics=$null
            $rect=[Drawing.Rectangle]::new(0,0,$bitmap.Width,$bitmap.Height)
            $locked=$bitmap.LockBits($rect,[Drawing.Imaging.ImageLockMode]::ReadOnly,$format)
            $stride=4*$bitmap.Width;$pixels=[byte[]]::new($stride*$bitmap.Height)
            if([Math]::Abs([long]$locked.Stride) -lt $stride){throw 'Passo de pixel inválido.'}
            for($y=0;$y -lt $bitmap.Height;$y++){
                $row=[IntPtr]::Add($locked.Scan0,$y*$locked.Stride)
                [Runtime.InteropServices.Marshal]::Copy($row,$pixels,$y*$stride,$stride)
            }
            $image=[Windows.Media.Imaging.BitmapSource]::Create($bitmap.Width,$bitmap.Height,96,96,[Windows.Media.PixelFormats]::Bgra32,$null,$pixels,$stride)
            $image.Freeze();return $image
        }finally{
            if($locked -and $bitmap){$bitmap.UnlockBits($locked)}
            if($graphics){$graphics.Dispose()}
            if($bitmap){$bitmap.Dispose()}
            if($original){$original.Dispose()}
            $stream.Dispose()
        }
    }
    function Get-BcImageDecodeFailure($ErrorRecord){
        $cause=$ErrorRecord.Exception
        while($cause.InnerException){$cause=$cause.InnerException}
        [pscustomobject]@{message=$cause.Message;code=('0x{0:X8}' -f $cause.HResult);policy=($cause -is [ArgumentOutOfRangeException] -or $cause -is [OutOfMemoryException])}
    }
    function Get-BcLocalImageFrame($Source,[string]$Side){
        $bytes=Get-BcVerifiedLocalImageBytes $Session $Source $Side
        $format=[CentralBC.Comparator.RasterPreview]::DetectFormat($bytes)
        if($format -ceq 'SVG'){
            $svg=Convert-BcSafeSvgPreview $bytes
            return [pscustomobject]@{frame=$svg.frame;format='SVG';decoder='WPF vetorial';width=$svg.width;height=$svg.height}
        }
        if($format -cin @('Unknown','GZip')){throw ('Formato binário não reconhecido ou não renderizável como raster: '+$format)}
        try{
            $image=Convert-BcWicImageFrame $bytes
            return [pscustomobject]@{frame=$image;format=$format;decoder='WIC';width=$image.PixelWidth;height=$image.PixelHeight}
        }catch{
            $first=Get-BcImageDecodeFailure $_
            if($first.policy){throw}
            if($format -cin @('PNG','JPEG','GIF','BMP','TIFF','ICO')){
                try{
                    $image=Convert-BcDrawingImageFrame $bytes
                    return [pscustomobject]@{frame=$image;format=$format;decoder='GDI+';width=$image.PixelWidth;height=$image.PixelHeight}
                }catch{
                    $second=Get-BcImageDecodeFailure $_
                    throw ('Falha de decodificação '+$format+' | WIC '+$first.code+' ('+$first.message+') | GDI+ '+$second.code+' ('+$second.message+')')
                }
            }
            throw ('Formato '+$format+' reconhecido, mas não decodificado pelo WIC deste Windows. Codec ausente ou conteúdo inválido. '+$first.code+' ('+$first.message+')')
        }
    }
    function Format-BcImageByteSize([long]$Bytes){
        # Decimal units: the exact byte count remains available in the tooltip.
        if($Bytes -ge 1000000000L){return ('{0:N2} GB' -f ($Bytes/1000000000.0))}
        if($Bytes -ge 1000000L){return ('{0:N2} MB' -f ($Bytes/1000000.0))}
        if($Bytes -ge 1000L){return ('{0:N2} KB' -f ($Bytes/1000.0))}
        return ('{0:N0} bytes' -f $Bytes)
    }
    function Reset-BcImageSide([string]$Side){
        $controls[('Image'+$Side)].Source=$null
        $controls[('ImageLabel'+$Side)].Text='REPOSITÓRIO '+$Side
        $props=$controls[('ImageProperties'+$Side)]
        $props.Text='';$props.ToolTip=$null
        $warning=$controls[('ImageWarning'+$Side)]
        $warning.Text='';$warning.Visibility='Collapsed'
    }
    function Set-BcImageWarning([string]$Side,[string]$Message){
        $warning=$controls[('ImageWarning'+$Side)]
        $warning.Text=$Message
        $warning.Visibility=if($Message){'Visible'}else{'Collapsed'}
    }
    function Set-BcImageProperties([string]$Side,$Source,$Decoded){
        $extension=[IO.Path]::GetExtension([string]$Source.path)
        $props=$controls[('ImageProperties'+$Side)]
        $lines=[Collections.Generic.List[string]]::new()
        $details=[Collections.Generic.List[string]]::new()
        $lines.Add(('Extensão: {0} | Tamanho: {1}' -f $extension,(Format-BcImageByteSize ([long]$Source.size))))
        $details.Add(('Caminho relativo: {0}' -f $Source.path))
        $details.Add(('Tamanho exato: {0:N0} bytes' -f [long]$Source.size))
        $details.Add(('SHA-256: {0}' -f $Source.sha256))
        if($Decoded){
            $dimensions=('{0:0.###} × {1:0.###} px' -f $Decoded.width,$Decoded.height)
            $lines.Add(('Formato real: {0} | Dimensões: {1}' -f $Decoded.format,$dimensions))

            $details.Add(('Decodificador: {0}' -f $Decoded.decoder))
            $allowed=switch -CaseSensitive ($Decoded.format){
                'SVG' {@('.svg')}
                'PNG' {@('.png','.apng')}
                'JPEG' {@('.jpg','.jpeg','.jpe','.jfif')}
                'GIF' {@('.gif')}
                'BMP' {@('.bmp')}
                'TIFF' {@('.tif','.tiff')}
                'ICO' {@('.ico')}
                'WebP' {@('.webp')}
                'AVIF' {@('.avif')}
                'HEIF' {@('.heic','.heif')}
                'JPEG XL' {@('.jxl')}
                default {@()}
            }
            if($allowed.Count -and $extension -notin $allowed){
                Set-BcImageWarning $Side ('Extensão incompatível: '+$extension+' contém '+$Decoded.format+'.')
            }
        }
        $props.Text=(@($lines.ToArray()) + $details.ToArray()) -join [Environment]::NewLine
        $props.ToolTip=($details -join [Environment]::NewLine)
    }
    $controls.ImageSource.Add_SelectionChanged({
        foreach($side in @('A','B')){Reset-BcImageSide $side}
        $controls.ImageNotice.Text=''
        $section=$controls.ImageSource.SelectedItem
        if($null -eq $section){return}
        foreach($side in @('A','B')){
            $other=if($side -ceq 'A'){'B'}else{'A'}
            $stateLabel=if($section.condition -ceq ('Only'+$other)){'arquivo inexistente'}else{'prévia não capturada neste lado'}
            $controls[('ImageLabel'+$side)].Text='REPOSITÓRIO '+$side+' — '+$stateLabel
        }
        if($section.localSources){
            foreach($side in @('A','B')){
                $label=$controls[('ImageLabel'+$side)]
                $source=$section.localSources[$side]
                if($null -eq $source){continue}
                if($section.observationStatus -ceq 'Inconclusive'){
                    $label.Text='REPOSITÓRIO '+$side+' — observação inconclusiva'
                    Set-BcImageWarning $side $section.diagnostic
                    continue
                }
                Set-BcImageProperties $side $source $null
                if($null -ne $source.size -and $source.size -eq 0){
                    $label.Text='REPOSITÓRIO '+$side+' — arquivo vazio (0 bytes)'
                    continue
                }
                try{
                    $decoded=Get-BcLocalImageFrame $source $side
                    $controls[('Image'+$side)].Source=$decoded.frame
                    $label.Text=('REPOSITÓRIO {0} — {1} | {2}' -f $side,$decoded.format,$decoded.decoder)
                    Set-BcImageProperties $side $source $decoded
                }catch{
                    $label.Text='REPOSITÓRIO '+$side+' — prévia indisponível'
                    Set-BcImageWarning $side $_.Exception.Message
                }
            }
            $controls.ImageNotice.Text='A prévia local exige verificação do tamanho e do SHA-256.'
            return
        }
        $image=$section.preview
        try{
            $bytes=[CentralBC.Comparator.RasterPreview]::Open($image.base64,$section.sha256,[int]$image.maxBytes,[Threading.CancellationToken]::None)
            $frame=Convert-BcWicImageFrame $bytes
            if($frame.PixelWidth -ne $image.width -or $frame.PixelHeight -ne $image.height){throw 'Dimensões da prévia não conferem.'}
            $controls[('Image'+$image.side)].Source=$frame
            $controls[('ImageLabel'+$image.side)].Text='REPOSITÓRIO '+$image.side+' — imagem capturada'
            Set-BcImageProperties $image.side ([pscustomobject]@{path=$section.label;size=$bytes.Length;sha256=$section.sha256}) ([pscustomobject]@{format='PNG';width=$image.width;height=$image.height;decoder='WIC'})
            $controls.ImageNotice.Text='Prévia PNG capturada na comparação.'
        }catch{
            $controls[('ImageLabel'+$image.side)].Text='REPOSITÓRIO '+$image.side+' — prévia indisponível'
            Set-BcImageWarning $image.side $_.Exception.Message
            $controls.ImageNotice.Text='Evidência binária preservada.'
        }
    })
    function Update-BcRawPage {
        if($state.rawUpdating -or $state.reviewRecordId -lt 1){return}
        $state.rawUpdating=$true
        try{
            $id=[int]$state.reviewRecordId
            if($null -eq $controls.RawSource.SelectedItem){
                $sources=[Collections.Generic.List[object]]::new()
                $sources.Add([pscustomobject]@{label='JSON integral';key=''})
                foreach($key in $Session.store.DeferredHistoryLiteralKeys($id)){$sources.Add([pscustomobject]@{label=$key;key=$key})}
                $controls.RawSource.ItemsSource=$sources.ToArray();$controls.RawSource.SelectedIndex=0
            }
            $key=[string]$controls.RawSource.SelectedItem.key
            $bytes=if($key){$Session.store.SegmentLogicalBytes($id,$key)}else{$Session.store.RecordLogicalBytes($id)}
            if(-not $key -and $bytes -le 4MB){
                $controls.Raw.Text=$Session.store.Read($id)
                $state.rawPageIndex=0;$state.rawPageCount=1
                $controls.RawInfo.Text=('JSON integral autenticado: {0:N0} bytes.' -f $bytes)
            }else{
                $page=$Session.store.ReadEvidenceTextPage($id,$key,[int]$state.rawPageIndex,[Threading.CancellationToken]::None)
                $controls.Raw.Text=$page.Text
                $state.rawPageCount=$page.PageCount
                $controls.RawInfo.Text=('JSON original em páginas autenticadas. Página {0:N0}/{1:N0} | bytes {2:N0}–{3:N0} de {4:N0}. Fragmentos consecutivos formam a evidência integral; não são documentos JSON isolados.' -f ($page.PageIndex+1),$page.PageCount,($page.StartByte+1),$page.EndByte,$page.TotalBytes)
            }
            $controls.RawPage.Text=[string]($state.rawPageIndex+1)
            $controls.RawPrev.IsEnabled=$state.rawPageIndex -gt 0
            $controls.RawNext.IsEnabled=$state.rawPageIndex+1 -lt $state.rawPageCount
            $controls.RawGo.IsEnabled=$state.rawPageCount -gt 1
            $state.rawLoaded=$true
        }catch{
            $state.rawLoaded=$false
            $controls.Raw.Text='Falha na leitura autenticada do JSON: '+$_.Exception.Message
            $controls.RawInfo.Text='Consulta não concluída; não interpretar como evidência vazia.'
            $controls.RawPrev.IsEnabled=$false;$controls.RawNext.IsEnabled=$false;$controls.RawGo.IsEnabled=$false
            $controls.Status.Text=$controls.Raw.Text
            throw
        }finally{$state.rawUpdating=$false}
    }
    $controls.RawSource.Add_SelectionChanged({
        if($state.loadingRecord -or $state.rawUpdating){return}
        $state.rawPageIndex=0;try{Update-BcRawPage}catch{}
    })
    $controls.RawPrev.Add_Click({if($state.rawPageIndex -gt 0){$state.rawPageIndex--;try{Update-BcRawPage}catch{}}})
    $controls.RawNext.Add_Click({if($state.rawPageIndex+1 -lt $state.rawPageCount){$state.rawPageIndex++;try{Update-BcRawPage}catch{}}})
    $controls.RawGo.Add_Click({
        [int]$number=0
        if([int]::TryParse($controls.RawPage.Text,[ref]$number) -and $number -ge 1 -and $number -le $state.rawPageCount){
            $state.rawPageIndex=$number-1;try{Update-BcRawPage}catch{}
        }else{$controls.RawInfo.Text='Informe uma página entre 1 e '+$state.rawPageCount+'.'}
    })
    function Update-BcDeferredEvidence {
        if($state.loadingRecord){return}
        $tab=$controls.EvidenceTabs.SelectedItem
        $clock=[Diagnostics.Stopwatch]::StartNew()
        if($tab -eq $controls.RawTab -and -not $state.rawLoaded -and $state.reviewRecordId -gt 0){
            Update-BcRawPage
            $presentationMetrics.rawTabReads++;$presentationMetrics.rawTabTotalMs+=$clock.Elapsed.TotalMilliseconds
        }
        elseif($null -eq $state.selectedView){return}
        elseif($tab -eq $controls.ConfirmedMatchesTab -and $null -eq $controls.ConfirmedMatches.ItemsSource){
            Update-BcConfirmedMatchesPage
            $controls.ConfirmedMatchesNotice.Text='Campos de registros confirmados (50 registros por lado por página; comentários: até 256 ocorrências por membro na primeira página). O realce de correspondência identifica valores positivos; exclusões não são ocorrências textuais. Para versão específica, esta aba mantém a evidência destacada mesmo sem diff ou quando a tag atravessa páginas. Borda vermelha identifica divergência simultânea. O realce literal no diff não comprova a combinação de critérios no mesmo registro. O histórico integral e seus índices permanecem na evidência JSON.'
        }
        elseif($tab -eq $controls.StructureTab -and -not $state.structureLoaded){$controls.Structure.Text=Format-BcXmlEvidence $state.selectedView.detail -Session $Session -Id ([int]$state.reviewRecordId);$state.structureLoaded=$true;$presentationMetrics.xmlTabLoads++;$presentationMetrics.xmlTabTotalMs+=$clock.Elapsed.TotalMilliseconds}
        elseif($tab -eq $controls.UuidTab -and -not $state.uuidLoaded){Update-BcUuidPage;$state.uuidLoaded=$true;$presentationMetrics.uuidTabLoads++;$presentationMetrics.uuidTabTotalMs+=$clock.Elapsed.TotalMilliseconds}
    }
    $controls.EvidenceTabs.Add_SelectionChanged({param($sender,$e)
        if($e.OriginalSource -ne $controls.EvidenceTabs){return}
        if($controls.EvidenceTabs.SelectedItem -is [Windows.Controls.TabItem]){$controls.EvidenceTabs.SelectedItem.BringIntoView()}
        $controls.EvidenceFontPanel.Visibility=if($controls.EvidenceTabs.SelectedItem -eq $controls.ImageTab){'Collapsed'}else{'Visible'}
        $controls.DiffToolbar.Visibility=if($controls.EvidenceTabs.SelectedItem -eq $controls.DiffTab){'Visible'}else{'Collapsed'}
        try{Update-BcDeferredEvidence}catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.Files.Add_SelectionChanged({
        if($state.loadingRecord){return}
        $selectionClock=[Diagnostics.Stopwatch]::StartNew()
        $state.loadingRecord=$true;$phase='Reset'
        $row=$controls.Files.SelectedItem
        if($null -ne $row){$presentationMetrics.selectionAttempts++}
        try{
            if($state.loadedDiffSection){$state.loadedDiffSection.rows=$null}
            $state.matchesOffset=0;$controls.ConfirmedMatches.ItemsSource=$null;$controls.ConfirmedMatchesTab.Visibility='Collapsed';$controls.ConfirmedMatchesNotice.Text=''
            $state.selectedView=$null;$state.loadedDiffSection=$null;$state.rawLoaded=$false;$state.rawPageIndex=0;$state.rawPageCount=0;$controls.RawSource.ItemsSource=$null;$controls.RawInfo.Text='';$controls.RawPage.Text='';$controls.RawPrev.IsEnabled=$false;$controls.RawNext.IsEnabled=$false;$controls.RawGo.IsEnabled=$false;$state.structureLoaded=$false;$state.uuidLoaded=$false
            $state.changeIndex=-1;$state.contextIndex=$null;$state.splitFolded=$null;$state.splitFull=$null
            $row=$controls.Files.SelectedItem
            $state.reviewRecordId=if($null -ne $row){[int]$row.Id}else{0}
            $state.reviewableCount=0;$state.memberPendingCount=0;$state.memberWithoutText=0
            $controls.WorkbookSource.ItemsSource=$null;$controls.WorkbookQuery.Clear();$state.workbookQuery='';$state.workbookSearchMode='Auto';$controls.WorkbookSearchMode.SelectedValue='Auto';$controls.WorkbookCondition.SelectedIndex=0;$controls.WorkbookTab.Visibility='Collapsed';$state.package=$null;$state.uuidOffset=0;$controls.UuidTab.Visibility='Collapsed';Update-BcUuidPage
            $controls.ImageSource.ItemsSource=$null;foreach($side in @('A','B')){Reset-BcImageSide $side};$controls.ImageTab.Visibility='Collapsed';$controls.ImageNotice.Text=''
            $state.diffOffset=0;$state.noTextDiffMessage='Selecione um arquivo para consultar a evidência.';$controls.Sections.ItemsSource=$null;$controls.Raw.Text='';$controls.Selected.Text='';$controls.Overview.Text='';$state.memberEntries=@();$state.memberParent='';$state.memberContainer=$null;$state.memberHistory.Clear();$controls.MemberQuery.Clear();$controls.MemberCondition.SelectedIndex=0;Apply-BcMemberFilter;$controls.MembersTab.Visibility='Collapsed';$controls.StructureTab.Visibility='Collapsed';$controls.Structure.Text=''
            if($null -ne $row){
                $controls.Selected.Text=$row.Path
                $controls.Overview.Text=('Carregando evidência autenticada: '+$row.Path)
                $controls.NoDiff.Text='Carregando evidência do arquivo selecionado...';$controls.NoDiff.Visibility='Visible'
                $controls.Split.ItemsSource=$null;$controls.Unified.ItemsSource=$null
                $controls.DiffInfo.Text='Carregando...';$controls.Status.Text='Carregando detalhes e índices de evidência...'
                $controls.EvidenceTabs.SelectedItem=$controls.OverviewTab
                $controls.Files.IsEnabled=$false
                $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::Render)
                $phase='DetailProjection'
                $presentationMetrics.lastSelectionRecordLogicalBytes=$Session.store.RecordLogicalBytes([int]$row.Id)
                $presentationMetrics.lastSelectionProjectedBytes=$Session.store.DetailProjectionLogicalBytes([int]$row.Id,$true)
                $presentationMetrics.largestProjectedBytes=[Math]::Max($presentationMetrics.largestProjectedBytes,$presentationMetrics.lastSelectionProjectedBytes)
                $view=Get-BcPresentationDetail $Session $row.Id -OmitRawJson -LazySupplementary
                $phase='DetailBinding'
                $state.selectedView=$view;$controls.Selected.Text=$row.Path
                $controls.Overview.Text=$view.overview.summary
                if($view.detail.package.scanInvestigationDecision -ceq 'Match' -or $view.detail.package.scanVersion){$controls.ConfirmedMatchesTab.Visibility='Visible'}
                $images=@(Get-BcViewerImageSections $view)
                $controls.ImageSource.ItemsSource=$images
                if($images.Count){
                    $controls.ImageTab.Visibility='Visible';$controls.ImageSource.SelectedIndex=0
                }
                $state.noTextDiffMessage=$view.noTextDiffMessage
                $books=@(Get-BcWorkbookSections $view.detail)
                if($books.Count){$controls.WorkbookTab.Visibility='Visible';$controls.WorkbookSource.ItemsSource=$books;$controls.WorkbookSource.SelectedIndex=0}
                $state.package=$view.detail.package
                if($state.package.definitionA.inventory -or $state.package.definitionB.inventory){$controls.UuidTab.Visibility='Visible'}
                if($null -ne $view.detail.xmlStructure -or $null -ne $view.detail.package.xmlStructure -or $null -ne $view.detail.package.definitionA.inventory -or $null -ne $view.detail.package.definitionB.inventory){$controls.StructureTab.Visibility='Visible'}
                $state.memberEntries=@($view.overview.entries);Apply-BcMemberFilter
                if($null -ne $view.detail.package){$controls.MembersTab.Visibility='Visible'}
                Initialize-BcReviewSections $view
                $firstWithRows=-1
                for($i=0;$i -lt $view.diffSections.Count;$i++){
                    if($view.diffSections[$i].lazyKey -and $view.diffSections[$i].rowCount -gt 0){$firstWithRows=$i;break}
                    foreach($line in $view.diffSections[$i].rows){if($null -ne $line){$firstWithRows=$i;break}}
                    if($firstWithRows -ge 0){break}
                }
                # Prefer a section with positive evidence over an unrelated diff.
                for($i=0;$i -lt $view.diffSections.Count;$i++){
                    $candidate=$view.diffSections[$i]
                    if((Test-BcSectionHasPositiveInvestigation $candidate $state.package $Session.initial.scanScope.effective) -and ($candidate.rowCount -gt 0 -or $candidate.rows.Count -gt 0)){$firstWithRows=$i;break}
                }
                if($firstWithRows -ge 0){
                    $controls.Sections.SelectedIndex=$firstWithRows
                    if($view.detail.file.TextPolicy -ceq 'DetectedSvgContent' -and $controls.ImageTab.Visibility -eq 'Visible'){$controls.EvidenceTabs.SelectedItem=$controls.ImageTab}
                    elseif($view.detail.package.scanHistory.decision -ceq 'Match' -and $view.diffSections[$firstWithRows].memberPath -cne 'Editor/History.log' -and $controls.ConfirmedMatchesTab.Visibility -eq 'Visible'){$controls.EvidenceTabs.SelectedItem=$controls.ConfirmedMatchesTab}
                    else{$controls.EvidenceTabs.SelectedIndex=0}
                }
                elseif($controls.ConfirmedMatchesTab.Visibility -eq 'Visible' -and ($view.detail.package.scanInvestigationDecision -ceq 'Match' -or $view.detail.package.scanVersion.change -ceq 'Changed')){$controls.EvidenceTabs.SelectedItem=$controls.ConfirmedMatchesTab}
                elseif($books.Count){$controls.EvidenceTabs.SelectedItem=$controls.WorkbookTab}
                elseif($controls.ImageTab.Visibility -eq 'Visible'){$controls.EvidenceTabs.SelectedItem=$controls.ImageTab}
                else{$controls.EvidenceTabs.SelectedItem=$controls.OverviewTab}
            }
            $phase='DiffPage'
            $state.loadingRecord=$false
            if($null -ne $row -and $controls.Sections.SelectedItem){
                $controls.DiffInfo.Text='Carregando página de diferenças...'
                $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::Render)
            }
            Update-BcViewerDiff;Update-BcReviewNotice
            $phase='SupplementaryTab';Update-BcDeferredEvidence
            if($null -ne $row){$controls.Status.Text='Evidência do arquivo selecionado carregada.'}
            if($null -ne $state.selectedView){
                $ms=$selectionClock.Elapsed.TotalMilliseconds;$phases=$state.selectedView.timings
                $presentationMetrics.selections++;$presentationMetrics.selectionTotalMs+=$ms;$presentationMetrics.selectionMaxMs=[Math]::Max($presentationMetrics.selectionMaxMs,$ms)
                $presentationMetrics.storeReadMs+=$phases.storeReadMs;$presentationMetrics.jsonParseMs+=$phases.jsonParseMs;$presentationMetrics.projectionMs+=$phases.projectionMs
                $presentationMetrics.remainingUiMs+=[Math]::Max(0,$ms-$phases.storeReadMs-$phases.jsonParseMs-$phases.projectionMs)
                $presentationMetrics.largestRawUtf16Chars=[Math]::Max($presentationMetrics.largestRawUtf16Chars,$phases.rawUtf16Chars)
            }
        }catch{
            $presentationMetrics.selectionFailures++
            $presentationMetrics.lastSelectionFailurePhase=$phase
            $cause=$_.Exception;while($cause.InnerException){$cause=$cause.InnerException}
            $presentationMetrics.lastSelectionFailureType=$cause.GetType().Name
            $message=('Falha na consulta da evidência ({0}): {1}' -f $phase,$cause.Message)
            $controls.Status.Text=$message
            if($null -ne $row){$controls.Selected.Text=$row.Path}
            if($null -eq $state.selectedView){
                $controls.Overview.Text=$message+"`r`n"+'A classificação na lista não confirma que a evidência foi carregada. Não interpretar esta falha como igualdade.'
                $controls.EvidenceTabs.SelectedItem=$controls.OverviewTab
                $controls.NoDiff.Text=$message;$controls.NoDiff.Visibility='Visible'
                $controls.DiffInfo.Text='Consulta de detalhes não concluída; Evidência JSON disponível independentemente.'
                $controls.Raw.Text='Selecione esta aba para consultar o JSON original em páginas autenticadas.'
                $controls.Split.ItemsSource=$null;$controls.Unified.ItemsSource=$null
                $controls.MarkReviewed.IsEnabled=$false
            }
        }
        finally{$state.loadingRecord=$false;$controls.Files.IsEnabled=$true}
    })
    $controls.MemberPreviousItem.Add_Click({if($controls.Members.SelectedIndex -gt 0){$controls.Members.SelectedIndex--; $controls.Members.ScrollIntoView($controls.Members.SelectedItem)}})
    $controls.MemberNextItem.Add_Click({if($controls.Members.SelectedIndex+1 -lt $controls.Members.Items.Count){$controls.Members.SelectedIndex++; $controls.Members.ScrollIntoView($controls.Members.SelectedItem)}})
    $controls.Members.Add_SelectionChanged({
        try{
            $controls.MemberPreviousItem.IsEnabled=$controls.Members.SelectedIndex -gt 0
            $controls.MemberNextItem.IsEnabled=$controls.Members.SelectedIndex+1 -lt $controls.Members.Items.Count
            $entry=$controls.Members.SelectedItem
            Reset-BcMemberSelection
            if($null -ne $entry){
                $controls.MemberContext.Text=$controls.Selected.Text+' > '+$entry.path+' | '+$entry.conditionLabel
                $controls.MemberBackPackage.IsEnabled=$true
                if($entry.nestedPackage.entries.Count -gt 0){$controls.MemberOpenPackage.Visibility='Visible'}
                $book=@($controls.WorkbookSource.Items|Where-Object {$_.memberPath -and $_.memberPath -ceq $entry.path}|Select-Object -First 1)
                if($book.Count){$controls.MemberOpenWorkbook.Tag=$book[0];$controls.MemberOpenWorkbook.IsEnabled=$true}
                $image=@($controls.ImageSource.Items|Where-Object {$_.memberPath -and $_.memberPath -ceq $entry.path}|Select-Object -First 1)
                if($image.Count){$controls.MemberOpenImage.Tag=$image[0];$controls.MemberOpenImage.IsEnabled=$true}
                $controls.MemberEvidence.Text=Format-BcEntryEvidence $entry -Session $Session -Id ([int]$state.reviewRecordId) -ScanHistory $state.package.scanHistory
                $match=@($controls.Sections.Items|Where-Object {$_.memberPath -and $_.memberPath -ceq $entry.path -and ($_.rowCount -gt 0 -or $_.rows.Count -gt 0)}|Select-Object -First 1)
                if($match.Count){$controls.MemberOpenDiff.Tag=$match[0];$controls.MemberOpenDiff.IsEnabled=$true}
            }
        }catch{$controls.Status.Text=$_.Exception.Message}
    })
    function Set-BcMemberLocation($Location){
        $state.restoringMemberPage=$true
        try{
            $state.memberParent=$Location.parent
            $state.memberContainer=$Location.container
            $state.memberOffset=$Location.offset
            $state.memberQuery=$Location.query
            $state.memberCondition=$Location.condition
            $controls.MemberQuery.Text=$Location.editedQuery
            $controls.MemberCondition.SelectedValue=$Location.condition
        }finally{$state.restoringMemberPage=$false}
        Update-BcMemberPage
        if($Location.selectedPath){
            foreach($row in $controls.Members.Items){
                if($row.path -ceq $Location.selectedPath){
                    $controls.Members.SelectedItem=$row
                    $controls.Members.ScrollIntoView($row)
                    break
                }
            }
        }
    }
    $controls.MemberOpenPackage.Add_Click({
        $entry=$controls.Members.SelectedItem
        if($null -eq $entry -or $entry.nestedPackage.entries.Count -lt 1){return}
        $state.memberHistory.Push(@{container=$state.memberContainer;parent=$state.memberParent;offset=$state.memberOffset;query=$state.memberQuery;condition=$state.memberCondition;editedQuery=$controls.MemberQuery.Text;selectedPath=$entry.path})
        Set-BcMemberLocation @{container=$entry;parent=$entry.path;offset=0;query='';condition='';editedQuery=''}
        [void]$controls.Members.Focus()
    })
    $controls.MemberBackPackage.Add_Click({
        if($state.memberHistory.Count){
            Set-BcMemberLocation ($state.memberHistory.Pop())
        }else{
            $controls.Members.SelectedIndex=-1
            Reset-BcMemberSelection
        }
        [void]$controls.Members.Focus()
    })
    $controls.MemberOpenWorkbook.Add_Click({
        if($controls.MemberOpenWorkbook.IsEnabled -and $controls.WorkbookSource.Items.Contains($controls.MemberOpenWorkbook.Tag)){
            $controls.WorkbookSource.SelectedItem=$controls.MemberOpenWorkbook.Tag
            $controls.EvidenceTabs.SelectedItem=$controls.WorkbookTab
        }
    })
    $controls.MemberOpenImage.Add_Click({
        if($controls.MemberOpenImage.IsEnabled -and $controls.ImageSource.Items.Contains($controls.MemberOpenImage.Tag)){
            $controls.ImageSource.SelectedItem=$controls.MemberOpenImage.Tag
            $controls.EvidenceTabs.SelectedItem=$controls.ImageTab
        }
    })
    $controls.MemberOpenDiff.Add_Click({
        if($controls.MemberOpenDiff.IsEnabled -and $controls.Sections.Items.Contains($controls.MemberOpenDiff.Tag)){
            $controls.Sections.SelectedItem=$controls.MemberOpenDiff.Tag
            $controls.EvidenceTabs.SelectedItem=$controls.DiffTab
        }
    })
    $controls.Sections.Add_SelectionChanged({if($state.reviewRefresh -or $state.loadingRecord){return};try{$state.diffOffset=0;$state.changeIndex=-1;$state.contextIndex=$null;$state.splitFolded=$null;$state.splitFull=$null;Update-BcViewerDiff;Update-BcReviewNotice}catch{$controls.Status.Text=$_.Exception.Message}})
    function Update-BcConfirmedMatchesPage {
        if($null -eq $state.selectedView){return}
        $controls.ConfirmedMatches.ItemsSource=@(Get-BcConfirmedMatchRows $state.selectedView $Session -SkipPerSide $state.matchesOffset)
        $total=0
        foreach($side in $state.selectedView.detail.package.scanHistory.sides){$total=[Math]::Max($total,@($side.matchedIndexes).Count)}
        $controls.MatchesPrev.IsEnabled=$state.matchesOffset -gt 0
        $controls.MatchesNext.IsEnabled=($state.matchesOffset+50) -lt $total
        $controls.MatchesPage.Text=('Histórico: página {0} de {1}' -f (1+[int]($state.matchesOffset/50)),[Math]::Max(1,[Math]::Ceiling($total/50.0)))
    }
    $controls.MatchesPrev.Add_Click({$state.matchesOffset=[Math]::Max(0,$state.matchesOffset-50);Update-BcConfirmedMatchesPage})
    $controls.MatchesNext.Add_Click({$state.matchesOffset+=50;Update-BcConfirmedMatchesPage})
    $controls.FilterHighlights.Add_Click({try{$state.diffOffset=0;$state.changeIndex=-1;Update-BcViewerDiff}catch{$controls.Status.Text=$_.Exception.Message}})
    if($Session.initial.scanScope.effective.VersionMode -ceq 'Specific' -or 'Only' -cin @($Session.initial.scanScope.effective.CommentOperator,$Session.initial.scanScope.effective.HistoryTextOperator,$Session.initial.scanScope.effective.UserOperator,$Session.initial.scanScope.effective.AttributeOperator,$Session.initial.scanScope.effective.PeriodOperator)){$controls.FilterHighlights.Visibility='Visible'}
    $controls.DiffPrev.Add_Click({try{$state.diffOffset=[Math]::Max(0,$state.diffOffset-$state.limit);Update-BcViewerDiff}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.DiffNext.Add_Click({try{if(($state.diffOffset+$state.limit) -lt $state.diffTotal){$state.diffOffset+=$state.limit;Update-BcViewerDiff}}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.Mode.Add_SelectionChanged({
        if($controls.Mode.SelectedIndex -eq 1){$controls.Split.Visibility='Collapsed';$controls.Unified.Visibility='Visible'}
        else{$controls.Split.Visibility='Visible';$controls.Unified.Visibility='Collapsed'}
        if($state.switchingDiffMode -or $state.loadingRecord){return}
        try{if($state.changeIndex -ge 0){Move-BcViewerToOriginal $state.changeIndex}else{$state.diffOffset=0;Update-BcViewerDiff};Update-BcReviewNotice}catch{$controls.Status.Text=$_.Exception.Message}
    })
    $rootNode=New-BcTreeFolder '' 'Raiz'
    [void]$controls.Folders.Items.Add($rootNode)
    $rootNode.IsExpanded=$true
    Update-BcViewerList
    if($null -ne $EngineeringInteractionTest){
        try{& $EngineeringInteractionTest $window $controls $state}
        finally{$window.Close()}
    }else{[void]$window.ShowDialog()}
}


# Local read-only modal. Cause selection filters the modal's paths; main navigation remains explicit.
function Show-BcIncompleteDiagnostics {
    param($Session,$Owner,[scriptblock]$EngineeringInteractionTest,$PresentationMetrics,[hashtable]$AppliedFilter)
    $summary=Get-BcIncompleteSummary $Session
    $diagnosticXaml=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Central BC - Diagnóstico de incompletudes" Width="1100" Height="680" MinWidth="780" MinHeight="480" WindowStartupLocation="CenterOwner" Background="{DynamicResource BcWindow}" Foreground="{DynamicResource BcText}" FontFamily="Segoe UI" FontSize="13">
 <Window.Resources>
  <!-- BcSharedStyles -->
 </Window.Resources>
 <Grid Margin="8">
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="2*"/><RowDefinition Height="Auto"/><RowDefinition Height="2*"/><RowDefinition Height="2*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <StackPanel Margin="0,0,0,8"><TextBlock FontSize="20" FontWeight="SemiBold" Text="Diagnóstico de incompletudes"/><TextBlock Name="Totals" Margin="0,4" TextWrapping="Wrap"/><TextBlock Foreground="{DynamicResource BcSecondary}" TextWrapping="Wrap" Text="Causas reconhecidas no diagnóstico original; um arquivo pode ter mais de uma causa. Valores em unidades do parâmetro (bytes, linhas, nós etc.); — = indisponível. Sugestões não são aplicadas automaticamente."/></StackPanel>
  <DataGrid Name="Causes" AutomationProperties.Name="Causas de incompletude" SelectionMode="Single" Grid.Row="1">
   <DataGrid.Columns><DataGridTextColumn Header="Causa" Binding="{Binding Label}" Width="2*"/><DataGridTextColumn Header="Arquivos" Binding="{Binding Files}" Width="70"/><DataGridTextColumn Header="Parâmetro" Binding="{Binding Parameter}" Width="155"/><DataGridTextColumn Header="Efetivo" Binding="{Binding Effective}" Width="100"/><DataGridTextColumn Header="Observado (máx.)" Binding="{Binding Observed}" Width="125"/><DataGridTextColumn Header="Ajuste sugerido" Binding="{Binding Suggested}" Width="2*"/><DataGridTextColumn Header="Configurável" Binding="{Binding Configurable}" Width="145"/></DataGrid.Columns>
  </DataGrid>
  <DockPanel Grid.Row="2" Margin="0,10,0,4"><TextBlock Name="Affected" FontWeight="SemiBold" VerticalAlignment="Center"/></DockPanel>
  <DataGrid Name="Paths" AutomationProperties.Name="Arquivos afetados" SelectionMode="Single" Grid.Row="3">
   <DataGrid.Columns><DataGridTextColumn Header="Caminho relativo" Binding="{Binding Path}" Width="*"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding Path}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Tipo" Binding="{Binding ContentKind}" Width="150"/><DataGridTextColumn Header="Observado" Binding="{Binding ObservedLabel}" Width="130"/></DataGrid.Columns>
  </DataGrid>
  <DockPanel Grid.Row="4" Margin="0,8,0,0"><TextBlock DockPanel.Dock="Top" FontWeight="SemiBold" Text="Evidência causal do arquivo selecionado"/><TextBox Name="CauseDetail" IsReadOnly="True" TextWrapping="Wrap" AcceptsReturn="True" VerticalScrollBarVisibility="Auto" AutomationProperties.Name="Detalhamento técnico de causas"/></DockPanel>
  <StackPanel Grid.Row="5" Orientation="Horizontal" HorizontalAlignment="Right"><Button Name="ExportDiagnostic" Content="Exportar log técnico" AutomationProperties.Name="Exportar log técnico"/><Button Name="Locate" Content="Localizar arquivo no comparador" IsEnabled="False" AutomationProperties.Name="Localizar arquivo no comparador"/><Button Name="Close" Content="Fechar" AutomationProperties.Name="Fechar"/></StackPanel>
 </Grid>
</Window>
'@
    $reader=[Xml.XmlReader]::Create([IO.StringReader]::new((Expand-BcViewerXaml $diagnosticXaml)))
    try{$dialog=[Windows.Markup.XamlReader]::Load($reader)}finally{$reader.Dispose()}
    Set-BcViewerTheme $dialog ($Owner -and $Owner.Tag -eq 'Dark')
    if($Owner){$dialog.Owner=$Owner}
    $dc=@{};foreach($name in @('Totals','Causes','Affected','Paths','CauseDetail','ExportDiagnostic','Locate','Close')){$dc[$name]=$dialog.FindName($name)}
    $selection=[pscustomobject]@{Path=$null}
    $dc.Totals.Text=('{0} arquivos com análise física incompleta | {1} ocorrências consolidadas (arquivo × causa)' -f $summary.UniqueFiles,$summary.Occurrences)
    $investigationNotices=@($Session.supplementaryDiagnostics|Where-Object {$_.kind -ceq 'InvestigationCoverageIncomplete'})
    if($investigationNotices.Count){$dc.Totals.Text+=' | '+$investigationNotices.Count+' investigações incompletas (filtre Somente análises incompletas ou exporte o log técnico).'} 
    if($Session.status -ceq 'ObservedStable'){$dialog.Title='Central BC - Execução e log técnico'}
    if($Session.final.timings){
        $t=$Session.final.timings
        $dc.Totals.Text += [Environment]::NewLine+('Total: {0:N2} s | Inventário: {1:N2} s | Pareamento: {2:N2} s | Comparação e armazenamento: {3:N2} s | SHA-256 final: {4:N2} s | Inventário final: {5:N2} s' -f ($t.totalMs/1000),($t.inventoryMs/1000),($t.pairingMs/1000),($t.comparisonAndConsumerMs/1000),($t.rehashMs/1000),($t.finalInventoryMs/1000))
    }
    $dc.Causes.Add_SelectionChanged({
        $group=$dc.Causes.SelectedItem
        $dc.Paths.ItemsSource=@(if($group){$group.Rows|Select-Object Path,ContentKind,@{Name='ObservedLabel';Expression={if($null -eq $_.Observed){'—'}else{$(if($_.LowerBound){'≥ '})+[string]$_.Observed}}}})
        $dc.Affected.Text=if($group){'Arquivos afetados: '+$group.Files+' | '+$group.Label}else{'Selecione uma causa'}
        $dc.Locate.IsEnabled=$false;$dc.CauseDetail.Text=''
    })
    $dc.Paths.Add_SelectionChanged({
        $selected=$dc.Paths.SelectedItem
        $dc.Locate.IsEnabled=($null -ne $selected);$dc.CauseDetail.Text=''
        if($null -eq $selected){return}
        $issue=@($Session.allIncompleteDiagnostics|Where-Object {[string]::Equals($_.path,$selected.Path,[StringComparison]::Ordinal)}|Select-Object -First 1)[0]
        if($null -eq $issue){return}
        $cause=$dc.Causes.SelectedItem.Cause
        $detail=@(foreach($item in $issue.memberDiagnostics){
            if($item.cause -cne $cause){continue}
            ('{0} | lado {1} | motor {2}' -f $(if($item.member){$item.member}else{'Arquivo'}),$item.side,$item.engine)
            if($item.diagnostic){$item.diagnostic}
            ''
        })
        if(-not $detail.Count){$detail=@($issue.diagnostic)+@($issue.details)}
        $dc.CauseDetail.Text=$detail -join [Environment]::NewLine
    })
    $dc.Locate.Add_Click({if($dc.Paths.SelectedItem){$selection.Path=[string]$dc.Paths.SelectedItem.Path;$dialog.Close()}})
    $dc.ExportDiagnostic.Add_Click({
        try{
            $dest=$Session.workspaceDirectory
            if(-not $dest){
                $choice=Show-BcDirectorySelection -Mode Export -ExportFormat TXT -ExportSummary 'Log técnico de execução (não é relatório de comparação).' -RootA $Session.initial.rootA -RootB $Session.initial.rootB -Owner $dialog
                if(-not $choice){return}
                $dest=$choice.Directory
            }
            $result=Export-BcIncompleteDiagnosticLog $Session $dest -PresentationMetrics $PresentationMetrics -AppliedFilter $AppliedFilter
            [void][Windows.MessageBox]::Show($dialog,('Log técnico salvo em:'+[Environment]::NewLine+$result.Path),'Central BC','OK','Information')
        }catch{[void][Windows.MessageBox]::Show($dialog,$_.Exception.Message,'Falha ao exportar diagnóstico','OK','Error')}
    })
    $dc.Close.Add_Click({$dialog.Close()})
    $dialog.Add_KeyDown({param($sender,$eventArgs) if($eventArgs.Key -eq [Windows.Input.Key]::Escape){$eventArgs.Handled=$true;$dialog.Close()}})
    $dc.Causes.ItemsSource=@($summary.Groups)
    if($summary.Groups.Count){$dc.Causes.SelectedIndex=0}
    if($EngineeringInteractionTest){try{& $EngineeringInteractionTest $dialog $dc $summary}finally{$dialog.Close()}}
    else{[void]$dialog.ShowDialog()}
    return $selection.Path
}
