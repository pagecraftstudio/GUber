
## Decisions (2026-12-06)
- All company roles (owner, manager, operations, booking, driver) may enable Google. MALAKY platform users never can.
- No re-authentication step to enable it. Risk accepted: a hijacked session can switch Google on for an attacker's Google account. Mitigation: every change is audited (`auth.google_enabled` / `auth.google_disabled`).
- No Workspace-domain restriction.

## Phase 1 status (database): migration 0099 + suite 92 written, 26/26 pass locally. Not applied to hosted.
## Phase 2 status (gate): `/auth/confirm` allows Google for customers, and for `tenant` accounts only when their own flag is on; platform, locked and deactivated never. Unit-tested (22 pass). Phase 3 (UI) next.
## Phase 3 status (UI): "Sign in with Google" switch on `/dashboard/account` (new nav item "My account") and on the driver profile; "Continue with Google" on the operator login (`from=operator`); audit namespace `auth` added to the catalogue. Phase 4 (browser e2e + hosted rollout) next.
## Phase 4 status: browser e2e `staff-google.mjs` (login button, refusal message, switch on/off, flag + audit rows) 6/6 pass and is in run-all-local. The Google redirect itself is untestable on the stub. Hosted rollout: apply 0099, check "Allow manual linking", then a manual test with a real Google account.
