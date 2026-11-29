* The context's `other_context` is stored and read back. A commit whose
  context carries an `other_context` (an ITEM_TREE, with CLUSTERs
  and ELEMENTs) is accepted again; it is stored as a node subtree beside
  the content (no migration), returned by REST (canonical JSON) as
  committed, rebuilt by `to_rm` as `context.other_context`, and its data
  values carry their RM paths
  (`/context/other_context[at0001]/items[at0002]/value`). A logical delete
  keeps it. `OpenehrRails::Rm::UnsupportedAttributes` and its 422 handler
  stay, but refuse nothing now. (#141)

  Upgrade note: a `/openehr/v1` commit with `context.other_context`, refused
  with 422 since #46, gets 201 again and the `other_context` is stored.
  AQL paths into it (`c/context/other_context[...]`) are not supported yet:
  the openehr gem does not navigate EVENT_CONTEXT.other_context, so such a
  query raises `OpenehrRails::Aql::UnsupportedFeature` instead of answering
  empty. Support follows an openehr release (#141, stage 2).

Semver: minor (expected; decided at the inventory). A refused commit is
accepted, and REST returns a key it did not; no signature change.
