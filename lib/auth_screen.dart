import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'backend_config.dart';
import 'l10n/app_localizations.dart';
import 'l10n/auth_translations.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.onLocaleChanged});
  final ValueChanged<Locale> onLocaleChanged;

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
    final locale = Localizations.localeOf(context);
    final rtl = const {'ar', 'fa', 'ur'}.contains(locale.languageCode);
    String tr(String ar, String en) => translateAuth(ar, en, locale.languageCode);
    return Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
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
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: DropdownButton<Locale>(
                        value: AppLocalizations.supportedLocales.firstWhere(
                          (item) => item.languageCode == locale.languageCode,
                          orElse: () => const Locale('en'),
                        ),
                        items: AppLocalizations.supportedLocales.map((item) =>
                          DropdownMenuItem(value: item, child: Text(_languageNames[item.languageCode] ?? item.languageCode)),
                        ).toList(),
                        onChanged: (value) { if (value != null) widget.onLocaleChanged(value); },
                      ),
                    ),
                    const SizedBox(height: 12),
                    Icon(Icons.hub_rounded, size: 64, color: purple),
                    const SizedBox(height: 12),
                    const Text('WASL GLOBAL', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 2)),
                    const SizedBox(height: 8),
                    Text(tr('هويتك الرقمية، أعمالك، وعالمك في مكان واحد', 'Your digital identity and business, together'),
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
                    const SizedBox(height: 34),
                    if (_creatingAccount) ...[
                      TextField(controller: _name, textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                        decoration: InputDecoration(labelText: tr('الاسم الظاهر', 'Display name'), prefixIcon: Icon(Icons.person_outline))),
                      const SizedBox(height: 12),
                    ],
                    TextField(controller: _email, keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(labelText: tr('البريد الإلكتروني', 'Email'), prefixIcon: Icon(Icons.email_outlined))),
                    const SizedBox(height: 12),
                    TextField(controller: _password, obscureText: _obscure,
                      decoration: InputDecoration(labelText: tr('كلمة المرور', 'Password'), prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(onPressed: () => setState(() => _obscure = !_obscure),
                          icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off)))),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Padding(padding: const EdgeInsets.all(13),
                        child: Text(_busy ? tr('يرجى الانتظار...', 'Please wait...') : _creatingAccount ? tr('إنشاء حساب', 'Sign up') : tr('تسجيل الدخول', 'Sign in'))),
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => setState(() => _creatingAccount = !_creatingAccount),
                      child: Text(_creatingAccount ? tr('لديك حساب؟ تسجيل الدخول', 'Already have an account? Sign in') : tr('إنشاء حساب جديد', 'Create an account')),
                    ),
                    if (!_creatingAccount)
                      TextButton(onPressed: _busy ? null : _resetPassword, child: Text(tr('نسيت كلمة المرور؟', 'Forgot password?'))),
                    const SizedBox(height: 20),
                    Text(tr('بتسجيلك، أنت توافق على شروط الاستخدام وسياسة الخصوصية عند نشرهما.', 'Terms and privacy policy will be available before launch.'),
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

const _languageNames = <String, String>{
'ar':'العربية','en':'English','fr':'Français','es':'Español','de':'Deutsch','pt':'Português','it':'Italiano','tr':'Türkçe','ru':'Русский','zh':'中文','ja':'日本語','ko':'한국어','hi':'हिन्दी','id':'Bahasa Indonesia','ur':'اردو','fa':'فارسی','nl':'Nederlands','bn':'বাংলা',
};
