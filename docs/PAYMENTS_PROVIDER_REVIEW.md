# WASL payment provider review — 26 December 2026

## Decision

Do not enable live checkout, seller balances, commissions, or withdrawals yet. No provider has been contracted, approved for WASL's exact marketplace model, or connected to the app.

## Candidates

### Tamqin Online — Yemen-oriented checkout candidate

Public materials advertise:
- International card / wallet acceptance from a merchant account in Yemen.
- REST API, sandbox and live environments, and webhooks.
- Local withdrawal options in Yemen, subject to account eligibility and settlement terms.
- A one-time USD 39 setup fee for the standalone gateway after approval; sandbox is advertised as available before activation.

Critical restriction: Tamqin's payment services agreement says merchants may not collect for third parties or operate a sub-gateway / marketplace without a separate agreement and prior approval. WASL is a platform with third-party business pages and may charge seller commissions, so obtain written approval for this exact marketplace flow before integration. Ask whether Tamqin supports sub-merchants, split settlement, seller KYC, refunds, chargebacks, and payouts to each seller.

Links:
- https://tamqin.online/en/yemen-payment-gateway
- https://tamqin.online/payment-services-agreement

### MASAR Pay — local Yemen candidate

Its public website describes a Yemen payment gateway, business integration options, transaction reporting, and bulk payments. Public pages do not expose enough developer documentation to verify REST endpoints, webhook signatures, sandbox credentials, settlement currencies, merchant eligibility, or seller-level marketplace payouts.

Ask its business/developer team for written API documentation, sandbox access, fees, settlement and payout coverage, refunds, chargebacks, and marketplace approval.

Link: https://msarpay.com/

### Payoneer — possible payout rail, not consumer checkout by default

Payoneer advertises business payouts to payees across 190+ countries and territories. Its Payment Request product explicitly says it is for business clients and is not intended as an online-store payment gateway for consumers. Any Payoneer Mass Payouts / Checkout arrangement for WASL requires account eligibility, onboarding, and a provider agreement; Yemen and each seller country must be confirmed directly.

Links:
- https://www.payoneer.com/mass-payouts/
- https://www.payoneer.com/payment-request/

### Stripe and PayPal

Do not assume either can onboard a company registered in Yemen. Confirm any proposed foreign-company structure is real, legally registered, tax-compliant, and supported by the provider. Never use borrowed or fabricated addresses, identities, or accounts.

## Exact questions to send to a provider

1. Will you onboard a Yemen-registered company operating WASL GLOBAL?
2. Do you approve a multi-vendor platform that collects from consumers and calculates a platform commission?
3. Can each seller be onboarded and KYC-verified as a sub-merchant?
4. Can you split settlements or pay sellers directly? Which seller countries and currencies are supported?
5. Can you provide sandbox credentials, API docs, webhook signing specification, idempotency rules, and test cards?
6. What are setup fees, transaction fees, FX fees, reserves, minimum payout, settlement delay, refund fees, and chargeback fees?
7. How are refunds, disputes, negative balances, and failed payouts handled?
8. Can funds be paid out to verified bank accounts or local wallets in Yemen and in each target country?

## Integration gate

Only after written approval and sandbox credentials are received:
- Store secrets only in Supabase Edge Function secrets, never in Flutter, GitHub, or this repository.
- Create payment sessions server-side.
- Verify provider webhook signatures and query payment status server-side.
- Call the service-role-only `record_verified_sale` function once per successful payment.
- Call `settle_verified_sale` only after the provider confirms settlement.
- Implement refunds, chargebacks, reconciliation, and payout callbacks before live launch.

Current status: the server ledger is deployed but `commerce_settings.enabled = false`. No live payment is collected and no payout is sent.
