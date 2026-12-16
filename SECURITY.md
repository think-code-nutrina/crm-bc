# Security

Please report a vulnerability privately, through GitHub: this repository's **Security** tab →
**Report a vulnerability**. Do not open a public issue for it.

Say which build and version (`app.json`, or the release tag), what an attacker can do, and how to
reproduce it. We answer within five working days, and tell you when a fixed release is published.

What this extension holds, and so what matters most:

- **Magic CRM Sync** keeps the sync account's password in Business Central's isolated storage, as
  `SecretText`, and sends it only to the Magic CRM address in **Magic CRM Setup**, which only the
  **Magic CRM Admin** permission set can change. The extension can be neither debugged nor its
  source downloaded where it is installed (`resourceExposurePolicy`).
- **Magic CRM API** (coming) holds no credential and makes no outbound call. Its pages are read-only,
  and what they expose is limited by the permission set given to the caller.
