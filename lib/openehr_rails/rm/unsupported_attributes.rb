# frozen_string_literal: true

module OpenehrRails
  module Rm
    # Raised when a commit carries an attribute openEHR-Rails does not store
    # yet, so that the value is refused instead of being dropped (#46). The
    # message names each path; /v1 answers it with 422, as it does
    # MissingRequiredAttributes.
    #
    # Only the context's other_context for now (plan
    # docs/design/46-other-context-plan.md section 2, option A). Remove it
    # from +check!+ in the PR that stores and reads it back (#141).
    class UnsupportedAttributes < StandardError
      attr_reader :paths

      def self.check!(canonical_hash)
        context = canonical_hash['context']
        return unless context.is_a?(Hash) && !context['other_context'].nil?

        raise new(['/context/other_context'])
      end

      def initialize(paths)
        @paths = paths
        super("not stored yet: #{paths.join(', ')}; commit without it")
      end
    end
  end
end
