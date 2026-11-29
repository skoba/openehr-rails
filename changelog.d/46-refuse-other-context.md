* A commit whose context carries `other_context` is refused instead of
  being accepted and silently dropped. `CompositionCommitter` raises
  `OpenehrRails::Rm::UnsupportedAttributes` (its `paths` name
  `/context/other_context`), and `/openehr/v1` answers create and update
  with 422 and the message `not stored yet: /context/other_context;
  commit without it`. A logical delete is not checked. Storing and
  reading back `other_context` is #141. (#46)

  Upgrade note: a `/openehr/v1` composition commit (POST or PUT) whose
  `context` has an `other_context` key with a value used to get 201, and
  the `other_context` was not stored. It now gets 422. Leave
  `other_context` out of the body to commit. Scaffolded records
  (`Storable`) write no `other_context` and are not affected.

Semver: minor (expected; decided at the inventory). A commit that used
to be accepted is now refused; no signature change.
