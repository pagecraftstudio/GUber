# Sign-in email templates (Supabase Auth)

Supabase sends the account emails; Resend is only the SMTP carrier. These files are pasted into the Supabase dashboard
(Authentication > Emails > Templates). They are not read by the app. Each is Arabic (RTL) first, English second, because Supabase
cannot pick a language per user.

| Dashboard template | File | Subject |
|---|---|---|
| Confirm signup | `confirm-signup.html` | `Confirm your email | أكّد بريدك الإلكتروني - MASAR` |
| Reset password | `reset-password.html` | `Reset your password | إعادة تعيين كلمة المرور - MASAR` |

The button goes to `{{ .RedirectTo }}&token_hash={{ .TokenHash }}&type=email|recovery`, i.e. the app's `/auth/confirm` route
(`verifyOtp`), not Supabase's own verify URL. `/auth/confirm` accepts only `email` and `recovery`.
Magic link, invite and email-change are not used by the app (invited staff sign up with `signUp`), so they keep Supabase's defaults.

SMTP (Authentication > Emails > SMTP Settings): host `smtp.resend.com`, port `465`, username `resend`, password = a Resend API key
with sending access (its own key, not the one in Vercel), sender `alerts@masarbus.com` or `no-reply@masarbus.com`, sender name `MASAR`.
