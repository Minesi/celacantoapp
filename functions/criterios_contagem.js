// Estados de medição (repouso/operação) e limites da Contagem de Partículas por classificação.
// Graus A–D: IN 35/2019 (ANVISA). ISO 5–8: ISO 14644-1 (mesmo limite nos dois estados).
// Espelho de lib/criterios_contagem.dart.

const REPOUSO = "repouso";
const OPERACAO = "operacao";
// Ruído sem separação por estado (ex.: Capela de Exaustão); espelha EstadosMedicao.unico.
const SEM_ESTADO = "unico";
const ENSAIOS_POR_ESTADO = new Set(["contagemParticulas", "nivelRuido"]);

// [0,5 µm, 5 µm] em partículas/m³; null = não definido pela norma.
const LIMITES = Object.freeze({
  "Grau A": { repouso: [3520, 20], operacao: [3520, 20] },
  "Grau B": { repouso: [3520, 29], operacao: [352000, 2930] },
  "Grau C": { repouso: [352000, 2930], operacao: [3520000, 29300] },
  "Grau D": { repouso: [3520000, 29300], operacao: [null, null] },
  "ISO 5": { repouso: [3520, null], operacao: [3520, null] },
  "ISO 6": { repouso: [35200, 293], operacao: [35200, 293] },
  "ISO 7": { repouso: [352000, 2930], operacao: [352000, 2930] },
  "ISO 8": { repouso: [3520000, 29300], operacao: [3520000, 29300] },
});

function texto(valor) {
  return valor === null || valor === undefined ? "" : String(valor).trim();
}

function configDoEnsaio(sala, tipo) {
  const config = sala && sala.configEnsaios;
  const mapa = typeof config === "string" ? (() => { try { return JSON.parse(config); } catch (_) { return {}; } })() : config;
  return (mapa && mapa[tipo]) || {};
}

function rotuloEstado(estado) {
  return estado === OPERACAO ? "Operação" : "Repouso";
}

/// Estados medidos conforme a elaboração; sem escolha, os dois. Ensaios sem estado: [""].
function estadosDoEnsaio(sala, tipo) {
  if (!ENSAIOS_POR_ESTADO.has(tipo)) return [""];
  const escolha = texto(configDoEnsaio(sala, tipo).estado);
  if (escolha === SEM_ESTADO) return [""];
  if (escolha === REPOUSO) return [REPOUSO];
  if (escolha === OPERACAO) return [OPERACAO];
  return [REPOUSO, OPERACAO];
}

function limitesDaClassificacao(classe, estado) {
  const par = LIMITES[classe] && LIMITES[classe][estado];
  return par ? { max05: par[0], max5: par[1] } : { max05: null, max5: null };
}

function ehEquipamento(sala) {
  return !texto(sala && sala.handlingUnitId) && !(Array.isArray(sala && sala.filtros) && sala.filtros.length);
}

/// Classificação do estado: a escolhida na elaboração; sem escolha, o grau da sala (HVAC).
function classificacaoDoEstado(sala, estado) {
  const escolhida = texto(configDoEnsaio(sala, "contagemParticulas")[`classe_${estado}`]);
  if (escolhida) return escolhida;
  const grau = texto(sala && sala.grau).toUpperCase();
  return grau && !ehEquipamento(sala) ? `Grau ${grau}` : "";
}

function numero(valor) {
  const convertido = Number.parseFloat(texto(valor).replace(/\./g, "").replace(",", "."));
  return Number.isFinite(convertido) ? convertido : null;
}

/// Limites do estado: digitados na elaboração ou os da classificação.
function criteriosDoEstado(sala, estado) {
  const config = configDoEnsaio(sala, "contagemParticulas");
  const padrao = limitesDaClassificacao(classificacaoDoEstado(sala, estado), estado);
  const escolher = (campo, valorPadrao) => numero(config[`${campo}_${estado}`]) ?? valorPadrao;
  return {
    classe: classificacaoDoEstado(sala, estado),
    max05: escolher("criterioMax", padrao.max05),
    max5: escolher("criterioMax5um", padrao.max5),
  };
}

module.exports = {
  LIMITES,
  OPERACAO,
  REPOUSO,
  criteriosDoEstado,
  estadosDoEnsaio,
  limitesDaClassificacao,
  rotuloEstado,
};
