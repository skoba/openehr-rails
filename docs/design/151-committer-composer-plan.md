# Plan: pass the committer and the composer per commit

- Issue: [#151](https://github.com/skoba/openehr-rails/issues/151)
- Status: **explore + plan, awaiting approval** (2026-12-26). No code written.
- Related: #128 (commit-time check for composer and others; not changed here).
- Measured on `master` e6a3486 (v0.17.0), Ruby 3.3.6, openehr 2.12.0.

## 1. Why

A host application that signs people in (OIDC or anything else) has no way to
hand the signed-in person to a commit. This plan adds that path and nothing
else: no sign-in, no user table and no access control enter the gem. The host
decides who the person is; the gem records what it is told.

## 2. Current behaviour (measured)

| What | Where | Result |
| --- | --- | --- |
| Committer of a version | `Rm::Contribution.record!`, `lib/openehr_rails/rm/contribution.rb:27-37` | always `OpenehrRails.default_composer_name` (`lib/openehr_rails.rb:70`, default `'unknown'`) |
| Committer argument | `Rm::CompositionCommitter.commit` / `.delete`, `lib/openehr_rails/rm/composition_committer.rb:12,19`; `record_version` `:85-99` | none |
| `composer` in a committed COMPOSITION | `Rm::GraphBuilder#composition_attributes`, `lib/openehr_rails/rm/graph_builder.rb:27-40` | not read; `composer_name` stays NULL |
| `composer` on read | `Rm::CanonicalSerializer#call`; `Rm::RmObjectBuilder`, `lib/openehr_rails/rm/rm_object_builder.rb:92` | not emitted; `to_rm` falls back to the default |
| Scaffold record's save | `Rm::GraphPersister#persist`, `lib/openehr_rails/rm/graph_persister.rb:22-30` | no committer passed |
| `/v1` COMPOSITION endpoints | `app/controllers/openehr_rails/openehr_api/compositions_controller.rb:36,55,65` | `openehr-audit-details` header not read |
| Columns that exist | install migrations: `openehr_rm_compositions.composer_name`, `.extra` (JSON); `openehr_rm_contributions.committer_name`, `.description` | `openehr_rm_contributions` has no id column for the committer and no `extra` |

Probe (executed, not inferred): a COMPOSITION whose `composer` is a
PARTY_IDENTIFIED with a name, committed twice through
`CompositionCommitter.commit`:

```
composer_name=nil canonical_composer=nil committer="unknown" change=creation
second change=amendment
```

## 3. Design

### 3.1 The value: a party

One small value object, `OpenehrRails::Rm::Party`, with `name`, and optionally
`id` and `namespace` (the host's staff identifier and the namespace it belongs
to). It maps to PARTY_IDENTIFIED: `name`, and `external_ref` (a PARTY_REF with
`namespace` and `id.value`) when `id` is present. A plain String is accepted
where a party is expected and means a name only.

The id is what makes a record survive a change of name; the name is what the
person was called at the time. The gem stores both and never resolves one from
the other.

### 3.2 Committer

- `CompositionCommitter.commit(..., committer: nil, description: nil)` and
  `.delete(uid:, ehr: nil, committer: nil, description: nil)`.
- `Contribution.record!(change_type, ehr:, committer: nil, description: nil)`.
- Resolution order for a commit: the `committer:` keyword, then
  `OpenehrRails::Current.committer`, then `default_composer_name` (today's
  behaviour).
- `OpenehrRails::Current` is an `ActiveSupport::CurrentAttributes` with one
  attribute, `committer`. It exists for the scaffold path: a scaffolded model's
  `save` reaches `GraphPersister#persist` through a callback and has no
  argument to carry a committer. The host sets it once per request
  (`before_action { OpenehrRails::Current.committer = ... }`); Rails resets it
  after each request and each job.

### 3.3 Composer

- `GraphBuilder#composition_attributes` reads `composer.name` into
  `composer_name`, and `composer.external_ref` into the row's `extra` JSON
  (key `composer_ref`), the same way `RecordedTimes` keeps committed strings
  without a migration.
- `CanonicalSerializer` emits `composer` only when one was stored, so the
  round-trip contract (a graph built from a hash serializes back to that hash)
  holds for hashes with and without a composer.
- `RmObjectBuilder` builds the PARTY_IDENTIFIED from the stored name and ref;
  with nothing stored it falls back to the default as today.
- A commit without `composer` is not refused and not filled in. Whether it
  should be is #128.

### 3.4 `/v1`

- New setting `OpenehrRails.resolve_committer`: a block run in the controller
  (`instance_exec`, like `authenticate_with`) that returns a party or nil.
- The COMPOSITION endpoints pass its result as `committer:`.
- The `openehr-audit-details` request header (ITS-REST 1.1.0) is **not** read in
  this plan. It lets the client name any committer, so reading it is only safe
  once the host can say which clients may speak for others. Recorded as a
  follow-up, not built.

### 3.5 Slices

1. **Composer round trip.** GraphBuilder, CanonicalSerializer, RmObjectBuilder.
   No migration.
2. **Committer name per commit.** `Party`, the keywords, `Current`,
   GraphPersister, `resolve_committer` and the `/v1` controller. No migration:
   only `committer_name` is written.
3. **Committer id.** A new install migration adds `committer_id` and
   `committer_namespace` to `openehr_rm_contributions`; the committer's id is
   stored and read. Before this slice the id of a committer is accepted and
   dropped, which the slice 2 changelog must say.

Each slice is one red-green cycle or a few, and one PR per slice is not
required by the one-issue-one-PR rule; they go in one PR, in this order.

## 4. Alternatives not taken

- **A per-request global instead of a keyword** (only `Current`). Rejected as
  the only path: a job or a script that commits for two people in one process
  would need to swap a global. The keyword is the primary path; `Current` is
  for callbacks.
- **Committer id in `description` or in a JSON column.** `description` is the
  commit's free text in the RM and has its own meaning. A JSON `extra` column
  on contributions would also be a migration, and an id that will be searched
  ("everything this person committed") is better as a column with an index.
- **A users or staff table in the gem.** Out of scope by section 1; it is the
  host's, and later a demographic service's.
- **Reading `openehr-audit-details` now.** See 3.4.

## 5. Open points for approval

1. **Slice 3 adds a migration** to shipped generator output. Host applications
   (anlage) must generate and run it; that is a gate on their side. The
   alternative is to stop after slice 2 and keep names only.
   Recommendation: do slice 3, because a name alone cannot tell two people with
   the same name apart and cannot follow a change of name.
2. **`change_type` of a re-commit.** Today every re-commit is `amendment`
   (250). ITS-REST 1.1.0 gives `modification` (251) as the default for PUT.
   Changing it is a behaviour change outside this issue. Recommendation: leave
   it, and file it separately as a candidate.
3. **Name of the setting** `resolve_committer` and of `OpenehrRails::Current`:
   public API from the day they ship.

## 6. Name collision sweep

Names added: `OpenehrRails::Rm::Party`, `OpenehrRails::Current`,
`OpenehrRails.resolve_committer`, keyword `committer:`, `extra` key
`composer_ref`, columns `committer_id` / `committer_namespace`.
`grep -rn "Current\b\|resolve_committer\|composer_ref\|committer_id\|Rm::Party" lib app`
on e6a3486 finds none of them. `extra` keys in use are listed in
`lib/openehr_rails/rm/recorded_times.rb` and are to be re-read at
implementation time before `composer_ref` is added.

## 7. Tests (red first)

- composer: commit with a composer, read it from `to_canonical_hash` and
  `to_rm`; commit without one, the hash has no `composer` key (regression pin).
- committer: keyword on commit; keyword on delete; two commits, two names;
  `Current.committer` used by a scaffold record's save; keyword wins over
  `Current`; nothing given stores `default_composer_name` (regression pin).
- `/v1`: `resolve_committer` set, POST / PUT / DELETE record its result; unset,
  as today (regression pin).
- slice 3: id and namespace stored and read; a database without the new
  columns still commits (name only), so an un-migrated host does not break.

Fixtures: the existing real OPT fixtures and canonical COMPOSITIONs under
`spec/`; no new OPT.

## 8. semver and changelog

Minor: additive public API; a composer that used to be dropped is now stored
and returned. Fragment: `changelog.d/151-committer-composer.md`, with an
upgrade note for the slice 3 migration.
