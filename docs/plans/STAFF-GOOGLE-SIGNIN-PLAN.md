
## Decisions (2026-12-06)
- All company roles (owner, manager, operations, booking, driver) may enable Google. MALAKY platform users never can.
- No re-authentication step to enable it. Risk accepted: a hijacked session can switch Google on for an attacker's Google account. Mitigation: every change is audited (`auth.google_enabled` / `auth.google_disabled`).
- No Workspace-domain restriction.

## Phase 1 status (database): migration 0099 + suite 92 written, 26/26 pass locally. Not applied to hosted.
