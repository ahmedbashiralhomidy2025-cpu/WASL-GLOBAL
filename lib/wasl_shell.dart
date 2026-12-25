import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'backend_config.dart';
import 'l10n/app_localizations.dart';

const _panel = Color(0xFF171122);
const _purple = Color(0xFF7C3AED);
const _lavender = Color(0xFFB69AFF);

class WaslShell extends StatefulWidget {
  const WaslShell({required this.onLocaleChanged, super.key});

  final ValueChanged<Locale> onLocaleChanged;

  @override
  State<WaslShell> createState() => _WaslShellState();
}

class _WaslShellState extends State<WaslShell> {
  int _index = 0;
  bool _loading = true;
  bool _saving = false;
  String? _pageId;
  String? _pageSlug;

  final _name = TextEditingController();
  final _handle = TextEditingController();
  final _bio = TextEditingController();
  final _business = TextEditingController();
  final _description = TextEditingController();
  final _businessEmail = TextEditingController();
  final _businessPhone = TextEditingController();
  final _product = TextEditingController();
  final _productDescription = TextEditingController();
  final _price = TextEditingController();
  final _currencyCode = TextEditingController(text: 'USD');
  final _linkLabel = TextEditingController();
  final _linkUrl = TextEditingController();
  bool _isPublished = false;
  bool _isProfilePublic = false;
  String? _avatarUrl;
  String? _coverUrl;
  String? _logoUrl;
  String? _productImageUrl;
  final _imagePicker = ImagePicker();

  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _links = [];

  @override
  void initState() {
    super.initState();
    _loadRemoteData();
  }

  @override
  void dispose() {
    _name.dispose();
    _handle.dispose();
    _bio.dispose();
    _business.dispose();
    _description.dispose();
    _businessEmail.dispose();
    _businessPhone.dispose();
    _product.dispose();
    _productDescription.dispose();
    _price.dispose();
    _currencyCode.dispose();
    _linkLabel.dispose();
    _linkUrl.dispose();
    super.dispose();
  }

  void _message(String value, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value),
        backgroundColor: error ? Colors.red.shade800 : null,
      ),
    );
  }

  Future<void> _loadRemoteData() async {
    final user = waslSupabase.auth.currentUser;
    if (user == null) return;
    try {
      var profile = await waslSupabase
          .from('profiles')
          .select('display_name,handle,bio,avatar_url,is_public')
          .eq('id', user.id)
          .maybeSingle();
      if (profile == null) {
        profile = await waslSupabase.from('profiles').insert({
          'id': user.id,
          'display_name': user.email?.split('@').first ?? 'WASL member',
        }).select('display_name,handle,bio,avatar_url').single();
      }
      final page = await waslSupabase
          .from('business_pages')
          .select('id,slug,title,description,is_published,cover_url,logo_url,contact_email,contact_phone')
          .eq('owner_id', user.id)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      List<Map<String, dynamic>> products = [];
      List<Map<String, dynamic>> links = [];
      if (page != null) {
        final rows = await waslSupabase
            .from('products')
            .select('id,title,description,price,currency_code,is_available,image_url')
            .eq('page_id', page['id'])
            .order('sort_order');
        products = List<Map<String, dynamic>>.from(rows);
        final linkRows = await waslSupabase
            .from('page_links')
            .select('id,label,url,icon_key,sort_order')
            .eq('page_id', page['id'])
            .order('sort_order');
        links = List<Map<String, dynamic>>.from(linkRows);
      }

      String? resolvedAvatarUrl;
      final avatarPath = profile?['avatar_url'] as String?;
      if (avatarPath != null && avatarPath.isNotEmpty) {
        if (avatarPath.startsWith('http://') || avatarPath.startsWith('https://')) {
          resolvedAvatarUrl = avatarPath;
        } else {
          try {
            final signed = await waslSupabase.storage.from('wasl-avatars').createSignedUrl(avatarPath, 604800);
            resolvedAvatarUrl = signed;
          } catch (_) {
            resolvedAvatarUrl = null;
          }
        }
      }

      if (!mounted) return;
      setState(() {
        if (profile != null) {
          _name.text = profile['display_name'] ?? '';
          _handle.text = profile['handle'] ?? '';
          _bio.text = profile['bio'] ?? '';
          _avatarUrl = resolvedAvatarUrl;
          _isProfilePublic = profile['is_public'] == true;
        }
        if (page != null) {
          _pageId = page['id'] as String;
          _pageSlug = page['slug'] as String;
          _business.text = page['title'] ?? '';
          _description.text = page['description'] ?? '';
          _businessEmail.text = page['contact_email'] ?? '';
          _businessPhone.text = page['contact_phone'] ?? '';
          _isPublished = page['is_published'] == true;
          _coverUrl = page['cover_url'] as String?;
          _logoUrl = page['logo_url'] as String?;
        }
        _products = products;
        _links = links;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('تعذر تحميل بيانات الحساب: $error', error: true);
    }
  }

  Future<String?> _pickAndUploadImage(String bucket, String prefix) async {
    final user = waslSupabase.auth.currentUser;
    if (user == null) return null;
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 86,
        maxWidth: 1800,
      );
      if (picked == null) return null;
      final bytes = await picked.readAsBytes();
      final maxBytes = bucket == 'wasl-avatars' ? 5 * 1024 * 1024 : 10 * 1024 * 1024;
      if (bytes.isEmpty || bytes.length > maxBytes) {
        _message('الصورة فارغة أو تتجاوز الحد المسموح لهذا النوع من الصور.', error: true);
        return null;
      }
      final ext = picked.name.toLowerCase().split('.').last;
      if (!const ['jpg', 'jpeg', 'png', 'webp'].contains(ext)) {
        _message('اختر صورة بصيغة JPG أو PNG أو WebP.', error: true);
        return null;
      }
      final safeExt = ext;
      final mime = safeExt == 'png' ? 'image/png' : safeExt == 'webp' ? 'image/webp' : 'image/jpeg';
      final path = '${user.id}/${prefix}_${DateTime.now().microsecondsSinceEpoch}.$safeExt';
      await waslSupabase.storage.from(bucket).uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(cacheControl: '3600', contentType: mime, upsert: false),
      );
      return bucket == 'wasl-avatars' ? path : waslSupabase.storage.from(bucket).getPublicUrl(path);
    } catch (error) {
      _message('تعذر رفع الصورة: $error', error: true);
      return null;
    }
  }

  Future<void> _uploadAvatar() async {
    final path = await _pickAndUploadImage('wasl-avatars', 'avatar');
    if (path == null) return;
    final user = waslSupabase.auth.currentUser;
    if (user == null) return;
    try {
      await waslSupabase.from('profiles').upsert({
        'id': user.id,
        'display_name': _name.text.trim(),
        'handle': _handle.text.trim().toLowerCase().isEmpty ? null : _handle.text.trim().toLowerCase(),
        'bio': _bio.text.trim(),
        'avatar_url': path,
      });
      final signedUrl = await waslSupabase.storage.from('wasl-avatars').createSignedUrl(path, 604800);
      if (!mounted) return;
      setState(() => _avatarUrl = signedUrl);
      _message('تم رفع الصورة وحفظها في ملفك الشخصي.');
    } catch (error) {
      _message('رُفعت الصورة لكن تعذر حفظ بياناتها: $error', error: true);
    }
  }

  Future<void> _uploadBusinessCover() async {
    final id = _pageId;
    if (id == null) {
      _message('احفظ صفحة النشاط أولاً.', error: true);
      return;
    }
    final url = await _pickAndUploadImage('wasl-business', 'cover');
    if (url == null) return;
    try {
      await waslSupabase.from('business_pages').update({'cover_url': url}).eq('id', id);
      if (!mounted) return;
      setState(() => _coverUrl = url);
      _message('تم رفع غلاف صفحة النشاط.');
    } catch (error) {
      _message('رُفعت الصورة لكن تعذر حفظ رابطها: $error', error: true);
    }
  }

  Future<void> _uploadBusinessLogo() async {
    final id = _pageId;
    if (id == null) {
      _message('احفظ صفحة النشاط أولاً.', error: true);
      return;
    }
    final url = await _pickAndUploadImage('wasl-business', 'logo');
    if (url == null) return;
    try {
      await waslSupabase.from('business_pages').update({'logo_url': url}).eq('id', id);
      if (!mounted) return;
      setState(() => _logoUrl = url);
      _message('تم رفع شعار النشاط.');
    } catch (error) {
      _message('رُفعت الصورة لكن تعذر حفظ رابطها: $error', error: true);
    }
  }

  Future<void> _uploadProductImage() async {
    final url = await _pickAndUploadImage('wasl-products', 'product');
    if (url != null && mounted) setState(() => _productImageUrl = url);
  }

  Future<void> _saveProfile() async {
    final user = waslSupabase.auth.currentUser;
    if (user == null) return;
    final handle = _handle.text.trim().toLowerCase();
    if (handle.isNotEmpty &&
        !RegExp(r'^[a-z0-9_]{3,30}$').hasMatch(handle)) {
      _message('اسم المستخدم يجب أن يكون 3 إلى 30 حرفاً إنجليزياً أو رقماً أو _.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await waslSupabase.from('profiles').upsert({
        'id': user.id,
        'display_name': _name.text.trim(),
        'handle': handle.isEmpty ? null : handle,
        'bio': _bio.text.trim(),
        'preferred_locale': Localizations.localeOf(context).languageCode,
        'is_public': _isProfilePublic,
      });
      if (!mounted) return;
      setState(() {});
      _message('تم حفظ ملفك الشخصي في حسابك.');
    } on PostgrestException catch (error) {
      _message(error.message, error: true);
    } catch (error) {
      _message('تعذر حفظ الملف الشخصي: $error', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copyPublicProfileLink() async {
    final handle = _handle.text.trim().toLowerCase();
    if (!_isProfilePublic || !RegExp(r'^[a-z0-9_]{3,30}
    final base = title
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final safe = base.length < 3 ? 'wasl-brand' : base.substring(0, base.length > 35 ? 35 : base.length);
    return '$safe-${userId.substring(0, 6)}';
  }

  Future<void> _saveBusiness() async {
    final user = waslSupabase.auth.currentUser;
    final title = _business.text.trim();
    if (user == null || title.isEmpty) {
      _message('أدخل اسم النشاط التجاري أولاً.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final values = {
        'owner_id': user.id,
        'slug': _pageSlug ?? _makeSlug(title, user.id),
        'title': title,
        'description': _description.text.trim(),
        'contact_email': _businessEmail.text.trim().isEmpty ? null : _businessEmail.text.trim(),
        'contact_phone': _businessPhone.text.trim().isEmpty ? null : _businessPhone.text.trim(),
      };
      if (_pageId == null) {
        final created = await waslSupabase
            .from('business_pages')
            .insert(values)
            .select('id,slug')
            .single();
        _pageId = created['id'] as String;
        _pageSlug = created['slug'] as String;
      } else {
        await waslSupabase
            .from('business_pages')
            .update({
              'title': title,
              'description': _description.text.trim(),
              'contact_email': _businessEmail.text.trim().isEmpty ? null : _businessEmail.text.trim(),
              'contact_phone': _businessPhone.text.trim().isEmpty ? null : _businessPhone.text.trim(),
            })
            .eq('id', _pageId!);
      }
      if (!mounted) return;
      setState(() {});
      _message('تم حفظ صفحة نشاطك التجاري.');
    } on PostgrestException catch (error) {
      _message(error.message, error: true);
    } catch (error) {
      _message('تعذر حفظ صفحة النشاط: $error', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copyBusinessPageLink() async {
    if (_pageSlug == null) return;
    final url = 'https://ahmedbashiralhomidy2025-cpu.github.io/WASL-GLOBAL/#/p/$_pageSlug';
    await Clipboard.setData(ClipboardData(text: url));
    _message('تم نسخ رابط الصفحة العامة. سيعمل بعد نجاح نشر موقع WASL على GitHub Pages.');
  }

  Future<void> _togglePublish() async {
    final id = _pageId;
    if (id == null) {
      _message('احفظ صفحة النشاط أولاً.', error: true);
      return;
    }
    try {
      final next = !_isPublished;
      await waslSupabase.from('business_pages').update({'is_published': next}).eq('id', id);
      if (!mounted) return;
      setState(() => _isPublished = next);
      _message(next ? 'تم نشر الصفحة في قاعدة البيانات.' : 'تم إلغاء نشر الصفحة.');
    } catch (error) {
      _message('تعذر تغيير حالة النشر: $error', error: true);
    }
  }

  Future<void> _addLink() async {
    final id = _pageId;
    final label = _linkLabel.text.trim();
    final url = _linkUrl.text.trim();
    if (id == null) {
      _message('احفظ صفحة النشاط أولاً.', error: true);
      return;
    }
    final parsed = Uri.tryParse(url);
    if (label.isEmpty || parsed == null || !['http', 'https'].contains(parsed.scheme) || parsed.host.isEmpty) {
      _message('أدخل اسماً للرابط وعنواناً يبدأ بـ https:// أو http://', error: true);
      return;
    }
    try {
      final row = await waslSupabase.from('page_links').insert({
        'page_id': id,
        'label': label,
        'url': parsed.toString(),
        'sort_order': _links.length,
      }).select('id,label,url,icon_key,sort_order').single();
      if (!mounted) return;
      setState(() => _links = [..._links, row]);
      _linkLabel.clear();
      _linkUrl.clear();
      _message('تم حفظ الرابط.');
    } catch (error) {
      _message('تعذر حفظ الرابط: $error', error: true);
    }
  }

  Future<void> _deleteLink(String id) async {
    try {
      await waslSupabase.from('page_links').delete().eq('id', id);
      if (!mounted) return;
      setState(() => _links.removeWhere((row) => row['id'] == id));
      _message('تم حذف الرابط.');
    } catch (error) {
      _message('تعذر حذف الرابط: $error', error: true);
    }
  }

  void _showProfileQr() {
    final name = _name.text.trim();
    final email = waslSupabase.auth.currentUser?.email ?? '';
    final vcard = 'BEGIN:VCARD\nVERSION:3.0\nFN:$name\nN:$name;;;;\nEMAIL:$email\nEND:VCARD';
    showDialog<void>(context: context, builder: (context) => AlertDialog(
      backgroundColor: _panel,
      title: const Text('WASL contact QR'),
      content: SizedBox(width: 250, child: Column(mainAxisSize: MainAxisSize.min, children: [
        QrImageView(data: vcard, version: QrVersions.auto, size: 210, backgroundColor: Colors.white),
        const SizedBox(height: 12),
        const Text('Scan to save this contact to your address book.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60, fontSize: 12)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    ));
  }

  void _showPublicProfileQr() {
    final handle = _handle.text.trim().toLowerCase();
    if (!_isProfilePublic || !RegExp(r'^[a-z0-9_]{3,30}
    final user = waslSupabase.auth.currentUser;
    final pageId = _pageId;
    final title = _product.text.trim();
    if (user == null || pageId == null) {
      _message('احفظ صفحة نشاطك التجاري أولاً.', error: true);
      return;
    }
    if (title.isEmpty) {
      _message('أدخل اسم المنتج أو الخدمة.', error: true);
      return;
    }
    final priceText = _price.text.trim();
    final price = priceText.isEmpty ? null : num.tryParse(priceText);
    if (priceText.isNotEmpty && (price == null || price < 0)) {
      _message('أدخل سعراً صحيحاً أو اترك الحقل فارغاً.', error: true);
      return;
    }
    try {
      final inserted = await waslSupabase.from('products').insert({
        'page_id': pageId,
        'title': title,
        'description': _productDescription.text.trim(),
        if (price != null) 'price': price,
        if (_currencyCode.text.trim().isNotEmpty) 'currency_code': _currencyCode.text.trim().toUpperCase(),
        if (_productImageUrl != null) 'image_url': _productImageUrl,
      }).select('id,title,description,price,currency_code,is_available,image_url').single();
      if (!mounted) return;
      setState(() {
        _products = [..._products, inserted];
        _productImageUrl = null;
      });
      _product.clear();
      _productDescription.clear();
      _price.clear();
      _message('تمت إضافة المنتج وحفظه.');
    } on PostgrestException catch (error) {
      _message(error.message, error: true);
    } catch (error) {
      _message('تعذرت إضافة المنتج: $error', error: true);
    }
  }

  Future<void> _editProduct(Map<String, dynamic> item) async {
    final title = TextEditingController(text: item['title']?.toString() ?? '');
    final description = TextEditingController(text: item['description']?.toString() ?? '');
    final price = TextEditingController(text: item['price']?.toString() ?? '');
    final currency = TextEditingController(text: item['currency_code']?.toString() ?? 'USD');
    final formKey = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _panel,
        title: const Text('Edit product or service'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: title,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'Name'),
                  validator: (value) => value == null || value.trim().isEmpty ? 'Name is required' : null,
                ),
                TextFormField(
                  controller: description,
                  maxLength: 2000,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                TextFormField(
                  controller: price,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Price (optional)'),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return null;
                    final parsed = num.tryParse(value.trim());
                    return parsed == null || parsed < 0 ? 'Enter a valid non-negative price' : null;
                  },
                ),
                TextFormField(
                  controller: currency,
                  maxLength: 3,
                  decoration: const InputDecoration(labelText: 'Currency code'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (formKey.currentState?.validate() ?? false) Navigator.pop(dialogContext, true);
          }, child: const Text('Save changes')),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        final rawPrice = price.text.trim();
        await waslSupabase.from('products').update({
          'title': title.text.trim(),
          'description': description.text.trim(),
          'price': rawPrice.isEmpty ? null : num.parse(rawPrice),
          'currency_code': currency.text.trim().isEmpty ? null : currency.text.trim().toUpperCase(),
        }).eq('id', item['id']);
        if (!mounted) return;
        setState(() {
          final index = _products.indexWhere((row) => row['id'] == item['id']);
          if (index >= 0) {
            _products[index] = {
              ..._products[index],
              'title': title.text.trim(),
              'description': description.text.trim(),
              'price': rawPrice.isEmpty ? null : num.parse(rawPrice),
              'currency_code': currency.text.trim().isEmpty ? null : currency.text.trim().toUpperCase(),
            };
          }
        });
        _message('Product updated.');
      } catch (error) {
        _message('Could not update product: $error', error: true);
      }
    }
    title.dispose();
    description.dispose();
    price.dispose();
    currency.dispose();
  }

  Future<void> _toggleProductAvailability(Map<String, dynamic> item) async {
    final next = item['is_available'] != true;
    try {
      await waslSupabase.from('products').update({'is_available': next}).eq('id', item['id']);
      if (!mounted) return;
      setState(() {
        final index = _products.indexWhere((row) => row['id'] == item['id']);
        if (index >= 0) _products[index] = {..._products[index], 'is_available': next};
      });
      _message(next ? 'Product is now visible on your public page.' : 'Product hidden from your public page.');
    } catch (error) {
      _message('Could not change product availability: $error', error: true);
    }
  }

  Future<void> _deleteProduct(String id) async {
    try {
      await waslSupabase.from('products').delete().eq('id', id);
      if (!mounted) return;
      setState(() => _products.removeWhere((item) => item['id'] == id));
      _message('تم حذف المنتج.');
    } catch (error) {
      _message('تعذر حذف المنتج: $error', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final rtl = const {'ar', 'fa', 'ur'}
        .contains(Localizations.localeOf(context).languageCode);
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
          title: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.hub_rounded, color: _lavender, size: 25),
              SizedBox(width: 9),
              Text('WASL', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
              SizedBox(width: 5),
              Text('GLOBAL', style: TextStyle(color: _lavender, fontSize: 11, letterSpacing: 1.5)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: t.settings,
              onPressed: () => setState(() => _index = 4),
              icon: const Icon(Icons.tune_rounded),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: _lavender))
            : SafeArea(child: IndexedStack(index: _index, children: pages)),
        bottomNavigationBar: NavigationBar(
          backgroundColor: _panel,
          indicatorColor: _purple.withValues(alpha: .28),
          selectedIndex: _index,
          onDestinationSelected: (value) => setState(() => _index = value),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.grid_view_rounded), selectedIcon: const Icon(Icons.grid_view), label: t.explore),
            NavigationDestination(icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: t.profile),
            NavigationDestination(icon: const Icon(Icons.business_outlined), selectedIcon: const Icon(Icons.business), label: t.business),
            NavigationDestination(icon: const Icon(Icons.storefront_outlined), selectedIcon: const Icon(Icons.storefront), label: t.store),
            NavigationDestination(icon: const Icon(Icons.settings_outlined), selectedIcon: const Icon(Icons.settings), label: t.settings),
          ],
        ),
      ),
    );
  }

  Widget _home(AppLocalizations t) {
    final user = waslSupabase.auth.currentUser;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              colors: [Color(0xFF49218B), Color(0xFF211334), Color(0xFF171122)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: _lavender.withValues(alpha: .32)),
            boxShadow: [
              BoxShadow(color: _purple.withValues(alpha: .15), blurRadius: 30, offset: const Offset(0, 12)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('THE WORLD, CONNECTED.', style: TextStyle(color: _lavender, fontWeight: FontWeight.w800, letterSpacing: 1.3, fontSize: 11)),
              const SizedBox(height: 18),
              Text(t.welcomeTitle, style: const TextStyle(fontSize: 29, height: 1.12, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Text(t.welcomeSubtitle, style: const TextStyle(color: Colors.white70, height: 1.55)),
              const SizedBox(height: 22),
              FilledButton.icon(
                onPressed: () => setState(() => _index = 1),
                icon: const Icon(Icons.auto_awesome_rounded),
                label: Text(t.getStarted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text('Your WASL workspace', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        Text(user?.email ?? '', style: const TextStyle(color: Colors.white54)),
        const SizedBox(height: 16),
        _feature(Icons.badge_outlined, t.profile, 'Build your personal digital identity.', () => setState(() => _index = 1)),
        _feature(Icons.store_mall_directory_outlined, t.business, 'Create a home for your brand and services.', () => setState(() => _index = 2)),
        _feature(Icons.shopping_bag_outlined, t.store, 'Manage your products and service catalog.', () => setState(() => _index = 3)),
        const SizedBox(height: 12),
        const Text('WASL GLOBAL  •  Connect • Create • Discover', textAlign: TextAlign.center, style: TextStyle(color: Colors.white38, fontSize: 11, letterSpacing: .5)),
      ],
    );
  }

  Widget _feature(IconData icon, String title, String subtitle, VoidCallback onTap) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        leading: CircleAvatar(
          backgroundColor: _purple.withValues(alpha: .2),
          child: Icon(icon, color: _lavender),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(subtitle, style: const TextStyle(color: Colors.white60)),
        trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: _lavender),
        onTap: onTap,
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text(subtitle, style: const TextStyle(color: Colors.white60, height: 1.4)),
        ],
      ),
    );
  }

  Widget _profile(AppLocalizations t) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.profile, 'Your identity, presented beautifully.'),
        Center(
          child: Column(children: [
            CircleAvatar(
              radius: 48,
              backgroundColor: const Color(0xFF34204D),
              backgroundImage: _avatarUrl == null ? null : NetworkImage(_avatarUrl!),
              child: _avatarUrl == null ? const Icon(Icons.person, size: 42, color: _lavender) : null,
            ),
            const SizedBox(height: 10),
            TextButton.icon(onPressed: _uploadAvatar, icon: const Icon(Icons.add_a_photo_outlined), label: const Text('Upload profile photo')),
          ]),
        ),
        const SizedBox(height: 12),
        _textField(_name, 'Display name', Icons.person_outline, maxLength: 80),
        const SizedBox(height: 13),
        _textField(_handle, 'Username (English letters, numbers, _)', Icons.alternate_email, maxLength: 30),
        const SizedBox(height: 13),
        _textField(_bio, 'About you', Icons.edit_note_rounded, maxLines: 4, maxLength: 500),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _saving ? null : _saveProfile,
          icon: const Icon(Icons.cloud_done_outlined),
          label: Text(_saving ? 'Saving...' : 'Save profile'),
        ),
        const SizedBox(height: 12),
        Card(
          child: SwitchListTile(
            value: _isProfilePublic,
            onChanged: (value) => setState(() => _isProfilePublic = value),
            title: const Text('Make my profile public'),
            subtitle: const Text('When enabled, anyone with your public link can view your name, username, bio and avatar.'),
            activeThumbColor: _lavender,
          ),
        ),
        OutlinedButton.icon(
          onPressed: _copyPublicProfileLink,
          icon: const Icon(Icons.link_rounded),
          label: const Text('Copy public profile link'),
        ),
        OutlinedButton.icon(
          onPressed: _showPublicProfileQr,
          icon: const Icon(Icons.qr_code_2_rounded),
          label: const Text('Show public profile QR'),
        ),
        OutlinedButton.icon(onPressed: _showProfileQr, icon: const Icon(Icons.qr_code_2), label: const Text('Show contact QR')),
        const SizedBox(height: 22),
        _identityPreview(),
      ],
    );
  }

  Widget _identityPreview() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(colors: [Color(0xFF281344), _panel]),
        border: Border.all(color: _lavender.withValues(alpha: .25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              CircleAvatar(radius: 25, backgroundColor: Color(0xFF4B2780), child: Icon(Icons.person_rounded, color: _lavender, size: 28)),
              Spacer(),
              Icon(Icons.verified_rounded, color: _lavender),
            ],
          ),
          const SizedBox(height: 16),
          Text(_name.text.isEmpty ? 'Your name' : _name.text, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          if (_handle.text.isNotEmpty) Text('@${_handle.text}', style: const TextStyle(color: _lavender)),
          const SizedBox(height: 8),
          Text(_bio.text.isEmpty ? 'Your story starts here.' : _bio.text, style: const TextStyle(color: Colors.white70, height: 1.45)),
        ],
      ),
    );
  }

  Widget _businessPage(AppLocalizations t) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.business, 'A premium presence for your business or brand.'),
        if (_logoUrl != null)
          Row(children: [CircleAvatar(radius: 30, backgroundImage: NetworkImage(_logoUrl!)), const SizedBox(width: 10), const Text('Business logo')]),
        if (_pageId != null)
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _uploadBusinessLogo, icon: const Icon(Icons.storefront_outlined), label: const Text('Upload business logo'))),
        if (_coverUrl != null)
          ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.network(_coverUrl!, height: 150, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
        if (_pageId != null)
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _uploadBusinessCover, icon: const Icon(Icons.image_outlined), label: const Text('Upload business cover'))),
        _textField(_business, 'Business or brand name', Icons.storefront_outlined, maxLength: 100),
        const SizedBox(height: 13),
        _textField(_description, 'Describe your business', Icons.subject_rounded, maxLines: 5, maxLength: 3000),
        const SizedBox(height: 12),
        _textField(_businessEmail, 'Business email (optional)', Icons.email_outlined, keyboardType: TextInputType.emailAddress),
        const SizedBox(height: 12),
        _textField(_businessPhone, 'Business phone (optional)', Icons.phone_outlined, keyboardType: TextInputType.phone),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _saving ? null : _saveBusiness,
          icon: const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving...' : 'Save business page'),
        ),
        if (_pageSlug != null) ...[
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _togglePublish,
            icon: Icon(_isPublished ? Icons.visibility_off_outlined : Icons.public_rounded),
            label: Text(_isPublished ? 'Unpublish business page' : 'Publish business page'),
          ),
          Text(_isPublished ? 'Status: Published in the database.' : 'Status: Draft', style: const TextStyle(color: Colors.white60, fontSize: 12)),
          if (_isPublished)
            OutlinedButton.icon(onPressed: _copyBusinessPageLink, icon: const Icon(Icons.copy_rounded), label: const Text('Copy public page link')),
          const SizedBox(height: 14),
          Card(child: ListTile(
            leading: const Icon(Icons.link_rounded, color: _lavender),
            title: const Text('Page identifier'),
            subtitle: Text(_pageSlug!),
          )),
          const Text('Your public page link is available after the GitHub Pages deployment succeeds.', style: TextStyle(color: Colors.white54, fontSize: 12)),
        ],
        const SizedBox(height: 24),
        const Text('Contact & social links', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        _textField(_linkLabel, 'Link label (e.g. Website, Instagram)', Icons.label_outline, maxLength: 60),
        const SizedBox(height: 10),
        _textField(_linkUrl, 'Full URL (https://...)', Icons.link_rounded, keyboardType: TextInputType.url),
        const SizedBox(height: 10),
        FilledButton.tonalIcon(onPressed: _addLink, icon: const Icon(Icons.add_link), label: const Text('Add contact link')),
        const SizedBox(height: 8),
        if (_links.isEmpty) const Text('No links added yet.', style: TextStyle(color: Colors.white54)) else
          for (final link in _links)
            Card(child: ListTile(
              leading: const Icon(Icons.link_rounded, color: _lavender),
              title: Text(link['label']?.toString() ?? ''),
              subtitle: Text(link['url']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _deleteLink(link['id'] as String)),
            )),
      ],
    );
  }

  Widget _store(AppLocalizations t) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.store, 'Your products and services, organized in one place.'),
        _textField(_product, 'Product or service name', Icons.inventory_2_outlined, maxLength: 120),
        const SizedBox(height: 10),
        _textField(_productDescription, 'Product description (optional)', Icons.subject_outlined, maxLines: 2, maxLength: 2000),
        const SizedBox(height: 12),
        _textField(_price, 'Price (optional)', Icons.payments_outlined, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
        const SizedBox(height: 10),
        _textField(_currencyCode, 'Currency code (e.g. USD)', Icons.currency_exchange, maxLength: 3),
        const SizedBox(height: 14),
        if (_productImageUrl != null)
          ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.network(_productImageUrl!, height: 110, fit: BoxFit.cover)),
        OutlinedButton.icon(onPressed: _uploadProductImage, icon: const Icon(Icons.add_photo_alternate_outlined), label: const Text('Add product photo (optional)')),
        FilledButton.icon(onPressed: _addProduct, icon: const Icon(Icons.add_rounded), label: const Text('Add product')),
        const SizedBox(height: 22),
        Text('Your catalog  •  ${_products.length}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        if (_pageId == null)
          const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('Create and save your business page before adding products.', style: TextStyle(color: Colors.white60))))
        else if (_products.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('Your catalog is empty. Add your first product above.', style: TextStyle(color: Colors.white60))))
        else
          for (final item in _products)
            Card(
              child: ListTile(
                leading: item['image_url'] == null
                    ? const CircleAvatar(backgroundColor: Color(0xFF34204D), child: Icon(Icons.inventory_2_outlined, color: _lavender))
                    : CircleAvatar(backgroundImage: NetworkImage(item['image_url'] as String)),
                title: Text(item['title']?.toString() ?? ''),
                subtitle: Text(item['price'] == null ? 'Price not set' : '${item['price']} ${item['currency_code'] ?? ''}'),
                trailing: PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'edit') _editProduct(item);
                    if (value == 'availability') _toggleProductAvailability(item);
                    if (value == 'delete') _deleteProduct(item['id'] as String);
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'availability', child: Text(item['is_available'] == true ? 'Hide from public page' : 'Show on public page')),
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Future<void> _deleteAccount() async {
    final user = waslSupabase.auth.currentUser;
    final email = user?.email;
    if (user == null || email == null || email.isEmpty) {
      _message('لا يمكن التحقق من الحساب الحالي. سجّل الدخول بالبريد الإلكتروني أولاً.', error: true);
      return;
    }

    final passwordController = TextEditingController();
    final confirmationController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _panel,
        title: const Text('Delete WASL account?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This permanently deletes your profile, business pages, products, links and uploaded images. This action cannot be undone.',
                style: TextStyle(color: Colors.white70, height: 1.45),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: confirmationController,
                decoration: const InputDecoration(labelText: 'Type DELETE to confirm'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Confirm your account password'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade800),
            onPressed: () {
              if (confirmationController.text.trim() == 'DELETE' &&
                  passwordController.text.isNotEmpty) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Permanently delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      passwordController.dispose();
      confirmationController.dispose();
      return;
    }

    setState(() => _saving = true);
    try {
      await waslSupabase.auth.signInWithPassword(
        email: email,
        password: passwordController.text,
      );
      final response = await waslSupabase.functions.invoke('delete-account');
      final data = response.data;
      if (response.status < 200 || response.status >= 300 ||
          data is! Map || data['success'] != true) {
        final detail = data is Map ? data['error']?.toString() : null;
        throw Exception(detail ?? 'Account deletion failed.');
      }
      await waslSupabase.auth.signOut(scope: SignOutScope.local);
    } on AuthException catch (error) {
      _message('تعذر تأكيد كلمة المرور: ${error.message}', error: true);
    } catch (error) {
      _message('تعذر حذف الحساب: $error', error: true);
    } finally {
      passwordController.dispose();
      confirmationController.dispose();
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _settings(AppLocalizations t) {
    const languages = [
      ('العربية', 'ar'), ('English', 'en'), ('Français', 'fr'),
      ('Español', 'es'), ('Deutsch', 'de'), ('Português', 'pt'),
      ('Italiano', 'it'), ('Türkçe', 'tr'), ('Русский', 'ru'),
      ('中文', 'zh'), ('日本語', 'ja'), ('한국어', 'ko'),
      ('हिन्दी', 'hi'), ('Bahasa Indonesia', 'id'), ('اردو', 'ur'),
      ('فارسی', 'fa'), ('Nederlands', 'nl'), ('বাংলা', 'bn'),
    ];
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.settings, 'Make WASL feel at home in your language.'),
        Card(
          child: Column(
            children: [
              for (final item in languages)
                RadioListTile<String>(
                  value: item.$2,
                  groupValue: Localizations.localeOf(context).languageCode,
                  title: Text(item.$1),
                  activeColor: _lavender,
                  onChanged: (value) {
                    if (value != null) widget.onLocaleChanged(Locale(value));
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Card(
          child: ListTile(
            leading: const Icon(Icons.logout_rounded, color: Colors.redAccent),
            title: const Text('Sign out'),
            onTap: () async {
              await waslSupabase.auth.signOut();
            },
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: ListTile(
            leading: const Icon(Icons.delete_forever_outlined, color: Colors.redAccent),
            title: const Text('Delete account and data'),
            subtitle: const Text('Permanently remove your account and uploaded files.'),
            onTap: _saving ? null : _deleteAccount,
          ),
        ),
        const SizedBox(height: 14),
        const Text('18 interface languages are currently included. Additional languages and full translation coverage require reviewed translation resources.', style: TextStyle(color: Colors.white54, fontSize: 12, height: 1.5)),
      ],
    );
  }

  Widget _textField(
    TextEditingController controller,
    String label,
    IconData icon, {
    int maxLines = 1,
    int? maxLength,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: _lavender),
      ),
    );
  }
}


class PublicProfilePage extends StatefulWidget {
  const PublicProfilePage({required this.handle, super.key});
  final String handle;

  @override
  State<PublicProfilePage> createState() => _PublicProfilePageState();
}

class _PublicProfilePageState extends State<PublicProfilePage> {
  late Future<Map<String, dynamic>?> _profileFuture;

  @override
  void initState() {
    super.initState();
    _profileFuture = _loadPublicProfile();
  }

  Future<Map<String, dynamic>?> _loadPublicProfile() async {
    final profile = await waslSupabase
        .from('profiles')
        .select('display_name,handle,bio,avatar_url')
        .eq('handle', widget.handle)
        .eq('is_public', true)
        .maybeSingle();
    if (profile == null) return null;
    final result = Map<String, dynamic>.from(profile);
    final avatarPath = result['avatar_url'] as String?;
    if (avatarPath != null && avatarPath.isNotEmpty &&
        !avatarPath.startsWith('http://') && !avatarPath.startsWith('https://')) {
      try {
        result['avatar_url'] = await waslSupabase.storage.from('wasl-avatars').createSignedUrl(avatarPath, 604800);
      } catch (_) {
        result['avatar_url'] = null;
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('WASL GLOBAL', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.4)),
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _profileFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: _lavender));
          }
          if (snapshot.hasError) {
            return const Center(child: Text('This profile could not be loaded. Please try again.'));
          }
          final profile = snapshot.data;
          if (profile == null) {
            return const Center(child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('This profile is private or unavailable.', textAlign: TextAlign.center),
            ));
          }
          final avatar = profile['avatar_url'] as String?;
          final name = (profile['display_name'] ?? '').toString();
          final handle = (profile['handle'] ?? '').toString();
          final bio = (profile['bio'] ?? '').toString();
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 30),
                  Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: _panel,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: _lavender.withValues(alpha: .24)),
                    ),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 54,
                          backgroundColor: const Color(0xFF34204D),
                          backgroundImage: avatar == null ? null : NetworkImage(avatar),
                          child: avatar == null ? const Icon(Icons.person, size: 48, color: _lavender) : null,
                        ),
                        const SizedBox(height: 18),
                        Text(name.isEmpty ? 'WASL member' : name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                        if (handle.isNotEmpty)
                          Text('@$handle', style: const TextStyle(color: _lavender, fontSize: 15)),
                        if (bio.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(bio, textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70, height: 1.6)),
                        ],
                        const SizedBox(height: 24),
                        const Text('WASL GLOBAL • Connect • Create • Discover',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: _lavender, fontSize: 11, letterSpacing: .6)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text('A digital identity powered by WASL GLOBAL.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white54, fontSize: 12)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class PublicBusinessPage extends StatefulWidget {
  const PublicBusinessPage({required this.slug, super.key});
  final String slug;

  @override
  State<PublicBusinessPage> createState() => _PublicBusinessPageState();
}

class _PublicBusinessPageState extends State<PublicBusinessPage> {
  late Future<Map<String, dynamic>?> _pageFuture;

  @override
  void initState() {
    super.initState();
    _pageFuture = _loadPage();
  }

  Future<Map<String, dynamic>?> _loadPage() async {
    final page = await waslSupabase
        .from('business_pages')
        .select('id,title,description,logo_url,cover_url,contact_email,contact_phone')
        .eq('slug', widget.slug)
        .eq('is_published', true)
        .maybeSingle();
    if (page == null) return null;
    final products = await waslSupabase
        .from('products')
        .select('id,title,description,price,currency_code,image_url')
        .eq('page_id', page['id'])
        .eq('is_available', true)
        .order('sort_order');
    final links = await waslSupabase
        .from('page_links')
        .select('id,label,url,icon_key')
        .eq('page_id', page['id'])
        .order('sort_order');
    return {
      'page': page,
      'products': List<Map<String, dynamic>>.from(products),
      'links': List<Map<String, dynamic>>.from(links),
    };
  }

  Future<void> _openExternal(String value) async {
    final uri = Uri.tryParse(value);
    if (uri == null || !['http', 'https', 'mailto', 'tel'].contains(uri.scheme)) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('WASL GLOBAL', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5)),
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _pageFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: _lavender));
          }
          if (snapshot.hasError) {
            return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('This page could not be loaded. Please try again later.\\n${snapshot.error}', textAlign: TextAlign.center),
            ));
          }
          final data = snapshot.data;
          if (data == null) {
            return const Center(child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('This business page is unavailable or has not been published.', textAlign: TextAlign.center),
            ));
          }
          final page = data['page'] as Map<String, dynamic>;
          final products = data['products'] as List<Map<String, dynamic>>;
          final links = data['links'] as List<Map<String, dynamic>>;
          final cover = page['cover_url'] as String?;
          final logo = page['logo_url'] as String?;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
                children: [
                  if (cover != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Image.network(cover, height: 220, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                    ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: _panel,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: _lavender.withValues(alpha: .2)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (logo != null)
                          CircleAvatar(radius: 34, backgroundImage: NetworkImage(logo)),
                        Text(page['title']?.toString() ?? 'Business',
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 8),
                        Text(page['description']?.toString() ?? '',
                          style: const TextStyle(color: Colors.white70, height: 1.5)),
                      if ((page['contact_email'] ?? '').toString().isNotEmpty)
                        TextButton.icon(onPressed: () => _openExternal('mailto:${page['contact_email']}'), icon: const Icon(Icons.email_outlined), label: Text(page['contact_email'].toString())),
                      if ((page['contact_phone'] ?? '').toString().isNotEmpty)
                        TextButton.icon(onPressed: () => _openExternal('tel:${page['contact_phone']}'), icon: const Icon(Icons.phone_outlined), label: Text(page['contact_phone'].toString())),
                        const SizedBox(height: 10),
                        const Text('WASL GLOBAL • Connect • Create • Discover',
                          style: TextStyle(color: _lavender, fontSize: 11, letterSpacing: .6)),
                      ],
                    ),
                  ),
                  if (links.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text('Connect with us', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    for (final link in links)
                      Card(child: ListTile(
                        leading: const Icon(Icons.open_in_new_rounded, color: _lavender),
                        title: Text(link['label']?.toString() ?? ''),
                        subtitle: Text(link['url']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => _openExternal(link['url']?.toString() ?? ''),
                      )),
                  ],
                  if (products.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text('Products & services', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    for (final product in products)
                      Card(
                        child: ListTile(
                          leading: product['image_url'] == null
                              ? const CircleAvatar(backgroundColor: Color(0xFF34204D), child: Icon(Icons.inventory_2_outlined, color: _lavender))
                              : CircleAvatar(backgroundImage: NetworkImage(product['image_url'] as String)),
                          title: Text(product['title']?.toString() ?? ''),
                          subtitle: Text(product['description']?.toString() ?? ''),
                          trailing: product['price'] == null
                              ? null
                              : Text('${product['price']} ${product['currency_code'] ?? ''}', style: const TextStyle(color: _lavender, fontWeight: FontWeight.bold)),
                        ),
                      ),
                  ],
                  const SizedBox(height: 24),
                  const Text('Published with WASL GLOBAL', textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white38, fontSize: 12)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
).hasMatch(handle)) {
      _message('فعّل إظهار الملف الشخصي واحفظ اسم مستخدم صحيحاً أولاً.', error: true);
      return;
    }
    final url = 'https://ahmedbashiralhomidy2025-cpu.github.io/WASL-GLOBAL/#/u/$handle';
    await Clipboard.setData(ClipboardData(text: url));
    _message('تم نسخ رابط ملفك الشخصي العام.');
  }

  String _makeSlug(String title, String userId) {
    final base = title
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final safe = base.length < 3 ? 'wasl-brand' : base.substring(0, base.length > 35 ? 35 : base.length);
    return '$safe-${userId.substring(0, 6)}';
  }

  Future<void> _saveBusiness() async {
    final user = waslSupabase.auth.currentUser;
    final title = _business.text.trim();
    if (user == null || title.isEmpty) {
      _message('أدخل اسم النشاط التجاري أولاً.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final values = {
        'owner_id': user.id,
        'slug': _pageSlug ?? _makeSlug(title, user.id),
        'title': title,
        'description': _description.text.trim(),
        'contact_email': _businessEmail.text.trim().isEmpty ? null : _businessEmail.text.trim(),
        'contact_phone': _businessPhone.text.trim().isEmpty ? null : _businessPhone.text.trim(),
      };
      if (_pageId == null) {
        final created = await waslSupabase
            .from('business_pages')
            .insert(values)
            .select('id,slug')
            .single();
        _pageId = created['id'] as String;
        _pageSlug = created['slug'] as String;
      } else {
        await waslSupabase
            .from('business_pages')
            .update({
              'title': title,
              'description': _description.text.trim(),
              'contact_email': _businessEmail.text.trim().isEmpty ? null : _businessEmail.text.trim(),
              'contact_phone': _businessPhone.text.trim().isEmpty ? null : _businessPhone.text.trim(),
            })
            .eq('id', _pageId!);
      }
      if (!mounted) return;
      setState(() {});
      _message('تم حفظ صفحة نشاطك التجاري.');
    } on PostgrestException catch (error) {
      _message(error.message, error: true);
    } catch (error) {
      _message('تعذر حفظ صفحة النشاط: $error', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copyBusinessPageLink() async {
    if (_pageSlug == null) return;
    final url = 'https://ahmedbashiralhomidy2025-cpu.github.io/WASL-GLOBAL/#/p/$_pageSlug';
    await Clipboard.setData(ClipboardData(text: url));
    _message('تم نسخ رابط الصفحة العامة. سيعمل بعد نجاح نشر موقع WASL على GitHub Pages.');
  }

  Future<void> _togglePublish() async {
    final id = _pageId;
    if (id == null) {
      _message('احفظ صفحة النشاط أولاً.', error: true);
      return;
    }
    try {
      final next = !_isPublished;
      await waslSupabase.from('business_pages').update({'is_published': next}).eq('id', id);
      if (!mounted) return;
      setState(() => _isPublished = next);
      _message(next ? 'تم نشر الصفحة في قاعدة البيانات.' : 'تم إلغاء نشر الصفحة.');
    } catch (error) {
      _message('تعذر تغيير حالة النشر: $error', error: true);
    }
  }

  Future<void> _addLink() async {
    final id = _pageId;
    final label = _linkLabel.text.trim();
    final url = _linkUrl.text.trim();
    if (id == null) {
      _message('احفظ صفحة النشاط أولاً.', error: true);
      return;
    }
    final parsed = Uri.tryParse(url);
    if (label.isEmpty || parsed == null || !['http', 'https'].contains(parsed.scheme) || parsed.host.isEmpty) {
      _message('أدخل اسماً للرابط وعنواناً يبدأ بـ https:// أو http://', error: true);
      return;
    }
    try {
      final row = await waslSupabase.from('page_links').insert({
        'page_id': id,
        'label': label,
        'url': parsed.toString(),
        'sort_order': _links.length,
      }).select('id,label,url,icon_key,sort_order').single();
      if (!mounted) return;
      setState(() => _links = [..._links, row]);
      _linkLabel.clear();
      _linkUrl.clear();
      _message('تم حفظ الرابط.');
    } catch (error) {
      _message('تعذر حفظ الرابط: $error', error: true);
    }
  }

  Future<void> _deleteLink(String id) async {
    try {
      await waslSupabase.from('page_links').delete().eq('id', id);
      if (!mounted) return;
      setState(() => _links.removeWhere((row) => row['id'] == id));
      _message('تم حذف الرابط.');
    } catch (error) {
      _message('تعذر حذف الرابط: $error', error: true);
    }
  }

  void _showProfileQr() {
    final name = _name.text.trim();
    final email = waslSupabase.auth.currentUser?.email ?? '';
    final vcard = 'BEGIN:VCARD\nVERSION:3.0\nFN:$name\nN:$name;;;;\nEMAIL:$email\nEND:VCARD';
    showDialog<void>(context: context, builder: (context) => AlertDialog(
      backgroundColor: _panel,
      title: const Text('WASL contact QR'),
      content: SizedBox(width: 250, child: Column(mainAxisSize: MainAxisSize.min, children: [
        QrImageView(data: vcard, version: QrVersions.auto, size: 210, backgroundColor: Colors.white),
        const SizedBox(height: 12),
        const Text('Scan to save this contact to your address book.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60, fontSize: 12)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    ));
  }

  Future<void> _addProduct() async {
    final user = waslSupabase.auth.currentUser;
    final pageId = _pageId;
    final title = _product.text.trim();
    if (user == null || pageId == null) {
      _message('احفظ صفحة نشاطك التجاري أولاً.', error: true);
      return;
    }
    if (title.isEmpty) {
      _message('أدخل اسم المنتج أو الخدمة.', error: true);
      return;
    }
    final priceText = _price.text.trim();
    final price = priceText.isEmpty ? null : num.tryParse(priceText);
    if (priceText.isNotEmpty && (price == null || price < 0)) {
      _message('أدخل سعراً صحيحاً أو اترك الحقل فارغاً.', error: true);
      return;
    }
    try {
      final inserted = await waslSupabase.from('products').insert({
        'page_id': pageId,
        'title': title,
        'description': _productDescription.text.trim(),
        if (price != null) 'price': price,
        if (_currencyCode.text.trim().isNotEmpty) 'currency_code': _currencyCode.text.trim().toUpperCase(),
        if (_productImageUrl != null) 'image_url': _productImageUrl,
      }).select('id,title,description,price,currency_code,is_available,image_url').single();
      if (!mounted) return;
      setState(() {
        _products = [..._products, inserted];
        _productImageUrl = null;
      });
      _product.clear();
      _productDescription.clear();
      _price.clear();
      _message('تمت إضافة المنتج وحفظه.');
    } on PostgrestException catch (error) {
      _message(error.message, error: true);
    } catch (error) {
      _message('تعذرت إضافة المنتج: $error', error: true);
    }
  }

  Future<void> _deleteProduct(String id) async {
    try {
      await waslSupabase.from('products').delete().eq('id', id);
      if (!mounted) return;
      setState(() => _products.removeWhere((item) => item['id'] == id));
      _message('تم حذف المنتج.');
    } catch (error) {
      _message('تعذر حذف المنتج: $error', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final rtl = const {'ar', 'fa', 'ur'}
        .contains(Localizations.localeOf(context).languageCode);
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
          title: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.hub_rounded, color: _lavender, size: 25),
              SizedBox(width: 9),
              Text('WASL', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
              SizedBox(width: 5),
              Text('GLOBAL', style: TextStyle(color: _lavender, fontSize: 11, letterSpacing: 1.5)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: t.settings,
              onPressed: () => setState(() => _index = 4),
              icon: const Icon(Icons.tune_rounded),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: _lavender))
            : SafeArea(child: IndexedStack(index: _index, children: pages)),
        bottomNavigationBar: NavigationBar(
          backgroundColor: _panel,
          indicatorColor: _purple.withValues(alpha: .28),
          selectedIndex: _index,
          onDestinationSelected: (value) => setState(() => _index = value),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.grid_view_rounded), selectedIcon: const Icon(Icons.grid_view), label: t.explore),
            NavigationDestination(icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: t.profile),
            NavigationDestination(icon: const Icon(Icons.business_outlined), selectedIcon: const Icon(Icons.business), label: t.business),
            NavigationDestination(icon: const Icon(Icons.storefront_outlined), selectedIcon: const Icon(Icons.storefront), label: t.store),
            NavigationDestination(icon: const Icon(Icons.settings_outlined), selectedIcon: const Icon(Icons.settings), label: t.settings),
          ],
        ),
      ),
    );
  }

  Widget _home(AppLocalizations t) {
    final user = waslSupabase.auth.currentUser;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              colors: [Color(0xFF49218B), Color(0xFF211334), Color(0xFF171122)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: _lavender.withValues(alpha: .32)),
            boxShadow: [
              BoxShadow(color: _purple.withValues(alpha: .15), blurRadius: 30, offset: const Offset(0, 12)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('THE WORLD, CONNECTED.', style: TextStyle(color: _lavender, fontWeight: FontWeight.w800, letterSpacing: 1.3, fontSize: 11)),
              const SizedBox(height: 18),
              Text(t.welcomeTitle, style: const TextStyle(fontSize: 29, height: 1.12, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Text(t.welcomeSubtitle, style: const TextStyle(color: Colors.white70, height: 1.55)),
              const SizedBox(height: 22),
              FilledButton.icon(
                onPressed: () => setState(() => _index = 1),
                icon: const Icon(Icons.auto_awesome_rounded),
                label: Text(t.getStarted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text('Your WASL workspace', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        Text(user?.email ?? '', style: const TextStyle(color: Colors.white54)),
        const SizedBox(height: 16),
        _feature(Icons.badge_outlined, t.profile, 'Build your personal digital identity.', () => setState(() => _index = 1)),
        _feature(Icons.store_mall_directory_outlined, t.business, 'Create a home for your brand and services.', () => setState(() => _index = 2)),
        _feature(Icons.shopping_bag_outlined, t.store, 'Manage your products and service catalog.', () => setState(() => _index = 3)),
        const SizedBox(height: 12),
        const Text('WASL GLOBAL  •  Connect • Create • Discover', textAlign: TextAlign.center, style: TextStyle(color: Colors.white38, fontSize: 11, letterSpacing: .5)),
      ],
    );
  }

  Widget _feature(IconData icon, String title, String subtitle, VoidCallback onTap) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        leading: CircleAvatar(
          backgroundColor: _purple.withValues(alpha: .2),
          child: Icon(icon, color: _lavender),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(subtitle, style: const TextStyle(color: Colors.white60)),
        trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: _lavender),
        onTap: onTap,
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text(subtitle, style: const TextStyle(color: Colors.white60, height: 1.4)),
        ],
      ),
    );
  }

  Widget _profile(AppLocalizations t) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.profile, 'Your identity, presented beautifully.'),
        Center(
          child: Column(children: [
            CircleAvatar(
              radius: 48,
              backgroundColor: const Color(0xFF34204D),
              backgroundImage: _avatarUrl == null ? null : NetworkImage(_avatarUrl!),
              child: _avatarUrl == null ? const Icon(Icons.person, size: 42, color: _lavender) : null,
            ),
            const SizedBox(height: 10),
            TextButton.icon(onPressed: _uploadAvatar, icon: const Icon(Icons.add_a_photo_outlined), label: const Text('Upload profile photo')),
          ]),
        ),
        const SizedBox(height: 12),
        _textField(_name, 'Display name', Icons.person_outline, maxLength: 80),
        const SizedBox(height: 13),
        _textField(_handle, 'Username (English letters, numbers, _)', Icons.alternate_email, maxLength: 30),
        const SizedBox(height: 13),
        _textField(_bio, 'About you', Icons.edit_note_rounded, maxLines: 4, maxLength: 500),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _saving ? null : _saveProfile,
          icon: const Icon(Icons.cloud_done_outlined),
          label: Text(_saving ? 'Saving...' : 'Save profile'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: _showProfileQr, icon: const Icon(Icons.qr_code_2), label: const Text('Show contact QR')),
        const SizedBox(height: 22),
        _identityPreview(),
      ],
    );
  }

  Widget _identityPreview() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(colors: [Color(0xFF281344), _panel]),
        border: Border.all(color: _lavender.withValues(alpha: .25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              CircleAvatar(radius: 25, backgroundColor: Color(0xFF4B2780), child: Icon(Icons.person_rounded, color: _lavender, size: 28)),
              Spacer(),
              Icon(Icons.verified_rounded, color: _lavender),
            ],
          ),
          const SizedBox(height: 16),
          Text(_name.text.isEmpty ? 'Your name' : _name.text, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          if (_handle.text.isNotEmpty) Text('@${_handle.text}', style: const TextStyle(color: _lavender)),
          const SizedBox(height: 8),
          Text(_bio.text.isEmpty ? 'Your story starts here.' : _bio.text, style: const TextStyle(color: Colors.white70, height: 1.45)),
        ],
      ),
    );
  }

  Widget _businessPage(AppLocalizations t) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.business, 'A premium presence for your business or brand.'),
        if (_logoUrl != null)
          Row(children: [CircleAvatar(radius: 30, backgroundImage: NetworkImage(_logoUrl!)), const SizedBox(width: 10), const Text('Business logo')]),
        if (_pageId != null)
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _uploadBusinessLogo, icon: const Icon(Icons.storefront_outlined), label: const Text('Upload business logo'))),
        if (_coverUrl != null)
          ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.network(_coverUrl!, height: 150, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
        if (_pageId != null)
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _uploadBusinessCover, icon: const Icon(Icons.image_outlined), label: const Text('Upload business cover'))),
        _textField(_business, 'Business or brand name', Icons.storefront_outlined, maxLength: 100),
        const SizedBox(height: 13),
        _textField(_description, 'Describe your business', Icons.subject_rounded, maxLines: 5, maxLength: 3000),
        const SizedBox(height: 12),
        _textField(_businessEmail, 'Business email (optional)', Icons.email_outlined, keyboardType: TextInputType.emailAddress),
        const SizedBox(height: 12),
        _textField(_businessPhone, 'Business phone (optional)', Icons.phone_outlined, keyboardType: TextInputType.phone),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _saving ? null : _saveBusiness,
          icon: const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving...' : 'Save business page'),
        ),
        if (_pageSlug != null) ...[
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _togglePublish,
            icon: Icon(_isPublished ? Icons.visibility_off_outlined : Icons.public_rounded),
            label: Text(_isPublished ? 'Unpublish business page' : 'Publish business page'),
          ),
          Text(_isPublished ? 'Status: Published in the database.' : 'Status: Draft', style: const TextStyle(color: Colors.white60, fontSize: 12)),
          if (_isPublished)
            OutlinedButton.icon(onPressed: _copyBusinessPageLink, icon: const Icon(Icons.copy_rounded), label: const Text('Copy public page link')),
          const SizedBox(height: 14),
          Card(child: ListTile(
            leading: const Icon(Icons.link_rounded, color: _lavender),
            title: const Text('Page identifier'),
            subtitle: Text(_pageSlug!),
          )),
          const Text('Your public page link is available after the GitHub Pages deployment succeeds.', style: TextStyle(color: Colors.white54, fontSize: 12)),
        ],
        const SizedBox(height: 24),
        const Text('Contact & social links', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        _textField(_linkLabel, 'Link label (e.g. Website, Instagram)', Icons.label_outline, maxLength: 60),
        const SizedBox(height: 10),
        _textField(_linkUrl, 'Full URL (https://...)', Icons.link_rounded, keyboardType: TextInputType.url),
        const SizedBox(height: 10),
        FilledButton.tonalIcon(onPressed: _addLink, icon: const Icon(Icons.add_link), label: const Text('Add contact link')),
        const SizedBox(height: 8),
        if (_links.isEmpty) const Text('No links added yet.', style: TextStyle(color: Colors.white54)) else
          for (final link in _links)
            Card(child: ListTile(
              leading: const Icon(Icons.link_rounded, color: _lavender),
              title: Text(link['label']?.toString() ?? ''),
              subtitle: Text(link['url']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _deleteLink(link['id'] as String)),
            )),
      ],
    );
  }

  Widget _store(AppLocalizations t) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.store, 'Your products and services, organized in one place.'),
        _textField(_product, 'Product or service name', Icons.inventory_2_outlined, maxLength: 120),
        const SizedBox(height: 10),
        _textField(_productDescription, 'Product description (optional)', Icons.subject_outlined, maxLines: 2, maxLength: 2000),
        const SizedBox(height: 12),
        _textField(_price, 'Price (optional)', Icons.payments_outlined, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
        const SizedBox(height: 10),
        _textField(_currencyCode, 'Currency code (e.g. USD)', Icons.currency_exchange, maxLength: 3),
        const SizedBox(height: 14),
        if (_productImageUrl != null)
          ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.network(_productImageUrl!, height: 110, fit: BoxFit.cover)),
        OutlinedButton.icon(onPressed: _uploadProductImage, icon: const Icon(Icons.add_photo_alternate_outlined), label: const Text('Add product photo (optional)')),
        FilledButton.icon(onPressed: _addProduct, icon: const Icon(Icons.add_rounded), label: const Text('Add product')),
        const SizedBox(height: 22),
        Text('Your catalog  •  ${_products.length}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        if (_pageId == null)
          const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('Create and save your business page before adding products.', style: TextStyle(color: Colors.white60))))
        else if (_products.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('Your catalog is empty. Add your first product above.', style: TextStyle(color: Colors.white60))))
        else
          for (final item in _products)
            Card(
              child: ListTile(
                leading: item['image_url'] == null
                    ? const CircleAvatar(backgroundColor: Color(0xFF34204D), child: Icon(Icons.inventory_2_outlined, color: _lavender))
                    : CircleAvatar(backgroundImage: NetworkImage(item['image_url'] as String)),
                title: Text(item['title']?.toString() ?? ''),
                subtitle: Text(item['price'] == null ? 'Price not set' : '${item['price']} ${item['currency_code'] ?? ''}'),
                trailing: IconButton(
                  tooltip: 'Delete product',
                  icon: const Icon(Icons.delete_outline, color: Colors.white60),
                  onPressed: () => _deleteProduct(item['id'] as String),
                ),
              ),
            ),
      ],
    );
  }

  Widget _settings(AppLocalizations t) {
    const languages = [
      ('العربية', 'ar'), ('English', 'en'), ('Français', 'fr'),
      ('Español', 'es'), ('Deutsch', 'de'), ('Português', 'pt'),
      ('Italiano', 'it'), ('Türkçe', 'tr'), ('Русский', 'ru'),
      ('中文', 'zh'), ('日本語', 'ja'), ('한국어', 'ko'),
      ('हिन्दी', 'hi'), ('Bahasa Indonesia', 'id'), ('اردو', 'ur'),
      ('فارسی', 'fa'), ('Nederlands', 'nl'), ('বাংলা', 'bn'),
    ];
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.settings, 'Make WASL feel at home in your language.'),
        Card(
          child: Column(
            children: [
              for (final item in languages)
                RadioListTile<String>(
                  value: item.$2,
                  groupValue: Localizations.localeOf(context).languageCode,
                  title: Text(item.$1),
                  activeColor: _lavender,
                  onChanged: (value) {
                    if (value != null) widget.onLocaleChanged(Locale(value));
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Card(
          child: ListTile(
            leading: const Icon(Icons.logout_rounded, color: Colors.redAccent),
            title: const Text('Sign out'),
            onTap: () async {
              await waslSupabase.auth.signOut();
            },
          ),
        ),
        const SizedBox(height: 14),
        const Text('18 interface languages are currently included. Additional languages and full translation coverage require reviewed translation resources.', style: TextStyle(color: Colors.white54, fontSize: 12, height: 1.5)),
      ],
    );
  }

  Widget _textField(
    TextEditingController controller,
    String label,
    IconData icon, {
    int maxLines = 1,
    int? maxLength,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: _lavender),
      ),
    );
  }
}


class PublicBusinessPage extends StatefulWidget {
  const PublicBusinessPage({required this.slug, super.key});
  final String slug;

  @override
  State<PublicBusinessPage> createState() => _PublicBusinessPageState();
}

class _PublicBusinessPageState extends State<PublicBusinessPage> {
  late Future<Map<String, dynamic>?> _pageFuture;

  @override
  void initState() {
    super.initState();
    _pageFuture = _loadPage();
  }

  Future<Map<String, dynamic>?> _loadPage() async {
    final page = await waslSupabase
        .from('business_pages')
        .select('id,title,description,logo_url,cover_url,contact_email,contact_phone')
        .eq('slug', widget.slug)
        .eq('is_published', true)
        .maybeSingle();
    if (page == null) return null;
    final products = await waslSupabase
        .from('products')
        .select('id,title,description,price,currency_code,image_url')
        .eq('page_id', page['id'])
        .eq('is_available', true)
        .order('sort_order');
    final links = await waslSupabase
        .from('page_links')
        .select('id,label,url,icon_key')
        .eq('page_id', page['id'])
        .order('sort_order');
    return {
      'page': page,
      'products': List<Map<String, dynamic>>.from(products),
      'links': List<Map<String, dynamic>>.from(links),
    };
  }

  Future<void> _openExternal(String value) async {
    final uri = Uri.tryParse(value);
    if (uri == null || !['http', 'https', 'mailto', 'tel'].contains(uri.scheme)) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('WASL GLOBAL', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5)),
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _pageFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: _lavender));
          }
          if (snapshot.hasError) {
            return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('This page could not be loaded. Please try again later.\\n${snapshot.error}', textAlign: TextAlign.center),
            ));
          }
          final data = snapshot.data;
          if (data == null) {
            return const Center(child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('This business page is unavailable or has not been published.', textAlign: TextAlign.center),
            ));
          }
          final page = data['page'] as Map<String, dynamic>;
          final products = data['products'] as List<Map<String, dynamic>>;
          final links = data['links'] as List<Map<String, dynamic>>;
          final cover = page['cover_url'] as String?;
          final logo = page['logo_url'] as String?;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
                children: [
                  if (cover != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Image.network(cover, height: 220, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                    ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: _panel,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: _lavender.withValues(alpha: .2)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (logo != null)
                          CircleAvatar(radius: 34, backgroundImage: NetworkImage(logo)),
                        Text(page['title']?.toString() ?? 'Business',
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 8),
                        Text(page['description']?.toString() ?? '',
                          style: const TextStyle(color: Colors.white70, height: 1.5)),
                      if ((page['contact_email'] ?? '').toString().isNotEmpty)
                        TextButton.icon(onPressed: () => _openExternal('mailto:${page['contact_email']}'), icon: const Icon(Icons.email_outlined), label: Text(page['contact_email'].toString())),
                      if ((page['contact_phone'] ?? '').toString().isNotEmpty)
                        TextButton.icon(onPressed: () => _openExternal('tel:${page['contact_phone']}'), icon: const Icon(Icons.phone_outlined), label: Text(page['contact_phone'].toString())),
                        const SizedBox(height: 10),
                        const Text('WASL GLOBAL • Connect • Create • Discover',
                          style: TextStyle(color: _lavender, fontSize: 11, letterSpacing: .6)),
                      ],
                    ),
                  ),
                  if (links.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text('Connect with us', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    for (final link in links)
                      Card(child: ListTile(
                        leading: const Icon(Icons.open_in_new_rounded, color: _lavender),
                        title: Text(link['label']?.toString() ?? ''),
                        subtitle: Text(link['url']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => _openExternal(link['url']?.toString() ?? ''),
                      )),
                  ],
                  if (products.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text('Products & services', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    for (final product in products)
                      Card(
                        child: ListTile(
                          leading: product['image_url'] == null
                              ? const CircleAvatar(backgroundColor: Color(0xFF34204D), child: Icon(Icons.inventory_2_outlined, color: _lavender))
                              : CircleAvatar(backgroundImage: NetworkImage(product['image_url'] as String)),
                          title: Text(product['title']?.toString() ?? ''),
                          subtitle: Text(product['description']?.toString() ?? ''),
                          trailing: product['price'] == null
                              ? null
                              : Text('${product['price']} ${product['currency_code'] ?? ''}', style: const TextStyle(color: _lavender, fontWeight: FontWeight.bold)),
                        ),
                      ),
                  ],
                  const SizedBox(height: 24),
                  const Text('Published with WASL GLOBAL', textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white38, fontSize: 12)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
).hasMatch(handle)) {
      _message('اجعل ملفك عاماً واحفظ اسم مستخدم صحيحاً أولاً.', error: true);
      return;
    }
    final url = 'https://ahmedbashiralhomidy2025-cpu.github.io/WASL-GLOBAL/#/u/$handle';
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _panel,
        title: const Text('Public WASL profile QR'),
        content: SizedBox(
          width: 250,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              QrImageView(data: url, version: QrVersions.auto, size: 210, backgroundColor: Colors.white),
              const SizedBox(height: 12),
              const Text('Scan to open your public WASL profile.', textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 12)),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
      ),
    );
  }

  Future<void> _addProduct() async {
    final user = waslSupabase.auth.currentUser;
    final pageId = _pageId;
    final title = _product.text.trim();
    if (user == null || pageId == null) {
      _message('احفظ صفحة نشاطك التجاري أولاً.', error: true);
      return;
    }
    if (title.isEmpty) {
      _message('أدخل اسم المنتج أو الخدمة.', error: true);
      return;
    }
    final priceText = _price.text.trim();
    final price = priceText.isEmpty ? null : num.tryParse(priceText);
    if (priceText.isNotEmpty && (price == null || price < 0)) {
      _message('أدخل سعراً صحيحاً أو اترك الحقل فارغاً.', error: true);
      return;
    }
    try {
      final inserted = await waslSupabase.from('products').insert({
        'page_id': pageId,
        'title': title,
        'description': _productDescription.text.trim(),
        if (price != null) 'price': price,
        if (_currencyCode.text.trim().isNotEmpty) 'currency_code': _currencyCode.text.trim().toUpperCase(),
        if (_productImageUrl != null) 'image_url': _productImageUrl,
      }).select('id,title,description,price,currency_code,is_available,image_url').single();
      if (!mounted) return;
      setState(() {
        _products = [..._products, inserted];
        _productImageUrl = null;
      });
      _product.clear();
      _productDescription.clear();
      _price.clear();
      _message('تمت إضافة المنتج وحفظه.');
    } on PostgrestException catch (error) {
      _message(error.message, error: true);
    } catch (error) {
      _message('تعذرت إضافة المنتج: $error', error: true);
    }
  }

  Future<void> _editProduct(Map<String, dynamic> item) async {
    final title = TextEditingController(text: item['title']?.toString() ?? '');
    final description = TextEditingController(text: item['description']?.toString() ?? '');
    final price = TextEditingController(text: item['price']?.toString() ?? '');
    final currency = TextEditingController(text: item['currency_code']?.toString() ?? 'USD');
    final formKey = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _panel,
        title: const Text('Edit product or service'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: title,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'Name'),
                  validator: (value) => value == null || value.trim().isEmpty ? 'Name is required' : null,
                ),
                TextFormField(
                  controller: description,
                  maxLength: 2000,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                TextFormField(
                  controller: price,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Price (optional)'),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return null;
                    final parsed = num.tryParse(value.trim());
                    return parsed == null || parsed < 0 ? 'Enter a valid non-negative price' : null;
                  },
                ),
                TextFormField(
                  controller: currency,
                  maxLength: 3,
                  decoration: const InputDecoration(labelText: 'Currency code'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (formKey.currentState?.validate() ?? false) Navigator.pop(dialogContext, true);
          }, child: const Text('Save changes')),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        final rawPrice = price.text.trim();
        await waslSupabase.from('products').update({
          'title': title.text.trim(),
          'description': description.text.trim(),
          'price': rawPrice.isEmpty ? null : num.parse(rawPrice),
          'currency_code': currency.text.trim().isEmpty ? null : currency.text.trim().toUpperCase(),
        }).eq('id', item['id']);
        if (!mounted) return;
        setState(() {
          final index = _products.indexWhere((row) => row['id'] == item['id']);
          if (index >= 0) {
            _products[index] = {
              ..._products[index],
              'title': title.text.trim(),
              'description': description.text.trim(),
              'price': rawPrice.isEmpty ? null : num.parse(rawPrice),
              'currency_code': currency.text.trim().isEmpty ? null : currency.text.trim().toUpperCase(),
            };
          }
        });
        _message('Product updated.');
      } catch (error) {
        _message('Could not update product: $error', error: true);
      }
    }
    title.dispose();
    description.dispose();
    price.dispose();
    currency.dispose();
  }

  Future<void> _toggleProductAvailability(Map<String, dynamic> item) async {
    final next = item['is_available'] != true;
    try {
      await waslSupabase.from('products').update({'is_available': next}).eq('id', item['id']);
      if (!mounted) return;
      setState(() {
        final index = _products.indexWhere((row) => row['id'] == item['id']);
        if (index >= 0) _products[index] = {..._products[index], 'is_available': next};
      });
      _message(next ? 'Product is now visible on your public page.' : 'Product hidden from your public page.');
    } catch (error) {
      _message('Could not change product availability: $error', error: true);
    }
  }

  Future<void> _deleteProduct(String id) async {
    try {
      await waslSupabase.from('products').delete().eq('id', id);
      if (!mounted) return;
      setState(() => _products.removeWhere((item) => item['id'] == id));
      _message('تم حذف المنتج.');
    } catch (error) {
      _message('تعذر حذف المنتج: $error', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final rtl = const {'ar', 'fa', 'ur'}
        .contains(Localizations.localeOf(context).languageCode);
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
          title: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.hub_rounded, color: _lavender, size: 25),
              SizedBox(width: 9),
              Text('WASL', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
              SizedBox(width: 5),
              Text('GLOBAL', style: TextStyle(color: _lavender, fontSize: 11, letterSpacing: 1.5)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: t.settings,
              onPressed: () => setState(() => _index = 4),
              icon: const Icon(Icons.tune_rounded),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: _lavender))
            : SafeArea(child: IndexedStack(index: _index, children: pages)),
        bottomNavigationBar: NavigationBar(
          backgroundColor: _panel,
          indicatorColor: _purple.withValues(alpha: .28),
          selectedIndex: _index,
          onDestinationSelected: (value) => setState(() => _index = value),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.grid_view_rounded), selectedIcon: const Icon(Icons.grid_view), label: t.explore),
            NavigationDestination(icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: t.profile),
            NavigationDestination(icon: const Icon(Icons.business_outlined), selectedIcon: const Icon(Icons.business), label: t.business),
            NavigationDestination(icon: const Icon(Icons.storefront_outlined), selectedIcon: const Icon(Icons.storefront), label: t.store),
            NavigationDestination(icon: const Icon(Icons.settings_outlined), selectedIcon: const Icon(Icons.settings), label: t.settings),
          ],
        ),
      ),
    );
  }

  Widget _home(AppLocalizations t) {
    final user = waslSupabase.auth.currentUser;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              colors: [Color(0xFF49218B), Color(0xFF211334), Color(0xFF171122)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: _lavender.withValues(alpha: .32)),
            boxShadow: [
              BoxShadow(color: _purple.withValues(alpha: .15), blurRadius: 30, offset: const Offset(0, 12)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('THE WORLD, CONNECTED.', style: TextStyle(color: _lavender, fontWeight: FontWeight.w800, letterSpacing: 1.3, fontSize: 11)),
              const SizedBox(height: 18),
              Text(t.welcomeTitle, style: const TextStyle(fontSize: 29, height: 1.12, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Text(t.welcomeSubtitle, style: const TextStyle(color: Colors.white70, height: 1.55)),
              const SizedBox(height: 22),
              FilledButton.icon(
                onPressed: () => setState(() => _index = 1),
                icon: const Icon(Icons.auto_awesome_rounded),
                label: Text(t.getStarted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text('Your WASL workspace', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        Text(user?.email ?? '', style: const TextStyle(color: Colors.white54)),
        const SizedBox(height: 16),
        _feature(Icons.badge_outlined, t.profile, 'Build your personal digital identity.', () => setState(() => _index = 1)),
        _feature(Icons.store_mall_directory_outlined, t.business, 'Create a home for your brand and services.', () => setState(() => _index = 2)),
        _feature(Icons.shopping_bag_outlined, t.store, 'Manage your products and service catalog.', () => setState(() => _index = 3)),
        const SizedBox(height: 12),
        const Text('WASL GLOBAL  •  Connect • Create • Discover', textAlign: TextAlign.center, style: TextStyle(color: Colors.white38, fontSize: 11, letterSpacing: .5)),
      ],
    );
  }

  Widget _feature(IconData icon, String title, String subtitle, VoidCallback onTap) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        leading: CircleAvatar(
          backgroundColor: _purple.withValues(alpha: .2),
          child: Icon(icon, color: _lavender),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(subtitle, style: const TextStyle(color: Colors.white60)),
        trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: _lavender),
        onTap: onTap,
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text(subtitle, style: const TextStyle(color: Colors.white60, height: 1.4)),
        ],
      ),
    );
  }

  Widget _profile(AppLocalizations t) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.profile, 'Your identity, presented beautifully.'),
        Center(
          child: Column(children: [
            CircleAvatar(
              radius: 48,
              backgroundColor: const Color(0xFF34204D),
              backgroundImage: _avatarUrl == null ? null : NetworkImage(_avatarUrl!),
              child: _avatarUrl == null ? const Icon(Icons.person, size: 42, color: _lavender) : null,
            ),
            const SizedBox(height: 10),
            TextButton.icon(onPressed: _uploadAvatar, icon: const Icon(Icons.add_a_photo_outlined), label: const Text('Upload profile photo')),
          ]),
        ),
        const SizedBox(height: 12),
        _textField(_name, 'Display name', Icons.person_outline, maxLength: 80),
        const SizedBox(height: 13),
        _textField(_handle, 'Username (English letters, numbers, _)', Icons.alternate_email, maxLength: 30),
        const SizedBox(height: 13),
        _textField(_bio, 'About you', Icons.edit_note_rounded, maxLines: 4, maxLength: 500),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _saving ? null : _saveProfile,
          icon: const Icon(Icons.cloud_done_outlined),
          label: Text(_saving ? 'Saving...' : 'Save profile'),
        ),
        const SizedBox(height: 12),
        Card(
          child: SwitchListTile(
            value: _isProfilePublic,
            onChanged: (value) => setState(() => _isProfilePublic = value),
            title: const Text('Make my profile public'),
            subtitle: const Text('When enabled, anyone with your public link can view your name, username, bio and avatar.'),
            activeThumbColor: _lavender,
          ),
        ),
        OutlinedButton.icon(
          onPressed: _copyPublicProfileLink,
          icon: const Icon(Icons.link_rounded),
          label: const Text('Copy public profile link'),
        ),
        OutlinedButton.icon(onPressed: _showProfileQr, icon: const Icon(Icons.qr_code_2), label: const Text('Show contact QR')),
        const SizedBox(height: 22),
        _identityPreview(),
      ],
    );
  }

  Widget _identityPreview() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(colors: [Color(0xFF281344), _panel]),
        border: Border.all(color: _lavender.withValues(alpha: .25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              CircleAvatar(radius: 25, backgroundColor: Color(0xFF4B2780), child: Icon(Icons.person_rounded, color: _lavender, size: 28)),
              Spacer(),
              Icon(Icons.verified_rounded, color: _lavender),
            ],
          ),
          const SizedBox(height: 16),
          Text(_name.text.isEmpty ? 'Your name' : _name.text, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          if (_handle.text.isNotEmpty) Text('@${_handle.text}', style: const TextStyle(color: _lavender)),
          const SizedBox(height: 8),
          Text(_bio.text.isEmpty ? 'Your story starts here.' : _bio.text, style: const TextStyle(color: Colors.white70, height: 1.45)),
        ],
      ),
    );
  }

  Widget _businessPage(AppLocalizations t) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.business, 'A premium presence for your business or brand.'),
        if (_logoUrl != null)
          Row(children: [CircleAvatar(radius: 30, backgroundImage: NetworkImage(_logoUrl!)), const SizedBox(width: 10), const Text('Business logo')]),
        if (_pageId != null)
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _uploadBusinessLogo, icon: const Icon(Icons.storefront_outlined), label: const Text('Upload business logo'))),
        if (_coverUrl != null)
          ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.network(_coverUrl!, height: 150, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
        if (_pageId != null)
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _uploadBusinessCover, icon: const Icon(Icons.image_outlined), label: const Text('Upload business cover'))),
        _textField(_business, 'Business or brand name', Icons.storefront_outlined, maxLength: 100),
        const SizedBox(height: 13),
        _textField(_description, 'Describe your business', Icons.subject_rounded, maxLines: 5, maxLength: 3000),
        const SizedBox(height: 12),
        _textField(_businessEmail, 'Business email (optional)', Icons.email_outlined, keyboardType: TextInputType.emailAddress),
        const SizedBox(height: 12),
        _textField(_businessPhone, 'Business phone (optional)', Icons.phone_outlined, keyboardType: TextInputType.phone),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _saving ? null : _saveBusiness,
          icon: const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving...' : 'Save business page'),
        ),
        if (_pageSlug != null) ...[
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _togglePublish,
            icon: Icon(_isPublished ? Icons.visibility_off_outlined : Icons.public_rounded),
            label: Text(_isPublished ? 'Unpublish business page' : 'Publish business page'),
          ),
          Text(_isPublished ? 'Status: Published in the database.' : 'Status: Draft', style: const TextStyle(color: Colors.white60, fontSize: 12)),
          if (_isPublished)
            OutlinedButton.icon(onPressed: _copyBusinessPageLink, icon: const Icon(Icons.copy_rounded), label: const Text('Copy public page link')),
          const SizedBox(height: 14),
          Card(child: ListTile(
            leading: const Icon(Icons.link_rounded, color: _lavender),
            title: const Text('Page identifier'),
            subtitle: Text(_pageSlug!),
          )),
          const Text('Your public page link is available after the GitHub Pages deployment succeeds.', style: TextStyle(color: Colors.white54, fontSize: 12)),
        ],
        const SizedBox(height: 24),
        const Text('Contact & social links', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        _textField(_linkLabel, 'Link label (e.g. Website, Instagram)', Icons.label_outline, maxLength: 60),
        const SizedBox(height: 10),
        _textField(_linkUrl, 'Full URL (https://...)', Icons.link_rounded, keyboardType: TextInputType.url),
        const SizedBox(height: 10),
        FilledButton.tonalIcon(onPressed: _addLink, icon: const Icon(Icons.add_link), label: const Text('Add contact link')),
        const SizedBox(height: 8),
        if (_links.isEmpty) const Text('No links added yet.', style: TextStyle(color: Colors.white54)) else
          for (final link in _links)
            Card(child: ListTile(
              leading: const Icon(Icons.link_rounded, color: _lavender),
              title: Text(link['label']?.toString() ?? ''),
              subtitle: Text(link['url']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _deleteLink(link['id'] as String)),
            )),
      ],
    );
  }

  Widget _store(AppLocalizations t) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.store, 'Your products and services, organized in one place.'),
        _textField(_product, 'Product or service name', Icons.inventory_2_outlined, maxLength: 120),
        const SizedBox(height: 10),
        _textField(_productDescription, 'Product description (optional)', Icons.subject_outlined, maxLines: 2, maxLength: 2000),
        const SizedBox(height: 12),
        _textField(_price, 'Price (optional)', Icons.payments_outlined, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
        const SizedBox(height: 10),
        _textField(_currencyCode, 'Currency code (e.g. USD)', Icons.currency_exchange, maxLength: 3),
        const SizedBox(height: 14),
        if (_productImageUrl != null)
          ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.network(_productImageUrl!, height: 110, fit: BoxFit.cover)),
        OutlinedButton.icon(onPressed: _uploadProductImage, icon: const Icon(Icons.add_photo_alternate_outlined), label: const Text('Add product photo (optional)')),
        FilledButton.icon(onPressed: _addProduct, icon: const Icon(Icons.add_rounded), label: const Text('Add product')),
        const SizedBox(height: 22),
        Text('Your catalog  •  ${_products.length}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        if (_pageId == null)
          const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('Create and save your business page before adding products.', style: TextStyle(color: Colors.white60))))
        else if (_products.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('Your catalog is empty. Add your first product above.', style: TextStyle(color: Colors.white60))))
        else
          for (final item in _products)
            Card(
              child: ListTile(
                leading: item['image_url'] == null
                    ? const CircleAvatar(backgroundColor: Color(0xFF34204D), child: Icon(Icons.inventory_2_outlined, color: _lavender))
                    : CircleAvatar(backgroundImage: NetworkImage(item['image_url'] as String)),
                title: Text(item['title']?.toString() ?? ''),
                subtitle: Text(item['price'] == null ? 'Price not set' : '${item['price']} ${item['currency_code'] ?? ''}'),
                trailing: PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'edit') _editProduct(item);
                    if (value == 'availability') _toggleProductAvailability(item);
                    if (value == 'delete') _deleteProduct(item['id'] as String);
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'availability', child: Text(item['is_available'] == true ? 'Hide from public page' : 'Show on public page')),
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Widget _settings(AppLocalizations t) {
    const languages = [
      ('العربية', 'ar'), ('English', 'en'), ('Français', 'fr'),
      ('Español', 'es'), ('Deutsch', 'de'), ('Português', 'pt'),
      ('Italiano', 'it'), ('Türkçe', 'tr'), ('Русский', 'ru'),
      ('中文', 'zh'), ('日本語', 'ja'), ('한국어', 'ko'),
      ('हिन्दी', 'hi'), ('Bahasa Indonesia', 'id'), ('اردو', 'ur'),
      ('فارسی', 'fa'), ('Nederlands', 'nl'), ('বাংলা', 'bn'),
    ];
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.settings, 'Make WASL feel at home in your language.'),
        Card(
          child: Column(
            children: [
              for (final item in languages)
                RadioListTile<String>(
                  value: item.$2,
                  groupValue: Localizations.localeOf(context).languageCode,
                  title: Text(item.$1),
                  activeColor: _lavender,
                  onChanged: (value) {
                    if (value != null) widget.onLocaleChanged(Locale(value));
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Card(
          child: ListTile(
            leading: const Icon(Icons.logout_rounded, color: Colors.redAccent),
            title: const Text('Sign out'),
            onTap: () async {
              await waslSupabase.auth.signOut();
            },
          ),
        ),
        const SizedBox(height: 14),
        const Text('18 interface languages are currently included. Additional languages and full translation coverage require reviewed translation resources.', style: TextStyle(color: Colors.white54, fontSize: 12, height: 1.5)),
      ],
    );
  }

  Widget _textField(
    TextEditingController controller,
    String label,
    IconData icon, {
    int maxLines = 1,
    int? maxLength,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: _lavender),
      ),
    );
  }
}


class PublicProfilePage extends StatefulWidget {
  const PublicProfilePage({required this.handle, super.key});
  final String handle;

  @override
  State<PublicProfilePage> createState() => _PublicProfilePageState();
}

class _PublicProfilePageState extends State<PublicProfilePage> {
  late Future<Map<String, dynamic>?> _profileFuture;

  @override
  void initState() {
    super.initState();
    _profileFuture = _loadPublicProfile();
  }

  Future<Map<String, dynamic>?> _loadPublicProfile() async {
    final profile = await waslSupabase
        .from('profiles')
        .select('display_name,handle,bio,avatar_url')
        .eq('handle', widget.handle)
        .eq('is_public', true)
        .maybeSingle();
    if (profile == null) return null;
    final result = Map<String, dynamic>.from(profile);
    final avatarPath = result['avatar_url'] as String?;
    if (avatarPath != null && avatarPath.isNotEmpty &&
        !avatarPath.startsWith('http://') && !avatarPath.startsWith('https://')) {
      try {
        result['avatar_url'] = await waslSupabase.storage.from('wasl-avatars').createSignedUrl(avatarPath, 604800);
      } catch (_) {
        result['avatar_url'] = null;
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('WASL GLOBAL', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.4)),
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _profileFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: _lavender));
          }
          if (snapshot.hasError) {
            return const Center(child: Text('This profile could not be loaded. Please try again.'));
          }
          final profile = snapshot.data;
          if (profile == null) {
            return const Center(child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('This profile is private or unavailable.', textAlign: TextAlign.center),
            ));
          }
          final avatar = profile['avatar_url'] as String?;
          final name = (profile['display_name'] ?? '').toString();
          final handle = (profile['handle'] ?? '').toString();
          final bio = (profile['bio'] ?? '').toString();
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 30),
                  Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: _panel,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: _lavender.withValues(alpha: .24)),
                    ),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 54,
                          backgroundColor: const Color(0xFF34204D),
                          backgroundImage: avatar == null ? null : NetworkImage(avatar),
                          child: avatar == null ? const Icon(Icons.person, size: 48, color: _lavender) : null,
                        ),
                        const SizedBox(height: 18),
                        Text(name.isEmpty ? 'WASL member' : name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                        if (handle.isNotEmpty)
                          Text('@$handle', style: const TextStyle(color: _lavender, fontSize: 15)),
                        if (bio.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(bio, textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70, height: 1.6)),
                        ],
                        const SizedBox(height: 24),
                        const Text('WASL GLOBAL • Connect • Create • Discover',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: _lavender, fontSize: 11, letterSpacing: .6)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text('A digital identity powered by WASL GLOBAL.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white54, fontSize: 12)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class PublicBusinessPage extends StatefulWidget {
  const PublicBusinessPage({required this.slug, super.key});
  final String slug;

  @override
  State<PublicBusinessPage> createState() => _PublicBusinessPageState();
}

class _PublicBusinessPageState extends State<PublicBusinessPage> {
  late Future<Map<String, dynamic>?> _pageFuture;

  @override
  void initState() {
    super.initState();
    _pageFuture = _loadPage();
  }

  Future<Map<String, dynamic>?> _loadPage() async {
    final page = await waslSupabase
        .from('business_pages')
        .select('id,title,description,logo_url,cover_url,contact_email,contact_phone')
        .eq('slug', widget.slug)
        .eq('is_published', true)
        .maybeSingle();
    if (page == null) return null;
    final products = await waslSupabase
        .from('products')
        .select('id,title,description,price,currency_code,image_url')
        .eq('page_id', page['id'])
        .eq('is_available', true)
        .order('sort_order');
    final links = await waslSupabase
        .from('page_links')
        .select('id,label,url,icon_key')
        .eq('page_id', page['id'])
        .order('sort_order');
    return {
      'page': page,
      'products': List<Map<String, dynamic>>.from(products),
      'links': List<Map<String, dynamic>>.from(links),
    };
  }

  Future<void> _openExternal(String value) async {
    final uri = Uri.tryParse(value);
    if (uri == null || !['http', 'https', 'mailto', 'tel'].contains(uri.scheme)) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('WASL GLOBAL', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5)),
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _pageFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: _lavender));
          }
          if (snapshot.hasError) {
            return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('This page could not be loaded. Please try again later.\\n${snapshot.error}', textAlign: TextAlign.center),
            ));
          }
          final data = snapshot.data;
          if (data == null) {
            return const Center(child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('This business page is unavailable or has not been published.', textAlign: TextAlign.center),
            ));
          }
          final page = data['page'] as Map<String, dynamic>;
          final products = data['products'] as List<Map<String, dynamic>>;
          final links = data['links'] as List<Map<String, dynamic>>;
          final cover = page['cover_url'] as String?;
          final logo = page['logo_url'] as String?;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
                children: [
                  if (cover != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Image.network(cover, height: 220, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                    ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: _panel,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: _lavender.withValues(alpha: .2)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (logo != null)
                          CircleAvatar(radius: 34, backgroundImage: NetworkImage(logo)),
                        Text(page['title']?.toString() ?? 'Business',
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 8),
                        Text(page['description']?.toString() ?? '',
                          style: const TextStyle(color: Colors.white70, height: 1.5)),
                      if ((page['contact_email'] ?? '').toString().isNotEmpty)
                        TextButton.icon(onPressed: () => _openExternal('mailto:${page['contact_email']}'), icon: const Icon(Icons.email_outlined), label: Text(page['contact_email'].toString())),
                      if ((page['contact_phone'] ?? '').toString().isNotEmpty)
                        TextButton.icon(onPressed: () => _openExternal('tel:${page['contact_phone']}'), icon: const Icon(Icons.phone_outlined), label: Text(page['contact_phone'].toString())),
                        const SizedBox(height: 10),
                        const Text('WASL GLOBAL • Connect • Create • Discover',
                          style: TextStyle(color: _lavender, fontSize: 11, letterSpacing: .6)),
                      ],
                    ),
                  ),
                  if (links.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text('Connect with us', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    for (final link in links)
                      Card(child: ListTile(
                        leading: const Icon(Icons.open_in_new_rounded, color: _lavender),
                        title: Text(link['label']?.toString() ?? ''),
                        subtitle: Text(link['url']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => _openExternal(link['url']?.toString() ?? ''),
                      )),
                  ],
                  if (products.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text('Products & services', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    for (final product in products)
                      Card(
                        child: ListTile(
                          leading: product['image_url'] == null
                              ? const CircleAvatar(backgroundColor: Color(0xFF34204D), child: Icon(Icons.inventory_2_outlined, color: _lavender))
                              : CircleAvatar(backgroundImage: NetworkImage(product['image_url'] as String)),
                          title: Text(product['title']?.toString() ?? ''),
                          subtitle: Text(product['description']?.toString() ?? ''),
                          trailing: product['price'] == null
                              ? null
                              : Text('${product['price']} ${product['currency_code'] ?? ''}', style: const TextStyle(color: _lavender, fontWeight: FontWeight.bold)),
                        ),
                      ),
                  ],
                  const SizedBox(height: 24),
                  const Text('Published with WASL GLOBAL', textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white38, fontSize: 12)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
).hasMatch(handle)) {
      _message('فعّل إظهار الملف الشخصي واحفظ اسم مستخدم صحيحاً أولاً.', error: true);
      return;
    }
    final url = 'https://ahmedbashiralhomidy2025-cpu.github.io/WASL-GLOBAL/#/u/$handle';
    await Clipboard.setData(ClipboardData(text: url));
    _message('تم نسخ رابط ملفك الشخصي العام.');
  }

  String _makeSlug(String title, String userId) {
    final base = title
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final safe = base.length < 3 ? 'wasl-brand' : base.substring(0, base.length > 35 ? 35 : base.length);
    return '$safe-${userId.substring(0, 6)}';
  }

  Future<void> _saveBusiness() async {
    final user = waslSupabase.auth.currentUser;
    final title = _business.text.trim();
    if (user == null || title.isEmpty) {
      _message('أدخل اسم النشاط التجاري أولاً.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final values = {
        'owner_id': user.id,
        'slug': _pageSlug ?? _makeSlug(title, user.id),
        'title': title,
        'description': _description.text.trim(),
        'contact_email': _businessEmail.text.trim().isEmpty ? null : _businessEmail.text.trim(),
        'contact_phone': _businessPhone.text.trim().isEmpty ? null : _businessPhone.text.trim(),
      };
      if (_pageId == null) {
        final created = await waslSupabase
            .from('business_pages')
            .insert(values)
            .select('id,slug')
            .single();
        _pageId = created['id'] as String;
        _pageSlug = created['slug'] as String;
      } else {
        await waslSupabase
            .from('business_pages')
            .update({
              'title': title,
              'description': _description.text.trim(),
              'contact_email': _businessEmail.text.trim().isEmpty ? null : _businessEmail.text.trim(),
              'contact_phone': _businessPhone.text.trim().isEmpty ? null : _businessPhone.text.trim(),
            })
            .eq('id', _pageId!);
      }
      if (!mounted) return;
      setState(() {});
      _message('تم حفظ صفحة نشاطك التجاري.');
    } on PostgrestException catch (error) {
      _message(error.message, error: true);
    } catch (error) {
      _message('تعذر حفظ صفحة النشاط: $error', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copyBusinessPageLink() async {
    if (_pageSlug == null) return;
    final url = 'https://ahmedbashiralhomidy2025-cpu.github.io/WASL-GLOBAL/#/p/$_pageSlug';
    await Clipboard.setData(ClipboardData(text: url));
    _message('تم نسخ رابط الصفحة العامة. سيعمل بعد نجاح نشر موقع WASL على GitHub Pages.');
  }

  Future<void> _togglePublish() async {
    final id = _pageId;
    if (id == null) {
      _message('احفظ صفحة النشاط أولاً.', error: true);
      return;
    }
    try {
      final next = !_isPublished;
      await waslSupabase.from('business_pages').update({'is_published': next}).eq('id', id);
      if (!mounted) return;
      setState(() => _isPublished = next);
      _message(next ? 'تم نشر الصفحة في قاعدة البيانات.' : 'تم إلغاء نشر الصفحة.');
    } catch (error) {
      _message('تعذر تغيير حالة النشر: $error', error: true);
    }
  }

  Future<void> _addLink() async {
    final id = _pageId;
    final label = _linkLabel.text.trim();
    final url = _linkUrl.text.trim();
    if (id == null) {
      _message('احفظ صفحة النشاط أولاً.', error: true);
      return;
    }
    final parsed = Uri.tryParse(url);
    if (label.isEmpty || parsed == null || !['http', 'https'].contains(parsed.scheme) || parsed.host.isEmpty) {
      _message('أدخل اسماً للرابط وعنواناً يبدأ بـ https:// أو http://', error: true);
      return;
    }
    try {
      final row = await waslSupabase.from('page_links').insert({
        'page_id': id,
        'label': label,
        'url': parsed.toString(),
        'sort_order': _links.length,
      }).select('id,label,url,icon_key,sort_order').single();
      if (!mounted) return;
      setState(() => _links = [..._links, row]);
      _linkLabel.clear();
      _linkUrl.clear();
      _message('تم حفظ الرابط.');
    } catch (error) {
      _message('تعذر حفظ الرابط: $error', error: true);
    }
  }

  Future<void> _deleteLink(String id) async {
    try {
      await waslSupabase.from('page_links').delete().eq('id', id);
      if (!mounted) return;
      setState(() => _links.removeWhere((row) => row['id'] == id));
      _message('تم حذف الرابط.');
    } catch (error) {
      _message('تعذر حذف الرابط: $error', error: true);
    }
  }

  void _showProfileQr() {
    final name = _name.text.trim();
    final email = waslSupabase.auth.currentUser?.email ?? '';
    final vcard = 'BEGIN:VCARD\nVERSION:3.0\nFN:$name\nN:$name;;;;\nEMAIL:$email\nEND:VCARD';
    showDialog<void>(context: context, builder: (context) => AlertDialog(
      backgroundColor: _panel,
      title: const Text('WASL contact QR'),
      content: SizedBox(width: 250, child: Column(mainAxisSize: MainAxisSize.min, children: [
        QrImageView(data: vcard, version: QrVersions.auto, size: 210, backgroundColor: Colors.white),
        const SizedBox(height: 12),
        const Text('Scan to save this contact to your address book.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60, fontSize: 12)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    ));
  }

  Future<void> _addProduct() async {
    final user = waslSupabase.auth.currentUser;
    final pageId = _pageId;
    final title = _product.text.trim();
    if (user == null || pageId == null) {
      _message('احفظ صفحة نشاطك التجاري أولاً.', error: true);
      return;
    }
    if (title.isEmpty) {
      _message('أدخل اسم المنتج أو الخدمة.', error: true);
      return;
    }
    final priceText = _price.text.trim();
    final price = priceText.isEmpty ? null : num.tryParse(priceText);
    if (priceText.isNotEmpty && (price == null || price < 0)) {
      _message('أدخل سعراً صحيحاً أو اترك الحقل فارغاً.', error: true);
      return;
    }
    try {
      final inserted = await waslSupabase.from('products').insert({
        'page_id': pageId,
        'title': title,
        'description': _productDescription.text.trim(),
        if (price != null) 'price': price,
        if (_currencyCode.text.trim().isNotEmpty) 'currency_code': _currencyCode.text.trim().toUpperCase(),
        if (_productImageUrl != null) 'image_url': _productImageUrl,
      }).select('id,title,description,price,currency_code,is_available,image_url').single();
      if (!mounted) return;
      setState(() {
        _products = [..._products, inserted];
        _productImageUrl = null;
      });
      _product.clear();
      _productDescription.clear();
      _price.clear();
      _message('تمت إضافة المنتج وحفظه.');
    } on PostgrestException catch (error) {
      _message(error.message, error: true);
    } catch (error) {
      _message('تعذرت إضافة المنتج: $error', error: true);
    }
  }

  Future<void> _deleteProduct(String id) async {
    try {
      await waslSupabase.from('products').delete().eq('id', id);
      if (!mounted) return;
      setState(() => _products.removeWhere((item) => item['id'] == id));
      _message('تم حذف المنتج.');
    } catch (error) {
      _message('تعذر حذف المنتج: $error', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final rtl = const {'ar', 'fa', 'ur'}
        .contains(Localizations.localeOf(context).languageCode);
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
          title: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.hub_rounded, color: _lavender, size: 25),
              SizedBox(width: 9),
              Text('WASL', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
              SizedBox(width: 5),
              Text('GLOBAL', style: TextStyle(color: _lavender, fontSize: 11, letterSpacing: 1.5)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: t.settings,
              onPressed: () => setState(() => _index = 4),
              icon: const Icon(Icons.tune_rounded),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: _lavender))
            : SafeArea(child: IndexedStack(index: _index, children: pages)),
        bottomNavigationBar: NavigationBar(
          backgroundColor: _panel,
          indicatorColor: _purple.withValues(alpha: .28),
          selectedIndex: _index,
          onDestinationSelected: (value) => setState(() => _index = value),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.grid_view_rounded), selectedIcon: const Icon(Icons.grid_view), label: t.explore),
            NavigationDestination(icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: t.profile),
            NavigationDestination(icon: const Icon(Icons.business_outlined), selectedIcon: const Icon(Icons.business), label: t.business),
            NavigationDestination(icon: const Icon(Icons.storefront_outlined), selectedIcon: const Icon(Icons.storefront), label: t.store),
            NavigationDestination(icon: const Icon(Icons.settings_outlined), selectedIcon: const Icon(Icons.settings), label: t.settings),
          ],
        ),
      ),
    );
  }

  Widget _home(AppLocalizations t) {
    final user = waslSupabase.auth.currentUser;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              colors: [Color(0xFF49218B), Color(0xFF211334), Color(0xFF171122)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: _lavender.withValues(alpha: .32)),
            boxShadow: [
              BoxShadow(color: _purple.withValues(alpha: .15), blurRadius: 30, offset: const Offset(0, 12)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('THE WORLD, CONNECTED.', style: TextStyle(color: _lavender, fontWeight: FontWeight.w800, letterSpacing: 1.3, fontSize: 11)),
              const SizedBox(height: 18),
              Text(t.welcomeTitle, style: const TextStyle(fontSize: 29, height: 1.12, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Text(t.welcomeSubtitle, style: const TextStyle(color: Colors.white70, height: 1.55)),
              const SizedBox(height: 22),
              FilledButton.icon(
                onPressed: () => setState(() => _index = 1),
                icon: const Icon(Icons.auto_awesome_rounded),
                label: Text(t.getStarted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text('Your WASL workspace', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        Text(user?.email ?? '', style: const TextStyle(color: Colors.white54)),
        const SizedBox(height: 16),
        _feature(Icons.badge_outlined, t.profile, 'Build your personal digital identity.', () => setState(() => _index = 1)),
        _feature(Icons.store_mall_directory_outlined, t.business, 'Create a home for your brand and services.', () => setState(() => _index = 2)),
        _feature(Icons.shopping_bag_outlined, t.store, 'Manage your products and service catalog.', () => setState(() => _index = 3)),
        const SizedBox(height: 12),
        const Text('WASL GLOBAL  •  Connect • Create • Discover', textAlign: TextAlign.center, style: TextStyle(color: Colors.white38, fontSize: 11, letterSpacing: .5)),
      ],
    );
  }

  Widget _feature(IconData icon, String title, String subtitle, VoidCallback onTap) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        leading: CircleAvatar(
          backgroundColor: _purple.withValues(alpha: .2),
          child: Icon(icon, color: _lavender),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(subtitle, style: const TextStyle(color: Colors.white60)),
        trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: _lavender),
        onTap: onTap,
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text(subtitle, style: const TextStyle(color: Colors.white60, height: 1.4)),
        ],
      ),
    );
  }

  Widget _profile(AppLocalizations t) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.profile, 'Your identity, presented beautifully.'),
        Center(
          child: Column(children: [
            CircleAvatar(
              radius: 48,
              backgroundColor: const Color(0xFF34204D),
              backgroundImage: _avatarUrl == null ? null : NetworkImage(_avatarUrl!),
              child: _avatarUrl == null ? const Icon(Icons.person, size: 42, color: _lavender) : null,
            ),
            const SizedBox(height: 10),
            TextButton.icon(onPressed: _uploadAvatar, icon: const Icon(Icons.add_a_photo_outlined), label: const Text('Upload profile photo')),
          ]),
        ),
        const SizedBox(height: 12),
        _textField(_name, 'Display name', Icons.person_outline, maxLength: 80),
        const SizedBox(height: 13),
        _textField(_handle, 'Username (English letters, numbers, _)', Icons.alternate_email, maxLength: 30),
        const SizedBox(height: 13),
        _textField(_bio, 'About you', Icons.edit_note_rounded, maxLines: 4, maxLength: 500),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _saving ? null : _saveProfile,
          icon: const Icon(Icons.cloud_done_outlined),
          label: Text(_saving ? 'Saving...' : 'Save profile'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: _showProfileQr, icon: const Icon(Icons.qr_code_2), label: const Text('Show contact QR')),
        const SizedBox(height: 22),
        _identityPreview(),
      ],
    );
  }

  Widget _identityPreview() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(colors: [Color(0xFF281344), _panel]),
        border: Border.all(color: _lavender.withValues(alpha: .25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              CircleAvatar(radius: 25, backgroundColor: Color(0xFF4B2780), child: Icon(Icons.person_rounded, color: _lavender, size: 28)),
              Spacer(),
              Icon(Icons.verified_rounded, color: _lavender),
            ],
          ),
          const SizedBox(height: 16),
          Text(_name.text.isEmpty ? 'Your name' : _name.text, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          if (_handle.text.isNotEmpty) Text('@${_handle.text}', style: const TextStyle(color: _lavender)),
          const SizedBox(height: 8),
          Text(_bio.text.isEmpty ? 'Your story starts here.' : _bio.text, style: const TextStyle(color: Colors.white70, height: 1.45)),
        ],
      ),
    );
  }

  Widget _businessPage(AppLocalizations t) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.business, 'A premium presence for your business or brand.'),
        if (_logoUrl != null)
          Row(children: [CircleAvatar(radius: 30, backgroundImage: NetworkImage(_logoUrl!)), const SizedBox(width: 10), const Text('Business logo')]),
        if (_pageId != null)
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _uploadBusinessLogo, icon: const Icon(Icons.storefront_outlined), label: const Text('Upload business logo'))),
        if (_coverUrl != null)
          ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.network(_coverUrl!, height: 150, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
        if (_pageId != null)
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _uploadBusinessCover, icon: const Icon(Icons.image_outlined), label: const Text('Upload business cover'))),
        _textField(_business, 'Business or brand name', Icons.storefront_outlined, maxLength: 100),
        const SizedBox(height: 13),
        _textField(_description, 'Describe your business', Icons.subject_rounded, maxLines: 5, maxLength: 3000),
        const SizedBox(height: 12),
        _textField(_businessEmail, 'Business email (optional)', Icons.email_outlined, keyboardType: TextInputType.emailAddress),
        const SizedBox(height: 12),
        _textField(_businessPhone, 'Business phone (optional)', Icons.phone_outlined, keyboardType: TextInputType.phone),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _saving ? null : _saveBusiness,
          icon: const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving...' : 'Save business page'),
        ),
        if (_pageSlug != null) ...[
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _togglePublish,
            icon: Icon(_isPublished ? Icons.visibility_off_outlined : Icons.public_rounded),
            label: Text(_isPublished ? 'Unpublish business page' : 'Publish business page'),
          ),
          Text(_isPublished ? 'Status: Published in the database.' : 'Status: Draft', style: const TextStyle(color: Colors.white60, fontSize: 12)),
          if (_isPublished)
            OutlinedButton.icon(onPressed: _copyBusinessPageLink, icon: const Icon(Icons.copy_rounded), label: const Text('Copy public page link')),
          const SizedBox(height: 14),
          Card(child: ListTile(
            leading: const Icon(Icons.link_rounded, color: _lavender),
            title: const Text('Page identifier'),
            subtitle: Text(_pageSlug!),
          )),
          const Text('Your public page link is available after the GitHub Pages deployment succeeds.', style: TextStyle(color: Colors.white54, fontSize: 12)),
        ],
        const SizedBox(height: 24),
        const Text('Contact & social links', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        _textField(_linkLabel, 'Link label (e.g. Website, Instagram)', Icons.label_outline, maxLength: 60),
        const SizedBox(height: 10),
        _textField(_linkUrl, 'Full URL (https://...)', Icons.link_rounded, keyboardType: TextInputType.url),
        const SizedBox(height: 10),
        FilledButton.tonalIcon(onPressed: _addLink, icon: const Icon(Icons.add_link), label: const Text('Add contact link')),
        const SizedBox(height: 8),
        if (_links.isEmpty) const Text('No links added yet.', style: TextStyle(color: Colors.white54)) else
          for (final link in _links)
            Card(child: ListTile(
              leading: const Icon(Icons.link_rounded, color: _lavender),
              title: Text(link['label']?.toString() ?? ''),
              subtitle: Text(link['url']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _deleteLink(link['id'] as String)),
            )),
      ],
    );
  }

  Widget _store(AppLocalizations t) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.store, 'Your products and services, organized in one place.'),
        _textField(_product, 'Product or service name', Icons.inventory_2_outlined, maxLength: 120),
        const SizedBox(height: 10),
        _textField(_productDescription, 'Product description (optional)', Icons.subject_outlined, maxLines: 2, maxLength: 2000),
        const SizedBox(height: 12),
        _textField(_price, 'Price (optional)', Icons.payments_outlined, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
        const SizedBox(height: 10),
        _textField(_currencyCode, 'Currency code (e.g. USD)', Icons.currency_exchange, maxLength: 3),
        const SizedBox(height: 14),
        if (_productImageUrl != null)
          ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.network(_productImageUrl!, height: 110, fit: BoxFit.cover)),
        OutlinedButton.icon(onPressed: _uploadProductImage, icon: const Icon(Icons.add_photo_alternate_outlined), label: const Text('Add product photo (optional)')),
        FilledButton.icon(onPressed: _addProduct, icon: const Icon(Icons.add_rounded), label: const Text('Add product')),
        const SizedBox(height: 22),
        Text('Your catalog  •  ${_products.length}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        if (_pageId == null)
          const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('Create and save your business page before adding products.', style: TextStyle(color: Colors.white60))))
        else if (_products.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('Your catalog is empty. Add your first product above.', style: TextStyle(color: Colors.white60))))
        else
          for (final item in _products)
            Card(
              child: ListTile(
                leading: item['image_url'] == null
                    ? const CircleAvatar(backgroundColor: Color(0xFF34204D), child: Icon(Icons.inventory_2_outlined, color: _lavender))
                    : CircleAvatar(backgroundImage: NetworkImage(item['image_url'] as String)),
                title: Text(item['title']?.toString() ?? ''),
                subtitle: Text(item['price'] == null ? 'Price not set' : '${item['price']} ${item['currency_code'] ?? ''}'),
                trailing: IconButton(
                  tooltip: 'Delete product',
                  icon: const Icon(Icons.delete_outline, color: Colors.white60),
                  onPressed: () => _deleteProduct(item['id'] as String),
                ),
              ),
            ),
      ],
    );
  }

  Widget _settings(AppLocalizations t) {
    const languages = [
      ('العربية', 'ar'), ('English', 'en'), ('Français', 'fr'),
      ('Español', 'es'), ('Deutsch', 'de'), ('Português', 'pt'),
      ('Italiano', 'it'), ('Türkçe', 'tr'), ('Русский', 'ru'),
      ('中文', 'zh'), ('日本語', 'ja'), ('한국어', 'ko'),
      ('हिन्दी', 'hi'), ('Bahasa Indonesia', 'id'), ('اردو', 'ur'),
      ('فارسی', 'fa'), ('Nederlands', 'nl'), ('বাংলা', 'bn'),
    ];
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _sectionTitle(t.settings, 'Make WASL feel at home in your language.'),
        Card(
          child: Column(
            children: [
              for (final item in languages)
                RadioListTile<String>(
                  value: item.$2,
                  groupValue: Localizations.localeOf(context).languageCode,
                  title: Text(item.$1),
                  activeColor: _lavender,
                  onChanged: (value) {
                    if (value != null) widget.onLocaleChanged(Locale(value));
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Card(
          child: ListTile(
            leading: const Icon(Icons.logout_rounded, color: Colors.redAccent),
            title: const Text('Sign out'),
            onTap: () async {
              await waslSupabase.auth.signOut();
            },
          ),
        ),
        const SizedBox(height: 14),
        const Text('18 interface languages are currently included. Additional languages and full translation coverage require reviewed translation resources.', style: TextStyle(color: Colors.white54, fontSize: 12, height: 1.5)),
      ],
    );
  }

  Widget _textField(
    TextEditingController controller,
    String label,
    IconData icon, {
    int maxLines = 1,
    int? maxLength,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: _lavender),
      ),
    );
  }
}


class PublicBusinessPage extends StatefulWidget {
  const PublicBusinessPage({required this.slug, super.key});
  final String slug;

  @override
  State<PublicBusinessPage> createState() => _PublicBusinessPageState();
}

class _PublicBusinessPageState extends State<PublicBusinessPage> {
  late Future<Map<String, dynamic>?> _pageFuture;

  @override
  void initState() {
    super.initState();
    _pageFuture = _loadPage();
  }

  Future<Map<String, dynamic>?> _loadPage() async {
    final page = await waslSupabase
        .from('business_pages')
        .select('id,title,description,logo_url,cover_url,contact_email,contact_phone')
        .eq('slug', widget.slug)
        .eq('is_published', true)
        .maybeSingle();
    if (page == null) return null;
    final products = await waslSupabase
        .from('products')
        .select('id,title,description,price,currency_code,image_url')
        .eq('page_id', page['id'])
        .eq('is_available', true)
        .order('sort_order');
    final links = await waslSupabase
        .from('page_links')
        .select('id,label,url,icon_key')
        .eq('page_id', page['id'])
        .order('sort_order');
    return {
      'page': page,
      'products': List<Map<String, dynamic>>.from(products),
      'links': List<Map<String, dynamic>>.from(links),
    };
  }

  Future<void> _openExternal(String value) async {
    final uri = Uri.tryParse(value);
    if (uri == null || !['http', 'https', 'mailto', 'tel'].contains(uri.scheme)) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('WASL GLOBAL', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5)),
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _pageFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: _lavender));
          }
          if (snapshot.hasError) {
            return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('This page could not be loaded. Please try again later.\\n${snapshot.error}', textAlign: TextAlign.center),
            ));
          }
          final data = snapshot.data;
          if (data == null) {
            return const Center(child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('This business page is unavailable or has not been published.', textAlign: TextAlign.center),
            ));
          }
          final page = data['page'] as Map<String, dynamic>;
          final products = data['products'] as List<Map<String, dynamic>>;
          final links = data['links'] as List<Map<String, dynamic>>;
          final cover = page['cover_url'] as String?;
          final logo = page['logo_url'] as String?;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
                children: [
                  if (cover != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Image.network(cover, height: 220, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                    ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: _panel,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: _lavender.withValues(alpha: .2)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (logo != null)
                          CircleAvatar(radius: 34, backgroundImage: NetworkImage(logo)),
                        Text(page['title']?.toString() ?? 'Business',
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 8),
                        Text(page['description']?.toString() ?? '',
                          style: const TextStyle(color: Colors.white70, height: 1.5)),
                      if ((page['contact_email'] ?? '').toString().isNotEmpty)
                        TextButton.icon(onPressed: () => _openExternal('mailto:${page['contact_email']}'), icon: const Icon(Icons.email_outlined), label: Text(page['contact_email'].toString())),
                      if ((page['contact_phone'] ?? '').toString().isNotEmpty)
                        TextButton.icon(onPressed: () => _openExternal('tel:${page['contact_phone']}'), icon: const Icon(Icons.phone_outlined), label: Text(page['contact_phone'].toString())),
                        const SizedBox(height: 10),
                        const Text('WASL GLOBAL • Connect • Create • Discover',
                          style: TextStyle(color: _lavender, fontSize: 11, letterSpacing: .6)),
                      ],
                    ),
                  ),
                  if (links.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text('Connect with us', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    for (final link in links)
                      Card(child: ListTile(
                        leading: const Icon(Icons.open_in_new_rounded, color: _lavender),
                        title: Text(link['label']?.toString() ?? ''),
                        subtitle: Text(link['url']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => _openExternal(link['url']?.toString() ?? ''),
                      )),
                  ],
                  if (products.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text('Products & services', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    for (final product in products)
                      Card(
                        child: ListTile(
                          leading: product['image_url'] == null
                              ? const CircleAvatar(backgroundColor: Color(0xFF34204D), child: Icon(Icons.inventory_2_outlined, color: _lavender))
                              : CircleAvatar(backgroundImage: NetworkImage(product['image_url'] as String)),
                          title: Text(product['title']?.toString() ?? ''),
                          subtitle: Text(product['description']?.toString() ?? ''),
                          trailing: product['price'] == null
                              ? null
                              : Text('${product['price']} ${product['currency_code'] ?? ''}', style: const TextStyle(color: _lavender, fontWeight: FontWeight.bold)),
                        ),
                      ),
                  ],
                  const SizedBox(height: 24),
                  const Text('Published with WASL GLOBAL', textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white38, fontSize: 12)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
