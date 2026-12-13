const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");
const PizZip = require("pizzip");
const { coletarFotos, anexarFotosAoZip, tamanhoEmu } = require("./anexo_fotos");

function crc32(buf) {
  let c, crc = 0xffffffff;
  for (let n = 0; n < buf.length; n++) {
    c = (crc ^ buf[n]) & 0xff;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    crc = (crc >>> 8) ^ c;
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function pngDeTeste(largura, altura) {
  const bloco = (tipo, dados) => {
    const tamanho = Buffer.alloc(4); tamanho.writeUInt32BE(dados.length);
    const corpo = Buffer.concat([Buffer.from(tipo), dados]);
    const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(corpo));
    return Buffer.concat([tamanho, corpo, crc]);
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(largura, 0); ihdr.writeUInt32BE(altura, 4);
  ihdr[8] = 8; ihdr[9] = 2;
  const linhas = Buffer.alloc((largura * 3 + 1) * altura, 0x80);
  for (let y = 0; y < altura; y++) linhas[y * (largura * 3 + 1)] = 0;
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    bloco("IHDR", ihdr), bloco("IDAT", zlib.deflateSync(linhas)), bloco("IEND", Buffer.alloc(0)),
  ]);
}

test("coletarFotos junta evidencias e fotos do OCR sem repetir", () => {
  const fotos = coletarFotos({
    resultadosEnsaios: [{
      ensaioTipo: "contagemParticulas",
      salaId: "S1",
      dados: { foto: "https://x/1.jpg", fotosOcr: [{ url: "https://x/2.jpg", numeroPonto: 3, valor: "0.52" }] },
    }],
    pontosLeitura: [
      { ensaioTipo: "contagemParticulas", salaId: "S1", fotoEvidenciaUrl: "https://x/1.jpg" },
      { ensaioTipo: "contagemParticulas", salaId: "S1", fotoEvidenciaUrl: "local:///data/foto.jpg" },
    ],
    nomeEnsaio: () => "Contagem",
    nomeSala: () => "Sala A",
  });
  assert.equal(fotos.length, 2);
  assert.equal(fotos[0].legenda, "Contagem – Sala A – evidência");
  assert.equal(fotos[1].legenda, "Contagem – Sala A – leitura do instrumento (ponto 3, valor lido 0.52)");
});

test("tamanhoEmu respeita largura e altura maximas", () => {
  assert.deepEqual(tamanhoEmu(400, 300), { cx: 4800000, cy: 3600000 });
  assert.deepEqual(tamanhoEmu(800, 300), { cx: 5400000, cy: 2025000 });
  const retrato = tamanhoEmu(300, 400);
  assert.equal(retrato.cy, 3600000);
  assert.ok(retrato.cx < retrato.cy);
});

test("anexarFotosAoZip embute as fotos no modelo do cliente", () => {
  const zip = new PizZip(fs.readFileSync(path.join(__dirname, "templates", "fluxo_laminar.docx")));
  const anexadas = anexarFotosAoZip(zip, [
    { buffer: pngDeTeste(40, 30), legenda: "Contagem – Sala A" },
    { buffer: Buffer.from("nao e imagem"), legenda: "ignorada" },
  ]);
  assert.equal(anexadas, 1);
  const documento = zip.file("word/document.xml").asText();
  assert.match(documento, /REGISTRO FOTOGRÁFICO/);
  assert.match(documento, /Foto 1: Contagem – Sala A/);
  const rel = /<Relationship Id="(rIdFoto\d+)"[^>]*Target="media\/(foto_anexo_[^"]+\.png)"/.exec(zip.file("word/_rels/document.xml.rels").asText());
  assert.ok(rel);
  assert.ok(documento.includes(`r:embed="${rel[1]}"`));
  assert.ok(zip.file(`word/media/${rel[2]}`));
  assert.match(zip.file("[Content_Types].xml").asText(), /Extension="png"/i);
  assert.ok(documento.indexOf("REGISTRO FOTOGRÁFICO") < documento.lastIndexOf("<w:sectPr"));
});

test("sem fotos o documento fica como estava", () => {
  const zip = new PizZip(fs.readFileSync(path.join(__dirname, "templates", "capela_de_exausto.docx")));
  const antes = zip.file("word/document.xml").asText();
  assert.equal(anexarFotosAoZip(zip, []), 0);
  assert.equal(zip.file("word/document.xml").asText(), antes);
});
