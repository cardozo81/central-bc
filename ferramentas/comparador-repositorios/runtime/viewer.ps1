# Native WPF candidate. Sealed evidence; only explicit raster previews may reread hash-verified local sources.
. (Join-Path $PSScriptRoot 'presentation.ps1')
. (Join-Path $PSScriptRoot 'performance-report.ps1')
. (Join-Path $PSScriptRoot 'svg-preview.ps1')
. (Join-Path $PSScriptRoot 'bundle-export.ps1')
. (Join-Path $PSScriptRoot 'comparison-worker.ps1')
. (Join-Path $PSScriptRoot 'worker-progress.ps1')
. (Join-Path $PSScriptRoot 'directory-selection.ps1')
. (Join-Path $PSScriptRoot '../../../compartilhado/apresentacao/versao.ps1')
# Local WPF resources only; never accesses the comparison session.
function Set-BcViewerTheme($Target,[bool]$Dark){
    $palette=@{
        Window=@('#E2E8F0','#0F172A')
        Surface=@('#F8FAFC','#1E293B')
        Navigation=@('#193654','#0B1626')
        NavigationText=@('#F1F5F9','#E2E8F0')
        NavigationActive=@('#2358A4','#234575')
        Accent=@('#1D4ED8','#93C5FD')
        AccentText=@('#FFFFFF','#0F172A')
        GridLine=@('#CBD7E6','#38475E')
        Hover=@('#E3EDF8','#334155')
        SideA=@('#E2ECFC','#243E63')
        SideAText=@('#1E40AF','#DBEAFE')
        SideAHeader=@('#194FA7','#234872')
        SideBHeader=@('#086553','#20594E')
        SideHeaderText=@('#FFFFFF','#F1F5F9')
        SideB=@('#DCF1EC','#194943')
        SideBText=@('#115E59','#CCFBF1')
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
                '^(Selection|NavigationActive|Accent)$' {[Windows.SystemColors]::HighlightBrush;break}
                '^(SelectionText|AccentText)$' {[Windows.SystemColors]::HighlightTextBrush;break}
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
  <Style x:Key="BcControl" TargetType="Control">
    <Setter Property="Foreground" Value="{DynamicResource BcText}"/>
    <Setter Property="Background" Value="{DynamicResource BcSurface}"/>
    <Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/>
    <Setter Property="BorderThickness" Value="1"/>
    <Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/>
  </Style>
  <ControlTemplate x:Key="BcButtonChrome" TargetType="ButtonBase">
    <Border x:Name="Chrome" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="5" Padding="{TemplateBinding Padding}">
      <ContentPresenter RecognizesAccessKey="True" HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center"/>
    </Border>
    <ControlTemplate.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Chrome" Property="Background" Value="{DynamicResource BcHover}"/><Setter TargetName="Chrome" Property="BorderBrush" Value="{DynamicResource BcAction}"/></Trigger>
      <Trigger Property="IsPressed" Value="True"><Setter TargetName="Chrome" Property="Background" Value="{DynamicResource BcSelection}"/><Setter Property="Foreground" Value="{DynamicResource BcSelectionText}"/></Trigger>
      <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Chrome" Property="Background" Value="{DynamicResource BcWindow}"/><Setter Property="Foreground" Value="{DynamicResource BcSecondary}"/></Trigger>
    </ControlTemplate.Triggers>
  </ControlTemplate>
  <Style x:Key="BcButton" TargetType="ButtonBase" BasedOn="{StaticResource BcControl}">
    <Setter Property="Template" Value="{StaticResource BcButtonChrome}"/>
    <Setter Property="Padding" Value="8,3"/><Setter Property="Margin" Value="2"/>
    <Setter Property="MinHeight" Value="26"/><Setter Property="HorizontalContentAlignment" Value="Center"/>
  </Style>
  <Style TargetType="Button" BasedOn="{StaticResource BcButton}"/>
  <Style TargetType="RepeatButton" BasedOn="{StaticResource BcButton}"/>
  <Style TargetType="ToggleButton" BasedOn="{StaticResource BcButton}">
    <Style.Triggers><Trigger Property="IsChecked" Value="True"><Setter Property="Background" Value="{DynamicResource BcSelection}"/><Setter Property="Foreground" Value="{DynamicResource BcSelectionText}"/></Trigger></Style.Triggers>
  </Style>
  <Style TargetType="TextBox" BasedOn="{StaticResource BcControl}">
    <Setter Property="Padding" Value="6,3"/>
    <Setter Property="CaretBrush" Value="{DynamicResource BcText}"/>
    <Setter Property="SelectionBrush" Value="{DynamicResource BcSelection}"/>
    <Setter Property="SelectionTextBrush" Value="{DynamicResource BcSelectionText}"/>
    <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="TextBox">
      <Border x:Name="Chrome" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="4">
        <ScrollViewer x:Name="PART_ContentHost" Padding="{TemplateBinding Padding}" Focusable="False"/>
      </Border>
      <ControlTemplate.Triggers>
        <Trigger Property="IsKeyboardFocusWithin" Value="True"><Setter TargetName="Chrome" Property="BorderBrush" Value="{DynamicResource BcAction}"/></Trigger>
        <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Chrome" Property="Background" Value="{DynamicResource BcWindow}"/><Setter Property="Foreground" Value="{DynamicResource BcSecondary}"/></Trigger>
      </ControlTemplate.Triggers>
    </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style TargetType="ComboBox" BasedOn="{StaticResource BcControl}">
    <Setter Property="MinHeight" Value="26"/>
    <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ComboBox">
      <Grid>
        <ToggleButton x:Name="DropToggle" Focusable="False" IsTabStop="False" ClickMode="Press" Margin="0" Padding="0"
          Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
          IsChecked="{Binding IsDropDownOpen,Mode=TwoWay,RelativeSource={RelativeSource TemplatedParent}}"/>
        <ContentPresenter x:Name="Display" Margin="7,2,24,2" VerticalAlignment="Center" IsHitTestVisible="False"
          Content="{TemplateBinding SelectionBoxItem}" ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"
          ContentTemplateSelector="{TemplateBinding ItemTemplateSelector}" ContentStringFormat="{TemplateBinding SelectionBoxItemStringFormat}"/>
        <TextBox x:Name="PART_EditableTextBox" Margin="1,1,24,1" Visibility="Collapsed" IsReadOnly="{TemplateBinding IsReadOnly}"/>
        <Path Data="M 0 0 L 4 4 L 8 0" Stroke="{DynamicResource BcSecondary}" StrokeThickness="1.4" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,8,0" IsHitTestVisible="False"/>
        <Popup x:Name="PART_Popup" Placement="Bottom" IsOpen="{TemplateBinding IsDropDownOpen}" Focusable="False" AllowsTransparency="True">
          <Border x:Name="DropSurface" MinWidth="{TemplateBinding ActualWidth}" MaxHeight="{TemplateBinding MaxDropDownHeight}" Background="{DynamicResource BcSurface}" BorderBrush="{DynamicResource BcDivider}" BorderThickness="1" CornerRadius="4" Padding="2">
            <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" CanContentScroll="True"><ItemsPresenter x:Name="ItemsPresenter" KeyboardNavigation.DirectionalNavigation="Contained"/></ScrollViewer>
          </Border>
        </Popup>
      </Grid>
      <ControlTemplate.Triggers>
        <Trigger Property="IsEditable" Value="True"><Setter TargetName="Display" Property="Visibility" Value="Collapsed"/><Setter TargetName="PART_EditableTextBox" Property="Visibility" Value="Visible"/><Setter Property="IsTabStop" Value="False"/></Trigger>
        <Trigger Property="IsKeyboardFocusWithin" Value="True"><Setter TargetName="DropToggle" Property="BorderBrush" Value="{DynamicResource BcAction}"/></Trigger>
        <Trigger Property="IsEnabled" Value="False"><Setter Property="Foreground" Value="{DynamicResource BcSecondary}"/></Trigger>
      </ControlTemplate.Triggers>
    </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="BcItem" TargetType="ContentControl" BasedOn="{StaticResource BcControl}">
    <Setter Property="Padding" Value="7,4"/><Setter Property="HorizontalContentAlignment" Value="Stretch"/>
    <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ContentControl">
      <Border Padding="{TemplateBinding Padding}" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="3">
        <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center"/>
      </Border>
    </ControlTemplate></Setter.Value></Setter>
    <Setter Property="BorderThickness" Value="0"/>
    <Style.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="{DynamicResource BcHover}"/></Trigger>
      <Trigger Property="IsEnabled" Value="False"><Setter Property="Foreground" Value="{DynamicResource BcSecondary}"/></Trigger>
    </Style.Triggers>
  </Style>
  <Style TargetType="ComboBoxItem" BasedOn="{StaticResource BcItem}">
    <Style.Triggers>
      <Trigger Property="IsHighlighted" Value="True"><Setter Property="Background" Value="{DynamicResource BcSelection}"/><Setter Property="Foreground" Value="{DynamicResource BcSelectionText}"/></Trigger>
      <Trigger Property="IsSelected" Value="True"><Setter Property="FontWeight" Value="SemiBold"/></Trigger>
    </Style.Triggers>
  </Style>
  <Style TargetType="ListBoxItem" BasedOn="{StaticResource BcItem}">
    <Style.Triggers><Trigger Property="IsSelected" Value="True"><Setter Property="Background" Value="{DynamicResource BcSelection}"/><Setter Property="Foreground" Value="{DynamicResource BcSelectionText}"/></Trigger></Style.Triggers>
  </Style>
  <ControlTemplate x:Key="BcCheckChrome" TargetType="ToggleButton">
    <DockPanel LastChildFill="True" Background="Transparent">
      <Grid DockPanel.Dock="Left" Width="15" Height="15" Margin="0,0,6,0" VerticalAlignment="Center">
        <Border x:Name="Box" CornerRadius="3" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1"/>
        <Path x:Name="Mark" Data="M 3 7 L 6 10 L 12 4" Stroke="{DynamicResource BcSelectionText}" StrokeThickness="1.6" Visibility="Collapsed"/>
        <Path x:Name="Mixed" Data="M 4 7.5 L 11 7.5" Stroke="{DynamicResource BcSelectionText}" StrokeThickness="1.6" Visibility="Collapsed"/>
      </Grid>
      <ContentPresenter RecognizesAccessKey="True" VerticalAlignment="Center"/>
    </DockPanel>
    <ControlTemplate.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Box" Property="BorderBrush" Value="{DynamicResource BcAction}"/></Trigger>
      <Trigger Property="IsChecked" Value="True"><Setter TargetName="Box" Property="Background" Value="{DynamicResource BcSelection}"/><Setter TargetName="Mark" Property="Visibility" Value="Visible"/></Trigger>
      <Trigger Property="IsChecked" Value="{x:Null}"><Setter TargetName="Box" Property="Background" Value="{DynamicResource BcSelection}"/><Setter TargetName="Mixed" Property="Visibility" Value="Visible"/></Trigger>
      <Trigger Property="IsEnabled" Value="False"><Setter Property="Foreground" Value="{DynamicResource BcSecondary}"/></Trigger>
    </ControlTemplate.Triggers>
  </ControlTemplate>
  <Style TargetType="CheckBox" BasedOn="{StaticResource BcControl}"><Setter Property="Template" Value="{StaticResource BcCheckChrome}"/></Style>
  <Style TargetType="RadioButton" BasedOn="{StaticResource BcControl}"><Setter Property="Template" Value="{StaticResource BcCheckChrome}"/></Style>
  <Style TargetType="TabItem" BasedOn="{StaticResource BcControl}">
    <Setter Property="Padding" Value="9,5"/><Setter Property="Background" Value="{DynamicResource BcWindow}"/>
    <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="TabItem">
      <Border x:Name="Tab" Background="{TemplateBinding Background}" CornerRadius="4,4,0,0" Padding="{TemplateBinding Padding}" BorderThickness="0,0,0,2" BorderBrush="Transparent">
        <ContentPresenter ContentSource="Header" RecognizesAccessKey="True" VerticalAlignment="Center"/>
      </Border>
      <ControlTemplate.Triggers>
        <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Tab" Property="Background" Value="{DynamicResource BcHover}"/></Trigger>
        <Trigger Property="IsSelected" Value="True"><Setter TargetName="Tab" Property="Background" Value="{DynamicResource BcAccent}"/><Setter TargetName="Tab" Property="BorderBrush" Value="{DynamicResource BcAccent}"/><Setter Property="Foreground" Value="{DynamicResource BcAccentText}"/><Setter Property="FontWeight" Value="SemiBold"/></Trigger>
        <Trigger Property="IsEnabled" Value="False"><Setter Property="Foreground" Value="{DynamicResource BcSecondary}"/></Trigger>
      </ControlTemplate.Triggers>
    </ControlTemplate></Setter.Value></Setter>
  </Style>
  <DataTemplate x:Key="BcSessionTotal">
    <Border Background="{DynamicResource BcSurface}" BorderBrush="{DynamicResource BcGridLine}" BorderThickness="1" CornerRadius="6" MinWidth="112" Margin="0,0,6,3">
      <Grid>
        <Grid.ColumnDefinitions><ColumnDefinition Width="4"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
        <Border CornerRadius="5,0,0,5">
          <Border.Style><Style TargetType="Border"><Setter Property="Background" Value="{DynamicResource BcAction}"/><Style.Triggers>
            <DataTrigger Binding="{Binding Condition}" Value="Different"><Setter Property="Background" Value="{DynamicResource BcRemoveText}"/></DataTrigger>
            <DataTrigger Binding="{Binding Condition}" Value="Equal"><Setter Property="Background" Value="{DynamicResource BcAddText}"/></DataTrigger>
            <DataTrigger Binding="{Binding Condition}" Value="Inconclusive"><Setter Property="Background" Value="{DynamicResource BcAttentionText}"/></DataTrigger>
            <DataTrigger Binding="{Binding Condition}" Value="OnlyB"><Setter Property="Background" Value="{DynamicResource BcSideBText}"/></DataTrigger>
          </Style.Triggers></Style></Border.Style>
        </Border>
        <DockPanel Grid.Column="1" Margin="7,3">
          <TextBlock DockPanel.Dock="Right" Text="{Binding CountText}" Foreground="{DynamicResource BcText}" FontSize="18" FontWeight="Bold" Margin="7,0,0,0" VerticalAlignment="Center"/>
          <TextBlock Text="{Binding Label}" Foreground="{DynamicResource BcSecondary}" VerticalAlignment="Center"/>
        </DockPanel>
      </Grid>
    </Border>
  </DataTemplate>
  <Style TargetType="ScrollViewer"><Setter Property="Foreground" Value="{DynamicResource BcText}"/></Style>
  <Style TargetType="ListBox" BasedOn="{StaticResource BcControl}"/>
  <Style TargetType="GridSplitter" BasedOn="{StaticResource BcControl}"><Setter Property="Background" Value="{DynamicResource BcDivider}"/></Style>
  <Geometry x:Key="BcIconSettings">M2 3H14 M2 8H14 M2 13H14 M6 1V5 M10 6V10 M5 11V15</Geometry>
  <Geometry x:Key="BcIconHelp">M14 8A6 6 0 1 1 2 8A6 6 0 1 1 14 8 M6 6A2 2 0 0 1 10 6Q10 7 8 8V9 M8 11V12</Geometry>
  <Geometry x:Key="BcIconFile">M3 1H10L14 5V15H3Z M10 1V5H14 M5 8H12 M5 11H12</Geometry>
  <Geometry x:Key="BcIconZip">M1 4H7L9 6H15V14H1Z M10 7V9 M10 10V12</Geometry>
  <Geometry x:Key="BcIconSearch">M10 7A4 4 0 1 1 2 7A4 4 0 1 1 10 7 M9 10L14 15</Geometry>
  <Geometry x:Key="BcIconClock">M14 8A6 6 0 1 1 2 8A6 6 0 1 1 14 8 M8 4V8L11 10</Geometry>
  <Geometry x:Key="BcIconTheme">M8 2V14 M14 8A6 6 0 1 1 2 8A6 6 0 1 1 14 8</Geometry>
  <Geometry x:Key="BcIconResults">M2 2H14V14H2Z M5 6H11 M5 10H11</Geometry>
  <Geometry x:Key="BcIconChevron">M5 3L10 8L5 13</Geometry>
  <Geometry x:Key="BcIconCompare">M2 4H14 M4 2L2 4L4 6 M2 12H14 M12 10L14 12L12 14</Geometry>
  <Geometry x:Key="BcIconLayers">M8 1L15 5L8 9L1 5Z M1 8L8 12L15 8 M1 11L8 15L15 11</Geometry>
  <Geometry x:Key="BcIconCode">M6 3L2 8L6 13 M10 3L14 8L10 13</Geometry>
  <Geometry x:Key="BcIconImage">M2 2H14V14H2Z M2 12L7 7L10 10L12 8L14 10</Geometry>
  <Geometry x:Key="BcIconTable">M2 2H14V14H2Z M2 6H14 M2 10H14 M7 6V14</Geometry>
  <Geometry x:Key="BcIconCheck">M3 8L7 12L14 4</Geometry>
  <Geometry x:Key="BcIconFilter">M2 3H14L9 8V13L7 14V8Z</Geometry>
  <Style x:Key="BcRailButton" TargetType="Button" BasedOn="{StaticResource BcButton}">
    <Setter Property="Foreground" Value="{DynamicResource BcNavigationText}"/><Setter Property="Background" Value="{DynamicResource BcNavigation}"/>
    <Setter Property="Padding" Value="3,4"/><Setter Property="Margin" Value="2,1"/>
    <Setter Property="HorizontalContentAlignment" Value="Center"/>
    <Setter Property="ContentTemplate"><Setter.Value><DataTemplate>
      <StackPanel>
        <Path Data="{Binding Tag,RelativeSource={RelativeSource AncestorType={x:Type Button}}}" Width="17" Height="17" Stretch="Uniform" Stroke="{Binding Foreground,RelativeSource={RelativeSource AncestorType={x:Type Button}}}" StrokeThickness="1.5" HorizontalAlignment="Center" IsHitTestVisible="False"/>
        <TextBlock Text="{Binding}" TextAlignment="Center" TextWrapping="Wrap" FontSize="12" Margin="0,2,0,0"/>
      </StackPanel>
    </DataTemplate></Setter.Value></Setter>
    <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
      <Border x:Name="RailChrome" Background="{TemplateBinding Background}" CornerRadius="5" Padding="{TemplateBinding Padding}">
        <ContentPresenter HorizontalAlignment="Center"/>
      </Border>
      <ControlTemplate.Triggers>
        <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="RailChrome" Property="Background" Value="{DynamicResource BcNavigationActive}"/></Trigger>
        <Trigger Property="IsPressed" Value="True"><Setter TargetName="RailChrome" Property="Background" Value="{DynamicResource BcSelection}"/><Setter Property="Foreground" Value="{DynamicResource BcSelectionText}"/></Trigger>
      </ControlTemplate.Triggers>
    </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="BcRailActive" TargetType="Border">
    <Setter Property="Background" Value="{DynamicResource BcNavigationActive}"/><Setter Property="CornerRadius" Value="5"/>
    <Setter Property="Padding" Value="7"/><Setter Property="Margin" Value="3,4"/>
  </Style>
  <Style TargetType="DataGridRow">
    <Setter Property="Foreground" Value="{DynamicResource BcText}"/>
    <Setter Property="BorderThickness" Value="0,0,0,1"/><Setter Property="BorderBrush" Value="{DynamicResource BcGridLine}"/>
    <Style.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource BcAction}"/></Trigger>
      <Trigger Property="IsSelected" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource BcAction}"/></Trigger>
    </Style.Triggers>
  </Style>
  <Style TargetType="Expander" BasedOn="{StaticResource BcControl}">
    <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Expander">
      <DockPanel>
        <ToggleButton DockPanel.Dock="Top" HorizontalContentAlignment="Left" Padding="6,2"
          IsChecked="{Binding IsExpanded,Mode=TwoWay,RelativeSource={RelativeSource TemplatedParent}}"
          AutomationProperties.Name="{Binding Header,RelativeSource={RelativeSource TemplatedParent}}">
          <StackPanel Orientation="Horizontal">
            <Path x:Name="Arrow" Data="M 1 1 L 5 5 L 1 9" Stroke="{DynamicResource BcAction}" StrokeThickness="1.5" Margin="0,0,6,0" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5"/>
            <ContentPresenter ContentSource="Header" RecognizesAccessKey="True"/>
          </StackPanel>
        </ToggleButton>
        <ContentPresenter x:Name="Body" TextElement.Foreground="{TemplateBinding Foreground}" Visibility="Collapsed" Margin="0,2,0,0"/>
      </DockPanel>
      <ControlTemplate.Triggers><Trigger Property="IsExpanded" Value="True">
        <Setter TargetName="Body" Property="Visibility" Value="Visible"/>
        <Setter TargetName="Arrow" Property="RenderTransform"><Setter.Value><RotateTransform Angle="90"/></Setter.Value></Setter>
      </Trigger></ControlTemplate.Triggers>
    </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style TargetType="ContextMenu" BasedOn="{StaticResource BcControl}">
    <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ContextMenu">
      <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="5" Padding="3">
        <ScrollViewer CanContentScroll="True" VerticalScrollBarVisibility="Auto"><ItemsPresenter KeyboardNavigation.DirectionalNavigation="Cycle"/></ScrollViewer>
      </Border>
    </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style TargetType="ToolTip" BasedOn="{StaticResource BcControl}">
    <Setter Property="Padding" Value="7,4"/>
    <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ToolTip">
      <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="5" Padding="{TemplateBinding Padding}"><ContentPresenter/></Border>
    </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key="BcScrollPage" TargetType="RepeatButton">
    <Setter Property="Focusable" Value="False"/><Setter Property="IsTabStop" Value="False"/>
    <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RepeatButton"><Border Background="Transparent"/></ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style TargetType="ScrollBar" BasedOn="{StaticResource BcControl}">
    <Setter Property="Width" Value="12"/><Setter Property="Background" Value="{DynamicResource BcSurface}"/>
    <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar">
      <Border Background="{TemplateBinding Background}" Padding="2">
        <Track x:Name="PART_Track" IsDirectionReversed="True">
          <Track.DecreaseRepeatButton><RepeatButton x:Name="PageBefore" Style="{StaticResource BcScrollPage}" Command="ScrollBar.PageUpCommand"/></Track.DecreaseRepeatButton>
          <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb">
            <Border x:Name="Handle" Background="{DynamicResource BcDivider}" CornerRadius="3"/>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Handle" Property="Background" Value="{DynamicResource BcAction}"/></Trigger>
              <Trigger Property="IsDragging" Value="True"><Setter TargetName="Handle" Property="Background" Value="{DynamicResource BcAction}"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
          <Track.IncreaseRepeatButton><RepeatButton x:Name="PageAfter" Style="{StaticResource BcScrollPage}" Command="ScrollBar.PageDownCommand"/></Track.IncreaseRepeatButton>
        </Track>
      </Border>
      <ControlTemplate.Triggers><Trigger Property="Orientation" Value="Horizontal">
        <Setter TargetName="PART_Track" Property="IsDirectionReversed" Value="False"/>
        <Setter TargetName="PageBefore" Property="Command" Value="ScrollBar.PageLeftCommand"/>
        <Setter TargetName="PageAfter" Property="Command" Value="ScrollBar.PageRightCommand"/>
      </Trigger></ControlTemplate.Triggers>
    </ControlTemplate></Setter.Value></Setter>
    <Style.Triggers><Trigger Property="Orientation" Value="Horizontal"><Setter Property="Width" Value="Auto"/><Setter Property="Height" Value="12"/></Trigger></Style.Triggers>
  </Style>
  <Style TargetType="MenuItem"><Setter Property="Background" Value="{DynamicResource BcSurface}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/><Style.Triggers><Trigger Property="IsHighlighted" Value="True"><Setter Property="Foreground" Value="{DynamicResource BcSelectionText}"/><Setter Property="Background" Value="{DynamicResource BcSelection}"/></Trigger></Style.Triggers></Style>
  <Style TargetType="TreeView"><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/><Setter Property="Background" Value="{DynamicResource BcSurface}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/></Style>
  <Style TargetType="TabControl"><Setter Property="Background" Value="{DynamicResource BcSurface}"/><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/><Setter Property="Padding" Value="2"/></Style>
  <Style TargetType="DataGridColumnHeader" BasedOn="{StaticResource BcControl}"><Setter Property="MinHeight" Value="25"/><Setter Property="Background" Value="{DynamicResource BcHeader}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/><Setter Property="Padding" Value="6,4"/><Setter Property="FontWeight" Value="SemiBold"/></Style>
  <Style x:Key="BcSideHeaderA" TargetType="DataGridColumnHeader" BasedOn="{StaticResource {x:Type DataGridColumnHeader}}">
    <Setter Property="Background" Value="{DynamicResource BcSideAHeader}"/><Setter Property="Foreground" Value="{DynamicResource BcSideHeaderText}"/>
    <Setter Property="Padding" Value="7,4"/><Setter Property="FontFamily" Value="Segoe UI"/><Setter Property="FontWeight" Value="SemiBold"/>
  </Style>
  <Style x:Key="BcSideHeaderB" TargetType="DataGridColumnHeader" BasedOn="{StaticResource BcSideHeaderA}">
    <Setter Property="Background" Value="{DynamicResource BcSideBHeader}"/>
  </Style>
  <Style x:Key="BcSideHeaderBStart" TargetType="DataGridColumnHeader" BasedOn="{StaticResource BcSideHeaderB}">
    <Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/><Setter Property="BorderThickness" Value="3,0,0,1"/>
  </Style>
  <Style x:Key="BcSidePanelHeaderA" TargetType="TextBlock">
    <Setter Property="Background" Value="{DynamicResource BcSideAHeader}"/><Setter Property="Foreground" Value="{DynamicResource BcSideHeaderText}"/>
    <Setter Property="Padding" Value="7,4"/><Setter Property="FontWeight" Value="SemiBold"/>
  </Style>
  <Style x:Key="BcSidePanelHeaderB" TargetType="TextBlock" BasedOn="{StaticResource BcSidePanelHeaderA}">
    <Setter Property="Background" Value="{DynamicResource BcSideBHeader}"/>
  </Style>
  <Style x:Key="BcSideDivider" TargetType="Border">
    <Setter Property="Width" Value="3"/><Setter Property="Background" Value="{DynamicResource BcDivider}"/>
    <Setter Property="IsHitTestVisible" Value="False"/>
  </Style>
  <Style x:Key="BcSideSplitter" TargetType="GridSplitter" BasedOn="{StaticResource {x:Type GridSplitter}}">
    <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="GridSplitter">
      <Grid Background="Transparent"><Border Style="{StaticResource BcSideDivider}" HorizontalAlignment="Center"/></Grid>
    </ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style TargetType="DataGrid"><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/><Setter Property="Background" Value="{DynamicResource BcSurface}"/><Setter Property="RowBackground" Value="{DynamicResource BcSurface}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/><Setter Property="HorizontalGridLinesBrush" Value="{DynamicResource BcGridLine}"/><Setter Property="CanUserResizeColumns" Value="True"/><Setter Property="AutoGenerateColumns" Value="False"/><Setter Property="IsReadOnly" Value="True"/><Setter Property="CanUserAddRows" Value="False"/><Setter Property="CanUserDeleteRows" Value="False"/><Setter Property="CanUserSortColumns" Value="False"/><Setter Property="EnableRowVirtualization" Value="True"/><Setter Property="EnableColumnVirtualization" Value="True"/><Setter Property="ScrollViewer.HorizontalScrollBarVisibility" Value="Auto"/><Setter Property="ScrollViewer.VerticalScrollBarVisibility" Value="Auto"/><Setter Property="ScrollViewer.CanContentScroll" Value="True"/><Setter Property="GridLinesVisibility" Value="Horizontal"/><Setter Property="HeadersVisibility" Value="Column"/></Style>
  <Style x:Key="BcEvidenceCell" TargetType="DataGridCell"><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/><Style.Triggers><Trigger Property="IsSelected" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource BcAction}"/><Setter Property="FontWeight" Value="SemiBold"/></Trigger><Trigger Property="IsKeyboardFocusWithin" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource BcAction}"/></Trigger></Style.Triggers></Style>
  <Style x:Key="BcSideBoundaryCell" TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}">
    <Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/>
    <Setter Property="BorderThickness" Value="3,0,0,0"/>
    <Setter Property="ClipToBounds" Value="True"/>
    <Style.Triggers><Trigger Property="IsSelected" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/></Trigger>
      <Trigger Property="IsKeyboardFocusWithin" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/></Trigger></Style.Triggers>
  </Style>
  <Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"/>
  <Style TargetType="TreeViewItem" BasedOn="{StaticResource BcControl}"><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Setter Property="FocusVisualStyle" Value="{StaticResource BcKeyboardFocus}"/></Style>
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
function Save-BcViewerSessionLog($Session,$Owner,$PresentationMetrics,$AppliedFilter,[scriptblock]$SelectDestination){
    $description='Log técnico de execução (não é relatório de comparação).'
    $choice=if($SelectDestination){& $SelectDestination $description}else{
        $previous=if($Session.workspaceDirectory){@{Directory=$Session.workspaceDirectory}}
        Show-BcDirectorySelection -Mode Export -ExportFormat TXT -ExportSummary $description -RootA $Session.initial.rootA -RootB $Session.initial.rootB -Owner $Owner -PreviousSelection $previous
    }
    if($choice){
        Export-BcIncompleteDiagnosticLog $Session $choice.Directory -PresentationMetrics $PresentationMetrics -AppliedFilter $AppliedFilter
    }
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
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Central BC — Comparador de Repositórios" Width="1200" Height="780" MinWidth="800" MinHeight="420" WindowState="Maximized" Background="{DynamicResource BcWindow}" Foreground="{DynamicResource BcText}" FontFamily="Segoe UI" FontSize="13">
 <Window.Resources>
  <!-- BcSharedStyles -->
  <ContextMenu x:Key="FilePathMenu"><MenuItem Header="Copiar caminho absoluto — A" IsEnabled="False"/><MenuItem Header="Copiar caminho absoluto — B" IsEnabled="False"/><MenuItem Header="Copiar caminhos absolutos — A e B" IsEnabled="False"/><Separator/><MenuItem Header="Copiar caminho relativo da listagem" IsEnabled="False"/></ContextMenu>
  <Border x:Key="SplitOffsetA" Tag="0"/><Border x:Key="SplitOffsetB" Tag="0"/>
  <ItemsPanelTemplate x:Key="DiffSegmentsPanel"><StackPanel Orientation="Horizontal"/></ItemsPanelTemplate>
  <ItemsPanelTemplate x:Key="DiffWrappedPanel"><WrapPanel Orientation="Horizontal"/></ItemsPanelTemplate>
  <Style x:Key="DiffSegmentsStyle" TargetType="ItemsControl">
   <Setter Property="ItemsPanel" Value="{StaticResource DiffSegmentsPanel}"/>
   <Style.Triggers><DataTrigger Binding="{Binding Tag,RelativeSource={RelativeSource AncestorType={x:Type DataGrid}}}" Value="Wrap"><Setter Property="ItemsPanel" Value="{StaticResource DiffWrappedPanel}"/><Setter Property="MaxWidth" Value="{Binding ActualWidth,RelativeSource={RelativeSource AncestorType={x:Type DataGridCell}}}"/></DataTrigger></Style.Triggers>
  </Style>
  <DataTemplate x:Key="DiffSegmentTemplate"><TextBlock Text="{Binding text}" FontFamily="Consolas"><TextBlock.Style><Style TargetType="TextBlock"><Style.Triggers><DataTrigger Binding="{Binding Tag,RelativeSource={RelativeSource AncestorType={x:Type DataGrid}}}" Value="Wrap"><Setter Property="TextWrapping" Value="Wrap"/><Setter Property="MaxWidth" Value="{Binding ActualWidth,RelativeSource={RelativeSource AncestorType={x:Type DataGridCell}}}"/></DataTrigger><DataTrigger Binding="{Binding tone}" Value="Remove"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding tone}" Value="Add"><Setter Property="Background" Value="{DynamicResource BcAdd}"/><Setter Property="Foreground" Value="{DynamicResource BcAddText}"/></DataTrigger><DataTrigger Binding="{Binding filterHit}" Value="True"><Setter Property="TextDecorations" Value="Underline"/><Setter Property="FontWeight" Value="Bold"/><Setter Property="Background" Value="{DynamicResource BcMatch}"/><Setter Property="Foreground" Value="{DynamicResource BcMatchText}"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock></DataTemplate>
  <DataTemplate x:Key="WordCellA"><ItemsControl ItemsSource="{Binding displayA}" ItemsPanel="{StaticResource DiffWrappedPanel}" ItemTemplate="{StaticResource DiffSegmentTemplate}" Foreground="{DynamicResource BcText}"/></DataTemplate>
  <DataTemplate x:Key="WordCellB"><ItemsControl ItemsSource="{Binding displayB}" ItemsPanel="{StaticResource DiffWrappedPanel}" ItemTemplate="{StaticResource DiffSegmentTemplate}" Foreground="{DynamicResource BcText}"/></DataTemplate>
  <DataTemplate x:Key="WorkbookFormulaSegmentTemplate"><TextBlock Text="{Binding text}" FontFamily="Consolas" TextWrapping="Wrap" MaxWidth="{Binding ActualWidth,RelativeSource={RelativeSource AncestorType={x:Type DataGridCell}}}"><TextBlock.Style><Style TargetType="TextBlock"><Style.Triggers><DataTrigger Binding="{Binding tone}" Value="Remove"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding tone}" Value="Add"><Setter Property="Background" Value="{DynamicResource BcAdd}"/><Setter Property="Foreground" Value="{DynamicResource BcAddText}"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock></DataTemplate>
 </Window.Resources>
 <DockPanel>
  <Border DockPanel.Dock="Top" Background="{DynamicResource BcNavigation}" Padding="10,5">
    <DockPanel LastChildFill="True">
      <Button Name="ToggleRail" DockPanel.Dock="Right" Content="☰" AutomationProperties.Name="Recolher ou mostrar navegação contextual" ToolTip="Navegação contextual"/>
      <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
        <Path Data="{StaticResource BcIconLayers}" Width="18" Height="18" Stretch="Uniform" Stroke="{DynamicResource BcNavigationText}" StrokeThickness="1.5" Margin="0,0,6,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
        <TextBlock Text="Central BC — Comparador de Repositórios" Foreground="{DynamicResource BcNavigationText}" FontWeight="SemiBold" FontSize="15"/>
      </StackPanel>
    </DockPanel>
  </Border>
  <Border Name="ContextRail" DockPanel.Dock="Left" Width="106" Background="{DynamicResource BcNavigation}" Padding="4">
    <DockPanel>
      <Button DockPanel.Dock="Bottom" Style="{StaticResource BcRailButton}" Name="ThemeToggle" Tag="{StaticResource BcIconTheme}" Content="Tema escuro" ToolTip="Alternar tema claro ou escuro" AutomationProperties.Name="Alternar tema"/>
      <StackPanel>
        <Border Style="{StaticResource BcRailActive}"><StackPanel HorizontalAlignment="Center">
          <Path Data="{StaticResource BcIconResults}" Width="20" Height="20" Stretch="Uniform" Stroke="{DynamicResource BcNavigationText}" StrokeThickness="1.5" Margin="0,1,0,4" VerticalAlignment="Center" IsHitTestVisible="False"/>
          <TextBlock Text="Resultados" Foreground="{DynamicResource BcNavigationText}" FontWeight="SemiBold"/>
        </StackPanel></Border>
        <Button Style="{StaticResource BcRailButton}" Name="IncompleteDiagnostics" Tag="{StaticResource BcIconClock}" Content="Diagnóstico" IsEnabled="False" ToolTip="Consolidar causas dos arquivos incompletos da sessão atual" AutomationProperties.Name="Diagnóstico de incompletudes"/>
        <Button Name="ShowPerformanceReport" Style="{StaticResource BcRailButton}" Tag="{StaticResource BcIconSettings}" Content="Desempenho e Volumetria" ToolTip="Abrir indicadores da execução" AutomationProperties.Name="Desempenho e Volumetria"/>
        <Button Name="ViewerHelp" Style="{StaticResource BcRailButton}" Tag="{StaticResource BcIconHelp}" Content="Ajuda" ToolTip="Abrir o manual local do comparador" AutomationProperties.Name="Abrir o manual local do comparador"/>
      </StackPanel>
    </DockPanel>
  </Border>
  <DockPanel Name="WorkSurface" Margin="6">
  <StackPanel Name="Header" DockPanel.Dock="Top">
   <DockPanel LastChildFill="True"><WrapPanel DockPanel.Dock="Right" MaxWidth="650">
      <Button Name="ShowViewActions" Content="Visualização ▾" ToolTip="Opções de exibição da janela de resultados" AutomationProperties.Name="Opções de visualização"/>

      <Button Name="ToggleSessionDetails" Content="Sessão" ToolTip="Mostrar ou ocultar detalhes da sessão" AutomationProperties.Name="Detalhes da sessão"/>
      <Border Background="{DynamicResource BcSurface}" BorderBrush="{DynamicResource BcGridLine}" BorderThickness="1" CornerRadius="5" Margin="2" Padding="2,0">
        <StackPanel Orientation="Horizontal" AutomationProperties.Name="Exportação"><Button Name="ExportSessionLog" Content="Exportar log" ToolTip="Salvar log técnico desta sessão" AutomationProperties.Name="Exportar log técnico da sessão"/><Button Name="ShowExports" Content="Exportações ▾" AutomationProperties.Name="Opções de exportação"/></StackPanel>
      </Border>
    </WrapPanel><StackPanel Orientation="Horizontal" VerticalAlignment="Center"><Path Data="{StaticResource BcIconCompare}" Width="22" Height="22" Stretch="Uniform" Stroke="{DynamicResource BcAction}" StrokeThickness="1.5" Margin="0,0,6,0" VerticalAlignment="Center" IsHitTestVisible="False"/><TextBlock FontSize="20" FontWeight="SemiBold" Text="Comparação de Repositórios" TextTrimming="CharacterEllipsis"/></StackPanel></DockPanel>
   <StackPanel Name="HeaderDetails">
    <WrapPanel Margin="0,2">
      <Border Name="SessionStateBadge" Background="{DynamicResource BcAdd}" CornerRadius="5" Padding="6,0" Margin="0,0,8,0">
           <TextBlock Name="SessionNotice" TextWrapping="Wrap" Text="Experimental - evidência da sessão; prévias locais verificam o SHA-256." Foreground="{DynamicResource BcAddText}" FontWeight="SemiBold" Margin="0,2"/>
      </Border>
      <TextBlock Name="SessionTimes" VerticalAlignment="Center" TextWrapping="Wrap" Foreground="{DynamicResource BcText}"/>
    </WrapPanel>
    <ItemsControl Name="SessionTotals" Margin="0,1,0,0" ItemTemplate="{StaticResource BcSessionTotal}" AutomationProperties.Name="Totalizadores da sessão, antes dos filtros posteriores" AutomationProperties.HelpText="{Binding Text,ElementName=Summary}">
      <ItemsControl.ItemsPanel><ItemsPanelTemplate><WrapPanel/></ItemsPanelTemplate></ItemsControl.ItemsPanel>
    </ItemsControl>
    </StackPanel>
   <Border CornerRadius="6" Background="{DynamicResource BcSurface}" BorderBrush="{DynamicResource BcGridLine}" BorderThickness="1" Padding="6" Margin="0,4"><StackPanel Name="FilterBar"><TextBlock Name="FilterInfo" Margin="0,2" Foreground="{DynamicResource BcSecondary}" TextWrapping="Wrap" AutomationProperties.Name="Situação dos filtros aplicados"/>
   <StackPanel Name="GlobalFilters" Margin="0,2"><WrapPanel><StackPanel Orientation="Horizontal"><Path Data="{StaticResource BcIconSearch}" Width="16" Height="16" Stretch="Uniform" Stroke="{DynamicResource BcAction}" StrokeThickness="1.5" Margin="0,0,6,0" VerticalAlignment="Center" IsHitTestVisible="False"/><TextBox Name="Query" AutomationProperties.Name="Pesquisar arquivo" Width="172" Margin="6,0"/><Button Name="Apply" Content="Filtrar" AutomationProperties.Name="Filtrar"/></StackPanel><StackPanel Orientation="Horizontal"><TextBlock Text="Condição" VerticalAlignment="Center"/><ComboBox Name="Category" DisplayMemberPath="Label" SelectedValuePath="Key" AutomationProperties.Name="Condição dos arquivos" Width="170" ToolTip="Todas as divergências e pendências: inclui arquivos diferentes, exclusivos A/B, conflito de tipo e inconclusivos; exclui iguais e diretórios comuns. Arquivos diferentes: somente pares A/B com diferença binária comprovada." Margin="6,0"/></StackPanel><StackPanel Orientation="Horizontal"><TextBlock Text="Revisão" VerticalAlignment="Center"/><ComboBox Name="ReviewFilter" ToolTip="Prioridade calculada; não altera classificação nem revisão humana." DisplayMemberPath="Label" SelectedValuePath="Key" AutomationProperties.Name="Prioridade de revisão" Width="147" Margin="6,0"/></StackPanel><StackPanel Orientation="Horizontal"><TextBlock Text="Conteúdo ZIP" VerticalAlignment="Center"/><ComboBox AutomationProperties.Name="Condição do conteúdo ZIP" Name="PackageFilter" ToolTip="Condição do conteúdo ZIP, distinta da condição binária." DisplayMemberPath="Label" SelectedValuePath="Key" Width="134" Margin="6,0"/></StackPanel><StackPanel Name="InvestigationFilterPanel" Orientation="Horizontal" Visibility="Collapsed"><TextBlock Text="Correspondências" VerticalAlignment="Center"/><ComboBox Name="InvestigationFilter" DisplayMemberPath="Label" SelectedValuePath="Key" Width="135" Margin="6,0" AutomationProperties.Name="Correspondência de investigação" ToolTip="Filtra somente a evidência já capturada. Para alterar os critérios executados, inicie nova varredura."/></StackPanel><Button Name="ClearFilters" Content="Limpar filtros" ToolTip="Restaurar os seletores padrão, mantendo o diretório atual." AutomationProperties.Name="Limpar filtros"/><Button Name="ShowAdvanced" Content="Filtros avançados ▾" ToolTip="Abrir ou recolher os demais filtros" AutomationProperties.Name="Filtros avançados ▾"/></WrapPanel></StackPanel></StackPanel></Border>
  </StackPanel>
   <TextBlock Name="PartialSessionWarning" DockPanel.Dock="Top" Visibility="Collapsed" TextWrapping="Wrap" Margin="0,3" Foreground="{DynamicResource BcRemoveText}"/>
  <TextBox Name="Status" DockPanel.Dock="Bottom" MaxHeight="40" VerticalScrollBarVisibility="Auto" IsReadOnly="True" TextWrapping="Wrap" Margin="0,3" Padding="3,1" BorderThickness="0" Background="{DynamicResource BcWindow}" Foreground="{DynamicResource BcSecondary}" AutomationProperties.Name="Status e localização dos arquivos exportados"/>
  <Grid>
  <Grid Name="ResultsPanels">
   <Grid.ColumnDefinitions><ColumnDefinition Name="FileColumn" Width="3*" MinWidth="200"/><ColumnDefinition Name="DividerColumn" Width="6"/><ColumnDefinition Name="EvidenceColumn" Width="7*" MinWidth="360"/></Grid.ColumnDefinitions>
   <Border Grid.Column="0" Visibility="{Binding Visibility,ElementName=NavigationPanel}" Background="{DynamicResource BcSurface}" BorderBrush="{DynamicResource BcGridLine}" BorderThickness="1" CornerRadius="6" Padding="4"><DockPanel Name="NavigationPanel">
    <StackPanel DockPanel.Dock="Top"><WrapPanel><TextBlock Name="FilesHeading" Text="Arquivos" FontWeight="SemiBold" FontSize="15" VerticalAlignment="Center" Margin="4"/><ComboBox Name="HumanReviewFilter" DisplayMemberPath="Label" SelectedValuePath="Key" Width="108" ToolTip="Filtrar pelo estado de revisão humana do arquivo" AutomationProperties.Name="Filtro de revisão humana"/>
      <Button Name="MarkFileReviewed" Content="Revisar arquivo" IsEnabled="False" AutomationProperties.Name="Marcar ou desfazer revisão humana do arquivo" ToolTip="Marca o arquivo completo de forma explícita. A revisão de uma seção ou membro é separada." ToolTipService.ShowOnDisabled="True"/><Button Name="ColumnChooser" Content="Colunas…" ToolTip="Personalizar colunas visíveis" AutomationProperties.Name="Colunas…"/><Button Name="FitColumns" Content="Ajustar colunas" ToolTip="Ajustar às células da página atual" AutomationProperties.Name="Ajustar colunas"/></WrapPanel><TextBlock Name="HumanReviewCounts" Margin="4,2" Foreground="{DynamicResource BcSecondary}" TextWrapping="Wrap" AutomationProperties.Name="Acompanhamento da revisão humana por arquivo"/>
      <Expander Name="FolderTreePanel" Header="Pastas" IsExpanded="False"><StackPanel><WrapPanel><Button Name="BrowseRoot" Content="Raiz" AutomationProperties.Name="Raiz"/><Button Name="BrowseUp" Content="Subir" AutomationProperties.Name="Subir"/><TextBlock Name="Directory" VerticalAlignment="Center" TextWrapping="Wrap"/></WrapPanel><CheckBox Name="FolderMode" Content="Navegar por diretório" Margin="4"/><TreeView Name="Folders" AutomationProperties.Name="Árvore de diretórios" Height="165" Margin="0,4" VirtualizingStackPanel.IsVirtualizing="True" VirtualizingStackPanel.VirtualizationMode="Recycling" ScrollViewer.HorizontalScrollBarVisibility="Auto" ScrollViewer.VerticalScrollBarVisibility="Auto"/></StackPanel></Expander></StackPanel><WrapPanel DockPanel.Dock="Bottom"><Button Name="Previous" Content="Anterior" AutomationProperties.Name="Anterior"/><Button Name="Next" Content="Próxima" AutomationProperties.Name="Próxima"/><TextBlock Name="PageInfo" VerticalAlignment="Center" Foreground="{DynamicResource BcSecondary}" Margin="4,0"/>
    <StackPanel Orientation="Horizontal" Margin="4,2"><TextBlock Text="Itens por página" VerticalAlignment="Center" Margin="0,0,4,0"/><ComboBox Name="FilesPageSize" Width="66" AutomationProperties.Name="Itens por página"/></StackPanel></WrapPanel>
    <DataGrid Name="Files" SelectionMode="Single" AutomationProperties.Name="Arquivos comparados"><DataGrid.RowStyle><Style TargetType="DataGridRow" BasedOn="{StaticResource {x:Type DataGridRow}}"><Setter Property="ContextMenu" Value="{StaticResource FilePathMenu}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/><Style.Triggers><DataTrigger Binding="{Binding Category}" Value="Equal"><Setter Property="Background" Value="{DynamicResource BcSurface}"/><Setter Property="Foreground" Value="{DynamicResource BcText}"/></DataTrigger><DataTrigger Binding="{Binding Category}" Value="Different"><Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="Foreground" Value="{DynamicResource BcAttentionText}"/></DataTrigger><DataTrigger Binding="{Binding Category}" Value="OnlyA"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding Category}" Value="OnlyB"><Setter Property="Background" Value="{DynamicResource BcSelection}"/><Setter Property="Foreground" Value="{DynamicResource BcSelectionText}"/></DataTrigger><DataTrigger Binding="{Binding Category}" Value="Inconclusive"><Setter Property="Background" Value="{DynamicResource BcUnknown}"/><Setter Property="Foreground" Value="{DynamicResource BcUnknownText}"/></DataTrigger><DataTrigger Binding="{Binding PackageCondition}" Value="PackagingOnly"><Setter Property="Background" Value="{DynamicResource BcMatch}"/><Setter Property="Foreground" Value="{DynamicResource BcMatchText}"/></DataTrigger><Trigger Property="IsSelected" Value="True"><Setter Property="FontWeight" Value="SemiBold"/></Trigger></Style.Triggers></Style></DataGrid.RowStyle><DataGrid.Columns><DataGridTemplateColumn Header="Caminho" SortMemberPath="Path" Width="*" MinWidth="100"><DataGridTemplateColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip"><Setter.Value><ToolTip MaxWidth="720"><TextBlock Text="{Binding PlacementTarget.DataContext.Path,RelativeSource={RelativeSource AncestorType={x:Type ToolTip}}}" TextWrapping="Wrap"/></ToolTip></Setter.Value></Setter><Setter Property="ToolTipService.ShowDuration" Value="30000"/></Style></DataGridTemplateColumn.CellStyle><DataGridTemplateColumn.CellTemplate><DataTemplate><DockPanel Margin="4,2"><Path DockPanel.Dock="Left" Width="14" Height="14" Stretch="Uniform" StrokeThickness="1.5" Margin="0,0,6,0" VerticalAlignment="Center">
 <Path.Style><Style TargetType="Path"><Setter Property="Data" Value="{StaticResource BcIconFile}"/><Setter Property="Stroke" Value="{DynamicResource BcSecondary}"/><Style.Triggers><DataTrigger Binding="{Binding ContentKind}" Value="Zip"><Setter Property="Data" Value="{StaticResource BcIconZip}"/><Setter Property="Stroke" Value="{DynamicResource BcAttentionText}"/></DataTrigger></Style.Triggers></Style></Path.Style>
</Path><TextBlock Text="{Binding Path}" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/></DockPanel></DataTemplate></DataGridTemplateColumn.CellTemplate></DataGridTemplateColumn><DataGridTemplateColumn Header="Condição binária" SortMemberPath="Category" Width="120" MinWidth="90">
   <DataGridTemplateColumn.CellTemplate><DataTemplate><Border CornerRadius="5" Padding="5,2" Margin="3,1" HorizontalAlignment="Left" ToolTip="{Binding CategoryLabel}">
    <Border.Style><Style TargetType="Border"><Setter Property="Background" Value="{DynamicResource BcUnknown}"/><Setter Property="TextElement.Foreground" Value="{DynamicResource BcUnknownText}"/><Style.Triggers><DataTrigger Binding="{Binding Category}" Value="Different"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="TextElement.Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding Category}" Value="OnlyA"><Setter Property="Background" Value="{DynamicResource BcSideA}"/><Setter Property="TextElement.Foreground" Value="{DynamicResource BcSideAText}"/></DataTrigger><DataTrigger Binding="{Binding Category}" Value="OnlyB"><Setter Property="Background" Value="{DynamicResource BcSideB}"/><Setter Property="TextElement.Foreground" Value="{DynamicResource BcSideBText}"/></DataTrigger><DataTrigger Binding="{Binding Category}" Value="Inconclusive"><Setter Property="Background" Value="{DynamicResource BcUnknown}"/><Setter Property="TextElement.Foreground" Value="{DynamicResource BcUnknownText}"/></DataTrigger></Style.Triggers></Style></Border.Style>
    <TextBlock Text="{Binding CategoryLabel}" TextTrimming="CharacterEllipsis" FontWeight="SemiBold"/>
   </Border></DataTemplate></DataGridTemplateColumn.CellTemplate>
  </DataGridTemplateColumn><DataGridTextColumn Header="ZIP" Binding="{Binding PackageConditionLabel}" Width="78"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding PackageConditionLabel}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTemplateColumn Header="Prioridade de revisão" SortMemberPath="ReviewPriority" Width="135" MinWidth="90">
   <DataGridTemplateColumn.CellTemplate><DataTemplate><Border CornerRadius="5" Padding="5,2" Margin="3,1" HorizontalAlignment="Left" ToolTip="{Binding ReviewPriorityLabel}">
    <Border.Style><Style TargetType="Border"><Setter Property="Background" Value="{DynamicResource BcUnknown}"/><Setter Property="TextElement.Foreground" Value="{DynamicResource BcUnknownText}"/><Style.Triggers><DataTrigger Binding="{Binding ReviewPriority}" Value="ReviewHigh"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="TextElement.Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding ReviewPriority}" Value="ReviewRecommended"><Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="TextElement.Foreground" Value="{DynamicResource BcAttentionText}"/></DataTrigger><DataTrigger Binding="{Binding ReviewPriority}" Value="ReviewRecommendedVersion"><Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="TextElement.Foreground" Value="{DynamicResource BcAttentionText}"/></DataTrigger><DataTrigger Binding="{Binding ReviewPriority}" Value="ReviewRecommendedEol"><Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="TextElement.Foreground" Value="{DynamicResource BcAttentionText}"/></DataTrigger><DataTrigger Binding="{Binding ReviewPriority}" Value="ReviewRecommendedVersionEol"><Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="TextElement.Foreground" Value="{DynamicResource BcAttentionText}"/></DataTrigger><DataTrigger Binding="{Binding ReviewPriority}" Value="ReviewRecommendedUuid"><Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="TextElement.Foreground" Value="{DynamicResource BcAttentionText}"/></DataTrigger><DataTrigger Binding="{Binding ReviewPriority}" Value="ReviewRecommendedRootAttributesUuid"><Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="TextElement.Foreground" Value="{DynamicResource BcAttentionText}"/></DataTrigger><DataTrigger Binding="{Binding ReviewPriority}" Value="ReviewIdeal"><Setter Property="Background" Value="{DynamicResource BcAdd}"/><Setter Property="TextElement.Foreground" Value="{DynamicResource BcAddText}"/></DataTrigger></Style.Triggers></Style></Border.Style>
    <TextBlock Text="{Binding ReviewPriorityLabel}" TextTrimming="CharacterEllipsis" FontWeight="SemiBold"/>
   </Border></DataTemplate></DataGridTemplateColumn.CellTemplate>
  </DataGridTemplateColumn><DataGridTextColumn Header="Revisão humana" Binding="{Binding HumanReviewLabel}" Width="110"/>
  <DataGridTextColumn Header="Tipo" Binding="{Binding ContentKindLabel}" Width="145" Visibility="Collapsed"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding ContentKindLabel}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Investigação" Binding="{Binding ScanInvestigationLabel}" Width="165" Visibility="Collapsed"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding ScanInvestigationLabel}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Corr." Binding="{Binding CorrespondenceLabel}" Width="74" Visibility="Collapsed"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding CorrespondenceLabel}"/><Style.Triggers><DataTrigger Binding="{Binding ScanInvestigation}" Value="Match"><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Background" Value="{DynamicResource BcMatch}"/><Setter Property="Foreground" Value="{DynamicResource BcMatchText}"/></DataTrigger><Trigger Property="IsSelected" Value="True"><Setter Property="BorderBrush" Value="{DynamicResource BcAction}"/><Setter Property="BorderThickness" Value="1"/></Trigger></Style.Triggers></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTemplateColumn Header="Incompleto" Width="82">
    <DataGridTemplateColumn.CellTemplate><DataTemplate>
      <TextBlock HorizontalAlignment="Center" Text="⚠" Foreground="{DynamicResource BcAttentionText}" ToolTip="Cobertura incompleta. Consulte o diagnóstico."
        AutomationProperties.Name="Cobertura incompleta. Consulte o diagnóstico.">
        <TextBlock.Style><Style TargetType="TextBlock">
          <Setter Property="Visibility" Value="Collapsed"/>
          <Style.Triggers><DataTrigger Binding="{Binding Incomplete}" Value="True"><Setter Property="Visibility" Value="Visible"/></DataTrigger></Style.Triggers>
        </Style></TextBlock.Style>
      </TextBlock>
    </DataTemplate></DataGridTemplateColumn.CellTemplate>
  </DataGridTemplateColumn><DataGridTextColumn Header="Tamanho A" Binding="{Binding ViewerSizeA}" SortMemberPath="SizeA" Width="100" Visibility="Collapsed"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding ViewerBytesA}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Tamanho B" Binding="{Binding ViewerSizeB}" SortMemberPath="SizeB" Width="100" Visibility="Collapsed"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding ViewerBytesB}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn></DataGrid.Columns></DataGrid>
   </DockPanel></Border>
   <GridSplitter Name="PanelDivider" AutomationProperties.Name="Redimensionar lista de arquivos e evidências" Grid.Column="1" HorizontalAlignment="Stretch" ResizeDirection="Columns" ResizeBehavior="PreviousAndNext" Background="{DynamicResource BcDivider}"/>
   <Border Grid.Column="2" Visibility="{Binding Visibility,ElementName=EvidencePanel}" Background="{DynamicResource BcSurface}" BorderBrush="{DynamicResource BcGridLine}" BorderThickness="1" CornerRadius="6" Padding="3"><DockPanel Name="EvidencePanel" Margin="8,0,0,0">
    <Border DockPanel.Dock="Top" Background="{DynamicResource BcHeader}" BorderBrush="{DynamicResource BcDivider}" BorderThickness="0,0,0,1" Padding="6"><StackPanel><DockPanel LastChildFill="True"><StackPanel Name="EvidenceFontPanel" Orientation="Horizontal" DockPanel.Dock="Right" AutomationProperties.Name="Zoom do conteúdo da evidência"><Button AutomationProperties.Name="Reduzir fonte da evidência" Name="ZoomOut" Content="−" ToolTip="Reduzir fonte"/><Button AutomationProperties.Name="Restaurar zoom da evidência" Name="ZoomReset" Content="100%" ToolTip="Restaurar fonte"/><Button AutomationProperties.Name="Ampliar fonte da evidência" Name="ZoomIn" Content="+" ToolTip="Ampliar fonte"/></StackPanel><WrapPanel DockPanel.Dock="Right" MaxWidth="190" VerticalAlignment="Top">

      <Button Name="ToggleSideMetadata" Content="Metadados A/B" Visibility="{Binding Visibility,ElementName=SideMetadata}" AutomationProperties.Name="Mostrar ou ocultar metadados dos repositórios"/>
      <Button Name="OpenSelectedZip" Content="Conteúdo ZIP ›" Visibility="{Binding Visibility,ElementName=MembersTab}" AutomationProperties.Name="Abrir conteúdo ZIP do arquivo selecionado" Margin="4,2" VerticalAlignment="Top"/></WrapPanel><StackPanel><DockPanel LastChildFill="True"><TextBlock DockPanel.Dock="Left" Margin="0,0,4,0" FontFamily="Segoe MDL2 Assets" ToolTip="{Binding SelectedItem.ContentKindLabel,ElementName=Files}" AutomationProperties.Name="{Binding SelectedItem.ContentKindLabel,ElementName=Files}"><TextBlock.Style><Style TargetType="TextBlock"><Setter Property="Text" Value="&#xE7C3;"/><Style.Triggers><DataTrigger Binding="{Binding SelectedItem.ContentKind,ElementName=Files}" Value="Zip"><Setter Property="Text" Value="&#xE7B8;"/></DataTrigger><DataTrigger Binding="{Binding SelectedItem,ElementName=Files}" Value="{x:Null}"><Setter Property="Visibility" Value="Collapsed"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock><TextBlock FontSize="15" FontWeight="SemiBold" TextTrimming="CharacterEllipsis" Text="{Binding SelectedItem.ViewerFileName,ElementName=Files}" AutomationProperties.Name="Arquivo selecionado"/></DockPanel><TextBox Name="Selected" FontSize="12" Foreground="{DynamicResource BcSecondary}" IsReadOnly="True" BorderThickness="0" Padding="0" Background="{DynamicResource BcHeader}" HorizontalScrollBarVisibility="Auto" TextWrapping="NoWrap" AutomationProperties.Name="Caminho relativo integral (selecionável para cópia)" ToolTip="{Binding Text,RelativeSource={RelativeSource Self}}"/></StackPanel></DockPanel><WrapPanel DataContext="{Binding SelectedItem,ElementName=Files}"><TextBlock Text="Cobertura incompleta" Foreground="{DynamicResource BcRemoveText}" FontWeight="SemiBold" Margin="0,2,12,0"><TextBlock.Style><Style TargetType="TextBlock"><Setter Property="Visibility" Value="Collapsed"/><Style.Triggers><DataTrigger Binding="{Binding Incomplete}" Value="True"><Setter Property="Visibility" Value="Visible"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock><TextBlock Text="{Binding CategoryLabel}" FontWeight="SemiBold" Margin="0,2,12,0"/><TextBlock Text="{Binding ReviewPriorityLabel}" FontWeight="SemiBold" Margin="0,2,12,0"/></WrapPanel></StackPanel></Border>
    <StackPanel DockPanel.Dock="Top" Margin="0,3"><Border Name="ReviewNotice" Visibility="Collapsed" Background="{DynamicResource BcAttention}" BorderBrush="{DynamicResource BcDivider}" BorderThickness="1" CornerRadius="4" Padding="6" Margin="0,2"><ScrollViewer Name="ReviewScroll" MaxHeight="30" VerticalScrollBarVisibility="Auto"><TextBlock Name="ReviewInfo" TextWrapping="Wrap" Foreground="{DynamicResource BcAttentionText}" AutomationProperties.Name="Cobertura e revisão humana das diferenças"/></ScrollViewer></Border></StackPanel>

    <TabControl Name="EvidenceTabs" AutomationProperties.Name="Evidências disponíveis para o arquivo selecionado">
      <TabControl.Template><ControlTemplate TargetType="TabControl"><DockPanel KeyboardNavigation.TabNavigation="Local"><ScrollViewer DockPanel.Dock="Top" HorizontalScrollBarVisibility="Auto" VerticalScrollBarVisibility="Disabled" Focusable="False" CanContentScroll="False"><TabPanel IsItemsHost="True" KeyboardNavigation.TabNavigation="Once" KeyboardNavigation.DirectionalNavigation="Contained"/></ScrollViewer><Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" Padding="{TemplateBinding Padding}"><ContentPresenter x:Name="PART_SelectedContentHost" TextElement.Foreground="{DynamicResource BcText}" ContentSource="SelectedContent" KeyboardNavigation.TabNavigation="Local"/></Border></DockPanel></ControlTemplate></TabControl.Template>
     <TabItem Name="DiffTab" Header="Diff"><TabItem.HeaderTemplate><DataTemplate><StackPanel Orientation="Horizontal"><Path Data="{StaticResource BcIconCode}" Width="13" Height="13" Stretch="Uniform" Stroke="{Binding Foreground,RelativeSource={RelativeSource AncestorType={x:Type TabItem}}}" StrokeThickness="1.5" Margin="0,0,6,0" VerticalAlignment="Center" IsHitTestVisible="False"/><TextBlock Text="{Binding}"/></StackPanel></DataTemplate></TabItem.HeaderTemplate><DockPanel><Border DockPanel.Dock="Top" BorderThickness="0,0,0,1" BorderBrush="{DynamicResource BcGridLine}" Padding="4"><ScrollViewer Name="DiffToolbar" MaxHeight="64" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><StackPanel><WrapPanel><StackPanel Orientation="Horizontal"><Button AutomationProperties.Name="Seção anterior" Name="SectionPrev" Content="← Seção" ToolTip="Seção de diff anterior" IsEnabled="False"/><TextBlock Name="SectionPosition" Foreground="{DynamicResource BcSecondary}" Text="0 de 0" VerticalAlignment="Center" Margin="4"/><Button AutomationProperties.Name="Próxima seção" Name="SectionNext" Content="Seção →" ToolTip="Próxima seção de diff" IsEnabled="False"/></StackPanel><Button Name="MarkReviewed" Content="Marcar como revisada" IsEnabled="False" ToolTip="Confirmação humana local e reversível; não altera a evidência nem o aceite" AutomationProperties.Name="Marcar como revisada"/></WrapPanel><WrapPanel><StackPanel Orientation="Horizontal"><TextBlock Text="Seção" VerticalAlignment="Center"/><ComboBox Name="Sections" AutomationProperties.Name="Seção de evidência" Width="220" Margin="4"><ComboBox.ItemTemplate><DataTemplate><TextBlock Text="{Binding reviewLabel}" ToolTip="{Binding label}" TextTrimming="CharacterEllipsis"/></DataTemplate></ComboBox.ItemTemplate></ComboBox></StackPanel><StackPanel Orientation="Horizontal"><ComboBox Name="Mode" AutomationProperties.Name="Modo de comparação" Width="115" Margin="4"/></StackPanel><StackPanel Orientation="Horizontal"><Button Name="DiffPrev" Content="← Pág. diff" ToolTip="Página anterior do diff" AutomationProperties.Name="Página anterior do diff"/><Button Name="DiffNext" Content="Pág. diff →" ToolTip="Próxima página do diff" AutomationProperties.Name="Próxima página do diff"/></StackPanel><StackPanel Orientation="Horizontal"><Button AutomationProperties.Name="Alteração anterior" Name="ChangePrev" Content="Alt. anterior" ToolTip="Alteração anterior"/><Button AutomationProperties.Name="Próxima alteração" Name="ChangeNext" Content="Próx. alteração" ToolTip="Próxima alteração"/></StackPanel><StackPanel Orientation="Horizontal"><TextBox Name="DiffQuery" AutomationProperties.Name="Pesquisar texto na seção" Width="120" Margin="4" ToolTip="Pesquisar texto literal na seção atual"/><Button AutomationProperties.Name="Localizar próxima ocorrência no diff" Name="DiffFind" Content="Próx. ocorrência" ToolTip="Localizar a próxima ocorrência literal na seção atual"/></StackPanel><StackPanel Orientation="Horizontal"><CheckBox Name="FilterHighlights" AutomationProperties.Name="Realces do filtro de investigação" Content="Realces do filtro" IsChecked="True" VerticalAlignment="Center" Margin="6" Visibility="Collapsed" ToolTip="Destaca ocorrências literais dos critérios positivos nos lados com correspondências. Consulte Correspondências para os registros confirmados."/></StackPanel><StackPanel Orientation="Horizontal"><CheckBox Name="FoldContext" AutomationProperties.Name="Recolher contexto de linhas iguais" Content="Recolher contexto" IsChecked="True" VerticalAlignment="Center" Margin="6"/><Button AutomationProperties.Name="Copiar linhas capturadas" Name="CopyLine" IsEnabled="False" ToolTipService.ShowOnDisabled="True" Content="Copiar seleção" ToolTip="Use Ctrl ou Shift para selecionar linhas do mesmo lado. Ctrl+C copia a seleção com os terminadores capturados."/></StackPanel><StackPanel Orientation="Horizontal"><CheckBox Name="WrapLines" AutomationProperties.Name="Quebra visual das linhas" IsChecked="True" Content="Quebrar linhas" VerticalAlignment="Center" Margin="6" ToolTip="Quebra apenas visual, preserva a linha original"/></StackPanel></WrapPanel><TextBlock Name="DiffInfo" TextWrapping="Wrap" Foreground="{DynamicResource BcSecondary}"/></StackPanel></ScrollViewer></Border><Expander Name="SideMetadata" DockPanel.Dock="Top" Header="Metadados A/B" Margin="3,0" Visibility="Collapsed">
      <Expander.Template><ControlTemplate TargetType="Expander">
        <ContentPresenter x:Name="SideMetadataBody" Visibility="Collapsed" TextElement.Foreground="{DynamicResource BcText}"/>
        <ControlTemplate.Triggers><Trigger Property="IsExpanded" Value="True"><Setter TargetName="SideMetadataBody" Property="Visibility" Value="Visible"/></Trigger></ControlTemplate.Triggers>
      </ControlTemplate></Expander.Template><Grid Margin="0,2,0,4"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions><Border Grid.Column="0" Margin="2,0" CornerRadius="5" BorderThickness="1" BorderBrush="{DynamicResource BcGridLine}"><DockPanel><TextBlock DockPanel.Dock="Top" Text="REPOSITÓRIO A" Style="{StaticResource BcSidePanelHeaderA}"/><RichTextBox Name="SideMetadataA" IsReadOnly="True" MaxHeight="91" VerticalScrollBarVisibility="Auto" Padding="4" BorderThickness="0" Background="{DynamicResource BcSurface}" Foreground="{DynamicResource BcText}" AutomationProperties.Name="Metadados do repositório A"/></DockPanel></Border><Border Grid.Column="1" Margin="2,0" CornerRadius="5" BorderThickness="1" BorderBrush="{DynamicResource BcGridLine}"><DockPanel><TextBlock DockPanel.Dock="Top" Text="REPOSITÓRIO B" Style="{StaticResource BcSidePanelHeaderB}"/><RichTextBox Name="SideMetadataB" IsReadOnly="True" MaxHeight="91" VerticalScrollBarVisibility="Auto" Padding="4" BorderThickness="0" Background="{DynamicResource BcSurface}" Foreground="{DynamicResource BcText}" AutomationProperties.Name="Metadados do repositório B"/></DockPanel></Border><Border Grid.Column="1" HorizontalAlignment="Left" Style="{StaticResource BcSideDivider}"/></Grid></Expander>
       <ToggleButton Name="WordDiffToggle" DockPanel.Dock="Top" HorizontalAlignment="Left" Content="Texto dos documentos Word" Visibility="Collapsed"/>
       <Grid>
       <DockPanel Name="DiffNativeContent">
       <ScrollViewer Name="NoDiffPanel" DockPanel.Dock="Top" Visibility="{Binding Visibility,ElementName=NoDiff}" MaxHeight="90" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
        <TextBlock Name="NoDiff" AutomationProperties.Name="Estado da evidência textual" Visibility="Collapsed" TextWrapping="Wrap" Margin="7,5" Foreground="{DynamicResource BcSecondary}"/>
       </ScrollViewer><Grid>
       <DockPanel Visibility="{Binding Visibility,ElementName=Split}">
        <Grid DockPanel.Dock="Bottom" Name="SplitScrollPanel" Visibility="Collapsed" Margin="3,2">
          <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
          <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
          <CheckBox Grid.ColumnSpan="2" Name="SyncSplitScroll" Content="Sincronizar rolagem horizontal A/B" Margin="0,2"/>
          <DockPanel Grid.Row="1"><TextBlock DockPanel.Dock="Left" Text="A" Margin="2,0,5,0"/><ScrollBar Name="SplitScrollA" Focusable="True" Orientation="Horizontal" AutomationProperties.Name="Rolagem horizontal A"/></DockPanel>
          <DockPanel Grid.Row="1" Grid.Column="1"><TextBlock DockPanel.Dock="Left" Text="B" Margin="5,0"/><ScrollBar Name="SplitScrollB" Focusable="True" Orientation="Horizontal" AutomationProperties.Name="Rolagem horizontal B"/></DockPanel>
        </Grid>
        <Grid><Canvas ClipToBounds="True" IsHitTestVisible="False" Margin="{Binding BorderThickness,ElementName=Split}"><Border Name="SplitDivider" Style="{StaticResource BcSideDivider}" Height="{Binding ActualHeight,RelativeSource={RelativeSource AncestorType=Canvas}}"/></Canvas><DataGrid Name="Split" Background="Transparent" GridLinesVisibility="All" VerticalGridLinesBrush="{DynamicResource BcDivider}" FontFamily="Consolas" Tag="Scroll" SelectionMode="Extended" ClipboardCopyMode="None" SelectionUnit="CellOrRowHeader" CanUserReorderColumns="False" AutomationProperties.Name="Comparação lado a lado A e B">
        <DataGrid.RowStyle><Style TargetType="DataGridRow" BasedOn="{StaticResource {x:Type DataGridRow}}"><Style.Triggers><DataTrigger Binding="{Binding kind}" Value="Remove"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding kind}" Value="Add"><Setter Property="Background" Value="{DynamicResource BcAdd}"/><Setter Property="Foreground" Value="{DynamicResource BcAddText}"/></DataTrigger></Style.Triggers></Style></DataGrid.RowStyle>
        <DataGrid.Columns><DataGridTextColumn Header="A" Binding="{Binding lineA}" Width="40"/><DataGridTemplateColumn Header="REPOSITÓRIO A" HeaderStyle="{StaticResource BcSideHeaderA}" Width="SizeToCells" MinWidth="140"><DataGridTemplateColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Style.Triggers><DataTrigger Binding="{Binding toneA}" Value="Changed"><Setter Property="Foreground" Value="{DynamicResource BcAttentionText}"/><Setter Property="ToolTip" Value="Linha alterada; segmentos divergentes destacados"/></DataTrigger><DataTrigger Binding="{Binding toneA}" Value="Remove"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger></Style.Triggers></Style></DataGridTemplateColumn.CellStyle><DataGridTemplateColumn.CellTemplate><DataTemplate><Grid><DockPanel><TextBlock DockPanel.Dock="Left" Text="±" Margin="0,0,4,0" FontWeight="Bold" ToolTip="Linha alterada" AutomationProperties.Name="Linha alterada"><TextBlock.Style><Style TargetType="TextBlock"><Setter Property="Visibility" Value="Collapsed"/><Style.Triggers><DataTrigger Binding="{Binding toneA}" Value="Remove"><Setter Property="Visibility" Value="Visible"/></DataTrigger><DataTrigger Binding="{Binding toneA}" Value="Changed"><Setter Property="Visibility" Value="Visible"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock><Grid ClipToBounds="True"><ItemsControl ItemsSource="{Binding segmentsA}" Style="{StaticResource DiffSegmentsStyle}" ItemTemplate="{StaticResource DiffSegmentTemplate}">
            <ItemsControl.RenderTransform><TranslateTransform X="{Binding Tag,Source={StaticResource SplitOffsetA}}"/></ItemsControl.RenderTransform>
          </ItemsControl></Grid></DockPanel><TextBlock Text="—" AutomationProperties.Name="Sem linha correspondente neste lado" ToolTip="Sem linha correspondente neste lado" Foreground="{DynamicResource BcSecondary}"><TextBlock.Style><Style TargetType="TextBlock"><Setter Property="Visibility" Value="Collapsed"/><Style.Triggers><DataTrigger Binding="{Binding lineA}" Value="{x:Null}"><Setter Property="Visibility" Value="Visible"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock></Grid></DataTemplate></DataGridTemplateColumn.CellTemplate></DataGridTemplateColumn><DataGridTextColumn Header="EOL A" Binding="{Binding endingA}" Width="55"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Style.Triggers><DataTrigger Binding="{Binding eolOnly}" Value="True"><Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="ToolTip" Value="Somente a quebra de linha mudou"/><Setter Property="Foreground" Value="{DynamicResource BcAttentionText}"/></DataTrigger></Style.Triggers></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="B" Binding="{Binding lineB}" Width="40" CellStyle="{StaticResource BcSideBoundaryCell}" HeaderStyle="{StaticResource BcSideHeaderBStart}"/><DataGridTemplateColumn Header="REPOSITÓRIO B" HeaderStyle="{StaticResource BcSideHeaderB}" Width="SizeToCells" MinWidth="140"><DataGridTemplateColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Style.Triggers><DataTrigger Binding="{Binding toneB}" Value="Changed"><Setter Property="Foreground" Value="{DynamicResource BcAttentionText}"/><Setter Property="ToolTip" Value="Linha alterada; segmentos divergentes destacados"/></DataTrigger><DataTrigger Binding="{Binding toneB}" Value="Add"><Setter Property="Background" Value="{DynamicResource BcAdd}"/><Setter Property="Foreground" Value="{DynamicResource BcAddText}"/></DataTrigger></Style.Triggers></Style></DataGridTemplateColumn.CellStyle><DataGridTemplateColumn.CellTemplate><DataTemplate><Grid><DockPanel><TextBlock DockPanel.Dock="Left" Text="±" Margin="0,0,4,0" FontWeight="Bold" ToolTip="Linha alterada" AutomationProperties.Name="Linha alterada"><TextBlock.Style><Style TargetType="TextBlock"><Setter Property="Visibility" Value="Collapsed"/><Style.Triggers><DataTrigger Binding="{Binding toneB}" Value="Add"><Setter Property="Visibility" Value="Visible"/></DataTrigger><DataTrigger Binding="{Binding toneB}" Value="Changed"><Setter Property="Visibility" Value="Visible"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock><Grid ClipToBounds="True"><ItemsControl ItemsSource="{Binding segmentsB}" Style="{StaticResource DiffSegmentsStyle}" ItemTemplate="{StaticResource DiffSegmentTemplate}">
            <ItemsControl.RenderTransform><TranslateTransform X="{Binding Tag,Source={StaticResource SplitOffsetB}}"/></ItemsControl.RenderTransform>
          </ItemsControl></Grid></DockPanel><TextBlock Text="—" AutomationProperties.Name="Sem linha correspondente neste lado" ToolTip="Sem linha correspondente neste lado" Foreground="{DynamicResource BcSecondary}"><TextBlock.Style><Style TargetType="TextBlock"><Setter Property="Visibility" Value="Collapsed"/><Style.Triggers><DataTrigger Binding="{Binding lineB}" Value="{x:Null}"><Setter Property="Visibility" Value="Visible"/></DataTrigger></Style.Triggers></Style></TextBlock.Style></TextBlock></Grid></DataTemplate></DataGridTemplateColumn.CellTemplate></DataGridTemplateColumn><DataGridTextColumn Header="EOL B" Binding="{Binding endingB}" Width="55"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Style.Triggers><DataTrigger Binding="{Binding eolOnly}" Value="True"><Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="ToolTip" Value="Somente a quebra de linha mudou"/><Setter Property="Foreground" Value="{DynamicResource BcAttentionText}"/></DataTrigger></Style.Triggers></Style></DataGridTextColumn.CellStyle></DataGridTextColumn></DataGrid.Columns>
       </DataGrid></Grid>
       </DockPanel>
       <DataGrid Name="Unified" FontFamily="Consolas" Tag="Scroll" Visibility="Collapsed" SelectionMode="Extended" ClipboardCopyMode="None" AutomationProperties.Name="Comparação unificada">
        <DataGrid.RowStyle><Style TargetType="DataGridRow" BasedOn="{StaticResource {x:Type DataGridRow}}"><Style.Triggers><DataTrigger Binding="{Binding kind}" Value="Remove"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding kind}" Value="Add"><Setter Property="Background" Value="{DynamicResource BcAdd}"/><Setter Property="Foreground" Value="{DynamicResource BcAddText}"/></DataTrigger></Style.Triggers></Style></DataGrid.RowStyle>
        <DataGrid.Columns><DataGridTextColumn Header="A" Binding="{Binding lineA}" Width="40"/><DataGridTextColumn Header="B" Binding="{Binding lineB}" Width="40"/><DataGridTextColumn Header="Tipo" Binding="{Binding kindLabel}" Width="85"/><DataGridTemplateColumn Header="Texto" Width="SizeToCells" MinWidth="140"><DataGridTemplateColumn.CellTemplate><DataTemplate><ItemsControl ItemsSource="{Binding segments}" Style="{StaticResource DiffSegmentsStyle}" ItemTemplate="{StaticResource DiffSegmentTemplate}"/></DataTemplate></DataGridTemplateColumn.CellTemplate></DataGridTemplateColumn><DataGridTextColumn Header="EOL" Binding="{Binding ending}" Width="50"/></DataGrid.Columns>
       </DataGrid></Grid></DockPanel>
       <DockPanel Name="WordDiffPanel" Visibility="Collapsed">
        <StackPanel DockPanel.Dock="Top" Margin="4">
         <WrapPanel>
          <ComboBox Name="WordDiffSource" DisplayMemberPath="label" MinWidth="210" AutomationProperties.Name="Documento do diff Word"/>
          <TextBox Name="WordDiffQuery" MinWidth="150" AutomationProperties.Name="Pesquisar no texto Word"/>
          <Button Name="WordDiffPrevious" Content="← Anterior" AutomationProperties.Name="Alteração textual Word anterior"/>
          <Button Name="WordDiffNext" Content="Próxima →" AutomationProperties.Name="Próxima alteração textual Word"/>
         </WrapPanel>
         <TextBlock Name="WordDiffInfo" TextWrapping="Wrap" Margin="4" Foreground="{DynamicResource BcSecondary}" AutomationProperties.Name="Cobertura do diff Word"/>
        </StackPanel>
        <Grid><Canvas ClipToBounds="True" IsHitTestVisible="False" Margin="{Binding BorderThickness,ElementName=WordDiffRows}"><Border Name="WordDiffRowsDivider" Style="{StaticResource BcSideDivider}" Height="{Binding ActualHeight,RelativeSource={RelativeSource AncestorType=Canvas}}"/></Canvas><DataGrid Name="WordDiffRows" Background="Transparent" Tag="Wrap" CanUserReorderColumns="False" SelectionMode="Extended" ClipboardCopyMode="ExcludeHeader" AutomationProperties.Name="Texto Word lado a lado">
         <DataGrid.Columns>
          <DataGridTextColumn Header="Alteração" Binding="{Binding change}" Width="100"/>
          <DataGridTextColumn Header="Localização" Binding="{Binding location}" Width="160"/>
          <DataGridTemplateColumn Header="REPOSITÓRIO A" HeaderStyle="{StaticResource BcSideHeaderA}" Width="*" MinWidth="120" ClipboardContentBinding="{Binding a}" CellTemplate="{StaticResource WordCellA}"/>
          <DataGridTemplateColumn Header="REPOSITÓRIO B" HeaderStyle="{StaticResource BcSideHeaderBStart}" CellStyle="{StaticResource BcSideBoundaryCell}" Width="*" MinWidth="120" ClipboardContentBinding="{Binding b}" CellTemplate="{StaticResource WordCellB}"/>
         </DataGrid.Columns>
        </DataGrid></Grid>
       </DockPanel></Grid></DockPanel></TabItem>
     <TabItem Name="WordTab" Header="Documento Word" Visibility="Collapsed"><DockPanel>
       <StackPanel DockPanel.Dock="Top">
        <WrapPanel>
         <ComboBox Name="WordSource" DisplayMemberPath="label" MinWidth="210" AutomationProperties.Name="Documento Word"/>
         <ComboBox Name="WordMode" DisplayMemberPath="Label" SelectedValuePath="Key" MinWidth="220" AutomationProperties.Name="Modo de evidência Word"/>
         <TextBox Name="WordQuery" MinWidth="150" AutomationProperties.Name="Pesquisar evidências Word"/>
         <Button Name="WordPrevious" Content="← Anterior" AutomationProperties.Name="Diferença Word anterior"/>
         <Button Name="WordNext" Content="Próxima →" AutomationProperties.Name="Próxima diferença Word"/>
         <Button Name="WordCopy" Content="Copiar seleção"/>
         <Button Name="WordExport" Content="Exportar modo"/>
         <Button Name="WordExportAll" Content="Exportar integral"/>
        </WrapPanel>
        <TextBlock Name="WordInfo" Foreground="{DynamicResource BcSecondary}" TextWrapping="Wrap" Margin="4" AutomationProperties.Name="Cobertura e contagens Word"/>
       </StackPanel>
       <Grid Name="WordPreviewPanel" DockPanel.Dock="Bottom" Visibility="Collapsed" MaxHeight="160">
        <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
        <DockPanel Grid.Column="0"><TextBlock DockPanel.Dock="Top" Text="REPOSITÓRIO A" Style="{StaticResource BcSidePanelHeaderA}"/><Image Name="WordImageA" Stretch="Uniform" AutomationProperties.Name="Imagem Word do repositório A"/></DockPanel>
        <DockPanel Grid.Column="1"><TextBlock DockPanel.Dock="Top" Text="REPOSITÓRIO B" Style="{StaticResource BcSidePanelHeaderB}"/><Image Name="WordImageB" Stretch="Uniform" AutomationProperties.Name="Imagem Word do repositório B"/></DockPanel>
        <Border Grid.Column="1" HorizontalAlignment="Left" Style="{StaticResource BcSideDivider}"/>
       </Grid>
       <Grid><Canvas ClipToBounds="True" IsHitTestVisible="False" Margin="{Binding BorderThickness,ElementName=WordRows}"><Border Name="WordRowsDivider" Style="{StaticResource BcSideDivider}" Height="{Binding ActualHeight,RelativeSource={RelativeSource AncestorType=Canvas}}"/></Canvas><DataGrid Name="WordRows" Background="Transparent" Tag="Wrap" CanUserReorderColumns="False" SelectionMode="Extended" ClipboardCopyMode="ExcludeHeader" AutomationProperties.Name="Evidências do documento Word">
        <DataGrid.Columns>
         <DataGridTextColumn Header="Categoria" Binding="{Binding category}" Width="95"/>
         <DataGridTextColumn Header="Alteração" Binding="{Binding change}" Width="100"/>
         <DataGridTextColumn Header="Localização" Binding="{Binding location}" Width="160"/>
         <DataGridTemplateColumn Header="REPOSITÓRIO A" HeaderStyle="{StaticResource BcSideHeaderA}" Width="*" MinWidth="120" ClipboardContentBinding="{Binding a}" CellTemplate="{StaticResource WordCellA}"/>
         <DataGridTemplateColumn Header="REPOSITÓRIO B" HeaderStyle="{StaticResource BcSideHeaderBStart}" CellStyle="{StaticResource BcSideBoundaryCell}" Width="*" MinWidth="120" ClipboardContentBinding="{Binding b}" CellTemplate="{StaticResource WordCellB}"/>
        </DataGrid.Columns>
       </DataGrid></Grid>
     </DockPanel></TabItem>
     <TabItem Name="WorkbookTab" Header="Planilhas" Visibility="Collapsed"><TabItem.HeaderTemplate><DataTemplate><StackPanel Orientation="Horizontal"><Path Data="{StaticResource BcIconTable}" Width="13" Height="13" Stretch="Uniform" Stroke="{Binding Foreground,RelativeSource={RelativeSource AncestorType={x:Type TabItem}}}" StrokeThickness="1.5" Margin="0,0,6,0" VerticalAlignment="Center" IsHitTestVisible="False"/><TextBlock Text="{Binding}"/></StackPanel></DataTemplate></TabItem.HeaderTemplate><DockPanel>
       <ScrollViewer DockPanel.Dock="Top" MaxHeight="150" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><StackPanel><TextBlock Name="WorkbookNotice" TextWrapping="Wrap" Margin="4"/><WrapPanel><StackPanel Orientation="Horizontal"><ComboBox Name="WorkbookSource" DisplayMemberPath="label" Width="165" Margin="4" AutomationProperties.Name="Arquivo Excel"/><ComboBox Name="WorkbookSheet" DisplayMemberPath="label" SelectedValuePath="key" Width="150" Margin="4" AutomationProperties.Name="Planilha"/></StackPanel><StackPanel Orientation="Horizontal"><ComboBox Name="WorkbookCategory" DisplayMemberPath="Label" SelectedValuePath="Key" Width="245" Margin="4" AutomationProperties.Name="Categoria de diferenças Excel"/></StackPanel><StackPanel Orientation="Horizontal"><ComboBox Name="WorkbookCondition" DisplayMemberPath="Label" SelectedValuePath="Key" Width="120" Margin="4" AutomationProperties.Name="Condição da planilha"/><ComboBox Name="WorkbookSearchMode" DisplayMemberPath="Label" SelectedValuePath="Key" Width="115" Margin="4" AutomationProperties.Name="Modo de pesquisa Excel"/></StackPanel><StackPanel Orientation="Horizontal"><TextBox Name="WorkbookQuery" Width="145" Margin="4" AutomationProperties.Name="Pesquisar célula ou conteúdo"/><Button Name="WorkbookApply" Content="Filtrar" AutomationProperties.Name="Filtrar"/></StackPanel><StackPanel Orientation="Horizontal"><Button Name="WorkbookCellEvidence" Content="Evidência da célula" IsEnabled="False" ToolTip="Exibe todas as diferenças técnicas da célula selecionada" AutomationProperties.Name="Evidência da célula"/></StackPanel><StackPanel Orientation="Horizontal"><Button Name="WorkbookPrev" Content="← Pág. células" AutomationProperties.Name="Página anterior de diferenças de planilha"/><Button Name="WorkbookNext" Content="Pág. células →" AutomationProperties.Name="Próxima página de diferenças de planilha"/><TextBlock Name="WorkbookInfo" Foreground="{DynamicResource BcSecondary}" VerticalAlignment="Center"/></StackPanel></WrapPanel></StackPanel></ScrollViewer>
       <Grid><Canvas ClipToBounds="True" IsHitTestVisible="False" Margin="{Binding BorderThickness,ElementName=WorkbookRows}"><Border Name="WorkbookRowsDivider" Style="{StaticResource BcSideDivider}" Height="{Binding ActualHeight,RelativeSource={RelativeSource AncestorType=Canvas}}"/></Canvas><DataGrid Name="WorkbookRows" Background="Transparent" Tag="Wrap" CanUserReorderColumns="False" AutomationProperties.Name="Diferenças de planilha" SelectionMode="Single"><DataGrid.RowStyle><Style TargetType="DataGridRow" BasedOn="{StaticResource {x:Type DataGridRow}}"><Style.Triggers><DataTrigger Binding="{Binding condition}" Value="Different"><Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="Foreground" Value="{DynamicResource BcAttentionText}"/></DataTrigger><DataTrigger Binding="{Binding condition}" Value="OnlyA"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding condition}" Value="OnlyB"><Setter Property="Background" Value="{DynamicResource BcSelection}"/><Setter Property="Foreground" Value="{DynamicResource BcSelectionText}"/></DataTrigger><Trigger Property="IsSelected" Value="True"><Setter Property="FontWeight" Value="SemiBold"/></Trigger></Style.Triggers></Style></DataGrid.RowStyle><DataGrid.Columns><DataGridTextColumn Header="Planilha" Binding="{Binding sheet}" Width="100"/><DataGridTextColumn Header="Célula / parte" Binding="{Binding cell}" Width="120"/><DataGridTextColumn Header="Propriedade" Binding="{Binding propertyLabel}" Width="160"/><DataGridTemplateColumn Header="REPOSITÓRIO A" HeaderStyle="{StaticResource BcSideHeaderA}" ClipboardContentBinding="{Binding displayA}" Width="*"><DataGridTemplateColumn.CellTemplate><DataTemplate><StackPanel VerticalAlignment="Top"><ItemsControl ItemsSource="{Binding formulaSegmentsA}" Style="{StaticResource DiffSegmentsStyle}" ItemTemplate="{StaticResource WorkbookFormulaSegmentTemplate}"/><TextBlock Text="{Binding displayDetailA}" TextWrapping="Wrap"/></StackPanel></DataTemplate></DataGridTemplateColumn.CellTemplate></DataGridTemplateColumn><DataGridTemplateColumn Header="REPOSITÓRIO B" HeaderStyle="{StaticResource BcSideHeaderBStart}" CellStyle="{StaticResource BcSideBoundaryCell}" ClipboardContentBinding="{Binding displayB}" Width="*"><DataGridTemplateColumn.HeaderStyle><Style TargetType="DataGridColumnHeader" BasedOn="{StaticResource {x:Type DataGridColumnHeader}}"><Setter Property="BorderThickness" Value="3,0,0,1"/></Style></DataGridTemplateColumn.HeaderStyle><DataGridTemplateColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="BorderBrush" Value="{DynamicResource BcDivider}"/><Setter Property="BorderThickness" Value="3,0,0,0"/></Style></DataGridTemplateColumn.CellStyle><DataGridTemplateColumn.CellTemplate><DataTemplate><StackPanel VerticalAlignment="Top"><ItemsControl ItemsSource="{Binding formulaSegmentsB}" Style="{StaticResource DiffSegmentsStyle}" ItemTemplate="{StaticResource WorkbookFormulaSegmentTemplate}"/><TextBlock Text="{Binding displayDetailB}" TextWrapping="Wrap"/></StackPanel></DataTemplate></DataGridTemplateColumn.CellTemplate></DataGridTemplateColumn><DataGridTextColumn Header="Condição" Binding="{Binding conditionLabel}" Width="90"/></DataGrid.Columns></DataGrid></Grid>
      </DockPanel></TabItem>
      <TabItem Name="ImageTab" Header="Imagem" Visibility="Collapsed"><TabItem.HeaderTemplate><DataTemplate><StackPanel Orientation="Horizontal"><Path Data="{StaticResource BcIconImage}" Width="13" Height="13" Stretch="Uniform" Stroke="{Binding Foreground,RelativeSource={RelativeSource AncestorType={x:Type TabItem}}}" StrokeThickness="1.5" Margin="0,0,6,0" VerticalAlignment="Center" IsHitTestVisible="False"/><TextBlock Text="{Binding}"/></StackPanel></DataTemplate></TabItem.HeaderTemplate><DockPanel><StackPanel DockPanel.Dock="Top"><ComboBox Name="ImageSource" DisplayMemberPath="label" AutomationProperties.Name="Imagem capturada" Margin="8,4"/><TextBlock Name="ImageNotice" TextWrapping="Wrap" Margin="8" Foreground="{DynamicResource BcSecondary}"/></StackPanel><Grid><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="6"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions><GridSplitter Style="{StaticResource BcSideSplitter}" Grid.Column="1" HorizontalAlignment="Stretch" VerticalAlignment="Stretch" ResizeDirection="Columns" ResizeBehavior="PreviousAndNext" AutomationProperties.Name="Redimensionar comparação de imagens"/><DockPanel Margin="6"><TextBlock Name="ImageLabelA" AutomationProperties.Name="Estado da imagem do repositório A" Style="{StaticResource BcSidePanelHeaderA}" DockPanel.Dock="Top" TextWrapping="Wrap"/><StackPanel DockPanel.Dock="Top" Margin="0,4,0,8"><TextBox Name="ImagePropertiesA" AutomationProperties.Name="Propriedades técnicas da imagem A" IsReadOnly="True" MaxHeight="90" VerticalScrollBarVisibility="Auto" TextWrapping="Wrap" Foreground="{DynamicResource BcSecondary}" ToolTipService.ShowDuration="30000"/><TextBlock Name="ImageWarningA" TextWrapping="Wrap" Foreground="{DynamicResource BcRemoveText}" FontWeight="SemiBold" Visibility="Collapsed"/></StackPanel><ScrollViewer HorizontalScrollBarVisibility="Auto" VerticalScrollBarVisibility="Auto" AutomationProperties.Name="Visualização da imagem A"><Image Name="ImageA" Stretch="None" StretchDirection="DownOnly" HorizontalAlignment="Center" VerticalAlignment="Center" AutomationProperties.Name="Imagem capturada do repositório A"/></ScrollViewer></DockPanel><DockPanel Grid.Column="2" Margin="6"><TextBlock Name="ImageLabelB" AutomationProperties.Name="Estado da imagem do repositório B" Style="{StaticResource BcSidePanelHeaderB}" DockPanel.Dock="Top" TextWrapping="Wrap"/><StackPanel DockPanel.Dock="Top" Margin="0,4,0,8"><TextBox Name="ImagePropertiesB" AutomationProperties.Name="Propriedades técnicas da imagem B" IsReadOnly="True" MaxHeight="90" VerticalScrollBarVisibility="Auto" TextWrapping="Wrap" Foreground="{DynamicResource BcSecondary}" ToolTipService.ShowDuration="30000"/><TextBlock Name="ImageWarningB" TextWrapping="Wrap" Foreground="{DynamicResource BcRemoveText}" FontWeight="SemiBold" Visibility="Collapsed"/></StackPanel><ScrollViewer HorizontalScrollBarVisibility="Auto" VerticalScrollBarVisibility="Auto" AutomationProperties.Name="Visualização da imagem B"><Image Name="ImageB" Stretch="None" StretchDirection="DownOnly" HorizontalAlignment="Center" VerticalAlignment="Center" AutomationProperties.Name="Imagem capturada do repositório B"/></ScrollViewer></DockPanel></Grid></DockPanel></TabItem>
      <TabItem Name="ConfirmedMatchesTab" Header="Correspondências" Visibility="Collapsed"><TabItem.HeaderTemplate><DataTemplate><StackPanel Orientation="Horizontal"><Path Data="{StaticResource BcIconSearch}" Width="13" Height="13" Stretch="Uniform" Stroke="{Binding Foreground,RelativeSource={RelativeSource AncestorType={x:Type TabItem}}}" StrokeThickness="1.5" Margin="0,0,6,0" VerticalAlignment="Center" IsHitTestVisible="False"/><TextBlock Text="{Binding}"/></StackPanel></DataTemplate></TabItem.HeaderTemplate><DockPanel><TextBlock Name="ConfirmedMatchesNotice" DockPanel.Dock="Top" TextWrapping="Wrap" Margin="8" Foreground="{DynamicResource BcSecondary}"/><StackPanel DockPanel.Dock="Top" Orientation="Horizontal" Margin="8,0,8,4"><Button Name="MatchesPrev" Content="← Pág. registros" AutomationProperties.Name="Página anterior de correspondências" IsEnabled="False"/><Button Name="MatchesNext" Content="Pág. registros →" AutomationProperties.Name="Próxima página de correspondências" IsEnabled="False" Margin="6,0,0,0"/><TextBlock Name="MatchesPage" Foreground="{DynamicResource BcSecondary}" Margin="8,0,0,0" VerticalAlignment="Center"/></StackPanel><DataGrid Name="ConfirmedMatches" AutomationProperties.Name="Campos confirmados pela investigação"><DataGrid.Columns><DataGridTextColumn Header="Lado" Binding="{Binding side}" Width="55"/><DataGridTextColumn Header="Documento" Binding="{Binding path}" Width="180"/><DataGridTextColumn Header="Registro / posição" Binding="{Binding record}" Width="115"/><DataGridTextColumn Header="Campo" Binding="{Binding field}" Width="175"/><DataGridTextColumn Header="Evidência" Binding="{Binding value}" Width="*" MinWidth="120"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding value}"/><Setter Property="ToolTipService.ShowDuration" Value="30000"/><Style.Triggers><DataTrigger Binding="{Binding highlight}" Value="True"><Setter Property="Background" Value="{DynamicResource BcMatch}"/><Setter Property="Foreground" Value="{DynamicResource BcMatchText}"/><Setter Property="FontWeight" Value="SemiBold"/></DataTrigger><DataTrigger Binding="{Binding versionChanged}" Value="True"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding versionMatch}" Value="True"><Setter Property="Background" Value="{DynamicResource BcMatch}"/><Setter Property="Foreground" Value="{DynamicResource BcMatchText}"/></DataTrigger><MultiDataTrigger><MultiDataTrigger.Conditions><Condition Binding="{Binding versionMatch}" Value="True"/><Condition Binding="{Binding versionChanged}" Value="True"/></MultiDataTrigger.Conditions><Setter Property="BorderBrush" Value="{DynamicResource BcRemoveText}"/><Setter Property="BorderThickness" Value="2"/></MultiDataTrigger><Trigger Property="IsSelected" Value="True"><Setter Property="FontWeight" Value="SemiBold"/></Trigger></Style.Triggers></Style></DataGridTextColumn.CellStyle></DataGridTextColumn></DataGrid.Columns></DataGrid></DockPanel></TabItem><TabItem Name="OverviewTab" Header="Resumo"><TabItem.HeaderTemplate><DataTemplate><StackPanel Orientation="Horizontal"><Path Data="{StaticResource BcIconResults}" Width="13" Height="13" Stretch="Uniform" Stroke="{Binding Foreground,RelativeSource={RelativeSource AncestorType={x:Type TabItem}}}" StrokeThickness="1.5" Margin="0,0,6,0" VerticalAlignment="Center" IsHitTestVisible="False"/><TextBlock Text="{Binding}"/></StackPanel></DataTemplate></TabItem.HeaderTemplate><TextBox Name="Overview" AutomationProperties.Name="Resumo da evidência" IsReadOnly="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" AcceptsReturn="True" HorizontalScrollBarVisibility="Auto"/></TabItem>
     <TabItem Name="MembersTab" Header="Conteúdo ZIP" Visibility="Collapsed"><TabItem.HeaderTemplate><DataTemplate><StackPanel Orientation="Horizontal"><Path Data="{StaticResource BcIconZip}" Width="13" Height="13" Stretch="Uniform" Stroke="{Binding Foreground,RelativeSource={RelativeSource AncestorType={x:Type TabItem}}}" StrokeThickness="1.5" Margin="0,0,6,0" VerticalAlignment="Center" IsHitTestVisible="False"/><TextBlock Text="{Binding}"/></StackPanel></DataTemplate></TabItem.HeaderTemplate><DockPanel><ScrollViewer DockPanel.Dock="Top" MaxHeight="120" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><WrapPanel Margin="0,4"><StackPanel Orientation="Horizontal"><TextBox Name="MemberQuery" Width="190" Margin="4" AutomationProperties.Name="Pesquisar caminho interno ZIP"/><ComboBox Name="MemberCondition" DisplayMemberPath="Label" SelectedValuePath="Key" Width="120" Margin="4" AutomationProperties.Name="Condição do membro ZIP"/></StackPanel><StackPanel Orientation="Horizontal"><Button Name="MemberApply" Content="Filtrar" AutomationProperties.Name="Filtrar"/><Button Name="MemberPrev" Content="← Página ZIP" AutomationProperties.Name="Página anterior de membros ZIP"/><Button Name="MemberNext" Content="Página ZIP →" AutomationProperties.Name="Próxima página de membros ZIP"/><TextBlock Name="MemberInfo" Foreground="{DynamicResource BcSecondary}" VerticalAlignment="Center"/></StackPanel></WrapPanel></ScrollViewer><StackPanel DockPanel.Dock="Top" Margin="4"><WrapPanel><Button Name="MemberPreviousItem" Content="← Membro" ToolTip="Membro anterior na página atual" IsEnabled="False" AutomationProperties.Name="← Membro"/><Button Name="MemberNextItem" Content="Membro →" ToolTip="Próximo membro na página atual" IsEnabled="False" AutomationProperties.Name="Membro →"/><Button Name="MemberOpenDiff" Content="Abrir diff do membro" IsEnabled="False" ToolTip="Selecionar seção de diff já capturada deste membro" AutomationProperties.Name="Abrir diff do membro"/><Button Name="MemberOpenWorkbook" Content="Planilha do membro" IsEnabled="False" AutomationProperties.Name="Abrir planilha capturada do membro"/><Button Name="MemberOpenImage" Content="Imagem do membro" IsEnabled="False" AutomationProperties.Name="Abrir imagem capturada do membro"/><Button Name="MemberOpenPackage" Content="Abrir ZIP interno" Visibility="Collapsed" AutomationProperties.Name="Abrir membros observados do ZIP interno"/><Button Name="MemberBackPackage" Content="Voltar ao pacote" IsEnabled="False" AutomationProperties.Name="Limpar seleção do membro e voltar ao pacote"/></WrapPanel><TextBox Name="MemberContext" AutomationProperties.Name="Pacote e membro selecionado (caminho integral)" IsReadOnly="True" BorderThickness="0" HorizontalScrollBarVisibility="Auto" TextWrapping="NoWrap" ToolTip="{Binding Text,RelativeSource={RelativeSource Self}}" VerticalAlignment="Center"/></StackPanel><Grid><Grid.RowDefinitions><RowDefinition Height="*" MinHeight="60"/><RowDefinition Height="5"/><RowDefinition Height="*" MinHeight="60"/></Grid.RowDefinitions>
       <DataGrid Name="Members" AutomationProperties.Name="Entradas do ZIP"><DataGrid.Columns><DataGridTextColumn Header="Entrada" Binding="{Binding path}" Width="*" MinWidth="100"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip"><Setter.Value><ToolTip MaxWidth="720"><TextBlock Text="{Binding PlacementTarget.DataContext.path,RelativeSource={RelativeSource AncestorType={x:Type ToolTip}}}" TextWrapping="Wrap"/></ToolTip></Setter.Value></Setter><Setter Property="ToolTipService.ShowDuration" Value="30000"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Papel" Binding="{Binding roleLabel}" Width="110"/><DataGridTextColumn Header="Condição" Binding="{Binding conditionLabel}" Width="135">
      <DataGridTextColumn.ElementStyle><Style TargetType="TextBlock">
        <Setter Property="Padding" Value="4,2"/><Setter Property="TextTrimming" Value="CharacterEllipsis"/>
        <Setter Property="ToolTip" Value="{Binding conditionLabel}"/>
        <Setter Property="AutomationProperties.Name" Value="{Binding conditionLabel}"/>
        <Setter Property="Background" Value="{DynamicResource BcAttention}"/><Setter Property="Foreground" Value="{DynamicResource BcAttentionText}"/>
        <Style.Triggers><DataTrigger Binding="{Binding condition}" Value="Equal"><Setter Property="Background" Value="{DynamicResource BcAdd}"/><Setter Property="Foreground" Value="{DynamicResource BcAddText}"/></DataTrigger><DataTrigger Binding="{Binding condition}" Value="Different"><Setter Property="Background" Value="{DynamicResource BcRemove}"/><Setter Property="Foreground" Value="{DynamicResource BcRemoveText}"/></DataTrigger><DataTrigger Binding="{Binding condition}" Value="OnlyA"><Setter Property="Background" Value="{DynamicResource BcSideA}"/><Setter Property="Foreground" Value="{DynamicResource BcSideAText}"/></DataTrigger><DataTrigger Binding="{Binding condition}" Value="OnlyB"><Setter Property="Background" Value="{DynamicResource BcSideB}"/><Setter Property="Foreground" Value="{DynamicResource BcSideBText}"/></DataTrigger></Style.Triggers>
      </Style></DataGridTextColumn.ElementStyle>
    </DataGridTextColumn><DataGridTextColumn Header="Tamanho A" Binding="{Binding ViewerSizeA}" SortMemberPath="SizeA" Width="100"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding ViewerBytesA}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Tamanho B" Binding="{Binding ViewerSizeB}" SortMemberPath="SizeB" Width="100"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding ViewerBytesB}"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn></DataGrid.Columns></DataGrid>
       <GridSplitter Grid.Row="1" VerticalAlignment="Stretch" HorizontalAlignment="Stretch" Background="{DynamicResource BcDivider}" ResizeDirection="Rows" ResizeBehavior="PreviousAndNext" AutomationProperties.Name="Redimensionar navegador de membros ZIP"/><TextBox Name="MemberEvidence" Grid.Row="2" AutomationProperties.Name="Evidência da entrada ZIP" IsReadOnly="True" FontFamily="Consolas" TextWrapping="NoWrap" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" AcceptsReturn="True"/></Grid></DockPanel></TabItem>
     <TabItem Name="StructureTab" Header="Estrutura XML" Visibility="Collapsed"><TabItem.HeaderTemplate><DataTemplate><StackPanel Orientation="Horizontal"><Path Data="{StaticResource BcIconCode}" Width="13" Height="13" Stretch="Uniform" Stroke="{Binding Foreground,RelativeSource={RelativeSource AncestorType={x:Type TabItem}}}" StrokeThickness="1.5" Margin="0,0,6,0" VerticalAlignment="Center" IsHitTestVisible="False"/><TextBlock Text="{Binding}"/></StackPanel></DataTemplate></TabItem.HeaderTemplate><TextBox Name="Structure" AutomationProperties.Name="Estrutura XML e comentários" IsReadOnly="True" TextWrapping="NoWrap" HorizontalScrollBarVisibility="Auto" VerticalScrollBarVisibility="Auto" AcceptsReturn="True"/></TabItem><TabItem Name="UuidTab" Header="UUID" Visibility="Collapsed"><TabItem.HeaderTemplate><DataTemplate><StackPanel Orientation="Horizontal"><Path Data="{StaticResource BcIconLayers}" Width="13" Height="13" Stretch="Uniform" Stroke="{Binding Foreground,RelativeSource={RelativeSource AncestorType={x:Type TabItem}}}" StrokeThickness="1.5" Margin="0,0,6,0" VerticalAlignment="Center" IsHitTestVisible="False"/><TextBlock Text="{Binding}"/></StackPanel></DataTemplate></TabItem.HeaderTemplate><DockPanel>
       <ScrollViewer DockPanel.Dock="Top" MaxHeight="120" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><WrapPanel Margin="0,4"><StackPanel Orientation="Horizontal"><TextBlock Text="Valor, campo ou posição" Foreground="{DynamicResource BcText}" VerticalAlignment="Center"/><TextBox Name="UuidQuery" Width="175" Margin="4" AutomationProperties.Name="Pesquisar UUID"/></StackPanel><StackPanel Orientation="Horizontal"><ComboBox Name="UuidSide" Width="85" DisplayMemberPath="Label" SelectedValuePath="Key" Margin="4" AutomationProperties.Name="Lado UUID"/><ComboBox Name="UuidResolution" Width="160" DisplayMemberPath="Label" SelectedValuePath="Key" Margin="4" AutomationProperties.Name="Resolução candidata"/></StackPanel><StackPanel Orientation="Horizontal"><Button Name="UuidApply" Content="Filtrar" AutomationProperties.Name="Filtrar"/><Button Name="UuidPrev" Content="← Pág. UUID" AutomationProperties.Name="Página anterior de UUID"/><Button Name="UuidNext" Content="Pág. UUID →" AutomationProperties.Name="Próxima página de UUID"/><TextBlock Name="UuidInfo" Foreground="{DynamicResource BcSecondary}" VerticalAlignment="Center"/></StackPanel></WrapPanel></ScrollViewer>
       <TextBlock DockPanel.Dock="Top" Foreground="{DynamicResource BcSecondary}" Text="Ocorrências literais candidatas; não são erros nem pareamento de arquivos." TextWrapping="Wrap" Margin="4"/>
       <DataGrid Name="UuidRows" AutomationProperties.Name="Inventário de UUIDs" IsReadOnly="True" AutoGenerateColumns="False" EnableRowVirtualization="True"><DataGrid.Columns><DataGridTextColumn Header="Lado" Binding="{Binding side}" Width="48"/><DataGridTextColumn Header="Campo" Binding="{Binding name}" Width="110"/><DataGridTextColumn Header="Valor" Binding="{Binding value}" Width="*"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding value}"/><Setter Property="ToolTipService.ShowDuration" Value="30000"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Posição" Binding="{Binding position}" Width="125"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding position}"/><Setter Property="ToolTipService.ShowDuration" Value="30000"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Contexto" Binding="{Binding ownerPosition}" Width="125"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding ownerPosition}"/><Setter Property="ToolTipService.ShowDuration" Value="30000"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn><DataGridTextColumn Header="Resolução" Binding="{Binding resolutionLabel}" Width="95"/><DataGridTextColumn Header="Declarações" Binding="{Binding declarationCount}" Width="85"/><DataGridTextColumn Header="Declaração única" Binding="{Binding uniqueDeclarationPosition}" Width="125"><DataGridTextColumn.CellStyle><Style TargetType="DataGridCell" BasedOn="{StaticResource BcEvidenceCell}"><Setter Property="ToolTip" Value="{Binding uniqueDeclarationPosition}"/><Setter Property="ToolTipService.ShowDuration" Value="30000"/></Style></DataGridTextColumn.CellStyle></DataGridTextColumn></DataGrid.Columns></DataGrid>
     </DockPanel></TabItem><TabItem Name="RawTab" Header="Evidência JSON"><TabItem.HeaderTemplate><DataTemplate><StackPanel Orientation="Horizontal"><Path Data="{StaticResource BcIconCode}" Width="13" Height="13" Stretch="Uniform" Stroke="{Binding Foreground,RelativeSource={RelativeSource AncestorType={x:Type TabItem}}}" StrokeThickness="1.5" Margin="0,0,6,0" VerticalAlignment="Center" IsHitTestVisible="False"/><TextBlock Text="{Binding}"/></StackPanel></DataTemplate></TabItem.HeaderTemplate><DockPanel><StackPanel DockPanel.Dock="Top" Margin="4"><WrapPanel><ComboBox Name="RawSource" DisplayMemberPath="label" Width="240" Margin="4" AutomationProperties.Name="Origem da evidência JSON"/><Button Name="RawPrev" Content="← Pág. JSON" AutomationProperties.Name="Página anterior do JSON" IsEnabled="False"/><Button Name="RawNext" Content="Pág. JSON →" AutomationProperties.Name="Próxima página do JSON" IsEnabled="False"/><TextBox Name="RawPage" Width="75" Margin="4" AutomationProperties.Name="Número da página JSON"/><Button Name="RawGo" Content="Ir à página" IsEnabled="False" AutomationProperties.Name="Ir à página"/></WrapPanel><TextBlock Name="RawInfo" Foreground="{DynamicResource BcSecondary}" TextWrapping="Wrap" Margin="4"/></StackPanel><TextBox Name="Raw" AutomationProperties.Name="Evidência JSON integral" IsReadOnly="True" TextWrapping="NoWrap" FontFamily="Consolas" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" AcceptsReturn="True"/></DockPanel></TabItem>
    </TabControl>
   </DockPanel></Border>
  </Grid>
    <Popup Name="SessionDetailsPopup" Placement="Bottom" PlacementTarget="{Binding ElementName=ToggleSessionDetails}" StaysOpen="False" AllowsTransparency="True" IsOpen="{Binding IsExpanded,ElementName=SessionDetails,Mode=TwoWay}">
     <Border VerticalAlignment="Top" HorizontalAlignment="Left" Width="445" Background="{DynamicResource BcSurface}" BorderBrush="{DynamicResource BcDivider}" BorderThickness="1" CornerRadius="6" Padding="5" Margin="0,1" Visibility="{Binding Visibility,ElementName=SessionDetails}">
       <Expander Name="SessionDetails" Header="Detalhes da sessão" IsExpanded="False"><Expander.Style><Style TargetType="Expander"><Setter Property="Visibility" Value="Collapsed"/><Style.Triggers><Trigger Property="IsExpanded" Value="True"><Setter Property="Visibility" Value="Visible"/></Trigger></Style.Triggers></Style></Expander.Style>
      <Expander.Template><ControlTemplate TargetType="Expander">
        <ContentPresenter x:Name="SessionDetailBody" Visibility="Collapsed" TextElement.Foreground="{DynamicResource BcText}"/>
        <ControlTemplate.Triggers><Trigger Property="IsExpanded" Value="True"><Setter TargetName="SessionDetailBody" Property="Visibility" Value="Visible"/></Trigger></ControlTemplate.Triggers>
      </ControlTemplate></Expander.Template><StackPanel><DockPanel Margin="4"><Button DockPanel.Dock="Right" Name="CopySessionDetails" Content="Copiar detalhes" AutomationProperties.Name="Copiar detalhes da sessão"/><TextBlock Name="SessionDetailsTitle" Text="Detalhes da sessão" FontWeight="SemiBold" VerticalAlignment="Center"/></DockPanel><TextBlock Name="Summary" Visibility="Collapsed" TextWrapping="Wrap" Foreground="{DynamicResource BcSecondary}" Margin="4,2"/><ScrollViewer Name="SessionDetailScroll" MaxHeight="110" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><TextBox Name="Roots" IsReadOnly="True" TextWrapping="Wrap" Margin="4" AutomationProperties.Name="Detalhes da sessão selecionáveis"/></ScrollViewer></StackPanel></Expander>
     </Border>
    </Popup>
    <Popup Name="ViewActionsPopup" Placement="Bottom" PlacementTarget="{Binding ElementName=ShowViewActions}" StaysOpen="False" AllowsTransparency="True">
      <Border Background="{DynamicResource BcSurface}" BorderBrush="{DynamicResource BcDivider}" BorderThickness="1" CornerRadius="5" Padding="5">
        <StackPanel><TextBlock Text="Visualização" Margin="6,4" FontWeight="SemiBold"/><Button Name="ToggleListWide" Content="Lista ampla" ToolTip="Ampliar lista de arquivos" AutomationProperties.Name="Lista ampla"/><Button Name="ToggleSidebar" Content="Recolher arquivos" ToolTip="Ocultar ou restaurar a navegação" AutomationProperties.Name="Recolher arquivos"/><Button Name="ToggleFocus" Content="Expandir visualização" ToolTip="F11: alternar modo foco; Esc: restaurar" AutomationProperties.Name="Expandir visualização"/></StackPanel>
      </Border>
    </Popup>
    <Popup Name="AdvancedPopup" Placement="Bottom" PlacementTarget="{Binding ElementName=ShowAdvanced}" StaysOpen="False" AllowsTransparency="True">
      <Border Name="AdvancedPanel" VerticalAlignment="Top" Margin="0,3" MaxWidth="600" CornerRadius="5" Visibility="Collapsed" Background="{DynamicResource BcSurface}" BorderBrush="{DynamicResource BcDivider}" BorderThickness="1" Padding="4"><DockPanel><Button Name="CloseAdvanced" DockPanel.Dock="Top" HorizontalAlignment="Right" Content="Fechar" AutomationProperties.Name="Fechar filtros avançados"/><ScrollViewer Name="AdvancedFilterScroll" MaxHeight="110" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><WrapPanel><StackPanel Orientation="Horizontal"><TextBlock Text="Arquivos • tipo" VerticalAlignment="Center"/><ComboBox Name="ContentKind" ToolTip="Tipo de conteúdo identificado na sessão, sem nova varredura." DisplayMemberPath="Label" SelectedValuePath="Key" AutomationProperties.Name="Tipo de conteúdo" Width="200" Margin="6,0"/></StackPanel><StackPanel Orientation="Horizontal"><TextBlock Text="Pesquisa • campo e modo" VerticalAlignment="Center"/><ComboBox AutomationProperties.Name="Campo da pesquisa global" Name="SearchField" ToolTip="Pesquisar caminho completo ou apenas nome." Width="125" Margin="4,0"/><ComboBox AutomationProperties.Name="Modo da pesquisa global" Name="SearchMode" ToolTip="Modo de correspondência do texto no campo escolhido." Width="115" Margin="4,0"/></StackPanel><StackPanel Orientation="Horizontal"><CheckBox Name="CaseSensitive" ToolTip="Considerar diferenças entre letras maiúsculas e minúsculas." Content="Distinguir caixa" VerticalAlignment="Center" Margin="4,0"/><CheckBox Name="IncompleteOnly" ToolTip="Exibir somente registros com cobertura incompleta." Content="Cobertura: somente incompletas" VerticalAlignment="Center" Margin="6,0"/></StackPanel></WrapPanel></ScrollViewer></DockPanel></Border>
    </Popup>
    <Popup Name="ExportPopup" Placement="Bottom" PlacementTarget="{Binding ElementName=ShowExports}" StaysOpen="False" AllowsTransparency="True">
      <Border Background="{DynamicResource BcSurface}" BorderBrush="{DynamicResource BcDivider}" BorderThickness="1" CornerRadius="5" Padding="5"><StackPanel Name="ExportPanel" Background="{DynamicResource BcSurface}" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,1" Visibility="Collapsed"><TextBlock Text="Exportações da sessão" FontWeight="SemiBold" Margin="6,4"/><Button Name="Export" Content="Exportar ZIP" AutomationProperties.Name="Exportar ZIP"/><Button Name="ExportCsvAll" Content="CSV · todos os resultados"/><Button Name="ExportCsvFiltered" Content="CSV · filtros ativos"/><Button Name="ExportList" Content="Exportar lista TXT" AutomationProperties.Name="Exportar lista TXT"/><Button Name="OpenExport" Content="Abrir pasta exportada" IsEnabled="False" AutomationProperties.Name="Abrir pasta exportada"/></StackPanel></Border>
    </Popup>
    <Grid Panel.ZIndex="5" Visibility="{Binding Visibility,ElementName=FilterBar}">


   </Grid>
  </Grid>
</DockPanel></DockPanel>
</Window>
'@
    $reader=[Xml.XmlReader]::Create([IO.StringReader]::new((Expand-BcViewerXaml $xaml)))
    try{$window=[Windows.Markup.XamlReader]::Load($reader)}finally{$reader.Dispose()}
    $window.Title += ' · ' + (Get-BcVersionLabel)
    Set-BcViewerTheme $window $false
    $controls=@{}
    foreach($name in @('Roots','Summary','Category','ContentKind','Query','Apply','Status','Previous','Next','PageInfo','Files','Selected','Sections','Mode','DiffPrev','DiffNext','DiffInfo','Split','Unified','Raw','RawTab','RawSource','RawPrev','RawNext','RawPage','RawGo','RawInfo','Export','BrowseRoot','BrowseUp','Directory','FolderMode','ChangePrev','ChangeNext','Folders','Overview','Members','MemberEvidence','MembersTab','MemberQuery','MemberCondition','MemberApply','MemberPrev','MemberNext','MemberInfo','DiffQuery','DiffFind','FilterHighlights','FoldContext','CopyLine','IncompleteOnly','IncompleteDiagnostics','SessionNotice','StructureTab','Structure','EvidenceTabs','OverviewTab','ConfirmedMatchesTab','ConfirmedMatches','ConfirmedMatchesNotice','MatchesPrev','MatchesNext','MatchesPage','NoDiff','UuidTab','UuidQuery','UuidSide','UuidResolution','UuidApply','UuidPrev','UuidNext','UuidInfo','UuidRows','OpenExport','PackageFilter','ReviewFilter','InvestigationFilterPanel','InvestigationFilter','SearchField','SearchMode','CaseSensitive','ClearFilters','ExportList','ExportCsvAll','ExportCsvFiltered','WorkbookTab','WorkbookNotice','WorkbookSource','WorkbookSheet','WorkbookCategory','WorkbookCondition','WorkbookSearchMode','WorkbookQuery','WorkbookApply','WorkbookCellEvidence','WorkbookPrev','WorkbookNext','WorkbookInfo','WorkbookRows','ToggleSidebar','ToggleFocus','HeaderDetails','GlobalFilters','FileColumn','DividerColumn','EvidenceColumn','NavigationPanel','PanelDivider','EvidencePanel','WrapLines','ZoomOut','ZoomReset','ZoomIn','FilterBar','FilterInfo','ReviewNotice','ReviewInfo','SectionPrev','SectionNext','SectionPosition','MarkReviewed','ImageTab','ImageSource','ImageNotice','ImageLabelA','ImageLabelB','ImagePropertiesA','ImagePropertiesB','ImageWarningA','ImageWarningB','ImageA','ImageB','ThemeToggle','ToggleListWide','ColumnChooser','FitColumns','ShowAdvanced','AdvancedPanel','ShowExports','ExportPanel','FolderTreePanel','DiffToolbar','DiffTab','MemberContext','MemberOpenDiff','EvidenceFontPanel','MemberPreviousItem','MemberNextItem','MemberOpenWorkbook','MemberOpenImage','MemberOpenPackage','MemberBackPackage')){
        $controls[$name]=$window.FindName($name)
        if($null -eq $controls[$name]){throw "Missing viewer control: $name"}
    }
    foreach($wordControl in @('WordTab','WordSource','WordMode','WordQuery','WordPrevious','WordNext','WordCopy','WordExport','WordExportAll','WordInfo','WordRows','WordPreviewPanel','WordImageA','WordImageB','DiffNativeContent','WordDiffToggle','WordDiffPanel','WordDiffSource','WordDiffQuery','WordDiffPrevious','WordDiffNext','WordDiffInfo','WordDiffRows')){
        $controls[$wordControl]=$window.FindName($wordControl)
        if($null -eq $controls[$wordControl]){throw "Missing Word viewer control: $wordControl"}
    }
    $controls.FilePathMenu=$window.FindResource('FilePathMenu')
    $memberPathMenu=[Windows.Controls.ContextMenu]::new()
    foreach($label in @('Copiar caminho lógico do membro','Copiar ZIP físico A','Copiar ZIP físico B','Copiar caminhos ZIP físicos A e B')){$item=[Windows.Controls.MenuItem]::new();$item.Header=$label;[void]$memberPathMenu.Items.Add($item)}
    $controls.Members.ContextMenu=$memberPathMenu
    $fullHeaders=@{'Corr.'='Correspondências';'ZIP'='Condição do conteúdo ZIP';'Incompleto'='Cobertura de análise incompleta';'EOL'='Terminador de linha';'EOL A'='Terminador de linha do repositório A';'EOL B'='Terminador de linha do repositório B'}
    $headerType=[Windows.Controls.Primitives.DataGridColumnHeader]
    foreach($grid in @($controls.Files,$controls.Split,$controls.Unified,$controls.WordDiffRows,$controls.WordRows,$controls.WorkbookRows,$controls.Members,$controls.UuidRows,$controls.ConfirmedMatches)){
        foreach($column in $grid.Columns){
            $header=[string]$column.Header
            $hint=if($fullHeaders.ContainsKey($header)){$fullHeaders[$header]}else{$header}
            if($header -ceq 'REPOSITÓRIO A'){$hint+=[Environment]::NewLine+$Session.initial.rootA}
            if($header -ceq 'REPOSITÓRIO B'){$hint+=[Environment]::NewLine+$Session.initial.rootB}
            $parentStyle=if($column.HeaderStyle){$column.HeaderStyle}else{$window.FindResource($headerType)}
            $headerStyle=[Windows.Style]::new($headerType,$parentStyle)
            [void]$headerStyle.Setters.Add([Windows.Setter]::new([Windows.FrameworkElement]::ToolTipProperty,$hint))
            $column.HeaderStyle=$headerStyle
        }
    }
    # The native headers and cells draw their own border. The line behind the
    # grid extends that same boundary through space with no realized rows.
    # Bind to column widths and the native scroller, without measuring layout.
    foreach($boundary in @(@('Split',3),@('WordDiffRows',3),@('WordRows',4),@('WorkbookRows',4))){
        $grid=$controls[$boundary[0]]
        $line=$window.FindName($boundary[0]+'Divider')
        $transforms=[Windows.Media.TransformGroup]::new()
        $mirror=[Windows.Media.ScaleTransform]::new(-1,1)
        $scroll=[Windows.Media.TranslateTransform]::new()
        $transforms.Children.Add($mirror)
        $transforms.Children.Add($scroll)
        $transforms.Children.Add([Windows.Media.ScaleTransform]::new(-1,1))
        for($i=0;$i -lt $boundary[1];$i++){
            $columnOffset=[Windows.Media.TranslateTransform]::new()
            $widthBinding=[Windows.Data.Binding]::new('ActualWidth')
            $widthBinding.Source=$grid.Columns[$i]
            [void][Windows.Data.BindingOperations]::SetBinding($columnOffset,[Windows.Media.TranslateTransform]::XProperty,$widthBinding)
            $transforms.Children.Add($columnOffset)
        }
        $line.RenderTransform=$transforms
        $grid.Add_Loaded({
            param($sender,$eventArgs)
            $nativeScroller=$sender.Template.FindName('DG_ScrollViewer',$sender)
            if($nativeScroller){
                $offsetBinding=[Windows.Data.Binding]::new('HorizontalOffset')
                $offsetBinding.Source=$nativeScroller
                [void][Windows.Data.BindingOperations]::SetBinding($scroll,[Windows.Media.TranslateTransform]::XProperty,$offsetBinding)
            }
        }.GetNewClosure())
    }
    $state=[pscustomobject]@{window=$window;offset=0;diffOffset=0;limit=100;total=0;diffTotal=0;directory='';changeIndex=-1;contextIndex=$null;splitFolded=$null;splitFull=$null;noTextDiffMessage='Selecione um arquivo para consultar a evidência.';package=$null;uuidOffset=0;uuidTotal=0;lastExportDirectory=$null;workbookOffset=0;workbookTotal=0;workbookQuery='';workbookSearchMode='Auto';workbookRefreshing=$false;appliedFilter=$null;memberEntries=@();memberParent='';memberContainer=$null;memberHistory=[Collections.Generic.Stack[object]]::new();restoringMemberPage=$false;memberOffset=0;memberTotal=0;memberQuery='';memberCondition='';sidebarHidden=$false;railHidden=$false;focusMode=$false;listWide=$false;layoutMode='Balanced';navigationWidth=[Windows.GridLength]::new(3,[Windows.GridUnitType]::Star);evidenceWidth=[Windows.GridLength]::new(7,[Windows.GridUnitType]::Star);evidenceFont=13.0;reviewRecordId=0;reviewed=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal);reviewedFiles=[Collections.Generic.HashSet[int]]::new();humanEligible=0;reviewRefresh=$false;loadingRecord=$false;selectedView=$null;matchesOffset=0;loadedDiffSection=$null;pagedDiffReady=$false;switchingDiffMode=$false;rawLoaded=$false;rawUpdating=$false;rawPageIndex=0;rawPageCount=0;structureLoaded=$false;uuidLoaded=$false;reviewableCount=0;memberPendingCount=0;memberWithoutText=0;exportListBusy=$false;resettingFilters=$false}
    $presentationMetrics=[pscustomobject]@{selections=0;selectionTotalMs=0.0;selectionMaxMs=0.0;storeReadMs=0.0;jsonParseMs=0.0;projectionMs=0.0;remainingUiMs=0.0;largestRawUtf16Chars=0;selectionAttempts=0;selectionFailures=0;lastSelectionFailurePhase='';lastSelectionFailureType='';lastSelectionRecordLogicalBytes=0L;lastSelectionProjectedBytes=0L;largestProjectedBytes=0L;rawTabReads=0;rawTabTotalMs=0.0;xmlTabLoads=0;xmlTabTotalMs=0.0;uuidTabLoads=0;uuidTabTotalMs=0.0;diffPagedReads=0;diffPagedTotalMs=0.0;diffPagedMaxMs=0.0}
    $window.FindName('OpenSelectedZip').Add_Click({
        if($controls.MembersTab.Visibility -eq 'Visible'){
            $controls.EvidenceTabs.SelectedItem=$controls.MembersTab
            [void]$controls.MemberQuery.Focus()
        }
    })
    $sideMetadata=$window.FindName('SideMetadata')
    foreach($metadataSide in @('A','B')){
        $field=$window.FindName('SideMetadata'+$metadataSide)
        $menu=[Windows.Controls.ContextMenu]::new()
        foreach($label in @('Copiar caminho completo','Copiar diretório','Copiar caminho relativo','Copiar nome do arquivo')){
            $item=[Windows.Controls.MenuItem]::new();$item.Header=$label;[void]$menu.Items.Add($item)
        }
        $both=[Windows.Controls.MenuItem]::new();$both.Header='Copiar caminhos completos A e B';[void]$menu.Items.Add($both)
        $menu.Add_Opened({
            param($sender,$e)
            $target=$sender.PlacementTarget;$side=[string]$target.Tag.side
            $full=[string]$target.Tag.full;$relative=[string]$target.Tag.relative
            $values=@($full,$(if($full){[IO.Path]::GetDirectoryName($full)}else{$null}),$relative,$(if($relative){[IO.Path]::GetFileName($relative)}else{$null}),[string]$target.Tag.both)
            for($n=0;$n -lt $sender.Items.Count;$n++){$sender.Items[$n].Tag=$values[$n];$sender.Items[$n].IsEnabled=-not [string]::IsNullOrWhiteSpace([string]$values[$n])}
        })
        foreach($item in $menu.Items){$item.Add_Click({param($sender,$e)
            if(-not $sender.IsEnabled){return}
            try{Write-BcViewerClipboard ([string]$sender.Tag);$controls.Status.Text='Informação copiada para a área de transferência.'}catch{$controls.Status.Text='Falha ao copiar informação: '+$_.Exception.Message}
        })}
        $field.ContextMenu=$menu
        $field.Add_PreviewMouseRightButtonDown({param($sender,$e)
            $sender.Tag=[pscustomobject]@{side=$sender.Name.Substring('SideMetadata'.Length);full=$sender.Tag.full;relative=$sender.Tag.relative;both=$sender.Tag.both}
        })
    }
    $window.FindName('ToggleSideMetadata').Add_Click({
        $controls.EvidenceTabs.SelectedItem=$controls.DiffTab
        $sideMetadata.IsExpanded=-not $sideMetadata.IsExpanded
    })
    function Update-BcSideMetadata($Detail){
        $sideMetadata.Visibility=if($Detail){'Visible'}else{'Collapsed'}
        if($Detail){
            $sideMetadata.IsExpanded=$window.Content.ActualHeight -ge 700
        }
        $values=@{};$paths=@{}
        foreach($side in @('A','B')){
            $entry=@($Detail.identity.$side | Where-Object {$_})
            $physical=if($entry.Count -eq 1){$entry[0]}
            $exclusive=$Detail.exclusiveFile.side -ceq $side
            $relative=if($physical){[string]$physical.RelativePath}elseif($exclusive){[string]$Detail.exclusiveFile.path}else{$null}
            $full=$null
            if($relative){try{$full=Resolve-BcCopyAbsolutePath ([string]$Session.initial.('root'+$side)) $relative}catch{$full=$null}}
            $paths[$side]=[pscustomobject]@{full=$full;relative=$relative}
            $values[$side]=[ordered]@{
                'Pasta'=$(if($full){[IO.Path]::GetDirectoryName($full)})
                'Tamanho'=$(if($exclusive){$Detail.exclusiveFile.size}else{$Detail.file.('Size'+$side)})
                'Modificado em'=$physical.LastWriteUtc
                'SHA-256'=$(if($exclusive){$Detail.exclusiveFile.sha256}else{$Detail.file.('Sha256'+$side)})
                'Codificação'=$Detail.file.('Encoding'+$side)
                'Versão do editor'=$(if($Detail.package.scanVersion.('versionState'+$side) -ceq 'Present'){$Detail.package.scanVersion.('version'+$side)})
            }
        }
        $bothPaths=if($paths.A.full -and $paths.B.full){'A: '+$paths.A.full+[Environment]::NewLine+'B: '+$paths.B.full}
        foreach($side in @('A','B')){
            $field=$window.FindName('SideMetadata'+$side)
            $field.Document.Blocks.Clear()
            $field.Tag=[pscustomobject]@{side=$side;full=$paths[$side].full;relative=$paths[$side].relative;both=$bothPaths}
            $folder=$values[$side]['Pasta']
            $field.ToolTip=if($folder){$folder}else{'Pasta indisponível para este lado.'}
            if($null -eq $Detail){continue}
            $other=if($side -ceq 'A'){'B'}else{'A'}
            if($Detail.identity.Condition -ceq ('Only'+$other)){
                $field.Document.Blocks.Add([Windows.Documents.Paragraph]::new([Windows.Documents.Run]::new('Arquivo inexistente neste lado.')))
                continue
            }
            foreach($key in $values[$side].Keys){
                $value=$values[$side][$key]
                $known=$null -ne $value -and [string]$value -ne ''
                $display=if(-not $known){'indisponível'}elseif($key -ceq 'Tamanho'){Format-BcViewerSize $value -Exact}elseif($key -ceq 'Modificado em'){Format-BcPresentationTimestamp $value}else{[string]$value}
                if($key -ceq 'Pasta' -and $known -and $display.Length -gt 105){$display=$display.Substring(0,42)+'…'+$display.Substring($display.Length-60)}
                $run=[Windows.Documents.Run]::new($key+': '+$display)
                $opposite=$values[$other][$key]
                if($known -and $null -ne $opposite -and [string]$opposite -ne '' -and $value -cne $opposite){
                    $versionDisregarded=$key -ceq 'Versão do editor' -and $Detail.package.scanReview.version
                    if($versionDisregarded){$run.Text+=' (desconsiderada pela política)'}
                    $tone=if($versionDisregarded){'BcAttention'}elseif($side -ceq 'A'){'BcRemove'}else{'BcAdd'}
                    $run.SetResourceReference([Windows.Documents.TextElement]::BackgroundProperty,$tone)
                    $run.SetResourceReference([Windows.Documents.TextElement]::ForegroundProperty,($tone+'Text'))
                    $run.FontWeight=[Windows.FontWeights]::SemiBold
                }
                $paragraph=[Windows.Documents.Paragraph]::new($run)
                $paragraph.Margin=[Windows.Thickness]::new(0)
                $field.Document.Blocks.Add($paragraph)
            }
        }
    }
    $controls.Roots.Text="A: $($Session.initial.rootA)"+[Environment]::NewLine+"B: $($Session.initial.rootB)"+[Environment]::NewLine+"Sessão: $($Session.id)"
    $controls.Summary.Text=(@($Session.counts.Keys|Sort-Object|ForEach-Object {"$(Get-BcFileConditionLabel $_): $($Session.counts[$_])"}) -join ' | ')
    $window.FindName('SessionTotals').ItemsSource=@(
        foreach($condition in @($Session.counts.Keys | Sort-Object)){
            $count=[long]$Session.counts[$condition]
            if($count -eq 0){continue}
            [pscustomobject]@{
                CountText=('{0:N0}' -f $count)
                Condition=$condition
                Label=(Get-BcFileConditionLabel $condition)
            }
        }
    )
    if($Session.initial.scanScope){
        $controls.Roots.Text+=[Environment]::NewLine+('Escopo executado: '+$Session.initial.scanScope.summary)
        $controls.Roots.Text+=[Environment]::NewLine+(Get-BcExecutedScanCoverageText $Session)
        $controls.Summary.Text+=' | '+(Get-BcExecutedScanCoverageText $Session)
    }
    if(-not $diagnosticOnly){
        $controls.Roots.Text+=[Environment]::NewLine+$controls.SessionNotice.Text
        $controls.SessionNotice.Text='Comparação concluída'
    }
    if($diagnosticOnly){
        $window.Title='Central BC - DIAGNÓSTICO PARCIAL - não homologado'
        $controls.SessionNotice.Text='DIAGNÓSTICO PARCIAL: evidências observadas, comparação incompleta; não substitui a sessão válida. Exportação ZIP e cópia de conteúdo desabilitadas; cópia de caminhos observados disponível. TXT somente de registros completos, marcado como diagnóstico.'
        $window.FindName('SessionStateBadge').Visibility='Collapsed'
        $warning=$window.FindName('PartialSessionWarning')
        $warning.Text=$controls.SessionNotice.Text
        $warning.Visibility='Visible'
        $controls.Export.IsEnabled=$false;$controls.CopyLine.IsEnabled=$false
        [Windows.Automation.AutomationProperties]::SetName($window.FindName('SessionTotals'),'Totalizadores do diagnóstico parcial')
        $controls.Summary.Text='Pares incompletos: '+$Session.incompleteCount+' | Contagens diagnósticas: '+$controls.Summary.Text
    }
    $controls.IncompleteDiagnostics.IsEnabled=$true
    if($diagnosticOnly){$controls.IncompleteDiagnostics.Content='Diagnóstico'}
    if(-not $diagnosticOnly){$controls.IncompleteDiagnostics.Content='Execuções';$controls.IncompleteDiagnostics.ToolTip='Consultar métricas e exportar log técnico da sessão'}
    $window.FindName('SessionTimes').Text=('Início {0}  ·  Término {1}' -f (Format-BcPresentationTimestamp $Session.initial.startedUtc),(Format-BcPresentationTimestamp $Session.final.finishedUtc))
    if($Session.final.timings -and $null -ne $Session.final.timings.totalMs){
        $duration=[TimeSpan]::FromMilliseconds([double]$Session.final.timings.totalMs)
        $window.FindName('SessionTimes').Text+='  ·  Tempo total '+([TimeSpan]::FromSeconds([Math]::Floor($duration.TotalSeconds))).ToString('c')
        $controls.Roots.Text+=[Environment]::NewLine+('Itens: {0} | Pares revalidados: {1} | Workers solicitados/iniciais/pico: {2}/{3}/{4} | Serialização: {5} | Armazenamento: {6}' -f $Session.observedCount,$Session.final.revalidatedPairs,$Session.initial.parameters.maxWorkers,$Session.initial.initialWorkerLimit,$Session.final.timings.peakActiveWorkers,$(if($Session.initial.serializationInWorker){'Workers'}else{'Coordinator'}),$Session.storageMode)
    }
    if(-not $Session.final.timings -or $null -eq $Session.final.timings.totalMs){$window.FindName('SessionTimes').Text+='  ·  Tempo total indisponível'}
    $contextRail=$window.FindName('ContextRail')
    $sessionDetails=$window.FindName('SessionDetails')
    $window.FindName('ToggleRail').Add_Click({
        $state.railHidden=-not $state.railHidden
        Update-BcEvidenceLayout
    })
    $sessionPopup=$window.FindName('SessionDetailsPopup')
    $exportPopup=$window.FindName('ExportPopup')
    $viewPopup=$window.FindName('ViewActionsPopup')
    $window.FindName('ShowViewActions').Add_Click({
        $viewPopup.IsOpen=-not $viewPopup.IsOpen
    })
    $exportPopup.Add_Closed({$controls.ExportPanel.Visibility='Collapsed'})
    $toggleSessionDetails={
        param($sender,$e)
        if($state.focusMode){$state.focusMode=$false;Update-BcEvidenceLayout}
        $sessionPopup.PlacementTarget=$sender
        $sessionDetails.IsExpanded=-not $sessionDetails.IsExpanded
        if($sessionDetails.IsExpanded){[void]$controls.Roots.Focus()}
    }
    $window.FindName('ToggleSessionDetails').Add_Click($toggleSessionDetails)
    $window.FindName('ShowPerformanceReport').Add_Click({
        try{
            $report=New-BcPerformanceReport $Session
            $report+=[Environment]::NewLine+('Documento Word (sob demanda): {0} leituras · Total {1} · Extração {2} · Comparação {3} · Filtros {4}' -f
                $wordViewer.reads,(ConvertTo-BcReportDuration $wordViewer.elapsed),(ConvertTo-BcReportDuration $wordViewer.extractionMs),
                (ConvertTo-BcReportDuration $wordViewer.comparisonMs),(ConvertTo-BcReportDuration $wordViewer.filterMs))
            Show-BcPerformanceReportWindow $Session $window $report $EngineeringClipboard $EngineeringExportSelection
        }catch{$controls.Status.Text='Falha ao apresentar relatório de desempenho: '+$_.Exception.Message}
    })
    $manualPath=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../../manuais/comparador-repositorios/index.html'))
    $window.FindName('ViewerHelp').Add_Click({
        try{Start-Process -FilePath $manualPath -ErrorAction Stop}
        catch{$controls.Status.Text='Não foi possível abrir a ajuda: '+$_.Exception.Message}
    })
    $window.FindName('CopySessionDetails').Add_Click({
        try{
            Write-BcViewerClipboard ($controls.Roots.Text)
            $controls.Status.Text='Detalhes da sessão copiados.'
        }catch{$controls.Status.Text=$_.Exception.Message}
    })
    $window.FindName('ExportSessionLog').Add_Click({
        try{
            $sessionDetails.IsExpanded=$false
            $exportPopup.IsOpen=$false
            $controls.Status.Text='Escolha a pasta para exportar o log técnico.'
            $result=Save-BcViewerSessionLog $Session $window $presentationMetrics $state.appliedFilter $EngineeringExportSelection
            $controls.Status.Text=if($result){'Log técnico salvo em: '+$result.Path}else{'Exportação do log cancelada.'}
        }catch{$controls.Status.Text='Falha ao exportar log técnico: '+$_.Exception.Message}
    })
    $controls.ThemeToggle.Add_Click({
        $dark=$window.Tag -ne 'Dark'
        Set-BcViewerTheme $window $dark
        $controls.ThemeToggle.Content=if($dark){'Tema claro'}else{'Tema escuro'}
    })
    $advancedPopup=$window.FindName('AdvancedPopup')
    $advancedPopup.Add_Closed({
        $controls.AdvancedPanel.Visibility='Collapsed'
        Update-BcFilterInfo
    })
    $advancedPopup.Add_Opened({[void]$controls.ContentKind.Focus()})
    $closeAdvanced={
        $controls.AdvancedPanel.Visibility='Collapsed'
        $advancedPopup.IsOpen=$false
        Update-BcFilterInfo
        [void]$controls.ShowAdvanced.Focus()
    }
    $window.FindName('CloseAdvanced').Add_Click($closeAdvanced)
    $controls.AdvancedPanel.Add_PreviewKeyDown({
        param($sender,$eventArgs)
        if($eventArgs.Key -eq [Windows.Input.Key]::Escape){
            & $closeAdvanced
            $eventArgs.Handled=$true
        }
    })
    $sessionDetails.Add_Expanded({
        $controls.AdvancedPanel.Visibility='Collapsed'
        $advancedPopup.IsOpen=$false
        $exportPopup.IsOpen=$false
        $controls.ExportPanel.Visibility='Collapsed'
        Update-BcFilterInfo
    })
    $controls.ShowAdvanced.Add_Click({
        $sessionDetails.IsExpanded=$false
        $exportPopup.IsOpen=$false
        $controls.ExportPanel.Visibility='Collapsed'
        $open=-not $advancedPopup.IsOpen
        $controls.AdvancedPanel.Visibility=if($open){'Visible'}else{'Collapsed'}
        $advancedPopup.IsOpen=$open
        Update-BcFilterInfo
    })
    $controls.ShowExports.Add_Click({
        $sessionDetails.IsExpanded=$false
        $advancedPopup.IsOpen=$false
        $controls.AdvancedPanel.Visibility='Collapsed'
        Update-BcFilterInfo
        $open=-not $exportPopup.IsOpen
        $controls.ExportPanel.Visibility=if($open){'Visible'}else{'Collapsed'}
        $exportPopup.IsOpen=$open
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
        $contextRail.Visibility=if($state.focusMode -or $state.railHidden){'Collapsed'}else{'Visible'}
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
    $sideScroll=@{A=$window.FindName('SplitScrollA');B=$window.FindName('SplitScrollB')}
    # Bound transforms are created per cell. The shared offset holder stays
    # mutable when the theme or WPF seals/freeze-caches the cell template.
    $sideTransform=@{A=$window.FindResource('SplitOffsetA');B=$window.FindResource('SplitOffsetB')}
    $syncScroll=$window.FindName('SyncSplitScroll')
    $sideWidths=@{A=0;B=0}
    $scrollState=@{busy=$false}
    function Set-BcSplitOffsets([string]$Side){
        $other=if($Side -ceq 'A'){'B'}else{'A'}
        $source=$sideScroll[$Side];$target=$sideScroll[$other]
        if($scrollState.busy){return}
        $scrollState.busy=$true
        try{
            if($syncScroll.IsChecked -and $source.Maximum -gt 0 -and $target.Maximum -gt 0){
                $target.Value=$source.Value/$source.Maximum*$target.Maximum
            }
            $sideTransform[$Side].Tag=-$source.Value;$sideTransform[$other].Tag=-$target.Value
        }finally{$scrollState.busy=$false}
    }
    $sideScroll.A.Add_ValueChanged({Set-BcSplitOffsets A})
    $sideScroll.B.Add_ValueChanged({Set-BcSplitOffsets B})
    $syncScroll.Add_Click({
        if($sideScroll.A.Maximum -gt 0){Set-BcSplitOffsets A}else{Set-BcSplitOffsets B}
    })
    function Measure-BcSplitPage{
        foreach($side in @('A','B')){
            $width=0
            foreach($row in $controls.Split.Items){
                if($null -eq $row -or $row.kind -ceq 'Context'){continue}
                $line=$row.('text'+$side)
                if([string]::IsNullOrEmpty($line)){continue}
                # Consolas is fixed-width for ASCII. Allow a wider cell for
                # tabs and fallback glyphs without formatting every line.
                $estimate=$line.Length+3
                if($line.IndexOf([char]9) -ge 0){$estimate+=3*[regex]::Matches($line,'	').Count}
                if($line -cmatch '[^\x00-\x7f]'){$estimate+=[regex]::Matches($line,'[^\x00-\x7f]').Count}
                $width=[Math]::Max($width,$estimate)
            }
            $sideWidths[$side]=$width
        }
        Update-BcSplitExtents
    }
    function Update-BcSplitExtents{
        $wrapped=[bool]$controls.WrapLines.IsChecked
        $window.FindName('SplitScrollPanel').Visibility=if($wrapped){'Collapsed'}else{'Visible'}
        $scrollState.busy=$true
        try{
            foreach($side in @('A','B')){
                $bar=$sideScroll[$side]
                $column=if($side -ceq 'A'){$controls.Split.Columns[1]}else{$controls.Split.Columns[4]}
                $viewport=[Math]::Max(0,$column.ActualWidth-12)
                $bar.Maximum=if($wrapped){0}else{[Math]::Max(0,$sideWidths[$side]*$state.evidenceFont*0.61-$viewport)}
                $bar.ViewportSize=$viewport
                $bar.SmallChange=$state.evidenceFont
                $bar.LargeChange=[Math]::Max(1,$viewport)
                $bar.IsEnabled=$bar.Maximum -gt 0
                $sideTransform[$side].Tag=-$bar.Value
            }
        }finally{$scrollState.busy=$false}
    }
    function Update-BcDiffColumnLayout {
        foreach($grid in @($controls.Split,$controls.Unified)){
            $columns=if($grid -eq $controls.Split){@($grid.Columns[1],$grid.Columns[4])}else{@($grid.Columns[3])}
            $fixed=if($grid -eq $controls.Split){190}else{215}
            $min=[Math]::Max(140,[Math]::Floor(($grid.ActualWidth-$fixed-28)/$columns.Count))
            foreach($column in $columns){
                if($controls.WrapLines.IsChecked -or $grid -eq $controls.Split){
                    $column.MinWidth=140;$column.Width=[Windows.Controls.DataGridLength]::new(1,[Windows.Controls.DataGridLengthUnitType]::Star)
                }else{
                    $column.MinWidth=$min;$column.Width=[Windows.Controls.DataGridLength]::new(1,[Windows.Controls.DataGridLengthUnitType]::SizeToCells)
                }
            }
            $grid.Tag=if($controls.WrapLines.IsChecked){'Wrap'}else{'Scroll'}
        }
        Update-BcSplitExtents
    }
    function Set-BcEvidenceFont([double]$Size){
        $state.evidenceFont=[Math]::Max(10,[Math]::Min(24,$Size))
        foreach($control in @($controls.Split,$controls.Unified,$controls.WordRows,$controls.WordDiffRows,$controls.WorkbookRows,$controls.Members,$controls.MemberEvidence,$controls.UuidRows,$controls.ConfirmedMatches,$controls.Overview,$controls.Structure,$controls.Raw)){$control.FontSize=$state.evidenceFont}
        Update-BcSplitExtents
        $controls.ZoomReset.Content=('{0:0}%' -f (100*$state.evidenceFont/13))
    }
    $controls.ToggleListWide.Add_Click({
        $viewPopup.IsOpen=$false
        if($state.focusMode -or $state.sidebarHidden){return}
        $state.listWide=-not $state.listWide
        Update-BcEvidenceLayout
    })
    $controls.ToggleSidebar.Add_Click({$viewPopup.IsOpen=$false;$state.sidebarHidden=-not $state.sidebarHidden;Update-BcEvidenceLayout})
    $controls.ToggleFocus.Add_Click({$viewPopup.IsOpen=$false;$state.focusMode=-not $state.focusMode;Update-BcEvidenceLayout})
    $window.Add_PreviewKeyDown({param($sender,$e)
        if($e.Key -eq [Windows.Input.Key]::F11 -or ($state.focusMode -and $e.Key -eq [Windows.Input.Key]::Escape)){
            $state.focusMode=if($e.Key -eq [Windows.Input.Key]::Escape){$false}else{-not $state.focusMode};Update-BcEvidenceLayout;$e.Handled=$true
        }
    })
    $sessionDetailScroll=$window.FindName('SessionDetailScroll')
    $advancedFilterScroll=$window.FindName('AdvancedFilterScroll')
    $reviewScroll=$window.FindName('ReviewScroll')
    $window.Content.Add_SizeChanged({
        param($sender,$eventArgs)
        $height=$eventArgs.NewSize.Height
        $optionalHeight=if($height -lt 620){32}else{[Math]::Min(128,[Math]::Floor($height*0.12))}
        $sessionDetailScroll.MaxHeight=$optionalHeight
        $advancedFilterScroll.MaxHeight=$optionalHeight
        $reviewScroll.MaxHeight=if($height -lt 620){16}else{42}
        if($height -lt 620 -and $sideMetadata.IsExpanded){$sideMetadata.IsExpanded=$false}
        $controls.DiffToolbar.MaxHeight=if($height -lt 620){32}else{[Math]::Min(96,[Math]::Floor($height*0.12))}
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
        $message=if($null -ne $state.package){
            $notice=if($controls.WordDiffSource.Items.Count){'Documentos Word disponíveis no Diff e em Documento Word.'}else{'Consulte Conteúdo ZIP e as demais abas.'}
            'Membros ZIP não iguais/pendentes capturados (inclui contêineres aninhados): '+$state.memberPendingCount+' | Sem diff de texto simples: '+$state.memberWithoutText+'. '+$notice+' '
        }else{''}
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
    $controls.ReviewFilter.ItemsSource=@(New-BcViewerChoices @('ReviewStandaloneEolOnly','ReviewRelevant','ReviewDisregarded','ReviewHigh','ReviewIdeal','ReviewPoint','ReviewRecommendedVersion','ReviewRecommendedEol','ReviewRecommendedVersionEol','ReviewRecommendedRootAttributes','ReviewRecommendedUuid','ReviewRecommendedRootAttributesUuid','ReviewUndetermined','NoReviewTrigger'))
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
    # WPF may still report DisplayIndex=-1 before first layout.
    $columnDefaults=@(foreach($column in $controls.Files.Columns){
        [pscustomobject]@{Column=$column;Visibility=$column.Visibility;Width=$column.Width}
    })
    $controls.ColumnChooser.Add_Click({
        $menu=[Windows.Controls.ContextMenu]::new()
        $controls.ColumnChooser.ContextMenu=$menu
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
        $reset.Add_Click({
            try{
                for($index=0;$index -lt $columnDefaults.Count;$index++){
                    $saved=$columnDefaults[$index]
                    $saved.Column.DisplayIndex=$index
                    $saved.Column.Width=$saved.Width
                    $saved.Column.Visibility=$saved.Visibility
                }
                $controls.Status.Text='Padrão visual das colunas restaurado.'
            }catch{$controls.Status.Text='Não foi possível restaurar as colunas: '+$_.Exception.Message}
        })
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
        $scrollState.busy=$true
        try{foreach($side in @('A','B')){$sideScroll[$side].Value=0;$sideTransform[$side].Tag=0}}finally{$scrollState.busy=$false}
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
                }else{$controls.Split.ItemsSource=@($page.rows);Measure-BcSplitPage}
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
            $controls.Split.ItemsSource=@($page.rows);Measure-BcSplitPage;$controls.Unified.ItemsSource=$null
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
    $humanFilter=$window.FindName('HumanReviewFilter')
    $markFile=$window.FindName('MarkFileReviewed')
    $humanCounts=$window.FindName('HumanReviewCounts')
    $humanFilter.ItemsSource=@(
        [pscustomobject]@{Key='';Label='Revisão humana'}
        [pscustomobject]@{Key='Pending';Label='Pendentes'}
        [pscustomobject]@{Key='Reviewed';Label='Revisados'}
    )
    $humanFilter.SelectedIndex=0
    $reviewType=[CentralBC.Comparator.IndexedEvidenceStore]
    if(-not $diagnosticOnly){
        $state.humanEligible=$Session.store.QueryHumanReviewCounts('','','',$false,'',$false,'',$false,'Contains',$false,'','','Pending',$null)[0]
    }else{
        $humanFilter.Visibility='Collapsed';$markFile.Visibility='Collapsed';$humanCounts.Visibility='Collapsed'
    }
    function Update-BcMarkFile{
        $row=$controls.Files.SelectedItem
        $markFile.IsEnabled=-not $diagnosticOnly -and $null -ne $row -and $row.HumanReviewLabel -ne 'N/A'
        $markFile.Content=if($null -ne $row -and $state.reviewedFiles.Contains([int]$row.Id)){'Desfazer revisão do arquivo'}else{'Revisar arquivo'}
    }
    $humanFilter.Add_SelectionChanged({
        if($state.resettingFilters -or $state.exportListBusy){return}
        $state.offset=0
        try{Update-BcViewerList}catch{$controls.Status.Text=$_.Exception.Message}
    })
    $markFile.Add_Click({
        try{
            $row=$controls.Files.SelectedItem
            if($diagnosticOnly -or $null -eq $row -or $row.HumanReviewLabel -ceq 'N/A'){return}
            $id=[int]$row.Id
            if(-not $state.reviewedFiles.Add($id)){[void]$state.reviewedFiles.Remove($id)}
            Update-BcViewerList -UseAppliedFilter -KeepRecordId $id
        }catch{$controls.Status.Text=$_.Exception.Message}
    })
    function Get-BcViewerFilter {
        @{
            Category=[string]$controls.Category.SelectedItem.Key;ContentKind=[string]$controls.ContentKind.SelectedItem.Key
            PackageCondition=[string]$controls.PackageFilter.SelectedItem.Key;ReviewPriority=[string]$controls.ReviewFilter.SelectedItem.Key;ScanInvestigation=[string]$controls.InvestigationFilter.SelectedItem.Key;Query=$controls.Query.Text
            IncompleteOnly=[bool]$controls.IncompleteOnly.IsChecked;FolderOnly=[bool]$controls.FolderMode.IsChecked;Directory=$state.directory
            NameOnly=($controls.SearchField.SelectedIndex -eq 1);SearchMode=@('Contains','Exact','Starts','Ends')[$controls.SearchMode.SelectedIndex]
            CaseSensitive=[bool]$controls.CaseSensitive.IsChecked;HumanReview=[string]$humanFilter.SelectedItem.Key
        }
    }
    function Update-BcFilterInfo {
        if($null -eq $state.appliedFilter){return}
        $controls.FilterInfo.Text=(Get-BcExportFilterSummary $state.appliedFilter $state.total) -replace '^Filtro aplicado: \d+ registros \(todas as páginas\)\.\s*','Filtro aplicado: '
        $filter=$state.appliedFilter
        $advancedCount=@(if($filter.ContentKind){1};if($filter.NameOnly){1};if($filter.SearchMode -and $filter.SearchMode -cne 'Contains'){1};if($filter.CaseSensitive){1};if($filter.IncompleteOnly){1}).Count
        $arrow=if($controls.AdvancedPanel.Visibility -eq 'Visible'){' ▴'}else{' ▾'}
        $controls.ShowAdvanced.Content=$(if($advancedCount){'Filtros avançados ('+$advancedCount+')'}else{'Filtros avançados'})+$arrow
        if($controls.Query.Text -cne [string]$state.appliedFilter.Query){$controls.FilterInfo.Text+=' | Pesquisa editada: clique Filtrar ou pressione Enter para aplicar.'}
    }
    function Update-BcViewerList {
        param([switch]$UseAppliedFilter,[int]$KeepRecordId=0)
        if($state.exportListBusy -or $state.resettingFilters){return}
        $filter=if($UseAppliedFilter -and $state.appliedFilter){$state.appliedFilter.Clone()}else{Get-BcViewerFilter}
        $controls.Directory.Text=if($filter.FolderOnly){if($state.directory){$state.directory}else{'Raiz'}}else{'Pesquisa global'}
        [void]$filter.Remove('ReviewedIds')
        if($filter.HumanReview){$filter.ReviewedIds=[Collections.Generic.HashSet[int]]::new($state.reviewedFiles)}
        $page=if($filter.HumanReview){
            Get-BcPresentationPage $Session @filter -PrioritizeReview -IncludeHumanReviewCounts -Offset $state.offset -Limit $state.limit
        }else{
            Get-BcPresentationPage $Session @filter -PrioritizeReview -ReviewedIds $state.reviewedFiles -IncludeHumanReviewCounts -Offset $state.offset -Limit $state.limit
        }
        if($KeepRecordId -and $state.offset -ge $page.total -and $state.offset -gt 0){
            $state.offset=[Math]::Max(0,$state.offset-$state.limit)
            return Update-BcViewerList -UseAppliedFilter -KeepRecordId $KeepRecordId
        }
        $state.total=$page.total;$state.appliedFilter=$filter.Clone()
        $controls.Files.ItemsSource=@($page.rows|Select-Object *,@{Name='HumanReviewLabel';Expression={
            if($diagnosticOnly -or -not $reviewType::IsHumanReviewEligible($_)){'N/A'}
            elseif($state.reviewedFiles.Contains([int]$_.Id)){'Revisado'}else{'Pendente'}
        }},@{Name='ViewerFileName';Expression={[IO.Path]::GetFileName($_.Path)}},@{Name='ViewerSizeA';Expression={Format-BcViewerSize $_.SizeA}},@{Name='ViewerBytesA';Expression={Format-BcViewerSize $_.SizeA -Exact}},@{Name='ViewerSizeB';Expression={Format-BcViewerSize $_.SizeB}},@{Name='ViewerBytesB';Expression={Format-BcViewerSize $_.SizeB -Exact}},@{Name='CategoryLabel';Expression={Get-BcFileConditionLabel $_.Category}},@{Name='ContentKindLabel';Expression={Get-BcPresentationLabel $_.ContentKind}},@{Name='PackageConditionLabel';Expression={Get-BcPresentationLabel $_.PackageCondition}},@{Name='ReviewPriorityLabel';Expression={Get-BcPresentationLabel $_.ReviewPriority}},@{Name='ScanInvestigationLabel';Expression={Get-BcPresentationLabel $_.ScanInvestigation}},@{Name='CorrespondenceLabel';Expression={
            $parts=@(if($_.ScanCorrespondence){$_.ScanCorrespondence};switch($_.ReviewPriority){'ReviewRecommendedVersion'{'Somente versão'} 'ReviewRecommendedEol'{'Somente EOL'} 'ReviewRecommendedVersionEol'{'Versão + EOL'}})
            $parts -join ' | '
        }})
        $remaining=$state.humanEligible-$state.reviewedFiles.Count
        $percentage=if($state.humanEligible){('{0:P0}' -f ($state.reviewedFiles.Count/[double]$state.humanEligible))}else{'N/A'}
        $eligible=$page.reviewCounts[1];$reviewed=$page.reviewCounts[2]
        $humanCounts.Text=('Arquivos | Sessão: {0} de {1} revisados, {2} pendentes ({3}). Recorte: {4} de {5}, {6} pendentes.' -f $state.reviewedFiles.Count,$state.humanEligible,$remaining,$percentage,$reviewed,$eligible,($eligible-$reviewed))
        if($KeepRecordId){
            foreach($visible in $controls.Files.Items){
                if($visible.Id -eq $KeepRecordId){$controls.Files.SelectedItem=$visible;break}
            }
        }
        Update-BcMarkFile
        $window.FindName('FilesHeading').Text=('Arquivos ({0:N0})' -f $page.total)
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
    $memberPathMenu.Add_Opened({param($sender,$e)
        foreach($item in $sender.Items){$item.Tag=$null;$item.IsEnabled=$false}
        $target=$sender.PlacementTarget
        $entry=if($target -is [Windows.Controls.DataGridRow]){$target.DataContext}else{$null}
        if($null -eq $entry){$entry=$controls.Members.SelectedItem}
        if($null -eq $entry){return}
        $logical=[string]$entry.path
        if($state.memberParent -and -not $logical.StartsWith([string]$state.memberParent+' > ',[StringComparison]::Ordinal)){$logical=[string]$state.memberParent+' > '+$logical}
        $sender.Items[0].Tag=$logical;$sender.Items[0].IsEnabled=-not [string]::IsNullOrWhiteSpace($logical)
        try{$physical=Get-BcFilePathCopyOptions $Session $controls.Files.SelectedItem;$sender.Items[1].Tag=$physical.A;$sender.Items[2].Tag=$physical.B;$sender.Items[3].Tag=$physical.Both;for($n=1;$n -lt 4;$n++){$sender.Items[$n].IsEnabled=-not [string]::IsNullOrWhiteSpace([string]$sender.Items[$n].Tag)}}catch{}
    })
    foreach($item in $memberPathMenu.Items){$item.Add_Click({param($sender,$e)
        try{
            $target=$memberPathMenu.PlacementTarget
            $entry=if($target -is [Windows.Controls.DataGridRow]){$target.DataContext}else{$controls.Members.SelectedItem}
            if($null -eq $entry){throw 'Selecione um membro ZIP.'}
            $action=[string]$sender.Header
            if($action -ceq 'Copiar caminho lógico do membro'){$value=[string]$entry.path;if($state.memberParent -and -not $value.StartsWith([string]$state.memberParent+' > ',[StringComparison]::Ordinal)){$value=[string]$state.memberParent+' > '+$value}}
            else{$paths=Get-BcFilePathCopyOptions $Session $controls.Files.SelectedItem;$value=if($action -ceq 'Copiar ZIP físico A'){$paths.A}elseif($action -ceq 'Copiar ZIP físico B'){$paths.B}else{$paths.Both}}
            Write-BcViewerClipboard ([string]$value);$controls.Status.Text='Localização copiada para a área de transferência.'
        }catch{$controls.Status.Text='Falha ao copiar localização: '+$_.Exception.Message}
    })}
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
        $exportPopup.IsOpen=$false
        if($diagnosticOnly){return}
        # Explicit destination and warning; never automatic or inside a source.
        try{
            $filter=$state.appliedFilter.Clone()
            $scope=Get-BcExportFilterSummary $filter $state.total
            $selection=if($EngineeringExportSelection){& $EngineeringExportSelection $scope}else{Show-BcDirectorySelection -Mode Export -ExportSummary $scope -RootA $Session.initial.rootA -RootB $Session.initial.rootB -Owner $window -PreviousSelection $(if($state.lastExportDirectory){@{Directory=$state.lastExportDirectory}})}
            if($null -eq $selection){return}
            $dest=$selection.Directory
            $controls.Export.IsEnabled=$false
            $worker=Start-BcExportWorker -Session $Session -Directory $dest -Filter $filter @ExportLimits
            $owner=if($window.IsVisible){$window}else{$null}
            $result=Show-BcWorkerProgress -Worker $worker -Title 'Exportação em execução' -InitialMessage 'Preparando pacote...' -Owner $owner
            if($result.status -ceq 'ExportedExperimental'){$controls.Status.Text='ZIP exportado: '+$result.path+' | Sessão: '+$Session.id+' | SHA-256: '+$result.sha256;$state.lastExportDirectory=[IO.Path]::GetDirectoryName($result.path);$controls.OpenExport.IsEnabled=$true}
            else{$controls.Status.Text='Exportação não concluída: '+(Get-BcPresentationLabel $result.status)+' | '+$result.diagnostic}
        }catch{$controls.Status.Text=$_.Exception.Message}
        finally{$controls.Export.IsEnabled=$true}
    })
    $controls.OpenExport.Add_Click({
        $exportPopup.IsOpen=$false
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
    function Write-BcViewerClipboard([string]$Value){
        if([string]::IsNullOrEmpty($Value)){throw 'Nenhum texto disponível para copiar.'}
        for($attempt=0;$attempt -lt 5;$attempt++){
            try{
                if($EngineeringClipboard){& $EngineeringClipboard $Value}
                else{[Windows.Clipboard]::SetText($Value,[Windows.TextDataFormat]::UnicodeText)}
                return
            }catch{
                $cause=$_.Exception
                while($cause.InnerException){$cause=$cause.InnerException}
                if($cause.HResult -ne -2147221040){throw}
                if($attempt -eq 4){throw 'Área de transferência ocupada. Tente copiar novamente.'}
                [Threading.Thread]::Sleep(35)
            }
        }
    }
    function Get-BcSelectedDiffText($Grid,[string]$RequestedSide){
            $split=$Grid -eq $controls.Split
            $indices=[Collections.Generic.SortedSet[int]]::new()
            $side=$null
            if($split){
                foreach($cell in $Grid.SelectedCells){
                    if(-not $cell.IsValid){continue}
                    $columnIndex=$Grid.Columns.IndexOf($cell.Column)
                    if($columnIndex -lt 0){continue}
                    $cellSide=if($columnIndex -lt 3){'A'}else{'B'}
                    if($RequestedSide -and $cellSide -cne $RequestedSide){continue}
                    if($side -and $side -cne $cellSide){throw 'Selecione células de um único lado, A ou B.'}
                    $side=$cellSide
                    $index=$Grid.Items.IndexOf($cell.Item)
                    if($index -ge 0){[void]$indices.Add($index)}
                }
            }else{
                $hasA=$false;$hasB=$false
                foreach($row in $Grid.SelectedItems){
                    if($row.kind -ceq 'Context'){continue}
                    $index=$Grid.Items.IndexOf($row)
                    if($index -lt 0){continue}
                    [void]$indices.Add($index)
                    if($null -ne $row.lineA -and $null -eq $row.lineB){$hasA=$true}
                    if($null -ne $row.lineB -and $null -eq $row.lineA){$hasB=$true}
                }
                if(-not $RequestedSide -and $hasA -and $hasB){throw 'Selecione linhas de um único lado, A ou B.'}
                $side=if($RequestedSide){$RequestedSide}elseif($hasB){'B'}else{'A'}
            }
            $capture=[Text.StringBuilder]::new()
            $count=0
            foreach($index in $indices){
                $row=$Grid.Items[$index]
                if($row.kind -ceq 'Context'){continue}
                if($null -eq $row.('line'+$side)){continue}
                if($split){
                    $literal=Get-BcSplitCapturedLineForCopy $row -Side $side
                }else{$literal=Get-BcCapturedLineForCopy $row}
                [void]$capture.Append($literal)
                $count++
            }
            if($count -eq 0){throw 'Selecione pelo menos uma linha capturada.'}
            if($capture.Length -eq 0){throw 'A seleção está vazia e não contém terminadores.'}
            [pscustomobject]@{Text=$capture.ToString();Side=$side;Count=$count}
    }
    function Copy-BcSelectedDiffLines($Grid,[string]$Side){
        if($diagnosticOnly){return}
        try{
            $copy=Get-BcSelectedDiffText $Grid $Side
            Write-BcViewerClipboard $copy.Text
            $controls.Status.Text=('{0} linha(s) do lado {1} copiadas, com os terminadores capturados.' -f $copy.Count,$copy.Side)
        }catch{$controls.Status.Text=$_.Exception.Message}
    }
    function Update-BcCopySelection($Grid){
        $button=$controls.CopyLine
        $button.IsEnabled=$false
        $button.Content='Copiar seleção'
        $button.ToolTip='Selecione linhas capturadas de um único lado.'
        if($diagnosticOnly){$button.ToolTip='Cópia de conteúdo indisponível no diagnóstico parcial.';return}
        # Do not build any clipboard payload in a selection event.
        $side=$null
        $cells=$Grid.SelectedCells
        foreach($cell in $cells){
            if($Grid -eq $controls.Split){
                $index=$Grid.Columns.IndexOf($cell.Column)
                if($index -lt 0){continue}
                $current=if($index -lt 3){'A'}else{'B'}
            }else{
                $current=if($null -ne $cell.Item.lineA -and $null -eq $cell.Item.lineB){'A'}elseif($null -ne $cell.Item.lineB -and $null -eq $cell.Item.lineA){'B'}else{$null}
                if(-not $current){continue}
            }
            if($side -and $current -cne $side){return}
            $side=$current
        }
        if(-not $side -and $Grid -eq $controls.Unified){$side='A'}
        foreach($cell in $cells){
            if($cell.Item.kind -cne 'Context' -and $null -ne $cell.Item.('line'+$side)){
                $button.Content='Copiar seleção de '+$side
                $button.IsEnabled=$true
                break
            }
        }
    }
    function Set-BcDiffCopyMenu($menu,$Grid,$Cell){
        $menu.Items.Clear()
        if($diagnosticOnly -or $Cell -isnot [Windows.Controls.DataGridCell] -or $null -eq $Cell.Column){return}
        $row=$Cell.DataContext
        if($null -eq $row -or -not $Grid.Items.Contains($row) -or -not $Grid.Columns.Contains($Cell.Column)){return}
        $isSelected=if($Grid -eq $controls.Split){$Grid.SelectedCells.Contains([Windows.Controls.DataGridCellInfo]::new($Cell))}else{$Grid.SelectedItems.Contains($row)}
        if($isSelected){
            foreach($side in @('A','B')){
                try{$copy=Get-BcSelectedDiffText $Grid $side}catch{continue}
                $selection=[Windows.Controls.MenuItem]::new()
                $selection.Header='Copiar linhas selecionadas de '+$side
                $selection.Tag=$copy.Text
                $selection.Add_Click({param($sender,$e)
                    try{Write-BcViewerClipboard ([string]$sender.Tag);$controls.Status.Text='Seleção copiada.'}
                    catch{$controls.Status.Text=$_.Exception.Message}
                })
                [void]$menu.Items.Add($selection)
            }
        }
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
                        Write-BcViewerClipboard ([string]$sender.Tag)
                        $controls.Status.Text='Linha capturada copiada. O aplicativo de destino pode normalizar terminadores.'
                    }catch{$controls.Status.Text=$_.Exception.Message}
                })
                [void]$menu.Items.Add($item)
            }catch{continue}
        }
    }
    foreach($grid in @($controls.Split,$controls.Unified)){
        $grid.Add_PreviewKeyDown({
            param($sender,$e)
            if($e.Key -eq [Windows.Input.Key]::C -and [Windows.Input.Keyboard]::Modifiers -eq [Windows.Input.ModifierKeys]::Control){
                Copy-BcSelectedDiffLines $sender
                $e.Handled=$true
            }
        })
        $grid.Add_SelectedCellsChanged({
            param($sender,$e)
            if($sender.Visibility -eq 'Visible'){Update-BcCopySelection $sender}
        })
        if($diagnosticOnly){continue}
        # Let ContextMenuService open the menu from the owning cell. This
        # handles standard mouse, touchpad and keyboard context-menu gestures.
        $menu=[Windows.Controls.ContextMenu]::new()
        $menu.Tag=$grid
        $menu.SetResourceReference([Windows.Controls.Control]::BackgroundProperty,'BcSurface')
        $menu.SetResourceReference([Windows.Controls.Control]::ForegroundProperty,'BcText')
        $menu.Add_Opened({
            param($sender,$e)
            try{
                Set-BcDiffCopyMenu $sender $sender.Tag $sender.PlacementTarget
            }catch{
                $sender.Items.Clear()
                $controls.Status.Text='Falha ao preparar as ações de cópia: '+$_.Exception.Message
            }
            if($sender.Items.Count -eq 0){
                $unavailable=[Windows.Controls.MenuItem]::new()
                $unavailable.Header='Nenhuma linha capturada nesta célula'
                $unavailable.IsEnabled=$false
                [void]$sender.Items.Add($unavailable)
            }
        })
        $menu.Add_Closed({
            param($sender,$e)
            # MenuItem can dispatch Click after the popup starts closing.
            $clearItems=[Action]{if(-not $sender.IsOpen){$sender.Items.Clear()}}.GetNewClosure()
            [void]$sender.Dispatcher.BeginInvoke([Windows.Threading.DispatcherPriority]::Background,$clearItems)
        })
        foreach($column in $grid.Columns){
            $baseStyle=if($column.CellStyle){$column.CellStyle}else{$window.FindResource('BcEvidenceCell')}
            $cellStyle=[Windows.Style]::new([Windows.Controls.DataGridCell],$baseStyle)
            [void]$cellStyle.Setters.Add([Windows.Setter]::new([Windows.FrameworkElement]::ContextMenuProperty,$menu))
            $column.CellStyle=$cellStyle
        }
    }
    foreach($grid in @($controls.Members,$controls.UuidRows,$controls.ConfirmedMatches,$controls.WorkbookRows)){
        $grid.SelectionMode='Extended'
        $grid.SelectionUnit='CellOrRowHeader'
        if($diagnosticOnly){$grid.ClipboardCopyMode='None';continue}
        $menu=[Windows.Controls.ContextMenu]::new()
        $copy=[Windows.Controls.MenuItem]::new()
        $copy.Header='Copiar células ou linhas selecionadas'
        $copy.Command=[Windows.Input.ApplicationCommands]::Copy
        $copy.CommandTarget=$grid
        [void]$menu.Items.Add($copy)
        $grid.ContextMenu=$menu
    }
    if($diagnosticOnly){
        [Windows.Input.CommandManager]::AddPreviewExecutedHandler($controls.EvidencePanel,[Windows.Input.ExecutedRoutedEventHandler]{
            param($sender,$e)
            if($e.Command -eq [Windows.Input.ApplicationCommands]::Copy){$e.Handled=$true}
        })
    }
    $controls.CopyLine.Add_Click({
        $active=if($controls.Mode.SelectedIndex -eq 1){$controls.Unified}else{$controls.Split}
        Copy-BcSelectedDiffLines $active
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
    $filesPageSize=$window.FindName('FilesPageSize')
    $filesPageSize.ItemsSource=@(25,50,100,200)
    $filesPageSize.SelectedItem=$state.limit
    $filesPageSize.Add_SelectionChanged({
        if($null -eq $filesPageSize.SelectedItem -or $state.exportListBusy){return}
        $state.limit=[int]$filesPageSize.SelectedItem
        $state.offset=0
        try{Update-BcViewerList -UseAppliedFilter}catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.Query.Add_TextChanged({Update-BcFilterInfo})
    $controls.Query.Add_KeyDown({param($sender,$e) if($e.Key -eq [Windows.Input.Key]::Enter){try{$state.offset=0;Update-BcViewerList;$e.Handled=$true}catch{$controls.Status.Text=$_.Exception.Message}}})
    $controls.IncompleteDiagnostics.Add_Click({
        try{
            $path=Show-BcIncompleteDiagnostics $Session $window -PresentationMetrics $presentationMetrics -AppliedFilter $state.appliedFilter
            if($path){
                $state.resettingFilters=$true
                try{
                    $humanFilter.SelectedIndex=0;$controls.Category.SelectedIndex=0;$controls.ContentKind.SelectedIndex=0;$controls.PackageFilter.SelectedIndex=0;$controls.ReviewFilter.SelectedIndex=0;$controls.InvestigationFilter.SelectedIndex=0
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
                $humanFilter.SelectedIndex=0;$controls.Category.SelectedIndex=0;$controls.ContentKind.SelectedIndex=0;$controls.PackageFilter.SelectedIndex=0;$controls.ReviewFilter.SelectedIndex=0;$controls.InvestigationFilter.SelectedIndex=0
                $controls.SearchField.SelectedIndex=0;$controls.SearchMode.SelectedIndex=0;$controls.Query.Clear()
                $controls.CaseSensitive.IsChecked=$false;$controls.IncompleteOnly.IsChecked=$false
            }finally{$state.resettingFilters=$false}
            $state.offset=0;Update-BcViewerList
        }catch{$controls.Status.Text=$_.Exception.Message}
    })
    $exportListing={
        param($sender,$eventArgs)
        $csv=$sender -ne $controls.ExportList
        $format=if($csv){'CSV'}else{'TXT'}
        $exportPopup.IsOpen=$false
        if($state.exportListBusy){return}
        $wasEnabled=$controls.GlobalFilters.IsEnabled
        try{
            $all=$sender -eq $controls.ExportCsvAll
            $filter=if($all){@{}}else{$state.appliedFilter.Clone()}
            $scope=if($all){Get-BcExportFilterSummary $null $Session.store.Count}else{Get-BcExportFilterSummary $filter $state.total}
            if(-not $csv){$scope+=' TXT: somente registros completos das condições Arquivos diferentes/Somente A/Somente B; demais itens não são incluídos.'}
            $selection=if($EngineeringExportSelection){& $EngineeringExportSelection $scope}else{Show-BcDirectorySelection -Mode Export -ExportFormat $format -ExportSummary $scope -RootA $Session.initial.rootA -RootB $Session.initial.rootB -Owner $window}
            if($null -eq $selection){return}
            $state.exportListBusy=$true;$controls.GlobalFilters.IsEnabled=$false
            $worker=Start-BcListExportWorker -Session $Session -Directory $selection.Directory -Filter $filter -Csv:$csv
            $owner=if($window.IsVisible){$window}else{$null}
            $result=Show-BcWorkerProgress -Worker $worker -Title ('Exportação '+$format+' em execução') -InitialMessage 'Preparando lista...' -Owner $owner
            if($result.status -ceq 'ListExported'){$controls.Status.Text=($format+' exportado: ')+$result.path+' | Arquivos: '+$result.records}
            else{$controls.Status.Text=('Exportação '+$format+' não concluída: ')+(Get-BcPresentationLabel $result.status)+' | '+$result.diagnostic}
        }catch{$controls.Status.Text=('Falha na exportação '+$format+': ')+$_.Exception.Message}
        finally{
            $state.exportListBusy=$false;$controls.GlobalFilters.IsEnabled=$wasEnabled
            Update-BcFilterInfo
            if($window.IsVisible){[void]$controls.Apply.Focus()}
        }
    }
    foreach($action in @($controls.ExportList,$controls.ExportCsvAll,$controls.ExportCsvFiltered)){
        $action.Add_Click($exportListing)
    }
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
    $wordViewer=@{busy=$false;cache=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal);evidence=$null;all=@();position=0;reads=0;elapsed=0.0;extractionMs=0.0;comparisonMs=0.0;filterMs=0.0}
    $controls.WordMode.ItemsSource=@(
        [pscustomobject]@{Key='Todas';Label='Todas as alterações'}
        [pscustomobject]@{Key='Texto';Label='Somente conteúdo textual legível'}
        [pscustomobject]@{Key='Estrutura';Label='Somente estrutura e formatação'}
    )
    $controls.WordMode.SelectedIndex=0
    function Test-BcWordDiffActive {
        $controls.EvidenceTabs.SelectedItem -eq $controls.DiffTab -and $controls.WordDiffPanel.Visibility -eq 'Visible'
    }
    function Update-BcWordDiffPanel {
        $visible=$controls.WordDiffSource.Items.Count -gt 0 -and $controls.WordDiffToggle.IsChecked
        $controls.WordDiffPanel.Visibility=if($visible){'Visible'}else{'Collapsed'}
        $controls.DiffNativeContent.Visibility=if($visible){'Collapsed'}else{'Visible'}
        $controls.DiffToolbar.Visibility=if($controls.EvidenceTabs.SelectedItem -eq $controls.DiffTab -and -not $visible){'Visible'}else{'Collapsed'}
    }
    function Set-BcWordRows {
        $model=$wordViewer.evidence
        if($null -eq $model){return}
        $projectionClock=[Diagnostics.Stopwatch]::StartNew()
        if(Test-BcWordDiffActive){$wordViewer.all=@(Select-BcWordEvidence $model 'Texto' $controls.WordDiffQuery.Text)}
        else{$wordViewer.all=@(Select-BcWordEvidence $model $controls.WordMode.SelectedItem.Key $controls.WordQuery.Text)}
        $wordViewer.filterMs+=$projectionClock.Elapsed.TotalMilliseconds
        $wordViewer.position=0
        Show-BcWordPage
    }
    function Show-BcWordPage {
        $model=$wordViewer.evidence
        $onDiff=Test-BcWordDiffActive
        $grid=if($onDiff){$controls.WordDiffRows}else{$controls.WordRows}
        $info=if($onDiff){$controls.WordDiffInfo}else{$controls.WordInfo}
        $size=100
        $first=[int]([Math]::Floor($wordViewer.position/$size)*$size)
        $grid.ItemsSource=@(for($i=$first;$i -lt [Math]::Min($first+$size,$wordViewer.all.Count);$i++){
            $row=$wordViewer.all[$i]
            [pscustomobject]@{category=$row.category;change=$row.change;location=$row.location;a=$row.a;b=$row.b;
                previewA=$row.previewA;previewB=$row.previewB;displayA=@(Get-BcWordDisplay $row A);displayB=@(Get-BcWordDisplay $row B)}
        })
        if($grid.Items.Count){
            $grid.SelectedIndex=$wordViewer.position-$first
            $grid.ScrollIntoView($grid.SelectedItem)
        }
        $coverage=if($model.status -eq 'Incompleto'){'Evidência incompleta. A ausência de resultados não confirma igualdade.'}
            elseif($wordViewer.all.Count -eq 0){'Nenhuma divergência observada neste recorte.'}else{$model.status}
        $info.Text=('{0} | Texto: {1} · Estrutura: {2} · Metadados: {3} | Recorte: {4}/{5}. {6}' -f
            $coverage,$model.text,$model.structure,$model.metadata,$(if($wordViewer.all.Count){$wordViewer.position+1}else{0}),$wordViewer.all.Count,($model.diagnostics -join '; '))
        if($onDiff){
            $info.Text='Trechos de texto alterados. Consulte Documento Word para estrutura e metadados. '+$info.Text
            $controls.WordDiffPrevious.IsEnabled=$wordViewer.position -gt 0
            $controls.WordDiffNext.IsEnabled=$wordViewer.position+1 -lt $wordViewer.all.Count
        }else{
            $controls.WordPrevious.IsEnabled=$wordViewer.position -gt 0
            $controls.WordNext.IsEnabled=$wordViewer.position+1 -lt $wordViewer.all.Count
        }
    }
    function Get-BcWordDisplay($Row,[string]$Side) {
        $literal=[string]$Row.$Side
        if(-not $literal.Length){return}
        $tone=if($Side -ceq 'A'){'Remove'}else{'Add'}
        if($Row.category -eq 'Texto' -and $Row.a -and $Row.b -and $Row.a -cne $Row.b -and
            $Row.a.Length+$Row.b.Length -lt 8000 -and ($Row.a+$Row.b) -notmatch '[\r\n]'){
            $spans=[CentralBC.Comparator.WordAlignment]::WordSpans($Row.a,$Row.b,$Side -ceq 'A')
            if($spans.Count){return Get-BcDisplaySegments $literal $literal.Length $spans $tone}
        }
        [pscustomobject]@{text=$literal;tone=$tone}
    }
    function Update-BcWordViewer {
        if($wordViewer.busy -or $state.loadingRecord -or $diagnosticOnly){return}
        $onDiff=Test-BcWordDiffActive
        if(-not $onDiff -and $controls.EvidenceTabs.SelectedItem -ne $controls.WordTab){return}
        $source=if($onDiff){$controls.WordDiffSource.SelectedItem}else{$controls.WordSource.SelectedItem}
        if($null -eq $source){return}
        $wordViewer.busy=$true
        try{
            if(-not $wordViewer.cache.ContainsKey($source.label)){
                # Cache only the active record and bound the number of retained documents.
                if($wordViewer.cache.Count -ge 4){$wordViewer.cache.Clear()}
                $stopwatch=[Diagnostics.Stopwatch]::StartNew()
                $model=Get-BcWordSourceEvidence $Session $source
                $wordViewer.cache.Add($source.label,$model)
                $wordViewer.reads++;$wordViewer.elapsed+=$stopwatch.Elapsed.TotalMilliseconds
                $wordViewer.extractionMs+=$model.extractionMs
                $wordViewer.comparisonMs+=$model.comparisonMs
            }
            $wordViewer.evidence=$wordViewer.cache[$source.label]
            Set-BcWordRows
        }catch{
            $info=if($onDiff){$controls.WordDiffInfo}else{$controls.WordInfo}
            $info.Text='Não foi possível apresentar o documento Word. '+$_.Exception.Message
            throw
        }finally{$wordViewer.busy=$false}
    }
    function Format-BcWordExport($Rows,[string]$Mode) {
        $builder=[Text.StringBuilder]::new()
        [void]$builder.AppendLine('Evidências Documento Word · '+$controls.WordSource.SelectedItem.label)
        [void]$builder.AppendLine('Modo: '+$Mode+' | Cobertura: '+$wordViewer.evidence.status)
        foreach($diagnostic in $wordViewer.evidence.diagnostics){[void]$builder.AppendLine($diagnostic)}
        foreach($item in $Rows){
            [void]$builder.AppendLine(('['+$item.category+'] '+$item.change+' · '+$item.location))
            [void]$builder.AppendLine(('A: '+$item.a));[void]$builder.AppendLine(('B: '+$item.b))
            if($builder.Length -gt 4MB){throw 'Exportação de Word acima do limite de texto.'}
        }
        $builder.ToString()
    }
    function Save-BcWordViewer([bool]$Integral){
        if($diagnosticOnly -or $null -eq $wordViewer.evidence){return}
        $mode=if($Integral){'Todas as alterações'}else{$controls.WordMode.SelectedItem.Label}
        $items=if($Integral){$wordViewer.evidence.rows}else{$wordViewer.all}
        $text=Format-BcWordExport $items $mode
        $choice=if($EngineeringExportSelection){& $EngineeringExportSelection $mode}else{
            Show-BcDirectorySelection -Mode Export -ExportFormat TXT -ExportSummary ('Documento Word · '+$mode) -RootA $Session.initial.rootA -RootB $Session.initial.rootB -Owner $window
        }
        if($choice){
            $stream=[IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($text),$false)
            try{
                $published=[CentralBC.Comparator.TemporaryWorkspace]::PublishWordEvidence($stream,$Session.initial.rootA,$Session.initial.rootIdentityA,
                    $Session.initial.rootB,$Session.initial.rootIdentityB,$choice.Directory,[Threading.CancellationToken]::None)
                $controls.Status.Text='Evidências Word exportadas: '+$published.Path
            }finally{$stream.Dispose()}
        }
    }
    $controls.WordRows.Add_SelectionChanged({
        $controls.WordImageA.Source=$null;$controls.WordImageB.Source=$null
        $controls.WordPreviewPanel.Visibility='Collapsed'
        $row=$controls.WordRows.SelectedItem
        if(-not $row){return}
        foreach($side in @('A','B')){
            $encoded=$row.('preview'+$side)
            if($encoded){
                try{
                    $controls['WordImage'+$side].Source=Convert-BcWicImageFrame ([Convert]::FromBase64String($encoded))
                    $controls.WordPreviewPanel.Visibility='Visible'
                }catch{$controls.Status.Text='Prévia visual Word indisponível: '+$_.Exception.Message}
            }
        }
    })
    function Sync-BcWordSource($From,$To){
        if($wordViewer.busy -or $state.loadingRecord -or $From.SelectedIndex -lt 0){return}
        $wordViewer.busy=$true
        try{$To.SelectedIndex=$From.SelectedIndex}finally{$wordViewer.busy=$false}
        Update-BcWordViewer
    }
    $controls.WordSource.Add_SelectionChanged({try{Sync-BcWordSource $controls.WordSource $controls.WordDiffSource}catch{$controls.WordInfo.Text=$_.Exception.Message}})
    $controls.WordDiffSource.Add_SelectionChanged({try{Sync-BcWordSource $controls.WordDiffSource $controls.WordSource}catch{$controls.WordDiffInfo.Text=$_.Exception.Message}})
    $controls.WordMode.Add_SelectionChanged({if(-not $wordViewer.busy -and $controls.WordMode.SelectedItem){Set-BcWordRows}})
    $controls.WordQuery.Add_TextChanged({if(-not $wordViewer.busy){Set-BcWordRows}})
    $controls.WordDiffQuery.Add_TextChanged({if(-not $wordViewer.busy -and (Test-BcWordDiffActive)){Set-BcWordRows}})
    $controls.WordDiffToggle.Add_Click({try{Update-BcWordDiffPanel;Update-BcWordViewer}catch{$controls.WordDiffInfo.Text=$_.Exception.Message}})
    $controls.WordDiffPrevious.Add_Click({if($wordViewer.position -gt 0){$wordViewer.position--;Show-BcWordPage}})
    $controls.WordDiffNext.Add_Click({if($wordViewer.position+1 -lt $wordViewer.all.Count){$wordViewer.position++;Show-BcWordPage}})
    $controls.WordPrevious.Add_Click({if($wordViewer.position -gt 0){$wordViewer.position--;Show-BcWordPage}})
    $controls.WordNext.Add_Click({if($wordViewer.position+1 -lt $wordViewer.all.Count){$wordViewer.position++;Show-BcWordPage}})
    $controls.WordCopy.Add_Click({
        try{
            if($controls.WordRows.SelectedItems.Count){
                Write-BcViewerClipboard (Format-BcWordExport $controls.WordRows.SelectedItems $controls.WordMode.SelectedItem.Label)
                $controls.Status.Text='Evidência Word copiada.'
            }
        }catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.WordExport.Add_Click({try{Save-BcWordViewer $false}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.WordExportAll.Add_Click({try{Save-BcWordViewer $true}catch{$controls.Status.Text=$_.Exception.Message}})
    $controls.EvidenceTabs.Add_SelectionChanged({param($sender,$e)
        if($e.OriginalSource -ne $controls.EvidenceTabs){return}
        if($controls.EvidenceTabs.SelectedItem -is [Windows.Controls.TabItem]){$controls.EvidenceTabs.SelectedItem.BringIntoView()}
        $controls.EvidenceFontPanel.Visibility=if($controls.EvidenceTabs.SelectedItem -eq $controls.ImageTab){'Collapsed'}else{'Visible'}
        Update-BcWordDiffPanel
        try{Update-BcDeferredEvidence;Update-BcWordViewer}catch{$controls.Status.Text=$_.Exception.Message}
    })
    $controls.Files.Add_SelectionChanged({
        if($state.loadingRecord){return}
        $selectionClock=[Diagnostics.Stopwatch]::StartNew()
        $state.loadingRecord=$true;$phase='Reset'
        $row=$controls.Files.SelectedItem
        if($null -ne $row){$presentationMetrics.selectionAttempts++}
        try{
            if($state.loadedDiffSection){$state.loadedDiffSection.rows=$null}
            $wordViewer.busy=$true
            try{
                $wordViewer.evidence=$null;$wordViewer.cache.Clear();$wordViewer.all=@()
                $controls.WordRows.ItemsSource=$null;$controls.WordSource.ItemsSource=$null;$controls.WordTab.Visibility='Collapsed'
                $controls.WordDiffRows.ItemsSource=$null;$controls.WordDiffSource.ItemsSource=$null;$controls.WordDiffQuery.Clear()
                $controls.WordDiffInfo.Text='';$controls.WordDiffToggle.IsChecked=$false;$controls.WordDiffToggle.Visibility='Collapsed'
            }finally{$wordViewer.busy=$false}
            $state.matchesOffset=0;$controls.ConfirmedMatches.ItemsSource=$null;$controls.ConfirmedMatchesTab.Visibility='Collapsed';$controls.ConfirmedMatchesNotice.Text=''
            $state.selectedView=$null;$state.loadedDiffSection=$null;$state.rawLoaded=$false;$state.rawPageIndex=0;$state.rawPageCount=0;$controls.RawSource.ItemsSource=$null;$controls.RawInfo.Text='';$controls.RawPage.Text='';$controls.RawPrev.IsEnabled=$false;$controls.RawNext.IsEnabled=$false;$controls.RawGo.IsEnabled=$false;$state.structureLoaded=$false;$state.uuidLoaded=$false
            $state.changeIndex=-1;$state.contextIndex=$null;$state.splitFolded=$null;$state.splitFull=$null
            $row=$controls.Files.SelectedItem
            $state.reviewRecordId=if($null -ne $row){[int]$row.Id}else{0}
            Update-BcMarkFile
            $state.reviewableCount=0;$state.memberPendingCount=0;$state.memberWithoutText=0
            $controls.WorkbookSource.ItemsSource=$null;$controls.WorkbookQuery.Clear();$state.workbookQuery='';$state.workbookSearchMode='Auto';$controls.WorkbookSearchMode.SelectedValue='Auto';$controls.WorkbookCondition.SelectedIndex=0;$controls.WorkbookTab.Visibility='Collapsed';$state.package=$null;$state.uuidOffset=0;$controls.UuidTab.Visibility='Collapsed';Update-BcUuidPage
            $controls.ImageSource.ItemsSource=$null;foreach($side in @('A','B')){Reset-BcImageSide $side};$controls.ImageTab.Visibility='Collapsed';$controls.ImageNotice.Text=''
            $state.diffOffset=0;$state.noTextDiffMessage='Selecione um arquivo para consultar a evidência.';$controls.Sections.ItemsSource=$null;$controls.Raw.Text='';$controls.Selected.Text='';$controls.Overview.Text='';Update-BcSideMetadata $null;$state.memberEntries=@();$state.memberParent='';$state.memberContainer=$null;$state.memberHistory.Clear();$controls.MemberQuery.Clear();$controls.MemberCondition.SelectedIndex=0;Apply-BcMemberFilter;$controls.MembersTab.Visibility='Collapsed';$controls.StructureTab.Visibility='Collapsed';$controls.Structure.Text=''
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
                if(-not $diagnosticOnly){
                    $documents=@(Get-BcWordSources $view.detail)
                    if($documents.Count){
                        $controls.WordTab.Visibility='Visible';$controls.WordSource.ItemsSource=$documents;$controls.WordSource.SelectedIndex=0
                        $controls.WordDiffSource.ItemsSource=$documents;$controls.WordDiffSource.SelectedIndex=0
                    }
                }
                $controls.Overview.Text=$view.overview.summary
                Update-BcSideMetadata $view.detail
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
                if($controls.WordDiffSource.Items.Count){
                    $controls.WordDiffToggle.IsChecked=$firstWithRows -lt 0
                    $controls.WordDiffToggle.Visibility=if($firstWithRows -ge 0){'Visible'}else{'Collapsed'}
                    Update-BcWordDiffPanel
                }
                if($controls.WordSource.SelectedItem -and $controls.WordSource.SelectedItem.chain.Count -eq 0){
                    $controls.WordMode.SelectedIndex=0
                    $controls.WordQuery.Clear()
                    $controls.EvidenceTabs.SelectedItem=$controls.WordTab
                }
                elseif($firstWithRows -ge 0){
                    $controls.Sections.SelectedIndex=$firstWithRows
                    if($view.detail.file.TextPolicy -ceq 'DetectedSvgContent' -and $controls.ImageTab.Visibility -eq 'Visible'){$controls.EvidenceTabs.SelectedItem=$controls.ImageTab}
                    elseif($view.detail.package.scanHistory.decision -ceq 'Match' -and $view.diffSections[$firstWithRows].memberPath -cne 'Editor/History.log' -and $controls.ConfirmedMatchesTab.Visibility -eq 'Visible'){$controls.EvidenceTabs.SelectedItem=$controls.ConfirmedMatchesTab}
                    else{$controls.EvidenceTabs.SelectedIndex=0}
                }
                elseif($controls.ConfirmedMatchesTab.Visibility -eq 'Visible' -and ($view.detail.package.scanInvestigationDecision -ceq 'Match' -or $view.detail.package.scanVersion.change -ceq 'Changed')){$controls.EvidenceTabs.SelectedItem=$controls.ConfirmedMatchesTab}
                elseif($books.Count){$controls.EvidenceTabs.SelectedItem=$controls.WorkbookTab}
                elseif($controls.ImageTab.Visibility -eq 'Visible'){$controls.EvidenceTabs.SelectedItem=$controls.ImageTab}
                elseif($controls.WordDiffPanel.Visibility -eq 'Visible'){$controls.EvidenceTabs.SelectedItem=$controls.DiffTab}
                else{$controls.EvidenceTabs.SelectedItem=$controls.OverviewTab}
            }
            $phase='DiffPage'
            $state.loadingRecord=$false
            if($null -ne $row -and $controls.Sections.SelectedItem){
                $controls.DiffInfo.Text='Carregando página de diferenças...'
                $window.Dispatcher.Invoke([Action]{},[Windows.Threading.DispatcherPriority]::Render)
            }
            Update-BcViewerDiff;Update-BcReviewNotice
            Update-BcWordDiffPanel
            $phase='SupplementaryTab';Update-BcDeferredEvidence;Update-BcWordViewer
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
            if($EngineeringInteractionTest){$message+=[Environment]::NewLine+$_.ScriptStackTrace}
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
            if($null -ne $entry){
                $logical=[string]$entry.path
                if($state.memberParent -and -not $logical.StartsWith([string]$state.memberParent+' > ',[StringComparison]::Ordinal)){$logical=[string]$state.memberParent+' > '+$logical}
                $memberPathMenu.Items[0].Tag=$logical;$memberPathMenu.Items[0].IsEnabled=-not [string]::IsNullOrWhiteSpace($logical)
                try{$physical=Get-BcFilePathCopyOptions $Session $controls.Files.SelectedItem;$memberPathMenu.Items[1].Tag=$physical.A;$memberPathMenu.Items[2].Tag=$physical.B;$memberPathMenu.Items[3].Tag=$physical.Both;for($n=1;$n -lt 4;$n++){$memberPathMenu.Items[$n].IsEnabled=-not [string]::IsNullOrWhiteSpace([string]$memberPathMenu.Items[$n].Tag)}}catch{}
            }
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
        finally{$state.window.Close()}
    }else{[void]$state.window.ShowDialog()}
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
    if($summary.InventoryOccurrences){$dc.Totals.Text+=' | '+$summary.InventoryOccurrences+' ocorrências de inventário'}
    if($Session.status -ceq 'ObservedStable'){$dialog.Title='Central BC - Execução e log técnico'}
    if($Session.final.timings){
        $t=$Session.final.timings
        $dc.Totals.Text += [Environment]::NewLine+('Total: {0:N2} s | Inventário: {1:N2} s | Pareamento: {2:N2} s | Comparação e armazenamento: {3:N2} s | SHA-256 final: {4:N2} s | Inventário final: {5:N2} s' -f ($t.totalMs/1000),($t.inventoryMs/1000),($t.pairingMs/1000),($t.comparisonAndConsumerMs/1000),($t.rehashMs/1000),($t.finalInventoryMs/1000))
    }
    $dc.Causes.Add_SelectionChanged({
        $group=$dc.Causes.SelectedItem
        $dc.Paths.ItemsSource=@(if($group){$group.Rows|Select-Object Path,ContentKind,Inventory,@{Name='ObservedLabel';Expression={if($null -eq $_.Observed){'—'}else{$(if($_.LowerBound){'≥ '})+[string]$_.Observed}}}})
        $dc.Affected.Text=if($group){'Arquivos afetados: '+$group.Files+' | '+$group.Label}else{'Selecione uma causa'}
        $dc.Locate.IsEnabled=$false;$dc.CauseDetail.Text=''
    })
    $dc.Paths.Add_SelectionChanged({
        $selected=$dc.Paths.SelectedItem
        $dc.Locate.IsEnabled=($null -ne $selected);$dc.CauseDetail.Text=''
        if($null -eq $selected){return}
        if($selected.Inventory){
            $dc.Locate.IsEnabled=$false
            $dc.CauseDetail.Text=('Inventário incompleto | lado {0} | {1}' -f $selected.Inventory.side,$selected.Inventory.diagnostic)
            return
        }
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
            $result=Save-BcViewerSessionLog $Session $dialog $PresentationMetrics $AppliedFilter
            if($result){[void][Windows.MessageBox]::Show($dialog,('Log técnico salvo em:'+[Environment]::NewLine+$result.Path),'Central BC','OK','Information')}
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


function Show-BcPerformanceReportWindow($Session,$Owner,[string]$Report,[scriptblock]$Clipboard,[scriptblock]$SelectDestination,[scriptblock]$EngineeringInteractionTest){
    $markup=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Desempenho e Volumetria — Central BC" Width="1020" Height="700" MinWidth="450" MinHeight="320"
        WindowStartupLocation="CenterOwner" Background="{DynamicResource BcWindow}" Foreground="{DynamicResource BcText}" FontFamily="Segoe UI">
  <Window.Resources><!-- BcSharedStyles --></Window.Resources>
  <DockPanel Margin="12">
    <StackPanel DockPanel.Dock="Bottom">
      <WrapPanel HorizontalAlignment="Right" Margin="0,6,0,0">
        <Button Name="CopyReport" Content="Copiar relatório completo"/>
        <Button Name="ExportReport" Content="Exportar TXT"/>
        <Button Name="CloseReport" Content="Fechar" IsCancel="True"/>
      </WrapPanel>
      <TextBox Name="ReportStatus" IsReadOnly="True" TextWrapping="Wrap" AutomationProperties.Name="Resultado da ação"/>
    </StackPanel>
    <TextBox Name="Report" FontFamily="Consolas" FontSize="13" IsReadOnly="True" TextWrapping="NoWrap"
             HorizontalScrollBarVisibility="Auto" VerticalScrollBarVisibility="Auto" AutomationProperties.Name="Relatório de desempenho e volumetria"/>
  </DockPanel>
</Window>
'@
    $reader=[Xml.XmlReader]::Create([IO.StringReader]::new((Expand-BcViewerXaml $markup)))
    try{$dialog=[Windows.Markup.XamlReader]::Load($reader)}finally{$reader.Dispose()}
    $dialog.Owner=$Owner
    Set-BcViewerTheme $dialog ($Owner.Tag -eq 'Dark')
    $reportBox=$dialog.FindName('Report')
    $status=$dialog.FindName('ReportStatus')
    $reportBox.Text=$Report
    $dialog.FindName('CopyReport').Add_Click({
        try{
            if($Clipboard){& $Clipboard $Report}
            else{[Windows.Clipboard]::SetText($Report,[Windows.TextDataFormat]::UnicodeText)}
            $status.Text='Relatório copiado.'
        }catch{$status.Text='Falha ao copiar: '+$_.Exception.Message}
    })
    $dialog.FindName('ExportReport').Add_Click({
        try{
            $description='Relatório operacional de desempenho, com caminhos de origem omitidos.'
            $choice=if($SelectDestination){& $SelectDestination $description}else{
                Show-BcDirectorySelection -Mode Export -ExportFormat TXT -ExportSummary $description -RootA $Session.initial.rootA -RootB $Session.initial.rootB -Owner $dialog
            }
            if(-not $choice){$status.Text='Exportação cancelada.';return}
            $published=Export-BcPerformanceReport $Session $choice.Directory $Report
            $status.Text='Relatório salvo em: '+$published.Path
        }catch{$status.Text='Falha ao exportar: '+$_.Exception.Message}
    })
    $dialog.FindName('CloseReport').Add_Click({$dialog.Close()})
    if($EngineeringInteractionTest){
        try{& $EngineeringInteractionTest $dialog}
        finally{$dialog.Close()}
    }else{[void]$dialog.ShowDialog()}
}
