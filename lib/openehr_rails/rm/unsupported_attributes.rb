# frozen_string_literal: true

module OpenehrRails
  module Rm
    # Raised when a commit carries an attribute openEHR-Rails does not store
    # yet, so that the value is refused instead of being dropped (#46). The
    # message names each path; /v1 answers it with 422, as it does
    # MissingRequiredAttributes.
    #
    # It refused the context's other_context until #141 stored it
    # (docs/design/141-other-context-storage-plan.md section 4; R-20261129-6
    # answer 3). It refuses nothing now. The class, +check!+ and /v1's 422
    # handler stay for hosts that rescue it, and for the next attribute that
    # is not stored.
    class UnsupportedAttributes < StandardError
      attr_reader :paths

      def self.check!(_canonical_hash)
        nil
      end

      def initialize(paths)
        @paths = paths
        super("not stored yet: #{paths.join(', ')}; commit without it")
      end
    end
  end
end
