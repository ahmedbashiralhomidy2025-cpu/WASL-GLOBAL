# WASL GLOBAL

**The Future of Digital Connections. One World, Infinite Possibilities.**

WASL GLOBAL is an Android-first Flutter project foundation for multilingual digital identities, professional profiles, business pages, mini product catalogs, and QR-ready sharing experiences.

## Included in this repository
- Flutter application shell with a premium dark/purple visual direction
- Profile, business-page, and product-catalog screens with initial Supabase persistence
- In-app language selector and localization resources for 18 languages
- RTL/LTR direction handling for Arabic, Persian, and Urdu
- Applied Supabase schema for profiles, business pages, products, links, media buckets, and server-managed subscriptions with RLS
- Email/password sign-up, sign-in, password reset, and session restoration wired to the dedicated WASL project
- CircleCI workflow for localization generation, static analysis, tests, and Android APK build

## Important current limitations
This is an early functional foundation, **not yet a production-complete global service**. Authentication and initial profile/business/product persistence are wired to the dedicated WASL Supabase project. Image upload UI, public browser pages, real QR sharing, payment processing, subscriptions, commissions, analytics, and production moderation still require implementation and verification. No payment provider or payout availability is assumed for any country.

The 18 included interface languages are a starting set, not a claim of complete coverage of every language. Additional ARB files can be added. Automatic translation of user-generated content requires a separately selected translation provider.

## Technology
- Flutter / Dart
- Flutter localization (ARB)
- Supabase Auth, PostgreSQL, Storage, and Row Level Security (core schema applied; remaining services in progress)
- CircleCI for automated validation and Android APK builds

## Backend setup

See [BACKEND_SETUP.md](BACKEND_SETUP.md) for the dedicated Supabase project checklist, secure configuration, and production release gates. The schema must only be applied to a separate WASL project, never to VYNZA.

## Build with CircleCI
1. Enable the CircleCI GitHub app for this repository.
2. In CircleCI, follow the project and trigger a pipeline on the `main` branch.
3. Review the Analyze and Test steps.
4. Download `wasl-global-release.apk` from the successful job artifacts.

The pipeline generates the Android platform scaffold, so Android platform files do not need to be committed initially.

## Local development
Install the Flutter stable SDK, then run:

```bash
flutter create --platforms=android --org com.wasl.global --project-name wasl_global .
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
flutter run
```

## Security
- Never commit Supabase service-role keys, secret keys, passwords, keystores, or signing credentials.
- Only a publishable/anon key may be placed in a public client, with RLS enabled and verified.
- Use a separate Supabase project for WASL; do not reuse VYNZA production data.

## License
All rights reserved until the project owner selects a license.
