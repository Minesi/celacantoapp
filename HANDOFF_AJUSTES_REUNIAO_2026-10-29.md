# Handoff: ajustes da reunião de 29/10/2026 (Celacanto)

> Atualizado em 2026-11-10. Branch: `ajustes-reuniao-2026-10-29` (a partir da `main`).
> Cliente: Camila Santana. Notas da reunião: `Celacanto - 2026_10_29 18_59 GMT-03_00 - Anotações do Gemini.md` (raiz, não versionado).
> Documentação técnica complementar: [DOCUMENTACAO_TECNICA.md](DOCUMENTACAO_TECNICA.md), seções 4.7 e 4.8.

## 1. Estado atual

| Item | Situação |
|---|---|
| Código (app + Functions) | Pronto e commitado, 6 fases |
| Testes automáticos | Flutter 87 passando, Functions 66 passando, `flutter analyze` limpo |
| Deploy das Functions | **Desatualizado**: o deploy feito em 10/11 é anterior às Fases 5 e 6 |
| App novo gerado/distribuído | Pendente |
| Testes E2E (Firebase real) | Reescritos, **nunca executados** |
| Telas novas testadas no app rodando | **Não**: só testes de widget e analyzer |
| Merge na `main` | Pendente |

### Alerta: Cabine de Pesagem quebrada no que está no ar
O deploy foi feito depois de renomear `pesagem.docx` para `cabine_de_pesagem.docx`, mas o código publicado ainda procurava o nome antigo. Relatórios da Cabine de Pesagem falham até o novo deploy. Fluxo Laminar não é afetado.

## 2. Commits da branch

| Commit | Fase | Conteúdo |
|---|---|---|
| `24eaef5` | 1 | Ajustes nos relatórios: sem supervisor, Revisado/Aprovado em branco, observações |
| `104e0c0` | 1 | Código sequencial legível; limite de 5 linhas no resumo do teste |
| `61f3fdc` | 2 | Elaboração por equipamento, pontos livres, estados de medição |
| `e80530a` | 3 | Modelos Fluxo Laminar e Pesagem com linha por ponto e filtro mesclado |
| `7bc104f` | 4 | E2E, documentação técnica, campos de visualização/paralelismo no Fluxo Laminar |
| `fce0674` | 5 | Modelos Capela, CSB, HVAC e Cabine de Pesagem renomeada (backend) |
| `3b9afbb` | 6 | App para Cabine de Pesagem, Capela, CSB e HVAC |
| (a commitar) | 7 | Novos modelos de Fluxo Laminar do cliente (FMU, FUV, FLH): ver seção 8 |

## 3. Decisões tomadas (não rediscutir sem motivo)

**Estrutura**
- Só o **HVAC** mantém máquina → sala → filtro. Fluxo Laminar, Cabine de Pesagem, Capela e CSB são **um equipamento**, identificado em "Equipamento / Sistema" (ex.: "Fluxo Laminar 1"), criado na elaboração. 1 projeto = 1 equipamento.
- Internamente o equipamento é uma `SalaModel` sem máquina nem filtros, renomeada com a identificação ao salvar.
- Quantidade de pontos livre, sem máximo.
- Projetos antigos são ignorados (sem compatibilidade retroativa).

**Contagem e ruído**
- Estado (Repouso, Operação ou Repouso e Operação) é escolha do usuário na elaboração, para contagem e ruído, em todos os tipos.
- Classificação: Grau A a D (IN 35) ou ISO 5 a 8. Os limites vêm preenchidos pela classe e continuam editáveis.
- Limites IN 35 usados (0,5 µm / 5 µm):

| Classe | Repouso | Operação |
|---|---|---|
| Grau A | 3520 / 20 | 3520 / 20 |
| Grau B | 3520 / 29 | 352000 / 2930 |
| Grau C | 352000 / 2930 | 3520000 / 29300 |
| Grau D | 3520000 / 29300 | não definido ("-") |

**Relatório**
- Supervisor (nome e data) fora do relatório; Revisado/Aprovado em branco para assinatura manual.
- Observações: no máximo 5 linhas por campo (resumo do teste e cada anexo).
- Nº do relatório / `{CODIGO SEQUENCIAL}` = `CNPJ-AAAAMMDD-HHMM` (data/hora de criação, horário de Brasília).
- Nome do filtro uma única vez por ensaio, em célula mesclada.

**Modelos novos (Fase 5/6, respostas do Michael)**
- Capela: aberturas do visor definidas na elaboração (30% e 15% sugeridas).
- HVAC: pares de salas (maior → menor pressão) cadastrados na elaboração; pressão e visualização usam os mesmos pares.
- Criar os ensaios **Indução de Contaminação** (CSB) e **Uniformidade de Temperatura e Umidade** (HVAC).
- Recuperação (HVAC): campo de tempo em minutos, critério ≤ 15 min.

**Decidido por Claude, a confirmar com a Camila**
- Recuperação liberada para **grau D** (o relatório de exemplo dela aplica nesse grau; antes só A, B e C).
- Critérios de temperatura (15 a 30 °C) e umidade (< 80 %UR) como padrão editável, tirados do modelo de Salas Limpas.
- Indução de Contaminação: critério < 0,01% de penetração, tirado do anexo 8 do modelo da CSB.
- No Fluxo Laminar, a visualização e o paralelismo passaram a usar os mesmos campos da Pesagem (duas verificações e tempo de dissipação; L e X por ponto), com conformidade automática.

## 4. Mapa dos arquivos

**Backend (`functions/`)**
| Arquivo | Papel |
|---|---|
| `modelo_cliente.js` | Placeholders por ensaio, `comMesclagem`/`aplicarMesclagemVertical`, `templateIdParaProjeto`, `ARQUIVOS_DE_TEMPLATE`, `ORDENS_DE_ANEXOS`, `condicoesDoModelo`, `codigoSequencial`, `placeholdersDosNovosModelos` |
| `criterios_contagem.js` | Estados e limites da contagem (espelho de `lib/criterios_contagem.dart`) |
| `relatorio_documento.js` | Relatório genérico (reserva); mostra máquinas/salas só no HVAC |
| `index.js` | Callables; escolhe o modelo e monta os dados |
| `templates/` | `fluxo_laminar.docx`, `cabine_de_pesagem.docx`, `cabine_de_amostragem.docx`, `cabine_de_seguranca_biologica.docx`, `capela_de_exausto.docx`, `salas_limpas_areas_produtivas.docx` |
| `modelo_cliente.test.js` | Renderiza cada modelo com dados de exemplo e confere o resultado |

**App (`lib/`)**
| Arquivo | Papel |
|---|---|
| `elaboracao_relatorio_page.dart` | Elaboração por equipamento; editores de aberturas (Capela) e pares (HVAC) |
| `execucao_ensaio_page.dart` | Campo: dois valores por ponto, tempo da recuperação, verificações da visualização |
| `campo_relatorio_page.dart` | Lista de ensaios e progresso em campo |
| `norma_calculo_service.dart` | Pontos exigidos e rótulos por tipo (aberturas, pares) |
| `criterios_contagem.dart` | Estados e classificação IN 35/ISO |
| `ensaio_model.dart` | Catálogo de ensaios por tipo; `tipoPesagem = 'Cabine de Pesagem'` |
| `relatorio_service.dart` | `templateIdParaProjeto` (espelho do backend) |

**Testes**
- `test/novos_ensaios_test.dart`, `test/execucao_ensaio_page_test.dart`, `test/criterios_contagem_test.dart`, `test/widget_test.dart`
- E2E em `integration_test/`: `fluxo_laminar_todos_ensaios_test.dart`, `pesagem_todos_ensaios_test.dart`, `fluxo_elaboracao_campo_aprovacao_test.dart`

## 5. Pendências, em ordem

1. **Republicar as Functions**: `firebase deploy --only functions`. Corrige a Cabine de Pesagem e liga Capela, CSB e HVAC.
2. **Gerar o app novo** e distribuir (as telas de elaboração e de campo mudaram).
3. **Testar no app rodando**, uma elaboração de cada tipo, até emitir o Word:
   - Fluxo Laminar e Cabine de Pesagem;
   - Capela: aberturas do visor;
   - CSB: indução de contaminação;
   - HVAC: pares de salas, temperatura e umidade, recuperação com tempo.
4. **Rodar os E2E** (criam projetos e enviam e-mail no Firebase real):
   ```bash
   flutter test integration_test/fluxo_laminar_todos_ensaios_test.dart -d windows --dart-define=E2E_EMAIL=<admin> --dart-define=E2E_SENHA=<senha>
   flutter test integration_test/pesagem_todos_ensaios_test.dart -d windows --dart-define=E2E_EMAIL=<admin> --dart-define=E2E_SENHA=<senha>
   flutter test integration_test/fluxo_elaboracao_campo_aprovacao_test.dart -d windows --dart-define=E2E_EMAIL=<admin> --dart-define=E2E_SENHA=<senha>
   ```
   Podem precisar de ajuste fino de seletores. Não há E2E para Capela, CSB e HVAC.
5. **Revisar os Word gerados** no Word de verdade (conferi só pelo LibreOffice). Ponto conhecido: o desenho do paralelismo aparece sobre o cabeçalho da tabela (já era assim nos modelos originais).
6. **Validar com a Camila** os itens "a confirmar" da seção 3.
7. **Merge na `main`** depois de validado.
8. **Guia de autenticação** do supervisor (Claude Docs): https://claude.ai/artifact/LgbmNdPtpjy2KHjbMEPVYB. Revisar e enviar à cliente.
9. **Cabine de Amostragem**: implementada em 23/11/2026 (tipo `Cabine de Amostragem`, modelo
   `cabine_de_amostragem.docx` derivado da Pesagem; ver DOCUMENTACAO_TECNICA 4.8). Requer deploy das Functions.
   E2E: `pesagem_todos_ensaios_test.dart` com `--dart-define=E2E_TIPO=amostragem`.
10. Limpeza: apagar `functions/templates/salas_limpas_areas_produtivas.doc` (original, fora do commit) e decidir sobre `dist/` e o arquivo de notas da reunião (não versionados).

## 6. Pontos de atenção técnicos

- **Edição dos modelos:** cada tag deve ficar inteira num único trecho de texto do Word; rode `npm test` em `functions/` depois de editar. Os scripts usados para converter os relatórios em modelos estavam em pasta temporária e **não foram guardados**; refazer é manual ou por script novo.
- **Mudar a lista de limites da contagem:** altere `lib/criterios_contagem.dart` e `functions/criterios_contagem.js` juntos.
- **Mudar a escolha do modelo:** altere `templateIdParaProjeto` no app e no backend juntos. A ordem importa: pesagem e CSB antes de capela (ambas contêm "cabine").
- **Células mescladas:** os campos `m_<campo>` recebem marcadores `[[mescla:...]]` que `aplicarMesclagemVertical` troca por `<w:vMerge>` depois do render. Qualquer novo caminho de geração do Word precisa chamar essa função.
- **`dart format` em arquivos grandes** reformata tudo e gera diffs enormes; evitar em `elaboracao_relatorio_page.dart` e `execucao_ensaio_page.dart`.
- **Execução de ruído em operação só:** a tela mostra o estado como texto, sem escolha.
- **HVAC sem pares cadastrados:** a elaboração bloqueia o salvamento se pressão ou visualização forem marcadas sem pares.
- **Terminal (Windows):** heredocs com crases ou `${}` falharam no Bash; scripts Python via arquivo funcionaram. Comandos `rm` na raiz são bloqueados.

## 7. Como retomar

```bash
git checkout ajustes-reuniao-2026-10-29
git log --oneline -8
cd functions && npm install && npm test        # 61 testes
cd .. && flutter pub get && flutter analyze && flutter test   # 82 testes
```

Referência de memória do projeto: `cliente-celacanto-reunioes` (decisões e status).

## 8. Fase 7: novos modelos de Fluxo Laminar (10/11/2026)

Referências do cliente em `functions/templates/CCR-*.docx` (FMU 01 modulado, FUV 03 vertical, FLH 001
horizontal). São relatórios preenchidos, não modelos; o app continua usando só `fluxo_laminar.docx`.
Conclusão: **mesmo tipo de projeto**, com as variações abaixo como configuração da elaboração.

- **Filtros do equipamento:** seção "Equipamento" na elaboração do Fluxo Laminar, com filtros H13/H14,
  dimensões e quantidade (`SalaModel.filtros`). Avaliação e integridade têm 1 ponto por unidade e a
  velocidade usa "Pontos/filtro". Resolve o FUV, que tem 2 filtros de tamanhos diferentes. Os campos
  "Filtro/Dimensões" por ensaio continuam só na Pesagem e na CSB. Classe `TipoFiltro.h13` nova.
- **Tipo de fluxo:** Vertical (padrão), Horizontal ou Modulado (`configEnsaios.equipamento.tipoFluxo`).
  O horizontal tem uma verificação só ("dinâmica do fluxo de ar") e não tem fumaça nem tempo de dissipação.
  Os textos `{orientacao_fluxo}` e `{descricao_fluxo}` vão no resumo e na conclusão.
- **Critério da velocidade editável** (divergência nos modelos: FLH traz "0,36 ± 0,54"): campos de média
  mín./máx. e DPR máx. na elaboração, preenchidos com 0,36 / 0,54 / 15. Vale para Fluxo Laminar, Pesagem e
  CSB, no Word (resumo e anexo) e na conformidade automática em campo, filtro a filtro.
- **Indução de Contaminação** também no Fluxo Laminar (anexo depois do paralelismo).
- **Layout:** tabela "Revisão" depois da Documentação de Apoio (hoje 1 linha: 000, Qualificação periódica,
  data da elaboração) e avaliação com "Especificações" (Absoluto) + "Modelo" (H13/H14).
  A contagem continua ponto a ponto (decisão do Michael).
- **A confirmar com a Camila:** texto do critério da indução no resumo; natureza da revisão "Qualificação
  periódica"; se outros critérios (ruído, luminosidade, paralelismo) também devem ser editáveis.
- Os E2E do Fluxo Laminar foram ajustados para a seção de filtros, mas continuam **não executados**.
- Os modelos foram editados por script (python-docx), guardado só na sessão. Pesagem e CSB mudaram só
  no texto do critério da velocidade no resumo.

## 9. Fase 8: manuais, padronização dos modelos e versão 1.1.0 (11/11/2026)

- **Manuais (`docs/`):** o Manual de Utilização foi reescrito nas partes desatualizadas (elaboração por tipo,
  estados, classificação, critério de velocidade, filtros do equipamento, particularidades de cada tipo,
  critérios padrão, relatório emitido e novas mensagens). O Manual de Instalação passou para a versão 1.1.0,
  com nota de atualização. Os prints são os antigos (decisão do Michael); o da elaboração é de um HVAC.
  As imagens `.undefined` agora têm tipo declarado (o python-docx não abria os arquivos).
- **Modelos Word padronizados:** cabeçalho do Fluxo Laminar corrigido (`{NOME DA MAQUI}`); anexos do Fluxo
  Laminar com resultado, técnico e data do próprio ensaio (`{marca_conf_X}`, `{TECNICO}`, `{DATA EXECUCAO X}`)
  e Registro de Assinaturas com `{#participantes}`; Pesagem com tabela Revisão e Sim/Não da conclusão;
  Revisão dinâmica (`{#revisoes}`) em todos (HVAC ganhou a coluna Data); `{NOME DO CLIENTE}` no rodapé da
  Capela e do HVAC; termo "Relatório" em todos (sem "Protocolo") e "Certificado em anexo a este relatório.".
  Teste novo em `modelo_cliente.test.js` garante esse padrão nos 5 modelos.
- Referências do cliente (`CCR-*` e o `.doc` do HVAC) movidas para `docs/referencias_cliente/` (não versionado).
- **Entrega:** `dist/Celacanto_Relatorios_Cliente_v1.1.0.zip` com APK 1.1.0 (code 2, mesma chave da 1.0.0),
  instalador Windows 1.1.0 e os 2 manuais.
- **Pendente:** republicar as Functions (`firebase deploy --only functions`) para os modelos padronizados
  valerem; validar com a Camila os itens da seção 8.

## 10. Reunião de 25/11/2026 (ajustes feitos em 26/11/2026)

Feito (detalhes em DOCUMENTACAO_TECNICA 4.7, 4.8 e 9): código `CCR-MMMAA-NNN` mensal, um anexo por página,
"Acompanhado por" informado pelo técnico, calibração e assinaturas, opção Informativo, resumos por tipo de
projeto (textos da Camila), média esperada removida, unidade no critério, exclusão de identificação,
pré-visualização no tablet, tipo "Cabine" com subtipo, Contagem/Ruído com os dois estados na tela, foto por
arquivo no Windows, critério "Informativo", filtro por status, cadastro sem CPF, liberação sem código para
Admin/Supervisor e limite de leituras da câmera.

Pendências:
1. **Deploy das Functions** (`firebase deploy --only functions`): modelos novos, código CCR, Informativo,
   "Acompanhado por" e cadastro sem CPF só valem no ar depois do deploy.
2. Remover a TAG de teste `CEL-321` antes do uso em produção (dezembro).
3. Camila: validar os limites ISO 5–8 da Contagem, enviar a lista de unidades por teste e confirmar se só
   existem filtros H13/H14.
4. Conferir no Word a linha de resultado do Fluxo Laminar com as três opções (pode quebrar em duas linhas).
5. Fora do escopo por enquanto: versão iPhone/iPad, manual com fotos, PDF e devolução do equipamento.
