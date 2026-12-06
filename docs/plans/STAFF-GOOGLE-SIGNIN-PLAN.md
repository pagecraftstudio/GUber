# Staff Google sign-in: design (no code yet)

Status: proposal, waiting for approval. Nothing in this document is implemented.

## Where we are

- Google sign-in exists for **customers only** (P6b). `/auth/confirm` refuses a Google code unless the sign-in started from the customer page, and after the code exchange it checks the role in the database. A staff, driver or platform-admin account that got a Google identity attached is unlinked and signed out (`rejectNonCustomer`).
- Migration 0059 makes `accept_invite` refuse any caller whose auth account has an identity other than `email`, so nobody becomes staff through a Google account.
- Staff, drivers and platform admins sign in with email + password (staff passwords need 10+ characters).

The reason for the rule is that staff accounts carry tenant authority. Any change must keep that property: **a Google login can never create or widen authority, only reuse authority an account already has.**

## The risk to design around

Supabase links a Google identity to an existing user with the same verified email before our route runs. So if Google were simply allowed for staff, then whoever controls a Google account with that email would sign in as that staff member. That is correct only if the staff member chose it. The design therefore makes the choice explicit and recorded.

## Proposal: opt-in per account, enabled from inside the account

1. A staff member signs in with their password and, in **Account → Security**, turns on "Sign in with Google". This needs a fresh password check (re-authentication within the last 5 minutes).
2. Turning it on writes one row in a new table `staff_sign_in_methods (user_id pk, google_enabled boolean, enabled_at, enabled_by)` through an RPC (`set_my_google_sign_in(boolean)`), and links the Google identity (`linkIdentity`), so the Google email must be verified and is checked to equal the account email.
3. `/auth/confirm` gate changes from "customers only" to:
   - customer: unchanged;
   - staff or driver: allowed only if `google_enabled` is true for that user **and** the identity is linked;
   - platform admin (MALAKY Super Admin): never, always password (+ MFA when we add it);
   - anything else: today's behaviour (unlink and sign out).
4. Turning it off unlinks the identity and clears the flag. Disabling a staff member (removing their company membership) already ends their access, with or without Google.
5. The login page for staff gets a "Sign in with Google" button. It starts the flow with `from=staff`; the server still decides from the database, so hiding or showing the button is not the control.

What does not change: invites stay password-first (0059 stays as is), roles and permissions come only from company membership, and no Google claim ever grants a role.

## Options considered

| Option | Verdict |
| --- | --- |
| A. Opt-in flag per account, linked from inside (this proposal) | Recommended. Explicit, auditable, reversible. |
| B. Allow Google for every staff account with a matching verified email | Rejected. Anyone who can create a Google account for that address gets in; no choice recorded. |
| C. Allow Google at invite acceptance (Google as the only identity) | Rejected for now. It reverses 0059 and makes the invite email the only proof of identity. |
| D. Restrict to a company Google Workspace domain | Possible later as a per-company setting (`hd` claim check); not needed for the first version. |

## Phases (stop for approval after each)

1. **Database**: `staff_sign_in_methods` table with RLS (a user reads only their own row; no direct writes), `set_my_google_sign_in` RPC (authenticated, re-auth check, never for platform admins), audit-log events `auth.google_enabled` / `auth.google_disabled`. SQL tests: Company A cannot read or set Company B staff rows, platform admin refused, anon refused, idempotent, rollback note in the migration.
2. **Server gate**: update `/auth/confirm` and its tests: staff with flag allowed; staff without flag unlinked and signed out; platform admin always refused; wrong email on the Google identity refused; no `from=staff` means refused.
3. **UI**: Security card in the dashboard and driver shell, staff login button, Arabic and English copy, accessibility checks.
4. **E2E and ops**: route tests with a mocked Supabase client (the local GoTrue stub has no Google), a manual check on staging with a real Google account, and a note in `docs/OPERATIONS.md` (Supabase Google provider already configured for customers; no new redirect URL is needed).

## Open questions

1. Which roles may use it: owner, manager, operations, booking staff, driver? Recommendation: all company roles, never platform admins.
2. Require the re-authentication step (recommended), or allow turning it on from any signed-in session?
3. Do you want the per-company Workspace-domain restriction (option D) in version one? Recommendation: no.

## What I have not checked

- Whether the Supabase free plan allows manual identity linking for the project (it is a Supabase Auth setting: "Allow manual linking"). It must be turned on in the dashboard; I cannot check it from here.
- Behaviour with Google accounts whose email is not verified: Supabase should refuse them, but phase 2 needs a test that proves it.
