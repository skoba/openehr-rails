* A commit can say who committed it, and a committed `composer` is kept.
  `Rm::CompositionCommitter.commit` and `.delete` take `committer:` (an
  `OpenehrRails::Rm::Party` with `name`, `id` and `namespace`, or a name) and
  `description:`; `OpenehrRails::Current.committer` supplies the committer to
  the commits of a request that have no argument for it (a scaffolded
  record's save); `OpenehrRails.resolve_committer` supplies it to the `/v1`
  COMPOSITION endpoints. The version's Contribution records the name in
  `committer_name` and the id and namespace in the new `committer_id` /
  `committer_namespace` columns. A `composer` in a committed COMPOSITION is
  stored (`composer_name`, and the party as committed in the row's `extra`)
  and returned by REST and `to_rm`; before, it was dropped. With no committer
  and no composer given, nothing changes: the committer is
  `default_composer_name`, and REST writes no `composer`. (#151)

  Upgrade note: **one migration**, optional. To record the committer's id, add
  the columns to `openehr_rm_contributions`: copy
  `add_committer_ref_to_openehr_rm_contributions.rb` from the install
  generator's templates (`rails g openehr:install --skip` writes it and skips
  the files you already have), then `rails db:migrate`. Without it, commits
  keep working and record the committer's name only. A `/v1` client that sent
  a `composer` now gets it back from GET.

Semver: minor (expected; decided at the inventory). New optional keywords and
settings, a new optional migration; REST returns a `composer` key it used to
drop.
