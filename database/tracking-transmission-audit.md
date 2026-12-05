# Tracking transmission audit

The three external submission handlers capture application receipt in UTC before reading the request body or verifying credentials inside the handler. ColdFusion routing, Application.cfc and upstream infrastructure run first. The database insert happens later, once the handler can identify the applicable action. Coverage begins with locally enabled instrumentation. Historical events retain their original meaning.

## Configuration and migrations

Use the existing process-environment convention. Set `FPW_TRACKING_AUDIT_ENABLED=true` explicitly on an approved ColdFusion process. An absent, false or unrecognized value disables observation. A server-owned `application.trackingTransmissionAuditEnabled` Boolean may override the environment setting in local/development QA. No HTTP parameter controls observation. When observation is disabled, ordinary submissions do not require audit tables.

The four `database/migrations/20261202_001_tracking_transmission_audit.*.sql` files contain the preflight, additive DDL, verification and rollback. Run the preflight and require PASS on the independently verified target, run the up script, then verify PASS before enabling. MySQL DDL commits per statement. If the second creation fails, keep instrumentation off and inspect the tables already created before applying the remaining DDL. The down script drops both diagnostic tables, including their audit history. Disabling the flag is sufficient to stop new observations and preserves existing history. Apply DDL rollback only after separate authorization when loss of that history is intended.

Deploy the new service and compatible handlers together while disabled. Explicitly enable only after database verification. A change to the process environment requires the host's normal process configuration/restart procedure. In an emergency turn observation off and keep operational endpoints serving normally. Review the independent ColdFusion tracking-audit log for observation gaps. Production enablement and scheduling require owner approval.

## Submission boundaries

| External action | Diagnostic category | Identifiers and completion |
|---|---|---|
| companionTracking.cfc.handle, batch | GPS_BATCH / AUTOMATIC | The authenticated pairing establishes device and member. A committed batch acknowledgement establishes ordinal outcomes. Read accepted and duplicate sample IDs in a single session-scoped lookup. |
| companion.cfc.handle, checkin | CAPTAIN_CHECKIN / CAPTAIN_INITIATED | Observe the externally submitted action once. Use verified member/device evidence and the Companion submission, replay receipt and canonical result produced by processing. Session authentication can lack a device. |
| floatplan.cfc.handle, checkin | CAPTAIN_CHECKIN or ARRIVAL / CAPTAIN_INITIATED | Follow routing from argument, URL or body. Record separate terminal arrival for the Arrived/bare compatibility path. Valid receipt-only recovery is excluded. The canonical call made by Companion is internal. |

Other operations include session start/status/stop, trip leg completion, scheduler activity and Follow reads. Their normal processing does not create incoming audit requests. Unauthenticated channels identify an endpoint and requested method, with application source UNKNOWN. The registered platform/build on authenticated device submissions describes registry metadata at request time. Main channel alone provides no native device OS or build.

## Counts and joins for reporting

* **Incoming attempts** count tracking_audit_requests.id once. Each attempt has its own server-generated UUID. Repeated submissions with the same client ID remain separate attempts. Default date/order key is (received_at_utc,id). completed_at_utc and processing_ms describe server finalization and elapsed processing. created_at_utc is audit insertion time.
* **Submitted items** count tracking_audit_items.id, joined by request_id. item_ordinal starts at 1. item_count and all outcome counters remain NULL when the handler cannot establish the items. A zero with known item_count is a verified count. PARTIAL combines different item decisions. An all-rejected valid batch can return HTTP 200 under the operational contract.
* **Accepted GPS positions** use unique companion_location_samples.id. A duplicate item can point to the same position as the accepted item. Join to the sample and its session for authorized access to retained GPS. Missing linked rows can reflect retention. Never copy coordinates into audit tables.
* **Captain events** group by request category, separating submissions/replays from distinct non-null canonical_event_id values for accepted CHECKIN_RECEIVED events. Optional companion_event_id points to floatplan_companion_events. A compatibility replay can link through the original mobile event. ARRIVAL is separate, with a FLOATPLAN_CLOSED event reference where the operational writer returned one.
* **Outcomes** are ACCEPTED, DUPLICATE, REJECTED, FAILED and UNKNOWN. Request rows can also be PARTIAL. An uncompleted UNKNOWN request has no completed_at_utc. A completed UNKNOWN is an observed but indeterminate result. A known check-in commit and subsequent response failure can have different item and request evidence. An unmatched diagnostic reason is stored as OTHER.
* **Context and filters** use receipt, application_source, tracking_method, event_category, outcome, and user_id/floatplan_id/companion_device_id/tracking_session_id on the request. Apply item disposition with EXISTS when counting requests. Join users.userId, floatplans.floatPlanId and vessels.vesselID for current names and vessel assignments. Device and beta participation lookups describe their own time basis. Use fpw_beta_participation.user_id and enrollment/withdrawal evidence for date-aware filters. Do not infer historical enrollment or application versions from current names.
* **Monitoring and gaps** use the independent floatplan_monitor_events and floatplan_monitoring tables. Internal monitoring updates are outside inbound counts. Native tracking depends on movement and device callbacks. Report observed intervals. They cannot by themselves confirm an interruption.
* **Time differences** distinguish GPS acquisition-to-receipt age, optional device event creation time and server processing time. A device send timestamp is unavailable. Acquisition-to-receipt includes device/offline delays and clock differences.

## Failure isolation, limits and privacy

The service commits an initial UNKNOWN parent before the operational writer when the handler can classify the request. New and replayed operating decisions are authoritative. Manual internal services add in-memory references only. After the original processing transaction exits, a separate diagnostic transaction performs one bounded multi-row item insert and the parent update. An item or finalization error rolls back those diagnostic writes together. A failed initial insert can leave no request row. Diagnostics never retry an operational submission.

Only the diagnostic request-to-member and item-to-request relationships use foreign keys, both ON DELETE CASCADE. Removing a member removes associated audit history. Removing audit history removes only audit items. All other references are nullable application-managed links so that operational deletion/retention can proceed. Unauthenticated records carry no member, trip, device or sample ownership. Notes, raw payloads, raw exceptions, coordinates and credentials are excluded.

A fixed budget per CF application instance and endpoint admits up to 120 limited observations per five minutes. It covers unauthenticated and malformed traffic and wholly rejected outcomes. A rejection identified after business validation can incur an initial insert and cleanup. Accepted traffic, confirmed duplicates and mixed successful batches retain their observations. The cap is diagnostic only. A restart resets application-local counters; multiple application instances have separate budgets. File events summarize prior fixed windows when another incident occurs. The first and last incident times bound observations, not a guarantee of uninterrupted logging.

The independent CF file log uses bounded codes for database/observation failures, suppression and enablement state. State transitions are observed when eligible code executes. Process death before durable admission, combined file/SQL loss, and requests blocked upstream can leave no per-request evidence. Retention and missing records also limit historical coverage.

## Bounded retention

The nonremote service method purge(batchSize) accepts 1–500 requests, default 100. It expires requests older than 90 days by received_at_utc, locks one bounded batch and deletes through the item cascade. Each successful call returns deletedRequests and deletedItems. Repeated runs drain the eligible set. This audit policy operates independently of GPS capture-time retention.

The optional maintenance entry point is POST app/scheduled/run-tracking-audit-maintenance.cfm?limit=100. Supply the existing monitor token in the X-FPW-Monitor-Token header using the scheduler's private configuration. It returns HTTP 403 for missing/incorrect authorization, 405 for incompatible verbs, 400 for invalid batch sizes and 503 on failure. No scheduler is registered by this change. Size the schedule to exceed measured arrivals, with I/O headroom. For example, 100 requests every two minutes drains at most 72,000 requests/day if every execution succeeds. Benchmark worst-case item fanout on the target before activation.
