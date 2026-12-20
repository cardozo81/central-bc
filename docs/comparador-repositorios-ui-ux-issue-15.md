# Issue #15 — Rastreabilidade da evolução de UI/UX

A matriz relaciona os controles e as projeções em `runtime/viewer.ps1` e `runtime/presentation.ps1` aos testes em `ferramentas/comparador-repositorios/tests`. DesignSystem, Xaml e Interaction correspondem aos scripts Test-Viewer de mesmo sufixo. Presentation corresponde a Test-Presentation.ps1. Os resultados de execução e o estado de certificação por revisão estão registrados na issue #15.

## Matriz UX01–UX14

| Requisito | Área | Implementação disponível no código | Teste associado | Homologação dirigida |
|---|---|---|---|---|
| UX01 | Recursos compartilhados | Expand-BcViewerXaml e aplicação de tema nas duas janelas | DesignSystem | Popups, estados e alto contraste |
| UX02 | Cabeçalho | Estado, duração, detalhes e exportação | Interaction | Contagens e avisos em janela estreita |
| UX03 | Filtros frequentes | Pesquisa, condição e revisão no cabeçalho | Interaction | Ordem e legibilidade |
| UX04 | Filtros avançados | Painel recolhível, indicador e restauração | Interaction | Operação por teclado |
| UX05 | Listagem | Colunas opcionais, bytes exatos e lista ampla | DesignSystem, Interaction | Larguras e truncamento |
| UX06 | Layout | Splitter, árvore, foco e restauração | Xaml, Interaction | Redimensionamento e DPI |
| UX07 | Diff bilateral | Cabeçalhos A/B, divisor entre lados, EOL, linhas e ausência | DesignSystem, Interaction | Continuidade do divisor e alinhamento |
| UX08 | Navegação | Controles locais de seção, alteração, página e busca | Interaction | Ordem de navegação |
| UX09 | Zoom | Fonte de evidência de 10 a 24 DIP, restauração em 13 DIP | Interaction | Zoom com quebra e deslocamento |
| UX10 | Cópia | Resolução da célula e cópia de linha com EOL | Interaction | Teclado e clipboard do operador |
| UX11 | Detalhes | Diagnóstico, execução, filtros e exportações sob demanda | Xaml, Interaction | Retorno de foco |
| UX12 | Métricas | Duração efetiva e datas UTC no viewer e log técnico | Presentation, Interaction | Leitura de sessão parcial |
| UX13 | Acessibilidade | Foco, nomes acessíveis, contraste por tema e metadados selecionáveis | DesignSystem, Interaction | Leitor de tela, alto contraste e 100/125/150% DPI |
| UX14 | Evidências | Entrada por nível nos ZIPs observados, retorno com seleção, página e filtros, diff do membro e propriedades bilaterais de imagem | Presentation, Interaction | Troca de abas, estados vazios e ZIP aninhado |

R02 abrange o layout adaptável e a leitura bilateral. R03 requer acesso a cada recurso inventariado, inclusive por teclado. R04 reúne os recursos cromáticos locais, a navegação de pacotes a partir da evidência capturada e o resumo compacto da sessão.

## R05 — Janela de resultados

| ID | Implementação | Verificação |
|---|---|---|
| R05.01 | Recursos de superfície, navegação, interação e evidências compartilhados pelas janelas de resultados e diagnóstico | Construção XAML nos dois hosts |
| R05.02 | Paletas claro/escuro, seleção, item ativo, popup e estados desabilitados | Pares de contraste e resolução do fundo no template do seletor |
| R05.03 | Templates próprios nos controles de entrada e navegação. Tabelas, árvores e itens de menu preservam os apresentadores e operações nativas com estilos do viewer | Testes de componentes e de interação |
| R05.04 | Faixa institucional, estado, início, término, tempo total e exportações | Dados da sessão e renderizações |
| R05.05 | Navegação recolhível para resultados, execução, sessão e tema | Conferência de acesso e layout |
| R05.06 | Superfície de filtros e barras locais, campo de pesquisa identificado e avançados recolhíveis | Regressões de filtro e aplicação dos termos |
| R05.07 | Geometrias vetoriais para navegação, tipos e abas | Renderizações |
| R05.08 | Caminho com ícone, paginação e colunas preservadas | Seleção e virtualização |
| R05.09 | Etiquetas com texto e cores semânticas de condição e revisão | Regressão das classificações existentes |
| R05.10 | Azul para A, verde para B, identificação textual nos cabeçalhos de evidência | Contraste e renderizações |
| R05.11 | Campos selecionáveis de metadados A/B, a partir da evidência disponível | Caminho, SHA-256 e estados ausentes |
| R05.12 | Abas com ícones e seleção contrastante. Os controles locais do diff ficam na própria aba | Interação e disponibilidade das abas |
| R05.13 | Grelha bilateral com numeração, divisor, EOL, alinhamento e realces originais | Regressão de alinhamento, busca, cópia e paginação |
| R05.14 | Segoe UI, Consolas, superfícies delimitadas e espaçamento compacto | Renderizações com altura e escala variáveis |
| R05.15 | Diagnóstico e detalhes com os mesmos recursos de cores, botões, foco e tabelas | Construção e captura do diagnóstico |
| R05.16 | Renderização do WPF com dados sintéticos nos temas claro e escuro | Artefato do workflow e conferência de homologação |

A janela mantém a barra de título nativa, o scroll sincronizado do diff e os mecanismos de redimensionamento das colunas. Limites do protótipo sem equivalente no fluxo existente incluem edição da configuração a partir dos resultados e contagens de correspondências por linha. A disponibilidade de versão, hashes, tamanho e data depende do material observado na sessão. Escalas simuladas de rasterização exercitam o layout em DIP. A homologação no monitor real inclui teclado, menus e alto contraste do Windows.

Título, estado, tempos e filtros frequentes permanecem na superfície fixa da janela. Detalhes da sessão, filtros avançados e opções de exportação abrem um por vez sobre a área de resultados, sem deslocar o cabeçalho ou reduzir o painel do diff. Somente o conteúdo de detalhes e filtros avançados tem rolagem local quando necessário. Os blocos do cabeçalho usam as contagens observadas antes dos filtros posteriores. A lista informa o total do recorte aplicado e permite escolher o tamanho da página. Os filtros de ZIP e de correspondência ficam junto aos filtros frequentes, quando aplicáveis. O topo oferece exportação direta do log técnico. A opção Configuração consulta a configuração observada, e Ajuda abre o manual local. O atalho **Conteúdo ZIP** aparece quando a evidência do arquivo oferece essa aba.

### Seleção, cópia e comandos da sessão

Use Shift para intervalos e Ctrl para selecionar linhas separadas. No diff lado a lado, selecione células do mesmo lado. No modo unificado, linhas comuns podem acompanhar a seleção de um lado. **Copiar linhas**, Ctrl+C ou o menu contextual transferem a seleção da página visível na ordem do diff, com os terminadores capturados. O texto de contexto recolhido e as células sem linha real ficam fora da cópia. O diagnóstico parcial mantém a restrição de cópia de conteúdo. Os campos de metadados, os detalhes da sessão e o status com o caminho de exportação podem ser selecionados.

**Restaurar padrão visual** recupera a ordem declarada, as larguras e a visibilidade. **Exportar log** solicita uma pasta, usa o mesmo contrato do log técnico do diagnóstico e informa o resultado no rodapé. Os comandos de visualização e de exportação ficam em grupos próprios.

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
- Teste focado: `ferramentas/comparador-repositorios/tests/Test-ViewerDesignSystem.ps1` em Windows/STA, tanto PowerShell 5.1 quanto 7. O workflow do comparador exercita ambos os hosts.
- Homologação: 1366×768, 1920×1080, 2560×1440; 100/125/150% DPI; claro/escuro/alto contraste; maximizar/restaurar, splitter, F11/Esc, lista ampla, árvore e filtros; todas as abas, seleção, paginação, ZIP/membro, scroll H/V, zoom, cópia literal A/B, estado parcial e evidências indisponíveis; comparar IDs, condição/revisão, hashes, spans e conteúdo oficial da baseline; exportações ZIP/TXT/log. Medir área útil e responsividade sem testes volumétricos redundantes.
- Proibido merge sem autorização explícita e fechamento dos critérios. Não fechar issue ou excluir branch nesta fase.
