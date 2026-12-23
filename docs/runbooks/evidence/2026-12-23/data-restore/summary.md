# Deleting all loan data and restoring it from the AWS backup, 2026-12-23

The database user of the application itself deleted every application and decision, as a bad release could.

| | |
|---|---|
| Deleted | 42 applications and 1 decision, 17:02:44 UTC |
| Lost for good | nothing: every row and column is the same (checksums in `just-before-delete.txt` and `after-recovery.txt`) |
| Time from the delete to the data being back | 27 minutes 18 seconds |

One application was sent seconds before the delete. It came back too (`status-page-after-delete.jpg`, `status-page-after-recovery.jpg`).

## Where the time went

| Step | Time |
|---|---|
| Before the recovery was started | 16 s |
| Waiting until the AWS backup reached the last good moment | 5 min 45 s |
| AWS creating the second database (small, 20 GB) | 20 min 43 s |
| Comparing the data and copying it back | 34 s |

The first public check with the data back was at 17:30:02. The site itself stayed up; only the applications were missing.
The audit trail was not touched: it is kept by another service under its own database user, and still had its 43 events.

## Limits

- The delete was planned, so the recovery started at once and the exact moment was known. A real one takes time to notice.
- Backups are kept for 1 day here, and the database has no standby.
- This restores data in the same region and account. It does not test losing either.

## Pods during the restore

`grafana-pods-stayed-ready.jpg` shows ready pods from 17:00 to 17:32 UTC (22:30 to 23:02 IST on the graph). Every service
kept all its pods: 2 each, and 1 for audit. This was a loss of data, not of pods, so the graph is flat.
