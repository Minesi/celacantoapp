// Condições dos modelos do cliente (.docx): quais testes/anexos aparecem e a numeração dos anexos visíveis.
const { criteriosDoEstado, estadosDoEnsaio, rotuloEstado } = require("./criterios_contagem");
const analises = require("./regras_analises");

// Ordem dos anexos do modelo Fluxo Laminar; anexos sem ensaio no app ficam sempre ocultos.
const ANEXOS_MODELO = [
  "avaliacaoFiltragem",
  "velocidade",
  "integridade",
  "ruido",
  "luminosidade",
  "contagem",
  "visualizacao",
  "paralelismo",
  "inducao",
  "calibracao",
  "assinaturas",
  "conclusao",
];

const FERRAMENTAS_POR_ENSAIO = Object.freeze({
  avaliacaoFiltragem: ["Manômetro"],
  velocidadeFluxo: ["Anemômetro"],
  integridadeFiltros: ["Fotômetro"],
  nivelRuido: ["Decibelímetro"],
  luminosidade: ["Luxímetro"],
  paralelismoFluxo: ["Máquina de Fumaça"],
  visualizacaoFluxo: ["Máquina de Fumaça"],
  contagemParticulas: ["Contador de Partículas"],
  inducaoContaminacao: ["Fotômetro"],
  recuperacaoParticulas: ["Contador de Partículas"],
  quedaEnergia: ["Contador de Partículas"],
  vazaoInsuflacao: ["Balômetro"],
  perdaCargaFiltros: ["Manômetro"],
  pressao: ["Manômetro"],
  estanqueidade: ["Balômetro"],
  // Espelho de EnsaioModel.catalogoPadrao (Ar Climatizado: provisório até a cliente confirmar).
  particulasViaveis: ["Amostrador de Ar"],
  gasesNitrogenio: ["Cromatógrafo Gasoso"],
  teorOleo: ["Cromatógrafo Gasoso"],
  contaminantesGasosos: ["Cromatógrafo Gasoso"],
  microbiologiaAr: ["Amostrador de Ar"],
  dioxidoCarbono: ["Analisador de CO2"],
  parametrosFisicosAr: ["Termohigrômetro", "Termo-Anemômetro"],
  materialParticulado: [],
});

function condicoesDeEnsaios(projeto) {
  const selecionados = new Set(Array.isArray(projeto.ensaiosSelecionados) ? projeto.ensaiosSelecionados : []);
  const paralelismo = projeto.paralelismo || {};
  const visiveis = {
    avaliacaoFiltragem: selecionados.has("avaliacaoFiltragem"),
    velocidade: selecionados.has("velocidadeFluxo"),
    integridade: selecionados.has("integridadeFiltros"),
    ruido: selecionados.has("nivelRuido"),
    luminosidade: selecionados.has("luminosidade"),
    contagem: selecionados.has("contagemParticulas"),
    visualizacao: selecionados.has("visualizacaoFluxo"),
    paralelismo: selecionados.has("paralelismoFluxo")
      || Boolean(String(paralelismo.resultado || "").trim() || String(paralelismo.fotoUrl || "").trim()),
    inducao: selecionados.has("inducaoContaminacao"),
    calibracao: true,
    assinaturas: true,
    conclusao: true,
  };
  return condicoesDeAnexos(ANEXOS_MODELO, visiveis);
}

// Ordem dos anexos do modelo de Pesagem (paralelismo antes da contagem e da visualização).
const ANEXOS_PESAGEM = [
  "avaliacaoFiltragem",
  "velocidade",
  "integridade",
  "ruido",
  "luminosidade",
  "paralelismo",
  "contagem",
  "visualizacao",
  "calibracao",
  "assinaturas",
  "conclusao",
];

function condicoesDePesagem(projeto) {
  const selecionados = new Set(Array.isArray(projeto.ensaiosSelecionados) ? projeto.ensaiosSelecionados : []);
  const paralelismo = projeto.paralelismo || {};
  const visiveis = {
    avaliacaoFiltragem: selecionados.has("avaliacaoFiltragem"),
    velocidade: selecionados.has("velocidadeFluxo"),
    integridade: selecionados.has("integridadeFiltros"),
    ruido: selecionados.has("nivelRuido"),
    luminosidade: selecionados.has("luminosidade"),
    paralelismo: selecionados.has("paralelismoFluxo")
      || Boolean(String(paralelismo.resultado || "").trim() || String(paralelismo.fotoUrl || "").trim()),
    contagem: selecionados.has("contagemParticulas"),
    visualizacao: selecionados.has("visualizacaoFluxo"),
    calibracao: true,
    assinaturas: true,
    conclusao: true,
  };
  return condicoesDeAnexos(ANEXOS_PESAGEM, visiveis);
}

function condicoesDeAnexos(ordem, visiveis) {
  const condicoes = {};
  let numero = 0;
  for (const anexo of ordem) {
    const visivel = visiveis[anexo] === true;
    condicoes[`ens_${anexo}`] = visivel;
    condicoes[`anexo_${anexo}`] = visivel ? String(++numero) : "";
  }
  return condicoes;
}

function valorTexto(valor) {
  return valor === null || valor === undefined ? "" : String(valor).trim();
}

function listaNormalizada(valor) {
  if (Array.isArray(valor)) return valor;
  if (typeof valor !== "string" || !valor.trim()) return [];
  try {
    const lista = JSON.parse(valor);
    return Array.isArray(lista) ? lista : [];
  } catch (_) {
    return [];
  }
}

function mapaNormalizado(valor) {
  if (valor && typeof valor === "object" && !Array.isArray(valor)) return valor;
  if (typeof valor !== "string" || !valor.trim()) return {};
  try {
    const mapa = JSON.parse(valor);
    return mapa && typeof mapa === "object" && !Array.isArray(mapa) ? mapa : {};
  } catch (_) {
    return {};
  }
}

function removerAcentos(texto) {
  return texto.normalize("NFD").replace(/[\u0300-\u036f]/g, "");
}

function nomeNormalizado(valor) {
  return removerAcentos(valorTexto(valor)).toLowerCase().replace(/\s+/g, " ");
}

function tiposEvidenciados(projeto, resultadosEnsaios, pontosLeitura) {
  const tipos = new Set();
  for (const registro of [...listaNormalizada(resultadosEnsaios), ...listaNormalizada(pontosLeitura)]) {
    const tipo = valorTexto(registro && registro.ensaioTipo);
    if (tipo) tipos.add(tipo);
  }

  const tagsPorTipo = new Map();
  for (const entrada of listaNormalizada(projeto.history)) {
    const detalhes = mapaNormalizado(entrada && entrada.detalhes);
    const campo = valorTexto(entrada && entrada.campo);
    const tipoDoCampo = campo.match(/^ensaio:[^:]+:(.+)$/)?.[1] || "";
    const tipo = valorTexto(detalhes.ensaioTipo) || tipoDoCampo;
    if (!tipo || (!tipoDoCampo && !detalhes.ensaioTipo)) continue;
    tipos.add(tipo);
    const ferramentas = mapaNormalizado(detalhes.ferramentas);
    for (const [tipoFerramenta, tags] of Object.entries(ferramentas)) {
      const chave = nomeNormalizado(tipoFerramenta);
      const tagsConhecidas = tagsPorTipo.get(chave) || new Set();
      for (const tag of listaNormalizada(tags)) {
        const valor = valorTexto(tag && typeof tag === "object" ? tag.tag : tag);
        if (valor) tagsConhecidas.add(nomeNormalizado(valor));
      }
      tagsPorTipo.set(chave, tagsConhecidas);
    }
  }

  const paralelismo = mapaNormalizado(projeto.paralelismo);
  if (valorTexto(paralelismo.resultado) || valorTexto(paralelismo.fotoUrl)) tipos.add("paralelismoFluxo");
  return { tipos, tagsPorTipo };
}

function instrumentosUtilizados(projeto = {}, resultadosEnsaios = projeto.resultadosEnsaios, pontosLeitura = projeto.pontosLeitura) {
  const { tipos, tagsPorTipo } = tiposEvidenciados(projeto, resultadosEnsaios, pontosLeitura);
  const ferramentas = mapaNormalizado(projeto.ferramentasEscaneadas);
  const ferramentasDisponiveis = Object.entries(ferramentas).map(([tipo, lista]) => ({
    tipo,
    tipoNormalizado: nomeNormalizado(tipo),
    instrumentos: listaNormalizada(lista),
  }));
  const tiposExecutados = new Set([...tipos].map(nomeNormalizado));
  const vistos = new Map();
  const utilizados = [];

  for (const [ensaioTipo, tiposFerramenta] of Object.entries(FERRAMENTAS_POR_ENSAIO)) {
    if (!tiposExecutados.has(nomeNormalizado(ensaioTipo))) continue;
    for (const tipoFerramenta of tiposFerramenta) {
      const fonte = ferramentasDisponiveis.find((item) => item.tipoNormalizado === nomeNormalizado(tipoFerramenta));
      if (!fonte) continue;
      const tagsDoEnsaio = tagsPorTipo.get(fonte.tipoNormalizado);
      for (const bruto of fonte.instrumentos) {
        const instrumento = bruto && typeof bruto === "object" ? bruto : {};
        const tag = valorTexto(instrumento.tag);
        if (tagsDoEnsaio && tagsDoEnsaio.size > 0 && !tagsDoEnsaio.has(nomeNormalizado(tag))) continue;
        const tipo = valorTexto(instrumento.tipo) || fonte.tipo;
        const numeroSerie = valorTexto(instrumento.numeroSerie);
        const certificado = valorTexto(instrumento.numeroCertificado);
        const chave = tag
          ? `tag:${nomeNormalizado(tag)}`
          : `dados:${nomeNormalizado(tipo)}|${nomeNormalizado(numeroSerie)}|${nomeNormalizado(certificado)}`;
        const existente = vistos.get(chave);
        if (existente) {
          if (!existente.ensaios.includes(ensaioTipo)) existente.ensaios.push(ensaioTipo);
          continue;
        }
        const utilizado = {
          ...instrumento,
          tipo,
          nome: tipo,
          tag,
          numeroSerie,
          numeroCertificado: certificado,
          certificado,
          validade: valorTexto(instrumento.validade),
          ensaios: [ensaioTipo],
        };
        vistos.set(chave, utilizado);
        utilizados.push(utilizado);
      }
    }
  }
  return utilizados;
}

function decodificarTextoXml(texto) {
  return texto
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&amp;/g, "&");
}

function codificarTextoXml(texto) {
  return texto
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&apos;");
}

function normalizarTagsFragmentadas(xml) {
  let corrigidos = 0;
  const xmlCorrigido = xml.replace(/(<w:p\b[^>]*>)([\s\S]*?)(<\/w:p>)/g, (paragrafo, abertura, corpo, fechamento) => {
    const trechos = [];
    corpo.replace(/(<w:t\b[^>]*>)([\s\S]*?)(<\/w:t>)/g, (textoCompleto, inicio, texto, fim) => {
      trechos.push({ inicio, texto: decodificarTextoXml(texto), fim });
      return textoCompleto;
    });
    for (let indice = 0; indice < trechos.length; indice++) {
      const aberturaTag = trechos[indice].texto.lastIndexOf("{");
      if (aberturaTag < 0 || trechos[indice].texto.indexOf("}", aberturaTag) >= 0) continue;
      let combinado = trechos[indice].texto;
      let ultimo = indice;
      while (ultimo + 1 < trechos.length && combinado.length <= 120 && ultimo - indice < 20) {
        ultimo++;
        combinado += trechos[ultimo].texto;
        const fechamentoTag = combinado.indexOf("}", aberturaTag);
        if (fechamentoTag < 0) continue;
        const tag = combinado.slice(aberturaTag, fechamentoTag + 1);
        if (!/^\{[#/]?[A-Za-zÀ-Ú0-9_ .#/-]+\}$/.test(tag)) break;
        trechos[indice].texto = combinado;
        for (let proximo = indice + 1; proximo <= ultimo; proximo++) trechos[proximo].texto = "";
        corrigidos++;
        break;
      }
    }
    let indiceTrecho = 0;
    const corpoCorrigido = corpo.replace(/(<w:t\b[^>]*>)([\s\S]*?)(<\/w:t>)/g, (textoCompleto, inicio, _texto, fim) => {
      const trecho = trechos[indiceTrecho++];
      return `${inicio}${codificarTextoXml(trecho.texto)}${fim}`;
    });
    return `${abertura}${corpoCorrigido}${fechamento}`;
  });
  return { xml: xmlCorrigido, corrigidos };
}

function normalizarTagsTemplate(zip) {
  const arquivo = zip.file("word/document.xml");
  if (!arquivo) return 0;

  const normalizado = normalizarTagsFragmentadas(arquivo.asText());
  let corrigidos = normalizado.corrigidos;
  const xmlCorrigido = normalizado.xml.replace(/(<w:p\b[^>]*>)([\s\S]*?)(<\/w:p>)/g, (paragrafo, abertura, corpo, fechamento) => {
    let textoAnterior = "";
    const corpoCorrigido = corpo.replace(/(<w:t\b[^>]*>)([\s\S]*?)(<\/w:t>)/g, (textoCompleto, inicio, texto, fim) => {
      const indice = texto.indexOf("CONFORME}");
      if (indice >= 0 && /\(\s*$/.test(textoAnterior + texto.slice(0, indice)) && !texto.slice(0, indice).includes("{")) {
        texto = `${texto.slice(0, indice)}{${texto.slice(indice)}`;
        corrigidos++;
      }
      textoAnterior += texto;
      return `${inicio}${texto}${fim}`;
    });
    return `${abertura}${corpoCorrigido}${fechamento}`;
  });

  if (corrigidos > 0) zip.file("word/document.xml", xmlCorrigido);
  return corrigidos;
}

function numeroParaCalculo(valor) {
  const numero = Number.parseFloat(
    valorTexto(valor).replace(',', '.').replace('%', '').replace('°', ''),
  );
  return Number.isFinite(numero) ? numero : null;
}

function formatarNumeroRelatorio(valor) {
  const numero = numeroParaCalculo(valor);
  if (numero === null) return valorTexto(valor);
  return numero.toLocaleString('pt-BR', { maximumFractionDigits: 3 });
}

function formatarAngulo(valor) {
  const numero = numeroParaCalculo(valor);
  return numero === null ? '' : `${formatarNumeroRelatorio(numero)}°`;
}

function mediaNumerica(valores) {
  const numeros = valores.map(numeroParaCalculo).filter((valor) => valor !== null);
  if (numeros.length === 0) return null;
  return numeros.reduce((soma, valor) => soma + valor, 0) / numeros.length;
}

function dadosDoResultado(resultado) {
  return mapaNormalizado(resultado && resultado.dados);
}

function valorPrimarioDoPonto(ponto) {
  return valorTexto(ponto && (ponto.valor05um ?? ponto.valor));
}

function placeholdersDeResultados({ pontosLeitura = [], resultadosEnsaios = [], paralelismo = {}, salas = [] } = {}) {
  const pontos = listaNormalizada(pontosLeitura);
  const resultados = listaNormalizada(resultadosEnsaios);
  const porTipo = (tipo) => pontos.filter((ponto) => ponto && ponto.ensaioTipo === tipo);
  const saida = {};

  const pontosParalelismo = porTipo('paralelismoFluxo');
  const calculoParalelismo = valorTexto(paralelismo && paralelismo.calculo);
  const angulosParalelismo = pontosParalelismo
    .map(valorPrimarioDoPonto)
    .map(numeroParaCalculo)
    .filter((valor) => valor !== null);
  const maiorAngulo = angulosParalelismo.length > 0
    ? Math.max(...angulosParalelismo)
    : numeroParaCalculo(calculoParalelismo);
  saida.cal_res_para = formatarAngulo(maiorAngulo) || '-';

  return {
    ...saida,
    ...placeholdersPesagem({ pontosLeitura: pontos, resultadosEnsaios: resultados, salas }),
    ...placeholdersDosNovosModelos({ pontosLeitura: pontos, resultadosEnsaios: resultados, salas }),
    ...placeholdersDasAnalises({ pontosLeitura: pontos, resultadosEnsaios: resultados, salas }),
  };
}

// Nitrogênio, Ar Comprimido e Ar Climatizado: uma linha por ponto de amostragem × parâmetro em cada anexo
// ({#linhas_<SUFIXO>}, ponto e amostra mesclados), critérios do quadro de testes ({criterios_<SUFIXO>}),
// tabela dos pontos ({#pontosAmostragem}) e avaliação de cada ponto ({#conclusaoPontos}).
function placeholdersDasAnalises({ pontosLeitura = [], resultadosEnsaios = [], salas = [] } = {}) {
  const sala = (salas || [])[0] || {};
  const pontosDaSala = analises.pontosDeAmostragem(sala);
  const tiposDeAnalise = Object.entries(ENSAIO_POR_SUFIXO).filter(([, tipo]) => analises.ehAnalise(tipo));
  const resultados = listaNormalizada(resultadosEnsaios);
  const datas = resultados.filter((r) => r && analises.ehAnalise(r.ensaioTipo) && r.dataHora)
    .map((r) => (typeof r.dataHora.toDate === "function" ? r.dataHora.toDate() : new Date(r.dataHora)))
    .filter((data) => !Number.isNaN(data.getTime()))
    .sort((a, b) => a - b);
  const dataAmostragem = datas.length ? dataDoRegistro(datas[0].toISOString()) : "-";
  const saida = { "DATA AMOSTRAGEM": dataAmostragem };
  saida.pontosAmostragem = pontosDaSala.map((ponto) => ({
    ponto: ponto.ponto || "-",
    amostra: ponto.amostra || "-",
    data: dataAmostragem,
    tipo: ponto.externo ? "Externo (referência)" : "Interno",
  }));
  // Pior avaliação de cada ponto entre todos os ensaios (Reprovado > Aprovado > Informativo).
  const avaliacoes = pontosDaSala.map(() => new Set());
  const conformidade = (ok) => (ok === true ? "Conforme" : ok === false ? "Não conforme" : "Informativo");

  for (const [sufixo, tipo] of tiposDeAnalise) {
    const parametros = analises.parametrosDoEnsaio(sala, tipo);
    saida[`criterios_${sufixo}`] = parametros.map((parametro) => `${parametro.nome}: ${analises.textoDoCriterio(parametro)}`)
      .join("\n") || "-";
    const leituras = listaNormalizada(pontosLeitura).filter((ponto) => ponto && ponto.ensaioTipo === tipo).sort(porNumeroDoPonto);
    const valorDe = (indice) => valorPrimarioDoPonto(leituras.find((ponto) => Number(ponto.numeroPonto) === indice + 1));
    const celulas = analises.celulasDoEnsaio(sala, tipo).map((celula, indice) => ({ ...celula, valor: valorDe(indice) }));
    const ie = parametros.find((parametro) => parametro.chave === analises.CHAVE_RELACAO_IE);
    const externo = pontosDaSala.findIndex((ponto) => ponto.externo);
    const fungosDe = (indicePonto) => (celulas.find((celula) => celula.indicePonto === indicePonto
      && celula.parametro.chave === analises.CHAVE_FUNGOS) || {}).valor;
    const linhas = [];
    pontosDaSala.forEach((ponto, indicePonto) => {
      for (const doCatalogo of parametros) {
        let parametro = doCatalogo;
        let valor;
        if (parametro === ie) {
          if (ponto.externo) continue;
          const relacao = externo < 0 ? null : analises.relacaoIE(fungosDe(indicePonto), fungosDe(externo));
          valor = relacao === null ? "" : relacao.toLocaleString("pt-BR", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
        } else {
          const celula = celulas.find((item) => item.indicePonto === indicePonto && item.parametro.chave === doCatalogo.chave);
          if (!celula) continue;
          parametro = celula.parametro;
          valor = celula.valor;
        }
        const ok = analises.conformeDoParametro(parametro, valor);
        if (valor) avaliacoes[indicePonto].add(ok === false ? "Reprovado" : ok === true ? "Aprovado" : "Informativo");
        linhas.push({
          grupo: indicePonto,
          ponto: ponto.ponto || "-",
          amostra: ponto.amostra || "-",
          parametro: parametro.nome,
          unidade: parametro.unidade || "-",
          criterio: analises.textoDoCriterio(parametro),
          resultado: valor ? valorMedido({ valor05um: valor }) : "-",
          conformidade: valor ? conformidade(ok) : "-",
        });
      }
    });
    saida[`linhas_${sufixo}`] = comMesclagem(linhas, (linha) => linha.grupo, ["ponto", "amostra"]);
  }

  saida.conclusaoPontos = pontosDaSala.map((ponto, indice) => ({
    amostra: ponto.amostra || "-",
    ponto: ponto.ponto || "-",
    avaliacao: ["Reprovado", "Aprovado", "Informativo"].find((avaliacao) => avaliacoes[indice].has(avaliacao)) || "-",
  }));
  return saida;
}

// Campos do modelo de Pesagem; os do Fluxo Laminar continuam em placeholdersDeResultados.
// Área em m² a partir de "LARGURA x ALTURA" em milímetros; null sem dimensões válidas.
function areaDoFiltroM2(dimensoes) {
  const partes = /(\d+(?:[.,]\d+)?)\s*[xX×]\s*(\d+(?:[.,]\d+)?)/.exec(String(dimensoes || ''));
  if (!partes) return null;
  const largura = Number(partes[1].replace(',', '.'));
  const altura = Number(partes[2].replace(',', '.'));
  return largura > 0 && altura > 0 ? (largura / 1000) * (altura / 1000) : null;
}

// Células mescladas na vertical (ex.: nome do filtro uma única vez para todos os pontos dele).
// Os valores levam um marcador que aplicarMesclagemVertical troca por <w:vMerge> depois do render.
const MESCLA_INICIO = "[[mescla:inicio]]";
const MESCLA_CONTINUA = "[[mescla:continua]]";

// Acrescenta m_<campo> em cada linha: o valor só na primeira linha de cada bloco contíguo com a
// mesma chave; nas seguintes, a célula continua a mesclagem.
function comMesclagem(linhas, chaveDoGrupo, campos) {
  return linhas.map((linha, indice) => {
    const chave = chaveDoGrupo(linha);
    const primeira = indice === 0 || chaveDoGrupo(linhas[indice - 1]) !== chave;
    const proxima = linhas[indice + 1];
    const temSeguinte = proxima !== undefined && chaveDoGrupo(proxima) === chave;
    const mescladas = {};
    for (const campo of campos) {
      const valor = valorTexto(linha[campo]) || '-';
      mescladas[`m_${campo}`] = primeira ? `${temSeguinte ? MESCLA_INICIO : ''}${valor}` : MESCLA_CONTINUA;
    }
    return { ...linha, ...mescladas };
  });
}

function aplicarMesclagemVertical(zip) {
  const arquivo = zip.file("word/document.xml");
  if (!arquivo) return 0;
  const xml = arquivo.asText();
  if (!xml.includes("[[mescla:")) return 0;
  let mescladas = 0;
  const resultado = xml.replace(/<w:tc>((?:(?!<w:tc>)[\s\S])*?)<\/w:tc>/g, (celula, corpo) => {
    const inicio = corpo.includes(MESCLA_INICIO);
    if (!inicio && !corpo.includes(MESCLA_CONTINUA)) return celula;
    mescladas++;
    const limpo = corpo.split(MESCLA_INICIO).join("").split(MESCLA_CONTINUA).join("");
    const marca = inicio ? '<w:vMerge w:val="restart"/>' : "<w:vMerge/>";
    return `<w:tc>${limpo.replace(/^(<w:tcPr>(?:<w:tcW [^>]*\/>)?(?:<w:gridSpan [^>]*\/>)?)/, `$1${marca}`)}</w:tc>`;
  });
  zip.file("word/document.xml", resultado);
  return mescladas;
}

// Valor medido como digitado, só com vírgula decimal (sem arredondar).
function valorMedido(ponto, campo) {
  const valor = campo ? valorTexto(ponto && ponto[campo]) : valorPrimarioDoPonto(ponto);
  return /^-?\d+\.\d+$/.test(valor) ? valor.replace('.', ',') : (valor || '-');
}

const porNumeroDoPonto = (a, b) => (Number.parseInt(a.numeroPonto, 10) || 0) - (Number.parseInt(b.numeroPonto, 10) || 0);

// Especificação impressa na avaliação do filtro para cada classe cadastrada.
const ESPECIFICACAO_POR_CLASSE = Object.freeze({ G4: 'Grosso', F9: 'Fino', H13: 'Absoluto', H14: 'Absoluto' });

const DESCRICAO_POR_TIPO_DE_FLUXO = Object.freeze({
  vertical: 'Fluxo Laminar Unidirecional Vertical',
  horizontal: 'Fluxo Laminar Horizontal',
  modulado: 'Fluxo Laminar Modulado',
});

// Critério da velocidade escolhido na elaboração. Campo ausente usa o padrão (0,36 a 0,54 m/s e
// DPR ≤ 15%); campo apagado pelo elaborador fica sem limite daquele lado.
function criterioDeVelocidade(configuracao) {
  const config = configuracao || {};
  const valor = (campo, padrao) => (config[campo] === undefined || config[campo] === null ? padrao : config[campo]);
  const media = faixa(valor('velocidadeMin', '0,36'), valor('velocidadeMax', '0,54'));
  const desvio = valor('desvioMax', '15');
  const desvioMax = numeroParaCalculo(desvio);
  return {
    textoMedia: media.texto,
    textoDesvio: desvioMax === null ? '-' : textoDoLimite(desvio),
    atende: (mediaMs, desvioRelativo) => mediaMs !== null && mediaMs !== undefined && media.atende(mediaMs)
      && (desvioMax === null || desvioRelativo <= desvioMax),
  };
}

function placeholdersPesagem({ pontosLeitura = [], resultadosEnsaios = [], salas = [] } = {}) {
  const pontos = listaNormalizada(pontosLeitura);
  const resultados = listaNormalizada(resultadosEnsaios);
  const porTipo = (tipo) => pontos.filter((ponto) => ponto && ponto.ensaioTipo === tipo);
  const resultadoDoTipo = (tipo) => resultados.find((resultado) => resultado && resultado.ensaioTipo === tipo) || null;
  const textoConforme = (valor) => (valor === true ? 'Conforme' : valor === false ? 'Não conforme' : '-');
  const marca = (condicao) => (condicao ? 'X' : '');
  const formatadoOuTraco = (valor, casas = 3) => (
    valor === undefined || valor === null || valor === '' || !Number.isFinite(Number(valor))
      ? '-'
      : Number(valor).toLocaleString('pt-BR', { maximumFractionDigits: casas })
  );
  const saida = {};

  // Fora do HVAC o projeto é um único equipamento (a primeira "sala").
  const equipamento = (salas || [])[0] || {};

  // Ruído: só os estados escolhidos na elaboração, uma linha por ponto.
  const pontosRuido = porTipo('nivelRuido');
  saida.ruidoPontos = comMesclagem(estadosDoEnsaio(equipamento, 'nivelRuido').flatMap((estado) => {
    const doEstado = pontosRuido
      .filter((ponto) => !estado || valorTexto(ponto.estado).toLowerCase() === estado)
      .sort(porNumeroDoPonto);
    const valores = doEstado.map((ponto) => numeroParaCalculo(valorPrimarioDoPonto(ponto)));
    const media = mediaNumerica(valores);
    const resultado = valores.length === 0
      ? '-'
      : (valores.every((valor) => valor !== null && valor <= 85) ? 'Conforme' : 'N\u00e3o conforme');
    return doEstado.map((ponto, indice) => ({
      estado: estado ? rotuloEstado(estado) : '-',
      ponto: String(indice + 1),
      valor: valorMedido(ponto),
      criterio: '\u2264 85',
      media: media === null ? '-' : formatarNumeroRelatorio(media),
      resultado,
    }));
  }), (linha) => linha.estado, ['estado', 'criterio', 'media', 'resultado']);

  const unidadesDeFiltro = (salas || []).flatMap((sala) =>
    (sala.filtros || []).flatMap((filtro) => {
      // Filtros cadastrados (HVAC e equipamento do Fluxo Laminar): "Absoluto" + classe "H14".
      const classe = valorTexto(filtro.tipo).toUpperCase();
      const especificacao = ESPECIFICACAO_POR_CLASSE[classe] || classe;
      return Array.from({ length: Number(filtro.quantidade) || 0 }, () => ({
        ...filtro,
        nome: [especificacao, classe].filter(Boolean).join(' '),
        especificacao,
        modelo: classe,
        cadastrado: true,
        salaNome: sala.nome || '',
        localizacoes: sala.configEnsaios?.velocidadeFluxo?.localizacoes,
      }));
    }));
  // Fora do HVAC não há filtros cadastrados: cada ensaio informa um único filtro (nome e dimensões).
  const filtroDoEnsaio = (tipo) => {
    const configuracao = equipamento.configEnsaios?.[tipo] || {};
    return {
      tipo: valorTexto(configuracao.nomeFiltro),
      nome: valorTexto(configuracao.nomeFiltro),
      dimensoes: valorTexto(configuracao.dimensoesFiltro),
      salaNome: valorTexto(equipamento.nome),
      localizacoes: configuracao.localizacoes,
    };
  };
  const filtroDoPonto = (tipo, indice) => unidadesDeFiltro[indice] || filtroDoEnsaio(tipo);
  // Número do ponto dentro do filtro e chave do bloco (filtro + dimensões) para mesclar.
  const numerarPorFiltro = (linhas) => {
    const contagem = new Map();
    return linhas.map((linha) => {
      const chave = chaveDoFiltro(linha);
      contagem.set(chave, (contagem.get(chave) || 0) + 1);
      return { ...linha, ponto: String(contagem.get(chave)) };
    });
  };
  const chaveDoFiltro = (linha) => `${linha.filtro}|${linha.modelo || ''}|${linha.dimensoes}`;
  saida.avaliacaoFiltros = porTipo('avaliacaoFiltragem')
    .sort(porNumeroDoPonto)
    .map((ponto, indice) => {
      const filtro = filtroDoPonto('avaliacaoFiltragem', indice);
      const perda = numeroParaCalculo(valorPrimarioDoPonto(ponto));
      return {
        filtro: valorTexto(filtro.especificacao || filtro.nome || filtro.tipo) || '-',
        tipo: valorTexto(filtro.tipo) || '-',
        modelo: valorTexto(filtro.modelo) || '-',
        dimensoes: valorTexto(filtro.dimensoes) || '-',
        quantidade: '1',
        criterio: '\u2264 500',
        perda: valorMedido(ponto),
        resultado: perda === null ? '-' : (perda <= 500 ? 'Conforme' : 'N\u00e3o conforme'),
      };
    });
  saida.avaliacaoFiltros = comMesclagem(numerarPorFiltro(saida.avaliacaoFiltros), chaveDoFiltro,
    ['filtro', 'modelo', 'dimensoes', 'criterio']);

  saida.integridadeFiltros = porTipo('integridadeFiltros')
    .sort(porNumeroDoPonto)
    .map((ponto, indice) => {
      const filtro = filtroDoPonto('integridadeFiltros', indice);
      const valor = numeroParaCalculo(valorPrimarioDoPonto(ponto));
      return {
        filtro: valorTexto(filtro.nome || filtro.tipo) || '-',
        sala: valorTexto(filtro.salaNome) || '-',
        numero: String(indice + 1),
        dimensoes: valorTexto(filtro.dimensoes) || '-',
        concentracaoGerada: '-',
        criterio: '< 0,01%',
        valor: valorMedido(ponto),
        resultado: valor === null ? '-' : (valor <= 0.01 ? 'Conforme' : 'N\u00e3o conforme'),
      };
    });
  saida.integridadeFiltros = comMesclagem(numerarPorFiltro(saida.integridadeFiltros), chaveDoFiltro, ['filtro', 'dimensoes', 'criterio']);

  const pontosVelocidade = porTipo('velocidadeFluxo').sort(porNumeroDoPonto);
  // Sem filtros cadastrados, todos os pontos pertencem ao único filtro do ensaio.
  const filtrosVelocidade = unidadesDeFiltro.length > 0
    ? unidadesDeFiltro
    : (pontosVelocidade.length > 0 ? [filtroDoEnsaio('velocidadeFluxo')] : []);
  const pontosPorFiltro = unidadesDeFiltro.length > 0
    ? Math.max(1, Math.round(pontosVelocidade.length / unidadesDeFiltro.length))
    : Math.max(1, pontosVelocidade.length);
  const criterioVelocidade = criterioDeVelocidade(equipamento.configEnsaios?.velocidadeFluxo);
  saida.criterio_velocidade = criterioVelocidade.textoMedia;
  saida.criterio_dpr = criterioVelocidade.textoDesvio;
  saida.velocidadeFiltros = filtrosVelocidade.map((unidade, indice) => {
    const pontosDoFiltro = pontosVelocidade.slice(indice * pontosPorFiltro, (indice + 1) * pontosPorFiltro);
    const valores = pontosDoFiltro
      .map((ponto) => numeroParaCalculo(valorPrimarioDoPonto(ponto)))
      .filter((valor) => valor !== null);
    const media = valores.length > 0 ? valores.reduce((soma, valor) => soma + valor, 0) / valores.length : null;
    const desvioRelativo = media && valores.length > 1
      ? Math.sqrt(valores.reduce((soma, valor) => soma + (valor - media) ** 2, 0) / (valores.length - 1)) / media * 100
      : 0;
    const area = areaDoFiltroM2(unidade.dimensoes);
    const vazao = media !== null && area !== null ? media * area * 3600 : null;
    const conforme = criterioVelocidade.atende(media, desvioRelativo);
    const localizacoesDoFiltro = String(unidade.localizacoes || '').split(',').map((texto) => texto.trim()).filter(Boolean);
    const nomeDoFiltro = valorTexto(unidade.nome || unidade.tipo) || '-';
    return {
      // Filtros cadastrados levam as dimensões para distinguir unidades de tamanhos diferentes.
      filtro: unidade.cadastrado && valorTexto(unidade.dimensoes)
        ? `${nomeDoFiltro} (${valorTexto(unidade.dimensoes)})`
        : nomeDoFiltro,
      pontos: pontosDoFiltro.map((ponto, i) => ({
        ponto: localizacoesDoFiltro[i] || String(i + 1),
        valor: formatadoOuTraco(numeroParaCalculo(valorPrimarioDoPonto(ponto)), 3),
      })),
      mediaMs: formatadoOuTraco(media, 3),
      criterioDesvio: `\u2264 ${criterioVelocidade.textoDesvio}%`,
      desvioCalculado: formatadoOuTraco(media === null ? null : desvioRelativo, 2),
      area: formatadoOuTraco(area, 4),
      vazao: formatadoOuTraco(vazao, 1),
      criterio: criterioVelocidade.textoMedia,
      resultado: media === null ? '-' : (conforme ? 'Conforme' : 'N\u00e3o conforme'),
    };
  });
  saida.velocidadePontos = comMesclagem(saida.velocidadeFiltros.flatMap((filtro, indice) =>
    filtro.pontos.map((ponto) => ({
      grupo: indice,
      filtro: filtro.filtro,
      ponto: ponto.ponto,
      valor: ponto.valor,
      media: filtro.mediaMs,
      desvio: filtro.desvioCalculado,
      criterio: `M\u00e9dia: ${criterioVelocidade.textoMedia} m/s\nDPR \u2264 ${criterioVelocidade.textoDesvio}%`,
      resultado: filtro.resultado,
    }))), (linha) => linha.grupo, ['filtro', 'media', 'desvio', 'criterio', 'resultado']);

  const pontosParalelismo = porTipo('paralelismoFluxo').sort(porNumeroDoPonto);
  const distanciasParalelismo = listaNormalizada(dadosDoResultado(resultadoDoTipo('paralelismoFluxo')).paralelismo);
  saida.paralelismoPontos = pontosParalelismo.map((ponto, indice) => {
    const distancia = mapaNormalizado(distanciasParalelismo[indice]);
    return {
      numero: String(indice + 1),
      L: valorTexto(distancia.distanciaL) || '-',
      X: valorTexto(distancia.distanciaX) || '-',
      angulo: formatadoOuTraco(numeroParaCalculo(valorPrimarioDoPonto(ponto)), 2),
      criterio: '\u2264 14 \u00ba',
    };
  });
  saida.paralelismoPontos = comMesclagem(saida.paralelismoPontos, () => 'todos', ['criterio']);

  const pontosLuminosidade = porTipo('luminosidade').sort(porNumeroDoPonto);
  const valoresLuminosidade = pontosLuminosidade.map((ponto) => numeroParaCalculo(valorPrimarioDoPonto(ponto)));
  const mediaLuminosidade = mediaNumerica(valoresLuminosidade);
  const resultadoLuminosidade = valoresLuminosidade.length === 0
    ? '-'
    : (valoresLuminosidade.every((valor) => valor !== null && valor >= 500) ? 'Conforme' : 'N\u00e3o conforme');
  saida.luminosidadePontos = comMesclagem(pontosLuminosidade.map((ponto, indice) => ({
    ponto: String(indice + 1),
    valor: valorMedido(ponto),
    criterio: '\u2265 500',
    media: mediaLuminosidade === null ? '-' : formatarNumeroRelatorio(mediaLuminosidade),
    resultado: resultadoLuminosidade,
  })), () => 'todos', ['criterio', 'media', 'resultado']);

  const pontosContagem = porTipo('contagemParticulas');
  const salaContagem = (salas || []).find((sala) => String(sala.id) === valorTexto(pontosContagem[0]?.salaId))
    || (salas || [])[0] || {};
  saida.area_contagem = formatadoOuTraco(salaContagem.area, 2);
  const textoLimite = (limite) => (limite === null || limite === undefined ? '-' : String(limite));
  const dentroDoLimite = (valores, limite) =>
    limite === null || limite === undefined || valores.every((valor) => valor !== null && valor <= limite);
  const estadosContagem = estadosDoEnsaio(salaContagem, 'contagemParticulas');
  const classes = [...new Set(estadosContagem.map((estado) => criteriosDoEstado(salaContagem, estado).classe).filter(Boolean))];
  saida.grau_contagem = classes.join(' / ') || valorTexto(salaContagem.grau) || '-';
  saida.contagemTeste = estadosContagem.map((estado) => ({
    estado: estado === 'operacao' ? 'opera\u00e7\u00e3o' : 'repouso',
    classe: criteriosDoEstado(salaContagem, estado).classe || '-',
  }));
  for (const [sufixo, estado] of [['rep', 'repouso'], ['op', 'operacao']]) {
    const doEstado = pontosContagem.filter((ponto) => valorTexto(ponto.estado).toLowerCase() === estado);
    const limites = criteriosDoEstado(salaContagem, estado);
    const valores05 = doEstado.map((ponto) => numeroParaCalculo(valorPrimarioDoPonto(ponto)));
    const valores5 = doEstado.map((ponto) => numeroParaCalculo(valorTexto(ponto.valor5um)));
    saida[`classe_${sufixo}`] = limites.classe || '-';
    saida[`criterio_${sufixo}_05`] = textoLimite(limites.max05);
    saida[`criterio_${sufixo}_5`] = textoLimite(limites.max5);
    saida[`media_cont_${sufixo}_05`] = formatadoOuTraco(mediaNumerica(valores05), 0);
    saida[`media_cont_${sufixo}_5`] = formatadoOuTraco(mediaNumerica(valores5), 0);
    saida[`resultado_cont_${sufixo}`] = doEstado.length === 0
      ? '-'
      : (dentroDoLimite(valores05, limites.max05) && dentroDoLimite(valores5, limites.max5) ? 'Conforme' : 'N\u00e3o conforme');
  }

  const salasContagem = salas || [];
  saida.contagemPontos = comMesclagem(salasContagem.flatMap((sala) => {
    const pontosDaSala = pontosContagem.filter((ponto) =>
      !valorTexto(ponto.salaId) || String(ponto.salaId) === String(sala.id));
    return estadosDoEnsaio(sala, 'contagemParticulas').flatMap((estado) => {
      const limites = criteriosDoEstado(sala, estado);
      return pontosDaSala
        .filter((ponto) => valorTexto(ponto.estado).toLowerCase() === estado)
        .sort(porNumeroDoPonto)
        .map((ponto, indice) => ({
          grupo: `${sala.id}|${estado}`,
          equipamento: valorTexto(sala.nome) || '-',
          area: formatadoOuTraco(sala.area, 2),
          classe: `${limites.classe || '-'} (${rotuloEstado(estado)})`,
          criterio05: textoLimite(limites.max05),
          criterio5: textoLimite(limites.max5),
          ponto: String(indice + 1),
          valor05: valorMedido(ponto),
          valor5: valorMedido(ponto, 'valor5um'),
        }));
    });
  }), (linha) => linha.grupo, ['equipamento', 'area', 'classe', 'criterio05', 'criterio5']);
  saida.contagemLinhas = salasContagem.flatMap((sala) => {
    const pontosDaSala = pontosContagem.filter((ponto) => String(ponto.salaId) === String(sala.id));
    // Só os estados escolhidos na elaboração (repouso, operação ou os dois).
    return estadosDoEnsaio(sala, 'contagemParticulas').map((estado) => {
      const doEstado = pontosDaSala.filter((ponto) => valorTexto(ponto.estado).toLowerCase() === estado);
      const limites = criteriosDoEstado(sala, estado);
      return {
        equipamento: valorTexto(sala.maquina) || valorTexto(sala.nome) || '-',
        area: formatadoOuTraco(sala.area, 2),
        classe: `${limites.classe || '-'} (${rotuloEstado(estado)})`,
        criterio05: textoLimite(limites.max05),
        criterio5: textoLimite(limites.max5),
        media05: formatadoOuTraco(mediaNumerica(doEstado.map(valorPrimarioDoPonto)), 0),
        media5: formatadoOuTraco(mediaNumerica(doEstado.map((ponto) => valorTexto(ponto.valor5um))), 0),
      };
    });
  });

  const configVisualizacao = (salas || [])
    .map((sala) => sala.configEnsaios?.visualizacaoFluxo || {})
    .find((config) => config.tipoFumaca || config.sentidoFluxo) || {};
  saida.tipo_fumaca = valorTexto(configVisualizacao.tipoFumaca) || 'Glicerina';
  saida.sentido_fluxo = valorTexto(configVisualizacao.sentidoFluxo) || 'Unidirecional';

  // Tipo do Fluxo Laminar escolhido na elaboração: o horizontal tem visualização própria.
  const tipoFluxo = valorTexto(equipamento.configEnsaios?.equipamento?.tipoFluxo).toLowerCase();
  saida.vis_horizontal = tipoFluxo === 'horizontal';
  saida.vis_padrao = !saida.vis_horizontal;
  saida.orientacao_fluxo = saida.vis_horizontal ? 'horizontal' : 'vertical';
  saida.descricao_fluxo = DESCRICAO_POR_TIPO_DE_FLUXO[tipoFluxo] || 'Fluxo Laminar Unidirecional';

  // Informativo: o técnico registrou o teste sem julgar conformidade (conforme = null, dados.informativo).
  const ehInformativo = (resultado) => resultado.conforme === null && dadosDoResultado(resultado).informativo === true;
  const conformidadeDoTipo = (tipo) => {
    const doTipo = resultados.filter((resultado) => resultado && resultado.ensaioTipo === tipo);
    const conformes = doTipo.filter((resultado) => !ehInformativo(resultado)).map((resultado) => resultado.conforme);
    if (conformes.length === 0) return doTipo.length > 0 ? 'informativo' : null;
    if (conformes.includes(false)) return false;
    return conformes.every((valor) => valor === true) ? true : null;
  };
  for (const [sufixo, tipo] of Object.entries(ENSAIO_POR_SUFIXO)) {
    const conforme = conformidadeDoTipo(tipo);
    saida[`marca_conf_${sufixo}`] = conforme === true ? 'X' : '';
    saida[`marca_nconf_${sufixo}`] = conforme === false ? 'X' : '';
    saida[`marca_info_${sufixo}`] = conforme === 'informativo' ? 'X' : '';
  }

  const integridade = mapaNormalizado(dadosDoResultado(resultadoDoTipo('integridadeFiltros')).integridade);
  const parcial = mapaNormalizado(integridade.parcial);
  const acoes = listaNormalizada(integridade.acoesCorretivas).map(valorTexto);
  saida.int_parcial_assentamento = textoConforme(parcial.assentamento);
  saida.int_parcial_estrutura = textoConforme(parcial.estrutura);
  saida.int_parcial_meio = textoConforme(parcial.meioFiltrante);
  saida.int_acao_aperto = marca(acoes.includes('Reaperto dos parafusos de fixação'));
  saida.int_acao_reparo = marca(acoes.includes('Reparo do filtro'));
  saida.int_acao_gaxeta = marca(acoes.includes('Troca da gaxeta'));
  saida.int_acao_troca = marca(acoes.includes('Troca do filtro'));
  saida.int_reparo_x = valorTexto(integridade.reparoX) || '-';
  saida.int_reparo_y = valorTexto(integridade.reparoY) || '-';
  saida.int_reparo_area = valorTexto(integridade.reparoAreaCm2) || '-';
  saida.int_novo_ensaio = textoConforme(integridade.novoEnsaioConforme);

  const visualizacao = resultadoDoTipo('visualizacaoFluxo');
  const dadosVisualizacao = dadosDoResultado(visualizacao);
  const verificacoes = listaNormalizada(dadosVisualizacao.verificacoesVisualizacao);
  saida.vis_1 = textoConforme(verificacoes[0]);
  saida.vis_2 = textoConforme(verificacoes[1]);
  saida.vis_tempo = valorTexto(dadosVisualizacao.tempoDissipacao) || '-';
  saida.vis_resultado = visualizacao && ehInformativo(visualizacao)
    ? 'Informativo'
    : textoConforme(visualizacao ? visualizacao.conforme : null);

  for (const [sufixo, tipo] of Object.entries(ENSAIO_POR_SUFIXO)) {
    saida[`DATA EXECUCAO ${sufixo}`] = dataDoRegistro(resultadoDoTipo(tipo)?.dataHora);
  }

  return saida;
}

function dataDoRegistro(valor) {
  if (!valor) return '-';
  const data = typeof valor.toDate === 'function' ? valor.toDate() : new Date(valor);
  return Number.isNaN(data.getTime()) ? '-' : data.toLocaleDateString('pt-BR', { timeZone: 'America/Sao_Paulo' });
}

// Sufixo usado nas tags de cada ensaio ({marca_conf_X}, {DATA EXECUCAO X}, {NOME DO INSTRUMENTO_X}).
const ENSAIO_POR_SUFIXO = Object.freeze({
  AVALIACAO: 'avaliacaoFiltragem',
  VELOCIDADE: 'velocidadeFluxo',
  INTEGRIDADE: 'integridadeFiltros',
  RUIDO: 'nivelRuido',
  LUMINOSIDADE: 'luminosidade',
  PARALELISMO: 'paralelismoFluxo',
  CONTAGEM: 'contagemParticulas',
  VISUALIZACAO: 'visualizacaoFluxo',
  INDUCAO: 'inducaoContaminacao',
  VAZAO: 'vazaoInsuflacao',
  PERDA: 'perdaCargaFiltros',
  PRESSAO: 'pressao',
  TEMPERATURA: 'temperaturaUmidade',
  RECUPERACAO: 'recuperacaoParticulas',
  VIAVEIS: 'particulasViaveis',
  GASES: 'gasesNitrogenio',
  OLEO: 'teorOleo',
  CONTAMINANTES: 'contaminantesGasosos',
  MICROBIOLOGIA: 'microbiologiaAr',
  CO2: 'dioxidoCarbono',
  CONFORTO: 'parametrosFisicosAr',
  PARTICULADO: 'materialParticulado',
});

// ---------------------------------------------------------------------------------------------
// Modelos Capela de Exaustão, Cabine de Segurança Biológica e HVAC (Salas Limpas).

// "Cabine de Pesagem", "Cabine de Amostragem" e "Cabine de Segurança Biológica" contêm "cabine": vêm antes da capela.
function templateIdParaProjeto(tipoProjeto) {
  const tipoNormalizado = String(tipoProjeto || "").trim().toLowerCase();
  if (tipoNormalizado.includes("fluxo")) return "fluxo_laminar";
  if (tipoNormalizado.includes("pesagem")) return "pesagem";
  if (tipoNormalizado.includes("amostragem")) return "amostragem";
  if (tipoNormalizado.includes("biológica") || tipoNormalizado.includes("biologica") || tipoNormalizado.includes("csb")) return "csb";
  if (tipoNormalizado.includes("capela")) return "capela";
  if (tipoNormalizado.includes("hvac")) return "hvac";
  if (tipoNormalizado.includes("nitrog")) return "nitrogenio";
  if (tipoNormalizado.includes("ar comprimido")) return "ar_comprimido";
  if (tipoNormalizado.includes("climatizado")) return "ar_climatizado";
  return "modelo_teste";
}

// Arquivo de cada modelo em functions/templates (o identificador enviado pelo app não muda).
const ARQUIVOS_DE_TEMPLATE = Object.freeze({
  fluxo_laminar: "fluxo_laminar.docx",
  pesagem: "cabine_de_pesagem.docx",
  amostragem: "cabine_de_amostragem.docx",
  csb: "cabine_de_seguranca_biologica.docx",
  capela: "capela_de_exausto.docx",
  hvac: "salas_limpas_areas_produtivas.docx",
  nitrogenio: "nitrogenio.docx",
  ar_comprimido: "ar_comprimido.docx",
  ar_climatizado: "ar_climatizado.docx",
});

// Ordem dos anexos de cada modelo do cliente (condições {#ens_*} e numeração {anexo_*}).
const ORDENS_DE_ANEXOS = Object.freeze({
  capela: ["velocidade", "vazao", "ruido", "luminosidade", "pressao", "visualizacao", "calibracao", "assinaturas",
    "conclusao"],
  csb: ["avaliacaoFiltragem", "velocidade", "integridade", "ruido", "luminosidade", "contagem", "visualizacao",
    "inducao", "calibracao", "assinaturas", "conclusao"],
  hvac: ["vazao", "perdaCarga", "integridade", "pressao", "visualizacao", "temperaturaUmidade", "contagem",
    "recuperacao", "calibracao", "assinaturas", "conclusao"],
  nitrogenio: ["particulasViaveis", "gasesNitrogenio", "calibracao", "assinaturas", "conclusao"],
  ar_comprimido: ["teorOleo", "contaminantesGasosos", "calibracao", "assinaturas", "conclusao"],
  ar_climatizado: ["microbiologiaAr", "dioxidoCarbono", "parametrosFisicosAr", "materialParticulado", "calibracao",
    "assinaturas", "conclusao"],
});

function condicoesDoModelo(templateId, projeto = {}) {
  // A Amostragem tem os mesmos anexos, na mesma ordem, da Pesagem.
  if (templateId === "pesagem" || templateId === "amostragem") return condicoesDePesagem(projeto);
  const ordem = ORDENS_DE_ANEXOS[templateId];
  if (!ordem) return condicoesDeEnsaios(projeto);
  const selecionados = new Set(Array.isArray(projeto.ensaiosSelecionados) ? projeto.ensaiosSelecionados : []);
  const visiveis = { calibracao: true, assinaturas: true, conclusao: true };
  for (const anexo of ordem) {
    if (ENSAIO_POR_ANEXO[anexo]) visiveis[anexo] = selecionados.has(ENSAIO_POR_ANEXO[anexo]);
  }
  return condicoesDeAnexos(ordem, visiveis);
}

const formatado = (valor, casas = 2) => (
  valor === undefined || valor === null || valor === '' || !Number.isFinite(Number(valor))
    ? '-'
    : Number(valor).toLocaleString('pt-BR', { maximumFractionDigits: casas })
);

// Limite como digitado na elaboração, só trocando o ponto por vírgula ("0,50" continua "0,50").
const textoDoLimite = (valor) => valorTexto(valor).replace('.', ',');

// Critério por faixa: "a a b", "> a" (só mínimo) ou "≤ b" / "< b" (só máximo; estrito quando pedido).
function faixa(minimo, maximo, { maximoEstrito = false } = {}) {
  const min = numeroParaCalculo(minimo);
  const max = numeroParaCalculo(maximo);
  const simboloMax = maximoEstrito ? '<' : '≤';
  return {
    min,
    max,
    texto: min !== null && max !== null ? `${textoDoLimite(minimo)} a ${textoDoLimite(maximo)}`
      : min !== null ? `> ${textoDoLimite(minimo)}`
        : max !== null ? `${simboloMax} ${textoDoLimite(maximo)}` : '-',
    atende: (valor) => valor !== null && valor !== undefined
      && (min === null || (max === null ? valor > min : valor >= min))
      && (max === null || (maximoEstrito ? valor < max : valor <= max)),
  };
}

const conformeOuNao = (ok) => (ok ? 'Conforme' : 'Não conforme');

function placeholdersDosNovosModelos({ pontosLeitura = [], resultadosEnsaios = [], salas = [] } = {}) {
  const pontos = listaNormalizada(pontosLeitura);
  const resultados = listaNormalizada(resultadosEnsaios);
  const listaSalas = salas || [];
  const doTipo = (tipo, sala) => pontos
    .filter((ponto) => ponto && ponto.ensaioTipo === tipo && (!sala || !valorTexto(ponto.salaId) || String(ponto.salaId) === String(sala.id)))
    .sort(porNumeroDoPonto);
  const resultadoDe = (tipo, sala) => resultados.find((resultado) => resultado && resultado.ensaioTipo === tipo
    && (!sala || !valorTexto(resultado.salaId) || String(resultado.salaId) === String(sala.id))) || null;
  const config = (sala, tipo) => (sala && sala.configEnsaios && sala.configEnsaios[tipo]) || {};
  const saida = {};

  // Capela: velocidade por abertura do visor (aberturas, áreas e critérios definidos na elaboração).
  const equipamento = listaSalas[0] || {};
  const configVelocidade = config(equipamento, 'velocidadeFluxo');
  const aberturas = listaNormalizada(configVelocidade.aberturas);
  const porAbertura = Math.max(1, Number.parseInt(configVelocidade.pontos, 10) || 1);
  const pontosVelocidade = doTipo('velocidadeFluxo');
  const linhasAbertura = aberturas.map((abertura, indice) => {
    const doGrupo = pontosVelocidade.slice(indice * porAbertura, (indice + 1) * porAbertura);
    const valores = doGrupo.map((ponto) => numeroParaCalculo(valorPrimarioDoPonto(ponto))).filter((v) => v !== null);
    const media = mediaNumerica(valores);
    const criterio = faixa(abertura.minimo, abertura.maximo);
    const area = numeroParaCalculo(abertura.area);
    return {
      abertura: valorTexto(abertura.abertura) || '-',
      pontos: doGrupo,
      media: formatado(media),
      area: formatado(area, 4),
      vazao: formatado(media !== null && area !== null ? media * area * 3600 : null, 0),
      criterio: criterio.texto === '-' ? '-' : `${criterio.texto} m/s`,
      resultado: media === null ? '-' : conformeOuNao(criterio.atende(media)),
    };
  });
  saida.aberturasVelocidade = linhasAbertura.map((linha) => Object.fromEntries(Object.entries(linha).filter(([chave]) => chave !== 'pontos')));
  saida.aberturaPontos = comMesclagem(linhasAbertura.flatMap((linha, grupo) => linha.pontos.map((ponto, i) => ({
    grupo, abertura: linha.abertura, ponto: String(i + 1), valor: valorMedido(ponto),
    media: linha.media, criterio: linha.criterio, resultado: linha.resultado,
  }))), (linha) => linha.grupo, ['abertura', 'media', 'criterio', 'resultado']);
  saida.criterio_aberturas = linhasAbertura.map((linha) => `${linha.abertura}%: ${linha.criterio}`).join('; ') || '-';

  // CSB: indução de contaminação (penetração no lado limpo e concentração no lado sujo).
  const inducao = doTipo('inducaoContaminacao')[0];
  saida.inducao_penetracao = inducao ? `${valorMedido(inducao)}%` : '-';
  saida.inducao_concentracao = inducao ? valorMedido(inducao, 'valor5um') : '-';

  // HVAC (teste 1) e Capela: vazão por difusor, total da sala e número de trocas por hora.
  // Na Capela a sala e o volume vêm da elaboração do ensaio (`local` e `volumeSala`).
  saida.vazaoDifusores = comMesclagem(listaSalas.flatMap((sala) => {
    const doSala = doTipo('vazaoInsuflacao', sala);
    const configVazao = config(sala, 'vazaoInsuflacao');
    const valores = doSala.map((ponto) => numeroParaCalculo(valorPrimarioDoPonto(ponto))).filter((v) => v !== null);
    const total = valores.length ? valores.reduce((soma, v) => soma + v, 0) : null;
    const volume = numeroParaCalculo(sala.volume) || numeroParaCalculo(configVazao.volumeSala);
    const trocas = total !== null && volume ? total / volume : null;
    const minimo = numeroParaCalculo(configVazao.criterio);
    const local = valorTexto(configVazao.local) || valorTexto(sala.nome) || '-';
    return doSala.map((ponto, i) => ({
      sala: local, difusor: String(i + 1), vazao: valorMedido(ponto),
      total: formatado(total, 0), volume: formatado(volume), criterio: minimo === null ? '-' : `≥ ${formatado(minimo)}`,
      trocas: formatado(trocas, 0),
      resultado: trocas === null ? '-' : (minimo === null ? 'Informativo' : conformeOuNao(trocas >= minimo)),
    }));
  }), (linha) => linha.sala, ['sala', 'total', 'volume', 'criterio', 'trocas', 'resultado']);

  // HVAC, testes 2: perda de carga por filtro da sala.
  saida.perdaCargaFiltros = comMesclagem(listaSalas.flatMap((sala) => {
    const unidades = (sala.filtros || []).flatMap((filtro) => Array.from({ length: Number(filtro.quantidade) || 0 }, () => filtro));
    const maximo = numeroParaCalculo(config(sala, 'perdaCargaFiltros').criterio) ?? 500;
    return doTipo('perdaCargaFiltros', sala).map((ponto, i) => {
      const filtro = unidades[i] || {};
      const valor = numeroParaCalculo(valorPrimarioDoPonto(ponto));
      return {
        sala: valorTexto(sala.nome) || '-', filtro: valorTexto(filtro.tipo).toUpperCase() || '-',
        dimensoes: valorTexto(filtro.dimensoes) || '-', numero: String(i + 1),
        criterio: `≤ ${formatado(maximo, 0)}`, valor: valorMedido(ponto),
        resultado: valor === null ? '-' : conformeOuNao(valor <= maximo),
      };
    });
  }), (linha) => linha.sala, ['sala']);

  // HVAC, testes 4 e 5: pares de salas (sala de maior pressão → menor), definidos na elaboração.
  const pares = listaSalas.flatMap((sala) => listaNormalizada(config(sala, 'pressao').pares)
    .map((par, i) => ({ sala, par, i })));
  // Capela: ambientes digitados na elaboração (maior → menor), um ponto por linha.
  const ambientes = listaSalas.flatMap((sala) => listaNormalizada(config(sala, 'pressao').ambientes)
    .map((par, i) => ({ sala, par, i })));
  saida.pressaoPares = [...pares, ...ambientes].map(({ sala, par, i }) => {
    const ponto = doTipo('pressao', sala)[i];
    const valor = numeroParaCalculo(valorPrimarioDoPonto(ponto));
    const criterio = faixa(par.minimo, par.maximo);
    return {
      maior: valorTexto(par.maior) || valorTexto(sala.nome) || '-', sentido: '→', menor: valorTexto(par.menor) || '-',
      criterio: criterio.texto, valor: ponto ? valorMedido(ponto) : '-',
      resultado: valor === null ? '-' : conformeOuNao(criterio.atende(valor)),
    };
  });
  saida.visualizacaoPares = pares.map(({ sala, par, i }) => {
    const ponto = doTipo('visualizacaoFluxo', sala)[i];
    return {
      maior: valorTexto(sala.nome) || '-', sentido: '→', menor: valorTexto(par.menor) || '-',
      criterio: 'Sentido do fluxo de ar correto (visual)', resultado: ponto ? valorMedido(ponto) : '-',
    };
  });

  // HVAC, teste 6: temperatura (valor principal) e umidade (valor secundário) por ponto de cada sala.
  saida.temperaturaUmidadeLinhas = comMesclagem(listaSalas.flatMap((sala) => {
    const doSala = doTipo('temperaturaUmidade', sala);
    if (doSala.length === 0) return [];
    const cfg = config(sala, 'temperaturaUmidade');
    const grandezas = [
      ['Temperatura (°C)', null, faixa(cfg.temperaturaMin ?? 15, cfg.temperaturaMax ?? 30), '°C'],
      ['Umidade (%UR)', 'valor5um', faixa(null, cfg.umidadeMax ?? 80, { maximoEstrito: true }), '%UR'],
    ];
    return grandezas.flatMap(([grandeza, campo, criterio, unidade]) => {
      const valores = doSala.map((ponto) => numeroParaCalculo(campo ? ponto[campo] : valorPrimarioDoPonto(ponto)));
      const media = mediaNumerica(valores);
      const ok = valores.length > 0 && valores.every((valor) => criterio.atende(valor));
      return doSala.map((ponto, i) => ({
        sala: valorTexto(sala.nome) || '-', grupo: `${sala.id}|${grandeza}`, grandeza, ponto: String(i + 1),
        valor: valorMedido(ponto, campo || undefined), criterio: `${criterio.texto} ${unidade}`,
        media: formatado(media, 1), resultado: media === null ? '-' : conformeOuNao(ok),
      }));
    });
  }), (linha) => linha.grupo, ['grandeza', 'criterio', 'media', 'resultado']);
  saida.temperaturaUmidadeLinhas = comMesclagem(saida.temperaturaUmidadeLinhas, (linha) => linha.sala, ['sala']);

  // Critério do teste 6 no texto do relatório: cada cliente tem o seu (limites da elaboração, por sala).
  const salasComTemperatura = listaSalas.filter((sala) => doTipo('temperaturaUmidade', sala).length > 0);
  const faixasTemperatura = [...new Set((salasComTemperatura.length > 0 ? salasComTemperatura : listaSalas)
    .map((sala) => {
      const cfg = config(sala, 'temperaturaUmidade');
      return `${textoDoLimite(cfg.temperaturaMin ?? 15)}-${textoDoLimite(cfg.temperaturaMax ?? 30)}ºC `
        + `e umidade <${textoDoLimite(cfg.umidadeMax ?? 80)}%UR`;
    }))];
  saida.criterio_temperatura_umidade = faixasTemperatura.length > 1
    ? 'Os valores de temperatura e umidade devem atender à especificação de cada sala citada no anexo referente.'
    : `Os valores de temperatura devem estar entre ${faixasTemperatura[0] || '15-30ºC e umidade <80%UR'}.`;

  // HVAC, teste 8: recuperação (contagens inicial, gerada e final e tempo para restabelecer).
  saida.recuperacaoSalas = listaSalas.map((sala) => {
    const [inicial, gerada, final] = doTipo('recuperacaoParticulas', sala);
    if (!inicial && !gerada && !final) return null;
    const resultado = resultadoDe('recuperacaoParticulas', sala);
    const tempo = numeroParaCalculo(dadosDoResultado(resultado).tempoRecuperacao);
    const classe = criteriosDoEstado(sala, 'repouso').classe;
    return {
      sala: valorTexto(sala.nome) || '-', classe: classe || '-',
      inicial: valorMedido(inicial), gerada: valorMedido(gerada), final: valorMedido(final),
      criterio: '≤ 15', tempo: tempo === null ? '-' : formatado(tempo, 1),
      resultado: tempo === null ? '-' : conformeOuNao(tempo <= 15),
    };
  }).filter(Boolean);

  return saida;
}

// Observações do técnico: cada anexo tem 5 linhas fixas no template ({obs_1}..{obs_5}).
// Mesmo limite aplicado na tela de execução (lib/limite_observacoes.dart).
const LINHAS_OBSERVACAO = 5;
const CARACTERES_POR_LINHA_OBSERVACAO = 100;

const ENSAIO_POR_ANEXO = Object.freeze({
  avaliacaoFiltragem: "avaliacaoFiltragem",
  velocidade: "velocidadeFluxo",
  integridade: "integridadeFiltros",
  ruido: "nivelRuido",
  luminosidade: "luminosidade",
  contagem: "contagemParticulas",
  visualizacao: "visualizacaoFluxo",
  paralelismo: "paralelismoFluxo",
  inducao: "inducaoContaminacao",
  vazao: "vazaoInsuflacao",
  perdaCarga: "perdaCargaFiltros",
  pressao: "pressao",
  temperaturaUmidade: "temperaturaUmidade",
  recuperacao: "recuperacaoParticulas",
  particulasViaveis: "particulasViaveis",
  gasesNitrogenio: "gasesNitrogenio",
  teorOleo: "teorOleo",
  contaminantesGasosos: "contaminantesGasosos",
  microbiologiaAr: "microbiologiaAr",
  dioxidoCarbono: "dioxidoCarbono",
  parametrosFisicosAr: "parametrosFisicosAr",
  materialParticulado: "materialParticulado",
});

// Quebra o texto em até 5 linhas de ~100 caracteres (por palavra); o excedente vai para a última.
function linhasDeObservacao(texto) {
  const linhas = [];
  for (const paragrafo of valorTexto(texto).split(/\r?\n/)) {
    let atual = "";
    for (const palavra of paragrafo.split(/\s+/).filter(Boolean)) {
      if (atual && (atual.length + 1 + palavra.length) > CARACTERES_POR_LINHA_OBSERVACAO) {
        linhas.push(atual);
        atual = palavra;
      } else {
        atual = atual ? `${atual} ${palavra}` : palavra;
      }
    }
    if (atual) linhas.push(atual);
  }
  const excedente = linhas.splice(LINHAS_OBSERVACAO - 1).join(" ");
  if (excedente) linhas.push(excedente);
  while (linhas.length < LINHAS_OBSERVACAO) linhas.push("");
  return linhas;
}

// Troca cada condição `ens_<anexo>` visível por um objeto com as observações daquele ensaio, para
// que {obs_N} dentro do bloco do anexo resolva só as observações do próprio ensaio.
function aplicarObservacoesPorAnexo(dados, resultadosEnsaios) {
  const resultados = listaNormalizada(resultadosEnsaios);
  for (const [anexo, ensaioTipo] of Object.entries(ENSAIO_POR_ANEXO)) {
    const chave = `ens_${anexo}`;
    if (dados[chave] !== true) continue;
    const observacoes = [...new Set(resultados
      .filter((resultado) => resultado && resultado.ensaioTipo === ensaioTipo)
      .map((resultado) => valorTexto(resultado.observacoes))
      .filter(Boolean))].join("\n");
    const linhas = linhasDeObservacao(observacoes);
    if (!observacoes) linhas[0] = "-";
    dados[chave] = Object.fromEntries(linhas.map((linha, indice) => [`obs_${indice + 1}`, linha]));
  }
  return dados;
}

// Código do relatório no padrão da cliente ({CODIGO SEQUENCIAL}): CCR-<MÊS><AA>-<NNN>, ex.: CCR-DEZ26-001.
// A sequência recomeça em 001 a cada mês. O código é atribuído na primeira emissão (index.js,
// garantirCodigoRelatorio) e gravado em projeto.codigoRelatorio, então não muda ao reemitir.
const MESES_CODIGO = ["JAN", "FEV", "MAR", "ABR", "MAI", "JUN", "JUL", "AGO", "SET", "OUT", "NOV", "DEZ"];

function mesDeBrasilia(data = new Date()) {
  const partes = Object.fromEntries(new Intl.DateTimeFormat("en-GB", {
    timeZone: "America/Sao_Paulo", year: "numeric", month: "2-digit",
  }).formatToParts(data).map((parte) => [parte.type, parte.value]));
  return { ano: Number(partes.year), mes: Number(partes.month) };
}

/// Chave do contador mensal, ex.: "2026-12".
function chaveMesDoCodigo(data = new Date()) {
  const { ano, mes } = mesDeBrasilia(data);
  return `${ano}-${String(mes).padStart(2, "0")}`;
}

function formatarCodigoRelatorio(sequencia, data = new Date()) {
  const { ano, mes } = mesDeBrasilia(data);
  return `CCR-${MESES_CODIGO[mes - 1]}${String(ano).slice(-2)}-${String(sequencia).padStart(3, "0")}`;
}

// Projetos sem código atribuído (antes da primeira emissão ou anteriores ao padrão CCR) mantêm o formato
// antigo: CNPJ (só dígitos) + data e hora de criação em Brasília, ex.: 12345678000199-20261108-1430.
function codigoSequencial(projeto = {}) {
  const atribuido = valorTexto(projeto.codigoRelatorio);
  if (atribuido) return atribuido;
  const cnpj = valorTexto(projeto.cnpjEmpresa).replace(/\D/g, "");
  const doId = /^PRJ-(\d+)$/.exec(valorTexto(projeto.id));
  const instante = doId ? Number(doId[1]) : Date.parse(valorTexto(projeto.dataCriacao));
  if (!cnpj || !Number.isFinite(instante)) return valorTexto(projeto.id);
  const partes = Object.fromEntries(new Intl.DateTimeFormat("en-GB", {
    timeZone: "America/Sao_Paulo",
    year: "numeric", month: "2-digit", day: "2-digit",
    hour: "2-digit", minute: "2-digit", hourCycle: "h23",
  }).formatToParts(new Date(instante)).map((parte) => [parte.type, parte.value]));
  return `${cnpj}-${partes.year}${partes.month}${partes.day}-${partes.hour}${partes.minute}`;
}

// Nome de quem acompanhou os testes pela empresa atendida ({ACOMPANHANTE}), informado pelo técnico em
// campo: última entrada "acompanhante" do histórico do projeto.
function acompanhanteDoHistorico(historico) {
  const entradas = listaNormalizada(historico).filter((entrada) => entrada && entrada.campo === "acompanhante");
  return entradas.length ? valorTexto(entradas[entradas.length - 1].valorNovo) : "";
}

module.exports = {
  acompanhanteDoHistorico,
  ANEXOS_MODELO,
  ANEXOS_PESAGEM,
  LINHAS_OBSERVACAO,
  aplicarMesclagemVertical,
  aplicarObservacoesPorAnexo,
  ENSAIO_POR_SUFIXO,
  codigoSequencial,
  chaveMesDoCodigo,
  formatarCodigoRelatorio,
  condicoesDoModelo,
  ARQUIVOS_DE_TEMPLATE,
  templateIdParaProjeto,
  condicoesDeEnsaios,
  condicoesDePesagem,
  linhasDeObservacao,
  instrumentosUtilizados,
  normalizarTagsTemplate,
  placeholdersDeResultados,
};
