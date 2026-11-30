# Manual do Supervisor/Admin — Autenticador de Liberação

Este manual explica como o **supervisor** ou **admin** instala e configura o autenticador, e como usá-lo para liberar o técnico quando uma ferramenta está com a calibração vencida.

## 1. Pré-requisitos

- Conta no app Celacanto com perfil **supervisor** ou **admin**. O admin também libera o técnico, mas só funciona se ele mesmo configurar o autenticador em **Configuração do Autenticador** (seção 3). Sem essa configuração, o código dele não é aceito.
- Celular com o **Google Authenticator** ou o **Microsoft Authenticator**.
- Internet no momento da configuração.
- Data e hora do celular em **modo automático**. Horário errado faz o código ser recusado.

## 2. Instalar o aplicativo autenticador

1. Abra a Play Store (Android) ou a App Store (iPhone).
2. Pesquise por **Google Authenticator** (ou Microsoft Authenticator) e instale.
3. Abra o app uma vez e conclua a tela inicial.

## 3. Configurar o autenticador (uma única vez)

Use um aparelho com o app Celacanto aberto para mostrar o QR code e o celular com o autenticador para lê-lo. Pode ser o mesmo celular, usando a chave manual do passo 5.

1. No Celacanto, faça login com sua conta de supervisor/admin.
2. No menu inicial, toque em **Configuração do Autenticador** (visível só para supervisor/admin).
3. No cartão **Autenticador de liberação**, toque em **Configurar**.
4. Aparece um QR code. No autenticador, toque em **+** → **Ler código QR** e leia o QR do Celacanto.
5. Se não puder ler o QR (por exemplo, usando um único celular), toque em copiar ao lado da chave e, no autenticador, escolha **Inserir chave de configuração**. Cole a chave.
6. Uma entrada **Celacanto (seu e-mail)** passa a aparecer no autenticador, com um código de 6 dígitos que muda a cada 30 segundos.
7. No Celacanto, digite o código de 6 dígitos atual e toque em **Confirmar**.
8. Ao aparecer **"Autenticador configurado!"**, o cartão fica verde com o texto **Ativo**.

> **Importante:** a configuração só vale depois de confirmar o código. Se cancelar antes, nada é ativado.
>
> **Reconfigurar:** o botão **Reconfigurar** gera uma nova chave. A chave anterior continua valendo até o novo código ser confirmado. Se trocar de celular, reconfigure antes de desfazer-se do aparelho antigo.

## 4. Configurar a autorização offline (recomendado, uma única vez)

Permite liberar o técnico quando ele estiver **sem internet** em campo. A configuração exige internet.

1. Em **Configuração do Autenticador**, no cartão **Autorização offline assinada**, toque em **Configurar**.
2. Crie um **PIN de 6 a 32 caracteres**, confirme-o e toque em **Continuar**.
3. Ao aparecer **"Autorização offline configurada."**, o cartão fica verde com **Chave configurada neste dispositivo**.

> A chave privada fica protegida por esse PIN, **somente neste celular**. Guarde o PIN: não é possível recuperá-lo. Se esquecê-lo, é preciso **Reconfigurar**.
> A autorização offline vale apenas no aparelho em que foi configurada.

Para o técnico validar a assinatura offline, o aparelho dele precisa ter feito login com internet **depois** dessa configuração. É nesse login que o app baixa a chave pública do supervisor.

## 5. Como liberar o técnico — com internet (código do autenticador)

> **Supervisor/Admin usando o app:** quando quem usa o app é um supervisor ou admin, **não é preciso código nem motivo** — para ferramenta vencida, ensaio encerrado incompleto ou relatório finalizado com testes pendentes, o app só pede uma **confirmação**, que fica registrada no histórico do projeto. O código abaixo vale para o **técnico**.

Quando o técnico escanear uma ferramenta com calibração **vencida**, o app abre a tela de liberação excepcional.

1. O técnico escreve a **justificativa** (obrigatória) e avisa o supervisor.
2. O supervisor **avalia** a situação e decide se autoriza.
3. Se autorizar, o supervisor (ou admin) abre o autenticador no celular e informa ao técnico o **código de 6 dígitos** de **Celacanto**.
4. O técnico digita o código e toca em **Autorizar**.
5. O app confirma com a mensagem **"Liberação autorizada por (nome do supervisor)"**, e o técnico segue o fluxo.

Regras do código:

- **Vale por cerca de 30 a 60 segundos.** Se expirar, use o novo código que aparecer.
- **Cada código só pode ser usado uma vez.** Aguarde o código seguinte para uma nova liberação.
- Após várias tentativas erradas, o técnico fica bloqueado por alguns minutos.
- **Não passe o código com antecedência.** Informe-o apenas depois de avaliar a justificativa.

## 6. Como liberar o técnico — sem internet (assinatura offline)

1. O técnico escreve a justificativa e toca em **Sem internet**.
2. O app do técnico mostra uma **solicitação** (texto longo). Ele copia e envia ao supervisor por WhatsApp, SMS, etc.
3. No celular do supervisor, vá em **Configuração do Autenticador → Assinar solicitação**.
4. Digite o **PIN** de autorização offline.
5. Cole a solicitação recebida e toque em **Assinar**.
6. Copie o **token assinado** que aparece e envie ao técnico.
7. O técnico cola o token no campo **Token assinado pelo supervisor** e toca em **Validar autorização**.

Regras da autorização offline:

- A solicitação vale **5 minutos**. Se expirar, o técnico deve gerar outra.
- Cada autorização vale **uma única vez**, apenas para aquela ferramenta e aquele projeto.
- Quando o técnico voltar a ter internet, a liberação é **reconciliada** automaticamente no servidor, com prazo máximo de 30 dias. Ela é registrada no relatório e na auditoria.

## 7. Registro e responsabilidade

Toda liberação fica registrada com o nome do supervisor, o projeto, a ferramenta, a justificativa, a data/hora e o método (código ou assinatura offline). Por isso:

- Não compartilhe o celular do autenticador nem o PIN offline.
- Só libere depois de avaliar a justificativa do técnico.
- Se perder o celular, avise o administrador e reconfigure o autenticador em outro aparelho.

## 8. Problemas comuns

| Problema | Causa provável | O que fazer |
|---|---|---|
| "Código incorreto" ao configurar | Horário do celular errado ou código expirado | Ative data/hora automáticas e digite o código atual |
| "Código inválido ou expirado" ao liberar | Código antigo, já usado ou de outro domínio; ou o admin/supervisor ainda não configurou o autenticador | Use o código novo que aparece no autenticador; confirme a configuração em Configuração do Autenticador |
| "Muitas tentativas" | Várias tentativas erradas | Aguarde alguns minutos |
| "Sem conexão para validar o código" | Técnico sem internet | Usar a assinatura offline (seção 6) |
| "Solicitação inválida ou expirada" | Passaram mais de 5 minutos | O técnico gera nova solicitação |
| "Chave do supervisor não está sincronizada neste dispositivo" | O técnico não fez login online depois da configuração do supervisor | O técnico faz login com internet e tenta novamente |
| "Apenas supervisores/admins usam o autenticador" | Perfil da conta não é supervisor/admin | Pedir ao administrador para ajustar o perfil |
