# Documentação Técnica — Celacantoapp

> Última atualização: 2026-11-10. Este documento descreve como o app funciona, como as partes se
> interligam e quais pontos merecem atenção. Mantenha-o atualizado conforme o código evoluir.

## 1. Visão geral

Aplicativo Flutter (Android/iOS/Windows/macOS) para gestão de calibração de instrumentos/ferramentas
e execução de projetos de medição em campo (ex: qualificação de fluxo laminar, ar comprimido, cabines
de exaustão, HVAC). Um operador escaneia/digita a TAG de cada instrumento exigido pelo escopo do
projeto, o app valida se a calibração está em dia, captura leituras de displays via OCR, e gera um
relatório Word (.docx) preenchido a partir de um template.

Funciona **offline-first**: todo dado é gravado localmente (SQLite) e sincronizado com o Firestore
quando há conexão.

- **Projeto Firebase**: `ocrion-eda2a` (Android, iOS, macOS, Windows — ver [firebase_options.dart](lib/firebase_options.dart)).
- **Dart SDK**: `^3.11.5`.

## 2. Camadas do código (`lib/`)

- **Páginas (UI)**: `main.dart` (login), `home_page.dart`, `cadastro_page.dart`, `novo_projeto_page.dart`,
  `gestao_ferramentas_page.dart`, `perfil_page.dart`, `editar_banco_dados_page.dart`,
  `qr_code_scanner_page.dart`, `captura_ocr_page.dart`.
- **Serviços**: `auth_service.dart` (login/cadastro/Firebase Auth), `instrumento_service.dart`
  (busca/sincronização híbrida de instrumentos, local + nuvem), `relatorio_service.dart` (geração do
  Word), `database_helper.dart` (SQLite local, singleton).
- **Modelos**: `usuario_model.dart`, `empresa_model.dart`, `instrumento_model.dart`, `projeto_model.dart`,
  `leitura_model.dart`.
- **Utilitários**: `validadores.dart` (CPF/CNPJ/e-mail), `firestore_colecoes.dart` (nomes de coleções
  centralizados).

## 3. Navegação

```mermaid
graph TD
    Login[main.dart - Login] --> Home[home_page.dart]
    Home --> Cadastro[cadastro_page.dart]
    Home --> NovoProjeto[novo_projeto_page.dart]
    Home --> Gestao[gestao_ferramentas_page.dart]
    Home --> Perfil[perfil_page.dart]
    Home -->|apenas admin| EditarBanco[editar_banco_dados_page.dart]
    NovoProjeto --> QrScanner[qr_code_scanner_page.dart]
    NovoProjeto --> CapturaOcr[captura_ocr_page.dart]
```

## 4. Fluxos principais

### 4.1 Login / Cadastro (`auth_service.dart`)
- Autenticação real via **Firebase Auth** (email/senha). O perfil (`operador`/`supervisor`/`admin`) e
  demais dados ficam no Firestore (`usuarios`) e em cache local (SQLite).
- O cadastro administrativo usa a callable `cadastrarUsuario`: a Cloud Function valida o chamador,
  cria a conta via Admin SDK e grava o perfil no Firestore sem substituir a sessão do supervisor.
  A senha não é persistida no SQLite nem no documento do usuário; somente administradores podem
  criar outro usuário com perfil `admin`.
- `loginLocal` tenta login online primeiro; só recorre à sessão do Firebase Auth em cache
  (`_auth.currentUser`) quando o erro é especificamente de rede (`network-request-failed`/`timeout`) —
  uma rejeição real de credencial (senha errada, conta desabilitada) nunca usa esse fallback.
- A sessão é mantida entre aberturas do app: `PaginaInicial` (`main.dart`) chama
  `AuthService.restaurarSessao()` e abre direto a `HomePage` enquanto houver `currentUser` e o usuário não
  tiver tocado em "Sair". "Sair" (`AuthService.sair()`) só grava um marcador em `SessaoLocal`
  (`flutter_secure_storage`); a credencial do Firebase permanece para o login offline em campo.
  O próximo login bem-sucedido remove o marcador. Não existe limite de inatividade: a restauração lê o
  perfil primeiro do cache local do Firestore (`Source.cache`), para não cair no login com rede lenta.
- O domínio da empresa (`dominioEmpresa`) é extraído do e-mail (parte após `@`) e é o campo usado para
  isolar dados por empresa/tenant em todas as coleções.

### 4.2 Gestão de Ferramentas (`gestao_ferramentas_page.dart` + `instrumento_service.dart`)
- CRUD de instrumentos na coleção `instrumentos` (doc ID = TAG em maiúsculas).
- `InstrumentoService.listarPorDominio` mostra o cache local imediatamente e depois atualiza com a
  nuvem (filtrando por `dominio_empresa`), persistindo de volta no SQLite.
- Botões de **Exportar/Importar Planilha** (xlsx/csv) permitem edição em massa: exporta os dados
  atuais, o usuário edita no Excel, reimporta e os campos não vazios sobrescrevem os existentes
  (campos vazios na planilha não apagam dados já cadastrados).
- Existe também um script standalone (`scripts/import_ferramentas/import.js`, Node + firebase-admin)
  usado uma única vez para importar a planilha `SIVS_PADROES_*.xlsx` — não faz parte do app em si.

### 4.3 Novo Projeto (`novo_projeto_page.dart`)
1. Escolhe/cadastra a empresa (`EmpresaModel`, coleção `empresas`, doc ID = CNPJ só com dígitos; até a 1.3.0 era o domínio). Trocar a empresa
   ou o tipo de projeto no meio do fluxo limpa as ferramentas/leituras já validadas.
2. Escolhe o tipo de projeto (`_escoposETestes`), que determina a lista de ferramentas exigidas.
3. Para cada ferramenta exigida: escaneia QR ou digita a TAG (`_processarValidacaoFerramenta` →
   `InstrumentoService.buscarPorTag`). A TAG deve começar com o prefixo esperado (`_prefixosPorTipo`).
   - Se a calibração estiver **válida**: segue.
   - Se estiver **vencida**: supervisor/admin apenas confirmam o uso em um diálogo (sem código nem motivo; fica no
     histórico com método `privilegio_perfil`). O técnico solicita liberação por supervisor via TOTP online (`validarCodigoLiberacao`)
     ou via autorização offline assinada (`validarAutorizacaoOffline`) quando houver um `projetoId`.
     No modo offline, o técnico gera uma solicitação contextual; o supervisor assina com Ed25519 no
     próprio dispositivo e o técnico verifica a assinatura com a chave pública previamente sincronizada.
4. Opcionalmente captura leituras de displays via OCR (`captura_ocr_page.dart`, ML Kit).
5. `_criarProjetoFinal` (protegido contra duplo toque via `_salvandoProjeto`) grava o projeto como
   `rascunho` em `projetos` (Firestore + SQLite) e o envia para revisão. A emissão do Word ocorre
   somente depois das duas aprovações (ver abaixo).

### 4.3.1 Aprovação em duas instâncias (`projetos_realizados_page.dart`)
- `emRevisao` → **elaborador** (perfil redator, ou admin) revisa os resultados na mesma tela de revisão
  (pode corrigir leituras) e aprova → `aprovadoElaborador` (histórico `valorNovo: aprovado_elaborador`).
- Leitura corrigida na revisão (elaborador ou supervisor) recalcula o resultado do ensaio — conformidade,
  média e DPR, que o relatório usa — com o mesmo cálculo da execução (`lib/calculo_resultado_ensaio.dart`,
  `CalculoResultadoEnsaio.dosPontos`). "Informativo" e a conformidade marcada à mão (ensaio sem critério
  calculado) são mantidos; a visualização com verificações continua com as verificações do técnico. Uma
  mudança de conformidade entra no histórico (`campo: resultadoEnsaio.conforme`, `origem: revisao_recalculo`).
- `aprovadoElaborador` → **supervisor** (ou admin) revisa, confirma a aprovação irreversível e informa a
  conclusão → `aprovado`; o .docx é gerado. O admin pode fazer as duas aprovações.
- Envio por e-mail e download só ficam disponíveis com status `aprovado` (botão "Baixar / enviar relatório"
  e diálogo "Relatório pronto"). O e-mail não é mais enviado automaticamente na aprovação.
- `firestore.rules`: o redator só pode alterar `pontosLeitura`/`resultadosEnsaios`/`status`/`history` de um projeto em
  `emRevisao`, levando-o no máximo a `aprovadoElaborador`; o técnico só grava status até `emRevisao`.
  Ninguém (nem supervisor/admin) grava `aprovado` sem o projeto estar antes em `aprovadoElaborador`
  (`transicaoDeAprovacaoValida`), e nenhum projeto é criado já aprovado.
- As Functions de geração/e-mail (`carregarProjetoAprovado`) exigem `status == 'aprovado'`, perfil
  supervisor/admin e, no histórico, a entrada `aprovado_elaborador` antes da `aprovado`
  (`aprovadoEmDuasInstancias` em `functions/relatorio_documento.js`). Projetos aprovados antes das duas
  instâncias não podem mais ser baixados/enviados.

### 4.3.2 Layout e tema (`lib/app_theme.dart`)
- `AppTheme.claro` (Material 3, cores da marca em `AppCores`) é o tema único: app bars, cartões, campos e
  botões não devem definir cores próprias (exceto telas de câmera, com fundo escuro).
- Responsividade: `Tela.paddingConteudo(context, larguraMaxima: ...)` centraliza o conteúdo rolável em
  telas largas; `Tela.ehCompacta/ehLarga` usam os pontos de quebra 600/1024 px. O menu principal mostra
  1/2/3 colunas por largura; o login mostra um painel da marca a partir de 900 px; a Elaboração mostra a
  pré-visualização lateral a partir de 1000 px (abaixo disso, botão "Pré-visualizar").
- Dropdowns usam `isExpanded: true` e campos de largura fixa ficam em `Wrap`, para não estourar em tablet.
- `test/layout_responsivo_test.dart` renderiza login e menu (todos os perfis) em celular, tablet em pé/deitado
  e computador e falha em qualquer overflow.

### 4.4 Geração de Relatório (`relatorio_service.dart`)
- A aprovação chama `gerarRelatorioDocx` para os tipos Fluxo Laminar e Pesagem, enviando somente o
  ID do projeto e o template esperado. A Function relê o projeto aprovado no Firestore, valida
  domínio/status/conclusão e ignora qualquer dado estruturado enviado pelo cliente antes de usar os
  modelos em `functions/templates/`.
- Para os demais tipos, a aprovação chama `gerarRelatorioSistema` com apenas o ID do projeto.
  A Function verifica o domínio, o status aprovado e a conclusão auditada; depois reconstrói os
  blocos em `functions/relatorio_documento.js` a partir do Firestore antes de renderizar. A prévia
  continua usando o construtor Flutter, e a regeneração usa os dados aprovados sem nova aprovação.
- As funções salvam o arquivo no Storage e devolvem uma URL com token de download; senhas e dados de
  autenticação nunca entram no documento.

### 4.5 Envio por e-mail (`enviarRelatorioEmail`)
- Depois de gerar o DOCX, o envio é feito pelo botão "Enviar e-mail" do diálogo de ações (não há envio
  automático). O app chama a callable com apenas `projetoId`. O backend reconstrói o mesmo
  anexo a partir do Firestore, valida o domínio do solicitante e envia ao e-mail do usuário autenticado.
- O diálogo de ações também permite reenviar o relatório depois da aprovação ("Baixar / enviar relatório").
- O transporte atual é SMTP Gmail (`smtp.gmail.com:465`, remetente padrão
  `djmikenapoleao@gmail.com`) usando Nodemailer. A app password fica exclusivamente no Secret Manager,
  no segredo `SMTP_APP_PASSWORD`.
- Cada tentativa gera um documento em `relatorios_email` com estado `iniciando`, `enviado` ou `falhou`,
  projeto, destinatário, usuário solicitante, template, caminho do Storage e mensagem do SMTP quando houver.
- Configuração operacional, feita no terminal sem colocar o valor em arquivos:

  ```text
  firebase functions:secrets:set SMTP_APP_PASSWORD
  firebase deploy --only functions:enviarRelatorioEmail
  ```

  O primeiro comando deve receber uma app password do Gmail com autenticação em dois fatores habilitada.
  O valor não deve ser salvo no repositório, em `CREDENCIAIS_TESTE.md` ou no código.

### 4.6 Sincronização offline → nuvem
- **Sempre local primeiro.** Toda gravação de campo (pontos, resultados, ferramentas, paralelismo, histórico,
  status) vai para o SQLite e marca o projeto como pendente (`sincronizado = 0`, `versaoLocal + 1`). Só a
  sincronização marca `sincronizado = 1`, e só se `versaoLocal` não mudou durante o envio.
- Com a persistência offline do Firestore ligada, uma gravação sem internet não dá erro: fica esperando a
  conexão. Por isso toda espera pela nuvem tem prazo (`DatabaseHelper.limiteNuvem`, 15 s) e a sincronização
  inicial do `main()` roda em segundo plano.
- `DatabaseHelper.sincronizarProjetosPendentes()` roda no `main()`, após o login, quando a conexão volta, após
  cada gravação dos serviços e pelo botão manual da `HomePage`. Pedidos durante um envio em andamento geram mais
  uma rodada ao final.
- Envio por diferença (`sincronizacao_projeto.dart`): lê o documento direto do servidor e manda só os campos de
  campo que mudaram (`ferramentasEscaneadas`, `leiturasOcr`, `pontosLeitura`, `resultadosEnsaios`,
  `paralelismo`), o histórico novo por `arrayUnion` e o status só se o do aparelho estiver à frente. Projeto que
  não existe na nuvem vai inteiro. Salas e máquinas nunca são reenviadas (as regras recusam o técnico).
- Relatório já aprovado na nuvem, ou recusa de permissão com a nuvem em aprovação, encerra a pendência local:
  a nuvem prevalece.
- Download (`ProjetoService.sincronizarDominio`): envia as pendências antes, lê do servidor, não sobrescreve
  projeto com pendência local e apaga do aparelho os projetos já enviados que não existem mais na nuvem.
- **Limpar Cache e Recarregar** (`limpeza_cache_service.dart`, menu principal): envia pendências; se sobrar alguma
  ou o servidor não responder, não apaga nada. Senão recria o SQLite e baixa empresas, sistemas, instrumentos,
  resumos, usuários e projetos. Empresas que existem só no aparelho são mantidas (até a 1.3.0 a nuvem guardava uma empresa por domínio).
- Após o login, `OfflineAuthorizationService.sincronizarChavesOnline()` atualiza o cache local das
  chaves públicas dos supervisores do mesmo domínio. Antes de marcar um projeto como sincronizado,
  tokens `offline_assinada` encontrados no histórico passam por `validarAutorizacaoOffline`.
- A callable verifica Ed25519, validade, domínio e nonce em transação Firestore, registra a auditoria
  em `liberacoes` e impede a reutilização server-side em `autorizacao_offline_nonces`. A assinatura
  local continua sendo a decisão offline; a reconciliação posterior é a confirmação definitiva no servidor.
  Para permitir sincronização tardia, o backend aceita a reconciliação por até 30 dias após a expiração
  do pedido, sem ampliar o prazo de uso offline no dispositivo.

### 4.7 Elaboração por equipamento (`elaboracao_relatorio_page.dart`)
Ajustes da reunião de 2026-10-29 com a cliente.
- **Só o HVAC** mantém a estrutura máquina → sala → filtro. Fluxo Laminar, Pesagem, Capela e CSB são
  um **único equipamento**: 1 projeto = 1 equipamento, identificado no campo "Equipamento / Sistema"
  (ex.: "Fluxo Laminar 1", "HVAC 3") e criado na própria elaboração.
- Internamente o equipamento é uma `SalaModel` sem `handlingUnitId` nem filtros, renomeada com a
  identificação ao salvar. As funções que decidem "HVAC ou equipamento" olham para `tipoProjeto` (app)
  ou para a ausência de máquina/filtros (`ehEquipamento` em `functions/criterios_contagem.js`).
- A configuração de cada ensaio fica em `configEnsaios[<tipo>]` (JSON):

  | Chave | Uso |
  |---|---|
  | `pontos` | quantidade de pontos, sem máximo (recuperação/queda = 3 e visualização = 1 são fixos) |
  | `nomeFiltro`, `dimensoesFiltro` | filtro único do ensaio fora do HVAC e dos tipos com filtros no equipamento (hoje só Capela os ignora; Fluxo Laminar, CSB e Pesagem cadastram filtros) |
  | `estado` | `repouso`, `operacao` ou `ambos` — só Contagem e Ruído; ausente = os dois; `unico` (ruído da Capela e da Cabine de Amostragem) = sem separar por estado (`EstadosMedicao.unico`/`SEM_ESTADO`) |
  | `classe_<estado>` | Contagem: `Grau A`–`Grau D` (IN 35) ou `ISO 5`–`ISO 8` |
  | `criterioMax_<estado>`, `criterioMax5um_<estado>` | limites de 0,5 µm e 5 µm (pré-preenchidos pela classe, editáveis) |
  | `localizacoes`, `criterio` | velocidade e critério livre (o campo "Critério" mostra a unidade do teste, `unidadeDoCriterio`; `Informativo` = teste sem critério, a conformidade já vem marcada como Informativo em campo). `mediaEsperada` saiu da elaboração em 26/11/2026 (o Word mostra o critério da velocidade no lugar) |
  | `velocidadeMin`, `velocidadeMax`, `desvioMax` | critério da velocidade (Fluxo Laminar, Pesagem, CSB): média mín./máx. em m/s e DPR máx. em %. Ausente = 0,36 / 0,54 / 15; apagado = sem limite daquele lado |
  | `tipoFumaca`, `sentidoFluxo` | visualização (Pesagem e Fluxo Laminar; o horizontal não usa) |
  | `equipamento.tipoFluxo` | Fluxo Laminar: `vertical` (padrão), `horizontal` ou `modulado` (chave `equipamento`, não é um ensaio) |
  | `equipamento.pontosAmostragem` | Nitrogênio, Ar Comprimido e Ar Climatizado: `[{ponto, amostra, externo}]` (nome/TAG, nº da amostra; `externo` = ponto de referência do Ar Climatizado) |
  | `parametros` | ensaios por análise: parâmetros escolhidos `[{chave, minimo, maximo, esperado, informativo}]` (gravados ao salvar; ausente = todos os do catálogo) |

- **Filtros cadastrados no equipamento (Fluxo Laminar, CSB e Pesagem):** o equipamento guarda os filtros
  em `SalaModel.filtros` (classe H13/H14, dimensões e quantidade), cadastrados na seção "Equipamento" da
  elaboração (`_temFiltrosNoEquipamento`; o tipo de fluxo só existe no Fluxo Laminar). Projetos antigos de
  CSB/Pesagem, sem filtros cadastrados, continuam usando `nomeFiltro`/`dimensoesFiltro` por ensaio.
  Avaliação e
  integridade têm um ponto por unidade de filtro; a velocidade usa `pontos` por filtro
  (`NormaCalculoService`). Em campo, a conformidade da velocidade é automática e cada filtro precisa
  atender o critério sozinho (`RegrasPesagem.velocidadeConformePorFiltro` + `CriterioVelocidade`,
  espelho de `criterioDeVelocidade` no backend). O tipo de fluxo horizontal tem uma única verificação
  na visualização ("dinâmica do fluxo de ar") e não registra tempo de dissipação.
- **Capela de Exaustão:** a velocidade pede só "Pontos por abertura" (a Capela não tem filtro, média esperada
  nem critério livre; o critério vem de cada abertura do visor) e o Nível de Ruído não é separado em
  repouso/operação (`estado: unico`, gravado ao salvar a elaboração). O modelo `capela_de_exausto.docx` ainda tem
  a coluna "Estado" da tabela de ruído, que sai com "-".
  Desde a 1.3.1 a Capela também tem Vazão de Insuflação e Diferencial de Pressão (opcionais; o elaborador
  marca só se o cliente pedir). Vazão: `pontos` (difusores), `criterio` (trocas/h), `local` (sala onde a capela
  está) e `volumeSala` (m³, para o nº de trocas). Pressão: `configEnsaios.pressao.ambientes`
  `[{maior, menor, minimo, maximo}]`, um ponto por linha (`NormaCalculoService.ambientesDePressao`). Ficam fora
  de `pares` (os pares de salas do HVAC) para a visualização da capela continuar com um único ponto.
- A Indução de Contaminação vale para CSB e Fluxo Laminar.
- **Nitrogênio, Ar Comprimido e Ar Climatizado (análises por ponto de amostragem, 26/11/2026):** a elaboração
  cadastra os pontos (nome/TAG e nº da amostra; no Ar Climatizado, um ponto externo de referência) e, em cada
  ensaio, os parâmetros analisados com o critério editável (padrão = relatórios CCR-OUT26-002, CCR-OUT26-108 e
  CCR-NOV26-057; "Informativo" = sem critério; qualitativos como Odor/Cor/Fungos patogênicos comparam o texto
  exigido). Em campo há um valor por ponto × parâmetro (`RegrasAnalises.celulas`, rótulo "PTN-356 — Oxigênio
  (ppm)"), digitado como texto (`<1`, `Ausente`; o número é o primeiro valor do texto). A conformidade é
  automática; a Relação I/E (fungos do ponto ÷ fungos do externo, critério < 1,5) é calculada e não é digitada.
  A I/E é cortada (não arredondada) em duas casas, como no relatório da cliente, e julgada por esse valor.
  O ponto externo só mede os parâmetros com `noPontoExterno` (fungos e CO₂); os fungos dele são só referência
  (`referenciaNoExterno`: critério "N/A", sem julgamento). Regras em `lib/regras_analises.dart`
  com espelho em `functions/regras_analises.js` (mudar os dois juntos).
  Ferramentas: Nitrogênio = Amostrador de Ar e Cromatógrafo Gasoso; Ar Comprimido = Cromatógrafo Gasoso. No Ar
  Climatizado o relatório de referência não tem a tabela de instrumentos: Amostrador de Ar, Analisador de CO2,
  Termohigrômetro e Termo-Anemômetro são provisórios e o Material Particulado ainda não exige ferramenta
  (aguardando a cliente).

- Limites da Contagem: `lib/criterios_contagem.dart` com espelho em `functions/criterios_contagem.js`
  (mesma tabela; mudar os dois juntos). Grau D em operação não tem limite na IN 35 (impresso "-").
- Pontos exigidos em campo = `pontos` × número de estados escolhidos
  (`NormaCalculoService.pontosExigidosParaExecucao`, espelhado em `relatorio_documento.js`).
- Pesagem e Fluxo Laminar usam em campo os mesmos campos próprios de visualização (duas verificações
  e tempo de dissipação) e de paralelismo (L e X por ponto, ângulo calculado).
- "Resumo do teste" e observações do técnico: no máximo 5 linhas (`lib/limite_observacoes.dart` e
  `LINHAS_OBSERVACAO` no backend).
- **Resumo por tipo de projeto** (`lib/resumos_testes.dart`): o catálogo `testes_catalogo` guarda o resumo com a
  chave `"<tipoProjeto>|<ensaio>"` em `tipoEnsaio`. Prioridade: salvo para o tipo → padrão enviado pela cliente
  (`ResumosTestes.padroes`) → registro antigo sem tipo (textos "teste N" são ignorados). O backend
  (`carregarDocumentoRelatorio`) aplica a mesma prioridade.
- **Tipo "Cabine" na elaboração:** Segurança Biológica, Pesagem e Amostragem aparecem como subtipo de "Cabine"
  (`EnsaioModel.tiposDaElaboracao`/`subtiposCabine`). O projeto continua gravado com o subtipo
  (`Cabine de Pesagem` etc.), então modelo Word, regras e projetos antigos não mudam.
- **Pré-visualização:** ao lado do formulário em desktop ou em telas com 900 px ou mais (tablet deitado);
  em telas menores, botão "Pré-visualizar" na barra.
- **Identificação do equipamento:** pode ser excluída na elaboração se nenhum projeto (local ou na nuvem) a usa
  (`SistemaService.excluirSistema`).
- **Campo:** Contagem e Ruído com "Repouso e Operação" mostram os dois blocos de leitura juntos (sem seletor
  de estado). No Windows a foto de evidência é um arquivo de imagem escolhido (`escolherImagemEvidencia`);
  no celular sem câmera há a mesma opção. "Acompanhado por" (quem acompanha pela empresa atendida) é
  informado pelo técnico na tela de Utilização e gravado no histórico (`campo: acompanhante`).
- **Liberações:** Admin/Supervisor não usam o código do autenticador (ferramenta vencida, teste incompleto,
  testes pendentes): apenas confirmam em um diálogo, sem motivo (`solicitarJustificativaUsoPrivilegiado`).
- **Rascunho do ensaio em campo:** `execucao_ensaio_page.dart` guarda os valores digitados em
  `lib/rascunho_ensaio.dart` (um JSON por projeto/sala/ensaio, em `getApplicationSupportDirectory`) a cada
  alteração, restaura ao reabrir e apaga ao concluir/encerrar. Voltar com valores não concluídos pede
  confirmação (`PopScope`). A elaboração também avisa ao sair sem salvar (sem rascunho persistido).
- **TAG de teste temporária:** `InstrumentoService.tagDeTeste` (`CEL-321`) é aceita em qualquer tipo de
  ferramenta, com validade `12/2099`, apenas no app. **Remover** antes do uso em produção.

### 4.8 Modelos Word do cliente (`functions/templates/`, `functions/modelo_cliente.js`)
- `fluxo_laminar.docx` e `pesagem.docx` têm **uma linha por ponto** em cada tabela de resultados
  (laços `{#avaliacaoFiltros}`, `{#velocidadePontos}`, `{#velocidadeFiltros}`, `{#integridadeFiltros}`,
  `{#ruidoPontos}`, `{#luminosidadePontos}`, `{#contagemPontos}`/`{#contagemLinhas}`,
  `{#paralelismoPontos}`), sem quantidade máxima.
- Colunas repetidas por grupo (nome do filtro, estado, média, critério, resultado) usam campos `m_<campo>`
  gerados por `comMesclagem`: o valor vai só na primeira linha do grupo e as demais recebem um marcador.
  Depois do render, `aplicarMesclagemVertical` troca os marcadores por `<w:vMerge>`, então o nome do
  filtro aparece **uma única vez** em célula mesclada.
- Ruído e Contagem mostram apenas os estados escolhidos; a "Tabela de teste" tem uma linha por estado
  (`{#contagemTeste}`) com a classificação escolhida.
- `{CODIGO SEQUENCIAL}` = código do relatório no padrão da cliente `CCR-<MÊS><AA>-<NNN>` (ex.: `CCR-DEZ26-001`),
  com sequência que recomeça a cada mês (horário de Brasília). É atribuído na primeira emissão por
  `garantirCodigoRelatorio` (`functions/index.js`), numa transação com o contador
  `contadores/relatorios_<dominio>_<AAAA-MM>`, e gravado em `projetos.codigoRelatorio` (a reemissão mantém o
  código). Projetos ainda sem código usam o formato antigo (CNPJ + data/hora). Revisado/Aprovado ficam em branco.
- Cada anexo começa em página nova em todos os modelos. "Acompanhado por" usa `{ACOMPANHANTE}` (com a data da
  execução do anexo). No Registro de Assinaturas a equipe sai como "Celacanto Análises e Qualificações Ltda." e o
  acompanhante com a empresa atendida; a linha "Assinatura" fica em branco para assinatura manual.
- O resultado geral de cada anexo tem a opção "( ) Informativo" (`{marca_info_<SUFIXO>}`), marcada quando o
  técnico escolhe Informativo (`conforme = null` e `dados.informativo = true`).
- Fora do HVAC, `{NOME DA MAQUINA}`/`{NUMERO DA MAQUINA}` usam a identificação do equipamento.
- Todos os tipos de projeto têm modelo do cliente (`ARQUIVOS_DE_TEMPLATE` em `functions/modelo_cliente.js`,
  espelhado em `RelatorioService.templateIdParaProjeto`):

  | Tipo de projeto | Identificador | Arquivo |
  |---|---|---|
  | Fluxo Laminar | `fluxo_laminar` | `fluxo_laminar.docx` |
  | Cabine de Pesagem | `pesagem` | `cabine_de_pesagem.docx` |
  | Cabine de Amostragem | `amostragem` | `cabine_de_amostragem.docx` |
  | Cabine de Segurança Biológica | `csb` | `cabine_de_seguranca_biologica.docx` |
  | Capela de Exaustão | `capela` | `capela_de_exausto.docx` |
  | HVAC (salas limpas) | `hvac` | `salas_limpas_areas_produtivas.docx` |
  | Nitrogênio | `nitrogenio` | `nitrogenio.docx` |
  | Ar Comprimido | `ar_comprimido` | `ar_comprimido.docx` |
  | Ar Climatizado | `ar_climatizado` | `ar_climatizado.docx` |

  "Cabine de Pesagem", "Cabine de Amostragem" e "Cabine de Segurança Biológica" contêm "cabine": a ordem dos
  testes na escolha do modelo importa. A ordem dos anexos de cada modelo fica em `ORDENS_DE_ANEXOS`.
- Específicos de cada modelo:
  - **Cabine de Amostragem** (relatório CCR-OUT26-034, 23/11/2026): mesmos 8 ensaios, ordem de anexos e regras
    da Pesagem (`EnsaioModel.usaRegrasDaPesagem`, `condicoesDePesagem`). O modelo foi derivado de
    `cabine_de_pesagem.docx` com duas diferenças: o Nível de Ruído não tem coluna "Estado" (`estado: unico`,
    `EnsaioModel.ruidoSemEstado`) e a contagem mostra "Valor do Limite Superior de Confiança" no lugar de
    "Média Encontrada" (mesmo valor calculado).
  - **Capela:** velocidade por abertura do visor (`configEnsaios.velocidadeFluxo.aberturas`, com abertura %,
    área m², mínimo e máximo em m/s; 30% e 15% sugeridos). Os pontos se repetem em cada abertura.
    Os anexos de Vazão e de Pressão foram copiados do modelo HVAC (mesmas tabelas `{#vazaoDifusores}` e
    `{#pressaoPares}`); ordem: velocidade, vazão, ruído, luminosidade, pressão, visualização.
  - **CSB:** ensaio novo `inducaoContaminacao` (penetração no lado limpo em `valor05um`, concentração do lado
    sujo em `valor5um`; critério < 0,01%).
  - **Fluxo Laminar** (modelos FMU, FUV e FLH do cliente, 10/11/2026): anexo da Indução depois do paralelismo;
    tabela "Revisão" (`{#revisoes}`, preenchida em `index.js`); avaliação com colunas Especificações
    ("Absoluto") e Modelo (`{m_modelo}` = H13/H14); critério da velocidade no resumo
    (`{criterio_velocidade}`, `{criterio_dpr}`, também na Pesagem e na CSB); visualização em dois formatos
    (`{#vis_padrao}` e `{#vis_horizontal}`); `{orientacao_fluxo}` e `{descricao_fluxo}` conforme o tipo de fluxo.
    Os relatórios de referência do cliente (`CCR-*`) ficam em `docs/referencias_cliente/`, fora do deploy.
  - **HVAC:** pares de salas em `configEnsaios.pressao.pares` da sala de maior pressão (`menor`, `minimo`,
    `maximo` em Pa): um ponto de pressão e um de visualização por par. Ensaio novo `temperaturaUmidade`
    (temperatura em `valor05um`, umidade em `valor5um`; 15 a 30 °C e < 80 %UR, editáveis). Recuperação grava
    `tempoRecuperacao` (min, critério ≤ 15) no resultado e vale para todos os graus.
  - **Nitrogênio, Ar Comprimido e Ar Climatizado** (relatórios CCR-OUT26-002, CCR-OUT26-108 e CCR-NOV26-057,
    convertidos para o padrão dos demais modelos a partir de `capela_de_exausto.docx`): definições, referências
    e metodologia de cada relatório; tabela "Especificação dos Pontos de Amostragem" (`{#pontosAmostragem}` com
    `{ponto}`, `{amostra}`, `{data}` e, no Ar Climatizado, `{tipo}`); um anexo por ensaio com proposta,
    procedimento, imagem ilustrativa e a tabela "Resultados obtidos" (`{#linhas_<SUFIXO>}`: `{m_ponto}`,
    `{m_amostra}` mesclados, `{parametro}`, `{criterio}`, `{resultado}`, `{conformidade}`); critérios do quadro de
    testes em `{criterios_<SUFIXO>}`. O Ar Climatizado tem ainda "Avaliação por Amostra" na conclusão
    (`{#conclusaoPontos}`: Aprovado/Reprovado/Informativo por ponto). Sufixos: `VIAVEIS`, `GASES`, `OLEO`,
    `CONTAMINANTES`, `MICROBIOLOGIA`, `CO2`, `CONFORTO`, `PARTICULADO`. Os PDFs originais e a conversão em .docx
    ficam em `docs/referencias_cliente/`. No Nitrogênio a conclusão tem também "Informativo" (`{SUPERVISORI}`),
    que vale sozinho ou junto de Cumpre/Não cumpre (`conclusao: {cumpre: true|false|null, informativo: true}`;
    `lib/conclusao_qualificacao_dialog.dart`). Publicar as Functions antes do app: a versão
    antiga delas recusa essa conclusão.
- Padrão comum dos modelos (verificado por teste): termo "Relatório", tabela Revisão `{#revisoes}`
  (preenchida em `index.js`), `{NOME DO CLIENTE}` no rodapé, Registro de Assinaturas com `{#participantes}`,
  conclusão com `{SUPERVISORS}`/`{SUPERVISORN}` e, em cada anexo, `{marca_conf_X}`, `{TECNICO}` e
  `{DATA EXECUCAO X}`.
- Para editar um modelo: mantenha cada tag inteira dentro de um único trecho de texto do Word e rode
  `npm test` em `functions/` (os testes renderizam os modelos e falham com tag sem dado).

### 4.9 Atualização automática no Windows (desde 1.3.2)
- No celular quem atualiza é a Play Store. No Windows, ao abrir, o app (só no build de release) lê
  `https://ocrion-eda2a.web.app/atualizacoes/windows/versao.json` (`AtualizacaoWindowsService`). Se a versão
  publicada for mais nova (versão e depois build), baixa o instalador, confere o SHA-256 do manifesto, roda o
  instalador com `/VERYSILENT /CLOSEAPPLICATIONS` e fecha; o instalador reabre o app no fim
  (`skipifnotsilent` no `.iss`). Sem internet ou com falha, o app segue e tenta na próxima abertura.
- O instalador é por usuário (`PrivilegesRequired=lowest`, em `%LOCALAPPDATA%\Programs\Celacanto Relatorios`):
  instala e atualiza sem pedir permissão de administrador. Até a 1.3.1 era por máquina, em Program Files; na
  primeira instalação manual da 1.3.2 o instalador acha a versão antiga (chave de desinstalação em HKLM) e a
  remove, pedindo a permissão do Windows uma última vez (se recusada, a nova instala do mesmo jeito).
- **Publicar uma versão:** subir `version` no `pubspec.yaml` e rodar
  `powershell -ExecutionPolicy Bypass -File scripts/publicar_windows.ps1 -Notas "o que mudou"`. O script gera o
  build e o instalador, copia para `hosting/atualizacoes/windows/` (o `.exe` não vai para o Git), escreve o
  `versao.json` e faz `firebase deploy --only hosting`. `-SemPublicar` gera tudo sem enviar.
- **Banco local no computador:** antes ficava em `<pasta de onde o app abriu>\.dart_tool\sqflite_common_ffi\databases`
  (no app instalado, a pasta do programa). Desde 1.3.2 fica na pasta de dados do usuário
  (`getApplicationSupportDirectory()\databases`); na primeira abertura o banco antigo é copiado para lá
  (`PastaBancoDesktop.migrar`; procura na pasta de onde o app abriu, em `Program Files\Celacanto Relatorios` e no
  `VirtualStore` correspondente; o original fica como cópia de segurança).
- Instalações anteriores à 1.3.2 não têm o verificador: recebem a 1.3.2 pelo instalador manual uma vez.

## 5. Pontos de atenção

> Itens de estilo/lint (imports não usados, duplicação de lógica, `BuildContext` após `await`, senhas
> em texto puro, strings mágicas, etc.) já foram identificados e **corrigidos** em revisão anterior.
> Os itens abaixo são de uma revisão funcional mais profunda feita em 2026-08-14.

### Ainda em aberto
1. **Liberação TOTP exige internet** — o código é validado pela callable `validarCodigoLiberacao`,
  com janela RFC 6238, limite de tentativas, bloqueio de reutilização e auditoria de projeto,
  contexto e justificativa. Para o modo offline, a chave privada do supervisor nunca é distribuída:
  o dispositivo do técnico mantém apenas chaves públicas, e a configuração inicial/reconciliação
  exigem conexão.

### Corrigidos em 2026-08-14
- Corrupção do Word por caracteres especiais não escapados no XML — corrigido com `_escaparXml`.
- Falha silenciosa na geração do Word reportada como sucesso — agora avisa o usuário quando
  `gerarRelatorioProjeto` retorna `null`.
- Duplo toque em "Finalizar Projeto" podia criar dois `projetos` — corrigido com guarda `_salvandoProjeto`.
- Fallback de login offline aceitava sessão em cache mesmo após rejeição real de credencial — agora só
  usa o cache para erros de rede (`network-request-failed`/`timeout`).
- Leituras OCR além do 10º slot eram descartadas sem aviso — agora há um snackbar informativo.
- Ferramentas/leituras validadas não eram limpas ao trocar de empresa no meio do fluxo — agora são.
- Liberação excepcional não tinha autenticação forte — agora usa TOTP online configurado e confirmado
  por callable, com auditoria e política de tentativas no backend.
- Autorização excepcional offline não tinha alternativa segura — agora usa solicitação contextual,
  assinatura Ed25519 protegida por PIN no armazenamento seguro do supervisor, verificação offline,
  anti-replay local e reconciliação server-side.
- Sincronização de projetos offline agora pode ser acionada manualmente e é repetida automaticamente
  quando a conectividade retorna, sem execuções concorrentes.
- As telas de OCR, QR/Webcam e foto de evidência observam o ciclo de vida do app, liberando a câmera
  ao pausar e reinicializando-a ao retornar.
- `InstrumentoModel.validadeEhValida` compara ano/mês como calendário, mantendo a validade do mês
  corrente independente de horas, minutos e milissegundos do aparelho.
- A importação de ferramentas rejeita arquivos acima de 10 MB ou 5.000 registros antes de gravar
  alterações, grava o cache local em uma transação SQLite e envia a nuvem em lotes Firestore de até
  500 operações.
- A abertura do SQLite valida tabelas e colunas obrigatórias depois de criar ou migrar o banco; uma
  inconsistência deixa de ser aceita silenciosamente e interrompe a abertura com diagnóstico explícito.
- Quando o banco local está inconsistente, o app oferece reconstrução confirmada do cache, sem apagar
  os dados já sincronizados no Firestore.

## 6. Coleções do Firestore

| Coleção | Doc ID | Campos | Model |
|---|---|---|---|
| `usuarios` | `uid` do Firebase Auth | `nome`, `cpf` (opcional; não é mais pedido no cadastro), `email`, `perfil`, `dominio_empresa` | [usuario_model.dart](lib/usuario_model.dart) |
| `empresas` | CNPJ só com dígitos (`EmpresaModel.idDocumento`; até a 1.3.0 era o domínio) | `cnpj`, `razao_social`, `nome_fantasia`, `dominio`, `projetosModelo`, `projetosFinais` | [empresa_model.dart](lib/empresa_model.dart) |
| `instrumentos` | `tag` (maiúscula) | `tipo`, `tag`, `numeroSerie`, `numeroCertificado`, `validade` (`"MM/AAAA"`), `estaValido` (0/1), `dominio_empresa` | [instrumento_model.dart](lib/instrumento_model.dart) |
| `projetos` | `PRJ-<timestamp ms>` | `id`, `cnpjEmpresa`, `tipoProjeto`, `ferramentasRequeridas`, `ferramentasEscaneadas`, `leiturasOcr`, `dataCriacao`, `operadorResponsavel`, `codigoRelatorio` (atribuído na primeira emissão) | [projeto_model.dart](lib/projeto_model.dart) |
| `contadores` | `relatorios_<dominio>_<AAAA-MM>` | `ultimo` (último número CCR do mês); escrita só pelas Functions | `functions/index.js` |
| `autorizacao_chaves_offline` | `uid` do supervisor | chave pública Ed25519, domínio, estado ativo e timestamps; escrita somente por callable | `functions/index.js` |
| `autorizacao_offline_nonces` | nonce da solicitação | registro server-only de replay/reconciliação | `functions/index.js` |
| `liberacoes` | automático | auditoria de TOTP ou autorização offline reconciliada | `functions/index.js` |
| `relatorios_email` | automático | `projetoId`, `destinatario`, `remetente`, `templateId`, `status`, `solicitadoPor`, `caminho`, `messageId`, `dataHora` | `functions/index.js` |

Nomes de coleções centralizados em [firestore_colecoes.dart](lib/firestore_colecoes.dart) — sempre
usar essa classe em vez de strings soltas.

## 7. Banco local (SQLite, `celacanto_local_database.db`, versão 10)

- `usuarios(id PK, nome, cpf, email UNIQUE, senha [sempre NULL desde v4], perfil, dominio_empresa)`
- `empresas(cnpj PK, razaoSocial, nomeFantasia, dominio_empresa)`
- `instrumentos(id PK, tipo, tag UNIQUE, numeroSerie, numeroCertificado, validade, estaValido, dominio_empresa)`
- `projetos(id PK, cnpjEmpresa, tipoProjeto, ferramentasRequeridas[json], ferramentasEscaneadas[json], leiturasOcr[json], dataCriacao, operadorResponsavel, templateUtilizado, sincronizado, ..., versaoLocal)`

A senha nunca é mais persistida localmente — autenticação real é 100% Firebase Auth (ver seção 5,
item sobre o fallback offline).

## 8. Integrações externas

- **Firebase Auth** — login/cadastro por e-mail e senha.
- **Cloud Firestore** — fonte de verdade na nuvem, com persistência offline habilitada e cache
  ilimitado (`Settings(persistenceEnabled: true, cacheSizeBytes: -1)` em `main.dart`).
- **Google ML Kit Text Recognition** — OCR de displays de instrumentos (`captura_ocr_page.dart`).
- **camera** — captura de foto para OCR (usado inclusive no Windows).
- **mobile_scanner** — leitura de QR Code das TAGs (`qr_code_scanner_page.dart`).
- **docx + docxtemplater + pizzip** — renderização do relatório Word no backend; Fluxo Laminar e
  Pesagem usam templates do cliente e os demais tipos usam o renderer estruturado do app.
- **nodemailer + SMTP Gmail** — envio server-side do DOCX aprovado; a app password é lida do
  Secret Manager pela callable `enviarRelatorioEmail`.
- **sqflite / sqflite_common_ffi** — cache local (FFI usado em Windows/Linux/macOS).
- **cryptography / flutter_secure_storage** — Ed25519, PBKDF2-HMAC-SHA256, AES-GCM e armazenamento
  protegido da chave privada usada na autorização offline.
- **excel / csv / file_picker / share_plus** — exportação/importação em massa de ferramentas.

## 9. Histórico de manutenção relevante

- 2026-11-26: ajustes da reunião de 2026-11-25 — código CCR mensal, anexo por página, "Acompanhado por",
  calibração/assinaturas, Informativo, resumos por tipo de projeto, tipo "Cabine" com subtipo, filtro por
  status, exclusão de identificação, foto por arquivo no desktop, Contagem/Ruído com os dois estados na tela,
  cadastro de usuário sem CPF e liberação sem código para Admin/Supervisor (ver 4.7 e 4.8).

- 2026-11: ajustes da reunião de 2026-10-29 (branch `ajustes-reuniao-2026-10-29`), em fases:
  relatórios sem supervisor e com código sequencial; elaboração por equipamento com pontos livres,
  estados de medição e classificação IN 35/ISO; modelos Word com uma linha por ponto e filtro em célula
  mesclada; campos de visualização/paralelismo da Pesagem estendidos ao Fluxo Laminar (ver 4.7 e 4.8).

- 2026-08-14: revisão de 7 tópicos de estilo/lint (lógica duplicada, senhas em texto puro, código
  morto, tratamento de erro silencioso, `BuildContext` após `await`, strings mágicas, duplicação do
  `EmpresaModel`) — todos corrigidos, `flutter analyze` limpo.
- 2026-08-14: revisão funcional mais profunda e correção de problemas reais (ver seção 5) — falha
  silenciosa na geração do Word, duplo envio de projeto, fallback de login offline incorreto,
  leituras OCR descartadas sem aviso e estado não limpo ao trocar de empresa.
- 2026-08-13/14: importação em massa de ~412 ferramentas do arquivo `SIVS_PADROES_*.xlsx` para a
  coleção `instrumentos` via `scripts/import_ferramentas/import.js`.
