# SQL injection against the public status page, 2026-12-23

The same ten classic attempts before and after adding the AWS managed SQL injection rules to the firewall. GET only.

| | Before, 17:03:16 UTC | After, 17:19:10 UTC |
|---|---|---|
| Blocked by the firewall (403) | 0 of 10 | 10 of 10 |
| Reached the application, which refused them (400) | 10 of 10 | 0 of 10 |
| Home page / unknown application id | 200 / 404 | 200 / 404 |

No attempt worked, before or after: the application only accepts an application id, and uses SQL parameters.

## The alert

- 17:19:10 first attempt, 17:19:21 last one finished.
- 17:20:42 the alarm changed to ALARM and handed the message to the email topic: 92 seconds after the first attempt.
- The email arrived at 22:50 IST, the same minute (`alert-email.txt`). It reports 10 blocked attempts: all of them.
- 17:26:42 the alarm went back to OK, and a second email said so.

## Ordinary customers

Eight loan applications with names and purposes that look a little like SQL (O'Brien, "Tom Select", "Drop in income") all
went through (`real-customers.txt`).

## Not proven

- Attempts inside the form itself (POST), and attempts written to get around the rules.
