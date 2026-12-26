# WASL moderator access setup

The moderation dashboard and Edge Function are deployed. Access is denied by default.

## Assign the first administrator

1. Open the WASL Supabase project dashboard.
2. Open **SQL Editor**.
3. Replace the email placeholder below with the exact email used by the trusted WASL administrator account.
4. Run the statement once, then sign out of WASL and sign in again so the refreshed access token contains the new app metadata.

```sql
update auth.users
set raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb)
  || jsonb_build_object('role', 'admin')
where lower(email) = lower('YOUR_ADMIN_LOGIN_EMAIL');
```

To grant a moderator instead, replace `admin` with `moderator`.

Verify exactly one intended account was updated before proceeding. Never put this role in user-editable `user_metadata`. Only trusted administrators should be able to edit `raw_app_meta_data`.

## What the dashboard can do

- View up to 100 pending or in-review reports.
- Move a report into review.
- Dismiss a report.
- Disable reported content: public profile visibility, business-page publishing, product availability, or a page link.
- Write a moderation audit record with the moderator ID, action, target and note.

The queue is accessed through the `moderation-admin` Edge Function. It verifies the signed-in user and checks `app_metadata.role` server-side. The service-role key is never sent to the app. The database decision function is executable only by `service_role`.

## Operational requirements before public launch

This is a moderation tool, not a staffed trust-and-safety operation. Assign real moderators, define response times and appeals, train them on evidence handling, and test each action using disposable accounts and content. Do not promise 24/7 review unless staffing exists.
