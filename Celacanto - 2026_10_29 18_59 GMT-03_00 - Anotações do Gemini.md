out. 29, 2026

## **Celacanto**

Anexos [Celacanto](https://calendar.google.com/calendar/event?eid=NzlpZGt0MGxzNnB0bDRkMjBwczhscG9waGUgbWljaGFlbG5ldmVzc2lsdmFAbQ)

### **Resumo**

Reunião de alinhamento com ajustes de sistemas e configuração de relatórios.

**Configuração de Equipamentos**  
Remoção de sistema obrigatório para equipamentos isolados e inclusão de colunas para repouso e operação conforme normas ISO.

**Testes e Calibração**  
Ajuste na flexibilidade de pontos de teste e restrição de calibração de ferramentas apenas para supervisores.

**Relatórios Finais**  
Ocultação de históricos internos no relatório final e limitação do campo de observações para 5 linhas.

### **Decisões**

## Alinhada

* **Adição de colunas de repouso e operação** Ficou alinhado a inclusão de duas colunas, sendo uma para repouso e outra para operação, na área de contagem de grau e ISO.

* **Remoção da marca do filtro** Ficou acordada a remoção do campo de marca de filtro, mantendo apenas a opção para casos onde a marca estiver disponível.

* **Desacoplamento entre filtros de máquina e sala** Ficou decidido retirar a rigidez da ligação direta entre a quantidade de filtros da máquina e da sala, permitindo seleções independentes.

* **Correção da unidade de luminosidade** Ficou estabelecida a alteração da unidade de medida de luminosidade de DB para lux.

* **Ocultação do histórico de supervisão** Ficou decidido remover o histórico do supervisor do relatório final exibido ao cliente.

* **Padronização do limite de observações** Ficou acordado fixar o limite de cinco linhas para todas as observações dos ensaios.

* **Agendamento da próxima reunião** Ficou alinhado o agendamento da próxima reunião para a próxima sexta-feira no mesmo horário.

### **Próximas etapas**

- [ ] \[Camila Santana\] Enviar documentação: Listar e enviar todos os documentos de equipamentos que ainda faltam ser cadastrados no sistema.

- [ ] \[Camila Santana\] Enviar normas ISO: Fornecer a lista de normas ISO que devem ser adicionadas como opção nos campos de grau das áreas.

- [ ] \[Camila Santana\] Mapear sistemas: Informar por anexo quais equipamentos (fluxo, capela, cabine) não possuem sistemas vinculados para a remoção da lógica no software.

- [ ] \[Michael Neves Silva\] Ajustar lógica software: Ajustar o sistema para que a seleção de determinados equipamentos remova automaticamente a necessidade de preenchimento do campo de sistema.

- [ ] \[Michael Neves Silva\] Corrigir unidade luminosidade: Alterar a unidade de medida do ensaio de luminosidade de decibeis para Lux.

- [ ] \[Michael Neves Silva\] Configurar contagem partículas: Configurar campos distintos para contagem de partículas de 0.5 e 5 em ambos os estados de repouso e operação.

- [ ] \[Camila Santana\] Atualizar calibrações: Coordenar com Vinicius a atualização dos certificados de calibração das ferramentas vencidas.

- [ ] \[Michael Neves Silva\] Ensinar autenticação: Documentar e instruir a equipe sobre o processo de autenticação via aplicativo para liberação de uso das ferramentas.

- [ ] \[Michael Neves Silva\] Ajustar Relatório: Remover campos de supervisor e histórico interno do relatório final destinado ao cliente.

- [ ] \[Michael Neves Silva\] Ajustar Observações: Configurar o limite de 5 linhas para o campo de observações em todos os ensaios do sistema.

- [ ] \[Camila Santana\] Validar Ensaios: Verificar a necessidade de ensaio de paralelismo na cabine de pesagem.

- [ ] \[Camila Santana\] Realizar Testes: Executar testes no sistema simulando preenchimento de dados.

- [ ] \[Michael Neves Silva\] Atualizar Modelos: Realizar ajustes nos modelos de relatório para fluxo e cabine de pesagem.

- [ ] \[Michael Neves Silva\] Agendar Reunião: Agendar e realizar a próxima reunião de acompanhamento para sexta-feira no mesmo horário.

### **Detalhes**

**Inclusão de Colunas de Repouso e Operação e Normas ISO**: Camila Santana apontou a necessidade de adicionar duas colunas separadas (uma para repouso e uma para operação) nas tabelas de graus, que vão de A até D conforme a norma IN35, aplicáveis a áreas limpas e equipamentos com contagem de partículas. Adicionalmente, Camila Santana observou que alguns clientes utilizam padrões ISO (norma 1464\) em vez de graus, exigindo a inclusão dessas opções de ISO no sistema. Michael Neves Silva questionou se havia relação direta entre grau e ISO, e Camila Santana esclareceu que não há relação direta, pois pertencem a normas distintas.

---

**Configuração de Equipamentos de Fluxo Laminar e Ausência de Sistema HVAC**: Camila Santana relatou dúvidas na montagem de projetos no aplicativo para equipamentos como fluxo laminar, capelas e cabines de pesagem e amostragem. O problema principal era o travamento do sistema ao exigir dados de "sistema" e "máquinas" que não se aplicam a esses equipamentos isolados. Michael Neves Silva e Camila Santana debateram a arquitetura, esclarecendo que o fluxo laminar possui seu próprio sistema integrado e opera de forma autônoma (comparado por Camila Santana a um exaustor), diferindo de uma sala limpa que depende de uma central de tratamento de ar (UTA). Decidiu-se que a opção de "sistema" será removida automaticamente quando o tipo de projeto selecionado for um equipamento isolado.

---

**Configuração e Relação de Filtros em Fluxos Laminares e Salas Limpas**: Foram discutidas as quantidades, dimensões e tipos de filtros (como EPA e absolutos) para o fluxo laminar. Camila Santana solicitou a remoção da obrigatoriedade do campo de marca do filtro, pois muitas etiquetas estão apagadas nos clientes, embora Michael Neves Silva tenha sugerido manter a opção de exibir um traço quando a marca estiver ausente. Houve um debate sobre a dependência lógica entre a máquina HVAC e os filtros da sala. Michael Neves Silva propôs desvincular a obrigatoriedade de correspondência direta entre a quantidade de filtros da máquina e os pontos da sala, permitindo que a pessoa usuária configure os filtros de forma independente em cada etapa.

---

**Definição de Ensaios e Critérios para Avaliação de Fluxo Laminar**: Michael Neves Silva apresentou os ensaios disponíveis no aplicativo, incluindo avaliação de sistema de filtragem (com manômetro), velocidade e uniformidade de fluxo de ar (com anemômetro), nível de ruído, luminosidade e paralelismo. Camila Santana destacou que os testes de velocidade exigem múltiplas medições por filtro (por exemplo, 10 pontos por filtro) e solicitou que o sistema permita flexibilidade na definição da quantidade de pontos de teste, refletindo a variação na exigência dos clientes.

---

**Correção de Unidade de Luminosidade e Critérios de Contagem de Partículas**: Michael Neves Silva identificou um erro em que a luminosidade estava configurada com a unidade decibéis (DB) em vez de lux (LX), o que foi confirmado por Camila Santana. Para a contagem de partículas, Camila Santana especificou a necessidade de campos separados para repouso e operação, bem como para os tamanhos de partículas de 0,5 e 5 micrômetros, devido à variação de critérios entre normas (grau versus ISO) e exigências dos clientes. Michael Neves Silva comprometeu-se a ajustar o sistema para acomodar esses quatro campos e seus respectivos critérios.

---

**Geração de Relatórios e Rastreabilidade por Código Sequencial**: Michael Neves Silva demonstrou a conclusão da elaboração de um relatório de teste e explicou que o sistema gera um código de identificação único combinando nome da empresa, CNPJ, data e horário exato em minutos para evitar conflitos caso relatórios simultâneos sejam gerados. Camila Santana questionou onde o número do CCR (código sequencial) fornecido anteriormente seria encaixado, e Michael Neves Silva confirmou que esse valor é direcionado para o campo de código sequencial para facilitar a identificação da empresa e do teste.

---

**Gestão e Controle de Acesso de Ferramentas e Calibração**: Michael Neves Silva exibiu o cadastro de ferramentas (como anemômetros), a funcionalidade de importação por planilha para grandes volumes de equipamentos e a atualização de certificados de calibração vencidos. Foi estabelecido que apenas supervisores ou administradores possuem permissão para atualizar calibrações e liberar ferramentas. Para utilizar equipamentos com calibração vencida ou em campo, é exigido um código de autenticação gerado por supervisores (semelhante a um autenticador). O sistema bloqueia o avanço do projeto caso os testes não sejam integralmente preenchidos ou liberados.

---

**Visibilidade de Histórico Interno e Campos de Revisão nos Relatórios Finais**: Camila Santana solicitou que os trâmites internos, históricos de aprovação e nomes de supervisores que aprovaram o teste sejam ocultados do relatório final em PDF ou Word enviado ao cliente, mantendo essas informações rastreáveis apenas internamente no aplicativo. Michael Neves Silva concordou em remover os campos de supervisor da visão do cliente e explicou que os códigos e marcações visíveis no ambiente de desenvolvimento (como tags de paralelismo e status de conforme/não conforme) servem apenas para a lógica interna dos templates do sistema.

---

**Formatação de Espaços em Branco e Limitação de Linhas de Observação**: Michael Neves Silva explicou que o sistema tenta evitar espaços em branco e agrupar os testes no início das páginas, embora possam ocorrer quebras em casos de grande volume de testes. Para otimizar o layout e evitar reclamações de clientes sobre relatórios desorganizados, Camila Santana e Michael Neves Silva concordaram em limitar o campo de observações para cinco linhas em todos os ensaios, evitando problemas com variações de tamanho de texto dos técnicos.

---

**Alinhamento sobre Outros Equipamentos e Próximos Passos**: Camila Santana comentou que cabines de pesagem, de segurança biológica e de amostragem possuem ensaios muito similares aos do fluxo laminar, enquanto capelas de exaustão requerem apenas três ensaios. Michael Neves Silva e Camila Santana planejam finalizar os ajustes do fluxo laminar e da cabine de pesagem antes de avançar para os testes de sistemas HVAC e capelas.

---

**Agendamento da Próxima Reunião**: O encerramento da reunião incluiu o agendamento do próximo encontro para a próxima sexta-feira no mesmo horário, devido a conflitos de agenda no meio da semana, citando a aula de pilates de Camila Santana na terça-feira e os compromissos de Michael Neves Silva, incluindo uma visita à IBM.

*Revise as anotações do Gemini para checar se estão corretas. [Confira dicas e saiba como o Gemini faz anotações](https://support.google.com/meet/answer/14754931)*

*Como está a qualidade de **destas observações?** [Responda a uma breve pesquisa](https://google.qualtrics.com/jfe/form/SV_5bXzKQfylMIhSXc?confid=MYPGE3H-dkNQQYA6P2F0DxIXOBEQAjIGCIoCIAAYBQg&detailLevel=standard&hasImages=False&entryPoint=footerMain&isGoogler=False&lang=pt-BR) para nos dar seu feedback, incluindo o quanto as observações foram úteis para o que você precisa.*