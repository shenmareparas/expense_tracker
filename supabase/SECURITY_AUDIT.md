# Expense Tracker permission review

Reviewed the connected database on 2026-12-30. Scope includes the six public app tables, two private support tables, app functions and triggers. Supabase-managed internal tables are outside this review.

| Table | Read access | Write access |
| --- | --- | --- |
| transactions | Account owner | Owner. The settlement trigger can also create and reverse a linked payment for the other participant. |
| categories | Account owner | Owner, including reordering under caller permissions |
| custom_friends | Account owner | Owner |
| profiles | Self and current split partners | Self |
| split_expenses | Payer and borrower | Creator edits and deletes. Only the payer settles or reopens a share. The guard trigger checks old and new values. |
| activity_events | Event audience, limited to the account or split participants | Database triggers and a constrained privacy preference function. Clients have SELECT only. |
| tracker_private.limits | No client access | Rate limiter only |
| tracker_private.settlements | No client access | Settlement trigger only |

All six public tables have row-level security. Anonymous database clients have no table grants. Authenticated anonymous sessions returned no rows in the simulated anonymous-session test. The private schema has no client table grants. Its two callable helpers check the caller and are reached through invoker functions. Trigger functions cannot be called directly by app roles.

## Findings and changes

- The profile directory previously exposed all account emails to signed-in users. Existing partners remain visible. New partner lookup requires an exact verified account email and excludes the caller. Older app builds need the new picker to find new partners.
- Reopening a settlement previously deleted transactions by description and amount. New reversals use an exact transaction ID. Older settlements have no reliable mapping, so the server leaves their previous counterparts untouched.
- A split edit used to recreate all rows. Edits now preserve the ID for the same pair. Adding or removing a participant starts or ends that participant's history. Old edits cannot be reconstructed.
- Each rolling minute allows 10 new split shares per creator, 5 with one partner, 20 split content edits and 30 remote email lookups. Group operations count each affected share. Status-only changes are excluded from the edit quota so bulk settlement can complete. Local friend filtering makes no request.
- History retains earlier expense details after edits and deletion. There is no automatic expiry. Privacy mode masks displayed currency, disables PDF export, and leaves percentages, chart shapes and free text visible. Privacy toggles are device-local and logged on a best-effort basis.

## Verification and residual settings

Rollback tests checked shared history, account isolation, event write permissions, anonymous reads, stable split edits, settlement and reopening, and partner, edit and lookup limits. A temporary account fixture generated three event types with no before or after credential data. Post-deployment queries confirmed public RLS, read-only event grants, blocked anonymous lookup and private counter isolation.

Supabase Security Advisor still flags anonymous sign-ins for profiles and split expenses, and disabled leaked-password protection. Restrictive policies combine with existing non-anonymous policies. The anonymous-session test returned no app rows. Authentication provider settings were left unchanged. Review anonymous sign-in needs and enable leaked-password protection where supported.
