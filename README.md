# habit-tracker
A modern Flutter habit tracker and productivity app with habit grids, streaks, statistics, reminders, calendar, and cross-platform support

## Development login

Create `dev-login.local.json` in the project root with the email and password
of an existing, confirmed test account in the configured Supabase project.
Git ignores this file.

```json
{
  "HABITFLOW_DEV_EMAIL": "test-account@example.com",
  "HABITFLOW_DEV_PASSWORD": "your-test-account-password"
}
```

In VS Code, select **Habit Tracker (Edge Admin Test)** and press F5, or run:

```powershell
flutter run -d edge --dart-define-from-file=dev-login.local.json
```

Select **Admin Test Login** on the sign-in page. The shortcut uses the
test account's existing Supabase permissions. Build defines are included in
the debug output, so use a disposable test account and keep that build local.
