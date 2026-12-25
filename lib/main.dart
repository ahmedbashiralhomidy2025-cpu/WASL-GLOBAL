import 'package:flutter/material.dart';
import 'auth_gate.dart';
import 'backend_config.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeWaslBackend();
  runApp(const WaslApp());
}

class WaslApp extends StatefulWidget {
  const WaslApp({super.key});
  @override
  State<WaslApp> createState() => _WaslAppState();
}

class _WaslAppState extends State<WaslApp> {
  Locale? _locale;
  void _changeLocale(Locale locale) => setState(() => _locale = locale);

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    onGenerateTitle: (context) => AppLocalizations.of(context)?.appName ?? 'WASL',
    locale: _locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF090711),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF7C3AED),
        brightness: Brightness.dark,
        surface: const Color(0xFF171122),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF090711),
        centerTitle: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF171122),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    home: AuthGate(onLocaleChanged: _changeLocale),
  );
}

class WaslShell extends StatefulWidget {
  const WaslShell({required this.onLocaleChanged, super.key});
  final ValueChanged<Locale> onLocaleChanged;
  @override
  State<WaslShell> createState() => _WaslShellState();
}

class _WaslShellState extends State<WaslShell> {
  int _index = 0;
  final _name = TextEditingController();
  final _headline = TextEditingController();
  final _business = TextEditingController();
  final _product = TextEditingController();
  final _price = TextEditingController();
  String _savedName = '';
  String _savedHeadline = '';
  String _savedBusiness = '';
  final List<String> _products = [];
  String? _businessPageId;

  @override
  void initState() {
    super.initState();
    _loadRemoteData();
  }

  Future<void> _loadRemoteData() async {
    final user = waslSupabase.auth.currentUser;
    if (user == null) return;
    try {
      final profile = await waslSupabase.from('profiles').select().eq('id', user.id).maybeSingle();
      final page = await waslSupabase.from('business_pages').select().eq('owner_id', user.id)
          .order('created_at', ascending: false).limit(1).maybeSingle();
      final loadedProducts = <String>[];
      if (page != null) {
        final rows = await waslSupabase.from('products').select('title,price,currency_code')
            .eq('page_id', page['id']).order('sort_order');
        for (final row in rows) {
          final price = row['price'];
          loadedProducts.add(price == null ? '${row['title']}' : '${row['title']} • $price ${row['currency_code'] ?? ''}');
        }
      }
      if (!mounted) return;
      setState(() {
        if (profile != null) {
          _name.text = profile['display_name'] ?? '';
          _headline.text = profile['bio'] ?? '';
          _savedName = _name.text;
          _savedHeadline = _headline.text;
        }
        if (page != null) {
          _businessPageId = page['id'] as String;
          _business.text = page['title'] ?? '';
          _savedBusiness = _business.text;
        }
        _products
          ..clear()
          ..addAll(loadedProducts);
      });
    } catch (error) {
      if (mounted) _showMessage('تعذر تحميل بيانات الحساب: $error', isError: true);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: isError ? Colors.red.shade800 : null,
    ));
  }

  Future<void> _saveProfile() async {
    final user = waslSupabase.auth.currentUser;
    if (user == null) return;
    try {
      await waslSupabase.from('profiles').upsert({
        'id': user.id,
        'display_name': _name.text.trim(),
        'bio': _headline.text.trim(),
      });
      if (!mounted) return;
      setState(() { _savedName = _name.text.trim(); _savedHeadline = _headline.text.trim(); });
      FocusScope.of(context).unfocus();
      _showMessage('تم حفظ الملف الشخصي في حسابك.');
    } catch (error) {
      _showMessage('تعذر حفظ الملف الشخصي: $error', isError: true);
    }
  }

  String _slugify(String value) {
    final base = value.toLowerCase().trim().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+

  @override
  void dispose() {
    _name.dispose(); _headline.dispose(); _business.dispose();
    _product.dispose(); _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final rtl = const {'ar','fa','ur'}.contains(Localizations.localeOf(context).languageCode);
    final pages = [
      _home(t),
      _profile(t),
      _businessPage(t),
      _store(t),
      _settings(t),
    ];
    return Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('WASL', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
          actions: [
            IconButton(
              tooltip: t.settings,
              onPressed: () => setState(() => _index = 4),
              icon: const Icon(Icons.tune_rounded),
            ),
          ],
        ),
        body: SafeArea(child: IndexedStack(index: _index, children: pages)),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: t.explore),
            NavigationDestination(icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: t.profile),
            NavigationDestination(icon: const Icon(Icons.business_outlined), selectedIcon: const Icon(Icons.business), label: t.business),
            NavigationDestination(icon: const Icon(Icons.storefront_outlined), selectedIcon: const Icon(Icons.storefront), label: t.store),
            NavigationDestination(icon: const Icon(Icons.settings_outlined), selectedIcon: const Icon(Icons.settings), label: t.settings),
          ],
        ),
      ),
    );
  }

  Widget _home(AppLocalizations t) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(colors: [Color(0xFF32146B), Color(0xFF171122)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          border: Border.all(color: const Color(0xFF8B5CF6).withValues(alpha: .35)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('ONE PLATFORM. ONE WORLD.', style: TextStyle(color: Color(0xFFB69AFF), fontWeight: FontWeight.bold, letterSpacing: 1.2)),
          const SizedBox(height: 14),
          Text(t.welcomeTitle, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          Text(t.welcomeSubtitle, style: const TextStyle(color: Colors.white70, height: 1.5)),
          const SizedBox(height: 20),
          FilledButton.icon(onPressed: () => setState(() => _index = 1), icon: const Icon(Icons.add_link), label: Text(t.getStarted)),
        ]),
      ),
      const SizedBox(height: 24),
      Text(t.explore, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      _feature(Icons.badge_outlined, t.profile, 'Create a shareable digital identity.', () => setState(() => _index = 1)),
      _feature(Icons.store_mall_directory_outlined, t.business, 'Present your brand and services.', () => setState(() => _index = 2)),
      _feature(Icons.shopping_bag_outlined, t.store, 'Showcase products in a mini catalog.', () => setState(() => _index = 3)),
      const SizedBox(height: 16),
      const Text('WASL preview • Data entered here is stored locally only until backend setup.', style: TextStyle(color: Colors.white54, fontSize: 12)),
    ],
  );

  Widget _feature(IconData icon, String title, String subtitle, VoidCallback onTap) => Card(
    color: const Color(0xFF171122),
    child: ListTile(
      leading: CircleAvatar(backgroundColor: const Color(0xFF7C3AED).withValues(alpha: .2), child: Icon(icon, color: const Color(0xFFB69AFF))),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
      onTap: onTap,
    ),
  );

  Widget _profile(AppLocalizations t) => ListView(padding: const EdgeInsets.all(20), children: [
    Text(t.profile, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
    const SizedBox(height: 18),
    TextField(controller: _name, decoration: const InputDecoration(labelText: 'Display name', prefixIcon: Icon(Icons.person_outline))),
    const SizedBox(height: 12),
    TextField(controller: _headline, maxLines: 3, decoration: const InputDecoration(labelText: 'Professional headline / bio', prefixIcon: Icon(Icons.edit_note))),
    const SizedBox(height: 16),
    FilledButton(onPressed: _saveProfile, child: const Text('Save profile')),
    const SizedBox(height: 20),
    _previewCard(_savedName.isEmpty ? 'Your name' : _savedName, _savedHeadline.isEmpty ? 'Your story and professional introduction' : _savedHeadline),
  ]);

  Widget _businessPage(AppLocalizations t) => ListView(padding: const EdgeInsets.all(20), children: [
    Text(t.business, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
    const SizedBox(height: 18),
    TextField(controller: _business, decoration: const InputDecoration(labelText: 'Business or brand name', prefixIcon: Icon(Icons.storefront))),
    const SizedBox(height: 14),
    FilledButton(onPressed: _saveBusiness, child: const Text('Save business page')),
    const SizedBox(height: 18),
    _previewCard(_savedBusiness.isEmpty ? 'Your brand' : _savedBusiness, 'A public business page with your services, contact links and brand story.'),
  ]);

  Widget _store(AppLocalizations t) => ListView(padding: const EdgeInsets.all(20), children: [
    Text(t.store, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
    const SizedBox(height: 16),
    TextField(controller: _product, decoration: const InputDecoration(labelText: 'Product or service name')),
    const SizedBox(height: 10),
    TextField(controller: _price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Price (preview only)')),
    const SizedBox(height: 12),
    FilledButton.icon(onPressed: _addProduct, icon: const Icon(Icons.add), label: const Text('Add product')),
    const SizedBox(height: 18),
    if (_products.isEmpty) const Text('Your product catalog will appear here.', style: TextStyle(color: Colors.white60)),
    for (final p in _products) Card(color: const Color(0xFF171122), child: ListTile(leading: const Icon(Icons.inventory_2_outlined), title: Text(p), trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => setState(() => _products.remove(p))))),
  ]);

  Widget _settings(AppLocalizations t) => ListView(padding: const EdgeInsets.all(20), children: [
    Text(t.settings, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
    const SizedBox(height: 18),
    ListTile(leading: const Icon(Icons.language), title: Text(t.language), subtitle: const Text('Choose from the available interface languages')),
    for (final item in const [
      ('العربية','ar'),('English','en'),('Français','fr'),('Español','es'),('Deutsch','de'),('Português','pt'),('Italiano','it'),('Türkçe','tr'),('Русский','ru'),('中文','zh'),('日本語','ja'),('한국어','ko'),('हिन्दी','hi'),('Bahasa Indonesia','id'),('اردو','ur'),('فارسی','fa'),('Nederlands','nl'),('বাংলা','bn')
    ])
      RadioListTile<String>(
        value: item.$2,
        groupValue: Localizations.localeOf(context).languageCode,
        title: Text(item.$1),
        onChanged: (value) { if (value != null) widget.onLocaleChanged(Locale(value)); },
      ),
    const Divider(),
    ListTile(leading: const Icon(Icons.logout), title: const Text('Sign out'), onTap: () async { await waslSupabase.auth.signOut(); }),
    const Divider(),
    const Text('More languages can be added through localization files. Translations of user-generated content require a translation provider.', style: TextStyle(color: Colors.white60)),
  ]);

  Widget _previewCard(String title, String subtitle) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(color: const Color(0xFF171122), borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFF7C3AED).withValues(alpha: .35))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const CircleAvatar(radius: 28, backgroundColor: Color(0xFF32146B), child: Icon(Icons.person, color: Color(0xFFB69AFF), size: 30)),
      const SizedBox(height: 14),
      Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      Text(subtitle, style: const TextStyle(color: Colors.white70, height: 1.5)),
      const SizedBox(height: 16),
      const Row(children: [Icon(Icons.qr_code_2, size: 30), SizedBox(width: 8), Text('WASL digital identity preview')]),
    ]),
  );
}
), '');
    final safe = base.length < 3 ? 'wasl-page' : base.substring(0, base.length > 40 ? 40 : base.length);
    final userId = waslSupabase.auth.currentUser?.id ?? 'guest000';
    return '$safe-${userId.substring(0, 6)}';
  }

  Future<void> _saveBusiness() async {
    final user = waslSupabase.auth.currentUser;
    final title = _business.text.trim();
    if (user == null || title.isEmpty) return;
    try {
      final values = {'owner_id': user.id, 'slug': _slugify(title), 'title': title};
      if (_businessPageId == null) {
        final created = await waslSupabase.from('business_pages').insert(values).select('id').single();
        _businessPageId = created['id'] as String;
      } else {
        await waslSupabase.from('business_pages').update({'title': title}).eq('id', _businessPageId!);
      }
      if (!mounted) return;
      setState(() => _savedBusiness = title);
      FocusScope.of(context).unfocus();
      _showMessage('تم حفظ صفحة نشاطك التجاري.');
    } catch (error) {
      _showMessage('تعذر حفظ صفحة النشاط: $error', isError: true);
    }
  }

  Future<void> _addProduct() async {
    final title = _product.text.trim();
    final user = waslSupabase.auth.currentUser;
    if (title.isEmpty || user == null) return;
    if (_businessPageId == null) {
      _showMessage('احفظ صفحة النشاط التجاري أولاً قبل إضافة المنتجات.', isError: true);
      return;
    }
    final parsedPrice = num.tryParse(_price.text.trim());
    try {
      await waslSupabase.from('products').insert({
        'page_id': _businessPageId,
        'title': title,
        if (parsedPrice != null) 'price': parsedPrice,
      });
      if (!mounted) return;
      setState(() { _products.add(parsedPrice == null ? title : '$title • $parsedPrice'); });
      _product.clear();
      _price.clear();
      FocusScope.of(context).unfocus();
      _showMessage('تمت إضافة المنتج وحفظه.');
    } catch (error) {
      _showMessage('تعذرت إضافة المنتج: $error', isError: true);
    }
  }

  @override
  void dispose() {
    _name.dispose(); _headline.dispose(); _business.dispose();
    _product.dispose(); _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final rtl = const {'ar','fa','ur'}.contains(Localizations.localeOf(context).languageCode);
    final pages = [
      _home(t),
      _profile(t),
      _businessPage(t),
      _store(t),
      _settings(t),
    ];
    return Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('WASL', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
          actions: [
            IconButton(
              tooltip: t.settings,
              onPressed: () => setState(() => _index = 4),
              icon: const Icon(Icons.tune_rounded),
            ),
          ],
        ),
        body: SafeArea(child: IndexedStack(index: _index, children: pages)),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: t.explore),
            NavigationDestination(icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: t.profile),
            NavigationDestination(icon: const Icon(Icons.business_outlined), selectedIcon: const Icon(Icons.business), label: t.business),
            NavigationDestination(icon: const Icon(Icons.storefront_outlined), selectedIcon: const Icon(Icons.storefront), label: t.store),
            NavigationDestination(icon: const Icon(Icons.settings_outlined), selectedIcon: const Icon(Icons.settings), label: t.settings),
          ],
        ),
      ),
    );
  }

  Widget _home(AppLocalizations t) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(colors: [Color(0xFF32146B), Color(0xFF171122)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          border: Border.all(color: const Color(0xFF8B5CF6).withValues(alpha: .35)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('ONE PLATFORM. ONE WORLD.', style: TextStyle(color: Color(0xFFB69AFF), fontWeight: FontWeight.bold, letterSpacing: 1.2)),
          const SizedBox(height: 14),
          Text(t.welcomeTitle, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          Text(t.welcomeSubtitle, style: const TextStyle(color: Colors.white70, height: 1.5)),
          const SizedBox(height: 20),
          FilledButton.icon(onPressed: () => setState(() => _index = 1), icon: const Icon(Icons.add_link), label: Text(t.getStarted)),
        ]),
      ),
      const SizedBox(height: 24),
      Text(t.explore, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      _feature(Icons.badge_outlined, t.profile, 'Create a shareable digital identity.', () => setState(() => _index = 1)),
      _feature(Icons.store_mall_directory_outlined, t.business, 'Present your brand and services.', () => setState(() => _index = 2)),
      _feature(Icons.shopping_bag_outlined, t.store, 'Showcase products in a mini catalog.', () => setState(() => _index = 3)),
      const SizedBox(height: 16),
      const Text('WASL preview • Data entered here is stored locally only until backend setup.', style: TextStyle(color: Colors.white54, fontSize: 12)),
    ],
  );

  Widget _feature(IconData icon, String title, String subtitle, VoidCallback onTap) => Card(
    color: const Color(0xFF171122),
    child: ListTile(
      leading: CircleAvatar(backgroundColor: const Color(0xFF7C3AED).withValues(alpha: .2), child: Icon(icon, color: const Color(0xFFB69AFF))),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
      onTap: onTap,
    ),
  );

  Widget _profile(AppLocalizations t) => ListView(padding: const EdgeInsets.all(20), children: [
    Text(t.profile, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
    const SizedBox(height: 18),
    TextField(controller: _name, decoration: const InputDecoration(labelText: 'Display name', prefixIcon: Icon(Icons.person_outline))),
    const SizedBox(height: 12),
    TextField(controller: _headline, maxLines: 3, decoration: const InputDecoration(labelText: 'Professional headline / bio', prefixIcon: Icon(Icons.edit_note))),
    const SizedBox(height: 16),
    FilledButton(onPressed: () => setState(() { _savedName = _name.text.trim(); _savedHeadline = _headline.text.trim(); FocusScope.of(context).unfocus(); }), child: const Text('Save preview')),
    const SizedBox(height: 20),
    _previewCard(_savedName.isEmpty ? 'Your name' : _savedName, _savedHeadline.isEmpty ? 'Your story and professional introduction' : _savedHeadline),
  ]);

  Widget _businessPage(AppLocalizations t) => ListView(padding: const EdgeInsets.all(20), children: [
    Text(t.business, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
    const SizedBox(height: 18),
    TextField(controller: _business, decoration: const InputDecoration(labelText: 'Business or brand name', prefixIcon: Icon(Icons.storefront))),
    const SizedBox(height: 14),
    FilledButton(onPressed: () => setState(() { _savedBusiness = _business.text.trim(); FocusScope.of(context).unfocus(); }), child: const Text('Save business preview')),
    const SizedBox(height: 18),
    _previewCard(_savedBusiness.isEmpty ? 'Your brand' : _savedBusiness, 'A public business page with your services, contact links and brand story.'),
  ]);

  Widget _store(AppLocalizations t) => ListView(padding: const EdgeInsets.all(20), children: [
    Text(t.store, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
    const SizedBox(height: 16),
    TextField(controller: _product, decoration: const InputDecoration(labelText: 'Product or service name')),
    const SizedBox(height: 10),
    TextField(controller: _price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Price (preview only)')),
    const SizedBox(height: 12),
    FilledButton.icon(onPressed: () { if (_product.text.trim().isEmpty) return; setState(() { _products.add('${_product.text.trim()} • ${_price.text.trim()}'); _product.clear(); _price.clear(); }); FocusScope.of(context).unfocus(); }, icon: const Icon(Icons.add), label: const Text('Add product')),
    const SizedBox(height: 18),
    if (_products.isEmpty) const Text('Your product catalog will appear here.', style: TextStyle(color: Colors.white60)),
    for (final p in _products) Card(color: const Color(0xFF171122), child: ListTile(leading: const Icon(Icons.inventory_2_outlined), title: Text(p), trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => setState(() => _products.remove(p))))),
  ]);

  Widget _settings(AppLocalizations t) => ListView(padding: const EdgeInsets.all(20), children: [
    Text(t.settings, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
    const SizedBox(height: 18),
    ListTile(leading: const Icon(Icons.language), title: Text(t.language), subtitle: const Text('Choose from the available interface languages')),
    for (final item in const [
      ('العربية','ar'),('English','en'),('Français','fr'),('Español','es'),('Deutsch','de'),('Português','pt'),('Italiano','it'),('Türkçe','tr'),('Русский','ru'),('中文','zh'),('日本語','ja'),('한국어','ko'),('हिन्दी','hi'),('Bahasa Indonesia','id'),('اردو','ur'),('فارسی','fa'),('Nederlands','nl'),('বাংলা','bn')
    ])
      RadioListTile<String>(
        value: item.$2,
        groupValue: Localizations.localeOf(context).languageCode,
        title: Text(item.$1),
        onChanged: (value) { if (value != null) widget.onLocaleChanged(Locale(value)); },
      ),
    const Divider(),
    const Text('More languages can be added through localization files. Translations of user-generated content require a translation provider.', style: TextStyle(color: Colors.white60)),
  ]);

  Widget _previewCard(String title, String subtitle) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(color: const Color(0xFF171122), borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFF7C3AED).withValues(alpha: .35))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const CircleAvatar(radius: 28, backgroundColor: Color(0xFF32146B), child: Icon(Icons.person, color: Color(0xFFB69AFF), size: 30)),
      const SizedBox(height: 14),
      Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      Text(subtitle, style: const TextStyle(color: Colors.white70, height: 1.5)),
      const SizedBox(height: 16),
      const Row(children: [Icon(Icons.qr_code_2, size: 30), SizedBox(width: 8), Text('WASL digital identity preview')]),
    ]),
  );
}
