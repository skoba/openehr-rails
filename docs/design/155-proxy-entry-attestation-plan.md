# Plan: entry by proxy (incomplete versions and attestation)

- Issue: [#155](https://github.com/skoba/openehr-rails/issues/155)
- Status: **approved 2026-12-27; implemented** (slices 1 to 5). Open points 1 to 3 taken as proposed.
- Related: #151 (composer and committer per commit, shipped in 0.18.0), #81 (logical delete).
- Measured on `master` 2ff6aaf (v0.18.0).

## 1. Why

A host application needs to record entry by proxy: a clerk, or a software
agent such as an ambient scribe, writes a record, and the responsible clinician
confirms it afterwards. The person who typed and the person who answers for the
content are different people, and the record has to keep both, together with
the fact and the time of the confirmation.

The gem adds storage and a commit path for this. It still has no sign-in, no
table of people and no access control: the host says who each party is, and
who is allowed to confirm.

## 2. What openEHR provides

Read from the RM specification (Release latest, read 2026-12-27):

| Part | Where | What the specification says |
| --- | --- | --- |
| `COMPOSITION.composer` | EHR IM 5.2.2, 5.4.1 | The person primarily responsible for the content. May or may not be the person who entered and committed the data. May be a software agent. |
| `AUDIT_DETAILS.committer` | EHR IM 5.2.2; Common IM 4.2.3.1 | The logged-in user who committed to the system. |
| `ATTESTATION` | Common IM 4.2.4 | A subtype of `AUDIT_DETAILS`; the attester is its committer. Has a reason, an optional proof (digital signature), an optional list of item paths (empty: the whole object) and `is_pending`. |
| Pending, then completed | Common IM 4.2.4 | A common case creates two attestations: one pending when the content is committed, one completed when it is signed. |

Not read in the specification text during this exploration, and therefore to
be confirmed before the slice that depends on each:

- the definitions of the `lifecycle_state` values. The codes used below are the
  ones already in `lib/openehr_rails/rm/version.rb:10-12` (`532` complete, `553`
  incomplete, `523` deleted).
- whether a completed attestation may be added to an existing version without
  a new version (`VERSIONED_OBJECT.commit_attestation`), and the change type
  recorded for it. Checked afterwards in the openehr gem 2.12.0, not in the
  specification text: `lib/openehr/rm/common/change_control.rb:313-318` adds
  the attestation to the existing version. That does not change 4.1: moving
  from incomplete to complete still takes a new version, and `confirm` records
  it with the change type `amendment`, as any later commit of an object.
- how ITS-REST carries the lifecycle state and an attestation on a commit.

## 3. Current behaviour (measured)

| What | Where | Result |
| --- | --- | --- |
| Lifecycle state of a commit | `Rm::CompositionCommitter#record_version`, `lib/openehr_rails/rm/composition_committer.rb:86-101` | `523` for a delete, otherwise always `532` |
| `incomplete` | `Rm::Version::LIFECYCLE_INCOMPLETE`, `lib/openehr_rails/rm/version.rb:11`; accepted by the validation at `:22-23` | nothing writes it |
| Default read scope | `Rm::Composition.latest.not_deleted`: `lib/openehr_rails/aql/executor.rb:11`, `aql/dataset_adapter.rb:15`, `fhir/resource_query.rb:79`, `app/controllers/openehr_rails/ehrs_controller.rb:13,21` | looks at `523` only; an incomplete head would be returned like any other |
| Attestation storage | install migrations (`lib/generators/openehr/install/templates/migrations/`) | none; `openehr_rm_versions` has no column for it |
| Composer and committer | #151 | recorded separately, each as a party (name, id, namespace) |

## 4. Design

### 4.1 The flow the gem supports

1. The proxy commits. `composer` is the responsible clinician (the host puts it
   in the COMPOSITION), `committer` is the proxy, the version is `incomplete`,
   and a pending attestation names the clinician expected to confirm.
2. The clinician confirms. A new version of the same object is appended:
   `complete`, `committer` is the clinician, with a completed attestation. The
   content is the stored head as it is, or a corrected composition the
   clinician hands in.
3. A clinician who writes their own record commits as today: `complete`, no
   attestation. Nothing changes for hosts that do not use the flow.

Confirmation always appends a version. A version, once stored, is never
updated (the rule the gem already follows), and the state of a stored version
does not change.

### 4.2 Lifecycle state on a commit

`Rm::CompositionCommitter.commit` takes one more audit keyword,
`lifecycle_state:`, `:complete` (default) or `:incomplete`. Anything else
raises `ArgumentError`. `delete` does not take it.

`Rm::Version` gains `complete?`, `incomplete?` and `deleted?`.
`Rm::Composition` gains the scope `complete` (the composition's version is
`532`), next to `not_deleted`.

### 4.3 What reads return for an incomplete head

Proposed: **the default read paths leave an incomplete head out, and the
previous complete version is not shown in its place.** That is, AQL, the FHIR
facade and the engine's EHR screens read `latest.not_deleted.complete`. An
unconfirmed draft does not reach a consumer that does not know about drafts.

A host that shows drafts (with a mark, to the people who should see them)
passes its own scope: `Aql::Executor` and `Aql::DatasetAdapter` already take
`composition_scope:`. `/v1` `GET composition/:uid` returns the incomplete head
as stored, because the caller asked for that object by id.

This is the main open point (section 6).

### 4.4 Attestation storage

A new table, in a new install-generator migration template
(`add_openehr_rm_attestations`):

| Column | Meaning |
| --- | --- |
| `version_id` | the version attested |
| `attester_name`, `attester_id`, `attester_namespace` | the attester, as a party (#151) |
| `time_committed` | when |
| `reason` | free text or a code's text; the host chooses |
| `is_pending` | true: confirmation is asked for; false: given |
| `proof` | reserved for a digital signature; not written by this plan |
| `items` | JSON list of paths; NULL means the whole composition |

`Rm::Attestation` is the model; `Rm::Version has_many :attestations`.

A host that has not added the table keeps working: the gem writes an
attestation only when one is given, and giving one without the table raises
with a message naming the migration (unlike the committer columns of #151,
which are skipped silently: dropping an attestation silently would lose the
confirmation itself).

### 4.5 API

```ruby
# 1. the proxy
OpenehrRails::Rm::CompositionCommitter.commit(
  canonical, uid: uid, ehr: ehr,
  committer: clerk,                       # Party
  lifecycle_state: :incomplete,
  attestation: { attester: doctor, reason: 'confirmation requested', pending: true }
)

# 2. the clinician
OpenehrRails::Rm::CompositionCommitter.confirm(
  uid: uid, attester: doctor, reason: 'confirmed',
  composition: corrected_canonical         # optional; default: the head as stored
)
```

`confirm` raises unless the head is incomplete. It records the clinician as
both the committer of the new version and the attester. It does not compare
the attester with `composer` or with the pending attestation's attester: who
may confirm is the host's rule.

### 4.6 Not in this plan

- Digital signatures (`proof`), attested views, attestation of single items.
- `/v1`: reading the lifecycle state or an attestation from request headers.
  The Ruby API comes first; the REST form follows once the ITS-REST text is
  read (section 2).
- Scaffolded models (`Storable`): they keep committing `complete`.
- Lists of "what is waiting for me to confirm": a query the host writes over
  `Rm::Attestation`.

### 4.7 Slices

1. `lifecycle_state:` on commit, the predicates and the `complete` scope.
2. Default read paths leave incomplete heads out (as decided in section 6).
3. Attestation table, model, and `attestation:` on commit.
4. `confirm`.
5. README, `README.ja.md`, changelog fragment.

## 5. Alternatives not taken

- **A boolean `draft` column on the composition.** The RM already has the
  state on the version; a second flag would have to be kept in step with it.
- **Updating the incomplete version to complete in place.** Breaks
  immutable-append; the time and the committer of the proxy's entry would be
  lost or need a side table.
- **Recording the proxy as a PARTICIPATION in the composition.** Possible in
  the RM, but who typed is audit information, and #151 already carries it as
  the committer.
- **Attestation as columns on `openehr_rm_versions`.** One version can carry
  several attestations (pending, then others).

## 6. Open points for approval

1. **Reads of an incomplete head (4.3).** Proposed: left out by default.
   The other choice is to return it by default and let consumers filter; that
   keeps existing behaviour for anyone who starts writing incomplete versions,
   but lets unconfirmed content into AQL and FHIR results unmarked.
2. **Missing attestation table (4.4).** Proposed: raise when an attestation is
   given. The other choice is to skip silently as #151 does for the committer
   id.
3. **`confirm` appends a version even when the content is unchanged (4.1).**
   Proposed: yes, so that the state change is a version like any other. To be
   re-checked against the specification text (section 2) before slice 4.

## 7. Name collision sweep

Names added: `Rm::Attestation`, `Rm::Version#complete?` / `#incomplete?` /
`#deleted?`, `Rm::Composition.complete`, `CompositionCommitter.confirm`, the
keywords `lifecycle_state:` and `attestation:`. To be swept with `grep` over
`lib/` and `app/` before slice 1; `Composition#deleted?` in a host
(anlage has one on its own model) is a different class.

## 8. Tests (red first)

- commit with `lifecycle_state: :incomplete` stores `553`; an unknown value raises
- regression pin: a commit without the keyword stores `532`
- AQL, FHIR and the EHR screens leave an incomplete head out; `/v1` GET by uid returns it
- an attestation given on commit is stored and read back; without the table, giving one raises and not giving one works (regression pin)
- `confirm`: appends a `complete` version, committer and attester are the confirming party, the pending attestation of the earlier version is untouched; raises when the head is complete or deleted
- `confirm` with a corrected composition stores the corrected content

## 9. semver and changelog

Minor: new public API and a new, optional migration template; no change for a
host that does not use them, **except** open point 1, which changes nothing
for existing data (no stored version is incomplete today).
