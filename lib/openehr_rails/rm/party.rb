# frozen_string_literal: true

module OpenehrRails
  module Rm
    # Who composed or committed something (#151): the name the person had at
    # the time and, optionally, the id the host knows them by with the
    # namespace that id belongs to (openEHR PARTY_IDENTIFIED: name, and
    # external_ref's id and namespace). The gem records what it is given; it
    # does not look one up from the other, and it holds no table of people.
    class Party
      DEFAULT_NAMESPACE = 'local'

      attr_reader :name, :id, :namespace

      # A Party as it is, a String as a name only, nil as nil.
      def self.wrap(value)
        case value
        when nil, Party then value
        when String then new(name: value)
        else raise ArgumentError, "not a party: #{value.inspect} (give an OpenehrRails::Rm::Party or a name)"
        end
      end

      def initialize(name: nil, id: nil, namespace: nil)
        @name = name.to_s.strip.presence
        @id = id.to_s.strip.presence
        raise ArgumentError, 'a party needs a name or an id' unless @name || @id

        @namespace = (namespace.to_s.strip.presence || DEFAULT_NAMESPACE if @id)
      end
    end
  end
end
