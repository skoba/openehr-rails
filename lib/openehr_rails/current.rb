# frozen_string_literal: true

require 'active_support/current_attributes'

module OpenehrRails
  # Per-request state (#151). `committer` is who the versions committed in
  # this request (or job) are recorded as having been committed by, for the
  # commits that have no argument to carry it: a scaffolded model's save
  # reaches the committer through a callback. A host sets it once per request
  # (`before_action { OpenehrRails::Current.committer = ... }`) with an
  # OpenehrRails::Rm::Party or a name; Rails resets it after each request and
  # each job. An explicit `committer:` keyword wins over it.
  class Current < ActiveSupport::CurrentAttributes
    attribute :committer
  end
end
