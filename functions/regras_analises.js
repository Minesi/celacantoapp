// Ensaios por análise (Nitrogênio, Ar Comprimido e Ar Climatizado): pontos de amostragem definidos na
// elaboração (configEnsaios.equipamento.pontosAmostragem) × parâmetros escolhidos em cada ensaio
// (configEnsaios[<ensaio>].parametros). Espelho de lib/regras_analises.dart (mudar os dois juntos).

const CHAVE_RELACAO_IE = "relacaoIE";
const CHAVE_FUNGOS = "fungos";

const p = (chave, nome, extra = {}) => Object.freeze({
  chave, nome, unidade: "", minimo: "", maximo: "", maximoEstrito: false, qualitativo: false, esperado: "",
  informativo: false, calculado: false, noPontoExterno: false,
  referenciaNoExterno: false, naoAplicavel: false, ...extra,
});

// Parâmetros de cada ensaio, na ordem do relatório do cliente, com o critério padrão.
const PARAMETROS_PADRAO = Object.freeze({
  // Nitrogênio (CCR-OUT26-002): todos informativos.
  particulasViaveis: [
    p("bacterias", "Bactérias", { unidade: "UFC/m³", informativo: true }),
    p(CHAVE_FUNGOS, "Fungos", { unidade: "UFC/m³", informativo: true }),
  ],
  gasesNitrogenio: [
    p("oxigenio", "Oxigênio", { unidade: "ppm", informativo: true }),
    p("monoxidoCarbono", "Monóxido de Carbono", { unidade: "ppm", informativo: true }),
    p("dioxidoCarbono", "Dióxido de Carbono", { unidade: "ppm", informativo: true }),
    p("pureza", "Pureza de Nitrogênio", { unidade: "%", informativo: true }),
    p("odor", "Odor", { qualitativo: true, informativo: true }),
    p("cor", "Cor", { qualitativo: true, informativo: true }),
  ],
  // Ar Comprimido (CCR-OUT26-108): ISO 8573-2 e ISO 8573-6.
  teorOleo: [p("oleo", "Teor de Óleo", { unidade: "mg/m³", maximo: "0,1" })],
  contaminantesGasosos: [
    p("oxigenio", "Oxigênio", { unidade: "%", minimo: "19,5", maximo: "23,5" }),
    p("hidrocarbonetos", "Hidrocarbonetos", { unidade: "ppm", maximo: "3" }),
    p("dioxidoEnxofre", "Dióxido de Enxofre", { unidade: "ppm", maximo: "1" }),
    p("monoxidoNitrogenio", "Monóxido de Nitrogênio", { unidade: "ppm", maximo: "2" }),
    p("dioxidoNitrogenio", "Dióxido de Nitrogênio", { unidade: "ppm", maximo: "2" }),
    p("enxofreTotal", "Enxofre Total", { unidade: "ppm", maximo: "1" }),
    p("sulfetoHidrogenio", "Sulfeto de Hidrogênio", { unidade: "ppm", maximo: "5" }),
    p("monoxidoCarbono", "Monóxido de Carbono", { unidade: "ppm", maximo: "500" }),
    p("dioxidoCarbono", "Dióxido de Carbono", { unidade: "ppm", maximo: "500" }),
  ],
  // Ar Climatizado (CCR-NOV26-057): ABNT NBR 17037:2023.
  microbiologiaAr: [
    p(CHAVE_FUNGOS, "Fungos", { unidade: "UFC/m³", maximo: "750", noPontoExterno: true, referenciaNoExterno: true }),
    p(CHAVE_RELACAO_IE, "Relação Interno/Externo (I/E)", { maximo: "1,5", maximoEstrito: true, calculado: true }),
    p("bacterias", "Bactérias Mesófilas", { unidade: "UFC/m³", maximo: "500" }),
    p("fungosPatogenicos", "Fungos Patogênicos e Toxigênicos", { qualitativo: true, informativo: true }),
  ],
  dioxidoCarbono: [p("co2", "Dióxido de Carbono (CO₂)", { unidade: "ppm", maximo: "700", noPontoExterno: true })],
  parametrosFisicosAr: [
    p("temperatura", "Temperatura do Ar", { unidade: "°C", minimo: "21", maximo: "26" }),
    p("umidade", "Umidade Relativa do Ar", { unidade: "%", minimo: "35", maximo: "65" }),
    p("velocidade", "Velocidade do Ar", { unidade: "m/s", maximo: "0,20" }),
  ],
  materialParticulado: [
    p("pm10", "Particulado PM10", { unidade: "µg/m³", maximo: "50" }),
    p("pm25", "Particulado PM2,5", { unidade: "µg/m³", maximo: "25" }),
  ],
});

const texto = (valor) => (valor === null || valor === undefined ? "" : String(valor).trim());

function lista(valor) {
  if (Array.isArray(valor)) return valor;
  if (typeof valor !== "string" || !valor.trim()) return [];
  try {
    const convertido = JSON.parse(valor);
    return Array.isArray(convertido) ? convertido : [];
  } catch (_) {
    return [];
  }
}

const ehAnalise = (tipo) => Object.prototype.hasOwnProperty.call(PARAMETROS_PADRAO, tipo);

function configDe(sala, chave) {
  const config = sala && sala.configEnsaios;
  return (config && config[chave]) || {};
}

function pontosDeAmostragem(sala) {
  return lista(configDe(sala, "equipamento").pontosAmostragem)
    .filter((item) => item && typeof item === "object")
    .map((item) => ({ ponto: texto(item.ponto), amostra: texto(item.amostra), externo: item.externo === true }));
}

// Parâmetros escolhidos na elaboração (todos do catálogo quando não há escolha gravada).
function parametrosDoEnsaio(sala, tipo) {
  const catalogo = PARAMETROS_PADRAO[tipo] || [];
  const escolhidos = configDe(sala, tipo).parametros;
  if (!Array.isArray(escolhidos)) return catalogo;
  const porChave = new Map(escolhidos.filter((item) => item && typeof item === "object").map((item) => [texto(item.chave), item]));
  return catalogo.filter((parametro) => porChave.has(parametro.chave)).map((parametro) => {
    const config = porChave.get(parametro.chave);
    const ouPadrao = (campo) => (config[campo] === undefined || config[campo] === null ? parametro[campo] : texto(config[campo]));
    return {
      ...parametro,
      minimo: ouPadrao("minimo"),
      maximo: ouPadrao("maximo"),
      esperado: ouPadrao("esperado"),
      informativo: typeof config.informativo === "boolean" ? config.informativo : parametro.informativo,
    };
  });
}

// Parâmetro como avaliado no ponto: no externo, o de referência da I/E fica sem critério ("N/A").
const parametroNoPonto = (parametro, ponto) => (
  ponto.externo && parametro.referenciaNoExterno ? { ...parametro, naoAplicavel: true } : parametro);

// Valores digitados em campo, ponto a ponto (o ponto externo só mede os parâmetros marcados para ele).
function celulasDoEnsaio(sala, tipo) {
  const parametros = parametrosDoEnsaio(sala, tipo).filter((parametro) => !parametro.calculado);
  return pontosDeAmostragem(sala).flatMap((ponto, indicePonto) => parametros
    .filter((parametro) => !ponto.externo || parametro.noPontoExterno)
    .map((parametro) => ({ indicePonto, ponto, parametro: parametroNoPonto(parametro, ponto) })));
}

const rotuloDoParametro = (parametro) => (parametro.unidade ? `${parametro.nome} (${parametro.unidade})` : parametro.nome);
const rotuloDaCelula = (celula) => `${celula.ponto.ponto} — ${rotuloDoParametro(celula.parametro)}`;

const normalizar = (valor) => texto(valor).toLowerCase().replace(/\s+/g, " ");

// Número de um resultado de laboratório: "<1" = 1, "≤ 0,58 ppm" = 0,58, "99,99%" = 99,99.
function numeroDaAnalise(valor) {
  const achado = /-?\d+(?:[.,]\d+)?/.exec(texto(valor));
  return achado ? Number(achado[0].replace(",", ".")) : null;
}

const semCriterio = (parametro) => parametro.naoAplicavel || parametro.informativo
  || (parametro.qualitativo ? !parametro.esperado : !parametro.minimo && !parametro.maximo);

function textoDoCriterio(parametro) {
  if (parametro.naoAplicavel) return "N/A";
  if (semCriterio(parametro)) return "Informativo";
  if (parametro.qualitativo) return parametro.esperado;
  const sufixo = parametro.unidade ? ` ${parametro.unidade}` : "";
  const limite = (valor) => valor.replace(/\./g, ",");
  if (parametro.minimo && parametro.maximo) return `${limite(parametro.minimo)} a ${limite(parametro.maximo)}${sufixo}`;
  if (parametro.maximo) return `${parametro.maximoEstrito ? "<" : "≤"} ${limite(parametro.maximo)}${sufixo}`;
  return `≥ ${limite(parametro.minimo)}${sufixo}`;
}

// true/false conforme o critério; null sem critério ou sem valor numérico.
function conformeDoParametro(parametro, valor) {
  if (semCriterio(parametro) || !texto(valor)) return null;
  if (parametro.qualitativo) return normalizar(valor) === normalizar(parametro.esperado);
  const numero = numeroDaAnalise(valor);
  if (numero === null) return null;
  const minimo = numeroDaAnalise(parametro.minimo);
  const maximo = numeroDaAnalise(parametro.maximo);
  if (minimo !== null && numero < minimo) return false;
  if (maximo !== null && (parametro.maximoEstrito ? numero >= maximo : numero > maximo)) return false;
  return true;
}

// Fungos do ponto ÷ fungos do ponto externo, cortado em duas casas como no relatório da cliente
// (14 ÷ 32 = 0,43); null sem os dois valores ou com externo zero.
function relacaoIE(fungosPonto, fungosExterno) {
  const interno = numeroDaAnalise(fungosPonto);
  const externo = numeroDaAnalise(fungosExterno);
  return interno === null || externo === null || externo === 0
    ? null
    : Math.floor((interno / externo) * 100 + 1e-9) / 100;
}

module.exports = {
  CHAVE_FUNGOS,
  CHAVE_RELACAO_IE,
  PARAMETROS_PADRAO,
  celulasDoEnsaio,
  conformeDoParametro,
  ehAnalise,
  numeroDaAnalise,
  parametrosDoEnsaio,
  pontosDeAmostragem,
  relacaoIE,
  rotuloDaCelula,
  rotuloDoParametro,
  textoDoCriterio,
};
