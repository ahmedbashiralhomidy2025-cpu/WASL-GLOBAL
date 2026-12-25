import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'backend_config.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _creatingAccount = false;
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || !email.contains('@') || password.length < 8) {
      _message('أدخل بريداً صحيحاً وكلمة مرور من 8 أحرف على الأقل.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      if (_creatingAccount) {
        final response = await waslSupabase.auth.signUp(
          email: email,
          password: password,
          data: {'display_name': _name.text.trim()},
        );
        final user = response.user;
        if (user != null && response.session != null) {
          await waslSupabase.from('profiles').upsert({
            'id': user.id,
            'display_name': _name.text.trim(),
          });
        }
        if (mounted && response.session == null) {
          _message('تم إنشاء الطلب. افحص بريدك لتأكيد الحساب ثم سجّل الدخول.');
        }
      } else {
        await waslSupabase.auth.signInWithPassword(
          email: email,
          password: password,
        );
      }
    } on AuthException catch (e) {
      _message(e.message, error: true);
    } on PostgrestException catch (e) {
      _message(e.message, error: true);
    } catch (_) {
      _message('تعذر إكمال العملية. تحقق من الاتصال ثم حاول مجدداً.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      _message('أدخل بريدك الإلكتروني أولاً.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await waslSupabase.auth.resetPasswordForEmail(email);
      _message('إذا كان البريد مسجلاً، ستصلك رسالة استعادة كلمة المرور.');
    } on AuthException catch (e) {
      _message(e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(value), backgroundColor: error ? Colors.red.shade800 : null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final purple = const Color(0xFF9B72F2);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 28),
                    Icon(Icons.hub_rounded, size: 64, color: purple),
                    const SizedBox(height: 12),
                    const Text('WASL GLOBAL', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 2)),
                    const SizedBox(height: 8),
                    const Text('هويتك الرقمية، أعمالك، وعالمك في مكان واحد',
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
                    const SizedBox(height: 34),
                    if (_creatingAccount) ...[
                      TextField(controller: _name, textDirection: TextDirection.rtl,
                        decoration: const InputDecoration(labelText: 'الاسم الظاهر', prefixIcon: Icon(Icons.person_outline))),
                      const SizedBox(height: 12),
                    ],
                    TextField(controller: _email, keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'البريد الإلكتروني', prefixIcon: Icon(Icons.email_outlined))),
                    const SizedBox(height: 12),
                    TextField(controller: _password, obscureText: _obscure,
                      decoration: InputDecoration(labelText: 'كلمة المرور', prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(onPressed: () => setState(() => _obscure = !_obscure),
                          icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off)))),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Padding(padding: const EdgeInsets.all(13),
                        child: Text(_busy ? 'يرجى الانتظار...' : _creatingAccount ? 'إنشاء حساب' : 'تسجيل الدخول')),
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => setState(() => _creatingAccount = !_creatingAccount),
                      child: Text(_creatingAccount ? 'لديك حساب؟ تسجيل الدخول' : 'إنشاء حساب جديد'),
                    ),
                    if (!_creatingAccount)
                      TextButton(onPressed: _busy ? null : _resetPassword, child: const Text('نسيت كلمة المرور؟')),
                    const SizedBox(height: 20),
                    const Text('بتسجيلك، أنت توافق على شروط الاستخدام وسياسة الخصوصية عند نشرهما.',
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.white54, fontSize: 11)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
