// lib/home_page.dart
import 'package:celacantoapp/editar_banco_dados_page.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'app_theme.dart';
import 'auth_service.dart'; // Importante para reconhecer o PerfilUsuario
import 'cadastro_page.dart';
import 'configuracao_autenticador_page.dart';
import 'campo_relatorio_page.dart';
import 'database_helper.dart';
import 'elaboracao_relatorio_page.dart';
import 'limpeza_cache_service.dart';
import 'perfil_page.dart';
import 'projetos_realizados_page.dart';
import 'qr_code_scanner_page.dart';
import 'gestao_ferramentas_page.dart';
import 'main.dart' show LoginPage;
import 'status_sincronizacao.dart';
import 'captura_ocr_page.dart'; // Import da nova página de captura OCR (Teste)

class HomePage extends StatelessWidget {
  final PerfilUsuario perfil;
  final String nomeUsuario;
  final String
  emailUsuario; // Ajustado de dynamic para String para evitar conflitos de tipo
  final Future<String?> Function(BuildContext context)? capturadorFoto;

  const HomePage({
    super.key,
    required this.perfil,
    required this.nomeUsuario,
    required this.emailUsuario,
    this.capturadorFoto,
  });

  // Regra de negócio: Apenas Supervisor e Admin podem acessar
  bool get _temAcessoAvancado {
    return perfil == PerfilUsuario.supervisor || perfil == PerfilUsuario.admin;
  }

  // Regra de negócio exclusiva para os novos botões: Apenas Admin pode acessar
  bool get _ehAdmin {
    return perfil == PerfilUsuario.admin;
  }

  // Elaboração do relatório prévio: equipe de redação/admin
  bool get _temAcessoElaboracao {
    return perfil == PerfilUsuario.redator || perfil == PerfilUsuario.admin;
  }

  // Utilização do relatório em campo: técnico/admin
  bool get _temAcessoTecnico {
    return perfil == PerfilUsuario.tecnico || perfil == PerfilUsuario.admin;
  }

  List<_ItemMenu> _itensMenu(BuildContext context) {
    void abrir(Widget pagina) => Navigator.push(context, MaterialPageRoute(builder: (_) => pagina));
    return [
      _ItemMenu(
        label: 'Elaboração do Relatório',
        descricao: 'Monte a estrutura do relatório antes do campo.',
        icon: Icons.fact_check_outlined,
        cor: const Color(0xFF0B5394),
        habilitado: _temAcessoElaboracao,
        bloqueio: 'Disponível para redator e admin.',
        onTap: () => abrir(ElaboracaoRelatorioPage(emailLogado: emailUsuario)),
      ),
      _ItemMenu(
        label: 'Utilização do Relatório',
        descricao: 'Execute os ensaios em campo e registre as leituras.',
        icon: Icons.edit_note_outlined,
        cor: const Color(0xFF2E9E5B),
        habilitado: _temAcessoTecnico,
        bloqueio: 'Disponível para técnico e admin.',
        onTap: () => abrir(CampoRelatorioPage(
          emailLogado: emailUsuario,
          perfilLogado: perfil,
          nomeLogado: nomeUsuario,
          capturadorFoto: capturadorFoto,
        )),
      ),
      _ItemMenu(
        label: 'Projetos Realizados',
        descricao: 'Consulte, aprove e baixe os relatórios.',
        icon: Icons.folder_copy_outlined,
        cor: const Color(0xFF6A4FB3),
        habilitado: true,
        onTap: () => abrir(ProjetosRealizadosPage(emailLogado: emailUsuario, perfil: perfil)),
      ),
      _ItemMenu(
        label: 'Gestão de Ferramentas',
        descricao: 'Cadastre instrumentos e acompanhe as calibrações.',
        icon: Icons.construction_outlined,
        cor: const Color(0xFFE08A00),
        habilitado: _temAcessoAvancado,
        bloqueio: 'Disponível para supervisor e admin.',
        onTap: () => abrir(GestaoFerramentasPage(emailLogado: emailUsuario)),
      ),
      // Configuração do Autenticador: visível apenas para Supervisor/Admin
      if (_temAcessoAvancado)
        _ItemMenu(
          label: 'Configuração do Autenticador',
          descricao: 'Autenticador de liberação e autorização offline.',
          icon: Icons.verified_user_outlined,
          cor: const Color(0xFF00897B),
          habilitado: true,
          onTap: () => abrir(ConfiguracaoAutenticadorPage(emailLogado: emailUsuario, nomeLogado: nomeUsuario)),
        ),
      _ItemMenu(
        label: 'Perfil',
        descricao: 'Seus dados e alteração de senha.',
        icon: Icons.account_circle_outlined,
        cor: const Color(0xFF546E7A),
        habilitado: true,
        onTap: () => abrir(PerfilPage(perfilLogado: perfil, emailLogado: emailUsuario)),
      ),
      _ItemMenu(
        label: 'Limpar Cache e Recarregar',
        descricao: 'Apaga os dados guardados no aparelho e baixa a versão atual do banco.',
        icon: Icons.cleaning_services_outlined,
        cor: const Color(0xFF8D6E63),
        habilitado: true,
        onTap: () => _limparCache(context),
      ),
      _ItemMenu(
        label: 'Cadastrar Novo Usuário',
        descricao: 'Crie acessos para a equipe.',
        icon: Icons.person_add_alt_1_outlined,
        cor: const Color(0xFFC2185B),
        habilitado: _temAcessoAvancado,
        bloqueio: 'Disponível para supervisor e admin.',
        onTap: () => abrir(CadastroPage(perfilLogado: perfil, emailLogado: emailUsuario, nomeLogado: nomeUsuario)),
      ),
      if (_ehAdmin)
        _ItemMenu(
          label: 'Editar Banco de dados',
          descricao: 'Manutenção dos cadastros (admin).',
          icon: Icons.storage_outlined,
          cor: const Color(0xFF37474F),
          habilitado: true,
          onTap: () => abrir(EditarBancoDadosPage(perfilLogado: perfil, nomeLogado: nomeUsuario, emailLogado: emailUsuario)),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final margem = Tela.margem(context);
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildCabecalho(context),
          const StatusSincronizacao(),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(margem, 24, margem, 24),
              child: ConteudoResponsivo(
                larguraMaxima: 1200,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Menu principal', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('Escolha uma função para começar.', style: TextStyle(color: Colors.blueGrey[600])),
                    const SizedBox(height: 20),
                    _GradeMenu(itens: _itensMenu(context)),
                    if (_ehAdmin) ...[
                      const SizedBox(height: 24),
                      Theme(
                        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(horizontal: 8),
                          leading: const Icon(Icons.build_circle_outlined),
                          title: const Text('Diagnóstico (admin)'),
                          childrenPadding: const EdgeInsets.only(top: 8),
                          children: [
                            _GradeMenu(itens: [
                              _ItemMenu(
                                label: 'Teste QR Code',
                                descricao: 'Valida a leitura de etiquetas.',
                                icon: Icons.qr_code_scanner_outlined,
                                cor: const Color(0xFF455A64),
                                habilitado: true,
                                onTap: () => _abrirLeitorQrCode(context),
                              ),
                              _ItemMenu(
                                label: 'Teste OCR',
                                descricao: 'Valida a leitura de displays.',
                                icon: Icons.document_scanner_outlined,
                                cor: const Color(0xFF455A64),
                                habilitado: true,
                                onTap: () => _abrirLeitorOcr(context),
                              ),
                            ]),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FutureBuilder<PackageInfo>(
              future: PackageInfo.fromPlatform(),
              builder: (context, snapshot) => Text(
                snapshot.hasData ? 'Celacanto Relatórios · v${snapshot.data!.version}' : '',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.blueGrey[400], fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCabecalho(BuildContext context) {
    final compacta = Tela.ehCompacta(context);
    final margem = Tela.margem(context);
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [AppCores.azulEscuro, AppCores.azul]),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(margem, 14, margem - 8, 14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                child: Image.asset('assets/images/celacanto_logo.png', height: compacta ? 30 : 38),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Olá, $nomeUsuario',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(20)),
                      child: Text(
                        'Acesso: ${perfil.name.toUpperCase()}',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Sincronizar projetos pendentes',
                onPressed: () => _sincronizarProjetos(context),
                icon: const Icon(Icons.sync_outlined, color: Colors.white),
              ),
              compacta
                  ? IconButton(
                      tooltip: 'Sair',
                      onPressed: () => _sair(context),
                      icon: const Icon(Icons.logout, color: Colors.white),
                    )
                  : TextButton.icon(
                      onPressed: () => _sair(context),
                      icon: const Icon(Icons.logout, size: 18, color: Colors.white),
                      label: const Text('Sair', style: TextStyle(color: Colors.white)),
                    ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _sair(BuildContext context) async {
    await AuthService().sair();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => LoginPage(capturadorFoto: capturadorFoto)),
      (_) => false,
    );
  }

  Future<void> _sincronizarProjetos(BuildContext context) async {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final sincronizados = await DatabaseHelper()
          .sincronizarProjetosPendentes();
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            sincronizados == 0
                ? 'Nenhum projeto pendente para sincronizar.'
                : '$sincronizados projeto(s) sincronizado(s) com sucesso.',
          ),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Falha ao sincronizar projetos: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _limparCache(BuildContext context) async {
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Limpar cache e recarregar?'),
        content: const Text(
          'Os dados guardados neste aparelho serão apagados e baixados de novo do banco, já atualizados.\n\n'
          'Antes disso, o app envia o que estiver pendente. Se algum dado de campo não puder ser enviado, '
          'nada é apagado. É preciso estar com internet.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Limpar e recarregar')),
        ],
      ),
    );
    if (confirmou != true || !context.mounted) return;

    final etapa = ValueNotifier<String>('Preparando...');
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: 20),
              Expanded(
                child: ValueListenableBuilder<String>(
                  valueListenable: etapa,
                  builder: (_, texto, _) => Text(texto),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    ResultadoLimpezaCache resultado;
    try {
      resultado = await LimpezaCacheService.padrao(emailUsuario: emailUsuario)
          .limparERecarregar(aoAvancar: (texto) => etapa.value = texto);
    } catch (e) {
      resultado = ResultadoLimpezaCache(concluida: false, mensagem: 'Não foi possível limpar o cache: $e');
    }
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(
          resultado.concluida ? Icons.check_circle_outline : Icons.warning_amber_outlined,
          color: resultado.concluida ? Colors.green : Colors.orange,
        ),
        title: Text(resultado.concluida ? 'Dados atualizados' : 'Limpeza não concluída'),
        content: Text(resultado.mensagem),
        actions: [FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
      ),
    );
  }

  // --- FUNÇÃO ASSÍNCRONA DO QR CODE ---
  Future<void> _abrirLeitorQrCode(BuildContext context) async {
    final String? resultadoQrCode = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const QrCodeScannerPage()),
    );

    if (resultadoQrCode == null) return;
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('QR Code lido com sucesso: $resultadoQrCode'),
        backgroundColor: Colors.blueAccent,
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: 'OK',
          textColor: Colors.white,
          onPressed: () {},
        ),
      ),
    );
  }

  // --- FUNÇÃO ASSÍNCRONA DO OCR (CORRIGIDA) ---
  Future<void> _abrirLeitorOcr(BuildContext context) async {
    //Abre a tela da câmera do OCR de forma limpa (Modo Teste) e aguarda o retorno
    final List<String>? leiturasDetectadas = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(
        builder: (context) => const CapturaOcrPage(nomeFerramenta: 'Teste'),
      ),
    );
    // Se cancelou ou voltou sem ler nada, encerra a função
    if (leiturasDetectadas == null || leiturasDetectadas.isEmpty) return;

    // Verificação de segurança para contextos assíncronos
    if (!context.mounted) return;

    final textoDetectado = leiturasDetectadas.join(', ');

    // Apresenta o resultado que o OCR extraiu no display em uma modal da Home
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.document_scanner, color: Colors.orange),
              SizedBox(width: 8),
              Text('Texto Lido via OCR (Teste)'),
            ],
          ),
          content: SingleChildScrollView(
            child: Text(
              textoDetectado,
              style: const TextStyle(
                fontSize: 16,
                fontFamily: 'Courier',
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Fechar'),
            ),
          ],
        );
      },
    );
  }
}

class _ItemMenu {
  final String label;
  final String descricao;
  final IconData icon;
  final Color cor;
  final bool habilitado;
  final String? bloqueio;
  final VoidCallback onTap;

  const _ItemMenu({
    required this.label,
    required this.descricao,
    required this.icon,
    required this.cor,
    required this.habilitado,
    required this.onTap,
    this.bloqueio,
  });
}

/// Grade de atalhos: 1 coluna no celular, 2 no tablet e 3 no computador.
class _GradeMenu extends StatelessWidget {
  final List<_ItemMenu> itens;

  const _GradeMenu({required this.itens});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const espaco = 14.0;
        final largura = constraints.maxWidth;
        final colunas = largura >= 900 ? 3 : (largura >= 560 ? 2 : 1);
        // Linhas com IntrinsicHeight: os cartões de uma mesma linha ficam com a mesma altura.
        return Column(
          children: [
            for (var i = 0; i < itens.length; i += colunas) ...[
              if (i > 0) const SizedBox(height: espaco),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + colunas; j++) ...[
                      if (j > i) const SizedBox(width: espaco),
                      Expanded(child: j < itens.length ? _CartaoMenu(item: itens[j]) : const SizedBox()),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _CartaoMenu extends StatelessWidget {
  final _ItemMenu item;

  const _CartaoMenu({required this.item});

  @override
  Widget build(BuildContext context) {
    // Sem permissão, o cartão fica esmaecido e explica o motivo ao toque.
    return Semantics(
      button: true,
      enabled: item.habilitado,
      label: '${item.label}. ${item.descricao}',
      excludeSemantics: true,
      onTap: item.habilitado ? item.onTap : null,
      child: Opacity(
      opacity: item.habilitado ? 1 : 0.5,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: item.habilitado
              ? item.onTap
              : () => ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text(item.bloqueio ?? 'Sem permissão para esta função.'))),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(color: item.cor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                  child: Icon(item.icon, color: item.cor),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                      const SizedBox(height: 4),
                      Text(item.descricao, style: TextStyle(color: Colors.blueGrey[600], fontSize: 13)),
                    ],
                  ),
                ),
                Icon(item.habilitado ? Icons.chevron_right : Icons.lock_outline, color: Colors.blueGrey[300]),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}
