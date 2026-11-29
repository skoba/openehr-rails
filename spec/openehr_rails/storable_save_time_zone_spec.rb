# frozen_string_literal: true

require 'spec_helper'
require 'openehr'
require 'openehr_rails'
require_relative 'storable_spec_model'

# #139 (R-20261129-2 item 4): a scaffolded record writes its save time
# (composed_at) into HISTORY.origin, EVENT.time and the context's start_time
# in the host's Time.zone, with its offset. No setting is added: a host that
# has not set a time zone (UTC, or no Time.zone) gets UTC, as before.
# AQL SELECT returns the same string once #92 hands AQL the committed value.
describe OpenehrRails::Storable do
  let(:saved_at) { Time.utc(2026, 3, 1, 0, 30) }
  let(:record) { BmiCalculation.create!(height: 170.0, composed_at: saved_at) }

  def written_times(record)
    hash = record.rm_graph.to_canonical_hash
    history = hash.dig('content', 0, 'data')
    {
      origin: history.dig('origin', 'value'),
      time: history.dig('events', 0, 'time', 'value'),
      start_time: hash.dig('context', 'start_time', 'value'),
      cached_time: record.rm_composition.dig('content', 0, 'data', 'events', 0, 'time', 'value')
    }
  end

  # enhancement: red before #139 (2026-03-01T00:30:00Z everywhere).
  it 'writes the save time in the host Time.zone, with its offset' do
    Time.use_zone('Tokyo') do
      expect(written_times(record).values.uniq).to eq(['2026-03-01T09:30:00+09:00'])
    end
  end

  # regression pin: a host whose time zone is UTC writes UTC, as before.
  it 'writes UTC when the host Time.zone is UTC' do
    Time.use_zone('UTC') do
      expect(written_times(record).values.uniq).to eq(['2026-03-01T00:30:00Z'])
    end
  end

  # regression pin: no Time.zone at all (outside Rails) writes UTC, as before.
  it 'writes UTC when no Time.zone is set' do
    Time.use_zone(nil) do
      expect(written_times(record).values.uniq).to eq(['2026-03-01T00:30:00Z'])
    end
  end

  # regression pin: the ordering column holds the same instant either way.
  it 'keeps the same instant in context_start_time' do
    Time.use_zone('Tokyo') do
      expect(record.rm_graph.context_start_time).to eq(saved_at)
    end
  end
end
