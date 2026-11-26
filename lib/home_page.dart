// lib/home_page.dart
import 'package:celacantoapp/editar_banco_dados_page.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'auth_service.dart'; // Importante para reconhecer o PerfilUsuario
import 'cadastro_page.dart';
import 'campo_relatorio_page.dart';
import 'database_helper.dart';
import 'elaboracao_relatorio_page.dart';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50]!,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // --- PARTE SUPERIOR: Logo (Esquerda) e Usuário (Direita) ---
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Image.asset('assets/images/celacanto_logo.png', height: 40),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Olá, $nomeUsuario',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        'Acesso: ${perfil.name.toUpperCase()}',
                        style: TextStyle(color: Colors.grey[600], fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
              const StatusSincronizacao(),

              // --- CORPO CENTRALIZADO: Menu de Botões ---
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    // Usando SingleChildScrollView para evitar estouro de tela (overflow) com os novos botões
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Botão 1: Elaboração do Relatório (redator/admin monta a estrutura pré-campo)
                          _buildMenuButton(
                            label: 'Elaboração do Relatório',
                            icon: Icons.fact_check_outlined,
                            isEnable: _temAcessoElaboracao,
                            bloqueio: 'Disponível para redator e admin.',
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => ElaboracaoRelatorioPage(
                                    emailLogado: emailUsuario,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 12),

                          // Botão 2: Utilização do Relatório (técnico/admin executam em campo)
                          _buildMenuButton(
                            label: 'Utilização do Relatório',
                            icon: Icons.edit_note_outlined,
                            isEnable: _temAcessoTecnico,
                            bloqueio: 'Disponível para técnico e admin.',
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => CampoRelatorioPage(
                                    emailLogado: emailUsuario,
                                    perfilLogado: perfil,
                                    nomeLogado: nomeUsuario,
                                    capturadorFoto: capturadorFoto,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 12),

                          // Botão 3: Projetos Realizados (consulta somente leitura, livre para todos os perfis)
                          _buildMenuButton(
                            label: 'Projetos Realizados',
                            icon: Icons.folder_copy_outlined,
                            isEnable: true,
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => ProjetosRealizadosPage(
                                    emailLogado: emailUsuario,
                                    perfil: perfil,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 12),

                          // Botão: Gestão de Ferramentas (Restrito - Supervisor/Admin)
                          _buildMenuButton(
                            label: 'Gestão de Ferramentas',
                            icon: Icons
                                .construction_outlined, // Ícone seguindo o estilo outline dos demais
                            isEnable:
                                _temAcessoAvancado, // Segue a mesma trava de segurança restrita
                            bloqueio: 'Disponível para supervisor e admin.',
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => GestaoFerramentasPage(
                                    emailLogado: emailUsuario,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 12),

                          // Botão: Perfil (Livre)
                          _buildMenuButton(
                            label: 'Perfil',
                            icon: Icons.account_circle_outlined,
                            isEnable: true,
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => PerfilPage(
                                    perfilLogado: perfil,
                                    emailLogado: emailUsuario,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 12),

                          // Botão: Cadastrar novo usuário (Restrito)
                          _buildMenuButton(
                            label: 'Cadastrar Novo Usuário',
                            icon: Icons.person_add_alt_1_outlined,
                            isEnable: _temAcessoAvancado,
                            bloqueio: 'Disponível para supervisor e admin.',
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => CadastroPage(
                                    perfilLogado: perfil,
                                    emailLogado: emailUsuario,
                                    nomeLogado: nomeUsuario,
                                  ),
                                ),
                              );
                            },
                          ),

                          // ==========================================================
                          // NOVOS BOTÕES: Renderizados e acessados apenas se for ADMIN
                          // ==========================================================
                          if (_ehAdmin) ...[
                            const SizedBox(height: 12),
                            _buildMenuButton(
                              label: 'Editar Banco de dados',
                              icon: Icons.storage_outlined,
                              isEnable:
                                  true, // Sempre ativo para quem consegue ver (Admin)
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => EditarBancoDadosPage(
                                      perfilLogado: perfil,
                                      nomeLogado: nomeUsuario,
                                      emailLogado: emailUsuario,
                                    ),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 12),

                            // Ferramentas de diagnóstico (admin), separadas das funções do dia a dia
                            Theme(
                              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                              child: ExpansionTile(
                                tilePadding: const EdgeInsets.symmetric(horizontal: 8),
                                leading: const Icon(Icons.build_circle_outlined),
                                title: const Text('Diagnóstico (admin)'),
                                children: [
                                  _buildMenuButton(
                                    label: 'Teste QR Code',
                                    icon: Icons.qr_code_scanner_outlined,
                                    isEnable: true,
                                    onPressed: () => _abrirLeitorQrCode(context),
                                  ),
                                  const SizedBox(height: 12),
                                  _buildMenuButton(
                                    label: 'Teste OCR',
                                    icon: Icons.document_scanner_outlined,
                                    isEnable: true,
                                    onPressed: () => _abrirLeitorOcr(context),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // --- PARTE INFERIOR: Versão do App ---
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      FutureBuilder<PackageInfo>(
                        future: PackageInfo.fromPlatform(),
                        builder: (context, snapshot) => Text(
                          snapshot.hasData ? 'v${snapshot.data!.version}' : '',
                          style: TextStyle(
                            color: Colors.grey[500],
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      Tooltip(
                        message: 'Sincronizar projetos pendentes',
                        child: IconButton(
                          tooltip: 'Sincronizar projetos pendentes',
                          onPressed: () => _sincronizarProjetos(context),
                          icon: const Icon(Icons.sync_outlined),
                        ),
                      ),
                    ],
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      await AuthService().sair();
                      if (!context.mounted) return;
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(
                          builder: (_) => LoginPage(capturadorFoto: capturadorFoto),
                        ),
                        (_) => false,
                      );
                    },
                    icon: const Icon(
                      Icons.exit_to_app,
                      size: 16,
                      color: Colors.red,
                    ),
                    label: const Text(
                      'Sair',
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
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

  // Componente de botão reutilizável: sem permissão, o botão fica esmaecido e explica o motivo ao toque
  Widget _buildMenuButton({
    required String label,
    required IconData icon,
    required bool isEnable,
    required VoidCallback? onPressed,
    String? bloqueio,
  }) {
    return Builder(
      builder: (context) => Opacity(
        opacity: isEnable ? 1.0 : 0.45,
        child: ElevatedButton.icon(
          onPressed: isEnable
              ? onPressed
              : () {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(content: Text(bloqueio ?? 'Sem permissão para esta função.')));
                },
          icon: Icon(icon),
          label: Text(label),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
            alignment: Alignment.centerLeft,
            elevation: isEnable ? 2 : 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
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
