// lib/resumos_testes.dart
// "Resumo do teste" por tipo de projeto: o mesmo teste tem textos diferentes em cada modelo do cliente
// (ex.: Visualização do Fluxo Laminar x HVAC). Textos padrão enviados pela cliente em 25/11/2026.
import 'ensaio_model.dart';
import 'teste_catalogo_model.dart';

class ResumosTestes {
  const ResumosTestes._();

  static const String _avaliacao = 'Verificar se o sistema de filtragem está corretamente instalado;\n'
      'Verificar por inspeção visual o estado de conservação dos filtros HEPA abrangendo manta e estrutura.\n'
      'Verificar o estado de saturação do filtro HEPA através da verificação do diferencial de pressão';
  static const String _velocidade = 'Este teste tem por finalidade determinar a velocidade média do ar e a '
      'uniformidade do fluxo de ar em módulos de fluxo unidirecional de ar';
  static const String _integridade = 'Verificar se o sistema de filtragem está corretamente instalado e que não '
      'tenha desenvolvido vazamentos durante o uso.\n'
      'Verificar a ausência de vazamento relevante ao desempenho da limpeza da instalação';
  static const String _luminosidade = 'Determinar o nível de intensidade e a uniformidade luminosa no interior do '
      'fluxo unidirecional de ar no plano de trabalho';
  static const String _ruido =
      'Assegurar que os ambientes de trabalho possuem níveis de ruído que satisfaçam às especificações ambientais';
  static const String _paralelismo = 'O ensaio de paralelismo do fluxo de ar tem como proposta principal verificar '
      'se o ar flui de maneira uniforme e paralela ao longo da área de trabalho, sem gerar turbulências ou '
      'recirculações que possam comprometer a segurança, a eficiência ou a qualidade do processo.';
  static const String _contagemEquipamento = 'Verificar se a Contagem de Partículas Não Viáveis do fluxo '
      'unidirecional de ar atende à classificação de limpeza especificada em projeto, sendo realizada no(s) '
      'estado(s) ocupacional(is) “Em repouso” e/ou “Em operação”';

  static const Map<TipoEnsaio, String> _cabine = {
    TipoEnsaio.avaliacaoFiltragem: _avaliacao,
    TipoEnsaio.velocidadeFluxo: _velocidade,
    TipoEnsaio.integridadeFiltros: _integridade,
    TipoEnsaio.luminosidade: _luminosidade,
    TipoEnsaio.nivelRuido: _ruido,
    TipoEnsaio.paralelismoFluxo: _paralelismo,
    TipoEnsaio.contagemParticulas: _contagemEquipamento,
  };

  static const Map<String, Map<TipoEnsaio, String>> padroes = {
    EnsaioModel.tipoFluxoLaminar: {
      ..._cabine,
      TipoEnsaio.visualizacaoFluxo: 'Este teste é aplicado para visualizar o sentido do fluxo de ar',
    },
    EnsaioModel.tipoCabineSegurancaBiologica: _cabine,
    EnsaioModel.tipoPesagem: _cabine,
    EnsaioModel.tipoAmostragem: _cabine,
    EnsaioModel.tipoCapelaExaustao: {
      TipoEnsaio.velocidadeFluxo: 'Este teste tem por finalidade determinar a velocidade média do ar de admissão '
          'através da abertura de acesso à área de trabalho',
    },
    EnsaioModel.tipoHvac: {
      TipoEnsaio.vazaoInsuflacao: 'Verificar a vazão de ar de insuflação no interior de cada sala. Utilizando a '
          'vazão total da sala determina-se o número de troca / renovações de ar de cada sala limpa.',
      TipoEnsaio.perdaCargaFiltros:
          'Verificar se os filtros Hepa estão com sua perda de carga dentro da sua especificação.',
      TipoEnsaio.integridadeFiltros: 'Verificar se o sistema de filtragem está corretamente instalado;\n'
          'Verificar a ausência de vazamento relevante ao desempenho da limpeza da instalação.',
      TipoEnsaio.pressao: 'Verificar a capacidade da instalação como um todo, em manter as diferenças de pressão '
          'e o sentido de fluxo especificado em projeto.',
      TipoEnsaio.visualizacaoFluxo: 'Verificar o sentido correto do fluxo de ar entre as salas classificadas',
      TipoEnsaio.temperaturaUmidade: 'Verificar a capacidade do Sistema de Tratamento de Ar em manter o nível de '
          'temperatura e umidade no interior de cada sala (ou zona) limpa de acordo com os valores especificados '
          'em projeto.',
      TipoEnsaio.contagemParticulas: 'Verificar se a Contagem de Partículas Não Viáveis de cada sala (ou zona) '
          'limpa atende à classificação de limpeza especificada em projeto, sendo realizada no estado de ocupação '
          '“Em repouso” e “Em operação”.',
      TipoEnsaio.recuperacaoParticulas: 'Verificar o tempo de recuperação de cada sala',
    },
  };

  /// Chave do catálogo para o resumo de um teste dentro de um tipo de projeto.
  static String chave(String tipoProjeto, TipoEnsaio tipo) => '$tipoProjeto|${tipo.name}';

  // Textos de teste esquecidos no catálogo antigo (ex.: "teste 1") não viram resumo.
  static bool _ehTextoDeTeste(String texto) => RegExp(r'^\s*teste\s*\d*\s*$', caseSensitive: false).hasMatch(texto);

  /// Resumo a exibir: o salvo para o tipo de projeto, senão o padrão da cliente, senão o antigo (sem tipo).
  static String resumo(Map<String, TesteCatalogoModel> catalogo, String? tipoProjeto, TipoEnsaio tipo) {
    if (tipoProjeto != null && tipoProjeto.isNotEmpty) {
      final salvo = catalogo[chave(tipoProjeto, tipo)]?.resumo.trim() ?? '';
      if (salvo.isNotEmpty) return salvo;
      final padrao = padroes[tipoProjeto]?[tipo];
      if (padrao != null) return padrao;
    }
    final antigo = catalogo[tipo.name]?.resumo.trim() ?? '';
    return _ehTextoDeTeste(antigo) ? '' : antigo;
  }

  /// Resumos de todos os testes de um tipo de projeto, indexados por `TipoEnsaio.name`.
  static Map<String, String> doTipo(Map<String, TesteCatalogoModel> catalogo, String? tipoProjeto) => {
        for (final tipo in TipoEnsaio.values) tipo.name: resumo(catalogo, tipoProjeto, tipo),
      };
}
