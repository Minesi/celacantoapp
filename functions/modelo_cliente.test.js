const fs = require("fs");
const path = require("path");
const test = require("node:test");
const assert = require("node:assert/strict");
const PizZip = require("pizzip");
const Docxtemplater = require("docxtemplater");
const {
  aplicarMesclagemVertical,
  aplicarObservacoesPorAnexo,
  codigoSequencial,
  condicoesDeEnsaios,
  condicoesDePesagem,
  linhasDeObservacao,
  instrumentosUtilizados,
  normalizarTagsTemplate,
  placeholdersDeResultados,
} = require("./modelo_cliente");

function renderizarFluxoLaminar(projeto) {
  const zip = new PizZip(fs.readFileSync(path.join(__dirname, "templates", "fluxo_laminar.docx")));
  normalizarTagsTemplate(zip);
  const doc = new Docxtemplater(zip, { paragraphLoop: true, linebreaks: true, nullGetter: () => "" });
  doc.render({ "NOME DO CLIENTE": "CLIENTE", ...placeholdersDeResultados(), ...condicoesDeEnsaios(projeto) });
  const xml = doc.getZip().file("word/document.xml").asText();
  return xml.replace(/<[^>]+>/g, "");
}

test("numera em sequência somente os anexos visíveis", () => {
  const condicoes = condicoesDeEnsaios({ ensaiosSelecionados: ["integridadeFiltros"] });
  assert.equal(condicoes.ens_integridade, true);
  assert.equal(condicoes.ens_contagem, false);
  assert.equal(condicoes.ens_paralelismo, false);
  assert.equal(condicoes.anexo_integridade, "1");
  assert.equal(condicoes.anexo_calibracao, "2");
  assert.equal(condicoes.anexo_assinaturas, "3");
  assert.equal(condicoes.anexo_conclusao, "4");
});

function renderizarPesagem(projeto) {
  const zip = new PizZip(fs.readFileSync(path.join(__dirname, "templates", "pesagem.docx")));
  normalizarTagsTemplate(zip);
  const doc = new Docxtemplater(zip, { paragraphLoop: true, linebreaks: true, nullGetter: () => "" });
  doc.render({ "NOME DO CLIENTE": "CLIENTE", ...placeholdersDeResultados(), ...condicoesDePesagem(projeto) });
  const xml = doc.getZip().file("word/document.xml").asText();
  return xml.replace(/<[^>]+>/g, "");
}

test("pesagem mostra somente os anexos dos ensaios selecionados e renumera", () => {
  const texto = renderizarPesagem({ ensaiosSelecionados: ["integridadeFiltros", "contagemParticulas"] });
  assert.match(texto, /ANEXO 1 - INTEGRIDADE E ESTANQUEIDADE/);
  assert.match(texto, /ANEXO 2 - ENSAIO DE CONTAGEM/);
  assert.match(texto, /Anexo 3 – Verificação da Calibração/);
  assert.doesNotMatch(texto, /AVALIAÇÃO DO SISTEMA DE FILTRAGEM/);
  assert.doesNotMatch(texto, /VELOCIDADE E UNIFORMIDADE/);
  assert.doesNotMatch(texto, /Avaliação do Sistema de Filtragem/);
  assert.match(texto, /Contagem de Partículas Não Viáveis “Em repouso”/);
  assert.match(texto, /Integridade e Estanqueidade dos Filtros HEPA/);
  assert.doesNotMatch(texto, /Visualização do Fluxo de Ar/);
});

test("tabela de testes segue a ordem dos anexos e inclui visualização quando selecionada", () => {
  const texto = renderizarPesagem({ ensaiosSelecionados: ["nivelRuido", "luminosidade", "visualizacaoFluxo"] });
  const posicao = (trecho) => texto.indexOf(trecho);
  assert.ok(posicao("Nível de Ruído") >= 0);
  assert.ok(posicao("Nível de Ruído") < posicao("Luminosidade"));
  assert.match(texto, /Visualização do Fluxo de Ar/);
  assert.ok(posicao("Visualização do Fluxo de Ar") < posicao("VISUALIZAÇÃO DO FLUXO DE AR"));
});

test("contagem usa o limite digitado na elaboração e cai no da IN 35 para a classificação", () => {
  const salas = [{
    id: "S1",
    nome: "FLUXO LAMINAR 1",
    configEnsaios: {
      contagemParticulas: {
        estado: "ambos",
        classe_repouso: "Grau C",
        classe_operacao: "Grau C",
        criterioMax_repouso: "100000",
        criterioMax_operacao: "",
      },
    },
  }];
  const saida = placeholdersDeResultados({ pontosLeitura: [], resultadosEnsaios: [], salas });
  const [repouso, operacao] = saida.contagemLinhas;
  assert.equal(repouso.criterio05, "100000");
  assert.equal(repouso.criterio5, "2930");
  assert.equal(operacao.criterio05, "3520000");
  assert.equal(operacao.criterio5, "29300");
});

test("contagem só em operação gera uma linha e usa a classe ISO escolhida", () => {
  const salas = [{
    id: "S1",
    nome: "FLUXO LAMINAR 1",
    configEnsaios: { contagemParticulas: { estado: "operacao", classe_operacao: "ISO 5" } },
  }];
  const saida = placeholdersDeResultados({
    pontosLeitura: [
      { ensaioTipo: "contagemParticulas", numeroPonto: 1, estado: "operacao", valor05um: "1000", valor5um: "40", salaId: "S1" },
    ],
    salas,
  });
  assert.deepEqual(saida.contagemLinhas.map((linha) => [linha.classe, linha.criterio05, linha.criterio5]), [
    ["ISO 5 (Operação)", "3520", "-"],
  ]);
  assert.equal(saida.grau_contagem, "ISO 5");
  assert.equal(saida.resultado_cont_op, "Conforme");
  assert.equal(saida.resultado_cont_rep, "-");
});

test("pesagem mostra paralelismo com resultado mesmo sem ensaio selecionado", () => {
  const condicoes = condicoesDePesagem({ ensaiosSelecionados: [], paralelismo: { resultado: "3°" } });
  assert.equal(condicoes.ens_paralelismo, true);
  assert.equal(condicoes.anexo_paralelismo, "1");
});

test("pesagem sem ensaios selecionados mantem somente calibracao, registro e conclusao", () => {
  const texto = renderizarPesagem({ ensaiosSelecionados: [] });
  assert.doesNotMatch(texto, /ANEXO \d/);
  assert.match(texto, /Anexo 1 – Verificação da Calibração/);
  assert.match(texto, /Anexo 2 - Registro de Assinaturas/);
  assert.doesNotMatch(texto, /Visualização do Fluxo de Ar/);
  assert.match(texto, /Anexo 3 - Conclusão/);
});

test("mapeia todos os ensaios do Fluxo Laminar para suas seções", () => {
  const condicoes = condicoesDeEnsaios({
    ensaiosSelecionados: [
      "avaliacaoFiltragem",
      "velocidadeFluxo",
      "integridadeFiltros",
      "nivelRuido",
      "luminosidade",
      "contagemParticulas",
      "visualizacaoFluxo",
      "paralelismoFluxo",
    ],
  });
  for (const anexo of ["avaliacaoFiltragem", "velocidade", "integridade", "ruido", "luminosidade", "contagem", "visualizacao", "paralelismo"]) {
    assert.equal(condicoes[`ens_${anexo}`], true, anexo);
    assert.notEqual(condicoes[`anexo_${anexo}`], "", anexo);
  }
});

test("seleciona somente ferramentas de ensaios executados e remove TAG repetida", () => {
  const instrumentos = instrumentosUtilizados({
    ferramentasEscaneadas: {
      "Máquina de Fumaça": [
        { tipo: "Máquina de Fumaça", tag: "MF-01", numeroCertificado: "CERT-MF", validade: "12/2027" },
      ],
      Fotômetro: [
        { tipo: "Fotômetro", tag: "FOT-01", numeroCertificado: "CERT-FOT", validade: "12/2027" },
      ],
      Manômetro: [
        { tipo: "Manômetro", tag: "MAN-01", numeroCertificado: "CERT-MAN", validade: "12/2027" },
      ],
    },
    resultadosEnsaios: [{ ensaioTipo: "visualizacaoFluxo" }, { ensaioTipo: "integridadeFiltros" }],
    paralelismo: { resultado: "Linhas paralelas" },
  });

  assert.deepEqual(instrumentos.map((instrumento) => instrumento.tag), ["FOT-01", "MF-01"]);
  assert.deepEqual(instrumentos.find((instrumento) => instrumento.tag === "MF-01").ensaios, [
    "paralelismoFluxo",
    "visualizacaoFluxo",
  ]);
});

test("separa resultados de velocidade, integridade e paralelismo", () => {
  const dados = placeholdersDeResultados({
    pontosLeitura: [
      { ensaioTipo: "velocidadeFluxo", filtroIndice: "1", valor05um: "0,46" },
      { ensaioTipo: "integridadeFiltros", valor05um: "0,006" },
      { ensaioTipo: "paralelismoFluxo", valor05um: "3" },
      { ensaioTipo: "paralelismoFluxo", valor05um: "5" },
    ],
    resultadosEnsaios: [
      {
        ensaioTipo: "velocidadeFluxo",
        dados: { media: "0.46", desvioPadraoRelativo: "12.5" },
      },
    ],
  });

  assert.deepEqual(dados.velocidadePontos.map((linha) => [linha.ponto, linha.valor, linha.media]), [["1", "0,46", "0,46"]]);
  assert.equal(dados.integridadeFiltros[0].valor, "0,006");
  assert.deepEqual(dados.paralelismoPontos.map((linha) => linha.angulo), ["3", "5"]);
  assert.equal(dados.cal_res_para, "5°");
});

test("modelo Fluxo Laminar com 1 teste mostra apenas a integridade", () => {
  const texto = renderizarFluxoLaminar({ ensaiosSelecionados: ["integridadeFiltros"] });
  assert.match(texto, /Integridade e Estanqueidade dos Filtros HEPA/);
  assert.match(texto, /ANEXO 1 - INTEGRIDADE E ESTANQUEIDADE/);
  assert.match(texto, /Anexo 2 – Verificação da Calibração/);
  assert.match(texto, /Anexo 4 - Conclusão de Qualificação/);
  for (const ausente of [
    "Avaliação do Sistema de Filtragem",
    "VELOCIDADE E UNIFORMIDADE",
    "NÍVEL DE RUÍDO",
    "INTENSIDADE LUMINOSA",
    "Contagem de Partículas Não Viáveis",
    "VISUALIZAÇÃO DO FLUXO DE AR",
    "PARALELISMO DO FLUXO DE AR",
  ]) {
    assert.equal(texto.toUpperCase().includes(ausente.toUpperCase()), false, `não deveria conter "${ausente}"`);
  }
  assert.doesNotMatch(texto, /\{[#/]?(ens|anexo)_/);
});

test("modelo Fluxo Laminar inclui contagem e paralelismo quando selecionados", () => {
  const texto = renderizarFluxoLaminar({
    ensaiosSelecionados: ["integridadeFiltros", "contagemParticulas"],
    paralelismo: { resultado: "Linhas paralelas" },
  });
  assert.match(texto, /ANEXO 1 - INTEGRIDADE/);
  assert.match(texto, /ANEXO 2 - ENSAIO DE CONTAGEM/);
  assert.match(texto, /ANEXO 3 - PARALELISMO/);
  assert.match(texto, /Anexo 4 – Verificação da Calibração/);
  assert.match(texto, /Contagem de Partículas Não Viáveis “Em operação”/);
  assert.equal(texto.includes("NÍVEL DE RUÍDO"), false);
});

test("modelo Fluxo Laminar não exibe o registro estruturado dos ensaios", () => {
  const zip = new PizZip(fs.readFileSync(path.join(__dirname, "templates", "fluxo_laminar.docx")));
  normalizarTagsTemplate(zip);
  const doc = new Docxtemplater(zip, { paragraphLoop: true, linebreaks: true, nullGetter: () => "" });
  doc.render({
    "NOME DO CLIENTE": "CLIENTE",
    ...condicoesDeEnsaios({ ensaiosSelecionados: [] }),
  });
  const texto = doc.getZip().file("word/document.xml").asText().replace(/<[^>]+>/g, "");
  for (const removido of ["REGISTRO ESTRUTURADO DOS ENSAIOS", "MAQUINAS", "SALAS E FILTROS", "PONTOS DE LEITURA"]) {
    assert.equal(texto.includes(removido), false, removido);
  }
  assert.equal(texto.includes("{#handlingUnits}"), false);
  assert.equal(texto.includes("{/pontosPorEnsaio}"), false);
});

test("modelo Fluxo Laminar usa tags exclusivas para cada resultado", () => {
  const zip = new PizZip(fs.readFileSync(path.join(__dirname, "templates", "fluxo_laminar.docx")));
  const documento = zip.file("word/document.xml").asText();
  const cabecalho = zip.file("word/header1.xml").asText();

  for (const tag of [
    "{#avaliacaoFiltros}",
    "{#velocidadePontos}",
    "{#velocidadeFiltros}",
    "{#integridadeFiltros}",
    "{#ruidoPontos}",
    "{#luminosidadePontos}",
    "{#contagemPontos}",
    "{#contagemTeste}",
    "{#paralelismoPontos}",
    "{cal_res_para}",
  ]) {
    assert.equal(documento.includes(tag), true, tag);
  }
  // Nenhuma tabela de pontos com quantidade fixa nem classe fixa na Tabela de teste.
  for (const fixa of ["{res_ruido_1}", "{res_lum_1}", "{res_cont_1_05}", "{res_vel_p1_f1}", "{ponto_aval_1}", "{GRAU1}", "Grau B", "310/1"]) {
    assert.equal(documento.includes(fixa), false, fixa);
  }
  assert.match(cabecalho, /\{CODIGO SEQUENCIAL\}/);
  for (const tagAntiga of ["{RESULTADO}", "{CALCULO RESULTADO}", "{Resultado 1}", "{Calculo resultado 1}"]) {
    assert.equal(documento.includes(tagAntiga), false, tagAntiga);
  }
  assert.equal(documento.includes("REGISTRO ESTRUTURADO DOS ENSAIOS"), false);
  assert.equal((documento.match(/<w:pageBreakBefore\/>/g) || []).length >= 11, true);
});

function renderizarModeloCompleto(template, dados) {
  const zip = new PizZip(fs.readFileSync(path.join(__dirname, "templates", template)));
  normalizarTagsTemplate(zip);
  const doc = new Docxtemplater(zip, { paragraphLoop: true, linebreaks: true, nullGetter: () => "" });
  doc.render(dados);
  const mescladas = aplicarMesclagemVertical(doc.getZip());
  const xml = doc.getZip().file("word/document.xml").asText();
  return { xml, texto: xml.replace(/<[^>]+>/g, ""), mescladas, zip: doc.getZip() };
}

const TODOS_OS_ENSAIOS = [
  "avaliacaoFiltragem",
  "velocidadeFluxo",
  "integridadeFiltros",
  "nivelRuido",
  "luminosidade",
  "contagemParticulas",
  "visualizacaoFluxo",
  "paralelismoFluxo",
];

const EQUIPAMENTO_FLUXO = {
  id: "S1",
  nome: "FLUXO LAMINAR 1",
  filtros: [],
  configEnsaios: {
    avaliacaoFiltragem: { pontos: "2", nomeFiltro: "HEPA-UNICO", dimensoesFiltro: "1250 x 730" },
    velocidadeFluxo: { pontos: "7", nomeFiltro: "HEPA-UNICO", dimensoesFiltro: "1250 x 730" },
    integridadeFiltros: { pontos: "2", nomeFiltro: "HEPA-UNICO", dimensoesFiltro: "1250 x 730" },
    nivelRuido: { pontos: "6", estado: "operacao" },
    luminosidade: { pontos: "8" },
    contagemParticulas: { pontos: "4", estado: "repouso", classe_repouso: "ISO 5" },
  },
};

function pontosDoEquipamento() {
  const serie = (ensaioTipo, quantidade, valor, extra = {}) =>
    Array.from({ length: quantidade }, (_, i) => ({ ensaioTipo, numeroPonto: i + 1, valor05um: valor, salaId: "S1", ...extra }));
  return [
    ...serie("avaliacaoFiltragem", 2, "120"),
    ...serie("velocidadeFluxo", 7, "0.46"),
    ...serie("integridadeFiltros", 2, "0.004"),
    ...serie("nivelRuido", 6, "61", { estado: "operacao" }),
    ...serie("luminosidade", 8, "777"),
    ...serie("contagemParticulas", 4, "4321", { estado: "repouso", valor5um: "0" }),
    ...serie("paralelismoFluxo", 5, "3"),
  ];
}

test("modelo Fluxo Laminar cria uma linha por ponto, sem limite, e mescla o nome do filtro", () => {
  const valores = placeholdersDeResultados({ pontosLeitura: pontosDoEquipamento(), salas: [EQUIPAMENTO_FLUXO] });
  const { xml, texto, mescladas } = renderizarModeloCompleto("fluxo_laminar.docx", {
    ...valores,
    ...condicoesDeEnsaios({ ensaiosSelecionados: TODOS_OS_ENSAIOS }),
    "CODIGO SEQUENCIAL": "PRJ-TESTE-001",
  });
  // O nome do filtro aparece uma vez por ensaio (avaliação, velocidade, vazão, integridade).
  assert.equal(texto.split("HEPA-UNICO").length - 1, 4);
  assert.equal(mescladas > 0, true);
  assert.match(xml, /<w:vMerge w:val="restart"\/>/);
  assert.equal(texto.includes("[[mescla"), false);
  // 8 pontos de luminosidade e 6 de ruído, só em operação; contagem só em repouso, com a classe escolhida.
  assert.equal(texto.split("777").length - 1, 9); // 8 pontos + média
  assert.equal(texto.split("61").length - 1 >= 6, true);
  assert.match(texto, /Opera\u00e7\u00e3o/);
  assert.match(texto, /Contagem de Partículas Não Viáveis “Em repouso”/);
  assert.doesNotMatch(texto, /Contagem de Partículas Não Viáveis “Em operação”/);
  assert.match(texto, /classe de limpeza “ISO 5”/);
  assert.match(texto, /ISO 5 \(Repouso\)/);
  assert.equal(texto.split("4321").length - 1, 4);
  assert.doesNotMatch(texto, /\{[#/]?[a-zA-Z_]+\}/);
});

test("modelo Pesagem cria uma linha por ponto e mostra só o estado escolhido no ruído", () => {
  const valores = placeholdersDeResultados({ pontosLeitura: pontosDoEquipamento(), salas: [EQUIPAMENTO_FLUXO] });
  const { texto } = renderizarModeloCompleto("pesagem.docx", {
    ...valores,
    ...condicoesDePesagem({ ensaiosSelecionados: TODOS_OS_ENSAIOS }),
  });
  assert.equal(texto.split("HEPA-UNICO").length - 1, 4);
  assert.equal(texto.split("777").length - 1, 9); // 8 pontos + média
  assert.doesNotMatch(texto, /Repouso.{0,40}61/);
  assert.equal(texto.includes("[[mescla"), false);
  assert.doesNotMatch(texto, /\{[#/]?[a-zA-Z_]+\}/);
});

test("modelo Fluxo Laminar repete a linha de calibração uma vez por instrumento", () => {
  const zip = new PizZip(fs.readFileSync(path.join(__dirname, "templates", "fluxo_laminar.docx")));
  normalizarTagsTemplate(zip);
  const doc = new Docxtemplater(zip, { paragraphLoop: true, linebreaks: true, nullGetter: () => "" });
  doc.render({
    "NOME DO CLIENTE": "CLIENTE",
    ...condicoesDeEnsaios({ ensaiosSelecionados: [] }),
    instrumentosUtilizados: [
      { nome: "Fotômetro", tag: "FOT-01", certificado: "CERT-FOT", validade: "12/2027" },
      { nome: "Máquina de Fumaça", tag: "MF-01", certificado: "N/A", validade: "N/A" },
    ],
  });
  const texto = doc.getZip().file("word/document.xml").asText().replace(/<[^>]+>/g, "");
  assert.equal((texto.match(/FOT-01/g) || []).length, 1);
  assert.equal((texto.match(/MF-01/g) || []).length, 1);
  assert.equal((texto.match(/CERT-FOT/g) || []).length, 1);
  assert.equal(texto.includes("{#instrumentosUtilizados}"), false);
  assert.equal(texto.includes("{/instrumentosUtilizados}"), false);
});

test("modelo Fluxo Laminar restringe as tags do primeiro anexo ao ensaio de avaliação", () => {
  const zip = new PizZip(fs.readFileSync(path.join(__dirname, "templates", "fluxo_laminar.docx")));
  const xml = zip.file("word/document.xml").asText();
  const textoDosParagrafos = (xml.match(/<w:p\b[\s\S]*?<\/w:p>/g) || [])
    .map((paragrafo) => [...paragrafo.matchAll(/<w:t\b[^>]*>([\s\S]*?)<\/w:t>/g)]
      .map((match) => match[1])
      .join(""))
    .join("\n");

  assert.match(textoDosParagrafos, /\{TAG INSTRUMENTO_AVALIACAO\}/);
  assert.match(textoDosParagrafos, /\{CERTIFICADO DE CALIBRAÇÃO_AVALIACAO\}/);
  assert.equal(textoDosParagrafos.includes("{TAG INSTRUMENTO}"), false);
  assert.equal(textoDosParagrafos.includes("{CERTIFICADO DE CALIBRAÇÃO}"), false);
});

test("placeholders do Pesagem separam o ruído por estado e calculam vazão e integridade", () => {
  const dados = placeholdersDeResultados({
    pontosLeitura: [
      { ensaioTipo: "nivelRuido", numeroPonto: 1, estado: "repouso", valor05um: "70" },
      { ensaioTipo: "nivelRuido", numeroPonto: 1, estado: "operacao", valor05um: "72" },
      { ensaioTipo: "integridadeFiltros", numeroPonto: 1, valor05um: "0.005" },
      { ensaioTipo: "paralelismoFluxo", numeroPonto: 1, valor05um: "14.04" },
    ],
    resultadosEnsaios: [
      { ensaioTipo: "velocidadeFluxo", dados: { vazaoPorFiltro: [{ mediaMs: 0.46, areaM2: 0.9125, vazaoM3h: 1511.1 }] } },
      {
        ensaioTipo: "integridadeFiltros",
        dados: {
          integridade: {
            parcial: { assentamento: true, estrutura: false, meioFiltrante: true },
            acoesCorretivas: ["Troca do filtro"],
            reparoX: "120",
            novoEnsaioConforme: true,
          },
        },
      },
      { ensaioTipo: "visualizacaoFluxo", conforme: true, dados: { verificacoesVisualizacao: [true, true], tempoDissipacao: "12" } },
      { ensaioTipo: "paralelismoFluxo", dados: { paralelismo: [{ numeroPonto: 1, distanciaL: "900", distanciaX: "225" }] } },
    ],
  });

  assert.deepEqual(dados.ruidoPontos.map((linha) => [linha.estado, linha.valor, linha.media]), [
    ["Repouso", "70", "70"],
    ["Operação", "72", "72"],
  ]);
  assert.equal(dados.integridadeFiltros[0].resultado, "Conforme");
  assert.equal(dados.int_parcial_estrutura, "Não conforme");
  assert.equal(dados.int_acao_troca, "X");
  assert.equal(dados.int_acao_aperto, "");
  assert.equal(dados.int_reparo_x, "120");
  assert.equal(dados.int_novo_ensaio, "Conforme");
  assert.equal(dados.vis_1, "Conforme");
  assert.equal(dados.vis_tempo, "12");
  assert.equal(dados.vis_resultado, "Conforme");
  assert.equal(dados.paralelismoPontos[0].L, "900");
  assert.equal(dados.paralelismoPontos[0].X, "225");
});

test("data de execução do Pesagem usa o fuso de São Paulo", () => {
  const dados = placeholdersDeResultados({
    resultadosEnsaios: [{ ensaioTipo: "velocidadeFluxo", dataHora: "2026-10-07T02:30:00Z" }],
  });
  assert.equal(dados["DATA EXECUCAO VELOCIDADE"], "06/10/2026");
  assert.equal(dados["DATA EXECUCAO RUIDO"], "-");
});

test("avaliação da Pesagem gera uma linha por unidade de filtro com perda e resultado", () => {
  const dados = placeholdersDeResultados({
    pontosLeitura: [
      { ensaioTipo: "avaliacaoFiltragem", numeroPonto: 1, valor05um: "120" },
      { ensaioTipo: "avaliacaoFiltragem", numeroPonto: 2, valor05um: "600" },
    ],
    salas: [{ filtros: [{ tipo: "H14", quantidade: 2, modelo: "M-1", dimensoes: "1250 x 730" }] }],
  });
  assert.deepEqual(dados.avaliacaoFiltros.map((linha) => [linha.filtro, linha.ponto, linha.perda, linha.resultado]), [
    ["H14", "1", "120", "Conforme"],
    ["H14", "2", "600", "N\u00e3o conforme"],
  ]);
  // Filtro, dimensões e critério numa única célula mesclada.
  assert.deepEqual(dados.avaliacaoFiltros.map((linha) => linha.m_filtro), ["[[mescla:inicio]]H14", "[[mescla:continua]]"]);
});

test("equipamento sem filtros cadastrados usa o filtro único informado em cada ensaio", () => {
  const dados = placeholdersDeResultados({
    pontosLeitura: [
      { ensaioTipo: "avaliacaoFiltragem", numeroPonto: 1, valor05um: "120" },
      { ensaioTipo: "avaliacaoFiltragem", numeroPonto: 2, valor05um: "130" },
      { ensaioTipo: "velocidadeFluxo", numeroPonto: 1, valor05um: "0.46" },
      { ensaioTipo: "velocidadeFluxo", numeroPonto: 2, valor05um: "0.46" },
      { ensaioTipo: "velocidadeFluxo", numeroPonto: 3, valor05um: "0.46" },
    ],
    salas: [{
      id: "S1",
      nome: "PESAGEM 1",
      filtros: [],
      configEnsaios: {
        avaliacaoFiltragem: { pontos: "2", nomeFiltro: "HEPA H14", dimensoesFiltro: "1250 x 730" },
        velocidadeFluxo: { pontos: "3", nomeFiltro: "HEPA H14", dimensoesFiltro: "1250 x 730" },
      },
    }],
  });
  assert.deepEqual(dados.avaliacaoFiltros.map((linha) => [linha.filtro, linha.dimensoes, linha.perda]), [
    ["HEPA H14", "1250 x 730", "120"],
    ["HEPA H14", "1250 x 730", "130"],
  ]);
  assert.equal(dados.velocidadeFiltros.length, 1);
  assert.equal(dados.velocidadeFiltros[0].filtro, "HEPA H14");
  assert.equal(dados.velocidadeFiltros[0].pontos.length, 3);
  assert.equal(dados.velocidadeFiltros[0].area, "0,9125");
});

test("integridade da Pesagem lista cada filtro com sala e resultado", () => {
  const dados = placeholdersDeResultados({
    pontosLeitura: [{ ensaioTipo: "integridadeFiltros", numeroPonto: 1, valor05um: "0.005" }],
    salas: [{ nome: "Sala 210", filtros: [{ tipo: "H14", quantidade: 1, dimensoes: "1250 x 730" }] }],
  });
  assert.deepEqual(dados.integridadeFiltros, [{
    filtro: "H14", sala: "Sala 210", numero: "1", ponto: "1", dimensoes: "1250 x 730", concentracaoGerada: "-", criterio: "< 0,01%",
    valor: "0,005", resultado: "Conforme", m_filtro: "H14", m_dimensoes: "1250 x 730", m_criterio: "< 0,01%",
  }]);
});

test("velocidade da Pesagem calcula média, área e vazão por filtro", () => {
  const dados = placeholdersDeResultados({
    pontosLeitura: [
      { ensaioTipo: "velocidadeFluxo", numeroPonto: 1, valor05um: "0.46" },
      { ensaioTipo: "velocidadeFluxo", numeroPonto: 2, valor05um: "0.46" },
      { ensaioTipo: "velocidadeFluxo", numeroPonto: 3, valor05um: "0.46" },
      { ensaioTipo: "velocidadeFluxo", numeroPonto: 4, valor05um: "0.46" },
    ],
    salas: [{ nome: "Sala 210", filtros: [{ tipo: "H14", quantidade: 2, dimensoes: "1250 x 730" }] }],
  });
  assert.deepEqual(dados.velocidadeFiltros[0], {
    filtro: "H14",
    pontos: [
      { ponto: "1", valor: "0,46" },
      { ponto: "2", valor: "0,46" },
    ],
    mediaEsperada: "-",
    mediaMs: "0,46",
    criterioDesvio: "\u2264 15%",
    desvioCalculado: "0",
    area: "0,9125",
    vazao: "1.511,1",
    criterio: "0,36 a 0,54",
    resultado: "Conforme",
  });
  assert.equal(dados.velocidadeFiltros.length, 2);
  // Dois filtros: cada um mescla nome, média e resultado nos seus dois pontos.
  assert.deepEqual(dados.velocidadePontos.map((linha) => linha.m_filtro), [
    "[[mescla:inicio]]H14", "[[mescla:continua]]", "[[mescla:inicio]]H14", "[[mescla:continua]]",
  ]);
});

test("pontos da velocidade usam a localização digitada pelo elaborador", () => {
  const dados = placeholdersDeResultados({
    pontosLeitura: [
      { ensaioTipo: "velocidadeFluxo", numeroPonto: 1, valor05um: "0.46" },
      { ensaioTipo: "velocidadeFluxo", numeroPonto: 2, valor05um: "0.44" },
    ],
    salas: [{
      nome: "Sala 210",
      configEnsaios: { velocidadeFluxo: { localizacoes: "P1 (centro), P2 (borda)" } },
      filtros: [{ tipo: "H14", quantidade: 1, dimensoes: "1250 x 730" }],
    }],
  });
  assert.deepEqual(dados.velocidadeFiltros[0].pontos.map((p) => p.ponto), ["P1 (centro)", "P2 (borda)"]);
});

const CONTAGEM_GRAU_C = { contagemParticulas: { estado: "ambos", classe_repouso: "Grau C", classe_operacao: "Grau C" } };

test("contagem da Pesagem separa repouso e operação com limites do Grau C (IN 35)", () => {
  const dados = placeholdersDeResultados({
    pontosLeitura: [
      { ensaioTipo: "contagemParticulas", numeroPonto: 1, estado: "repouso", valor05um: "100", valor5um: "5", salaId: "S1" },
      { ensaioTipo: "contagemParticulas", numeroPonto: 1, estado: "operacao", valor05um: "4000000", valor5um: "30000", salaId: "S1" },
    ],
    salas: [{ id: "S1", nome: "Sala 210", area: 0.79, configEnsaios: CONTAGEM_GRAU_C }],
  });
  assert.equal(dados.criterio_rep_05, "352000");
  assert.equal(dados.criterio_rep_5, "2930");
  assert.equal(dados.criterio_op_5, "29300");
  assert.equal(dados.resultado_cont_rep, "Conforme");
  assert.equal(dados.resultado_cont_op, "Não conforme");
  assert.equal(dados.area_contagem, "0,79");
  assert.equal(dados.grau_contagem, "Grau C");
});

test("visualização da Pesagem usa fumaça e sentido padrão quando não configurados", () => {
  const dados = placeholdersDeResultados({ salas: [{ id: "S1" }] });
  assert.equal(dados.tipo_fumaca, "Glicerina");
  assert.equal(dados.sentido_fluxo, "Unidirecional");
});

test("contagem da Pesagem gera uma linha por sala e estado", () => {
  const dados = placeholdersDeResultados({
    pontosLeitura: [
      { ensaioTipo: "contagemParticulas", numeroPonto: 1, estado: "repouso", valor05um: "100", valor5um: "5", salaId: "S1" },
      { ensaioTipo: "contagemParticulas", numeroPonto: 1, estado: "repouso", valor05um: "200", valor5um: "6", salaId: "S2" },
    ],
    salas: [
      { id: "S1", nome: "Sala 1", maquina: "CABINE A", area: 0.79, configEnsaios: CONTAGEM_GRAU_C },
      { id: "S2", nome: "Sala 2", maquina: "CABINE B", area: 1.2, configEnsaios: CONTAGEM_GRAU_C },
    ],
  });
  assert.equal(dados.contagemLinhas.length, 4);
  assert.deepEqual(dados.contagemLinhas[0], {
    equipamento: "CABINE A", area: "0,79", classe: "Grau C (Repouso)", criterio05: "352000", criterio5: "2930", media05: "100", media5: "5",
  });
  assert.equal(dados.contagemLinhas[2].equipamento, "CABINE B");
  assert.equal(dados.contagemLinhas[2].media05, "200");
});

test("contagem da Pesagem mostra a segunda sala declarada mesmo sem medição", () => {
  const dados = placeholdersDeResultados({
    pontosLeitura: [
      { ensaioTipo: "contagemParticulas", numeroPonto: 1, estado: "repouso", valor05um: "100", valor5um: "5", salaId: "S1" },
    ],
    salas: [
      { id: "S1", nome: "Sala 1", maquina: "CABINE A", area: 0.79, grau: "C" },
      { id: "S2", nome: "Sala 2", maquina: "CABINE B", area: 1.2, grau: "C" },
    ],
  });
  assert.equal(dados.contagemLinhas.length, 4);
  assert.equal(dados.contagemLinhas[2].equipamento, "CABINE B");
  assert.equal(dados.contagemLinhas[2].media05, "-");
});

test("resultado geral de cada ensaio marca conforme ou não conforme", () => {
  const dados = placeholdersDeResultados({
    resultadosEnsaios: [
      { ensaioTipo: "velocidadeFluxo", conforme: true },
      { ensaioTipo: "integridadeFiltros", conforme: false },
    ],
  });
  assert.equal(dados.marca_conf_VELOCIDADE, "X");
  assert.equal(dados.marca_nconf_VELOCIDADE, "");
  assert.equal(dados.marca_conf_INTEGRIDADE, "");
  assert.equal(dados.marca_nconf_INTEGRIDADE, "X");
  assert.equal(dados.marca_conf_RUIDO, "");
});

test("luminosidade da Pesagem exige todos os pontos a 500 lux ou mais", () => {
  const pontos = [600, 550, 480].map((valor, i) => ({ ensaioTipo: "luminosidade", numeroPonto: i + 1, valor05um: String(valor) }));
  assert.equal(placeholdersDeResultados({ pontosLeitura: pontos }).luminosidadePontos[0].resultado, "Não conforme");
  assert.equal(placeholdersDeResultados({ pontosLeitura: pontos.slice(0, 2) }).luminosidadePontos[0].resultado, "Conforme");
});

test("ruído da Pesagem informa resultado por estado", () => {
  const repouso = [1, 2, 3, 4, 5].map((n) => ({ ensaioTipo: "nivelRuido", numeroPonto: n, estado: "repouso", valor05um: "80" }));
  const operacao = [1, 2, 3, 4, 5].map((n) => ({ ensaioTipo: "nivelRuido", numeroPonto: n, estado: "operacao", valor05um: n === 3 ? "90" : "80" }));
  const dados = placeholdersDeResultados({ pontosLeitura: [...repouso, ...operacao] });
  assert.equal(dados.ruidoPontos.length, 10);
  assert.equal(dados.ruidoPontos[0].resultado, "Conforme");
  assert.equal(dados.ruidoPontos[5].resultado, "Não conforme");
  assert.equal(dados.ruidoPontos[5].m_estado, "[[mescla:inicio]]Operação");
});

test("paralelismo da Pesagem lista cada ponto com L, X e ângulo", () => {
  const dados = placeholdersDeResultados({
    pontosLeitura: [{ ensaioTipo: "paralelismoFluxo", numeroPonto: 1, valor05um: "14.04" }],
    resultadosEnsaios: [{ ensaioTipo: "paralelismoFluxo", dados: { paralelismo: [{ numeroPonto: 1, distanciaL: "900", distanciaX: "225" }] } }],
  });
  assert.deepEqual(dados.paralelismoPontos, [{ numero: "1", L: "900", X: "225", angulo: "14,04", criterio: "\u2264 14 \u00ba", m_criterio: "\u2264 14 \u00ba" }]);
});

function renderizarComObservacoes(template, condicoes, resultadosEnsaios) {
  const zip = new PizZip(fs.readFileSync(path.join(__dirname, "templates", template)));
  normalizarTagsTemplate(zip);
  const doc = new Docxtemplater(zip, { paragraphLoop: true, linebreaks: true, nullGetter: () => "" });
  doc.render(aplicarObservacoesPorAnexo({ "NOME DO CLIENTE": "CLIENTE", ...condicoes }, resultadosEnsaios));
  return doc.getZip().file("word/document.xml").asText().replace(/<[^>]+>/g, "");
}

test("observações limitam a cinco linhas e quebram por palavra", () => {
  const linhas = linhasDeObservacao(["a", "b", "c", "d", "e", "f", "g"].join("\n"));
  assert.equal(linhas.length, 5);
  assert.equal(linhas[4], "e f g");
  const longa = linhasDeObservacao("palavra ".repeat(40));
  assert.equal(longa.every((linha) => linha.length <= 100), true);
  assert.deepEqual(linhasDeObservacao(""), ["", "", "", "", ""]);
});

for (const [template, condicoes] of [
  ["fluxo_laminar.docx", condicoesDeEnsaios],
  ["pesagem.docx", condicoesDePesagem],
]) {
  test(`${template} mostra em cada anexo só as observações do próprio ensaio`, () => {
    const texto = renderizarComObservacoes(
      template,
      condicoes({ ensaiosSelecionados: ["nivelRuido", "luminosidade"] }),
      [
        { ensaioTipo: "nivelRuido", observacoes: "OBS-RUIDO-UNICA" },
        { ensaioTipo: "luminosidade", observacoes: "OBS-LUM-UNICA" },
      ],
    );
    assert.equal(texto.split("OBS-RUIDO-UNICA").length - 1, 1);
    assert.equal(texto.split("OBS-LUM-UNICA").length - 1, 1);
    assert.doesNotMatch(texto, /SE HOUVER OBSERVA/);
    assert.doesNotMatch(texto, /Luminosidade \(dB\)/);
  });

  test(`${template} deixa revisão em branco sem nome do supervisor`, () => {
    const texto = renderizarComObservacoes(template, condicoes({ ensaiosSelecionados: [] }), []);
    assert.match(texto, /Revisado por:/);
    assert.doesNotMatch(texto, /SUPERVISOR|QUEM REVISOU/);
  });
}

test("código sequencial usa CNPJ + data e hora de criação no horário de Brasília", () => {
  // 2026-11-08T17:30:00Z = 14:30 em Brasília
  const id = `PRJ-${Date.UTC(2026, 10, 8, 17, 30, 12)}`;
  assert.equal(codigoSequencial({ id, cnpjEmpresa: "12.345.678/0001-99" }), "12345678000199-20261108-1430");
  assert.equal(
    codigoSequencial({ id: "outro", cnpjEmpresa: "12345678000199", dataCriacao: "2026-01-02T03:04:00Z" }),
    "12345678000199-20260102-0004",
  );
  assert.equal(codigoSequencial({ id: "PRJ-1" }), "PRJ-1");
});
