# WASL GLOBAL — Backend setup and release gates

## 1. Dedicated backend status

The dedicated WASL Supabase project is provisioned and active:
- Project ref: `lsxhaqzsrfjkxlkspaic`
- Region: `eu-west-1`
- Client configuration uses the project URL and publishable key only.
- The VYNZA backend is separate and must never be used for WASL.

The core schema and the `add_opt_in_public_profiles` migration are applied to this project. Core application tables have RLS enabled: `profiles`, `business_pages`, `products`, `page_links`, and `subscriptions` (server-managed). Trust and safety tables include `content_reports`, `user_blocks`, and `moderation_actions`. Financial tables include `wallet_accounts`, `wallet_transactions`, `commission_records`, and `commerce_settings`.

Three public image buckets are configured:
- `wasl-avatars` (private bucket, 5 MB maximum; owner/public-profile RLS controls reads and the app uses short-lived signed URLs)
- `wasl-business` (10 MB maximum)
- `wasl-products` (10 MB maximum)

Business and product images are public for published catalogs. Avatar storage is private: only the owner or a profile explicitly marked public can read its avatar through RLS. The app stores the avatar object path and resolves a short-lived signed URL. Upload, update, and delete policies require an authenticated user's ID to be the first folder segment.

## 2. Implemented client flows

- Email/password registration and sign-in.
- Supabase session restoration and sign-out.
- Profile persistence, avatar upload, and opt-in public profiles (`is_public`); private profiles and their avatar objects are visible only to their owner under RLS.
- Public personal profile browser route at `/#/u/<handle>` for profiles explicitly made public.
- Business page create/update, cover/logo upload, publish/unpublish.
- Product create/delete and optional product image upload.
- Business contact/social link create/delete.
- Public business-page browser view for published pages.
- vCard QR for sharing a contact.
- 18 locale resource files; authentication labels are localized for all 18 languages, while other app screens still need complete translation and fluent review.
- Moderator dashboard (`lib/moderation_admin.dart`) and read-only wallet screen (`lib/wallet_page.dart`).

## 3. Authentication dashboard settings still required

In Supabase → Authentication:
1. Decide and test email confirmation requirements.
2. Configure the Site URL and allowed redirect URLs for the deployed web app.
3. Configure password recovery redirect/deep-link handling before advertising password reset as a complete flow.
4. Add CAPTCHA/abuse protection if enabled for public registration.
5. Test account creation, confirmation, login, logout, and session restoration with two separate accounts.

Google and Apple OAuth are not yet implemented.

## 4. Public web deployment

A GitHub Actions workflow is included at `.github/workflows/deploy-web.yml`.
1. Open repository Settings → Pages.
2. Set Build and deployment source to **GitHub Actions**.
3. Ensure Actions are enabled for the repository.
4. Wait for the workflow named **Deploy WASL public web pages** to complete successfully.

The intended public business URL is:
`https://ahmedbashiralhomidy2025-cpu.github.io/WASL-GLOBAL/#/p/<slug>`

The URL is not live until GitHub Pages deployment succeeds. CircleCI also builds the web app as an artifact.

## 5. Client credentials and security

The Flutter app may contain only the project URL and publishable key. Never place a service-role key, secret key, database password, payment secret, or signing keystore password in Flutter, GitHub, CircleCI logs, or an APK.

The subscriptions, wallet, transaction, commission, and moderation audit records are server-managed. Clients can read only their own wallet and transaction rows; client writes are revoked. The `record_verified_sale` database function is executable only by `service_role`, calculates the configured commission (the stored draft rate is 5%), records seller net proceeds as pending, and is idempotent by order reference. `settle_verified_sale` moves pending seller proceeds to available only after a trusted settlement confirmation. `commerce_settings.enabled` is false by default, so posting sales is disabled until a provider and commission settings are approved. See [PAYMENTS_PROVIDER_REVIEW.md](docs/PAYMENTS_PROVIDER_REVIEW.md) for current provider findings and approval requirements. Never let a client set its own paid plan, balance, commission, or payment-success status. Provider webhooks must be verified on a trusted server before calling this function.

The public page query is constrained to business pages with `is_published = true`; draft pages remain owner-only under RLS. Products and links are readable publicly only when their parent business page is published.

## 6. Remaining production gates

- [ ] Complete password recovery deep links and account email-confirmation UX.
- [ ] Implement and verify Google/Apple OAuth if required.
- [ ] Add complete personal public profile pages and QR codes containing real public URLs.
- [ ] Add analytics with server-side abuse/rate limiting and privacy controls.
- [ ] Add product editing, stock/availability UI, orders, checkout, and verified payment processing.
- [ ] Select a payment provider that confirms merchant onboarding, settlement, refunds, and payouts for each target country. Do not assume Yemen is supported.
- [ ] Add subscription lifecycle, commissions, invoices, refunds, and payout reconciliation on trusted server code.
- [ ] Add privacy policy, terms, account deletion/export, moderation/reporting, backups, monitoring, and incident response.
- [ ] Expand language coverage and have translations reviewed by fluent speakers.
- [ ] Test RLS using anon, user A, and user B; verify user A cannot access user B's private records or storage paths.
- [ ] Run CircleCI analysis, unit/widget tests, APK build, and web build successfully.
- [ ] Install and test on physical Android devices; verify uploads, public links, QR scans, RTL, poor networks, and session restoration.
- [ ] Configure and test Android app signing before distributing a production APK.

## 7. Account deletion

The `delete-account` Edge Function is deployed with gateway JWT verification disabled because the function validates the caller's bearer token itself using Supabase Auth `getUser`. It uses a server-only secret key, removes owned Storage objects first, then calls the Auth admin delete operation. The Flutter UI requires the user to re-enter their password and type `DELETE`. Never expose the function's secret key in the client. Test the complete flow with a disposable account before production.

## 8. Payments and Yemen

No payment provider is connected yet. Current provider research:
- [Tamqin Online](https://tamqin.online/en/yemen-payment-gateway) advertises API integration, sandbox/live environments, international card acceptance and local withdrawals in Yemen. Its public pricing states a one-time $39 standalone-gateway activation fee after approval. Its [payment services agreement](https://tamqin.online/payment-services-agreement) requires approval for collecting on behalf of third parties / marketplace arrangements; WASL must obtain written approval for the exact business model before implementing seller split payments. The agreement also requires server-side payment creation, signed webhook verification, idempotency, and refund/chargeback handling.
- [MASAR Pay](https://msarpay.com/) advertises a Yemen payment gateway and business integration options, but its public pages do not provide enough API, payout, settlement, and marketplace documentation to build a verified connector.
- Stripe and PayPal are not suitable assumptions for a Yemen-registered merchant. Do not build around them without a written eligibility confirmation.

The user must complete merchant onboarding and obtain sandbox credentials, API documentation, webhook signing details, fee schedule, supported currencies, payout rails, refund rules, and written approval for a multi-vendor platform. Do not add provider secrets to Flutter, GitHub, or public files. Until these steps are complete, paid checkout, real commission settlement, and withdrawals remain disabled.

## 9. Moderator setup

The `moderation-admin` Edge Function is deployed with JWT verification enabled. It validates the user through Supabase Auth and requires trusted `app_metadata.role` to be `admin` or `moderator`. It reads up to 100 open reports and resolves decisions through a database function that records an audit event and can disable the reported content. The service-role key remains server-side. Follow [MODERATION_SETUP.md](docs/MODERATION_SETUP.md) to assign the first trusted administrator. Sign out and back in after changing app metadata. The dashboard is a tool only; staff coverage, response-time commitments, appeals and operational training are still required.

## 10. Current release assessment

The repository now includes the functional foundation and the features listed above, but it is **not yet a verified production-ready global service**. A passing CI build, two-account security tests, physical-device tests, public website deployment, legal documents, operational controls, and payment-provider validation are mandatory before public launch.
