# frozen_string_literal: true

module OpenehrRails
  module Rm
    # One version of a VERSIONED_COMPOSITION (immutable-append): points at
    # the immutable composition graph snapshot for that version.
    class Version < ActiveRecord::Base
      self.table_name = 'openehr_rm_versions'

      LIFECYCLE_COMPLETE = '532'
      LIFECYCLE_INCOMPLETE = '553'
      LIFECYCLE_DELETED = '523'

      # The states a commit may ask for (#155), by the name a caller gives.
      # Deleted is not among them: a logical delete goes through
      # CompositionCommitter.delete.
      COMMIT_STATES = { complete: LIFECYCLE_COMPLETE, incomplete: LIFECYCLE_INCOMPLETE }.freeze

      belongs_to :composition, class_name: 'OpenehrRails::Rm::Composition',
                               inverse_of: :version
      belongs_to :contribution, class_name: 'OpenehrRails::Rm::Contribution',
                                optional: true, inverse_of: :versions
      # ATTESTATIONs of this version (#155): asked for (pending) or given.
      has_many :attestations, class_name: 'OpenehrRails::Rm::Attestation',
                              inverse_of: :version, dependent: nil

      validates :versioned_object_uid, presence: true
      validates :version_tree_id, presence: true,
                                  uniqueness: { scope: :versioned_object_uid }
      validates :lifecycle_state_code,
                inclusion: { in: [LIFECYCLE_COMPLETE, LIFECYCLE_INCOMPLETE, LIFECYCLE_DELETED] }

      before_validation { self.system_id ||= OpenehrRails.system_id }

      scope :of_object, ->(uid) { where(versioned_object_uid: uid).order(Arel.sql('CAST(version_tree_id AS INTEGER)')) }

      # The lifecycle_state code for a state given by name; nil is complete.
      def self.commit_state_code(state)
        COMMIT_STATES.fetch((state || :complete).to_sym) do
          raise ArgumentError, "lifecycle_state must be :complete or :incomplete, not #{state.inspect}"
        end
      end

      def complete?
        lifecycle_state_code == LIFECYCLE_COMPLETE
      end

      # A draft (#155): committed, and waiting to be confirmed.
      def incomplete?
        lifecycle_state_code == LIFECYCLE_INCOMPLETE
      end

      def deleted?
        lifecycle_state_code == LIFECYCLE_DELETED
      end

      def object_version_id
        "#{versioned_object_uid}::#{system_id}::#{version_tree_id}"
      end
    end
  end
end
