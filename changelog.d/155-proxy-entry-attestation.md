* Entry by proxy: a commit can be a draft, and a draft can be confirmed.
  `Rm::CompositionCommitter.commit` takes `lifecycle_state:` (`:complete`, the
  default, or `:incomplete`) and `attestation:` (`{ attester:, reason:,
  pending: }`, stored as an `OpenehrRails::Rm::Attestation` of the version).
  `Rm::CompositionCommitter.confirm(uid:, attester:, reason:, composition:)`
  appends a complete version of an incomplete head, committed and attested by
  the confirming party; the draft and its pending attestation stay as the
  earlier version. `Rm::Version` gains `complete?`, `incomplete?`, `deleted?`
  and `attestations`; `Rm::Composition` gains the scope `complete`. (#155)

  **Changed:** AQL, the FHIR facade and the engine's EHR screens now read
  `latest.not_deleted.complete`: a record whose head version is incomplete is
  left out until it is confirmed. No version written by an earlier release is
  incomplete, so existing data reads as before. `GET /v1/.../composition/:uid`
  returns an incomplete head as stored.

  Upgrade note: **one migration**, needed only to store attestations. Copy
  `add_openehr_rm_attestations.rb` from the install generator's templates
  (`rails g openehr:install --skip` writes it and skips the files you already
  have), then `rails db:migrate`. Without the table, commits that give no
  attestation keep working; a commit or a `confirm` that gives one raises
  `OpenehrRails::Rm::Attestation::TableMissing`.

  semver: **minor**. New public API and a new optional migration. The changed
  default read scope cannot affect data written before this release (nothing
  wrote `553`); it applies only to hosts that start committing drafts.
