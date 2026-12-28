const fs = require("fs");
const path = require("path");
const test = require("node:test");
const assert = require("node:assert/strict");
const PizZip = require("pizzip");
const Docxtemplater = require("docxtemplater");
const {
  ARQUIVOS_DE_TEMPLATE,
  aplicarMesclagemVertical,
  aplicarObservacoesPorAnexo,
  codigoSequencial,
  acompanhanteDoHistorico,
  chaveMesDoCodigo,
  formatarCodigoRelatorio,
  condicoesDeEnsaios,
  condicoesDePesagem,
  condicoesDoModelo,
  templateIdParaProjeto,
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
  const zip = new PizZip(fs.readFileSync(path.join(__dirname, "templates", "cabine_de_pesagem.docx")));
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
  const { texto } = renderizarModeloCompleto("cabine_de_pesagem.docx", {
    ...valores,
    ...condicoesDePesagem({ ensaiosSelecionados: TODOS_OS_ENSAIOS }),
  });
  assert.equal(texto.split("HEPA-UNICO").length - 1, 4);
  assert.equal(texto.split("777").length - 1, 9); // 8 pontos + média
  assert.doesNotMatch(texto, /Repouso.{0,40}61/);
  assert.equal(texto.includes("[[mescla"), false);
  assert.doesNotMatch(texto, /\{[#/]?[a-zA-Z_]+\}/);
});

test("modelo Amostragem segue a Pesagem com ruído sem estado e limite superior de confiança na contagem", () => {
  const amostragem = {
    ...EQUIPAMENTO_FLUXO,
    nome: "CF 09",
    configEnsaios: {
      ...EQUIPAMENTO_FLUXO.configEnsaios,
      nivelRuido: { pontos: "5", estado: "unico" },
      contagemParticulas: { pontos: "1", estado: "ambos", classe_repouso: "Grau A", classe_operacao: "Grau A" },
    },
  };
  const serie = (ensaioTipo, quantidade, valor, extra = {}) =>
    Array.from({ length: quantidade }, (_, i) => ({ ensaioTipo, numeroPonto: i + 1, valor05um: valor, salaId: "S1", ...extra }));
  const pontosLeitura = [
    ...pontosDoEquipamento().filter((p) => !["nivelRuido", "contagemParticulas"].includes(p.ensaioTipo)),
    ...serie("nivelRuido", 5, "4711"),
    ...serie("contagemParticulas", 1, "34", { estado: "repouso", valor5um: "2" }),
    ...serie("contagemParticulas", 1, "75", { estado: "operacao", valor5um: "12" }),
  ];
  const dados = placeholdersDeResultados({ pontosLeitura, salas: [amostragem] });
  assert.deepEqual(dados.ruidoPontos.map((l) => l.ponto), ["1", "2", "3", "4", "5"]);
  const { texto } = renderizarModeloCompleto(ARQUIVOS_DE_TEMPLATE[templateIdParaProjeto("Cabine de Amostragem")], {
    ...dados,
    ...condicoesDoModelo("amostragem", { ensaiosSelecionados: TODOS_OS_ENSAIOS }),
  });
  assert.match(texto, /Qualificação de Performance da Cabine de Amostragem/);
  assert.match(texto, /ANEXO 6 - PARALELISMO DO FLUXO DE AR/);
  assert.match(texto, /ANEXO 8 - VISUALIZAÇÃO DO FLUXO DE AR/);
  assert.match(texto, /Valor do Limite Superior de Confiança/);
  assert.doesNotMatch(texto, /Média Encontrada/);
  assert.match(texto, /Grau A \(Repouso\)/);
  assert.match(texto, /Grau A \(Operação\)/);
  assert.doesNotMatch(texto, /PONTOS DE MEDIÇÕESEstado/);
  assert.equal(texto.split("4711").length - 1, 5); // uma linha por ponto, sem repetir por estado
  assert.doesNotMatch(texto, /Pesagem/);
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
  assert.deepEqual(dados.avaliacaoFiltros.map((linha) => [linha.filtro, linha.modelo, linha.ponto, linha.perda, linha.resultado]), [
    ["Absoluto", "H14", "1", "120", "Conforme"],
    ["Absoluto", "H14", "2", "600", "N\u00e3o conforme"],
  ]);
  // Especificação, modelo, dimensões e critério numa única célula mesclada.
  assert.deepEqual(dados.avaliacaoFiltros.map((linha) => linha.m_filtro), ["[[mescla:inicio]]Absoluto", "[[mescla:continua]]"]);
  assert.deepEqual(dados.avaliacaoFiltros.map((linha) => linha.m_modelo), ["[[mescla:inicio]]H14", "[[mescla:continua]]"]);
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
    filtro: "Absoluto H14", sala: "Sala 210", numero: "1", ponto: "1", dimensoes: "1250 x 730", concentracaoGerada: "-", criterio: "< 0,01%",
    valor: "0,005", resultado: "Conforme", m_filtro: "Absoluto H14", m_dimensoes: "1250 x 730", m_criterio: "< 0,01%",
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
    filtro: "Absoluto H14 (1250 x 730)",
    pontos: [
      { ponto: "1", valor: "0,46" },
      { ponto: "2", valor: "0,46" },
    ],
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
    "[[mescla:inicio]]Absoluto H14 (1250 x 730)", "[[mescla:continua]]",
    "[[mescla:inicio]]Absoluto H14 (1250 x 730)", "[[mescla:continua]]",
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

test("resultado geral marca Informativo quando o técnico não julga a conformidade", () => {
  const dados = placeholdersDeResultados({
    resultadosEnsaios: [
      { ensaioTipo: "nivelRuido", conforme: null, dados: { informativo: true } },
      { ensaioTipo: "luminosidade", conforme: null },
      { ensaioTipo: "visualizacaoFluxo", conforme: null, dados: { informativo: true } },
    ],
  });
  assert.deepEqual([dados.marca_conf_RUIDO, dados.marca_nconf_RUIDO, dados.marca_info_RUIDO], ["", "", "X"]);
  assert.equal(dados.marca_info_LUMINOSIDADE, "");
  assert.equal(dados.vis_resultado, "Informativo");
  for (const arquivo of Object.values(ARQUIVOS_DE_TEMPLATE)) {
    const zip = new PizZip(fs.readFileSync(path.join(__dirname, "templates", arquivo)));
    const documento = zip.file("word/document.xml").asText().replace(/<[^>]+>/g, "");
    const naoConformes = (documento.match(/\{marca_nconf_[A-Z_]+\}/g) || []).length;
    assert.equal((documento.match(/\(\s*\{marca_info_[A-Z_]+\}\s*\) Informativo/g) || []).length, naoConformes, arquivo);
  }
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
  ["cabine_de_pesagem.docx", condicoesDePesagem],
  ["cabine_de_amostragem.docx", condicoesDePesagem],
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
  assert.equal(codigoSequencial({ id, cnpjEmpresa: "12345678000199", codigoRelatorio: "CCR-DEZ26-007" }), "CCR-DEZ26-007");
});

test("código CCR usa o mês de Brasília e recomeça a numeração a cada mês", () => {
  // 01/12/2026 01:00 UTC ainda é 30/11 em Brasília.
  const virada = new Date(Date.UTC(2026, 11, 1, 1, 0));
  assert.equal(chaveMesDoCodigo(virada), "2026-11");
  assert.equal(formatarCodigoRelatorio(116, virada), "CCR-NOV26-116");
  const dezembro = new Date(Date.UTC(2026, 11, 1, 15, 0));
  assert.equal(chaveMesDoCodigo(dezembro), "2026-12");
  assert.equal(formatarCodigoRelatorio(1, dezembro), "CCR-DEZ26-001");
});

// ---------------------------------------------------------------- Capela, CSB e HVAC (modelos do cliente)
const serieDePontos = (ensaioTipo, quantidade, valor, extra = {}) =>
  Array.from({ length: quantidade }, (_, i) => ({ ensaioTipo, numeroPonto: i + 1, valor05um: valor, salaId: "S1", ...extra }));

test("tipos de projeto escolhem o modelo do cliente certo", () => {
  assert.equal(templateIdParaProjeto("Fluxo Laminar"), "fluxo_laminar");
  assert.equal(templateIdParaProjeto("Cabine de Pesagem"), "pesagem");
  assert.equal(templateIdParaProjeto("Pesagem"), "pesagem");
  assert.equal(templateIdParaProjeto("Cabine de Amostragem"), "amostragem");
  assert.equal(templateIdParaProjeto("Cabine de Segurança Biológica"), "csb");
  assert.equal(templateIdParaProjeto("Capela de Exaustão"), "capela");
  assert.equal(templateIdParaProjeto("HVAC"), "hvac");
  assert.equal(templateIdParaProjeto("Nitrogênio"), "nitrogenio");
  assert.equal(templateIdParaProjeto("Ar Comprimido"), "ar_comprimido");
  assert.equal(templateIdParaProjeto("Ar Climatizado"), "ar_climatizado");
  for (const id of ["fluxo_laminar", "pesagem", "amostragem", "csb", "capela", "hvac", "nitrogenio", "ar_comprimido", "ar_climatizado"]) {
    assert.equal(fs.existsSync(path.join(__dirname, "templates", ARQUIVOS_DE_TEMPLATE[id])), true, id);
  }
});

test("modelo da Capela mede a velocidade por abertura do visor, com critério e vazão de cada uma", () => {
  const capela = {
    id: "S1",
    nome: "CAP 01",
    configEnsaios: {
      velocidadeFluxo: {
        pontos: "5",
        aberturas: [
          { abertura: "30", area: "0,30", minimo: "0,50", maximo: "0,70" },
          { abertura: "15", area: "0,15", minimo: "0,70" },
        ],
      },
      nivelRuido: { pontos: "5", estado: "repouso" },
    },
  };
  const pontosLeitura = [
    ...serieDePontos("velocidadeFluxo", 5, "0.68"),
    ...serieDePontos("velocidadeFluxo", 5, "0.94").map((p, i) => ({ ...p, numeroPonto: i + 6 })),
    ...serieDePontos("nivelRuido", 5, "65", { estado: "repouso" }),
    ...serieDePontos("luminosidade", 5, "563"),
  ];
  const dados = placeholdersDeResultados({ pontosLeitura, salas: [capela] });
  assert.deepEqual(dados.aberturasVelocidade.map((l) => [l.abertura, l.media, l.criterio, l.vazao, l.resultado]), [
    ["30", "0,68", "0,50 a 0,70 m/s", "734", "Conforme"],
    ["15", "0,94", "> 0,70 m/s", "508", "Conforme"],
  ]);
  assert.equal(dados.aberturaPontos.length, 10);
  const { texto } = renderizarModeloCompleto("capela_de_exausto.docx", {
    ...dados,
    ...condicoesDoModelo("capela", { ensaiosSelecionados: ["velocidadeFluxo", "nivelRuido", "luminosidade", "visualizacaoFluxo"] }),
    "NUMERO OU TAG DO EQUIPAMENTO": "CAP 01",
  });
  assert.match(texto, /ANEXO 1 – VELOCIDADE/);
  assert.match(texto, /ANEXO 4 – VISUALIZAÇÃO/);
  assert.match(texto, /Anexo 5 – Verificação/);
  assert.match(texto, /30%: 0,50 a 0,70 m\/s; 15%: (&gt;|>) 0,70 m\/s/);
  assert.equal(/Vet &amp; Cia|Rene Mattiolli/.test(texto), false);
  assert.doesNotMatch(texto, /\{[#/]?[a-zA-Z_]+\}/);
});

test("Capela também traz vazão (trocas pela sala da elaboração) e diferencial de pressão entre ambientes", () => {
  const capela = {
    id: "S1",
    nome: "CAP 01",
    volume: 0,
    configEnsaios: {
      vazaoInsuflacao: { pontos: "2", criterio: "20", local: "Laboratório", volumeSala: "100" },
      pressao: { ambientes: [{ maior: "Laboratório", menor: "Corredor", minimo: "5", maximo: "" }] },
    },
  };
  const pontosLeitura = [
    ...serieDePontos("vazaoInsuflacao", 2, "1500"),
    ...serieDePontos("pressao", 1, "8"),
  ];
  const dados = placeholdersDeResultados({ pontosLeitura, salas: [capela] });
  // A primeira linha de cada sala abre a mesclagem vertical das colunas da sala.
  const semMescla = (valor) => String(valor).replace("[[mescla:inicio]]", "");
  const primeira = dados.vazaoDifusores[0];
  assert.deepEqual(["m_sala", "vazao", "m_volume", "m_criterio", "m_trocas", "m_resultado"].map((c) => semMescla(primeira[c])),
    ["Laboratório", "1500", "100", "≥ 20", "30", "Conforme"]);
  assert.deepEqual(dados.pressaoPares.map((l) => [l.maior, l.menor, l.criterio, l.valor, l.resultado]), [
    ["Laboratório", "Corredor", "> 5", "8", "Conforme"],
  ]);
  assert.deepEqual(dados.visualizacaoPares, []);
  const { texto } = renderizarModeloCompleto("capela_de_exausto.docx", {
    ...dados,
    ...condicoesDoModelo("capela", {
      ensaiosSelecionados: ["velocidadeFluxo", "vazaoInsuflacao", "nivelRuido", "luminosidade", "pressao", "visualizacaoFluxo"],
    }),
  });
  assert.match(texto, /ANEXO 2 – VAZÃO DE INSUFLAÇÃO/);
  assert.match(texto, /ANEXO 5 – DIFERENCIAL DE PRESSÃO/);
  assert.match(texto, /ANEXO 6 – VISUALIZAÇÃO/);
  assert.match(texto, /Corredor/);
  assert.doesNotMatch(texto, /\{[#/]?[a-zA-Z_]+\}/);
});

test("ruído da Capela sem estado gera uma linha por ponto, sem repetir por repouso/operação", () => {
  const capela = { id: "S1", nome: "CAP 01", configEnsaios: { nivelRuido: { pontos: "5", estado: "unico" } } };
  const pontosLeitura = serieDePontos("nivelRuido", 5, "65", { estado: "repouso" });
  const dados = placeholdersDeResultados({ pontosLeitura, salas: [capela] });
  assert.equal(dados.ruidoPontos.length, 5);
  assert.ok(dados.ruidoPontos.every((linha) => linha.estado === "-"));
});

test("modelo da Capela some com os anexos dos ensaios não selecionados e renumera", () => {
  const { texto } = renderizarModeloCompleto("capela_de_exausto.docx", {
    ...placeholdersDeResultados(),
    ...condicoesDoModelo("capela", { ensaiosSelecionados: ["luminosidade"] }),
  });
  assert.match(texto, /ANEXO 1 – VERIFICAÇÃO DA INTENSIDADE LUMINOSA/);
  assert.match(texto, /Anexo 2 – Verificação da Calibração/);
  assert.doesNotMatch(texto, /NÍVEL DE RUÍDO/);
});

test("modelo da CSB traz indução de contaminação e contagem só no estado escolhido", () => {
  const csb = {
    id: "S1",
    nome: "CSB 002",
    filtros: [],
    configEnsaios: {
      avaliacaoFiltragem: { pontos: "1", nomeFiltro: "HEPA H13", dimensoesFiltro: "610 x 610 x 78" },
      velocidadeFluxo: { pontos: "10", nomeFiltro: "HEPA H13", dimensoesFiltro: "610 x 610 x 78" },
      integridadeFiltros: { pontos: "1", nomeFiltro: "HEPA H13", dimensoesFiltro: "610 x 610 x 78" },
      nivelRuido: { pontos: "5", estado: "operacao" },
      contagemParticulas: { pontos: "1", estado: "operacao", classe_operacao: "Grau A" },
    },
  };
  const pontosLeitura = [
    ...serieDePontos("avaliacaoFiltragem", 1, "286"),
    ...serieDePontos("velocidadeFluxo", 10, "0.43"),
    ...serieDePontos("integridadeFiltros", 1, "0.004"),
    ...serieDePontos("nivelRuido", 5, "76", { estado: "operacao" }),
    ...serieDePontos("luminosidade", 5, "719"),
    ...serieDePontos("contagemParticulas", 1, "159", { estado: "operacao", valor5um: "10" }),
    { ensaioTipo: "inducaoContaminacao", numeroPonto: 1, valor05um: "0.005", valor5um: "12", salaId: "S1" },
  ];
  const dados = placeholdersDeResultados({ pontosLeitura, salas: [csb] });
  assert.equal(dados.inducao_penetracao, "0,005%");
  assert.equal(dados.inducao_concentracao, "12");
  const ensaios = ["avaliacaoFiltragem", "velocidadeFluxo", "integridadeFiltros", "nivelRuido", "luminosidade",
    "contagemParticulas", "visualizacaoFluxo", "inducaoContaminacao"];
  const { texto } = renderizarModeloCompleto("cabine_de_seguranca_biologica.docx", {
    ...dados,
    ...condicoesDoModelo("csb", { ensaiosSelecionados: ensaios }),
  });
  assert.match(texto, /ANEXO 8 – INDUÇÃO DE CONTAMINAÇÃO/);
  assert.match(texto, /12 μg\/l/);
  assert.match(texto, /Contagem de Partículas Não Viáveis “Em operação”/);
  assert.doesNotMatch(texto, /“Em repouso”/);
  assert.equal(texto.split("HEPA H13").length - 1, 4);
  assert.equal(/Pesagem|ANOVIS|Fluxo Laminar HORIZONTAL/.test(texto), false);
  assert.doesNotMatch(texto, /\{[#/]?[a-zA-Z_]+\}/);
});

test("modelo do HVAC lista vazão por difusor, pares de pressão, temperatura e umidade e recuperação", () => {
  const salas = [
    {
      id: "S1", nome: "Corredor", area: 22.8, volume: 61.56, grau: "D",
      filtros: [{ tipo: "h14", quantidade: 2, dimensoes: "800 x 395 x 290" }],
      configEnsaios: {
        vazaoInsuflacao: { criterio: "12" },
        pressao: { pares: [{ menor: "Compressão", minimo: "20", maximo: "30" }, { menor: "Externo", minimo: "10" }] },
        contagemParticulas: { pontos: "1", estado: "repouso", classe_repouso: "Grau D" },
      },
    },
    { id: "S2", nome: "Sala de pesagem", area: 6.9, volume: 18.63, grau: "D", filtros: [], configEnsaios: {} },
  ];
  const pontosLeitura = [
    ...serieDePontos("vazaoInsuflacao", 3, "300"),
    { ensaioTipo: "vazaoInsuflacao", numeroPonto: 1, valor05um: "365", salaId: "S2" },
    ...serieDePontos("perdaCargaFiltros", 2, "258"),
    ...serieDePontos("pressao", 2, "26"),
    { ensaioTipo: "visualizacaoFluxo", numeroPonto: 1, valor05um: "Conforme", salaId: "S1" },
    ...serieDePontos("temperaturaUmidade", 2, "18.2", { valor5um: "69.1" }),
    ...serieDePontos("contagemParticulas", 1, "282990", { estado: "repouso", valor5um: "5516" }),
    { ensaioTipo: "recuperacaoParticulas", numeroPonto: 1, valor05um: "209854", salaId: "S1" },
    { ensaioTipo: "recuperacaoParticulas", numeroPonto: 2, valor05um: "42296736", salaId: "S1" },
    { ensaioTipo: "recuperacaoParticulas", numeroPonto: 3, valor05um: "193523", salaId: "S1" },
  ];
  const resultadosEnsaios = [{ ensaioTipo: "recuperacaoParticulas", salaId: "S1", dados: { tempoRecuperacao: "5" } }];
  const dados = placeholdersDeResultados({ pontosLeitura, resultadosEnsaios, salas });
  assert.deepEqual(dados.vazaoDifusores.map((l) => [l.difusor, l.vazao]), [["1", "300"], ["2", "300"], ["3", "300"], ["1", "365"]]);
  assert.equal(dados.vazaoDifusores[0].m_trocas, "[[mescla:inicio]]15");
  assert.deepEqual(dados.pressaoPares.map((l) => [l.maior, l.menor, l.criterio, l.resultado]), [
    ["Corredor", "Compressão", "20 a 30", "Conforme"],
    ["Corredor", "Externo", "> 10", "Conforme"],
  ]);
  assert.equal(dados.temperaturaUmidadeLinhas.length, 4);
  assert.deepEqual(dados.recuperacaoSalas.map((l) => [l.sala, l.classe, l.tempo, l.resultado]), [["Corredor", "Grau D", "5", "Conforme"]]);
  const ensaios = ["vazaoInsuflacao", "perdaCargaFiltros", "integridadeFiltros", "pressao", "visualizacaoFluxo",
    "temperaturaUmidade", "contagemParticulas", "recuperacaoParticulas"];
  const { texto } = renderizarModeloCompleto("salas_limpas_areas_produtivas.docx", {
    ...dados,
    ...condicoesDoModelo("hvac", { ensaiosSelecionados: ensaios }),
    SISTEMA: "HVAC 3",
  });
  for (const esperado of ["TESTE 1 - VAZÃO", "TESTE 8 - ENSAIO DE RECUPERAÇÃO", "Anexo 9 – Verificação", "Compressão",
    "Temperatura (°C)", "Umidade (%UR)", "Grau D (Repouso)", "HVAC 3", "2930"]) {
    assert.equal(texto.includes(esperado), true, esperado);
  }
  assert.equal(/JARRELL|Rene Mattiolli|Willian/.test(texto), false);
  assert.doesNotMatch(texto, /\{[#/]?[a-zA-Z_]+\}/);
  // Textos padrão da cliente (13/12/2026) e critério de temperatura/umidade da elaboração.
  for (const esperado of [
    "Os valores de temperatura devem estar entre 15-30ºC e umidade &lt;80%UR.", // texto ainda em XML
    "perda de carga dentro da sua especificação",
    "(P.A.O)(D.O.P) encontrado a jusante do filtro",
  ]) {
    assert.equal(texto.includes(esperado), true, esperado);
  }
});

test("critério de temperatura e umidade do texto do HVAC segue a elaboração de cada cliente", () => {
  const sala = (id, cfg) => ({ id, nome: id, grau: "D", filtros: [], configEnsaios: { temperaturaUmidade: cfg } });
  const ponto = (salaId) => ({ ensaioTipo: "temperaturaUmidade", numeroPonto: 1, valor05um: "20", valor5um: "50", salaId });
  const mesmaFaixa = placeholdersDeResultados({
    pontosLeitura: [ponto("A"), ponto("B")],
    salas: [sala("A", { temperaturaMin: "18", temperaturaMax: "25.5", umidadeMax: "65" }),
      sala("B", { temperaturaMin: "18", temperaturaMax: "25.5", umidadeMax: "65" })],
  });
  assert.equal(mesmaFaixa.criterio_temperatura_umidade,
    "Os valores de temperatura devem estar entre 18-25,5ºC e umidade <65%UR.");
  const faixasDiferentes = placeholdersDeResultados({
    pontosLeitura: [ponto("A"), ponto("B")],
    salas: [sala("A", { temperaturaMax: "25" }), sala("B", {})],
  });
  assert.match(faixasDiferentes.criterio_temperatura_umidade, /especificação de cada sala/);
});

// Equipamento dos modelos por análise: pontos de amostragem da elaboração e parâmetros por ensaio.
const SISTEMA_DE_ANALISE = (pontosAmostragem, configEnsaios = {}) => ({
  id: "S1", nome: "Sistema", configEnsaios: { equipamento: { pontosAmostragem }, ...configEnsaios },
});

test("modelo do Nitrogênio lista cada ponto × parâmetro com o nº da amostra mesclado e resultado informativo", () => {
  const salas = [SISTEMA_DE_ANALISE([{ ponto: "PTN-356", amostra: "20051138" }, { ponto: "Tanque-0226", amostra: "20051152" }])];
  const pontosLeitura = [
    ...serieDePontos("particulasViaveis", 4, "<1"),
    ...["17.192", "<0,58", "116,554", "99,99", "Inodoro", "Incolor"].map((valor, i) => ({
      ensaioTipo: "gasesNitrogenio", numeroPonto: i + 1, valor05um: valor, salaId: "S1",
    })),
  ];
  const resultadosEnsaios = [
    { ensaioTipo: "particulasViaveis", conforme: null, dados: { informativo: true }, dataHora: "2026-09-25T12:00:00Z" },
    { ensaioTipo: "gasesNitrogenio", conforme: null, dados: { informativo: true }, dataHora: "2026-09-26T12:00:00Z" },
  ];
  const dados = placeholdersDeResultados({ pontosLeitura, resultadosEnsaios, salas });
  assert.equal(dados.linhas_VIAVEIS.length, 4);
  assert.deepEqual(dados.linhas_GASES.slice(0, 2).map((l) => [l.m_ponto, l.m_amostra, l.parametro, l.criterio, l.resultado, l.conformidade]), [
    ["[[mescla:inicio]]PTN-356", "[[mescla:inicio]]20051138", "Oxigênio", "Informativo", "17,192", "Informativo"],
    ["[[mescla:continua]]", "[[mescla:continua]]", "Monóxido de Carbono", "Informativo", "<0,58", "Informativo"],
  ]);
  // O segundo ponto ainda não tem os gases: as linhas saem com "-".
  assert.equal(dados.linhas_GASES[6].resultado, "-");
  assert.deepEqual(dados.pontosAmostragem.map((p) => [p.ponto, p.amostra, p.data]), [
    ["PTN-356", "20051138", "25/09/2026"], ["Tanque-0226", "20051152", "25/09/2026"],
  ]);
  const { texto, mescladas } = renderizarModeloCompleto("nitrogenio.docx", {
    ...dados,
    ...condicoesDoModelo("nitrogenio", { ensaiosSelecionados: ["particulasViaveis", "gasesNitrogenio"] }),
  });
  assert.ok(mescladas > 0);
  for (const esperado of ["ANEXO 1 – CONTAGEM DE PARTÍCULAS VIÁVEIS", "ANEXO 2 – OXIGÊNIO", "Anexo 3 – Verificação",
    "Tanque-0226", "20051152", "Inodoro", "Bactérias: Informativo", "Farmacopeia Brasileira"]) {
    assert.equal(texto.includes(esperado), true, esperado);
  }
  assert.equal(/Capela|Exaustão|luminos/i.test(texto), false);
  assert.doesNotMatch(texto, /\{[#/]?[a-zA-Z_]+\}/);
});

test("Ar Climatizado calcula a Relação I/E com o ponto externo e avalia cada amostra na conclusão", () => {
  const salas = [SISTEMA_DE_ANALISE([
    { ponto: "Início BAG Room", amostra: "16305-1" },
    { ponto: "Sala de Operações", amostra: "16305-12" },
    { ponto: "Frente Portaria", amostra: "16306-17", externo: true },
  ])];
  const valores = (tipo, lista) => lista.map((valor, i) => ({ ensaioTipo: tipo, numeroPonto: i + 1, valor05um: valor, salaId: "S1" }));
  // Microbiologia: fungos, bactérias e patogênicos por ponto interno; no externo, só fungos.
  const pontosLeitura = [
    ...valores("microbiologiaAr", ["18", "9", "Ausente", "33", "7", "Ausente", "32"]),
    ...valores("parametrosFisicosAr", ["24,8", "63,5", "0,09", "22,8", "65,9", "0,10"]),
  ];
  const dados = placeholdersDeResultados({ pontosLeitura, salas });
  const ie = dados.linhas_MICROBIOLOGIA.filter((linha) => linha.parametro.startsWith("Relação"));
  assert.deepEqual(ie.map((linha) => [linha.resultado, linha.criterio, linha.conformidade]), [
    ["0,56", "< 1,5", "Conforme"], ["1,03", "< 1,5", "Conforme"],
  ]);
  const externo = dados.linhas_MICROBIOLOGIA.filter((linha) => linha.grupo === 2);
  assert.deepEqual(externo.map((linha) => [linha.parametro, linha.criterio, linha.conformidade]), [["Fungos", "N/A", "Informativo"]]);
  assert.equal(dados.linhas_CONFORTO[4].conformidade, "Não conforme");
  assert.deepEqual(dados.conclusaoPontos.map((p) => [p.amostra, p.avaliacao]), [
    ["16305-1", "Aprovado"], ["16305-12", "Reprovado"], ["16306-17", "Informativo"],
  ]);
  const { texto } = renderizarModeloCompleto("ar_climatizado.docx", {
    ...dados,
    ...condicoesDoModelo("ar_climatizado", { ensaiosSelecionados: ["microbiologiaAr", "parametrosFisicosAr"] }),
  });
  assert.match(texto, /ANEXO 2 – DETERMINAÇÃO DA TEMPERATURA/);
  assert.match(texto, /Anexo 3 – Verificação/);
  assert.doesNotMatch(texto, /DIÓXIDO DE CARBONO|PM10 E PM2,5/);
  assert.match(texto, /Externo \(referência\)/);
  assert.match(texto, /16305-12Sala de OperaçõesReprovado/);
  assert.doesNotMatch(texto, /\{[#/]?[a-zA-Z_]+\}/);
});

test("ponto externo com fungos acima de 750 não reprova e a I/E é cortada em duas casas", () => {
  const salas = [SISTEMA_DE_ANALISE([{ ponto: "Sala", amostra: "1" }, { ponto: "Portaria", amostra: "2", externo: true }])];
  const linhasPara = (fungos, externo) => placeholdersDeResultados({ salas, pontosLeitura: [
    ...[fungos, "9", "Ausente", externo].map((valor, i) => ({ ensaioTipo: "microbiologiaAr", numeroPonto: i + 1, valor05um: valor, salaId: "S1" })),
    ...["500", "482"].map((valor, i) => ({ ensaioTipo: "dioxidoCarbono", numeroPonto: i + 1, valor05um: valor, salaId: "S1" })),
  ] });
  const alto = linhasPara("18", "900");
  assert.deepEqual(alto.conclusaoPontos.map((p) => p.avaliacao), ["Aprovado", "Aprovado"]);
  const relacao = (dados) => dados.linhas_MICROBIOLOGIA.filter((l) => l.parametro.startsWith("Relação")).map((l) => [l.resultado, l.conformidade])[0];
  assert.deepEqual(relacao(linhasPara("14", "32")), ["0,43", "Conforme"]);
  assert.deepEqual(relacao(linhasPara("748", "500")), ["1,49", "Conforme"]);
  assert.deepEqual(relacao(linhasPara("750", "500")), ["1,50", "Não conforme"]);
});

test("conclusão do Nitrogênio tem a opção Informativo", () => {
  const { texto } = renderizarModeloCompleto("nitrogenio.docx", {
    ...placeholdersDeResultados({}), ...condicoesDoModelo("nitrogenio", {}), SUPERVISORS: "", SUPERVISORN: "", SUPERVISORI: "X",
  });
  assert.equal((texto.match(/\(\s*X\s*\) Informativo/g) || []).length, 3);
});

test("parâmetros e critérios escolhidos na elaboração mudam as linhas e a conformidade do Ar Comprimido", () => {
  const salas = [SISTEMA_DE_ANALISE([{ ponto: "ARF-ARA-002", amostra: "20053278" }], {
    teorOleo: { parametros: [{ chave: "oleo", maximo: "0,01" }] },
    contaminantesGasosos: { parametros: [{ chave: "oxigenio" }, { chave: "dioxidoCarbono", informativo: true }] },
  })];
  const pontosLeitura = [
    { ensaioTipo: "teorOleo", numeroPonto: 1, valor05um: "0,02", salaId: "S1" },
    { ensaioTipo: "contaminantesGasosos", numeroPonto: 1, valor05um: "20,749", salaId: "S1" },
    { ensaioTipo: "contaminantesGasosos", numeroPonto: 2, valor05um: "92,204", salaId: "S1" },
  ];
  const dados = placeholdersDeResultados({ pontosLeitura, salas });
  assert.deepEqual(dados.linhas_OLEO.map((l) => [l.criterio, l.conformidade]), [["≤ 0,01 mg/m³", "Não conforme"]]);
  assert.deepEqual(dados.linhas_CONTAMINANTES.map((l) => [l.parametro, l.criterio, l.conformidade]), [
    ["Oxigênio", "19,5 a 23,5 %", "Conforme"], ["Dióxido de Carbono", "Informativo", "Informativo"],
  ]);
  assert.equal(dados.criterios_CONTAMINANTES, "Oxigênio: 19,5 a 23,5 %\nDióxido de Carbono: Informativo");
  const { texto } = renderizarModeloCompleto("ar_comprimido.docx", {
    ...dados,
    ...condicoesDoModelo("ar_comprimido", { ensaiosSelecionados: ["teorOleo", "contaminantesGasosos"] }),
  });
  assert.match(texto, /ISO 8573-2:2018/);
  assert.doesNotMatch(texto, /Hidrocarbonetos/);
  assert.doesNotMatch(texto, /\{[#/]?[a-zA-Z_]+\}/);
});

// Equipamento com os filtros cadastrados na elaboração (ex.: FUV 03 com dois filtros de tamanhos diferentes).
const FLUXO_COM_FILTROS = (tipoFluxo, velocidade = {}) => ({
  id: "S1",
  nome: "FUV 03",
  filtros: [
    { tipo: "H14", quantidade: 1, dimensoes: "1220 x 610 x 78" },
    { tipo: "H14", quantidade: 1, dimensoes: "610 x 305 x 78" },
  ],
  configEnsaios: {
    equipamento: { tipoFluxo },
    velocidadeFluxo: { pontos: "3", ...velocidade },
    contagemParticulas: { pontos: "1", estado: "repouso", classe_repouso: "Grau A" },
  },
});

function pontosComDoisFiltros(velocidadeFiltro2 = "0.43") {
  return [
    ...serieDePontos("avaliacaoFiltragem", 2, "248"),
    ...serieDePontos("velocidadeFluxo", 3, "0.42"),
    ...serieDePontos("velocidadeFluxo", 3, velocidadeFiltro2).map((ponto, i) => ({ ...ponto, numeroPonto: i + 4 })),
    ...serieDePontos("integridadeFiltros", 2, "0.004"),
    ...serieDePontos("contagemParticulas", 1, "51", { estado: "repouso", valor5um: "3" }),
    { ensaioTipo: "inducaoContaminacao", numeroPonto: 1, valor05um: "0.005", valor5um: "14", salaId: "S1" },
  ];
}

const ENSAIOS_FUV = [...TODOS_OS_ENSAIOS, "inducaoContaminacao"];

test("Fluxo Laminar vertical com dois filtros, indução e tabela de revisão", () => {
  const dados = placeholdersDeResultados({ pontosLeitura: pontosComDoisFiltros(), salas: [FLUXO_COM_FILTROS("vertical")] });
  assert.deepEqual(dados.velocidadeFiltros.map((filtro) => [filtro.filtro, filtro.pontos.length, filtro.vazao]), [
    ["Absoluto H14 (1220 x 610 x 78)", 3, "1.125,2"],
    ["Absoluto H14 (610 x 305 x 78)", 3, "288"],
  ]);
  assert.deepEqual(dados.avaliacaoFiltros.map((linha) => [linha.filtro, linha.modelo, linha.dimensoes, linha.ponto]), [
    ["Absoluto", "H14", "1220 x 610 x 78", "1"],
    ["Absoluto", "H14", "610 x 305 x 78", "1"],
  ]);
  const { texto } = renderizarModeloCompleto("fluxo_laminar.docx", {
    ...dados,
    ...condicoesDoModelo("fluxo_laminar", { ensaiosSelecionados: ENSAIOS_FUV }),
    revisoes: [{ versao: "000", natureza: "Qualificação periódica", data: "28/08/2026" }],
  });
  assert.match(texto, /ANEXO 9 – INDUÇÃO DE CONTAMINAÇÃO/);
  assert.match(texto, /Anexo 10 – Verificação da Calibração/);
  assert.match(texto, /14 μg\/l/);
  assert.match(texto, /0,005%/);
  assert.match(texto, /Indução de Contaminação/);
  assert.match(texto, /000Qualificação periódica28\/08\/2026/);
  assert.match(texto, /EspecificaçõesModelo/);
  assert.match(texto, /é de 0,36 a 0,54 m\/s/);
  assert.match(texto, /menor ou igual a 15%/);
  assert.match(texto, /predominantemente vertical/);
  assert.match(texto, /Fluxo Laminar Unidirecional Vertical/);
  assert.match(texto, /2 - Não houve escape de ar/);
  assert.doesNotMatch(texto, /Dinâmica do fluxo de ar/);
  assert.doesNotMatch(texto, /\{[#/]?[a-zA-Z_]+\}/);
});

test("Fluxo Laminar horizontal usa a visualização própria e omite indução não selecionada", () => {
  const dados = placeholdersDeResultados({ pontosLeitura: pontosComDoisFiltros(), salas: [FLUXO_COM_FILTROS("horizontal")] });
  const ensaios = TODOS_OS_ENSAIOS.filter((tipo) => tipo !== "paralelismoFluxo");
  const { texto } = renderizarModeloCompleto("fluxo_laminar.docx", {
    ...dados,
    ...condicoesDoModelo("fluxo_laminar", { ensaiosSelecionados: ensaios }),
  });
  assert.match(texto, /Dinâmica do fluxo de ar/);
  assert.doesNotMatch(texto, /2 - Não houve escape de ar/);
  assert.doesNotMatch(texto, /Tipo de Fumaça/);
  assert.match(texto, /predominantemente horizontal/);
  assert.match(texto, /Fluxo Laminar Horizontal/);
  assert.doesNotMatch(texto, /INDUÇÃO DE CONTAMINAÇÃO|Indução de Contaminação/);
  assert.doesNotMatch(texto, /PARALELISMO DO FLUXO/);
  assert.match(texto, /Anexo 8 – Verificação da Calibração/);
  assert.doesNotMatch(texto, /\{[#/]?[a-zA-Z_]+\}/);
});

test("critério de velocidade definido pelo elaborador muda o texto e a conformidade", () => {
  const salas = [FLUXO_COM_FILTROS("vertical", { velocidadeMin: "0,40", velocidadeMax: "0,50", desvioMax: "10" })];
  const dados = placeholdersDeResultados({ pontosLeitura: pontosComDoisFiltros("0.38"), salas });
  assert.equal(dados.criterio_velocidade, "0,40 a 0,50");
  assert.equal(dados.criterio_dpr, "10");
  assert.deepEqual(dados.velocidadeFiltros.map((filtro) => [filtro.criterio, filtro.criterioDesvio, filtro.resultado]), [
    ["0,40 a 0,50", "\u2264 10%", "Conforme"],
    ["0,40 a 0,50", "\u2264 10%", "N\u00e3o conforme"],
  ]);
  assert.equal(dados.velocidadePontos[0].criterio, "M\u00e9dia: 0,40 a 0,50 m/s\nDPR \u2264 10%");
  // Só o máximo: o mínimo apagado na elaboração deixa o critério aberto por baixo.
  const soMaximo = placeholdersDeResultados({
    pontosLeitura: pontosComDoisFiltros("0.38"),
    salas: [FLUXO_COM_FILTROS("vertical", { velocidadeMin: "", velocidadeMax: "0,54" })],
  });
  assert.equal(soMaximo.criterio_velocidade, "\u2264 0,54");
  assert.equal(soMaximo.velocidadeFiltros[1].resultado, "Conforme");
});

test("acompanhado por mostra quem acompanhou pelo cliente, com a data da execução", () => {
  assert.equal(acompanhanteDoHistorico([
    { campo: "acompanhante", valorNovo: "Ana" },
    { campo: "status", valorNovo: "em_revisao" },
    { campo: "acompanhante", valorNovo: " Bruno Lima " },
  ]), "Bruno Lima");
  assert.equal(acompanhanteDoHistorico([]), "");
  for (const arquivo of Object.values(ARQUIVOS_DE_TEMPLATE)) {
    const texto = new PizZip(fs.readFileSync(path.join(__dirname, "templates", arquivo)))
      .file("word/document.xml").asText().replace(/<[^>]+>/g, "");
    assert.doesNotMatch(texto, /Acompanhado por: \{ELABORADOR\}/, arquivo);
    assert.match(texto, /Acompanhado por: \{ACOMPANHANTE\}Data: \{DATA EXECUCAO [A-Z_]+\}/, arquivo);
  }
});

test("tabelas de calibração e de assinaturas não têm linhas vazias nem assinatura preenchida", () => {
  for (const arquivo of Object.values(ARQUIVOS_DE_TEMPLATE)) {
    const xml = new PizZip(fs.readFileSync(path.join(__dirname, "templates", arquivo))).file("word/document.xml").asText();
    for (const laco of ["{#instrumentosUtilizados}", "{#participantes}"]) {
      const inicio = xml.indexOf(laco);
      const tabela = xml.slice(xml.lastIndexOf("<w:tbl>", inicio), xml.indexOf("</w:tbl>", inicio));
      const linhas = tabela.match(/<w:tr[ >][\s\S]*?<\/w:tr>/g) || [];
      const depoisDoLaco = linhas.slice(linhas.findIndex((linha) => linha.includes(laco)) + 1);
      assert.equal(depoisDoLaco.filter((linha) => !linha.replace(/<[^>]+>/g, "").trim()).length, 0, `${arquivo} ${laco}`);
    }
    assert.doesNotMatch(xml.replace(/<[^>]+>/g, ""), /Assinatura:\s*\{ELABORADOR\}/, arquivo);
  }
});

// Cada anexo começa em página nova (pedido da cliente: um teste por página).
test("todos os modelos iniciam cada anexo em página nova", () => {
  const quebra = (xml) => /pageBreakBefore|w:type="page"|<w:sectPr/.test(xml);
  for (const arquivo of Object.values(ARQUIVOS_DE_TEMPLATE)) {
    const xml = new PizZip(fs.readFileSync(path.join(__dirname, "templates", arquivo))).file("word/document.xml").asText();
    const corpo = xml.slice(xml.indexOf("<w:body>"));
    const itens = corpo.match(/<w:p[ >][\s\S]*?<\/w:p>|<w:tbl>[\s\S]*?<\/w:tbl>/g) || [];
    let anexos = 0;
    itens.forEach((item, indice) => {
      const texto = item.replace(/<[^>]+>/g, "");
      if (!/^\s*(anexo|teste)\s*\{anexo_[a-zA-Z]+\}/i.test(texto)) return;
      anexos += 1;
      const anteriores = itens.slice(Math.max(0, indice - 3), indice).join("");
      assert.ok(quebra(item) || quebra(anteriores), `${arquivo}: ${texto.slice(0, 40)}`);
    });
    // Nitrogênio e Ar Comprimido têm 2 ensaios + calibração, assinaturas e conclusão.
    assert.ok(anexos >= 5, arquivo);
  }
});

// Padrão comum dos modelos do cliente (Fase 8): termo "Relatório", revisão dinâmica, cliente no rodapé
// e resultado/técnico/data próprios de cada anexo.
test("todos os modelos seguem o mesmo padrão de documento", () => {
  for (const arquivo of Object.values(ARQUIVOS_DE_TEMPLATE)) {
    const zip = new PizZip(fs.readFileSync(path.join(__dirname, "templates", arquivo)));
    const partes = Object.keys(zip.files).filter((nome) => /^word\/(document|header\d+|footer\d+)\.xml$/.test(nome));
    const texto = (nome) => zip.file(nome).asText().replace(/<[^>]+>/g, "");
    for (const nome of partes) assert.doesNotMatch(texto(nome), /protocolo/i, `${arquivo} ${nome}`);
    const documento = texto("word/document.xml");
    assert.match(documento, /\{#revisoes\}\{versao\}/, arquivo);
    assert.match(documento, /\(\s*\{SUPERVISORS\}\s*\) Sim/, arquivo);
    assert.doesNotMatch(documento, /\{CONFORME\}|\{NOME DO TECNICO\}|\{DATA DO TESTE \}\s*Acompanhado/, arquivo);
    assert.doesNotMatch(documento, /Certificado (está )?em anexo a este (Documento|protocolo)/, arquivo);
    const rodapes = partes.filter((nome) => nome.includes("footer")).map(texto).filter((t) => /Página/.test(t));
    assert.ok(rodapes.length > 0 && rodapes.every((t) => t.includes("{NOME DO CLIENTE}")), arquivo);
    const cabecalhos = partes.filter((nome) => nome.includes("header")).map(texto).join(" ");
    assert.doesNotMatch(cabecalhos, /\{NOME DA MAQUI\}/, arquivo);
  }
});

test("anexos do Fluxo Laminar marcam o resultado e a data do próprio ensaio", () => {
  const dados = placeholdersDeResultados({
    pontosLeitura: pontosComDoisFiltros(),
    salas: [FLUXO_COM_FILTROS("vertical")],
    resultadosEnsaios: [
      { ensaioTipo: "integridadeFiltros", conforme: true, dataHora: "2026-08-28T12:00:00Z" },
      { ensaioTipo: "velocidadeFluxo", conforme: false, dataHora: "2026-08-29T12:00:00Z" },
    ],
  });
  const { texto } = renderizarModeloCompleto("fluxo_laminar.docx", {
    ...dados,
    ...condicoesDoModelo("fluxo_laminar", { ensaiosSelecionados: ["velocidadeFluxo", "integridadeFiltros"] }),
    TECNICO: "Rene Mattiolli",
  });
  assert.match(texto, /ANEXO 1 - VELOCIDADE[\s\S]*\(\s*\)\s*Conforme\s*\(\s*X\s*\)\s*Não Conforme[\s\S]*Rene Mattiolli[\s\S]*29\/08\/2026[\s\S]*ANEXO 2 - INTEGRIDADE/);
  assert.match(texto, /ANEXO 2 - INTEGRIDADE[\s\S]*\(\s*X\s*\)\s*Conforme\s*\(\s*\)\s*Não Conforme[\s\S]*28\/08\/2026/);
  assert.doesNotMatch(texto, /\{[#/]?[a-zA-Z_]+\}/);
});
