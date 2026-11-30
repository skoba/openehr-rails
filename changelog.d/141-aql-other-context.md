* AQL reaches the context's `other_context`. `SELECT` and `WHERE` paths
  into it (`c/context/other_context[at0001]/items[at0002]/value/value`)
  answer from the committed values, CLUSTERs included, instead of raising
  `OpenehrRails::Aql::UnsupportedFeature`. Requires openehr `~> 2.12`,
  whose EVENT_CONTEXT navigates `other_context`. (#141, stage 2)

  Upgrade note: the openehr dependency's lower bound rises from 2.10 to
  2.12. This replaces the "AQL paths into it are not supported yet" part
  of the #141 stage-1 note.

Semver: minor (expected; decided at the inventory). A dependency's lower
bound rises within its major, and AQL answers queries it refused; no
signature change.
