import 'package:flutter/material.dart';
import 'backend_config.dart';

class WalletPage extends StatefulWidget {
  const WalletPage({super.key});
  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  late Future<Map<String, dynamic>> _wallet;
  @override
  void initState() { super.initState(); _wallet = _load(); }

  Future<Map<String, dynamic>> _load() async {
    final user = waslSupabase.auth.currentUser;
    if (user == null) throw Exception('Sign in to view your wallet.');
    final account = await waslSupabase.from('wallet_accounts')
      .select('currency_code,available_balance,pending_balance')
      .eq('user_id', user.id).maybeSingle();
    final rows = await waslSupabase.from('wallet_transactions')
      .select('id,transaction_type,amount,currency_code,status,created_at,reference')
      .eq('user_id', user.id).order('created_at', ascending: false).limit(50);
    return {'account': account, 'transactions': List<Map<String, dynamic>>.from(rows)};
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('WASL Wallet'), actions: [
      IconButton(onPressed: () => setState(() => _wallet = _load()), icon: const Icon(Icons.refresh_rounded)),
    ]),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _wallet,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(snapshot.error.toString(), textAlign: TextAlign.center)));
        final data = snapshot.data!;
        final account = data['account'] as Map<String, dynamic>?;
        final transactions = data['transactions'] as List<Map<String, dynamic>>;
        final currency = account?['currency_code']?.toString() ?? 'USD';
        return ListView(padding: const EdgeInsets.all(18), children: [
          Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF49218B), Color(0xFF171122)]),
            borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFB69AFF).withValues(alpha: .3)),
          ), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('AVAILABLE BALANCE', style: TextStyle(color: Color(0xFFB69AFF), letterSpacing: 1.2, fontSize: 11)),
            const SizedBox(height: 8),
            Text(account == null ? '0.00 $currency' : '${account['available_balance']} $currency', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900)),
            const SizedBox(height: 16),
            Text('Pending: ${account?['pending_balance'] ?? '0.00'} $currency', style: const TextStyle(color: Colors.white70)),
          ])),
          const SizedBox(height: 14),
          const Card(child: Padding(padding: EdgeInsets.all(14), child: Text(
            'Withdrawals are not enabled yet. A verified payment provider and approved payout account must be connected before any balance can be withdrawn. This page displays only server-recorded transactions.',
            style: TextStyle(color: Colors.white70, height: 1.45),
          ))),
          const SizedBox(height: 18),
          const Text('Transaction history', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (transactions.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('No recorded sales or wallet transactions yet.'))),
          for (final tx in transactions) Card(child: ListTile(
            leading: const Icon(Icons.receipt_long_outlined, color: Color(0xFFB69AFF)),
            title: Text('${tx['transaction_type']} • ${tx['amount']} ${tx['currency_code']}'),
            subtitle: Text('${tx['status']} • ${tx['created_at']}'),
          )),
        ]);
      },
    ),
  );
}