import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_screen.dart';
import 'wasl_shell.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.onLocaleChanged});
  final ValueChanged<Locale> onLocaleChanged;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  StreamSubscription<AuthState>? _subscription;
  Session? _session;
  bool _ready = false;
  bool _recovering = false;

  @override
  void initState() {
    super.initState();
    _session = Supabase.instance.client.auth.currentSession;
    _ready = true;
    _subscription = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (!mounted) return;
      setState(() {
        _session = data.session;
        if (data.event == AuthChangeEvent.passwordRecovery) _recovering = true;
        if (data.event == AuthChangeEvent.signedOut) _recovering = false;
      });
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_recovering && _session != null) {
      return _RecoveryScreen(onComplete: () => setState(() => _recovering = false));
    }
    if (_session == null) return AuthScreen(onLocaleChanged: widget.onLocaleChanged);
    return WaslShell(onLocaleChanged: widget.onLocaleChanged);
  }
}

class _RecoveryScreen extends StatefulWidget {
  const _RecoveryScreen({required this.onComplete});
  final VoidCallback onComplete;
  @override
  State<_RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<_RecoveryScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }
  Future<void> _save() async {
    if (_password.text.length < 8 || _password.text != _confirm.text) {
      setState(() => _error = 'Use at least 8 characters and matching passwords.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await Supabase.instance.client.auth.updateUser(UserAttributes(password: _password.text));
      if (mounted) widget.onComplete();
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Unable to update password. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('WASL GLOBAL')),
    body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Icon(Icons.lock_reset_rounded, size: 64, color: Color(0xFFB69AFF)),
          const SizedBox(height: 20),
          const Text('Set a new password / تعيين كلمة مرور جديدة', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          TextField(controller: _password, obscureText: true,
            decoration: const InputDecoration(labelText: 'New password / كلمة المرور الجديدة')),
          const SizedBox(height: 12),
          TextField(controller: _confirm, obscureText: true,
            decoration: const InputDecoration(labelText: 'Confirm / تأكيد')),
          if (_error != null) Padding(padding: const EdgeInsets.all(12), child: Text(_error!)),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Save / حفظ')),
        ])),
    ))),
  );
}
