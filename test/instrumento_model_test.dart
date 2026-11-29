import 'package:flutter_test/flutter_test.dart';
import 'package:celacantoapp/instrumento_model.dart';
import 'package:celacantoapp/instrumento_service.dart';

String _validade(DateTime data) => '${data.month.toString().padLeft(2, '0')}/${data.year}';

void main() {
  test('mantem a validade do mes corrente e dos meses futuros', () {
    final agora = DateTime.now();
    final mesAnterior = DateTime(agora.year, agora.month - 1);
    final mesSeguinte = DateTime(agora.year, agora.month + 1);

    expect(InstrumentoModel.validadeEhValida(_validade(agora)), isTrue);
    expect(InstrumentoModel.validadeEhValida(_validade(mesAnterior)), isFalse);
    expect(InstrumentoModel.validadeEhValida(_validade(mesSeguinte)), isTrue);
  });

  test('rejeita validade com mes ou formato invalido', () {
    expect(InstrumentoModel.validadeEhValida('00/2030'), isFalse);
    expect(InstrumentoModel.validadeEhValida('13/2030'), isFalse);
    expect(InstrumentoModel.validadeEhValida('2030'), isFalse);
    expect(InstrumentoModel.validadeEhValida('abc/2030'), isFalse);
  });

  test('TAG é normalizada sem distinguir maiúsculas/minúsculas nem espaços nas pontas', () {
    expect(InstrumentoModel.normalizarTag('  cp-001 '), 'CP-001');
    expect(InstrumentoModel.normalizarTag('Cp-001'), InstrumentoModel.normalizarTag('CP-001'));
  });

  test('TAG de teste CEL-321 é reconhecida sem distinguir caixa (temporária)', () {
    expect(InstrumentoService.ehTagDeTeste(' cel-321 '), isTrue);
    expect(InstrumentoService.ehTagDeTeste('CEL-322'), isFalse);
  });

  test('tipo da ferramenta ignora acentos, caixa e espaços repetidos', () {
    expect(InstrumentoModel.mesmoTipo('Contador de Partículas', 'contador de particulas'), isTrue);
    expect(InstrumentoModel.mesmoTipo(' CONTADOR  DE PARTÍCULAS ', 'Contador de Partículas'), isTrue);
    expect(InstrumentoModel.mesmoTipo('Manômetro', 'Fotômetro'), isFalse);
  });

  test('variações como digital/manual pertencem à mesma classe de equipamento', () {
    expect(InstrumentoModel.mesmoTipo('Decibelímetro Digital', 'Decibelímetro'), isTrue);
    expect(InstrumentoModel.mesmoTipo('Manômetro manual', 'Manômetro'), isTrue);
    expect(InstrumentoModel.mesmoTipo('manometro diferencial digital', 'Manômetro'), isTrue);
    expect(InstrumentoModel.mesmoTipo('Termo-higrômetro', 'Termohigrômetro'), isTrue);
    expect(InstrumentoModel.mesmoTipo('Contador de Partículas Laser', 'Contador de Partículas'), isTrue);
    expect(InstrumentoModel.mesmoTipo('Manômetro Digital', 'Decibelímetro Digital'), isFalse);
  });

  test('ferramentas dos ensaios de Nitrogênio, Ar Comprimido e Ar Climatizado', () {
    expect(InstrumentoModel.mesmoTipo('Amostrador de Ar Andersen', 'Amostrador de Ar'), isTrue);
    expect(InstrumentoModel.mesmoTipo('Cromatógrafo Gasoso Agilent', 'Cromatógrafo Gasoso'), isTrue);
    expect(InstrumentoModel.mesmoTipo('Termo-Anemômetro digital', 'Termo-Anemômetro'), isTrue);
    expect(InstrumentoModel.mesmoTipo('Termo-Anemômetro', 'Anemômetro'), isFalse);
  });
}
