// lib/main.dart
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
// Importa o openDatabase global
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'app_theme.dart';
import 'atualizacao_windows_dialog.dart';
import 'atualizacao_windows_service.dart';
import 'auth_service.dart';
import 'database_helper.dart';
import 'database_recovery_page.dart';
import 'home_page.dart';
import 'offline_authorization_service.dart';
import 'pasta_banco_desktop.dart';

final AuthService _authService = AuthService();

/// Navegador do app: a atualização do Windows abre o diálogo de progresso por ele.
final GlobalKey<NavigatorState> navegadorRaiz = GlobalKey<NavigatorState>();

void main() async {
  // CRUCIAL: Garante que os canais de plataforma nativos estejam vinculados ao motor C++
  // antes de qualquer inicialização ou registro de plugin, sanando o erro de Isolate no Windows.
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true, // Garante que os dados fiquem salvos no disco
    cacheSizeBytes: -1, // Cache sem limite rígido
  );
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await _usarPastaDeDadosDoUsuario();
  }

  final dbHelper = DatabaseHelper();
  Object? erroBancoLocal;
  try {
    await dbHelper.database;
  } catch (erro, stackTrace) {
    erroBancoLocal = erro;
    debugPrint('Falha ao inicializar o banco local: $erro\n$stackTrace');
  }
  if (erroBancoLocal == null) {
    // Em segundo plano: sem internet, a abertura do app não fica esperando a nuvem.
    unawaited(
      dbHelper.sincronizarProjetosPendentes().then(
        (_) {},
        onError: (Object erro, StackTrace stackTrace) {
          debugPrint('Falha na sincronização inicial de projetos: $erro\n$stackTrace');
        },
      ),
    );
    _observarRetornoDaConectividade(dbHelper);
  }

  runApp(MyApp(erroBancoLocal: erroBancoLocal));
  if (AtualizacaoWindowsService.suportado) unawaited(verificarAtualizacaoAoAbrir(navegadorRaiz));
}

/// Banco do computador na pasta de dados do usuário (ver lib/pasta_banco_desktop.dart). Se algo falhar,
/// o app segue com a pasta antiga para não deixar o usuário sem os dados.
Future<void> _usarPastaDeDadosDoUsuario() async {
  try {
    final pasta = p.join((await getApplicationSupportDirectory()).path, 'databases');
    for (final antiga in PastaBancoDesktop.pastasAntigas()) {
      final copiou = await PastaBancoDesktop.migrar(
        pastaAntiga: antiga,
        pastaNova: pasta,
        nomeDoArquivo: DatabaseHelper.nomePadraoDoArquivo,
      );
      if (copiou) {
        debugPrint('Banco local copiado de $antiga para $pasta');
        break;
      }
    }
    await databaseFactory.setDatabasesPath(pasta);
  } catch (erro) {
    debugPrint('Banco local mantido na pasta antiga: $erro');
  }
}

void _observarRetornoDaConectividade(DatabaseHelper dbHelper) {
  Connectivity().onConnectivityChanged.listen((resultados) {
    if (!resultados.any((resultado) => resultado != ConnectivityResult.none)) {
      return;
    }

    unawaited(
      OfflineAuthorizationService.instance.sincronizarChavesOnline().then(
        (_) {},
        onError: (Object erro, StackTrace _) {
          debugPrint(
            'Falha ao sincronizar chaves de autorização offline: $erro',
          );
        },
      ),
    );
    unawaited(
      dbHelper.sincronizarProjetosPendentes().then(
        (sincronizados) {
          if (sincronizados > 0) {
            debugPrint(
              '$sincronizados projeto(s) sincronizado(s) após retorno da conexão.',
            );
          }
        },
        onError: (Object erro, StackTrace _) {
          debugPrint('Falha ao sincronizar após retorno da conexão: $erro');
        },
      ),
    );
  });
}

class MyApp extends StatelessWidget {
  final Object? erroBancoLocal;
  final Future<String?> Function(BuildContext context)? capturadorFoto;

  const MyApp({super.key, this.erroBancoLocal, this.capturadorFoto});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navegadorRaiz,
      debugShowCheckedModeBanner: false,
      title: 'Ocrion Relatórios',
      theme: AppTheme.claro,
      home: erroBancoLocal == null
          ? PaginaInicial(capturadorFoto: capturadorFoto)
          : DatabaseRecoveryPage(
              onRecuperado: () =>
                  _observarRetornoDaConectividade(DatabaseHelper()),
              paginaInicial: (_) => PaginaInicial(capturadorFoto: capturadorFoto),
            ),
    );
  }
}

/// Abre direto a tela inicial quando há sessão ativa; senão, o login.
class PaginaInicial extends StatefulWidget {
  final Future<String?> Function(BuildContext context)? capturadorFoto;

  const PaginaInicial({super.key, this.capturadorFoto});

  @override
  State<PaginaInicial> createState() => _PaginaInicialState();
}

class _PaginaInicialState extends State<PaginaInicial> {
  late final Future<UsuarioLogado?> _sessao = _restaurar();

  Future<UsuarioLogado?> _restaurar() async {
    try {
      final usuario = await _authService.restaurarSessao().timeout(const Duration(seconds: 10));
      if (usuario != null) {
        unawaited(
          OfflineAuthorizationService.instance
              .sincronizarChavesOnline()
              .timeout(const Duration(seconds: 15))
              .then(
                (_) {},
                onError: (Object erro, StackTrace _) {
                  debugPrint('Falha ao sincronizar autorizações offline ao reabrir: $erro');
                },
              ),
        );
      }
      return usuario;
    } catch (erro) {
      debugPrint('Sessão anterior não restaurada: $erro');
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<UsuarioLogado?>(
      future: _sessao,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final usuario = snapshot.data;
        if (usuario == null) return LoginPage(capturadorFoto: widget.capturadorFoto);
        return HomePage(
          perfil: usuario.perfil,
          nomeUsuario: usuario.nome,
          emailUsuario: usuario.email,
          capturadorFoto: widget.capturadorFoto,
        );
      },
    );
  }
}

class LoginPage extends StatefulWidget {
  final Future<String?> Function(BuildContext context)? capturadorFoto;

  const LoginPage({super.key, this.capturadorFoto});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailRecuperacaoController =
      TextEditingController(); // Novo controlador para recuperação

  bool _obscurePassword = true;
  bool _modoRecuperacao = false; // Define se exibe o Login ou a Recuperação

  @override
  void initState() {
    super.initState();
    _lembrarUltimoEmail();
  }

  Future<void> _lembrarUltimoEmail() async {
    try {
      final email = await _authService.ultimoEmailDeLogin().timeout(const Duration(seconds: 2));
      if (mounted && _emailController.text.isEmpty) _emailController.text = email;
    } catch (_) {
      // Sem e-mail lembrado, o campo fica vazio.
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailRecuperacaoController.dispose();
    super.dispose();
  }

  void _submitLogin() async {
    if (_formKey.currentState!.validate()) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );

      UsuarioLogado? perfilLogado = await _authService.loginLocal(
        _emailController.text,
        _passwordController.text,
      );

      if (!mounted) return;
      Navigator.of(context).pop(); // Fecha o carregamento

      if (perfilLogado != null) {
        unawaited(
          OfflineAuthorizationService.instance
              .sincronizarChavesOnline()
              .timeout(const Duration(seconds: 15))
              .then(
                (_) {},
                onError: (Object erro, StackTrace _) {
                  debugPrint(
                    'Falha ao sincronizar autorizações offline após login: $erro',
                  );
                },
              ),
        );
        unawaited(
          DatabaseHelper()
              .sincronizarProjetosPendentes()
              .timeout(const Duration(seconds: 10))
              .then(
                (_) {},
                onError: (Object erro, StackTrace _) {
                  debugPrint(
                    'Falha ao sincronizar projetos pendentes após login: $erro',
                  );
                },
              ),
        );
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => HomePage(
              perfil: perfilLogado.perfil,
              nomeUsuario: perfilLogado.nome,
              emailUsuario: _emailController.text,
              capturadorFoto: widget.capturadorFoto,
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_authService.mensagemErroLogin),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // Função atualizada para processar o pedido real de redefinição via Firebase Auth
  void _submitRecuperacao() async {
    if (_formKey.currentState!.validate()) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );

      final email = _emailRecuperacaoController.text.trim();

      // Realiza a chamada direta para o envio do e-mail do Firebase Auth
      bool enviado = await _authService.enviarEmailRecuperacao(email);

      if (!mounted) return;
      Navigator.of(context).pop(); // Fecha o carregamento

      if (enviado) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'E-mail de recuperação enviado para $email com sucesso! Verifique sua caixa de entrada.',
            ),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 4),
          ),
        );

        _emailRecuperacaoController.clear();
        setState(() {
          _modoRecuperacao =
              false; // Retorna automaticamente para a tela de login
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Erro: Não foi possível enviar o e-mail. Verifique se o e-mail está cadastrado e correto.',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final larga = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (larga) const Expanded(child: _PainelMarcaLogin()),
          Expanded(
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24.0),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(32, 36, 32, 28),
                        child: Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Image.asset('assets/images/ocrion_logo.jpg', height: 100),
                  const SizedBox(height: 16),

                  // Título dinâmico baseado no modo atual
                  Text(
                    _modoRecuperacao ? 'Recuperar Senha' : 'Bem-vindo de volta',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 40),

                  // Alternância de layouts usando condicionais de árvore de Widgets do Dart
                  if (!_modoRecuperacao) ...[
                    // --- LAYOUT DO LOGIN TRADICIONAL ---
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      onFieldSubmitted: (_) =>
                          FocusScope.of(context).nextFocus(),
                      decoration: const InputDecoration(
                        labelText: 'E-mail ou Usuário',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Por favor, insira seu e-mail ou usuário';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submitLogin(),
                      decoration: InputDecoration(
                        labelText: 'Senha',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword ? 'Mostrar senha' : 'Ocultar senha',
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off
                                : Icons.visibility,
                          ),
                          onPressed: () {
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Por favor, insira sua senha';
                        }
                        return null;
                      },
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () {
                          // Altera o estado do formulário para exibir o modo de recuperação
                          setState(() {
                            _modoRecuperacao = true;
                          });
                        },
                        child: const Text(
                          'Esqueceu a senha?',
                          style: TextStyle(
                            color: AppCores.azul,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _submitLogin,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Entrar',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ] else ...[
                    // --- LAYOUT DE RECUPERAÇÃO DE SENHA ---
                    const Text(
                      'Digite seu email para recuperar a senha',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.black87,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _emailRecuperacaoController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'E-mail',
                        prefixIcon: Icon(Icons.mail_outline),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Por favor, digite o e-mail de cadastro';
                        }
                        if (!value.contains('@')) {
                          return 'Insira um formato de e-mail válido';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _submitRecuperacao,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Recuperar Senha',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _modoRecuperacao = false;
                        });
                      },
                      child: const Text(
                        'Voltar para o Login',
                        style: TextStyle(
                          color: Colors.grey,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Painel lateral com a marca, exibido no login em telas largas (computador/tablet deitado).
class _PainelMarcaLogin extends StatelessWidget {
  const _PainelMarcaLogin();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppCores.azulEscuro, AppCores.azul, AppCores.verde],
        ),
      ),
      padding: const EdgeInsets.all(48),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.assignment_turned_in_outlined, color: Colors.white, size: 64),
          SizedBox(height: 24),
          Text(
            'Relatórios de qualificação',
            style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.bold, height: 1.15),
          ),
          SizedBox(height: 16),
          Text(
            'Elaboração, execução em campo, revisão e aprovação em um só lugar — no computador, tablet ou celular.',
            style: TextStyle(color: Colors.white70, fontSize: 17, height: 1.4),
          ),
        ],
      ),
    );
  }
}
