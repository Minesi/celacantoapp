// lib/limpeza_cache_service.dart
// "Limpar cache e recarregar": apaga o banco local do aparelho e baixa de novo da nuvem os dados do domínio.
// Resolve aparelhos que ainda mostram projetos/cadastros já removidos do banco.
// Nunca apaga nada enquanto houver dados de campo não enviados nem sem confirmar a conexão com o servidor.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'auth_service.dart';
import 'database_helper.dart';
import 'empresa_service.dart';
import 'firestore_colecoes.dart';
import 'instrumento_service.dart';
import 'projeto_service.dart';
import 'sistema_service.dart';
import 'teste_catalogo_service.dart';
import 'usuario_service.dart';

class ResultadoLimpezaCache {
  final bool concluida;
  final String mensagem;

  const ResultadoLimpezaCache({required this.concluida, required this.mensagem});
}

/// Etapas que a limpeza executa, separadas para poder testar a ordem e as travas sem Firebase.
class EtapasLimpezaCache {
  final Future<void> Function() enviarPendencias;
  final Future<int> Function() contarPendentes;
  final Future<void> Function() confirmarServidor;
  final Future<void> Function() apagarBancoLocal;
  final Future<String> Function(void Function(String etapa) aoAvancar) baixarDados;

  const EtapasLimpezaCache({
    required this.enviarPendencias,
    required this.contarPendentes,
    required this.confirmarServidor,
    required this.apagarBancoLocal,
    required this.baixarDados,
  });
}

class LimpezaCacheService {
  final EtapasLimpezaCache _etapas;

  LimpezaCacheService(this._etapas);

  factory LimpezaCacheService.padrao({required String emailUsuario}) {
    final dbHelper = DatabaseHelper();
    final dominio = AuthService().extrairDominio(emailUsuario);
    var empresasLocais = <Map<String, dynamic>>[];
    return LimpezaCacheService(EtapasLimpezaCache(
      enviarPendencias: () async {
        await dbHelper.sincronizarProjetosPendentes();
      },
      contarPendentes: () async => (await dbHelper.idsProjetosPendentes()).length,
      confirmarServidor: () async {
        await FirebaseFirestore.instance
            .collection(FirestoreColecoes.empresas)
            .where('dominio', isEqualTo: dominio)
            .limit(1)
            .get(const GetOptions(source: Source.server))
            .timeout(DatabaseHelper.limiteNuvem);
      },
      apagarBancoLocal: () async {
        empresasLocais = await dbHelper.getEmpresas();
        await dbHelper.recriarBancoLocal();
      },
      baixarDados: (aoAvancar) => _baixarDoDominio(dbHelper, dominio, emailUsuario, empresasLocais, aoAvancar),
    ));
  }

  static Future<String> _baixarDoDominio(
    DatabaseHelper dbHelper,
    String dominio,
    String emailUsuario,
    List<Map<String, dynamic>> empresasLocais,
    void Function(String etapa) aoAvancar,
  ) async {
    aoAvancar('Baixando empresas...');
    var empresas = await EmpresaService().listarPorDominio(dominio);
    // Até a versão 1.3.0 cada empresa nova sobrescrevia a anterior do mesmo domínio na nuvem, então uma
    // empresa pode existir só neste aparelho. Ela é mantida para os projetos dela continuarem sendo baixados.
    final cnpjsDaNuvem = empresas.map((e) => e['cnpj']?.toString()).toSet();
    for (final empresa in empresasLocais) {
      final dominioLinha = empresa['dominio_empresa']?.toString() ?? '';
      if ((dominioLinha.isEmpty || dominioLinha == dominio) && !cnpjsDaNuvem.contains(empresa['cnpj']?.toString())) {
        await dbHelper.insertEmpresa(empresa);
      }
    }
    empresas = await dbHelper.getEmpresas();
    aoAvancar('Baixando sistemas...');
    await SistemaService().listarPorDominio(dominio);
    aoAvancar('Baixando instrumentos...');
    final instrumentos = await InstrumentoService().listarPorDominio(dominio);
    aoAvancar('Baixando resumos dos testes...');
    await TesteCatalogoService().listarPorDominio(dominio);
    aoAvancar('Baixando usuários...');
    await UsuarioService().listarPorDominio(dominio); // só supervisor/admin têm permissão; os demais seguem
    await _guardarUsuarioLogado(dbHelper, emailUsuario, dominio);
    aoAvancar('Baixando projetos...');
    final projetos = await ProjetoService().sincronizarDominio(
      dominio,
      onProgresso: (atual, total) => aoAvancar('Baixando projetos... $atual de $total'),
    );
    return '${projetos.length} projeto(s), ${empresas.length} empresa(s) e ${instrumentos.length} instrumento(s) '
        'carregados da nuvem.';
  }

  /// A tela de perfil usa a tabela local de usuários quando está sem internet.
  static Future<void> _guardarUsuarioLogado(DatabaseHelper dbHelper, String email, String dominio) async {
    try {
      final dados = await AuthService().buscarDadosUsuario(email);
      if (dados == null) return;
      await dbHelper.insertUsuario({
        'nome': dados['nome']?.toString() ?? '',
        'cpf': dados['cpf']?.toString() ?? '',
        'email': email.trim().toLowerCase(),
        'perfil': dados['perfil']?.toString() ?? '',
        'dominio_empresa': dados['dominio_empresa']?.toString() ?? dominio,
      });
    } catch (e) {
      debugPrint('LimpezaCacheService: perfil do usuário não regravado no aparelho: $e');
    }
  }

  Future<ResultadoLimpezaCache> limparERecarregar({void Function(String etapa)? aoAvancar}) async {
    final avisar = aoAvancar ?? (_) {};

    avisar('Enviando dados pendentes...');
    try {
      await _etapas.enviarPendencias();
    } catch (e) {
      debugPrint('LimpezaCacheService: envio de pendências falhou: $e');
    }
    final pendentes = await _etapas.contarPendentes();
    if (pendentes > 0) {
      return ResultadoLimpezaCache(
        concluida: false,
        mensagem: '$pendentes projeto(s) com dados que ainda não subiram para a nuvem. Conecte-se à internet '
            'e tente de novo. Nada foi apagado.',
      );
    }

    avisar('Verificando a conexão com o servidor...');
    try {
      await _etapas.confirmarServidor();
    } catch (e) {
      debugPrint('LimpezaCacheService: servidor indisponível: $e');
      return const ResultadoLimpezaCache(
        concluida: false,
        mensagem: 'Sem conexão com o servidor. Conecte-se à internet e tente de novo. Nada foi apagado.',
      );
    }

    avisar('Limpando o cache do aparelho...');
    await _etapas.apagarBancoLocal();

    try {
      final resumo = await _etapas.baixarDados(avisar);
      return ResultadoLimpezaCache(concluida: true, mensagem: 'Cache limpo. $resumo');
    } catch (e) {
      debugPrint('LimpezaCacheService: recarga incompleta: $e');
      return const ResultadoLimpezaCache(
        concluida: false,
        mensagem: 'O cache foi limpo, mas o download não terminou. Abra as telas com internet para completar.',
      );
    }
  }
}
