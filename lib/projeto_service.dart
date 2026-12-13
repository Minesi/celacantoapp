// lib/projeto_service.dart
// Centraliza o acesso híbrido (SQLite local + Firestore) aos projetos/relatórios,
// no mesmo padrão de empresa_service.dart e instrumento_service.dart.
import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'database_helper.dart';
import 'empresa_service.dart';
import 'execucao_projeto_service.dart';
import 'firestore_colecoes.dart';
import 'history_entry_model.dart';
import 'instrumento_model.dart';
import 'paralelismo_model.dart';
import 'projeto_model.dart';
import 'resultado_ensaio_model.dart';

class ProjetoService implements ExecucaoProjetoService {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final EmpresaService _empresaService = EmpresaService();

  /// Projetos já gravados neste aparelho, sem consultar a nuvem.
  Future<List<Map<String, dynamic>>> listarLocais() => _dbHelper.getProjetos();

  Duration get _limite => DatabaseHelper.limiteNuvem;

  /// Dispara em segundo plano o envio dos projetos pendentes (a gravação local já foi feita).
  void _enviarPendencias() {
    unawaited(_dbHelper.sincronizarProjetosPendentes().then(
      (_) {},
      onError: (Object erro, StackTrace _) => debugPrint('ProjetoService: envio adiado: $erro'),
    ));
  }

  /// Baixa da nuvem os projetos do domínio para o cache local, avisando o progresso (atual, total).
  /// Antes envia o que está pendente no aparelho; projetos ainda pendentes não são sobrescritos, e os
  /// já enviados que não existem mais na nuvem são apagados do aparelho.
  Future<List<Map<String, dynamic>>> sincronizarDominio(
    String dominio, {
    void Function(int atual, int total)? onProgresso,
  }) async {
    try {
      await _dbHelper.sincronizarProjetosPendentes();
    } catch (e) {
      debugPrint('ProjetoService: envio de pendências antes do download falhou: $e');
    }

    try {
      final empresas = await _empresaService.listarPorDominio(dominio);
      final cnpjs = empresas
          .map((e) => e['cnpj']?.toString() ?? '')
          .where((c) => c.isNotEmpty)
          .toSet()
          .toList();

      // Firestore 'whereIn' aceita no máximo 30 valores por consulta. A leitura vai direto ao servidor:
      // o cache do Firestore pode estar incompleto e faria o aparelho apagar projetos que ainda existem.
      final documentos = <String, Map<String, dynamic>>{};
      for (var i = 0; i < cnpjs.length; i += 30) {
        final lote = cnpjs.sublist(i, i + 30 > cnpjs.length ? cnpjs.length : i + 30);
        final snapshotNuvem = await _firestore
            .collection(FirestoreColecoes.projetos)
            .where('cnpjEmpresa', whereIn: lote)
            .get(const GetOptions(source: Source.server))
            .timeout(_limite);
        for (final doc in snapshotNuvem.docs) {
          documentos[doc.id] = {...doc.data(), 'id': doc.id};
        }
      }

      final lista = documentos.values.toList();
      onProgresso?.call(0, lista.length);
      for (var i = 0; i < lista.length; i++) {
        try {
          await _dbHelper.insertProjetoSincronizado(lista[i]);
        } catch (e) {
          debugPrint('ProjetoService: projeto ${lista[i]['id']} não gravado no aparelho: $e');
        }
        onProgresso?.call(i + 1, lista.length);
      }

      final removidos = await _dbHelper.removerProjetosAusentesDaNuvem(
        idsNaNuvem: documentos.keys.toSet(),
        cnpjs: cnpjs.toSet(),
      );
      if (removidos > 0) debugPrint('ProjetoService: $removidos projeto(s) removido(s) da nuvem apagado(s) do aparelho.');
    } catch (e) {
      debugPrint("ProjetoService: modo offline ativo ou erro de sincronização: $e");
    }

    return await _dbHelper.getProjetos();
  }

  Future<List<Map<String, dynamic>>> listarPorDominio(String dominio) => sincronizarDominio(dominio);

  /// Grava um projeto recém-elaborado primeiro no aparelho (já pendente de envio) e depois tenta a nuvem.
  /// Sem internet, a elaboração conclui do mesmo jeito e o projeto sobe quando a conexão voltar.
  Future<void> salvarNovoProjeto(
    ProjetoModel projeto, {
    required String operadorResponsavel,
    String templateUtilizado = '',
    DateTime? dataCriacao,
  }) async {
    final mapaCompleto = projeto.toMap()
      ..['dataCriacao'] = (dataCriacao ?? DateTime.now()).toIso8601String()
      ..['operadorResponsavel'] = operadorResponsavel
      ..['templateUtilizado'] = templateUtilizado;

    final mapaSqlite = Map<String, dynamic>.from(mapaCompleto)
      ..remove('salas')
      ..remove('handlingUnits');
    await _dbHelper.insertProjeto(mapaSqlite);

    await _dbHelper.substituirSalasDoProjeto(
      projeto.id,
      projeto.salas.map((s) => s.toMap()).toList(),
    );

    await _dbHelper.deleteHandlingUnitsPorProjeto(projeto.id);
    for (final handlingUnit in projeto.handlingUnits) {
      await _dbHelper.insertHandlingUnit({
        'id': handlingUnit.id,
        'projetoId': projeto.id,
        'nome': handlingUnit.nome,
        'numero': handlingUnit.numero,
        'temFiltroTerminal': handlingUnit.temFiltroTerminal ? 1 : 0,
        'qtdFiltrosTerminais': handlingUnit.qtdFiltrosTerminais,
      });
      await _dbHelper.deleteFiltrosPorHandlingUnit(handlingUnit.id);
      for (final filtro in handlingUnit.filtros) {
        await _dbHelper.insertFiltro({
          ...filtro.toMap(),
          'handlingUnitId': handlingUnit.id,
        });
      }
    }

    try {
      await _firestore
          .collection(FirestoreColecoes.projetos)
          .doc(projeto.id)
          .set(mapaCompleto)
          .timeout(_limite);
    } catch (e) {
      debugPrint('ProjetoService: projeto ${projeto.id} salvo apenas localmente (offline): $e');
    }
    _enviarPendencias();
  }

  /// Chave de separação dos pré-relatórios: empresa + tipo de teste + área + data até o minuto.
  static String chaveSeparacao({
    required String cnpjEmpresa,
    required String tipoProjeto,
    required String area,
    required DateTime dataHora,
  }) {
    final minuto = dataHora.toIso8601String().substring(0, 16);
    return '${cnpjEmpresa.trim()}|${tipoProjeto.trim().toLowerCase()}|${area.trim().toLowerCase()}|$minuto';
  }

  Future<bool> existeDuplicata({
    required String cnpjEmpresa,
    required String tipoProjeto,
    required String area,
    required DateTime dataHora,
  }) async {
    final chave = chaveSeparacao(
      cnpjEmpresa: cnpjEmpresa,
      tipoProjeto: tipoProjeto,
      area: area,
      dataHora: dataHora,
    );
    final projetos = await _dbHelper.getProjetos();
    return projetos.any((p) {
      final data = DateTime.tryParse(p['dataCriacao']?.toString() ?? '');
      if (data == null) return false;
      return chaveSeparacao(
            cnpjEmpresa: p['cnpjEmpresa']?.toString() ?? '',
            tipoProjeto: p['tipoProjeto']?.toString() ?? '',
            area: p['area']?.toString() ?? '',
            dataHora: data,
          ) ==
          chave;
    });
  }

  /// Envia os pontos de leitura locais do projeto para o doc do Firestore, para que o supervisor
  /// veja os resultados na aprovação mesmo em outro aparelho. Com [exigirSincronizacao], espera a
  /// confirmação da nuvem e lança o erro se ela não vier.
  @override
  /// [incluirResultados]: a revisão recalculou a conformidade/média de algum ensaio e os resultados
  /// seguem junto com as leituras corrigidas.
  Future<void> sincronizarPontosLeitura(
    String projetoId, {
    bool exigirSincronizacao = false,
    bool incluirResultados = false,
  }) async {
    if (exigirSincronizacao) {
      final pontos = await _dbHelper.getPontosLeituraPorProjeto(projetoId);
      await _firestore
          .collection(FirestoreColecoes.projetos)
          .doc(projetoId)
          .set({
            'pontosLeitura': pontos,
            if (incluirResultados) 'resultadosEnsaios': await _dbHelper.getResultadosEnsaioPorProjeto(projetoId),
          }, SetOptions(merge: true))
          .timeout(_limite);
    }
    _enviarPendencias();
  }

  static List<Map<String, dynamic>> _historicoLocal(Map<String, dynamic> projetoAtual) {
    final historicoBruto = projetoAtual['history']?.toString() ?? '';
    return historicoBruto.isEmpty
        ? <Map<String, dynamic>>[]
        : List<Map<String, dynamic>>.from(jsonDecode(historicoBruto));
  }

  Future<Map<String, dynamic>> _projetoLocal(String projetoId) async {
    final projetosLocais = await _dbHelper.getProjetos();
    return projetosLocais.firstWhere(
      (p) => p['id'].toString() == projetoId,
      orElse: () => <String, dynamic>{},
    );
  }

  @override
  Future<void> adicionarHistorico(
    String projetoId,
    HistoryEntry entrada,
  ) async {
    final projetoAtual = await _projetoLocal(projetoId);
    final historicoAtual = _historicoLocal(projetoAtual)
      ..add(entrada.toMap());
    await _dbHelper.atualizarStatusEHistoricoProjeto(
      projetoId,
      novoStatus: projetoAtual['status']?.toString() ?? StatusRelatorio.rascunho.name,
      historicoCompleto: historicoAtual,
    );
    _enviarPendencias();
  }

  /// Persiste apenas o vínculo de instrumentos escaneados em campo (sem regravar salas/handling
  /// units), usado quando o técnico associa ferramentas durante a execução de um ensaio.
  @override
  Future<void> atualizarFerramentasEscaneadas(
    String projetoId,
    Map<String, List<InstrumentoModel>> ferramentas,
  ) async {
    final mapaSerializado = ferramentas.map(
      (k, v) => MapEntry(k, v.map((i) => i.toMap()).toList()),
    );
    await _dbHelper.atualizarFerramentasEscaneadasProjeto(projetoId, mapaSerializado);
    _enviarPendencias();
  }

  Future<void> atualizarParalelismo(
    String projetoId,
    RegistroParalelismo registro,
  ) async {
    await _dbHelper.atualizarParalelismoProjeto(projetoId, registro.toMap());
    _enviarPendencias();
  }

  @override
  Future<void> salvarResultadoEnsaio(ResultadoEnsaioModel resultado) async {
    await _dbHelper.inserirResultadoEnsaio(resultado.toMap());
    _enviarPendencias();
  }

  /// Avança o status do fluxo de aprovação (rascunho -> pronto_para_campo -> em_revisao ->
  /// aprovado) e acrescenta uma entrada no histórico de auditoria.
  /// Com [exigirSincronizacao] (aprovações), a nuvem precisa confirmar antes: se falhar, o erro é lançado
  /// e nada muda no aparelho. Sem ele (campo), grava no aparelho e envia quando houver conexão.
  Future<void> registrarHistoricoEAtualizarStatus(
    String projetoId, {
    required StatusRelatorio novoStatus,
    required HistoryEntry novaEntrada,
    bool exigirSincronizacao = false,
  }) async {
    if (exigirSincronizacao) {
      await _firestore
          .collection(FirestoreColecoes.projetos)
          .doc(projetoId)
          .set({
            'status': novoStatus.name,
            // arrayUnion acrescenta só a nova entrada ao histórico que já está no servidor. Enviar a
            // lista local inteira falhava nas regras (historicoNaoReduzido) quando o aparelho tinha um
            // histórico mais curto que o da nuvem.
            'history': FieldValue.arrayUnion([novaEntrada.toMap()]),
          }, SetOptions(merge: true))
          .timeout(_limite);
    }

    final projetoAtual = await _projetoLocal(projetoId);
    final historicoAtual = _historicoLocal(projetoAtual)
      ..add(novaEntrada.toMap());
    await _dbHelper.atualizarStatusEHistoricoProjeto(
      projetoId,
      novoStatus: novoStatus.name,
      historicoCompleto: historicoAtual,
    );
    _enviarPendencias();
  }
}
