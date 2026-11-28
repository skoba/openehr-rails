# frozen_string_literal: true

module OpenehrRails
  # The DV_TIME value a scaffolded model writes (#137). A time column holds a
  # Time on Active Record's placeholder date (2000-01-01); the DV_TIME is its
  # time of day only: hh:mm:ss, the fraction when there is one, and the offset
  # when it is not UTC. Active Record reads a time without an offset as UTC,
  # so a UTC Time cannot say whether an offset was given, and none is written.
  # A String (a string column, or a value not yet cast) is written as given.
  module DvTimeValue
    module_function

    def call(value)
      return value.to_s unless value.respond_to?(:strftime)

      clock = value.strftime('%H:%M:%S')
      clock += value.strftime('.%N').sub(/0+\z/, '') unless value.subsec.zero?
      value.utc_offset.zero? ? clock : clock + value.strftime('%:z')
    end
  end
end
