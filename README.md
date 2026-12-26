# WASL GLOBAL

**The Future of Digital Connections. One World, Infinite Possibilities.**

WASL GLOBAL is an Android-first Flutter platform for digital identities, professional profiles, business pages, mini product catalogs, and public browser pages.

## Implemented foundation
- Premium dark, royal-purple, and lavender interface direction.
- Email/password sign-up, sign-in, sign-out, and Supabase session restoration.
- Profile persistence, unique public handles, profile photo upload, vCard contact QR, and opt-in public profile pages at `/#/u/<handle>`.
- Private-by-default profile visibility enforced by Supabase RLS; owners can explicitly enable public visibility.
- Business page creation/editing, cover and logo uploads, publish/unpublish controls.
- Product catalog with optional image uploads and persistent add/delete.
- Business contact/social links with persistent add/delete.
- Public business-page Flutter web route at `/#/p/<slug>`, showing published business details, products, and contact links.
- Product editing and show/hide availability controls for the public catalog.
- 18 interface locales with RTL support for Arabic, Persian, and Urdu.
- Supabase RLS and owner-scoped Storage policies on the dedicated WASL project.
- User-scoped reporting and blocking for public business pages.
- Deployed moderator queue with server-side role checks, audited decisions, and actions to disable reported profiles, business pages, products, or links.
- Read-only wallet and transaction history screen backed by owner-scoped RLS.
- Server-only idempotent sale/commission posting function; it remains disabled until a payment provider and commercial settings are approved.
- CircleCI Android APK + web build artifacts.
- GitHub Pages deployment workflow for the public web experience.

## Backend
The dedicated Supabase project is provisioned and the core schema has been applied. See [BACKEND_SETUP.md](BACKEND_SETUP.md) for exact setup, security notes, and remaining release gates.

## Build
CircleCI workflow: `.circleci/config.yml`
- Runs `flutter analyze`
- Runs `flutter test`
- Builds `app-release.apk`
- Builds the web app with the GitHub Pages base path

Download APK and web artifacts from a successful CircleCI job. GitHub Pages deployment is configured in `.github/workflows/deploy-web.yml`; enable **Settings → Pages → Build and deployment → GitHub Actions** if GitHub Pages is not already enabled.

## Not yet production-complete
The project is still a release candidate, not a verified global production service. The following require further implementation, provider decisions, or real-device testing:
- Password recovery deep-link completion, email confirmation UX, Google/Apple sign-in.
- Complete translation coverage and native-speaker review across all app screens. The 18 locale resources exist; the authentication screen now has localized copy, but much of the business/profile UI still needs translation and quality review.
- Live payment checkout, provider-signed webhooks, refunds, subscription lifecycle, settlement reconciliation, and real creator/business payouts. The server ledger is implemented but disabled; no real money is collected or paid out.
- Public profile pages for individual personal accounts, not only business pages.
- Legal review and completion of `docs/PRIVACY_POLICY_DRAFT.md` and `docs/TERMS_OF_SERVICE_DRAFT.md` before public use.
- Staffed moderation operations, appeals, evidence handling, moderator training, account data export, operational monitoring, backups, and incident response. The dashboard and server-side authorization are implemented; no human moderation team is staffed yet.
- Secure account deletion is implemented server-side but still requires an end-to-end test with a disposable account.
- Two-account RLS testing, Android device testing, accessibility/performance checks, and signed release validation.

Payment research has identified Tamqin Online as a Yemen-oriented gateway that advertises API integration and local withdrawals, and MASAR Pay as a local payment gateway. Neither is connected to WASL. Tamqin's public agreement restricts collecting for third parties without special approval, so WASL must obtain written marketplace/platform approval before enabling seller payments. Do not collect money until merchant onboarding, API credentials, settlements, refunds, fees, and legal requirements are verified.

## Security
- The Flutter client contains only the Supabase project URL and publishable key.
- Never commit service-role keys, secret keys, database passwords, payment secrets, or signing credentials.
- Public business pages expose only rows deliberately marked published by their owner.
- Personal profiles are private by default; avatar objects are stored in a private bucket and are readable only by the owner or visitors to explicitly public profiles.
- Storage uploads use the authenticated user's ID as the first folder segment.

## Technology
Flutter / Dart • Supabase Auth • PostgreSQL • Supabase Storage • GitHub • CircleCI • GitHub Pages
