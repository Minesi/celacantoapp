// lib/sistema_service.dart
// Centraliza o acesso híbrido (SQLite local + Firestore) aos sistemas (ex.: "HDA04"),
// no mesmo padrão de empresa_service.dart. Sistema é reutilizável entre relatórios do mesmo cliente.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'database_helper.dart';
import 'firestore_colecoes.dart';
import 'sistema_model.dart';

class SistemaService {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Linhas locais anteriores à migração ficam sem 'dominio_empresa'; são sempre incluídas
  // para não sumirem da tela após este filtro por domínio (mesmo critério de empresa_service.dart).
  List<Map<String, dynamic>> _filtrarPorDominio(List<Map<String, dynamic>> lista, String dominio) {
    return lista.where((s) {
      final dominioLinha = (s['dominio_empresa'] ?? '').toString();
      return dominioLinha.isEmpty || dominioLinha == dominio;
    }).toList();
  }

  /// Sincroniza os sistemas do domínio a partir do Firestore para o cache local
  /// e retorna a lista local já atualizada, convertida para SistemaModel.
  Future<List<SistemaModel>> listarPorDominio(String dominio) async {
    try {
      final snapshotNuvem = await _firestore
          .collection(FirestoreColecoes.sistemas)
          .where('dominio', isEqualTo: dominio)
          .get();

      for (final doc in snapshotNuvem.docs) {
        final sistema = SistemaModel.fromFirestore(doc.data(), doc.id);
        await _dbHelper.insertSistema(sistema.toMap());
      }
    } catch (e) {
      debugPrint("SistemaService: modo offline ativo ou erro de sincronização: $e");
    }

    final dadosLocais = await _dbHelper.getSistemas();
    return _filtrarPorDominio(dadosLocais, dominio).map((m) => SistemaModel.fromMap(m)).toList();
  }

  /// Cria um novo sistema no Firestore e reflete no cache local com o ID gerado.
  Future<SistemaModel> criarSistema(SistemaModel sistema) async {
    // O ID é gerado no aparelho, então a gravação não precisa esperar a nuvem para seguir sem internet.
    final docRef = _firestore.collection(FirestoreColecoes.sistemas).doc();
    try {
      await docRef.set(sistema.toFirestore()).timeout(DatabaseHelper.limiteNuvem);
    } catch (e) {
      debugPrint('SistemaService: sistema ${docRef.id} enviado depois (offline?): $e');
    }
    final sistemaComId = SistemaModel(
      id: docRef.id,
      nome: sistema.nome,
      areasAtendidas: sistema.areasAtendidas,
      dominioEmpresa: sistema.dominioEmpresa,
    );
    await _dbHelper.insertSistema(sistemaComId.toMap());
    return sistemaComId;
  }

  /// Exclui uma identificação que nenhum relatório usa. Retorna a mensagem de bloqueio quando ela está
  /// em uso (local ou na nuvem) ou quando não há conexão para conferir; `null` se excluída.
  Future<String?> excluirSistema(SistemaModel sistema) async {
    if (await _dbHelper.contarProjetosDoSistema(sistema.id) > 0) {
      return 'A identificação "${sistema.nome}" é usada em relatório(s) e não pode ser excluída.';
    }
    try {
      final emUso = await _firestore
          .collection(FirestoreColecoes.projetos)
          .where('sistemaId', isEqualTo: sistema.id)
          .limit(1)
          .get();
      if (emUso.docs.isNotEmpty) {
        return 'A identificação "${sistema.nome}" é usada em relatório(s) e não pode ser excluída.';
      }
      await _firestore.collection(FirestoreColecoes.sistemas).doc(sistema.id).delete();
    } catch (e) {
      debugPrint('SistemaService: falha ao excluir ${sistema.id}: $e');
      return 'Não foi possível excluir agora. Verifique a conexão e tente de novo.';
    }
    await _dbHelper.deleteSistema(sistema.id);
    return null;
  }
}
