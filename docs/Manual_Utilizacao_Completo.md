# Manual de Utilização — Celacanto Relatórios

Este manual mostra como usar o app do início ao fim: do login até o relatório aprovado, baixado e enviado.
As telas foram capturadas no próprio app, com um projeto de exemplo de **Fluxo Laminar**. Os outros tipos
de projeto (HVAC, Cabines, Capela, Ar Comprimido, Nitrogênio, Ar Climatizado) seguem o mesmo caminho e
mudam só os ensaios e os campos de cada ensaio.

O app funciona em **computador (Windows)**, **tablet** e **celular (Android)**. A tela se ajusta sozinha ao
tamanho do aparelho: os exemplos abaixo foram feitos num tablet deitado/computador. No fim do manual há o menu
num tablet em pé e num celular.

---

## Sumário

1. [Perfis de acesso](#1-perfis-de-acesso)
2. [Entrar no app](#2-entrar-no-app)
3. [Menu principal](#3-menu-principal)
4. [Elaboração do relatório (redator)](#4-elaboração-do-relatório-redator)
5. [Utilização em campo (técnico)](#5-utilização-em-campo-técnico)
6. [Aprovação em duas instâncias](#6-aprovação-em-duas-instâncias)
7. [Baixar, imprimir e enviar o relatório](#7-baixar-imprimir-e-enviar-o-relatório)
8. [Liberações excepcionais](#8-liberações-excepcionais)
9. [Gestão de Ferramentas](#9-gestão-de-ferramentas)
10. [Configuração do Autenticador](#10-configuração-do-autenticador)
11. [Cadastro de usuários e Perfil](#11-cadastro-de-usuários-e-perfil)
12. [Uso sem internet e sincronização](#12-uso-sem-internet-e-sincronização)
13. [Tablet e celular](#13-tablet-e-celular)
14. [Dúvidas frequentes](#14-dúvidas-frequentes)

---

## 1. Perfis de acesso

Cada usuário tem um perfil. O perfil define quais botões do menu ficam disponíveis. Os botões que o perfil
não usa aparecem apagados, com um cadeado, e mostram o motivo ao toque.

| Função | Redator | Técnico | Supervisor | Admin |
|---|:-:|:-:|:-:|:-:|
| Elaboração do Relatório | ✔ | | | ✔ |
| Utilização do Relatório (campo) | | ✔ | | ✔ |
| Projetos Realizados (consulta) | ✔ | ✔ | ✔ | ✔ |
| 1ª aprovação (elaborador) | ✔ | | | ✔ |
| 2ª aprovação (supervisor) e baixar/enviar o relatório | | | ✔ | ✔ |
| Gestão de Ferramentas | | | ✔ | ✔ |
| Configuração do Autenticador | | | ✔ | ✔ |
| Cadastrar Novo Usuário | | | ✔ | ✔ |
| Editar Banco de dados e Diagnóstico | | | | ✔ |
| Perfil (senha) | ✔ | ✔ | ✔ | ✔ |
| Limpar Cache e Recarregar | ✔ | ✔ | ✔ | ✔ |

**Liberações:** o técnico precisa de autorização do supervisor/admin para usar ferramenta vencida, encerrar
um ensaio incompleto ou finalizar com testes pendentes. O supervisor e o admin fazem isso eles mesmos, só
confirmando (ver [seção 8](#8-liberações-excepcionais)).

---

## 2. Entrar no app

1. Digite o **e-mail** e a **senha**.
2. Toque em **Entrar** (ou aperte Enter no campo de senha).

O app lembra o último e-mail usado e mantém a sessão aberta até você tocar em **Sair**.

![Tela de login](manual_imagens/utilizacao/01_login.png)

**Esqueceu a senha?** Toque em **Esqueceu a senha?**, informe o e-mail cadastrado e toque em
**Recuperar Senha**. Você recebe um e-mail para criar uma nova senha.

---

## 3. Menu principal

O menu mostra um cartão para cada função. No topo ficam seu nome, seu perfil, o botão de
**sincronizar** (setas circulares) e o botão **Sair**.

![Menu principal](manual_imagens/utilizacao/02_menu_principal.png)

A faixa logo abaixo do topo avisa quando o aparelho está sem internet ou quando há projetos salvos só no
aparelho, ainda não enviados para a nuvem.

---

## 4. Elaboração do relatório (redator)

Na elaboração, o redator monta o relatório antes da ida a campo: cliente, equipamento, área e ensaios. O
técnico recebe tudo preenchido e só registra os resultados.

Toque em **Elaboração do Relatório**. No computador e no tablet deitado, a **pré-visualização** do relatório
aparece à direita e se atualiza enquanto você preenche. No celular e no tablet em pé, use o botão
**Pré-visualizar** no topo.

![Elaboração vazia](manual_imagens/utilizacao/03_elaboracao_vazia.png)

### 4.1 Cliente, tipo de projeto e equipamento

1. **Empresa Cliente:** escolha na lista. Se for um cliente novo, toque em **+ Nova Empresa**.
2. **Tipo de Projeto:** escolha o escopo (Fluxo Laminar, HVAC, Cabine, etc.). Em **Cabine**, escolha também o
   tipo de cabine (Segurança Biológica, Pesagem ou Amostragem).
3. **Equipamento / Sistema:** escolha a identificação do equipamento. Para um equipamento novo, toque em
   **+ Nova identificação**, digite o nome e toque em **Criar**.

![Nova identificação de equipamento](manual_imagens/utilizacao/04_elaboracao_novo_equipamento.png)

4. **Área / local de instalação:** onde o equipamento está (ex.: "Sala Limpa 01").
5. **Validade dos testes (meses):** vem com 12; altere se o cliente pedir outro prazo.

> **HVAC:** neste tipo aparecem também **Máquinas (Handling Units)** e **Salas**. Cadastre as máquinas com
> seus filtros, depois as salas (grau, área, filtros e fluxo de ar entre salas).

### 4.2 Ensaios

Marque os ensaios que serão feitos. Para cada ensaio marcado aparecem:

- **Ferramentas** que o técnico vai precisar;
- **Resumo do teste** (texto que vai para o relatório, até 5 linhas);
- campos de **critério** e de **pontos** (ex.: filtros e quantidade, para a Integridade de Filtros).

![Ensaios e pré-visualização](manual_imagens/utilizacao/05_elaboracao_ensaios.png)

### 4.3 Concluir

Confira a pré-visualização e toque em **Concluir Elaboração**. O projeto fica com status
**Pronto para campo** e já aparece para os técnicos.

![Concluir elaboração](manual_imagens/utilizacao/06_elaboracao_concluir.png)

> Se você sair da tela sem concluir, o app pergunta se quer **Sair sem salvar**; o que foi preenchido é perdido.

---

## 5. Utilização em campo (técnico)

Toque em **Utilização do Relatório**. A lista mostra os projetos **prontos para campo**. Use os filtros
(empresa, tipo de teste, área, data) para encontrar o projeto e toque nele.

![Lista de projetos para campo](manual_imagens/utilizacao/07_campo_lista.png)

### 5.1 Ferramentas do relatório

Antes dos ensaios, vincule **uma vez** cada ferramenta exigida. Para cada tipo de ferramenta:

- toque no ícone de **câmera/QR** para ler a etiqueta, ou
- toque no ícone de **teclado** para digitar a TAG.

![Ferramentas do relatório](manual_imagens/utilizacao/08_campo_ferramentas.png)

![Digitar a TAG](manual_imagens/utilizacao/09_campo_digitar_tag.png)

O app confere se a TAG existe, se é do tipo certo e se a calibração está na validade. A ferramenta validada
aparece como um selo. Depois de vincular todas, toque em **Continuar para as salas**.

![Ferramenta validada](manual_imagens/utilizacao/10_campo_ferramenta_validada.png)

> Calibração vencida: veja a [seção 8](#8-liberações-excepcionais).

### 5.2 Execução

A tela de execução mostra:

- as ferramentas vinculadas (botão **Editar ferramentas** para trocar);
- **Acompanhado por:** nome de quem acompanha os testes pela empresa atendida (toque no disquete para salvar);
- o **progresso** (testes realizados / exigidos) e o botão **Finalizar Relatório**;
- o equipamento (ou as salas, no HVAC) com um botão para cada ensaio e quantos pontos já foram feitos.

![Execução em campo](manual_imagens/utilizacao/11_campo_execucao.png)

### 5.3 Registrar um ensaio

Toque no ensaio. Preencha a **conformidade**, as **observações** (opcional) e os **resultados** de cada ponto.

- O ícone ao lado de cada ponto abre a **câmera para ler o valor do display** (OCR). O valor lido fica marcado
  como "OCR" no histórico; o digitado, como "manual".
- Alguns ensaios pedem **foto de evidência**. No Windows, escolha um arquivo de imagem.
- Os valores ficam salvos como rascunho: se o app fechar, eles voltam quando você reabrir o ensaio.

![Ensaio sem dados](manual_imagens/utilizacao/12_ensaio_vazio.png)

![Ensaio preenchido](manual_imagens/utilizacao/13_ensaio_preenchido.png)

Toque em **Concluir Ensaio**. Se faltar algum ponto e não for possível completar, use **Encerrar Incompleto**
(ver [seção 8](#8-liberações-excepcionais)).

### 5.4 Finalizar

Quando todos os ensaios são concluídos, o relatório vai sozinho para **Em revisão**. Se algum teste ficou
pendente, toque em **Finalizar Relatório** (precisa de liberação).

![Campo concluído](manual_imagens/utilizacao/14_campo_concluido.png)

---

## 6. Aprovação em duas instâncias

Todo relatório passa por **duas aprovações**, nesta ordem:

1. **Elaborador** (redator ou admin);
2. **Supervisor** (supervisor ou admin).

Só depois das duas o relatório é gerado e o **download** e o **envio** ficam liberados. O servidor também
confere essa ordem: um relatório sem a aprovação do elaborador não pode ser baixado nem enviado.

Os status aparecem em **Projetos Realizados**:

| Status | Próximo passo | Botão na lista |
|---|---|---|
| Pronto para campo | Técnico executa | — |
| Em revisão | Elaborador aprova | **Revisar e aprovar (elaborador)** (ícone laranja) |
| Aprovado pelo elaborador — aguardando supervisor | Supervisor aprova | **Revisar e aprovar (supervisor)** (ícone verde) |
| Aprovado | Baixar / enviar | **Baixar / enviar relatório** (ícone de download) |

### 6.1 Primeira aprovação: elaborador

Abra **Projetos Realizados**, encontre o projeto e toque no ícone laranja.

![Projeto em revisão](manual_imagens/utilizacao/15_projetos_em_revisao.png)

O relatório aparece exatamente como será emitido. Role para conferir os resultados.

![Revisão dos resultados](manual_imagens/utilizacao/16_revisao_resultados.png)

Se um valor estiver errado, toque no **lápis** do ponto, corrija e toque em **Aplicar correção**. A correção
fica registrada no histórico (valor antigo → valor novo e quem corrigiu).

![Corrigir um ponto](manual_imagens/utilizacao/17_revisao_corrigir_ponto.png)

No fim da página há **Observações da revisão** (opcional). Toque em **Continuar para aprovação** e confirme em
**Aprovar**.

![Aprovação do elaborador](manual_imagens/utilizacao/18_aprovacao_elaborador.png)

### 6.2 Segunda aprovação: supervisor

O projeto passa a **Aprovado pelo elaborador — aguardando supervisor**. O supervisor toca no ícone verde.

![Aguardando supervisor](manual_imagens/utilizacao/19_projetos_aguardando_supervisor.png)

A revisão é igual à do elaborador (também permite correções). Toque em **Continuar para aprovação** e
confirme em **Aprovar definitivamente**. **Atenção:** depois disso os dados não podem mais ser alterados.

![Aprovação do supervisor](manual_imagens/utilizacao/20_aprovacao_supervisor.png)

Informe a **conclusão da qualificação** (**Cumpre** / **Não cumpre**; no Nitrogênio também **Informativo**, sozinho ou junto de uma das duas), comentários se quiser, e toque em
**Emitir relatório**. O app gera o documento Word no modelo do cliente e recebe o número no padrão
`CCR-<MÊS><AA>-<NNN>` (ex.: CCR-DEZ26-001).

![Conclusão da qualificação](manual_imagens/utilizacao/21_conclusao_qualificacao.png)

---

## 7. Baixar, imprimir e enviar o relatório

Ao terminar a geração, aparece **Relatório pronto**:

- **Abrir:** abre o .docx (salvo em `Downloads\Celacanto` no Windows);
- **Imprimir:** abre a impressão (Windows);
- **Enviar:** compartilha o arquivo (Android);
- **Enviar e-mail:** envia o relatório para o seu e-mail. O e-mail **não** é enviado sozinho; use este botão.

![Relatório pronto](manual_imagens/utilizacao/22_relatorio_pronto.png)

Depois, o relatório aparece como **Aprovado**. Para baixar ou enviar de novo, toque no ícone de
**download** na lista: o documento é gerado novamente com os dados aprovados.

![Projeto aprovado](manual_imagens/utilizacao/23_projetos_aprovado.png)

---

## 8. Liberações excepcionais

Três situações precisam de liberação:

- usar uma **ferramenta com calibração vencida**;
- **Encerrar Incompleto** um ensaio;
- **Finalizar Relatório** com testes pendentes.

**Supervisor e admin:** aparece só uma confirmação. Toque em **Confirmar uso** / **Encerrar** /
**Finalizar**. Não é pedido código nem motivo. A liberação fica registrada no histórico com seu nome.

**Técnico:** aparece um pedido de liberação:

1. Escreva a **justificativa do técnico**.
2. Peça ao supervisor/admin o **código de 6 dígitos** do Google Authenticator dele e digite no campo
   **Código do autenticador**.
3. Toque em **Autorizar**. É preciso internet.

**Sem internet (técnico):** toque em **Sem internet**. O app gera uma solicitação: copie e envie ao supervisor
(ex.: WhatsApp). O supervisor abre **Configuração do Autenticador → Assinar solicitação**, cola o texto, digita
o PIN e devolve o token assinado. O técnico cola o token e toca em **Validar autorização**.

Detalhes da configuração estão no **Manual do Supervisor — Autenticador**
(`docs/Manual_Supervisor_Autenticador.md`).

---

## 9. Gestão de Ferramentas

(Supervisor e admin.) Cadastro e renovação dos instrumentos usados em campo.

- **Atualização em massa via planilha:** **Exportar Planilha** gera um Excel com todas as ferramentas; edite e
  use **Importar Planilha** para atualizar tudo de uma vez.
- **Cadastrar nova ferramenta:** tipo (ex.: Manômetro), TAG única (ex.: MAN-011), número de série, certificado e
  validade da calibração (MM/AAAA). Toque em **Registrar Ativo no Sistema**.
- **Renovação de calibração:** escolha a ferramenta, informe o novo certificado e a nova validade.
- A lista mostra todas as ferramentas; o filtro **Somente vencidas** ajuda a ver o que precisa de calibração.

![Gestão de Ferramentas](manual_imagens/utilizacao/24_gestao_ferramentas.png)

---

## 10. Configuração do Autenticador

(Supervisor e admin, pelo menu principal.)

- **Autenticador de liberação:** toque em **Configurar**, leia o QR code no Google Authenticator e confirme com
  o código de 6 dígitos. A partir daí o técnico pode ser liberado pelo seu código.
- **Autorização offline assinada:** toque em **Configurar** e crie um PIN (6 a 32 caracteres). Depois disso
  aparece **Assinar solicitação**, usado quando o técnico está sem internet.

![Configuração do Autenticador](manual_imagens/utilizacao/25_configuracao_autenticador.png)

---

## 11. Cadastro de usuários e Perfil

**Cadastrar Novo Usuário** (supervisor e admin): informe nome completo, e-mail corporativo, perfil de acesso e a
senha inicial duas vezes. A senha precisa ter no mínimo 8 caracteres, com maiúscula, minúscula e caractere
especial; o botão **Cadastrar Usuário** só libera quando todas as regras ficam marcadas.

![Cadastro de usuário](manual_imagens/utilizacao/26_cadastro_usuario.png)

**Perfil** (todos): mostra seus dados e permite **alterar a senha** (senha atual + nova senha duas vezes).
Também há a opção de **excluir a própria conta**; projetos e relatórios já emitidos continuam guardados.

![Perfil](manual_imagens/utilizacao/27_perfil.png)

---

## 12. Uso sem internet e sincronização

- O técnico pode executar os ensaios **sem internet**. Tudo fica salvo no aparelho.
- Quando a conexão volta, o app envia sozinho o que estiver pendente. Também dá para forçar com o botão de
  **sincronizar** no topo do menu.
- A faixa no topo do menu mostra quantos projetos ainda não subiram.
- Aprovação, geração e envio do relatório **precisam de internet**.

### Limpar Cache e Recarregar

Use quando o aparelho mostra projetos ou cadastros que já foram retirados do banco, ou dados desatualizados.
No menu principal, toque em **Limpar Cache e Recarregar** e confirme. O app:

1. envia o que estiver pendente no aparelho;
2. confere a conexão com o servidor;
3. apaga os dados guardados no aparelho e baixa tudo de novo, já atualizado.

É preciso estar com internet. Se algum dado de campo não puder ser enviado, ou se não houver conexão,
**nada é apagado** e o app avisa o motivo. Ensaios em andamento (rascunhos ainda não concluídos) são mantidos.

---

## 13. Tablet e celular

As telas se reorganizam conforme o tamanho:

- **Computador e tablet deitado:** menu em 2 ou 3 colunas; elaboração com pré-visualização ao lado.
- **Tablet em pé:** menu em 2 colunas; pré-visualização pelo botão **Pré-visualizar**.
- **Celular:** menu em 1 coluna; no topo, **Sair** vira só um ícone.

| Tablet em pé | Celular |
|---|---|
| ![Menu no tablet](manual_imagens/utilizacao/28_menu_tablet.png) | ![Menu no celular](manual_imagens/utilizacao/29_menu_celular.png) |

---

## 14. Dúvidas frequentes

| Situação | O que fazer |
|---|---|
| O botão do menu está apagado | Seu perfil não usa essa função; toque para ver quem pode usar. |
| "Ferramenta não encontrada" | Confira a TAG; peça ao supervisor para cadastrá-la em Gestão de Ferramentas. |
| "A TAG pertence a outro tipo" | A TAG é de outra ferramenta; use a do tipo pedido. |
| O projeto não aparece em Utilização | Só aparecem projetos **prontos para campo**; confira os filtros e sincronize. |
| Aparecem projetos que já foram retirados do banco | Use **Limpar Cache e Recarregar** no menu principal, com internet. |
| Não aparece o botão de baixar/enviar | O relatório ainda não tem as duas aprovações (elaborador e supervisor). |
| "Código inválido ou expirado" | Peça um código novo ao supervisor; o código muda a cada 30 segundos. |
| O e-mail com o relatório não chegou | Veja a caixa de spam; use **Enviar e-mail** de novo pelo ícone de download. |

---

*Para atualizar as imagens deste manual depois de mudanças no app, rode
`flutter test integration_test/manual_capturas_test.dart -d windows --dart-define=E2E_EMAIL=... --dart-define=E2E_SENHA=...`
e gere o Word com `python scripts/gerar_manual_docx.py`.*
