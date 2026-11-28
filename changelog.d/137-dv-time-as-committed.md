* DV_TIME keeps the value as committed, as DV_DATE and DV_DATE_TIME
  already do: REST, `to_rm` and AQL `SELECT` return 10:30:00+09:00,
  10:30:00Z, 10:30, 10 and 10:30:15.5 unchanged. Before, the value was
  rebuilt from the time column as hh:mm:ss: an offset moved it to UTC
  (10:30:00+09:00 came back as 01:30:00), and missing minutes, seconds
  and the fraction were added or dropped. The string lives in the
  existing text_value column; no migration. A scaffolded time column now
  writes its DV_TIME without the column's placeholder date (09:30 is
  09:30:00, not 2000-01-01T09:30:00Z), with the fraction when there is
  one and the offset when it is not UTC. (#137)

  Upgrade note: rows stored before this change have no committed string
  and still read back as hh:mm:ss from the time column (an offset already
  moved to UTC stays moved). For a record a scaffolded model saved before
  this change, the cached rm_composition column keeps the date-time value
  it was written with until the record is saved again; REST, to_rm and
  AQL read the graph, which gives hh:mm:ss.

Semver: patch or minor (decided at the inventory). Values that were
changed are now kept, and the scaffold writes a valid DV_TIME; no
signature change.
