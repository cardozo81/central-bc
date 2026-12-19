# Issue #15 — Rastreabilidade da evolução de UI/UX

Baseline: `5a3dbe5ccaaf7edcc7ae1c489925c855cead5f3d` (main). Branch: `feat/comparador-ui-ux-design-system`. Código de referência: `e71e02984df7afa88f93356f7c57b965d35c0ff3`. Inventário extraído dos dois XAMLs de viewer.ps1 antes e depois. **Evidência estática, não homologação.** Os estados abaixo são iniciais/declarativos: condições dinâmicas continuam nos handlers e nas projeções originais, devendo ser exercitadas no Windows. A localização indica os ancestrais nomeados/cabeçalhos, não coordenadas.

## Matriz macro

| ID | Estado de implementação (código) | Entrega e residual |
|---|---|---|
| UX01 | Parcial | Tokens e estilos centralizados, temas e alto contraste; revisar templates, popups e estados de foco/hover/disabled em Windows. |
| UX02 | Entregue no código | Cabeçalho compacto, status, detalhes, duração e exportação agrupada; verificar ausência de redundâncias em captura real. |
| UX03 | Entregue no código | Pesquisa, condição, revisão e investigação condicional acessíveis; mesmas ações e valores. |
| UX04 | Parcial | Avançados recolhíveis, indicação de critérios ativos, limpeza; revisar agrupamento completo e restauração explícita dos defaults. |
| UX05 | Parcial | Seletor, padrão, mostrar todas, ajuste ao conteúdo da página, lista ampla e tooltips; revisar tamanhos humanos, alertas e todas as colunas em DPI variável. |
| UX06 | Entregue no código | Maximização, splitter, proporção 30:70, árvore recolhível, lista ampla, foco com restauração, scroll; testar resoluções e DPI. |
| UX07 | Parcial | Diff contextual, rótulos A/B, linhas verticais, área ampliada; revisar separador central contínuo e fidelidade visual. |
| UX08 | Parcial | Ações locais agrupadas e toolbar rolável contextual; revisar acessibilidade de todos os comandos e hierarquia de navegação. |
| UX09 | Entregue no código | Zoom existente 10–24 DIP e reset 13 preservados; testar posição, wrap e seleção. |
| UX10 | Entregue no código | Cópia literal do lado realmente clicado e ações existentes; testar clipboard, placeholders, diagnóstico parcial e seleção divergente. |
| UX11 | Entregue no código | Detalhes da sessão, filtros e exportação recolhíveis, diagnóstico existente; testar foco e restauração. |
| UX12 | Entregue no código | Duração a partir de totalMs, datas UTC formatadas, log técnico preservado e duração legível. |
| UX13 | Parcial | Tokens semânticos e alto contraste inicial, seleção com foco; validar todos os estados e contraste real, ícones e teclado. |
| UX14 | Parcial | Estilos transversais, ZIP com splitter/breadcrumb/atalho para diff capturado e A/B de imagem/planilha; revisar estados e todas as evidências especializadas. |

Critério binário conservador de acompanhamento: 7/14 entregues no código (50%); 7/14 parciais (residual de fechamento 50%); 0/14 certificados nesta execução. Não confundir com percentual de esforço, nem contar requisitos parciais como completos. Os requisitos preservados por reaproveitamento ainda exigem teste de regressão.

## Inventário nominal

138/138 controles nomeados de baseline preservados; 74/74 registros diretos de handlers controls/dc preservados. Este inventário é evidência de rastreabilidade nominal, não demonstra equivalência funcional. O aceite precisa comparar filtros, IDs, resultados, hashes, alinhamento oficial e exportação entre baseline e branch. Nenhuma leitura adicional de A/B foi introduzida pelas ações visuais.

| Controle | Tipo anterior | Local anterior | Local novo | Estado declarativo novo | Evento anterior preservado | Aceite dirigido |
|---|---|---|---|---|---|---|
| `ToggleSidebar` | Button | Viewer /  | Viewer /  | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `ToggleFocus` | Button | Viewer /  | Viewer /  | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `HeaderDetails` | StackPanel | Viewer /  | Viewer /  | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `Roots` | TextBlock | Viewer / HeaderDetails / Ambientes e sessão | Viewer / HeaderDetails / Detalhes da sessão | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `Summary` | TextBlock | Viewer / HeaderDetails | Viewer / HeaderDetails | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `SessionNotice` | TextBlock | Viewer /  | Viewer /  | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `FilterBar` | StackPanel | Viewer /  | Viewer /  | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `FilterInfo` | TextBlock | Viewer / FilterBar | Viewer / FilterBar | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `GlobalFilters` | WrapPanel | Viewer / FilterBar | Viewer / FilterBar | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `Category` | ComboBox | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ContentKind` | ComboBox | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters / AdvancedPanel | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `PackageFilter` | ComboBox | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters / AdvancedPanel | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ReviewFilter` | ComboBox | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `InvestigationFilterPanel` | StackPanel | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters | Collapsed; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `InvestigationFilter` | ComboBox | Viewer / FilterBar / GlobalFilters / InvestigationFilterPanel | Viewer / FilterBar / GlobalFilters / InvestigationFilterPanel | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `SearchField` | ComboBox | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters / AdvancedPanel | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `SearchMode` | ComboBox | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters / AdvancedPanel | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `Query` | TextBox | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters | Visible/herdada; habilitado/herdado | TextChanged, KeyDown | Acionar e comparar comportamento original |
| `Apply` | Button | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `CaseSensitive` | CheckBox | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters / AdvancedPanel | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `IncompleteOnly` | CheckBox | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters / AdvancedPanel | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `ClearFilters` | Button | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `IncompleteDiagnostics` | Button | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters | Visible/herdada; False | Click | Acionar e comparar comportamento original |
| `Export` | Button | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters / ExportPanel | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `ExportList` | Button | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters / ExportPanel | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `OpenExport` | Button | Viewer / FilterBar / GlobalFilters | Viewer / FilterBar / GlobalFilters / ExportPanel | Visible/herdada; False | Click | Acionar e comparar comportamento original |
| `Status` | TextBlock | Viewer /  | Viewer /  | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `FileColumn` | ColumnDefinition | Viewer /  | Viewer /  | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `DividerColumn` | ColumnDefinition | Viewer /  | Viewer /  | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `EvidenceColumn` | ColumnDefinition | Viewer /  | Viewer /  | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `NavigationPanel` | DockPanel | Viewer /  | Viewer /  | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `BrowseRoot` | Button | Viewer / NavigationPanel | Viewer / NavigationPanel / FolderTreePanel | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `BrowseUp` | Button | Viewer / NavigationPanel | Viewer / NavigationPanel / FolderTreePanel | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `Directory` | TextBlock | Viewer / NavigationPanel | Viewer / NavigationPanel / FolderTreePanel | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `FolderMode` | CheckBox | Viewer / NavigationPanel | Viewer / NavigationPanel / FolderTreePanel | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `Folders` | TreeView | Viewer / NavigationPanel | Viewer / NavigationPanel / FolderTreePanel | Visible/herdada; habilitado/herdado | SelectedItemChanged | Acionar e comparar comportamento original |
| `Previous` | Button | Viewer / NavigationPanel | Viewer / NavigationPanel | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `Next` | Button | Viewer / NavigationPanel | Viewer / NavigationPanel | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `PageInfo` | TextBlock | Viewer / NavigationPanel | Viewer / NavigationPanel | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `Files` | DataGrid | Viewer / NavigationPanel | Viewer / NavigationPanel | Visible/herdada; habilitado/herdado | MouseDoubleClick, SelectionChanged | Acionar e comparar comportamento original |
| `PanelDivider` | GridSplitter | Viewer /  | Viewer /  | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `EvidencePanel` | DockPanel | Viewer /  | Viewer /  | Visible/herdada; habilitado/herdado | PreviewMouseWheel | Acionar e comparar comportamento original |
| `Selected` | TextBlock | Viewer / EvidencePanel | Viewer / EvidencePanel | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ReviewNotice` | Border | Viewer / EvidencePanel | Viewer / EvidencePanel | Collapsed; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ReviewInfo` | TextBlock | Viewer / EvidencePanel / ReviewNotice | Viewer / EvidencePanel / ReviewNotice | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `SectionPrev` | Button | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; False | Click | Acionar e comparar comportamento original |
| `SectionPosition` | TextBlock | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `SectionNext` | Button | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; False | Click | Acionar e comparar comportamento original |
| `MarkReviewed` | Button | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; False | Click | Acionar e comparar comportamento original |
| `Sections` | ComboBox | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | SelectionChanged | Acionar e comparar comportamento original |
| `Mode` | ComboBox | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | SelectionChanged | Acionar e comparar comportamento original |
| `DiffPrev` | Button | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `DiffNext` | Button | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `ChangePrev` | Button | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `ChangeNext` | Button | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `DiffQuery` | TextBox | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | TextChanged | Acionar e comparar comportamento original |
| `DiffFind` | Button | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `FilterHighlights` | CheckBox | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Collapsed; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `FoldContext` | CheckBox | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `CopyLine` | Button | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `WrapLines` | CheckBox | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `ZoomOut` | Button | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `ZoomReset` | Button | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `ZoomIn` | Button | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `DiffInfo` | TextBlock | Viewer / EvidencePanel | Viewer / EvidencePanel / DiffToolbar | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `EvidenceTabs` | TabControl | Viewer / EvidencePanel | Viewer / EvidencePanel | Visible/herdada; habilitado/herdado | SelectionChanged | Acionar e comparar comportamento original |
| `NoDiff` | TextBlock | Viewer / EvidencePanel / EvidenceTabs / Diff | Viewer / EvidencePanel / EvidenceTabs / DiffTab | Collapsed; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `Split` | DataGrid | Viewer / EvidencePanel / EvidenceTabs / Diff | Viewer / EvidencePanel / EvidenceTabs / DiffTab | Visible/herdada; habilitado/herdado | SizeChanged | Acionar e comparar comportamento original |
| `Unified` | DataGrid | Viewer / EvidencePanel / EvidenceTabs / Diff | Viewer / EvidencePanel / EvidenceTabs / DiffTab | Collapsed; habilitado/herdado | SizeChanged | Acionar e comparar comportamento original |
| `WorkbookTab` | TabItem | Viewer / EvidencePanel / EvidenceTabs | Viewer / EvidencePanel / EvidenceTabs | Collapsed; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `WorkbookNotice` | TextBlock | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `WorkbookSource` | ComboBox | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Visible/herdada; habilitado/herdado | SelectionChanged | Acionar e comparar comportamento original |
| `WorkbookSheet` | ComboBox | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Visible/herdada; habilitado/herdado | SelectionChanged | Acionar e comparar comportamento original |
| `WorkbookCategory` | ComboBox | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Visible/herdada; habilitado/herdado | SelectionChanged | Acionar e comparar comportamento original |
| `WorkbookCondition` | ComboBox | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Visible/herdada; habilitado/herdado | SelectionChanged | Acionar e comparar comportamento original |
| `WorkbookSearchMode` | ComboBox | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `WorkbookQuery` | TextBox | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Visible/herdada; habilitado/herdado | KeyDown | Acionar e comparar comportamento original |
| `WorkbookApply` | Button | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `WorkbookCellEvidence` | Button | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Visible/herdada; False | Click | Acionar e comparar comportamento original |
| `WorkbookPrev` | Button | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `WorkbookNext` | Button | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `WorkbookInfo` | TextBlock | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `WorkbookRows` | DataGrid | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Viewer / EvidencePanel / EvidenceTabs / WorkbookTab | Visible/herdada; habilitado/herdado | SelectionChanged | Acionar e comparar comportamento original |
| `ImageTab` | TabItem | Viewer / EvidencePanel / EvidenceTabs | Viewer / EvidencePanel / EvidenceTabs | Collapsed; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ImageSource` | ComboBox | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Visible/herdada; habilitado/herdado | SelectionChanged | Acionar e comparar comportamento original |
| `ImageNotice` | TextBlock | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ImageLabelA` | TextBlock | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ImagePropertiesA` | TextBlock | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ImageWarningA` | TextBlock | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Collapsed; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ImageA` | Image | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ImageLabelB` | TextBlock | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ImagePropertiesB` | TextBlock | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ImageWarningB` | TextBlock | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Collapsed; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ImageB` | Image | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Viewer / EvidencePanel / EvidenceTabs / ImageTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ConfirmedMatchesTab` | TabItem | Viewer / EvidencePanel / EvidenceTabs | Viewer / EvidencePanel / EvidenceTabs | Collapsed; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ConfirmedMatchesNotice` | TextBlock | Viewer / EvidencePanel / EvidenceTabs / ConfirmedMatchesTab | Viewer / EvidencePanel / EvidenceTabs / ConfirmedMatchesTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `MatchesPrev` | Button | Viewer / EvidencePanel / EvidenceTabs / ConfirmedMatchesTab | Viewer / EvidencePanel / EvidenceTabs / ConfirmedMatchesTab | Visible/herdada; False | Click | Acionar e comparar comportamento original |
| `MatchesNext` | Button | Viewer / EvidencePanel / EvidenceTabs / ConfirmedMatchesTab | Viewer / EvidencePanel / EvidenceTabs / ConfirmedMatchesTab | Visible/herdada; False | Click | Acionar e comparar comportamento original |
| `MatchesPage` | TextBlock | Viewer / EvidencePanel / EvidenceTabs / ConfirmedMatchesTab | Viewer / EvidencePanel / EvidenceTabs / ConfirmedMatchesTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ConfirmedMatches` | DataGrid | Viewer / EvidencePanel / EvidenceTabs / ConfirmedMatchesTab | Viewer / EvidencePanel / EvidenceTabs / ConfirmedMatchesTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `OverviewTab` | TabItem | Viewer / EvidencePanel / EvidenceTabs | Viewer / EvidencePanel / EvidenceTabs | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `Overview` | TextBox | Viewer / EvidencePanel / EvidenceTabs / OverviewTab | Viewer / EvidencePanel / EvidenceTabs / OverviewTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `MembersTab` | TabItem | Viewer / EvidencePanel / EvidenceTabs | Viewer / EvidencePanel / EvidenceTabs | Collapsed; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `MemberQuery` | TextBox | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Visible/herdada; habilitado/herdado | KeyDown | Acionar e comparar comportamento original |
| `MemberCondition` | ComboBox | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Visible/herdada; habilitado/herdado | SelectionChanged | Acionar e comparar comportamento original |
| `MemberApply` | Button | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `MemberPrev` | Button | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `MemberNext` | Button | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `MemberInfo` | TextBlock | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `Members` | DataGrid | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Visible/herdada; habilitado/herdado | SelectionChanged | Acionar e comparar comportamento original |
| `MemberEvidence` | TextBox | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Viewer / EvidencePanel / EvidenceTabs / MembersTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `StructureTab` | TabItem | Viewer / EvidencePanel / EvidenceTabs | Viewer / EvidencePanel / EvidenceTabs | Collapsed; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `Structure` | TextBox | Viewer / EvidencePanel / EvidenceTabs / StructureTab | Viewer / EvidencePanel / EvidenceTabs / StructureTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `UuidTab` | TabItem | Viewer / EvidencePanel / EvidenceTabs | Viewer / EvidencePanel / EvidenceTabs | Collapsed; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `UuidQuery` | TextBox | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `UuidSide` | ComboBox | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `UuidResolution` | ComboBox | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `UuidApply` | Button | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `UuidPrev` | Button | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `UuidNext` | Button | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `UuidInfo` | TextBlock | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `UuidRows` | DataGrid | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Viewer / EvidencePanel / EvidenceTabs / UuidTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `RawTab` | TabItem | Viewer / EvidencePanel / EvidenceTabs | Viewer / EvidencePanel / EvidenceTabs | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `RawSource` | ComboBox | Viewer / EvidencePanel / EvidenceTabs / RawTab | Viewer / EvidencePanel / EvidenceTabs / RawTab | Visible/herdada; habilitado/herdado | SelectionChanged | Acionar e comparar comportamento original |
| `RawPrev` | Button | Viewer / EvidencePanel / EvidenceTabs / RawTab | Viewer / EvidencePanel / EvidenceTabs / RawTab | Visible/herdada; False | Click | Acionar e comparar comportamento original |
| `RawNext` | Button | Viewer / EvidencePanel / EvidenceTabs / RawTab | Viewer / EvidencePanel / EvidenceTabs / RawTab | Visible/herdada; False | Click | Acionar e comparar comportamento original |
| `RawPage` | TextBox | Viewer / EvidencePanel / EvidenceTabs / RawTab | Viewer / EvidencePanel / EvidenceTabs / RawTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `RawGo` | Button | Viewer / EvidencePanel / EvidenceTabs / RawTab | Viewer / EvidencePanel / EvidenceTabs / RawTab | Visible/herdada; False | Click | Acionar e comparar comportamento original |
| `RawInfo` | TextBlock | Viewer / EvidencePanel / EvidenceTabs / RawTab | Viewer / EvidencePanel / EvidenceTabs / RawTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `Raw` | TextBox | Viewer / EvidencePanel / EvidenceTabs / RawTab | Viewer / EvidencePanel / EvidenceTabs / RawTab | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `Totals` | TextBlock | Diagnóstico /  | Diagnóstico /  | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `Causes` | DataGrid | Diagnóstico /  | Diagnóstico /  | Visible/herdada; habilitado/herdado | SelectionChanged | Acionar e comparar comportamento original |
| `Affected` | TextBlock | Diagnóstico /  | Diagnóstico /  | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `Paths` | DataGrid | Diagnóstico /  | Diagnóstico /  | Visible/herdada; habilitado/herdado | SelectionChanged | Acionar e comparar comportamento original |
| `CauseDetail` | TextBox | Diagnóstico /  | Diagnóstico /  | Visible/herdada; habilitado/herdado | Binding/controle ou evento indireto | Verificar acesso/estado e valores |
| `ExportDiagnostic` | Button | Diagnóstico /  | Diagnóstico /  | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |
| `Locate` | Button | Diagnóstico /  | Diagnóstico /  | Visible/herdada; False | Click | Acionar e comparar comportamento original |
| `Close` | Button | Diagnóstico /  | Diagnóstico /  | Visible/herdada; habilitado/herdado | Click | Acionar e comparar comportamento original |

## Controles novos
- `ThemeToggle` — Button; Viewer / 
- `ToggleListWide` — Button; Viewer / 
- `ShowAdvanced` — Button; Viewer / FilterBar / GlobalFilters
- `ShowExports` — Button; Viewer / FilterBar / GlobalFilters
- `AdvancedPanel` — Border; Viewer / FilterBar / GlobalFilters
- `ExportPanel` — WrapPanel; Viewer / FilterBar / GlobalFilters
- `ColumnChooser` — Button; Viewer / NavigationPanel
- `FitColumns` — Button; Viewer / NavigationPanel
- `FolderTreePanel` — Expander; Viewer / NavigationPanel
- `DiffToolbar` — ScrollViewer; Viewer / EvidencePanel
- `DiffTab` — TabItem; Viewer / EvidencePanel / EvidenceTabs
- `MemberContext` — TextBlock; Viewer / EvidencePanel / EvidenceTabs / MembersTab
- `MemberOpenDiff` — Button; Viewer / EvidencePanel / EvidenceTabs / MembersTab

## Verificação

- Conferência estática: dois blocos XAML com tags balanceadas; nomes únicos; nenhum controle ou registro direto de evento da baseline removido.
- Teste focado: `ferramentas/comparador-repositorios/tests/Test-ViewerDesignSystem.ps1` em Windows/STA, tanto PowerShell 5.1 quanto 7. Teste criado, não executado aqui.
- Homologação: 1366×768, 1920×1080, 2560×1440; 100/125/150% DPI; claro/escuro/alto contraste; maximizar/restaurar, splitter, F11/Esc, lista ampla, árvore e filtros; todas as abas, seleção, paginação, ZIP/membro, scroll H/V, zoom, cópia literal A/B, estado parcial e evidências indisponíveis; comparar IDs, condição/revisão, hashes, spans e conteúdo oficial da baseline; exportações ZIP/TXT/log. Medir área útil e responsividade sem testes volumétricos redundantes.
- Proibido merge sem autorização explícita e fechamento dos critérios. Não fechar issue ou excluir branch nesta fase.
