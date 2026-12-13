// functions/anexo_fotos.js
// Os modelos Word do cliente não têm lugar para fotos. Depois de preenchido o modelo, este módulo
// acrescenta ao fim do documento um anexo "REGISTRO FOTOGRÁFICO" com as fotos de evidência e as
// fotos das leituras por OCR (prova do valor), já embutidas no .docx.
const { tamanhoDaImagem } = require("./relatorio_docx");

const EMU_POR_CM = 360000;
const LARGURA_MAX_EMU = 15 * EMU_POR_CM;
const ALTURA_MAX_EMU = 10 * EMU_POR_CM;
const REL_IMAGEM = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/image";

function escaparXml(texto) {
  return String(texto ?? "")
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
}

function texto(valor) {
  return valor === null || valor === undefined ? "" : String(valor).trim();
}

function dadosDe(resultado) {
  const dados = resultado && resultado.dados;
  if (dados && typeof dados === "object") return dados;
  if (typeof dados === "string") {
    try { return JSON.parse(dados) || {}; } catch (_) { return {}; }
  }
  return {};
}

// Junta as fotos do projeto, sem repetir a mesma URL. Cada item: { url, legenda }.
function coletarFotos({ resultadosEnsaios = [], pontosLeitura = [], paralelismo = {}, nomeEnsaio = (t) => t, nomeSala = () => "" } = {}) {
  const vistas = new Set();
  const fotos = [];
  const adicionar = (url, legenda) => {
    const endereco = texto(url);
    // Foto que ficou só no aparelho (local://) não tem como entrar no relatório.
    if (!/^https:\/\//i.test(endereco) || vistas.has(endereco)) return;
    vistas.add(endereco);
    fotos.push({ url: endereco, legenda });
  };
  const rotulo = (tipo, salaId) => [nomeEnsaio(texto(tipo)), nomeSala(texto(salaId))].filter(Boolean).join(" – ");

  for (const resultado of Array.isArray(resultadosEnsaios) ? resultadosEnsaios : []) {
    if (!resultado) continue;
    const dados = dadosDe(resultado);
    const base = rotulo(resultado.ensaioTipo, resultado.salaId);
    adicionar(dados.foto || dados.fotoEvidenciaUrl, `${base} – evidência`);
    for (const fotoOcr of Array.isArray(dados.fotosOcr) ? dados.fotosOcr : []) {
      if (!fotoOcr) continue;
      const ponto = texto(fotoOcr.numeroPonto);
      const valor = texto(fotoOcr.valor);
      const detalhe = [ponto && `ponto ${ponto}`, valor && `valor lido ${valor}`].filter(Boolean).join(", ");
      adicionar(fotoOcr.url, `${base} – leitura do instrumento${detalhe ? ` (${detalhe})` : ""}`);
    }
  }
  for (const ponto of Array.isArray(pontosLeitura) ? pontosLeitura : []) {
    if (!ponto) continue;
    adicionar(ponto.fotoEvidenciaUrl, `${rotulo(ponto.ensaioTipo, ponto.salaId)} – evidência`);
  }
  if (paralelismo && paralelismo.fotoUrl) adicionar(paralelismo.fotoUrl, `${nomeEnsaio("paralelismoFluxo")} – evidência`);
  return fotos;
}

function tamanhoEmu(largura, altura) {
  const proporcao = largura > 0 && altura > 0 ? altura / largura : 0.75;
  let cx = LARGURA_MAX_EMU;
  let cy = Math.round(cx * proporcao);
  if (cy > ALTURA_MAX_EMU) {
    cy = ALTURA_MAX_EMU;
    cx = Math.round(cy / proporcao);
  }
  return { cx, cy };
}

function paragrafoTexto(conteudo, { negrito = false, centralizado = false, quebraAntes = false } = {}) {
  const pPr = `<w:pPr>${quebraAntes ? "<w:pageBreakBefore/>" : ""}${centralizado ? '<w:jc w:val="center"/>' : ""}<w:spacing w:before="120" w:after="120"/></w:pPr>`;
  const rPr = negrito ? "<w:rPr><w:b/></w:rPr>" : "";
  return `<w:p>${pPr}<w:r>${rPr}<w:t xml:space="preserve">${escaparXml(conteudo)}</w:t></w:r></w:p>`;
}

function paragrafoImagem(relId, idDesenho, { cx, cy }, nome) {
  return `<w:p><w:pPr><w:keepNext/><w:jc w:val="center"/></w:pPr><w:r><w:drawing>`
    + `<wp:inline distT="0" distB="0" distL="0" distR="0"><wp:extent cx="${cx}" cy="${cy}"/>`
    + `<wp:docPr id="${idDesenho}" name="${escaparXml(nome)}"/>`
    + `<wp:cNvGraphicFramePr><a:graphicFrameLocks xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" noChangeAspect="1"/></wp:cNvGraphicFramePr>`
    + `<a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">`
    + `<pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">`
    + `<pic:nvPicPr><pic:cNvPr id="${idDesenho}" name="${escaparXml(nome)}"/><pic:cNvPicPr/></pic:nvPicPr>`
    + `<pic:blipFill><a:blip r:embed="${relId}"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>`
    + `<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="${cx}" cy="${cy}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>`
    + `</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>`;
}

function garantirNamespaces(documento) {
  const faltantes = [
    ["xmlns:wp", "http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"],
    ["xmlns:r", "http://schemas.openxmlformats.org/officeDocument/2006/relationships"],
  ].filter(([nome]) => !new RegExp(`<w:document[^>]*\\s${nome}=`).test(documento));
  if (!faltantes.length) return documento;
  return documento.replace(/<w:document\b/, `<w:document ${faltantes.map(([n, v]) => `${n}="${v}"`).join(" ")}`);
}

// imagens: [{ buffer, legenda }]. Modifica o zip (PizZip) do documento já preenchido.
function anexarFotosAoZip(zip, imagens, { titulo = "REGISTRO FOTOGRÁFICO" } = {}) {
  const validas = (imagens || [])
    .map((imagem) => ({ ...imagem, info: imagem && imagem.buffer ? tamanhoDaImagem(imagem.buffer) : null }))
    .filter((imagem) => imagem.info);
  if (!validas.length) return 0;

  const caminhoRels = "word/_rels/document.xml.rels";
  let rels = zip.file(caminhoRels).asText();
  let tipos = zip.file("[Content_Types].xml").asText();
  let documento = garantirNamespaces(zip.file("word/document.xml").asText());

  const idsUsados = new Set([...rels.matchAll(/Id="([^"]+)"/g)].map((m) => m[1]));
  const desenhosUsados = [...documento.matchAll(/<wp:docPr[^>]*\sid="(\d+)"/g)].map((m) => Number(m[1]));
  let proximoDesenho = Math.max(1000, ...desenhosUsados) + 1;
  let indice = 0;
  const novoRelId = () => {
    let id;
    do { id = `rIdFoto${++indice}`; } while (idsUsados.has(id));
    idsUsados.add(id);
    return id;
  };

  const blocos = [paragrafoTexto(titulo, { negrito: true, centralizado: true, quebraAntes: true })];
  validas.forEach((imagem, posicao) => {
    const extensao = imagem.info.tipo === "png" ? "png" : "jpeg";
    const nomeArquivo = `foto_anexo_${Date.now()}_${posicao + 1}.${extensao}`;
    zip.file(`word/media/${nomeArquivo}`, imagem.buffer);
    const relId = novoRelId();
    rels = rels.replace("</Relationships>", `<Relationship Id="${relId}" Type="${REL_IMAGEM}" Target="media/${nomeArquivo}"/></Relationships>`);
    if (!new RegExp(`Extension="${extensao}"`, "i").test(tipos)) {
      tipos = tipos.replace("</Types>", `<Default Extension="${extensao}" ContentType="image/${extensao}"/></Types>`);
    }
    blocos.push(paragrafoImagem(relId, proximoDesenho++, tamanhoEmu(imagem.info.largura, imagem.info.altura), `Foto ${posicao + 1}`));
    blocos.push(paragrafoTexto(`Foto ${posicao + 1}: ${imagem.legenda || ""}`.trim(), { centralizado: true }));
  });

  // Entra antes da última seção (sectPr do corpo), para herdar cabeçalho e rodapé do modelo.
  const posicaoSecao = documento.lastIndexOf("<w:sectPr");
  const fimCorpo = documento.lastIndexOf("</w:body>");
  const ponto = posicaoSecao > -1 && posicaoSecao < fimCorpo ? posicaoSecao : fimCorpo;
  documento = documento.slice(0, ponto) + blocos.join("") + documento.slice(ponto);

  zip.file("word/document.xml", documento);
  zip.file(caminhoRels, rels);
  zip.file("[Content_Types].xml", tipos);
  return validas.length;
}

module.exports = { coletarFotos, anexarFotosAoZip, tamanhoEmu };
