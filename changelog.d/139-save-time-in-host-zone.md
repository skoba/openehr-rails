* A scaffolded record writes its save time (`composed_at`) into
  HISTORY.origin, EVENT.time and the context's start_time in the host's
  `Time.zone`, with its offset (2026-03-01T09:30:00+09:00 under Tokyo),
  instead of converting it to UTC. The context's start_time is recorded
  as that same string. No setting is added: an application that sets no
  time zone (Rails' default UTC, or no Time.zone) writes UTC as before.
  (#139)

  Upgrade note: on an application with `config.time_zone` set, the
  strings written change from ...Z to the local time with its offset.
  Records saved before keep their UTC strings; the instant is the same,
  and openehr's AQL compares the written components (a date-only
  condition compares the written date). The context_start_time column
  now holds the instant to the second, as the written string does, so
  two records saved within the same second have no defined order by the
  context's start_time.

Semver: minor (expected; decided at the inventory). The values written
change on hosts that set a time zone; no signature change.
