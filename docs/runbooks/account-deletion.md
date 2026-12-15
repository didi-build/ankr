# Account deletion runbook

Use this runbook when someone asks for their Ankr account and data to be deleted, or when you must remove one user's personal data by hand. How deletion works is decided in [ADR 0020](../decisions/0020-export-delete-and-session-purge.md).

## 1. The normal way: the user deletes it themselves

In the app, **Settings › Your data › Delete account**, then **Delete everything**. The Worker (`DELETE /api/account`, `src/worker/account.ts`) removes, in this order:

1. every R2 object under `users/{user_id}/` (photos, including any file whose row was lost);
2. the user's `photos`, `entries`, `days` and `settings` rows;
3. their `passkeys`, `sessions` and `users` rows.

Then it clears the session cookie, and the phone forgets its passkey flag and cached pages. If it fails part way, the user can still sign in, because sign-in data goes last. They can then press Delete again to remove the rest.

Suggest they press **Export my data** first if they want a copy.

## 2. By hand: when the user can't reach the app

1. **Confirm the request.** Make sure it comes from the account's owner, through the email on the account. Record the date and how it was confirmed. Don't record what they logged.
2. **Find the user id.** In the Cloudflare dashboard, open D1 › `ankr-staging` › Console and run `SELECT id FROM users WHERE email = '<their email>';`.
3. **Delete the photos.** In R2 › `ankr-staging`, delete every object under the prefix `users/<id>/`. With Wrangler you can list them with `wrangler r2 object list ankr-staging --prefix users/<id>/` and delete each one.
4. **Delete the rows**, in one go, in the D1 console:

   ```sql
   DELETE FROM photos WHERE entry_id IN (SELECT id FROM entries WHERE user_id = '<id>');
   DELETE FROM entries WHERE user_id = '<id>';
   DELETE FROM days WHERE user_id = '<id>';
   DELETE FROM settings WHERE user_id = '<id>';
   DELETE FROM passkeys WHERE user_id = '<id>';
   DELETE FROM sessions WHERE user_id = '<id>';
   DELETE FROM users WHERE id = '<id>';
   ```

5. **Verify.** Each table should answer 0 for `SELECT COUNT(*) … WHERE user_id = '<id>'` (and `id` for `users`). The R2 prefix should list nothing.
6. **Tell the person** it's done, and that:
   - database backups (D1 Time Travel) keep a copy for up to 30 days, then it is gone;
   - their passkey stays in their phone's password manager until they remove it.

## 3. What is kept, and why

Nothing. Ankr has no billing, no legal hold and no fraud records. `docs/privacy/data-map.yml` lists every store. If a new store is added, add it to the delete code and to this runbook in the same pull request.

## 4. Related

- `docs/privacy/data-map.yml` and `docs/privacy/subprocessors.yml`
- `src/worker/account.ts`, `src/worker/export.ts`
- The landing page's privacy section (`screens/landing/LandingScreen.tsx`), which tells users how this works.

_This document is a working runbook, not legal advice._
