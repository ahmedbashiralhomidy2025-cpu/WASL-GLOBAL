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
- Complete translation coverage and reviewed translations beyond the 18 current locales.
- Analytics with abuse protection, orders/checkout, payment verification, subscriptions, platform commissions, and creator/business payouts.
- Public profile pages for individual personal accounts, not only business pages.
- Legally reviewed privacy policy and terms, account data export, moderation/reporting, operational monitoring, backups, and incident response.
- Secure account deletion is implemented server-side but still requires an end-to-end test with a disposable account.
- Two-account RLS testing, Android device testing, accessibility/performance checks, and signed release validation.

No payment provider or payout availability is assumed for Yemen or any other country. Do not collect money until merchant onboarding, settlements, refunds, and legal requirements are verified.

## Security
- The Flutter client contains only the Supabase project URL and publishable key.
- Never commit service-role keys, secret keys, database passwords, payment secrets, or signing credentials.
- Public business pages expose only rows deliberately marked published by their owner.
- Personal profiles are private by default; avatar objects are stored in a private bucket and are readable only by the owner or visitors to explicitly public profiles.
- Storage uploads use the authenticated user's ID as the first folder segment.

## Technology
Flutter / Dart • Supabase Auth • PostgreSQL • Supabase Storage • GitHub • CircleCI • GitHub Pages
