// lib/elaboracao_relatorio_page.dart
// Etapa de "elaboração" (redator/admin): monta a estrutura do relatório antes de ir a campo —
// empresa, sistema, área, máquinas, salas/filtros e ensaios — para que o técnico receba
// o relatório já pré-preenchido, restando apenas registrar os resultados de campo.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'auth_service.dart';
import 'database_helper.dart';
import 'criterios_contagem.dart';
import 'empresa_model.dart';
import 'empresa_service.dart';
import 'ensaio_model.dart';
import 'filtro_model.dart';
import 'firestore_colecoes.dart';
import 'handling_unit_model.dart';
import 'history_entry_model.dart';
import 'preview_relatorio_widget.dart';
import 'projeto_model.dart';
import 'projeto_service.dart';
import 'resumos_testes.dart';
import 'sala_model.dart';
import 'sistema_model.dart';
import 'sistema_service.dart';
import 'teste_catalogo_model.dart';
import 'teste_catalogo_service.dart';
import 'validadores.dart';
import 'limite_observacoes.dart';
import 'norma_calculo_service.dart';
import 'regras_analises.dart';
import 'regras_pesagem.dart';

class ElaboracaoRelatorioPage extends StatefulWidget {
  final String emailLogado;

  const ElaboracaoRelatorioPage({super.key, required this.emailLogado});

  @override
  State<ElaboracaoRelatorioPage> createState() => _ElaboracaoRelatorioPageState();
}

class _ElaboracaoRelatorioPageState extends State<ElaboracaoRelatorioPage> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final AuthService _authService = AuthService();
  final EmpresaService _empresaService = EmpresaService();
  final SistemaService _sistemaService = SistemaService();
  final ProjetoService _projetoService = ProjetoService();
  final TesteCatalogoService _testeCatalogoService = TesteCatalogoService();

  // "Cabine" escolhida na elaboração, aguardando o subtipo (Segurança Biológica, Pesagem ou Amostragem).
  bool _cabineSemSubtipo = false;

  bool _carregando = true;
  bool _salvando = false;

  List<EmpresaModel> _empresas = [];
  List<SistemaModel> _sistemas = [];

  String _cnpjSelecionado = '';
  EmpresaModel? _empresaSelecionada;
  String? _tipoProjetoSelecionado;
  SistemaModel? _sistemaSelecionado;
  final _areaController = TextEditingController();
  final _validadeController = TextEditingController(text: '12');

  final List<SalaModel> _salas = [];
  final List<HandlingUnitModel> _handlingUnits = [];
  final Set<TipoEnsaio> _ensaiosSelecionados = {};

  Map<String, TesteCatalogoModel> _catalogoTestes = {};
  final Map<String, TextEditingController> _resumoControllers = {};

  final _formKeyEmpresaRapida = GlobalKey<FormState>();
  final _cnpjRapidoController = TextEditingController();
  final _razaoSocialRapidoController = TextEditingController();
  final _nomeFantasiaRapidoController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _carregarDadosIniciais();
    // Mantém a pré-visualização ao vivo em sincronia enquanto o usuário digita a área.
    _areaController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _areaController.dispose();
    _validadeController.dispose();
    _cnpjRapidoController.dispose();
    _razaoSocialRapidoController.dispose();
    _nomeFantasiaRapidoController.dispose();
    for (final c in _resumoControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  String get _dominio => _authService.extrairDominio(widget.emailLogado);

  Future<void> _carregarDadosIniciais() async {
    setState(() => _carregando = true);
    try {
      final mapasEmpresas = await _empresaService.listarPorDominio(_dominio);
      final sistemas = await _sistemaService.listarPorDominio(_dominio);
      final catalogo = await _testeCatalogoService.listarPorDominio(_dominio);

      if (!mounted) return;
      setState(() {
        _catalogoTestes = catalogo;
        for (final tipo in TipoEnsaio.values) {
          _resumoControllers.putIfAbsent(tipo.name, () => TextEditingController()..addListener(() => setState(() {})));
        }
        _preencherResumos();
        _empresas = mapasEmpresas
            .map((m) => EmpresaModel(
                  cnpj: m['cnpj']?.toString() ?? '',
                  razaoSocial: m['razaoSocial']?.toString() ?? '',
                  nomeFantasia: m['nomeFantasia']?.toString() ?? '',
                  dominio: m['dominio_empresa']?.toString() ?? '',
                ))
            .toList();
        _sistemas = sistemas;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _carregando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao carregar dados: $e'), backgroundColor: Colors.red),
      );
    }
  }

  void _abrirModalNovaEmpresa() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, top: 24, left: 24, right: 24),
          child: Form(
            key: _formKeyEmpresaRapida,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Cadastrar Nova Empresa', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _cnpjRapidoController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'CNPJ da Empresa', prefixIcon: Icon(Icons.badge_outlined)),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Insira o CNPJ';
                      if (!validarCnpj(v)) return 'CNPJ inválido';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _razaoSocialRapidoController,
                    decoration: const InputDecoration(labelText: 'Razão Social', prefixIcon: Icon(Icons.business_outlined)),
                    validator: (v) => (v == null || v.isEmpty) ? 'Insira a Razão Social' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _nomeFantasiaRapidoController,
                    decoration: const InputDecoration(labelText: 'Nome Fantasia', prefixIcon: Icon(Icons.storefront_outlined)),
                    validator: (v) => (v == null || v.isEmpty) ? 'Insira o Nome Fantasia' : null,
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _salvarNovaEmpresaRapido,
                    style: ElevatedButton.styleFrom(backgroundColor: AppCores.azul, padding: const EdgeInsets.symmetric(vertical: 14)),
                    child: const Text('Salvar Empresa', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _salvarNovaEmpresaRapido() async {
    if (!_formKeyEmpresaRapida.currentState!.validate()) return;

    final novaEmpresa = EmpresaModel(
      cnpj: _cnpjRapidoController.text.trim(),
      razaoSocial: _razaoSocialRapidoController.text.trim(),
      nomeFantasia: _nomeFantasiaRapidoController.text.trim(),
      dominio: _dominio,
    );

    final resultadoLocal = await _dbHelper.insertEmpresa(novaEmpresa.toMap());
    if (resultadoLocal <= 0) return;

    if (!mounted) return;
    Navigator.of(context).pop();

    try {
      await _firestore
          .collection(FirestoreColecoes.empresas)
          .doc(novaEmpresa.idDocumento)
          .set(novaEmpresa.toFirestore())
          .timeout(DatabaseHelper.limiteNuvem);
    } catch (e) {
      debugPrint('Guardado offline no Firestore/Falha ao enviar: $e');
    }

    _cnpjRapidoController.clear();
    _razaoSocialRapidoController.clear();
    _nomeFantasiaRapidoController.clear();
    _carregarDadosIniciais();
  }

  void _abrirModalNovoSistema() {
    final nomeController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Nova identificação de equipamento / sistema'),
          content: TextField(
            controller: nomeController,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(hintText: 'Ex.: Fluxo Laminar 1', prefixIcon: Icon(Icons.dns_outlined)),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () async {
                if (nomeController.text.trim().isEmpty) return;
                final sistemaCriado = await _sistemaService.criarSistema(
                  SistemaModel(id: '', nome: nomeController.text.trim(), dominioEmpresa: _dominio),
                );
                if (!context.mounted) return;
                Navigator.of(context).pop();
                setState(() {
                  _sistemas = [..._sistemas, sistemaCriado];
                  _sistemaSelecionado = sistemaCriado;
                });
              },
              child: const Text('Criar'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _excluirSistemaSelecionado() async {
    final sistema = _sistemaSelecionado;
    if (sistema == null) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir identificação'),
        content: Text('Excluir "${sistema.nome}"? Só é possível quando nenhum relatório a usa.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
          ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Excluir')),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    final bloqueio = await _sistemaService.excluirSistema(sistema);
    if (!mounted) return;
    if (bloqueio != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(bloqueio), backgroundColor: Colors.amber));
      return;
    }
    setState(() {
      _sistemas = _sistemas.where((s) => s.id != sistema.id).toList();
      _sistemaSelecionado = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Identificação "${sistema.nome}" excluída.')));
  }

  /// Cadastra uma sala nova ou, com [existente], edita a sala já cadastrada (mantendo a configuração dos ensaios).
  void _abrirModalNovaSala([SalaModel? existente]) {
    if (_handlingUnits.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cadastre primeiro a máquina que atende a sala.'), backgroundColor: Colors.amber),
      );
      return;
    }
    String numeroTexto(double valor) => valor == 0 ? '' : valor.toString().replaceAll(RegExp(r'\.0$'), '');
    final nomeController = TextEditingController(text: existente?.nome ?? '');
    final areaController = TextEditingController(text: existente == null ? '' : numeroTexto(existente.area));
    final volumeController = TextEditingController(text: existente == null ? '' : numeroTexto(existente.volume));
    final filtrosTemp = <FiltroModel>[...?existente?.filtros];
    GrauSala grauSelecionado = existente?.grau ?? GrauSala.d;
    String handlingUnitIdSelecionado =
        _handlingUnits.any((h) => h.id == existente?.handlingUnitId) ? existente!.handlingUnitId : _handlingUnits.first.id;
    final idsAdicionais = <String>[
      ...?existente?.handlingUnitIdsAdicionais
          .where((id) => id != handlingUnitIdSelecionado && _handlingUnits.any((h) => h.id == id)),
    ];
    bool atendidaPorMaisMaquinas = idsAdicionais.isNotEmpty;
    // Ao trocar de máquina, os filtros da sala recomeçam (os da máquina anterior não valem para a nova).
    final maquinaOriginal = handlingUnitIdSelecionado;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, top: 24, left: 24, right: 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(existente == null ? 'Adicionar Sala' : 'Editar Sala',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nomeController,
                      decoration: const InputDecoration(labelText: 'Nome da Sala', prefixIcon: Icon(Icons.meeting_room_outlined)),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: areaController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: 'Área (m²)'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: volumeController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: 'Volume (m³)'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<GrauSala>(
                            isExpanded: true,
                            initialValue: grauSelecionado,
                            decoration: const InputDecoration(labelText: 'Grau'),
                            items: GrauSala.values
                                .map((g) => DropdownMenuItem(value: g, child: Text('Grau ${g.name.toUpperCase()}')))
                                .toList(),
                            onChanged: (g) => setModalState(() => grauSelecionado = g ?? GrauSala.d),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: handlingUnitIdSelecionado,
                            decoration: const InputDecoration(labelText: 'Máquina que atende'),
                            items: _handlingUnits
                                .map((h) => DropdownMenuItem(
                                      value: h.id,
                                      child: Text('${h.nome}${h.numero.isEmpty ? '' : ' #${h.numero}'}', overflow: TextOverflow.ellipsis),
                                    ))
                                .toList(),
                            onChanged: (id) => setModalState(() {
                              handlingUnitIdSelecionado = id ?? handlingUnitIdSelecionado;
                              idsAdicionais.remove(handlingUnitIdSelecionado);
                            }),
                          ),
                        ),
                      ],
                    ),
                    if (_handlingUnits.length > 1) ...[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: atendidaPorMaisMaquinas,
                        title: const Text('Sala atendida por mais de uma máquina'),
                        onChanged: (v) => setModalState(() {
                          atendidaPorMaisMaquinas = v ?? false;
                          if (!atendidaPorMaisMaquinas) idsAdicionais.clear();
                        }),
                      ),
                      if (atendidaPorMaisMaquinas) ...[
                        for (var i = 0; i < idsAdicionais.length; i++)
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  key: ValueKey('maquina-adicional-$i-${idsAdicionais[i]}'),
                                  initialValue: idsAdicionais[i],
                                  decoration: InputDecoration(labelText: 'Máquina adicional ${i + 1}'),
                                  items: _handlingUnits
                                      .where((h) =>
                                          h.id == idsAdicionais[i] ||
                                          (h.id != handlingUnitIdSelecionado && !idsAdicionais.contains(h.id)))
                                      .map((h) => DropdownMenuItem(value: h.id, child: Text(h.nome, overflow: TextOverflow.ellipsis)))
                                      .toList(),
                                  onChanged: (id) => setModalState(() => idsAdicionais[i] = id ?? idsAdicionais[i]),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Remover máquina adicional',
                                icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                                onPressed: () => setModalState(() => idsAdicionais.removeAt(i)),
                              ),
                            ],
                          ),
                        Builder(builder: (_) {
                          final disponiveis = _handlingUnits
                              .where((h) => h.id != handlingUnitIdSelecionado && !idsAdicionais.contains(h.id))
                              .toList();
                          return Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: disponiveis.isEmpty
                                  ? null
                                  : () => setModalState(() => idsAdicionais.add(disponiveis.first.id)),
                              icon: const Icon(Icons.add, size: 16),
                              label: const Text('Adicionar máquina'),
                            ),
                          );
                        }),
                      ],
                    ],
                    const SizedBox(height: 16),
                    const Text('Filtros da Sala', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    _EditorFiltrosSala(
                      key: ValueKey(handlingUnitIdSelecionado),
                      maquina: _handlingUnits.firstWhere((h) => h.id == handlingUnitIdSelecionado),
                      salasExistentes: _salas,
                      salaEmEdicaoId: existente?.id,
                      filtrosIniciais: handlingUnitIdSelecionado == maquinaOriginal ? existente?.filtros ?? const [] : const [],
                      filtros: filtrosTemp,
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: () {
                        if (nomeController.text.trim().isEmpty) return;
                        final salaId = existente?.id ?? 'SALA-${DateTime.now().microsecondsSinceEpoch}';
                        setState(() {
                          final sala = SalaModel(
                            id: salaId,
                            nome: nomeController.text.trim(),
                            area: double.tryParse(areaController.text.replaceAll(',', '.')) ?? 0,
                            volume: double.tryParse(volumeController.text.replaceAll(',', '.')) ?? 0,
                            grau: grauSelecionado,
                            handlingUnitId: handlingUnitIdSelecionado,
                            handlingUnitIdsAdicionais: List<String>.from(idsAdicionais),
                            filtros: filtrosTemp.asMap().entries
                                .map((entry) {
                                  final filtro = entry.value;
                                  return FiltroModel(
                                    id: '$salaId-FILTRO-${entry.key}',
                                    tipo: filtro.tipo,
                                    quantidade: filtro.quantidade,
                                    localizacao: filtro.localizacao,
                                    marca: filtro.marca,
                                    modelo: filtro.modelo,
                                    dimensoes: filtro.dimensoes,
                                  );
                                })
                                .toList(),
                            configEnsaios: existente?.configEnsaios ?? const {},
                          );
                          final indice = existente == null ? -1 : _salas.indexWhere((item) => item.id == existente.id);
                          if (indice >= 0) {
                            _salas[indice] = sala;
                          } else {
                            _salas.add(sala);
                          }
                        });
                        Navigator.of(context).pop();
                      },
                      style: ElevatedButton.styleFrom(backgroundColor: AppCores.azul, padding: const EdgeInsets.symmetric(vertical: 14)),
                      child: Text(existente == null ? 'Adicionar' : 'Salvar',
                          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _abrirModalNovaHandlingUnit() {
    final nomeController = TextEditingController();
    final numeroController = TextEditingController();
    final filtrosTemp = <FiltroModel>[];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, top: 24, left: 24, right: 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Adicionar Máquina (Handling Unit)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nomeController,
                      decoration: const InputDecoration(labelText: 'Nome/Identificação da Máquina', prefixIcon: Icon(Icons.hvac_outlined)),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: numeroController,
                      decoration: const InputDecoration(labelText: 'Número da Máquina', prefixIcon: Icon(Icons.tag_outlined)),
                    ),
                    const SizedBox(height: 16),
                    const Text('Filtros internos da Máquina (informativo)', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    _EditorFiltros(filtros: filtrosTemp, localizacao: LocalizacaoFiltro.maquina),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: () {
                        if (nomeController.text.trim().isEmpty) return;
                        setState(() {
                          _handlingUnits.add(HandlingUnitModel(
                            id: 'HU-${DateTime.now().microsecondsSinceEpoch}',
                            nome: nomeController.text.trim(),
                            numero: numeroController.text.trim(),
                            filtros: List<FiltroModel>.from(filtrosTemp),
                          ));
                        });
                        Navigator.of(context).pop();
                      },
                      style: ElevatedButton.styleFrom(backgroundColor: AppCores.azul, padding: const EdgeInsets.symmetric(vertical: 14)),
                      child: const Text('Adicionar', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  List<String> get _ferramentasRequeridasDosEnsaios {
    final catalogo = EnsaioModel.catalogoPadrao();
    final ferramentas = <String>{};
    for (final tipo in _ensaiosSelecionados) {
      final ensaio = catalogo.firstWhere((e) => e.tipo == tipo);
      ferramentas.addAll(ensaio.ferramentasNecessarias);
    }
    return ferramentas.toList();
  }

  String _chaveFiltro(FiltroModel filtro) => [
        filtro.tipo.name,
        filtro.marca.trim().toLowerCase(),
        filtro.modelo.trim().toLowerCase(),
        filtro.dimensoes.trim().toLowerCase(),
      ].join('|');

  Map<String, int> _quantidadesPorEspecificacao(Iterable<FiltroModel> filtros) {
    final quantidades = <String, int>{};
    for (final filtro in filtros) {
      final chave = _chaveFiltro(filtro);
      quantidades[chave] = (quantidades[chave] ?? 0) + filtro.quantidade;
    }
    return quantidades;
  }

  bool get _ehHvac => _tipoProjetoSelecionado == EnsaioModel.tipoHvac;
  bool get _ehFluxoLaminar => _tipoProjetoSelecionado == EnsaioModel.tipoFluxoLaminar;

  /// Nitrogênio, Ar Comprimido e Ar Climatizado: pontos de amostragem e parâmetros por ensaio.
  bool get _ehAnalises => RegrasAnalises.usaPontosAmostragem(_tipoProjetoSelecionado);

  /// Tipos cujo modelo do cliente tem tabelas por filtro: os filtros (tipo, dimensões e quantidade)
  /// são cadastrados no equipamento e avaliação, velocidade e integridade são feitas por filtro.
  bool get _temFiltrosNoEquipamento =>
      _ehFluxoLaminar ||
      _tipoProjetoSelecionado == EnsaioModel.tipoCabineSegurancaBiologica ||
      EnsaioModel.usaRegrasDaPesagem(_tipoProjetoSelecionado);

  // Velocidade com critério de média e DPR editável (a Capela usa os critérios das aberturas).
  bool get _temCriterioVelocidade => !_ehHvac && !_ehCapela;

  /// Tipo do Fluxo Laminar (vertical, horizontal ou modulado), guardado no equipamento.
  static const Map<String, String> _tiposDeFluxo = {
    'vertical': 'Unidirecional vertical',
    'horizontal': 'Horizontal',
    'modulado': 'Modulado',
  };

  String _tipoFluxoDe(SalaModel sala) => sala.configEnsaios['equipamento']?['tipoFluxo']?.toString() ?? 'vertical';

  void _substituirSala(SalaModel atualizada) {
    final indice = _salas.indexWhere((item) => item.id == atualizada.id);
    if (indice < 0) return;
    setState(() => _salas[indice] = atualizada);
  }

  void _alterarTipoFluxo(SalaModel sala, String? tipoFluxo) => _substituirSala(sala.copyWith(configEnsaios: {
        ...sala.configEnsaios,
        'equipamento': {...?sala.configEnsaios['equipamento'], 'tipoFluxo': tipoFluxo ?? 'vertical'},
      }));

  // Fora do HVAC o projeto é um único equipamento: um ambiente interno (sem máquina, sala ou
  // filtros) guarda a configuração dos ensaios e recebe o nome do equipamento ao salvar.
  SalaModel _novoEquipamento() => SalaModel(
        id: 'SALA-${DateTime.now().microsecondsSinceEpoch}',
        nome: '',
        area: 0,
        volume: 0,
        grau: GrauSala.d);

  void _alterarTipoProjeto(String? tipo) {
    final eraHvac = _ehHvac;
    _tipoProjetoSelecionado = tipo;
    _preencherResumos();
    final aplicaveis = EnsaioModel.catalogoDoTipo(tipo).map((e) => e.tipo).toSet();
    _ensaiosSelecionados.retainWhere(aplicaveis.contains);
    if (_ehHvac) {
      if (!eraHvac) _salas.clear();
    } else {
      _handlingUnits.clear();
      if (eraHvac || _salas.isEmpty) {
        _salas
          ..clear()
          ..add(_novoEquipamento());
      }
      // Só os tipos com filtros no equipamento os cadastram; os demais informam o filtro por ensaio.
      if (!_temFiltrosNoEquipamento && _salas.first.filtros.isNotEmpty) {
        _salas[0] = _salas.first.copyWith(filtros: const []);
      }
    }
  }

  void _atualizarConfiguracao(SalaModel sala, TipoEnsaio tipo, Map<String, dynamic> campos) {
    final indice = _salas.indexWhere((item) => item.id == sala.id);
    if (indice < 0) return;
    final atual = _salas[indice];
    setState(() {
      _salas[indice] = atual.copyWith(configEnsaios: {
        ...atual.configEnsaios,
        tipo.name: {...?atual.configEnsaios[tipo.name], ...campos},
      });
    });
  }

  void _atualizarConfiguracaoEnsaio(SalaModel sala, TipoEnsaio tipo, String campo, dynamic valor) =>
      _atualizarConfiguracao(sala, tipo, {campo: valor});

  static const Set<TipoEnsaio> _ensaiosComFiltro = {
    TipoEnsaio.avaliacaoFiltragem,
    TipoEnsaio.velocidadeFluxo,
    TipoEnsaio.integridadeFiltros,
  };

  /// Ensaios cuja quantidade de pontos é definida na elaboração (sem máximo).
  bool _exigePontos(TipoEnsaio tipo) => switch (tipo) {
        _ when RegrasAnalises.ehAnalise(tipo) => false,
        TipoEnsaio.recuperacaoParticulas ||
        TipoEnsaio.quedaEnergia ||
        TipoEnsaio.visualizacaoFluxo ||
        TipoEnsaio.inducaoContaminacao =>
          false,
        TipoEnsaio.temperaturaUmidade => true,
        // Capela: um ponto por par de ambientes digitado no editor do diferencial de pressão.
        TipoEnsaio.pressao when _ehCapela => false,
        TipoEnsaio.velocidadeFluxo ||
        TipoEnsaio.nivelRuido ||
        TipoEnsaio.luminosidade ||
        TipoEnsaio.paralelismoFluxo ||
        TipoEnsaio.contagemParticulas =>
          true,
        // No HVAC e nos tipos com filtros no equipamento os demais ensaios têm um ponto por filtro.
        _ => !_ehHvac && !_temFiltrosNoEquipamento,
      };

  String _nomeEnsaio(TipoEnsaio tipo) => EnsaioModel.catalogoPadrao().firstWhere((e) => e.tipo == tipo).nome;

  Widget _campoTexto({
    required String chave,
    required String rotulo,
    required String? valorInicial,
    required ValueChanged<String> onChanged,
    double largura = 160,
    bool numerico = false,
    String? dica,
    String? sufixo,
  }) =>
      SizedBox(
        width: largura,
        child: TextFormField(
          key: ValueKey(chave),
          initialValue: valorInicial ?? '',
          keyboardType: numerico ? const TextInputType.numberWithOptions(decimal: true) : null,
          decoration: InputDecoration(labelText: rotulo, hintText: dica, suffixText: sufixo, isDense: true),
          onChanged: onChanged,
        ),
      );

  List<Widget> _camposVisualizacaoPesagem(SalaModel sala) {
    // O Fluxo Laminar horizontal não registra fumaça nem sentido (só a dinâmica do fluxo).
    if (_ehHvac || (_ehFluxoLaminar && _tipoFluxoDe(sala) == 'horizontal')) return const [];
    final visual = sala.configEnsaios[TipoEnsaio.visualizacaoFluxo.name] ?? const <String, dynamic>{};
    return [
      _campoTexto(
        chave: '${sala.id}-tipoFumaca',
        rotulo: 'Tipo de fumaça',
        valorInicial: visual['tipoFumaca']?.toString() ?? 'Glicerina',
        onChanged: (valor) => _atualizarConfiguracaoEnsaio(sala, TipoEnsaio.visualizacaoFluxo, 'tipoFumaca', valor),
      ),
      _campoTexto(
        chave: '${sala.id}-sentidoFluxo',
        rotulo: 'Sentido do fluxo',
        valorInicial: visual['sentidoFluxo']?.toString() ?? 'Unidirecional',
        onChanged: (valor) => _atualizarConfiguracaoEnsaio(sala, TipoEnsaio.visualizacaoFluxo, 'sentidoFluxo', valor),
      ),
    ];
  }

  void _sugerirAberturasPadrao() {
    for (var i = 0; i < _salas.length; i++) {
      final atual = _salas[i];
      final config = atual.configEnsaios[TipoEnsaio.velocidadeFluxo.name] ?? const <String, dynamic>{};
      if (config['aberturas'] is List && (config['aberturas'] as List).isNotEmpty) continue;
      _salas[i] = atual.copyWith(configEnsaios: {
        ...atual.configEnsaios,
        TipoEnsaio.velocidadeFluxo.name: {...config, 'aberturas': [for (final a in _aberturasPadrao) {...a}]},
      });
    }
  }

  bool get _ehCapela => _tipoProjetoSelecionado == EnsaioModel.tipoCapelaExaustao;
  bool get _ruidoSemEstado => EnsaioModel.ruidoSemEstado(_tipoProjetoSelecionado);

  /// Estado escolhido na elaboração; o ruído da Capela e da Amostragem não tem estado.
  bool _escolheEstado(TipoEnsaio tipo) =>
      EstadosMedicao.aplicavel(tipo) && !(_ehCapela || (_ruidoSemEstado && tipo == TipoEnsaio.nivelRuido));

  /// Aberturas do visor sugeridas pelo modelo da Capela (30% e 15%).
  static const List<Map<String, String>> _aberturasPadrao = [
    {'abertura': '30', 'area': '0,30', 'minimo': '0,50', 'maximo': '0,70'},
    {'abertura': '15', 'area': '0,15', 'minimo': '0,70', 'maximo': ''},
  ];

  /// Linhas editáveis de uma lista guardada na configuração (aberturas do visor, pares de salas).
  Widget _editorDeLista({
    required SalaModel sala,
    required TipoEnsaio tipo,
    required String chave,
    required String titulo,
    required String rotuloAdicionar,
    required List<(String, String, double)> colunas,
    required Map<String, String> novaLinha,
  }) {
    final linhas = [
      for (final item in (sala.configEnsaios[tipo.name]?[chave] as List?) ?? const [])
        if (item is Map) Map<String, dynamic>.from(item),
    ];
    void salvar(List<Map<String, dynamic>> novas) => _atualizarConfiguracaoEnsaio(sala, tipo, chave, novas);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          for (var i = 0; i < linhas.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final (campo, rotulo, largura) in colunas)
                    _campoTexto(
                      // A chave inclui o tamanho da lista para recarregar os valores depois de remover uma linha.
                      chave: '${sala.id}-$chave-$i-$campo-${linhas.length}',
                      rotulo: rotulo,
                      valorInicial: linhas[i][campo]?.toString(),
                      largura: largura,
                      onChanged: (valor) => salvar([
                        for (var j = 0; j < linhas.length; j++) j == i ? {...linhas[j], campo: valor} : linhas[j],
                      ]),
                    ),
                  IconButton(
                    tooltip: 'Remover',
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => salvar([...linhas]..removeAt(i)),
                  ),
                ],
              ),
            ),
          TextButton.icon(
            onPressed: () => salvar([...linhas, novaLinha]),
            icon: const Icon(Icons.add),
            label: Text(rotuloAdicionar),
          ),
        ],
      ),
    );
  }

  Widget _editorAberturas(SalaModel sala) => _editorDeLista(
        sala: sala,
        tipo: TipoEnsaio.velocidadeFluxo,
        chave: 'aberturas',
        titulo: 'Aberturas do visor (os pontos se repetem em cada abertura)',
        rotuloAdicionar: 'Adicionar abertura',
        colunas: const [
          ('abertura', 'Abertura (%)', 100),
          ('area', 'Área da abertura (m²)', 150),
          ('minimo', 'Mínimo (m/s)', 110),
          ('maximo', 'Máximo (m/s)', 110),
        ],
        novaLinha: const {'abertura': '', 'area': '', 'minimo': '', 'maximo': ''},
      );

  /// Capela: pares de ambientes do diferencial de pressão (texto livre; não há salas cadastradas).
  Widget _editorAmbientesPressao(SalaModel sala) => _editorDeLista(
        sala: sala,
        tipo: TipoEnsaio.pressao,
        chave: 'ambientes',
        titulo: 'Ambientes medidos (um ponto por linha)',
        rotuloAdicionar: 'Adicionar medição',
        colunas: const [
          ('maior', 'Ambiente de maior pressão', 200),
          ('menor', 'Ambiente de menor pressão', 200),
          ('minimo', 'Mínimo (Pa)', 110),
          ('maximo', 'Máximo (Pa)', 110),
        ],
        novaLinha: const {'maior': '', 'menor': '', 'minimo': '', 'maximo': ''},
      );

  static const String _ambienteExterno = 'Externo';

  /// Fluxo de ar entre salas do HVAC (Diferencial de Pressão e Visualização do Fluxo): cada par fica
  /// guardado na sala de origem (`pares` com `menor` = sala que recebe, `minimo`/`maximo` em Pa).
  Widget _editorFluxoEntreSalas() {
    final linhas = [
      for (final sala in _salas)
        for (final (i, par) in NormaCalculoService.paresDePressao(sala).indexed) (sala, i, par),
    ];
    void salvarPares(SalaModel sala, List<Map<String, dynamic>> pares) =>
        _atualizarConfiguracaoEnsaio(sala, TipoEnsaio.pressao, 'pares', pares);
    List<Map<String, dynamic>> paresDe(SalaModel sala) =>
        NormaCalculoService.paresDePressao(_salas.firstWhere((s) => s.id == sala.id));

    void alterarCampo(SalaModel sala, int i, String campo, String valor) {
      final pares = paresDe(
        sala);
      pares[i] = {...pares[i], campo: valor};
      salvarPares(sala, pares);
    }

    void moverOrigem(SalaModel origem, int i, String? novaOrigemId) {
      if (novaOrigemId == null || novaOrigemId == origem.id) return;
      final destino = _salas.firstWhere((s) => s.id == novaOrigemId);
      final pares = paresDe(origem);
      final par = pares.removeAt(i);
      salvarPares(origem, pares);
      salvarPares(destino, [
        ...paresDe(destino),
        // A sala que recebe não pode ser a própria origem.
        if (par['menor'] == destino.nome) {...par, 'menor': ''} else par,
      ]);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Fluxo de ar entre salas', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const Text(
            'Escolha a sala de onde o fluxo sai, a sala que o recebe e o critério do diferencial de pressão '
            '(a visualização do fluxo usa os mesmos pares).',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          for (final (sala, i, par) in linhas)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 200,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('fluxo-origem-${sala.id}-$i-${linhas.length}'),
                      initialValue: sala.id,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Sala de origem do fluxo', isDense: true),
                      items: [
                        for (final s in _salas)
                          DropdownMenuItem(
                            value: s.id,
                            child: Text(s.nome, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (id) => moverOrigem(sala, i, id),
                    ),
                  ),
                  const Icon(Icons.arrow_forward, size: 18),
                  Builder(
                    builder: (_) {
                      final atual = par['menor']?.toString().trim() ?? '';
                      final opcoes = <String>{
                        for (final s in _salas)
                          if (s.id != sala.id && s.nome.trim().isNotEmpty) s.nome,
                        _ambienteExterno,
                        // Valor antigo (texto livre ou sala renomeada) continua visível até ser trocado.
                        if (atual.isNotEmpty) atual,
                      };
                      return SizedBox(
                        width: 200,
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('fluxo-destino-${sala.id}-$i-${linhas.length}'),
                          initialValue: atual.isEmpty ? null : atual,
                          isExpanded: true,
                          hint: const Text('Selecione'),
                          decoration: const InputDecoration(labelText: 'Sala que recebe o fluxo', isDense: true),
                          items: [
                            for (final nome in opcoes)
                              DropdownMenuItem(
                                value: nome,
                                child: Text(nome, overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: (nome) => alterarCampo(sala, i, 'menor', nome ?? ''),
                        ),
                      );
                    },
                  ),
                  for (final (campo, rotulo) in const [('minimo', 'Mínimo (Pa)'),
          ('maximo', 'Máximo (Pa)')])
                    _campoTexto(
                      chave: 'fluxo-${sala.id}-$i-$campo-${linhas.length}',
                      rotulo: rotulo,
                      valorInicial: par[campo]?.toString(),
                      numerico: true,
                      largura: 100,
                      onChanged: (valor) => alterarCampo(sala, i, campo, valor),
                    ),
                  IconButton(
                    tooltip: 'Remover',
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => salvarPares(sala, paresDe(sala)..removeAt(i)),
                  ),
        ],
              ),
            ),
          TextButton.icon(
            onPressed: () => salvarPares(_salas.first, [
              ...paresDe(_salas.first),
              {'menor': '', 'minimo': '', 'maximo': ''},
            ]),
            icon: const Icon(Icons.add),
            label: const Text('Adicionar fluxo'),
          ),
        ],
      ),
    );
  }

  /// Classificação (Grau IN 35 ou ISO) e limites de 0,5/5 µm para cada estado escolhido.
  List<Widget> _camposContagem(SalaModel sala, Map<String, dynamic> configuracao) {
    if (configuracao['estado'] == null) return const [];
    const tipo = TipoEnsaio.contagemParticulas;
    return [
      for (final estado in EstadosMedicao.doConfig(configuracao))
        Builder(builder: (_) {
          final classe = ClassificacaoContagem.doEstado(sala, estado);
          final limites = ClassificacaoContagem.criteriosDoEstado(sala, estado);
          final rotuloEstado = EstadosMedicao.rotulo(estado);
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 190,
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    key: ValueKey('${sala.id}-classe-$estado'),
                    initialValue: ClassificacaoContagem.opcoes.contains(classe) ? classe : null,
                    decoration: InputDecoration(labelText: 'Classificação ($rotuloEstado)', isDense: true),
                    items: ClassificacaoContagem.opcoes
                        .map((opcao) => DropdownMenuItem(value: opcao, child: Text(opcao)))
                        .toList(),
                    onChanged: (opcao) {
                      final norma = ClassificacaoContagem.limites(opcao, estado);
                      _atualizarConfiguracao(sala, tipo, {
                        'classe_$estado': opcao,
                        'criterioMax_$estado': norma['criterioMax']?.toString() ?? '',
                        'criterioMax5um_$estado': norma['criterioMax5um']?.toString() ?? '',
                      });
                    },
                  ),
                ),
                for (final (campo, particula) in const [('criterioMax', '0,5 µm'), ('criterioMax5um', '5 µm')])
                  _campoTexto(
                    // A chave muda com a classificação para recarregar o limite sugerido.
                    chave: '${sala.id}-$campo-$estado-$classe',
                    rotulo: 'Limite $particula (part./m³)',
                    valorInicial: limites[campo]?.toString(),
                    numerico: true,
                    largura: 170,
                    // Só dígitos: "352.000" digitado com separador de milhar vira 352000.
                    onChanged: (valor) => _atualizarConfiguracaoEnsaio(
                        sala, tipo, '${campo}_$estado', valor.replaceAll(RegExp(r'\D'), '')),
                  ),
              ],
            ),
          );
        }),
    ];
  }

  Widget _configuracaoDoEnsaio(SalaModel sala, TipoEnsaio tipo) {
    final configuracao = sala.configEnsaios[tipo.name] ?? const <String, dynamic>{};
    final campos = <Widget>[
      if (_exigePontos(tipo))
        _campoTexto(
          chave: '${sala.id}-${tipo.name}-pontos',
          rotulo: tipo == TipoEnsaio.velocidadeFluxo && (_ehHvac || _temFiltrosNoEquipamento) ? 'Pontos/filtro'
              : tipo == TipoEnsaio.velocidadeFluxo && _ehCapela
              ? 'Pontos por abertura' : 'Pontos',
          valorInicial: configuracao['pontos']?.toString(),
          numerico: true,
          largura: tipo == TipoEnsaio.velocidadeFluxo && _ehCapela ? 150 : 90,
          onChanged: (valor) => _atualizarConfiguracaoEnsaio(sala, tipo, 'pontos', valor),
        ),
      // A Capela não tem filtros por ensaio: o critério e as dimensões vêm das aberturas do visor.
      if (!_ehHvac && !_temFiltrosNoEquipamento && !_ehCapela && _ensaiosComFiltro.contains(tipo)) ...[
        _campoTexto(
          chave: '${sala.id}-${tipo.name}-nomeFiltro',
          rotulo: 'Filtro',
          dica: 'Ex.: HEPA H14',
          valorInicial: configuracao['nomeFiltro']?.toString(),
          largura: 180,
          onChanged: (valor) => _atualizarConfiguracaoEnsaio(sala, tipo, 'nomeFiltro', valor),
        ),
        _campoTexto(
          chave: '${sala.id}-${tipo.name}-dimensoesFiltro',
          rotulo: 'Dimensões do filtro (mm)',
          dica: '610x610x69',
          valorInicial: configuracao['dimensoesFiltro']?.toString(),
          largura: 180,
          onChanged: (valor) => _atualizarConfiguracaoEnsaio(sala, tipo, 'dimensoesFiltro', valor),
        ),
      ],
      // A média esperada saiu da elaboração: o critério da velocidade já é mín./máx. + DPR.
      if (tipo == TipoEnsaio.velocidadeFluxo && !_ehCapela) ...[
        _campoTexto(
          chave: '${sala.id}-localizacoes',
          rotulo: 'Localização dos pontos (separe por vírgula)',
          valorInicial: configuracao['localizacoes']?.toString(),
          largura: 320,
          onChanged: (valor) => _atualizarConfiguracaoEnsaio(sala, tipo, 'localizacoes', valor),
        ),
      ],
      // Critério da velocidade: vem preenchido com o padrão e o elaborador ajusta quando o
      // equipamento ou o cliente pedir outro (ex.: relatórios com faixas diferentes).
      if (tipo == TipoEnsaio.velocidadeFluxo && _temCriterioVelocidade)
        for (final (campo, rotulo) in const [
          (CriterioVelocidade.chaveMinimo, 'Velocidade média mín. (m/s)'),
          (CriterioVelocidade.chaveMaximo, 'Velocidade média máx. (m/s)'),
          (CriterioVelocidade.chaveDesvio, 'DPR máx. (%)'),
        ])
          _campoTexto(
            chave: '${sala.id}-$campo',
            rotulo: rotulo,
            valorInicial: configuracao[campo]?.toString() ?? CriterioVelocidade.padroes[campo],
            numerico: true,
            largura: 190,
            onChanged: (valor) => _atualizarConfiguracaoEnsaio(sala, tipo, campo, valor.trim()),
          ),
      if (_escolheEstado(tipo))
        SizedBox(
          width: 220,
          child: DropdownButtonFormField<String>(
            key: ValueKey('${sala.id}-${tipo.name}-estado'),
            initialValue: configuracao['estado']?.toString(),
            isExpanded: true,
            hint: const Text('Selecione'),
            decoration: const InputDecoration(labelText: 'Estado', isDense: true),
            items: EstadosMedicao.opcoes.entries
                .map((opcao) => DropdownMenuItem(value: opcao.key, child: Text(opcao.value, overflow: TextOverflow.ellipsis)))
                .toList(),
            onChanged: (valor) => _atualizarConfiguracaoEnsaio(sala, tipo, 'estado', valor),
          ),
        ),
      if (tipo != TipoEnsaio.contagemParticulas &&
          !RegrasAnalises.ehAnalise(tipo) &&
          !(tipo == TipoEnsaio.velocidadeFluxo && (_temCriterioVelocidade || _ehCapela)) &&
          !(tipo == TipoEnsaio.pressao && _ehCapela))
        _campoTexto(
          chave: '${sala.id}-${tipo.name}-criterio',
          rotulo: 'Critério',
          dica: 'Ex.: ≤ 500 ou Informativo',
          sufixo: unidadeDoCriterio(tipo),
          valorInicial: configuracao['criterio']?.toString(),
          largura: 220,
          onChanged: (valor) => _atualizarConfiguracaoEnsaio(sala, tipo, 'criterio', valor),
        ),
      // Capela: a sala onde a capela está instalada dá o volume para o nº de trocas de ar.
      if (tipo == TipoEnsaio.vazaoInsuflacao && _ehCapela) ...[
        _campoTexto(
          chave: '${sala.id}-vazao-local',
          rotulo: 'Sala / local',
          dica: _areaController.text.trim().isEmpty ? null : _areaController.text.trim(),
          valorInicial: configuracao['local']?.toString(),
          largura: 200,
          onChanged: (valor) => _atualizarConfiguracaoEnsaio(sala, tipo, 'local', valor),
        ),
        _campoTexto(
          chave: '${sala.id}-vazao-volume',
          rotulo: 'Volume da sala',
          sufixo: 'm³',
          valorInicial: configuracao['volumeSala']?.toString(),
          numerico: true,
          largura: 150,
          onChanged: (valor) => _atualizarConfiguracaoEnsaio(sala, tipo, 'volumeSala', valor.trim()),
        ),
      ],
      if (tipo == TipoEnsaio.visualizacaoFluxo) ..._camposVisualizacaoPesagem(sala),
      if (tipo == TipoEnsaio.temperaturaUmidade)
        for (final (campo, rotulo, padrao) in const [
          ('temperaturaMin', 'Temperatura mín. (°C)', '15'),
          ('temperaturaMax', 'Temperatura máx. (°C)', '30'),
          ('umidadeMax', 'Umidade abaixo de (%UR)', '80'),
        ])
          _campoTexto(
            chave: '${sala.id}-$campo',
            rotulo: rotulo,
            valorInicial: configuracao[campo]?.toString() ?? padrao,
            numerico: true,
            largura: 170,
            onChanged: (valor) => _atualizarConfiguracaoEnsaio(sala, tipo, campo, valor),
          ),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_nomeEnsaio(tipo), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: campos),
          if (tipo == TipoEnsaio.contagemParticulas) ..._camposContagem(sala, configuracao),
          if (tipo == TipoEnsaio.velocidadeFluxo && _ehCapela) _editorAberturas(sala),
          if (tipo == TipoEnsaio.pressao && _ehCapela) _editorAmbientesPressao(sala),
          if (RegrasAnalises.ehAnalise(tipo)) _editorParametros(sala, tipo),
        ],
      ),
    );
  }

  /// Parâmetros de um ensaio por análise: marcados por padrão, com o critério do relatório do cliente editável.
  Widget _editorParametros(SalaModel sala, TipoEnsaio tipo) {
    final catalogo = RegrasAnalises.padroes[tipo] ?? const <ParametroAnalise>[];
    final escolhidos = {for (final p in RegrasAnalises.parametros(sala, tipo)) p.chave: p};
    void salvar(Map<String, ParametroAnalise> novos) => _atualizarConfiguracaoEnsaio(sala, tipo, 'parametros', [
          for (final p in catalogo)
            if (novos.containsKey(p.chave)) novos[p.chave]!.toConfiguracao(),
        ]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Parâmetros analisados (desmarque os que não serão feitos)',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        for (final padrao in catalogo)
          Builder(builder: (_) {
            final atual = escolhidos[padrao.chave];
            void alterar(Map<String, dynamic> campos) =>
                salvar({...escolhidos, padrao.chave: (atual ?? padrao).comConfiguracao(campos)});
            return Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 320,
                    child: CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: atual != null,
                      title: Text(padrao.calculado ? '${padrao.rotulo} — calculada' : padrao.rotulo),
                      onChanged: (marcado) => salvar(
                          marcado == true ? {...escolhidos, padrao.chave: padrao} : ({...escolhidos}..remove(padrao.chave))),
                    ),
                  ),
                  if (atual != null) ...[
                    FilterChip(
                      label: const Text('Informativo'),
                      selected: atual.informativo,
                      onSelected: (selecionado) => alterar({'informativo': selecionado}),
                    ),
                    if (!atual.informativo && atual.qualitativo)
                      _campoTexto(
                        chave: '${sala.id}-${tipo.name}-${padrao.chave}-esperado',
                        rotulo: 'Resultado exigido',
                        dica: 'Ex.: Ausente',
                        valorInicial: atual.esperado,
                        largura: 170,
                        onChanged: (valor) => alterar({'esperado': valor.trim()}),
                      ),
                    if (!atual.informativo && !atual.qualitativo)
                      for (final (campo, rotulo, valor) in [
                        ('minimo', 'Mín.', atual.minimo),
                        ('maximo', padrao.maximoEstrito ? 'Máx. (menor que)' : 'Máx.', atual.maximo),
                      ])
                        _campoTexto(
                          chave: '${sala.id}-${tipo.name}-${padrao.chave}-$campo',
                          rotulo: rotulo,
                          valorInicial: valor,
                          numerico: true,
                          largura: 130,
                          sufixo: atual.unidade.isEmpty ? null : atual.unidade,
                          onChanged: (texto) => alterar({campo: texto.trim()}),
                        ),
                  ],
                ],
              ),
            );
          }),
      ],
    );
  }

  /// Pontos de amostragem do sistema (nome/TAG e nº da amostra); no Ar Climatizado, o ponto externo de referência.
  Widget _secaoPontosAmostragem() {
    if (!_ehAnalises || _salas.isEmpty) return const SizedBox.shrink();
    final sala = _salas.first;
    final comExterno = RegrasAnalises.temPontoExterno(_tipoProjetoSelecionado);
    final pontos = [
      for (final p in (sala.configEnsaios['equipamento']?[RegrasAnalises.chavePontos] as List?) ?? const [])
        if (p is Map) Map<String, dynamic>.from(p),
    ];
    void salvar(List<Map<String, dynamic>> novos) => _substituirSala(sala.copyWith(configEnsaios: {
          ...sala.configEnsaios,
          'equipamento': {...?sala.configEnsaios['equipamento'], RegrasAnalises.chavePontos: novos},
        }));
    void alterar(int i, String campo, dynamic valor) =>
        salvar([for (var j = 0; j < pontos.length; j++) j == i ? {...pontos[j], campo: valor} : pontos[j]]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Pontos de amostragem', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        Text(
          comExterno
              ? 'Informe cada ponto (local) e o nº da amostra. Marque o ponto externo de referência (ar exterior), '
                  'usado na Relação I/E: ele mede só fungos e CO₂.'
              : 'Informe cada ponto (TAG) e o nº da amostra.',
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
        for (var i = 0; i < pontos.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // A chave inclui o tamanho da lista para recarregar os valores depois de remover uma linha.
                _campoTexto(
                  chave: '${sala.id}-amostragem-$i-ponto-${pontos.length}',
                  rotulo: comExterno ? 'Local' : 'Ponto (TAG)',
                  dica: comExterno ? 'Ex.: Sala de Operações' : 'Ex.: PTN-356',
                  valorInicial: pontos[i]['ponto']?.toString(),
                  largura: 240,
                  onChanged: (valor) => alterar(i, 'ponto', valor.trim()),
                ),
                _campoTexto(
                  chave: '${sala.id}-amostragem-$i-amostra-${pontos.length}',
                  rotulo: 'Nº da amostra',
                  valorInicial: pontos[i]['amostra']?.toString(),
                  largura: 160,
                  onChanged: (valor) => alterar(i, 'amostra', valor.trim()),
                ),
                if (comExterno)
                  FilterChip(
                    label: const Text('Ponto externo'),
                    selected: pontos[i]['externo'] == true,
                    // Um único ponto externo: marcar um desmarca os demais.
                    onSelected: (marcado) => salvar([
                      for (var j = 0; j < pontos.length; j++)
                        {...pontos[j], 'externo': j == i ? marcado : (!marcado && pontos[j]['externo'] == true)},
                    ]),
                  ),
                IconButton(
                  tooltip: 'Remover ponto',
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () => salvar([...pontos]..removeAt(i)),
                ),
              ],
            ),
          ),
        TextButton.icon(
          onPressed: () => salvar([...pontos, {'ponto': '', 'amostra': ''}]),
          icon: const Icon(Icons.add),
          label: const Text('Adicionar ponto'),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  String? _validarAnalises() {
    final sala = _salas.first;
    final pontos = RegrasAnalises.pontos(sala);
    if (pontos.isEmpty) return 'Cadastre pelo menos um ponto de amostragem.';
    if (pontos.any((p) => p.ponto.isEmpty)) return 'Informe o nome (TAG/local) de cada ponto de amostragem.';
    if (pontos.map((p) => p.ponto.toLowerCase()).toSet().length != pontos.length) {
      return 'Há pontos de amostragem com o mesmo nome.';
    }
    if (pontos.every((p) => p.externo)) return 'Cadastre pelo menos um ponto de amostragem interno.';
    for (final tipo in EnsaioModel.catalogoPadrao().map((e) => e.tipo).where(_ensaiosSelecionados.contains)) {
      if (!RegrasAnalises.ehAnalise(tipo)) continue;
      final nome = _nomeEnsaio(tipo);
      final parametros = RegrasAnalises.parametros(sala, tipo);
      if (parametros.isEmpty) return 'Escolha pelo menos um parâmetro de $nome.';
      for (final p in parametros) {
        if (p.informativo || p.qualitativo) continue;
        if ([p.minimo, p.maximo].any((limite) => limite.isNotEmpty && RegrasAnalises.numero(limite) == null)) {
          return 'Use números no critério de ${p.nome} ($nome).';
        }
        final minimo = RegrasAnalises.numero(p.minimo);
        final maximo = RegrasAnalises.numero(p.maximo);
        if (minimo != null && maximo != null && minimo > maximo) {
          return 'O mínimo não pode ser maior que o máximo em ${p.nome} ($nome).';
        }
      }
      if (parametros.any((p) => p.chave == RegrasAnalises.chaveRelacaoIE)) {
        if (!parametros.any((p) => p.chave == RegrasAnalises.chaveFungos)) {
          return 'A Relação I/E usa a contagem de fungos: marque também Fungos em $nome.';
        }
        if (!pontos.any((p) => p.externo)) return 'Marque o ponto externo de referência para calcular a Relação I/E.';
      }
    }
    return null;
  }

  /// Filtros do equipamento (um ponto de avaliação e de integridade por unidade; a velocidade
  /// repete os pontos/filtro em cada unidade) e, no Fluxo Laminar, o tipo de fluxo.
  Widget _secaoEquipamento() {
    if (!_temFiltrosNoEquipamento || _salas.isEmpty) return const SizedBox.shrink();
    final sala = _salas.first;
    final filtros = sala.filtros;
    void salvar(List<FiltroModel> novos) => _substituirSala(sala.copyWith(filtros: novos));
    FiltroModel alterado(FiltroModel f, {TipoFiltro? tipo, int? quantidade, String? dimensoes}) => FiltroModel(
          id: f.id,
          tipo: tipo ?? f.tipo,
          quantidade: quantidade ?? f.quantidade,
          localizacao: f.localizacao,
          marca: f.marca,
          modelo: f.modelo,
          dimensoes: dimensoes ?? f.dimensoes,
        );
    void alterar(int i, FiltroModel novo) => salvar([for (var j = 0; j < filtros.length; j++) j == i ? novo : filtros[j]]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Equipamento', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        if (_ehFluxoLaminar) ...[
          SizedBox(
          width: 260,
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            key: ValueKey('${sala.id}-tipoFluxo'),
            initialValue: _tipoFluxoDe(sala),
            decoration: const InputDecoration(labelText: 'Tipo de fluxo', isDense: true),
            items: _tiposDeFluxo.entries
                .map((tipo) => DropdownMenuItem(value: tipo.key, child: Text(tipo.value)))
                .toList(),
            onChanged: (tipo) => _alterarTipoFluxo(sala, tipo),
          ),
        ),
        const SizedBox(height: 12),
        ],
        const Text('Filtros do equipamento', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        for (var i = 0; i < filtros.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 170,
                  child: DropdownButtonFormField<TipoFiltro>(
                    isExpanded: true,
                    key: ValueKey('${filtros[i].id}-classe'),
                    initialValue: filtros[i].tipo,
                    decoration: InputDecoration(labelText: 'Filtro F${i + 1}', isDense: true),
                    items: const [TipoFiltro.h13, TipoFiltro.h14]
                        .map((t) => DropdownMenuItem(value: t, child: Text(t.rotulo)))
                        .toList(),
                    onChanged: (t) => alterar(i, alterado(filtros[i], tipo: t)),
                  ),
                ),
                _campoTexto(
                  chave: '${filtros[i].id}-dimensoes',
                  rotulo: 'Dimensões (mm)',
                  dica: '1220 x 610 x 78',
                  valorInicial: filtros[i].dimensoes,
                  largura: 180,
                  onChanged: (valor) => alterar(i, alterado(filtros[i], dimensoes: valor.trim())),
                ),
                _campoTexto(
                  chave: '${filtros[i].id}-quantidade',
                  rotulo: 'Qtd.',
                  valorInicial: filtros[i].quantidade.toString(),
                  numerico: true,
                  largura: 70,
                  onChanged: (valor) => alterar(i, alterado(filtros[i], quantidade: int.tryParse(valor.trim()) ?? 0)),
                ),
                IconButton(
                  tooltip: 'Remover filtro',
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () => salvar([...filtros]..removeAt(i)),
                ),
              ],
            ),
          ),
        TextButton.icon(
          onPressed: () => salvar([
            ...filtros,
            FiltroModel(
              id: 'FILTRO-${DateTime.now().microsecondsSinceEpoch}',
              tipo: TipoFiltro.h14,
              quantidade: 1,
              localizacao: LocalizacaoFiltro.terminal,
            ),
          ]),
          icon: const Icon(Icons.add),
          label: const Text('Adicionar filtro'),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _configuracaoEnsaiosDasSalas() {
    // Fora do HVAC a configuração aparece dentro de cada ensaio marcado (ver _buildFormulario).
    if (!_ehHvac || _salas.isEmpty || _ensaiosSelecionados.isEmpty) return const SizedBox.shrink();
    // Mesma ordem do catálogo (e do relatório), não a ordem em que foram marcados.
    final ensaios = EnsaioModel.catalogoPadrao().map((e) => e.tipo).where(_ensaiosSelecionados.contains).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Text(_ehHvac ? 'Configuração por sala' : 'Configuração dos ensaios',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        if (_ensaiosSelecionados.contains(TipoEnsaio.pressao)) ...[_editorFluxoEntreSalas(), const Divider(height: 16)],
        ..._salas.expand((sala) => [
              if (_ehHvac) ...[
                Text(sala.nome, style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
              ],
              for (final tipo in ensaios) _configuracaoDoEnsaio(sala, tipo),
              const Divider(height: 16),
            ]),
      ],
    );
  }

  String? _validarEstruturaAntesDeSalvar() {
    if (_empresaSelecionada == null) return 'Selecione a empresa cliente.';
    if (_tipoProjetoSelecionado == null) {
      return _cabineSemSubtipo ? 'Selecione o tipo de cabine.' : 'Selecione o tipo de projeto.';
    }
    if (_sistemaSelecionado == null) return 'Selecione ou crie a identificação do equipamento.';
    if (_areaController.text.trim().isEmpty) return 'Informe a área.';
    if ((int.tryParse(_validadeController.text.trim()) ?? 0) < 1) return 'Informe a validade dos testes em meses.';
    if (_ehHvac && _handlingUnits.isEmpty) return 'Adicione pelo menos uma máquina.';
    if (_ehHvac && _salas.isEmpty) return 'Adicione pelo menos uma sala.';
    if (_ensaiosSelecionados.isEmpty) return 'Selecione pelo menos um ensaio.';
    if (_ehAnalises) {
      final erroAnalises = _validarAnalises();
      if (erroAnalises != null) return erroAnalises;
    }

    const ensaiosPorFiltro = {TipoEnsaio.avaliacaoFiltragem, TipoEnsaio.velocidadeFluxo, TipoEnsaio.integridadeFiltros};
    if (_temFiltrosNoEquipamento && _ensaiosSelecionados.any(ensaiosPorFiltro.contains)) {
      final filtros = _salas.first.filtros;
      if (filtros.isEmpty) {
        return 'Cadastre os filtros do equipamento (avaliação, velocidade e integridade são feitas por filtro).';
      }
      if (filtros.any((f) => f.quantidade < 1 || f.dimensoes.trim().isEmpty)) {
        return 'Informe as dimensões e a quantidade (1 ou mais) de cada filtro do equipamento.';
      }
    }

    for (final sala in _salas) {
      final naSala = _ehHvac ? ' na sala ${sala.nome}' : '';
      for (final tipo in _ensaiosSelecionados) {
        final configuracao = sala.configEnsaios[tipo.name] ?? const <String, dynamic>{};
        final nome = _nomeEnsaio(tipo);
        final pontos = int.tryParse(configuracao['pontos']?.toString() ?? '') ?? 0;
        if (_exigePontos(tipo) && pontos < 1) return 'Defina a quantidade de pontos de $nome$naSala.';
        final localizacoes = (configuracao['localizacoes']?.toString() ?? '')
            .split(',')
            .map((texto) => texto.trim())
            .where((texto) => texto.isNotEmpty)
            .length;
        if (tipo == TipoEnsaio.velocidadeFluxo && localizacoes > 0 && localizacoes != pontos) {
          return '$nome$naSala tem $pontos ponto(s), mas $localizacoes localização(ões) informada(s). Ajuste para bater.';
        }
        if (_escolheEstado(tipo) && (configuracao['estado']?.toString() ?? '').isEmpty) {
          return 'Escolha o estado (repouso, operação ou os dois) de $nome$naSala.';
        }
        if (tipo == TipoEnsaio.velocidadeFluxo && _temCriterioVelocidade) {
          String texto(String chave) => (configuracao[chave] ?? CriterioVelocidade.padroes[chave]).toString().trim();
          final minimo = texto(CriterioVelocidade.chaveMinimo);
          final maximo = texto(CriterioVelocidade.chaveMaximo);
          final desvio = texto(CriterioVelocidade.chaveDesvio);
          if ([minimo, maximo, desvio].any((t) => t.isNotEmpty && RegrasPesagem.numero(t) == null)) {
            return 'Use números no critério de $nome$naSala (ex.: 0,36).';
          }
          if (minimo.isEmpty && maximo.isEmpty) {
            return 'Informe a velocidade média mínima ou a máxima do critério de $nome$naSala.';
          }
          if (minimo.isNotEmpty && maximo.isNotEmpty && RegrasPesagem.numero(minimo)! > RegrasPesagem.numero(maximo)!) {
            return 'A velocidade mínima não pode ser maior que a máxima em $nome$naSala.';
          }
        }
        if (tipo == TipoEnsaio.velocidadeFluxo && _ehCapela) {
          final aberturas = NormaCalculoService.aberturasDoVisor(sala);
          if (aberturas.isEmpty) return 'Adicione pelo menos uma abertura do visor em $nome.';
          for (final abertura in aberturas) {
            final semCriterio = '${abertura['minimo'] ?? ''}${abertura['maximo'] ?? ''}'.trim().isEmpty;
            if ((abertura['abertura']?.toString().trim() ?? '').isEmpty || semCriterio) {
              return 'Informe a abertura (%) e o mínimo ou o máximo de cada abertura do visor em $nome.';
            }
          }
        }
        if (tipo == TipoEnsaio.pressao && _ehCapela) {
          final ambientes = NormaCalculoService.ambientesDePressao(sala);
          if (ambientes.isEmpty) return 'Adicione pelo menos uma medição de ambientes em $nome.';
          for (final par in ambientes) {
            final semCriterio = '${par['minimo'] ?? ''}${par['maximo'] ?? ''}'.trim().isEmpty;
            final semAmbiente = [par['maior'], par['menor']].any((v) => (v?.toString().trim() ?? '').isEmpty);
            if (semAmbiente || semCriterio) {
              return 'Informe os dois ambientes e o mínimo ou o máximo de cada medição em $nome.';
            }
          }
        }
        if (tipo == TipoEnsaio.pressao && _ehHvac) {
          final destinosValidos = {
            for (final outra in _salas)
              if (outra.id != sala.id) outra.nome.trim(),
            _ambienteExterno,
          };
          for (final par in NormaCalculoService.paresDePressao(sala)) {
            final semCriterio = '${par['minimo'] ?? ''}${par['maximo'] ?? ''}'.trim().isEmpty;
            final destino = par['menor']?.toString().trim() ?? '';
            if (destino.isEmpty || semCriterio) {
              return 'Informe a sala que recebe o fluxo e o mínimo ou o máximo de cada fluxo$naSala.';
            }
            if (!destinosValidos.contains(destino)) {
              return 'A sala "$destino" do fluxo que sai de ${sala.nome} não existe mais; escolha outra.';
            }
          }
        }
        if (tipo == TipoEnsaio.contagemParticulas) {
          for (final estado in EstadosMedicao.doConfig(configuracao)) {
            final limite = ClassificacaoContagem.criteriosDoEstado(sala, estado)['criterioMax'];
            if ((limite?.toString().trim() ?? '').isEmpty) {
              return 'Escolha a classificação ou informe o limite de 0,5 µm em '
                  '${EstadosMedicao.rotulo(estado).toLowerCase()} de $nome$naSala.';
            }
          }
        }
      }
    }

    if (!_ehHvac) return null;
    final usaPares = _ensaiosSelecionados.contains(TipoEnsaio.pressao) || _ensaiosSelecionados.contains(TipoEnsaio.visualizacaoFluxo);
    if (usaPares && _salas.every((sala) => NormaCalculoService.paresDePressao(sala).isEmpty)) {
      return 'Cadastre o fluxo de ar entre salas (origem → sala que recebe) no Diferencial de Pressão; '
          'a visualização do fluxo usa os mesmos pares.';
    }
    if (_ensaiosSelecionados.contains(TipoEnsaio.visualizacaoFluxo) && !_ensaiosSelecionados.contains(TipoEnsaio.pressao)) {
      return 'Para a visualização do fluxo no HVAC, marque também o Diferencial de Pressão (os pares de salas ficam nele).';
    }
    for (final maquina in _handlingUnits) {
      final filtrosDaMaquina = _quantidadesPorEspecificacao(maquina.filtros);
      final filtrosDasSalas = _quantidadesPorEspecificacao(
        _salas.where((sala) => sala.handlingUnitId == maquina.id).expand((sala) => sala.filtros),
      );
      if (filtrosDaMaquina.length != filtrosDasSalas.length ||
          filtrosDaMaquina.entries.any((entry) => filtrosDasSalas[entry.key] != entry.value)) {
        return 'Distribua nas salas todos os filtros da máquina ${maquina.nome}, mantendo tipo, marca, modelo e dimensões.';
      }
    }
    return null;
  }

  /// Equipamento com a identificação escolhida; no Fluxo Laminar grava também o tipo de fluxo
  /// (mesmo que o elaborador não tenha mudado o padrão "vertical"); na Capela e na Amostragem o ruído é sem estado.
  SalaModel _equipamentoParaSalvar() {
    final equipamento = _salas.first;
    if (_ehAnalises) {
      // Grava os parâmetros (e critérios) usados, mesmo quando o elaborador manteve os padrões.
      return equipamento.copyWith(nome: _sistemaSelecionado!.nome, configEnsaios: {
        ...equipamento.configEnsaios,
        for (final tipo in _ensaiosSelecionados.where(RegrasAnalises.ehAnalise))
          tipo.name: {
            ...?equipamento.configEnsaios[tipo.name],
            'parametros': [for (final p in RegrasAnalises.parametros(equipamento, tipo)) p.toConfiguracao()],
          },
      });
    }
    return equipamento.copyWith(
      nome: _sistemaSelecionado!.nome,
      configEnsaios: _ehFluxoLaminar
          ? {
              ...equipamento.configEnsaios,
              'equipamento': {...?equipamento.configEnsaios['equipamento'], 'tipoFluxo': _tipoFluxoDe(equipamento)},
            }
          : _ruidoSemEstado && _ensaiosSelecionados.contains(TipoEnsaio.nivelRuido)
          ? {
              ...equipamento.configEnsaios,
              TipoEnsaio.nivelRuido.name: {
                ...?equipamento.configEnsaios[TipoEnsaio.nivelRuido.name],
                'estado': EstadosMedicao.unico,
              },
            }
          : null,
    );
  }

  void _salvarElaboracao() async {
    if (_salvando) return;
    final erroEstrutura = _validarEstruturaAntesDeSalvar();
    if (erroEstrutura != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(erroEstrutura), backgroundColor: Colors.amber),
      );
      return;
    }

    setState(() => _salvando = true);

    final agora = DateTime.now();
    final duplicado = await _projetoService.existeDuplicata(
      cnpjEmpresa: _empresaSelecionada!.cnpj,
      tipoProjeto: _tipoProjetoSelecionado!,
      area: _areaController.text,
      dataHora: agora,
    );
    if (duplicado) {
      if (!mounted) return;
      setState(() => _salvando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Já existe um pré-relatório para esta empresa, tipo de teste e área neste mesmo minuto.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final id = 'PRJ-${agora.millisecondsSinceEpoch}';
    final projeto = ProjetoModel(
      id: id,
      cnpjEmpresa: _empresaSelecionada!.cnpj,
      tipoProjeto: _tipoProjetoSelecionado!,
      ferramentasRequeridas: _ferramentasRequeridasDosEnsaios,
      ferramentasEscaneadas: const {},
      sistemaId: _sistemaSelecionado?.id ?? '',
      area: _areaController.text.trim(),
      salas: _ehHvac
          ? List<SalaModel>.from(_salas)
          : [_equipamentoParaSalvar()],
      handlingUnits: _ehHvac ? List<HandlingUnitModel>.from(_handlingUnits) : const [],
      ensaiosSelecionados: _ensaiosSelecionados.map((t) => t.name).toList(),
      validadeTestesMeses: int.tryParse(_validadeController.text.trim()),
      // O relatório "nasce pronto" para o técnico assim que a elaboração é concluída.
      status: StatusRelatorio.prontoParaCampo,
      history: [
        HistoryEntry(
          usuario: widget.emailLogado,
          dataHora: DateTime.now(),
          campo: 'status',
          valorAntigo: 'rascunho',
          valorNovo: 'pronto_para_campo',
        ),
      ],
    );

    try {
      await _projetoService.salvarNovoProjeto(projeto, operadorResponsavel: widget.emailLogado, dataCriacao: agora);
      await _salvarResumosAlterados();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Relatório $id elaborado e pronto para o técnico!'), backgroundColor: Colors.green),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Falha ao salvar elaboração: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  /// Resumo de cada teste conforme o tipo de projeto (salvo > padrão da cliente > antigo sem tipo).
  void _preencherResumos() {
    for (final tipo in TipoEnsaio.values) {
      _resumoControllers[tipo.name]?.text = ResumosTestes.resumo(_catalogoTestes, _tipoProjetoSelecionado, tipo);
    }
  }

  Future<void> _salvarResumosAlterados() async {
    final tipoProjeto = _tipoProjetoSelecionado;
    if (tipoProjeto == null) return;
    for (final tipo in _ensaiosSelecionados) {
      final chave = ResumosTestes.chave(tipoProjeto, tipo);
      final texto = _resumoControllers[tipo.name]?.text.trim() ?? '';
      final registro = _catalogoTestes[chave];
      if (registro?.resumo == texto || (registro == null && texto.isEmpty)) continue;
      final atualizado = (registro ?? TesteCatalogoModel(tipoEnsaio: chave, dominioEmpresa: _dominio))
          .copyWith(resumo: texto);
      await _testeCatalogoService.salvar(atualizado);
      _catalogoTestes[chave] = atualizado;
    }
  }

  Widget _buildPreviewLateral() {
    return PreviewRelatorioWidget(
      nomeEmpresa: _empresaSelecionada?.nomeFantasia ?? '',
      cnpjEmpresa: _empresaSelecionada?.cnpj ?? '',
      tipoProjeto: _tipoProjetoSelecionado ?? '',
      sistemaNome: _sistemaSelecionado?.nome ?? '',
      area: _areaController.text,
      dataHora: DateTime.now(),
      handlingUnits: _handlingUnits,
      salas: _salas,
      ensaios: EnsaioModel.catalogoPadrao().map((e) => e.tipo).where(_ensaiosSelecionados.contains).toList(),
      resumosPorEnsaio: {for (final e in _resumoControllers.entries) e.key: e.value.text},
    );
  }

  void _removerMaquina(HandlingUnitModel h) async {
    final salasAtendidas = _salas.where((s) => s.handlingUnitId == h.id).toList();
    if (salasAtendidas.isNotEmpty) {
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Remover máquina'),
          content: Text('${h.nome} é a máquina principal de ${salasAtendidas.length} sala(s). Elas também serão removidas.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
            ElevatedButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Remover')),
          ],
        ),
      );
      if (confirmar != true) return;
    }
    setState(() {
      _salas.removeWhere((s) => s.handlingUnitId == h.id);
      for (var i = 0; i < _salas.length; i++) {
        final s = _salas[i];
        if (!s.handlingUnitIdsAdicionais.contains(h.id)) continue;
        _salas[i] = s.copyWith(
          handlingUnitIdsAdicionais: s.handlingUnitIdsAdicionais.where((id) => id != h.id).toList(),
        );
      }
      _handlingUnits.remove(h);
    });
  }

  /// Há algo preenchido que seria perdido ao sair sem salvar a elaboração.
  bool get _temConteudoNaoSalvo =>
      !_carregando &&
      (_empresaSelecionada != null || _tipoProjetoSelecionado != null || _ensaiosSelecionados.isNotEmpty);

  Future<bool> _confirmarSaida() async {
    final sair = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sair sem salvar?'),
        content: const Text('A elaboração ainda não foi salva. Se sair agora, o que foi preenchido será perdido.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Continuar editando')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Sair sem salvar')),
        ],
      ),
    );
    return sair == true;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_temConteudoNaoSalvo || _salvando,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmarSaida() && context.mounted) Navigator.of(context).pop();
      },
      child: _estruturaDaTela(),
    );
  }

  // Largura mínima para mostrar a pré-visualização ao lado do formulário (tablet deitado, desktop).
  // Pré-visualização ao lado do formulário só quando há largura para os dois (computador ou
  // tablet deitado); em telas menores ela abre pelo botão "Pré-visualizar".
  static const double _larguraMinimaPreviewLateral = 1000;

  void _abrirPreviewEmTelaCheia() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: const Text('Pré-visualização do relatório'),
          ),
          backgroundColor: Colors.grey[200],
          body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: _buildPreviewLateral()),
        ),
      ),
    );
  }

  Widget _estruturaDaTela() {
    final formulario = _buildFormulario();
    return LayoutBuilder(
      builder: (context, restricoes) {
        final lateral = restricoes.maxWidth >= _larguraMinimaPreviewLateral;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Elaboração do Relatório'),
            actions: [
              // Celular/tablet em pé: a pré-visualização abre em outra tela.
              if (!lateral && !_carregando)
                TextButton.icon(
                  onPressed: _abrirPreviewEmTelaCheia,
                  icon: const Icon(Icons.preview_outlined, color: Colors.white),
                  label: const Text('Pré-visualizar', style: TextStyle(color: Colors.white)),
                ),
            ],
          ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : lateral
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 5, child: formulario),
                    const VerticalDivider(width: 1),
                    Expanded(
                      flex: 4,
                      child: Container(
                        color: Colors.grey[200],
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text('Pré-visualização do relatório',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                              const SizedBox(height: 12),
                              _buildPreviewLateral(),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : formulario,
        );
      },
    );
  }

  Widget _buildFormulario() {
    return SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: const Text('Empresa Cliente', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                      TextButton.icon(
                        onPressed: _abrirModalNovaEmpresa,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Nova Empresa'),
                      ),
                    ],
                  ),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _cnpjSelecionado.isEmpty ? null : _cnpjSelecionado,
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.business_center_outlined), hintText: 'Selecione a empresa'),
                    items: _empresas.map((e) => DropdownMenuItem(value: e.cnpj, child: Text(e.nomeFantasia))).toList(),
                    onChanged: (cnpj) {
                      if (cnpj == null) return;
                      setState(() {
                        _cnpjSelecionado = cnpj;
                        _empresaSelecionada = _empresas.firstWhere((e) => e.cnpj == cnpj);
                      });
                    },
                  ),
                  const SizedBox(height: 20),
                  const Text('Tipo de Projeto', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _cabineSemSubtipo ? EnsaioModel.tipoCabine : EnsaioModel.grupoDoTipo(_tipoProjetoSelecionado),
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.category_outlined), hintText: 'Selecione o escopo do relatório'),
                    items: EnsaioModel.tiposDaElaboracao.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                    onChanged: (t) => setState(() {
                      if (t == EnsaioModel.tipoCabine) {
                        // Mantém o subtipo já escolhido; senão espera a escolha do tipo de cabine.
                        if (EnsaioModel.grupoDoTipo(_tipoProjetoSelecionado) == EnsaioModel.tipoCabine) return;
                        _cabineSemSubtipo = true;
                        _alterarTipoProjeto(null);
                        return;
                      }
                      _cabineSemSubtipo = false;
                      _alterarTipoProjeto(t);
                    }),
                  ),
                  if (_cabineSemSubtipo || EnsaioModel.grupoDoTipo(_tipoProjetoSelecionado) == EnsaioModel.tipoCabine) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      key: const ValueKey('subtipo-cabine'),
                      initialValue: EnsaioModel.subtiposCabine.containsKey(_tipoProjetoSelecionado) ? _tipoProjetoSelecionado : null,
                      decoration: const InputDecoration(labelText: 'Tipo de cabine', prefixIcon: Icon(Icons.inventory_2_outlined)),
                      hint: const Text('Selecione o tipo de cabine'),
                      items: [
                        for (final entrada in EnsaioModel.subtiposCabine.entries)
                          DropdownMenuItem(value: entrada.key, child: Text(entrada.value)),
                      ],
                      onChanged: (subtipo) => setState(() {
                        _cabineSemSubtipo = false;
                        _alterarTipoProjeto(subtipo);
                      }),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: const Text('Equipamento / Sistema', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
              Wrap(
                children: [
                  if (_sistemaSelecionado != null && _sistemaSelecionado!.id.isNotEmpty)
                    TextButton.icon(
                      onPressed: _excluirSistemaSelecionado,
                      icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
                      label: const Text('Excluir', style: TextStyle(color: Colors.red)),
                    ),
                  TextButton.icon(
                        onPressed: _abrirModalNovoSistema,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Nova identificação'),
                      ),
                    ],
                  ),
            ],
          ),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: ValueKey('sistema-${_sistemas.length}-${_sistemaSelecionado?.id}'),
            initialValue: _sistemaSelecionado?.id.isEmpty ?? true ? null : _sistemaSelecionado!.id,
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.dns_outlined), hintText: 'Ex.: Fluxo Laminar 1, HVAC 3'),
                    items: _sistemas.map((s) => DropdownMenuItem(value: s.id, child: Text(s.nome))).toList(),
                    onChanged: (id) => setState(() => _sistemaSelecionado = _sistemas.firstWhere((s) => s.id == id)),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _areaController,
                    decoration: InputDecoration(
                      labelText: _ehHvac ? 'Área atendida pelo sistema' : 'Área / local de instalação do equipamento',
                      prefixIcon: const Icon(Icons.map_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _validadeController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Validade dos testes (meses)', prefixIcon: Icon(Icons.event_repeat_outlined)),
                  ),
                  const SizedBox(height: 28),

                  // Máquinas, salas e filtros só existem no HVAC; os demais tipos são "ensaio + pontos".
                  if (_ehHvac) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: const Text('Máquinas (Handling Units)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                      TextButton.icon(
                        onPressed: _abrirModalNovaHandlingUnit,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Adicionar'),
                      ),
                    ],
                  ),
                  if (_handlingUnits.isEmpty)
                    const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Nenhuma máquina adicionada ainda.', style: TextStyle(color: Colors.grey)))
                  else
                    ..._handlingUnits.map((h) {
                      final atendidas = _salas.where((s) => s.atendidaPor(h.id)).map((s) => s.nome).toList();
                      return Card(
                        child: ListTile(
                          title: Text(h.nome),
                          subtitle: Text(
                            '${h.numero.isEmpty ? '' : 'Número: ${h.numero}\n'}'
                            '${h.filtros.isEmpty ? 'Sem filtros internos' : h.filtros.map((f) => f.descricao).join(', ')}'
                            '\nSalas atendidas: ${atendidas.isEmpty ? 'nenhuma' : atendidas.join(', ')}',
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                      tooltip: 'Remover máquina',
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                            onPressed: () => _removerMaquina(h),
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 20),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: const Text('Salas', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                      TextButton.icon(
                        onPressed: _abrirModalNovaSala,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Adicionar Sala'),
                      ),
                    ],
                  ),
                  if (_salas.isEmpty)
                    const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Nenhuma sala adicionada ainda.', style: TextStyle(color: Colors.grey)))
                  else
                    ..._salas.map((s) {
                      final maquinas = s.handlingUnitIds
                          .map((id) => _handlingUnits.where((h) => h.id == id).firstOrNull?.nome)
                          .whereType<String>()
                          .toList();
                      final filtros = s.filtros.isEmpty
                          ? 'sem filtros'
                          : s.filtros.map((f) => f.descricao).join(', ');
                      return Card(
                        child: ListTile(
                          onTap: () => _abrirModalNovaSala(s),
                          title: Text('${s.nome} — Grau ${s.grau.name.toUpperCase()}'),
                          subtitle: Text(
                              '${s.area} m² · ${s.volume} m³ · $filtros\nMáquina${maquinas.length > 1 ? 's' : ''}: ${maquinas.isEmpty ? '-' : maquinas.join(', ')}'),
                          isThreeLine: true,
                          trailing: IconButton(
                      tooltip: 'Remover sala (toque na sala para editar)',
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                            onPressed: () => setState(() => _salas.remove(s)),
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 20),

                  ],
          _secaoEquipamento(),
          _secaoPontosAmostragem(),
                  const Text('Ensaios', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  if (_tipoProjetoSelecionado == null)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('Selecione o tipo de projeto para ver os ensaios.', style: TextStyle(color: Colors.grey)),
                    ),
                  ...(_tipoProjetoSelecionado == null
                          ? const <EnsaioModel>[]
                          : EnsaioModel.catalogoDoTipo(_tipoProjetoSelecionado))
                      .expand((ensaio) {
                    final selecionado = _ensaiosSelecionados.contains(ensaio.tipo);
                    final resumoController = _resumoControllers[ensaio.tipo.name];
                    return [
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: selecionado,
                        title: Text(ensaio.nome),
                        subtitle: Text('Ferramentas: ${ensaio.ferramentasNecessarias.isEmpty ? '-' : ensaio.ferramentasNecessarias.join(', ')}'),
                        onChanged: (marcado) => setState(() {
                          if (marcado == true) {
                            _ensaiosSelecionados.add(ensaio.tipo);
                            if (ensaio.tipo == TipoEnsaio.velocidadeFluxo && _ehCapela) _sugerirAberturasPadrao();
                          } else {
                            _ensaiosSelecionados.remove(ensaio.tipo);
                          }
                        }),
                      ),
                      if (selecionado && resumoController != null)
                        Padding(
                          padding: const EdgeInsets.only(left: 16, bottom: 12),
                          child: TextField(
                            controller: resumoController,
                            minLines: 2,
                            maxLines: LimiteObservacoes.linhas,
                            inputFormatters: LimiteObservacoes.formatadores,
                            decoration: const InputDecoration(
                              labelText: 'Resumo do teste',
                              helperText: 'Máximo de ${LimiteObservacoes.linhas} linhas; salvo ao concluir a elaboração.',
                            ),
                          ),
                        ),
                  // Equipamento único: pontos e critérios ficam logo abaixo do ensaio marcado, não no fim da tela.
                  if (selecionado && !_ehHvac && _salas.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: _configuracaoDoEnsaio(_salas.first, ensaio.tipo),
                        ),
                    ];
                  }),
                  _configuracaoEnsaiosDasSalas(),
                  const SizedBox(height: 28),

                  ElevatedButton(
                    onPressed: _salvando ? null : _salvarElaboracao,
                    style: ElevatedButton.styleFrom(backgroundColor: AppCores.azul, padding: const EdgeInsets.symmetric(vertical: 16)),
                    child: _salvando
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Text('Concluir Elaboração', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 16)),
                  ),
                ],
              ),
            );
  }
}

/// Editor dinâmico de filtros (tipo × quantidade + marca/modelo/dimensões); muta a lista recebida.
class _EditorFiltros extends StatefulWidget {
  final List<FiltroModel> filtros;
  final LocalizacaoFiltro localizacao;

  const _EditorFiltros({required this.filtros, required this.localizacao});

  @override
  State<_EditorFiltros> createState() => _EditorFiltrosState();
}

class _LinhaFiltro {
  final String id;
  TipoFiltro tipo;
  final quantidade = TextEditingController(text: '0');
  final marca = TextEditingController();
  final modelo = TextEditingController();
  final dimensoes = TextEditingController();

  _LinhaFiltro(this.id, this.tipo);

  int get qtd => int.tryParse(quantidade.text.trim()) ?? 0;

  void dispose() {
    quantidade.dispose();
    marca.dispose();
    modelo.dispose();
    dimensoes.dispose();
  }
}

class _EditorFiltrosState extends State<_EditorFiltros> {
  static const List<String> _marcasSugeridas = ['Trox'];
  final List<_LinhaFiltro> _linhas = [];
  int _sequencia = 0;

  @override
  void initState() {
    super.initState();
    // Uma linha por categoria (grosso/fino/absoluto); só entram no relatório as com quantidade > 0.
    for (final tipo in TipoFiltro.values) {
      _linhas.add(_novaLinha(tipo));
    }
  }

  _LinhaFiltro _novaLinha(TipoFiltro tipo) {
    final linha = _LinhaFiltro('FILTRO-${DateTime.now().microsecondsSinceEpoch}-${_sequencia++}', tipo);
    for (final c in [linha.quantidade, linha.marca, linha.modelo, linha.dimensoes]) {
      c.addListener(_sincronizar);
    }
    return linha;
  }

  void _sincronizar() {
    widget.filtros
      ..clear()
      ..addAll(_linhas.where((l) => l.qtd > 0).map((l) => FiltroModel(
            id: l.id,
            tipo: l.tipo,
            quantidade: l.qtd,
            localizacao: widget.localizacao,
            marca: l.marca.text.trim(),
            modelo: l.modelo.text.trim(),
            dimensoes: l.dimensoes.text.trim(),
          )));
  }

  @override
  void dispose() {
    for (final l in _linhas) {
      l.dispose();
    }
    super.dispose();
  }

  Widget _buildLinha(_LinhaFiltro linha) {
    return Container(
      key: ValueKey(linha.id),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: linha.qtd > 0 ? Colors.blue.shade200 : Colors.grey.shade300),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<TipoFiltro>(
                  isExpanded: true,
                  initialValue: linha.tipo,
                  decoration: const InputDecoration(labelText: 'Tipo de filtro', isDense: true),
                  items: TipoFiltro.values.map((t) => DropdownMenuItem(value: t, child: Text(t.rotulo))).toList(),
                  onChanged: (t) => setState(() {
                    linha.tipo = t ?? linha.tipo;
                    _sincronizar();
                  }),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 70,
                child: TextField(
                  controller: linha.quantidade,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Qtd.', isDense: true),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              IconButton(
                tooltip: 'Remover linha',
                icon: const Icon(Icons.delete_outline, color: Colors.red),
                onPressed: () => setState(() {
                  _linhas.remove(linha);
                  linha.dispose();
                  _sincronizar();
                }),
              ),
            ],
          ),
          if (linha.qtd > 0)
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: linha.marca,
                    decoration: InputDecoration(
                      labelText: 'Marca (opcional)',
                      isDense: true,
                      suffixIcon: PopupMenuButton<String>(
                        icon: const Icon(Icons.arrow_drop_down),
                        onSelected: (m) => linha.marca.text = m,
                        itemBuilder: (_) => _marcasSugeridas.map((m) => PopupMenuItem(value: m, child: Text(m))).toList(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: linha.modelo,
                    decoration: const InputDecoration(labelText: 'Modelo', isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: linha.dimensoes,
                    decoration: const InputDecoration(labelText: 'Dimensões', hintText: '610x610x48', isDense: true),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._linhas.map(_buildLinha),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _linhas.add(_novaLinha(TipoFiltro.h14))),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Adicionar linha de filtro'),
          ),
        ),
        const Text('Filtros com quantidade 0 não entram no relatório.',
            style: TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }
}

class _EditorFiltrosSala extends StatefulWidget {
  final HandlingUnitModel maquina;
  final List<SalaModel> salasExistentes;
  final String? salaEmEdicaoId;
  final List<FiltroModel> filtrosIniciais;
  final List<FiltroModel> filtros;

  const _EditorFiltrosSala({
    super.key,
    required this.maquina,
    required this.salasExistentes,
    required this.filtros,
    this.salaEmEdicaoId,
    this.filtrosIniciais = const [],
  });

  @override
  State<_EditorFiltrosSala> createState() => _EditorFiltrosSalaState();
}

/// Uma linha de filtro da sala. As da máquina mostram quantos ainda estão livres nela, só como
/// referência; as avulsas são filtros que o elaborador acrescenta direto na sala.
class _LinhaFiltroSala {
  final FiltroModel? base;
  final int livresNaMaquina;
  TipoFiltro tipo;
  final TextEditingController quantidade;
  final TextEditingController marca;
  final TextEditingController modelo;
  final TextEditingController dimensoes;

  _LinhaFiltroSala.daMaquina({required FiltroModel this.base, required this.livresNaMaquina, int quantidadeInicial = 0})
      : tipo = base.tipo,
        quantidade = TextEditingController(text: quantidadeInicial.toString()),
        marca = TextEditingController(text: base.marca),
        modelo = TextEditingController(text: base.modelo),
        dimensoes = TextEditingController(text: base.dimensoes);

  _LinhaFiltroSala.avulsa({FiltroModel? inicial})
      : base = null,
        livresNaMaquina = 0,
        tipo = inicial?.tipo ?? TipoFiltro.h14,
        quantidade = TextEditingController(text: (inicial?.quantidade ?? 1).toString()),
        marca = TextEditingController(text: inicial?.marca ?? ''),
        modelo = TextEditingController(text: inicial?.modelo ?? ''),
        dimensoes = TextEditingController(text: inicial?.dimensoes ?? '');

  bool get avulsa => base == null;

  int get qtd => int.tryParse(quantidade.text.trim()) ?? 0;

  String get descricao {
    final detalhes = [
      [marca.text.trim(), modelo.text.trim()].where((valor) => valor.isNotEmpty).join(' '),
      dimensoes.text.trim(),
    ].where((valor) => valor.isNotEmpty).join(', ');
    return '${tipo.rotulo}${detalhes.isEmpty ? '' : ' ($detalhes)'}';
  }

  void dispose() {
    quantidade.dispose();
    marca.dispose();
    modelo.dispose();
    dimensoes.dispose();
  }
}

class _EditorFiltrosSalaState extends State<_EditorFiltrosSala> {
  final List<_LinhaFiltroSala> _linhas = [];

  static String _chave(FiltroModel filtro) => [
        filtro.tipo.name,
        filtro.marca.trim().toLowerCase(),
        filtro.modelo.trim().toLowerCase(),
        filtro.dimensoes.trim().toLowerCase(),
      ].join('|');

  @override
  void initState() {
    super.initState();
    final prototipos = <String, FiltroModel>{};
    final totais = <String, int>{};
    for (final filtro in widget.maquina.filtros) {
      final chave = _chave(filtro);
      prototipos[chave] = filtro;
      totais[chave] = (totais[chave] ?? 0) + filtro.quantidade;
    }

    final usados = <String, int>{};
    for (final sala in widget.salasExistentes
        .where((sala) => sala.handlingUnitId == widget.maquina.id && sala.id != widget.salaEmEdicaoId)) {
      for (final filtro in sala.filtros) {
        final chave = _chave(filtro);
        usados[chave] = (usados[chave] ?? 0) + filtro.quantidade;
      }
    }

    final iniciais = <String, int>{};
    final avulsosIniciais = <FiltroModel>[];
    for (final filtro in widget.filtrosIniciais) {
      final chave = _chave(filtro);
      if (prototipos.containsKey(chave)) {
        iniciais[chave] = (iniciais[chave] ?? 0) + filtro.quantidade;
      } else {
        avulsosIniciais.add(filtro);
      }
    }

    for (final entrada in totais.entries) {
      _linhas.add(
        _LinhaFiltroSala.daMaquina(
          base: prototipos[entrada.key]!,
          livresNaMaquina: (entrada.value - (usados[entrada.key] ?? 0)).clamp(0, entrada.value),
          quantidadeInicial: iniciais[entrada.key] ?? 0,
        ),
      );
    }
    for (final filtro in avulsosIniciais) {
      _linhas.add(_LinhaFiltroSala.avulsa(inicial: filtro));
    }
    _sincronizar();
  }

  void _sincronizar() {
    widget.filtros
      ..clear()
      ..addAll(
        _linhas.where((linha) => linha.qtd > 0).map(
              (linha) => FiltroModel(
                id: linha.base?.id ?? '',
                tipo: linha.tipo,
                quantidade: linha.qtd,
                localizacao: LocalizacaoFiltro.terminal,
                marca: linha.marca.text.trim(),
                modelo: linha.modelo.text.trim(),
                dimensoes: linha.dimensoes.text.trim(),
              ),
            ),
      );
  }

  void _adicionarFiltroAvulso() => setState(() {
        _linhas.add(_LinhaFiltroSala.avulsa());
        _sincronizar();
      });

  void _removerLinha(_LinhaFiltroSala linha) => setState(() {
        _linhas.remove(linha);
        linha.dispose();
        _sincronizar();
      });

  @override
  void dispose() {
    for (final linha in _linhas) {
      linha.dispose();
    }
    super.dispose();
  }

  Widget _campoQuantidade(_LinhaFiltroSala linha) {
    final acima = !linha.avulsa && linha.qtd > linha.livresNaMaquina;
    return SizedBox(
      width: 110,
      child: TextField(
        controller: linha.quantidade,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'Qtd.',
          helperText: linha.avulsa ? null : (acima ? 'Acima dos ${linha.livresNaMaquina} livres' : 'Livres: ${linha.livresNaMaquina}'),
          helperStyle: acima ? const TextStyle(color: Colors.orange) : null,
          isDense: true,
        ),
        onChanged: (_) => setState(_sincronizar),
      ),
    );
  }

  Widget _linhaDaMaquina(_LinhaFiltroSala linha) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Expanded(child: Text(linha.descricao)),
            const SizedBox(width: 12),
            _campoQuantidade(linha),
          ],
        ),
      );

  Widget _linhaAvulsa(_LinhaFiltroSala linha) {
    Widget texto(TextEditingController controller, String rotulo, double largura, {String? dica}) => SizedBox(
          width: largura,
          child: TextField(
            controller: controller,
            decoration: InputDecoration(labelText: rotulo, hintText: dica, isDense: true),
            onChanged: (_) => setState(_sincronizar),
          ),
        );
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 160,
              child: DropdownButtonFormField<TipoFiltro>(
                isExpanded: true,
                initialValue: linha.tipo,
                decoration: const InputDecoration(labelText: 'Tipo', isDense: true),
                items: TipoFiltro.values
                    .map((tipo) => DropdownMenuItem(value: tipo, child: Text(tipo.rotulo, overflow: TextOverflow.ellipsis)))
                    .toList(),
                onChanged: (tipo) => setState(() {
                  linha.tipo = tipo ?? linha.tipo;
                  _sincronizar();
                }),
              ),
            ),
            texto(linha.marca, 'Marca', 120),
            texto(linha.modelo, 'Modelo', 120),
            texto(linha.dimensoes, 'Dimensões (mm)', 140, dica: '610x610x69'),
            _campoQuantidade(linha),
            IconButton(
              tooltip: 'Remover filtro',
              icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
              onPressed: () => _removerLinha(linha),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final daMaquina = _linhas.where((linha) => !linha.avulsa).toList();
    final avulsas = _linhas.where((linha) => linha.avulsa).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (daMaquina.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('A máquina selecionada não possui filtros cadastrados.'),
          ),
        ...daMaquina.map(_linhaDaMaquina),
        ...avulsas.map(_linhaAvulsa),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _adicionarFiltroAvulso,
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Adicionar outro filtro'),
          ),
        ),
        const Text(
          'A quantidade livre na máquina é só uma referência: a sala pode ter mais filtros ou filtros diferentes.',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ],
    );
  }
}
