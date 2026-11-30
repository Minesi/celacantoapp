"""Gera um .docx a partir de um manual em Markdown (com as imagens).

Uso (na raiz do projeto):
  python scripts/gerar_manual_docx.py                      # docs/Manual_Utilizacao_Completo.md
  python scripts/gerar_manual_docx.py docs/OUTRO_MANUAL.md # gera docs/OUTRO_MANUAL.docx
Requer: pip install python-docx
"""
import re
import sys
from pathlib import Path

from docx import Document
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt, RGBColor

RAIZ = Path(__file__).resolve().parent.parent
ORIGEM = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else RAIZ / 'docs' / 'Manual_Utilizacao_Completo.md'
DESTINO = ORIGEM.with_suffix('.docx')
AZUL = RGBColor(0x0B, 0x53, 0x94)
LARGURA_IMAGEM = Cm(16)


def texto_inline(paragrafo, texto):
    """Escreve **negrito**, `código` e links [texto](url) (só o texto) num parágrafo."""
    texto = re.sub(r'\[([^\]]+)\]\([^)]+\)', r'\1', texto)
    for parte in re.split(r'(\*\*[^*]+\*\*|`[^`]+`)', texto):
        if not parte:
            continue
        if parte.startswith('**'):
            paragrafo.add_run(parte[2:-2]).bold = True
        elif parte.startswith('`'):
            run = paragrafo.add_run(parte[1:-1])
            run.font.name = 'Consolas'
        else:
            paragrafo.add_run(parte.replace('*', ''))


def sombrear(celula, cor):
    propriedades = celula._tc.get_or_add_tcPr()
    sombra = OxmlElement('w:shd')
    sombra.set(qn('w:val'), 'clear')
    sombra.set(qn('w:fill'), cor)
    propriedades.append(sombra)


def tabela(doc, linhas):
    celulas = [[c.strip() for c in l.strip().strip('|').split('|')] for l in linhas]
    celulas = [l for l in celulas if not all(re.fullmatch(r':?-+:?', c) for c in l)]
    imagens = all(re.fullmatch(r'!\[.*\]\(.*\)', c) for c in celulas[-1])
    t = doc.add_table(rows=len(celulas), cols=len(celulas[0]))
    t.style = 'Table Grid'
    for i, linha in enumerate(celulas):
        for j, valor in enumerate(linha):
            celula = t.cell(i, j)
            paragrafo = celula.paragraphs[0]
            m = re.fullmatch(r'!\[.*\]\((.*)\)', valor)
            if m:
                paragrafo.alignment = WD_ALIGN_PARAGRAPH.CENTER
                paragrafo.add_run().add_picture(str(ORIGEM.parent / m.group(1)), width=Cm(7.5))
                continue
            texto_inline(paragrafo, valor)
            if i == 0:
                sombrear(celula, 'DCE8F5')
                for run in paragrafo.runs:
                    run.bold = True
            if valor == '✔':
                paragrafo.alignment = WD_ALIGN_PARAGRAPH.CENTER
    if not imagens:
        for linha in t.rows:
            for celula in linha.cells:
                for p in celula.paragraphs:
                    for run in p.runs:
                        run.font.size = Pt(9.5)
    doc.add_paragraph()


def main():
    doc = Document()
    estilo = doc.styles['Normal']
    estilo.font.name = 'Calibri'
    estilo.font.size = Pt(11)
    for secao in doc.sections:
        secao.left_margin = secao.right_margin = Cm(2.2)
        secao.top_margin = secao.bottom_margin = Cm(2)
    for nivel in (1, 2, 3):
        doc.styles[f'Heading {nivel}'].font.color.rgb = AZUL

    linhas = ORIGEM.read_text(encoding='utf-8').splitlines()
    # Manuais com fotos ficam melhores com cada capítulo numa página nova; os curtos, corridos.
    quebrar_paginas = any(l.strip().startswith('![') for l in linhas)
    i = 0
    pular_sumario = False
    while i < len(linhas):
        linha = linhas[i]
        if linha.startswith('## Sumário'):
            pular_sumario = True
            i += 1
            continue
        if pular_sumario:
            # O sumário em Markdown tem links internos; no Word ele é omitido.
            if linha.strip() == '---':
                pular_sumario = False
            i += 1
            continue
        if linha.startswith('|'):
            bloco = []
            while i < len(linhas) and linhas[i].startswith('|'):
                bloco.append(linhas[i])
                i += 1
            tabela(doc, bloco)
            continue
        m = re.match(r'^(#{1,3}) (.*)', linha)
        imagem = re.fullmatch(r'!\[(.*)\]\((.*)\)', linha.strip())
        if m:
            nivel = len(m.group(1))
            if nivel == 1:
                titulo = doc.add_heading(m.group(2), 0)
                titulo.alignment = WD_ALIGN_PARAGRAPH.CENTER
            else:
                if quebrar_paginas and nivel == 2 and not m.group(2).startswith('1.'):
                    doc.add_page_break()
                doc.add_heading(m.group(2), nivel - 1)
        elif imagem:
            p = doc.add_paragraph()
            p.alignment = WD_ALIGN_PARAGRAPH.CENTER
            p.add_run().add_picture(str(ORIGEM.parent / imagem.group(2)), width=LARGURA_IMAGEM)
            legenda = doc.add_paragraph(imagem.group(1))
            legenda.alignment = WD_ALIGN_PARAGRAPH.CENTER
            legenda.runs[0].italic = True
            legenda.runs[0].font.size = Pt(9)
        elif linha.startswith('> '):
            p = doc.add_paragraph()
            p.paragraph_format.left_indent = Cm(0.8)
            texto_inline(p, linha[2:])
            for run in p.runs:
                run.font.color.rgb = RGBColor(0x45, 0x5A, 0x64)
        elif re.match(r'^\s*[-*] ', linha):
            texto_inline(doc.add_paragraph(style='List Bullet'), re.sub(r'^\s*[-*] ', '', linha))
        elif re.match(r'^\d+\. ', linha):
            texto = re.sub(r'^\d+\. ', '', linha)
            while i + 1 < len(linhas) and linhas[i + 1].startswith('   ') and linhas[i + 1].strip():
                i += 1
                texto += ' ' + linhas[i].strip()
            texto_inline(doc.add_paragraph(style='List Number'), texto)
        elif linha.strip() in ('', '---'):
            pass
        else:
            texto = linha
            while i + 1 < len(linhas) and linhas[i + 1].strip() and not re.match(r'^(#|\||!|>|\s*[-*] |\d+\. |---)', linhas[i + 1]):
                i += 1
                texto += ' ' + linhas[i].strip()
            texto_inline(doc.add_paragraph(), texto)
        i += 1

    doc.save(DESTINO)
    print(f'Gerado: {DESTINO}')


if __name__ == '__main__':
    main()
