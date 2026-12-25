# WASL GLOBAL

**The Future of Digital Connections. One World, Infinite Possibilities.**

WASL GLOBAL is a multilingual platform foundation for digital business cards, professional profiles, public business pages, mini-stores, QR sharing, and business analytics.

## Product direction
- Digital identity and shareable public profile pages
- Business pages and lightweight product catalogs
- QR-based sharing and contact actions
- Multilingual UI with RTL/LTR support
- Free, Pro, and Business subscription tiers (billing integration is not enabled by default)
- Analytics for page views and link interactions
- Android-first delivery, with iOS planned

## Technology
- Flutter / Dart
- Supabase Auth, PostgreSQL, Storage, and Row Level Security
- CircleCI for automated checks and Android APK builds

## Important
This repository is the project source, not a claim that every planned feature is production-ready. Payment collection, payouts, automatic content translation, and public web hosting require separately configured providers and security review. Never commit Supabase service-role keys, signing keys, passwords, or private credentials.

## Getting started
1. Install the Flutter stable SDK.
2. Run `flutter pub get`.
3. Copy `.env.example` to your local configuration if you add environment-based settings.
4. Configure Supabase URL and anon key using a secure build-time configuration.
5. Run `flutter run`.

## Build
`flutter build apk --release`

## License
All rights reserved until a license is selected by the project owner.
