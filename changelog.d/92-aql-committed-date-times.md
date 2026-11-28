* AQL: DV_DATE_TIME and DV_DATE values, and EVENT.time, HISTORY.origin
  and EVENT_CONTEXT.start_time, reach openehr's AQL engine as committed
  instead of as the normalized UTC instant. SELECT returns them as
  committed (2026-03-01 stays 2026-03-01; 2026-03-01T10:00:00+09:00
  stays as written). WHERE and ORDER BY follow openehr 2.10.0's rule for
  both the value itself and .../value: compare by the written components,
  only those both sides have; apply offsets only when both sides have
  one; order by the earliest instant, the coarser value first on a tie.
  A literal that is not an ISO 8601 date or date-time raises
  OpenehrRails::Aql::UnsupportedFeature. `Rm::Composition#to_rm` no
  longer takes `normalize_date_times:`. Requires openehr ~> 2.10. (#92)

  Upgrade note: query results change where the stored value and the
  literal differ in offset or precision. 2026-03-01T08:00:00+09:00 now
  matches >= '2026-03-01' (before, it was 2026-02-28T23:00:00Z and did
  not). SELECT on a value committed with +09:00, or without an offset,
  returns it as written instead of in UTC. ORDER BY follows openehr's
  order. Callers passing `normalize_date_times:` to `to_rm` must drop the
  argument. Rows written before #63 (or, for the structural date-times,
  before #121) have no committed string and still give the UTC instant.

Semver: minor (to be confirmed at the inventory). AQL results change, the
openehr lower bound moves to 2.10, and `to_rm` loses a keyword.
