# WASL GLOBAL — Backend setup and release gates

This document is the deployment checklist for a dedicated WASL backend. The repository currently contains the Flutter UI foundation and database schema; it is not yet connected to a live backend.

## 1. Create a separate Supabase project

1. Sign in to Supabase and create a project named `WASL-GLOBAL`.
2. Select the Free plan only if it is available and its current quotas meet your needs. Free projects have limits and may pause or restrict service; do not assume unlimited uptime or storage.
3. Do not reuse the existing VYNZA project or its credentials, database, storage, or users.
4. Save the database password privately. Never commit it to GitHub or place it in the mobile app.

## 2. Apply the database schema

1. Open the new WASL project → SQL Editor.
2. Open `supabase/schema.sql` in this repository.
3. Review it, then run it once in the dedicated WASL project.
4. Confirm that the tables `profiles`, `business_pages`, `products`, `page_links`, and `subscriptions` exist.
5. Confirm that Row Level Security is enabled on every table.
6. Confirm that the three public image buckets were created: `wasl-avatars`, `wasl-business`, and `wasl-products`.

The schema intentionally has no client policies for `subscriptions`. Payment state must only be written by trusted server-side code after provider-side verification. Never accept a payment-success flag or amount from the app as proof of payment.

## 3. Authentication configuration

Before enabling public registration:
- Configure email confirmation and password recovery.
- Set the correct Site URL and redirect URLs for the eventual WASL web domain and Android deep link.
- Add abuse protection / CAPTCHA where supported.
- Test registration, email confirmation, sign-in, sign-out, password reset, and session restoration with two separate test accounts.

Phone/SMS authentication may incur provider costs and is not assumed to be free.

## 4. Client credentials

The Flutter app may use only the project URL and the publishable key (or legacy anon key). These are public client credentials and are safe to ship only when RLS is enabled and tested.

Never put any of the following in Flutter, GitHub, CircleCI build logs, or an APK:
- Supabase service-role key or secret key
- Database password
- Payment provider secret
- Signing keystore password/private key

The Flutter client now initializes this WASL project using its URL and publishable key, and includes email/password sign-up, sign-in, password reset, session restoration, profile persistence, business-page creation, and product creation. The publishable key is public client configuration; never substitute a service-role or secret key.

## 5. Release gates

A release is not production-ready until all of these pass:

- [ ] Supabase project is dedicated to WASL and active.
- [ ] Schema applied and RLS policies verified with anon, user A, and user B.
- [ ] User A cannot read or change user B's drafts, products, or uploaded files.
- [ ] Public pages expose only intentionally public fields.
- [ ] Account creation, confirmation, sign-in, sign-out, password reset, and session restore work.
- [ ] Profile, page, product, and link data persists after reinstall/sign-in.
- [ ] Public page URLs open in a browser without requiring the app.
- [ ] QR codes encode real public URLs and scan correctly.
- [ ] Image upload validates file type/size and uses per-user paths.
- [ ] Analytics are privacy-conscious and protected against abuse.
- [ ] Subscription status is server-verified; payment provider and payout availability are checked country by country.
- [ ] Privacy policy, terms, deletion/export workflow, moderation/reporting, backups, and incident handling are ready.
- [ ] CircleCI analysis, tests, release build, and install/run tests pass on a physical Android device.

## 6. Payments and Yemen

Do not enable paid subscriptions, commissions, or withdrawals until a payment provider confirms merchant onboarding, supported country, settlement currency, identity requirements, fees, refunds, and payout availability for each target country. Do not assume a provider supports Yemen.

## Current status

The Flutter UI and localization foundation are in GitHub. This schema is a backend foundation, not proof that a Supabase project has been provisioned or that the SQL has been applied. Public web pages, production authentication integration, data repositories, billing, analytics, and release testing remain required before calling WASL production-ready.
