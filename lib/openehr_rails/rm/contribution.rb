# frozen_string_literal: true

module OpenehrRails
  module Rm
    # Change-set audit record (openEHR CONTRIBUTION + AUDIT_DETAILS
    # flattened): who committed which kind of change, when.
    class Contribution < ActiveRecord::Base
      self.table_name = 'openehr_rm_contributions'

      CHANGE_TYPES = {
        'creation' => '249',
        'amendment' => '250',
        'modification' => '251',
        'deleted' => '523'
      }.freeze

      belongs_to :ehr, class_name: 'OpenehrRails::Rm::Ehr', optional: true
      has_many :versions, class_name: 'OpenehrRails::Rm::Version',
                          foreign_key: :contribution_id, inverse_of: :contribution,
                          dependent: nil

      validates :uid, presence: true
      validates :time_committed, presence: true
      validates :change_type_code, presence: true
      validates :change_type_value, inclusion: { in: CHANGE_TYPES.keys }

      # +committer+: an OpenehrRails::Rm::Party or a name (#151); nil falls
      # back to OpenehrRails::Current.committer, then to the configured
      # default name (the behaviour before #151).
      def self.record!(change_type, ehr: nil, description: nil, committer: nil)
        create!(
          uid: SecureRandom.uuid,
          ehr: ehr,
          system_id: OpenehrRails.system_id,
          time_committed: Time.current,
          change_type_value: change_type,
          change_type_code: CHANGE_TYPES.fetch(change_type),
          description: description,
          **committer_attributes(committer)
        )
      end

      # The committer's columns. The id and its namespace are written only
      # where the table has the columns (added by a migration with #151), so a
      # host that has not migrated yet keeps committing, with the name only.
      def self.committer_attributes(committer)
        party = Party.wrap(committer || OpenehrRails::Current.committer)
        return { committer_name: OpenehrRails.default_composer_name } unless party

        attributes = { committer_name: party.name }
        attributes.merge!(committer_id: party.id, committer_namespace: party.namespace) if party.id && (%w[committer_id committer_namespace] - column_names).empty?
        attributes
      end
    end
  end
end
