import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:nexus_driver/services/nexus_auth_service.dart';
import 'package:nexus_driver/theme/nexus_theme.dart';
import 'package:nexus_driver/widgets/nexus_background.dart';
import 'package:provider/provider.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isLogin = false;
  bool _loading = false;
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final auth = context.read<NexusAuthService>();
    final ok = _isLogin
        ? await auth.login(email: _email.text.trim(), password: _password.text)
        : await auth.register(
            name: _name.text.trim(),
            email: _email.text.trim(),
            phone: _phone.text.trim(),
            password: _password.text,
          );
    if (!mounted) return;
    setState(() => _loading = false);
    if (ok) {
      context.go('/');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.lastError ?? 'Erro')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return NexusBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'NEXUS',
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                      fontSize: 42,
                      letterSpacing: 4,
                      height: 1,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                _isLogin
                    ? 'Entre pra ligar o copiloto'
                    : 'Crie sua conta e comece a filtrar corridas',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: NexusColors.textMuted,
                    ),
              ),
              const SizedBox(height: 32),
              Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      if (!_isLogin)
                        TextFormField(
                          controller: _name,
                          decoration: const InputDecoration(labelText: 'Nome'),
                          validator: (v) =>
                              (v == null || v.trim().length < 2) ? 'Nome' : null,
                        ),
                      if (!_isLogin) const SizedBox(height: 12),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'E-mail'),
                        validator: (v) =>
                            (v == null || !v.contains('@')) ? 'E-mail inválido' : null,
                      ),
                      if (!_isLogin) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(labelText: 'Celular'),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Senha'),
                        validator: (v) =>
                            (v == null || v.length < 8) ? 'Mín. 8 caracteres' : null,
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _loading ? null : _submit,
                          child: _loading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(_isLogin ? 'Entrar' : 'Cadastrar'),
                        ),
                      ),
                    ],
                  ),
              ),
              TextButton(
                onPressed: () => setState(() => _isLogin = !_isLogin),
                child: Text(
                  _isLogin
                      ? 'Não tem conta? Cadastre-se'
                      : 'Já tem conta? Entrar',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
