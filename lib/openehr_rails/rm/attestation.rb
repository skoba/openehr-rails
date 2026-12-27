# frozen_string_literal: true

module OpenehrRails
  module Rm
    # An openEHR ATTESTATION of one version (#155): who attests, when, why,
    # and whether the attestation is still asked for (is_pending) or given.
    # A version committed by a proxy carries a pending one naming the party
    # expected to confirm; the version that confirms carries a completed one.
    # `proof` (a digital signature) and `items` (paths, NULL meaning the whole
    # composition) are columns the gem does not write yet.
    class Attestation < ActiveRecord::Base
      # Raised when an attestation is to be stored and the host has not added
      # the table. An attestation is never dropped silently.
      class TableMissing < StandardError
        def initialize
          super('the openehr_rm_attestations table is missing: add the add_openehr_rm_attestations ' \
                'migration (rails generate openehr:install copies it) and migrate')
        end
      end

      KEYS = %i[attester reason pending].freeze

      self.table_name = 'openehr_rm_attestations'

      belongs_to :version, class_name: 'OpenehrRails::Rm::Version', inverse_of: :attestations

      validates :time_committed, presence: true
      validates :is_pending, inclusion: { in: [true, false] }

      # The attester as a Party, checked before anything is stored.
      # +options+: attester: (a Party or a name, required), reason:, pending:.
      def self.attributes_for(options)
        options = options.to_h.symbolize_keys.assert_valid_keys(*KEYS)
        party = Party.wrap(options[:attester])
        raise ArgumentError, 'an attestation needs an attester' unless party
        raise TableMissing unless table_exists?

        { attester_name: party.name, attester_id: party.id, attester_namespace: party.namespace,
          reason: options[:reason], is_pending: options[:pending] ? true : false }
      end

      def attester
        Party.new(name: attester_name, id: attester_id, namespace: attester_namespace)
      end
    end
  end
end
