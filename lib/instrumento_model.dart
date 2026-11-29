// lib/instrumento_model.dart

class InstrumentoModel {
  final String id;                // ID do documento no Firestore
  final String tipo;              // Ex: 'Manômetro' (Sua variável)
  final String tag;               // Ex: 'MAN-011' (Sua variável)
  final String numeroSerie;       // Ex: '140812' (Sua variável)
  final String numeroCertificado; // Ex: '2601-049' (Sua variável)
  final String validade;          // Ex: '01/2027' (Sua variável)
  final bool estaValido;          // Controlado via lógica de banco (Sua variável)
  final String dominioEmpresa;    // Filtro de isolamento organizacional

  /// TAG sem espaços nas pontas e em maiúsculas: é como as TAGs são gravadas e comparadas.
  static String normalizarTag(String tag) => tag.trim().toUpperCase();

  /// Tipo comparável: sem acentos, maiúsculas/minúsculas ou espaços repetidos
  /// ("Contador de Partículas" = "contador de particulas").
  static String normalizarTipo(String tipo) {
    const comAcento = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
    const semAcento = 'aaaaaeeeeiiiiooooouuuucn';
    final buffer = StringBuffer();
    for (final caractere in tipo.trim().toLowerCase().split('')) {
      final indice = comAcento.indexOf(caractere);
      buffer.write(indice < 0 ? caractere : semAcento[indice]);
    }
    return buffer.toString().replaceAll(RegExp(r'\s+'), ' ');
  }

  /// Classes de ferramenta exigidas pelos ensaios (sem acento e sem espaços).
  static const List<String> _classesConhecidas = [
    'contadordeparticulas',
    'maquinadefumaca',
    'termohigrometro',
    'decibelimetro',
    'anemometro',
    'manometro',
    'fotometro',
    'balometro',
    'luximetro',
    'amostradordear',
    'cromatografogasoso',
    'analisadordeco2',
    'termoanemometro',
  ];

  /// Variações que não mudam a classe ("Decibelímetro Digital" = "Decibelímetro").
  static const Set<String> _qualificadores = {
    'digital', 'analogico', 'manual', 'eletronico', 'portatil', 'mecanico', 'automatico',
  };

  /// Classe do equipamento: tipo normalizado sem qualificadores, hífens ou espaços,
  /// reduzido à classe conhecida que o inicia ("Manômetro Diferencial Digital" = "manometro").
  static String classeDoTipo(String tipo) {
    final palavras = normalizarTipo(tipo.replaceAll(RegExp(r'[-_/().]'), ' '))
        .split(' ')
        .where((p) => p.isNotEmpty && !_qualificadores.contains(p));
    final compacto = palavras.join();
    for (final classe in _classesConhecidas) {
      if (compacto.startsWith(classe)) return classe;
    }
    return compacto;
  }

  static bool mesmoTipo(String a, String b) => classeDoTipo(a) == classeDoTipo(b);

  static bool validadeEhValida(String validadeStr) {
    try {
      final partes = validadeStr.trim().split('/');
      if (partes.length != 2) return false;

      final mes = int.parse(partes[0]);
      final ano = int.parse(partes[1]);
      if (mes < 1 || mes > 12) return false;

      final agora = DateTime.now();
      if (ano != agora.year) return ano > agora.year;
      return mes >= agora.month;
    } catch (_) {
      return false;
    }
  }

  InstrumentoModel({
    this.id = '',
    required this.tipo,
    required this.tag,
    required this.numeroSerie,
    required this.numeroCertificado,
    required this.validade,
    required this.estaValido,
    required this.dominioEmpresa,
  });

  Map<String, dynamic> toMap() {
    return {
      'tipo': tipo,
      'tag': normalizarTag(tag),
      'numeroSerie': numeroSerie,
      'numeroCertificado': numeroCertificado,
      'validade': validade,
      'estaValido': estaValido ? 1 : 0, // Mantendo compatibilidade com seu padrão SQLite de inteiros se necessário
      'dominio_empresa': dominioEmpresa,
    };
  }

  factory InstrumentoModel.fromFirestore(Map<String, dynamic> data, String id) {
    // Garante conversão segura seja booleano ou numérico (visto no seu database_helper)
    bool valido = false;
    if (data['estaValido'] is bool) {
      valido = data['estaValido'];
    } else if (data['estaValido'] is num) {
      valido = data['estaValido'] == 1;
    }

    return InstrumentoModel(
      id: id,
      tipo: data['tipo'] ?? '',
      tag: data['tag'] ?? '',
      numeroSerie: data['numeroSerie'] ?? '',
      numeroCertificado: data['numeroCertificado'] ?? '',
      validade: data['validade'] ?? '',
      estaValido: valido,
      dominioEmpresa: data['dominio_empresa'] ?? '',
    );
  }
}