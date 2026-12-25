import 'package:supabase_flutter/supabase_flutter.dart';

/// Public client configuration only. Never place service-role or secret keys here.
const waslSupabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://lsxhaqzsrfjkxlkspaic.supabase.co',
);
const waslSupabasePublishableKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
  defaultValue: 'sb_publishable_8IO8cE7B3K9oh_QHGQ2SsA_-_Bor4tb',
);

Future<void> initializeWaslBackend() async {
  await Supabase.initialize(
    url: waslSupabaseUrl,
    publishableKey: waslSupabasePublishableKey,
  );
}

SupabaseClient get waslSupabase => Supabase.instance.client;
