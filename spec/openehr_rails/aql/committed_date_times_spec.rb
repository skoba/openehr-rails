# frozen_string_literal: true

require 'spec_helper'
require 'openehr'
require 'openehr/aql'
require 'openehr_rails'

# #92 (R-20261128-15): AQL receives a DV_DATE_TIME / DV_DATE as committed, not
# the normalized UTC instant, and openehr (>= 2.10.0) compares and orders it:
# by the written components, only those both sides have; offsets applied only
# when both sides have one; ORDER BY by earliest instant, the coarser value
# first on a tie. Each WHERE case runs on the value itself and on .../value,
# for an ELEMENT and for c/context/start_time.
# Plan: docs/design/92-aql-committed-date-times-plan.md section 4.
module CommittedDateTimesPaths
  ELEMENT = 'ev/data[at0001]/items[at0002]/value'
  START = 'c/context/start_time'
end

# rubocop:disable-next RSpec/DescribeClass -- the behavior spans RmObjectBuilder, the AQL adapter and openehr's engine
describe 'AQL on committed date-times (#92)' do
  let(:evaluation_id) { 'openEHR-EHR-EVALUATION.invented_dt.v1' }

  def canonical(value, type: 'DV_DATE_TIME', start: nil)
    hash = {
      '_type' => 'COMPOSITION',
      'archetype_node_id' => 'openEHR-EHR-COMPOSITION.invented_dt.v1',
      'archetype_details' => {
        '_type' => 'ARCHETYPED',
        'archetype_id' => { 'value' => 'openEHR-EHR-COMPOSITION.invented_dt.v1' },
        'template_id' => { 'value' => 'invented_dt' },
        'rm_version' => '1.0.4'
      },
      'content' => [
        {
          '_type' => 'EVALUATION',
          'archetype_node_id' => evaluation_id,
          'archetype_details' => {
            '_type' => 'ARCHETYPED',
            'archetype_id' => { 'value' => evaluation_id },
            'rm_version' => '1.0.4'
          },
          'data' => {
            '_type' => 'ITEM_TREE',
            'archetype_node_id' => 'at0001',
            'items' => [
              { 'archetype_node_id' => 'at0002', '_type' => 'ELEMENT',
                'value' => { '_type' => type, 'value' => value } }
            ]
          }
        }
      ]
    }
    hash['context'] = context(start) if start
    hash
  end

  def context(start)
    {
      '_type' => 'EVENT_CONTEXT',
      'start_time' => { '_type' => 'DV_DATE_TIME', 'value' => start },
      'setting' => {
        '_type' => 'DV_CODED_TEXT', 'value' => 'other care',
        'defining_code' => { 'terminology_id' => { 'value' => 'openehr' }, 'code_string' => '238' }
      }
    }
  end

  def commit(value, uid:, type: 'DV_DATE_TIME')
    OpenehrRails::Rm::CompositionCommitter.commit(canonical(value, type: type, start: value), uid: uid)
  end

  def commit_all(*values, type: 'DV_DATE_TIME')
    values.each_with_index { |value, i| commit(value, uid: "u-92-#{i}", type: type) }
  end

  def from
    "FROM EHR e CONTAINS COMPOSITION c CONTAINS EVALUATION ev[#{evaluation_id}]"
  end

  def rows(select, where: nil, order: nil)
    query = "SELECT #{select} #{from}"
    query += " WHERE #{where}" if where
    query += " ORDER BY #{order}" if order
    OpenehrRails::Aql::Executor.execute(query).rows
  end

  describe 'SELECT' do
    # bug: red before #92 (the normalized UTC instant came back).
    { CommittedDateTimesPaths::ELEMENT => 'an ELEMENT', CommittedDateTimesPaths::START => 'c/context/start_time' }.each do |path, label|
      it "returns #{label} committed to the day as written" do
        commit_all('2026-03-01')

        expect(rows("#{path}/value")).to eq([['2026-03-01']])
      end

      it "returns #{label} committed with an offset unchanged" do
        commit_all('2026-03-01T10:00:00+09:00')

        expect(rows("#{path}/value")).to eq([['2026-03-01T10:00:00+09:00']])
      end
    end

    it 'returns a DV_DATE committed to the month as written' do
      commit_all('2026-03', type: 'DV_DATE')

      expect(rows("#{CommittedDateTimesPaths::ELEMENT}/value")).to eq([['2026-03']])
    end
  end

  describe 'WHERE' do
    [CommittedDateTimesPaths::ELEMENT, CommittedDateTimesPaths::START].flat_map { |p| [p, "#{p}/value"] }.each do |path|
      context "with #{path}" do
        # bug: red before #92 (normalized to 2026-02-28T23:00:00Z, no match).
        it "matches 2026-03-01T08:00:00+09:00 with >= '2026-03-01'" do
          commit_all('2026-03-01T08:00:00+09:00')

          expect(rows('c/uid/value', where: "#{path} >= '2026-03-01'")).to eq([['u-92-0']])
        end

        # regression pin: both sides carry an offset, so they compare as instants.
        it "matches only the later instant with >= '2026-02-28T23:15:00Z'" do
          commit_all('2026-03-01T08:00:00+09:00', '2026-02-28T23:30:00Z')

          expect(rows('c/uid/value', where: "#{path} >= '2026-02-28T23:15:00Z'")).to eq([['u-92-1']])
        end

        # regression pin: green before #92 too (the day normalized to 2026-03-01T00:00:00Z).
        it "matches a day-precision 2026-03-01 with >= but not > '2026-03-01T00:00:00Z'" do
          commit_all('2026-03-01')

          expect(rows('c/uid/value', where: "#{path} >= '2026-03-01T00:00:00Z'")).to eq([['u-92-0']])
          expect(rows('c/uid/value', where: "#{path} > '2026-03-01T00:00:00Z'")).to eq([])
        end
      end
    end

    # regression pin: green before #92 too; a DV_DATE compares with a date-time literal by its date.
    it "matches a DV_DATE 2026-03-01 with >= but not > '2026-03-01T00:00:00Z'" do
      commit_all('2026-03-01', type: 'DV_DATE')

      expect(rows('c/uid/value', where: "#{CommittedDateTimesPaths::ELEMENT} >= '2026-03-01T00:00:00Z'")).to eq([['u-92-0']])
      expect(rows('c/uid/value', where: "#{CommittedDateTimesPaths::ELEMENT} > '2026-03-01T00:00:00Z'")).to eq([])
    end

    # enhancement (#92): openehr's ExecutionError for a literal that is not a
    # date or date-time comes through the Executor's existing error path.
    it 'refuses a literal that is not an ISO 8601 date or date-time' do
      commit_all('2026-03-01')

      expect { rows('c/uid/value', where: "#{CommittedDateTimesPaths::START}/value >= 'abc'") }
        .to raise_error(OpenehrRails::Aql::UnsupportedFeature, /not an ISO 8601 date or date-time/)
    end
  end

  describe 'ORDER BY' do
    # bug: red before #92 (the normalized strings came back).
    # Earliest instant first, the coarser value first on a tie.
    # 2026-02-28T23:00:00Z (+09:00 08:00) < 23:30Z < 2026-03-01 (day) < 2026-03-01T00:00:00Z.
    let(:values) { ['2026-03-01T00:00:00Z', '2026-02-28T23:30:00Z', '2026-03-01', '2026-03-01T08:00:00+09:00'] }
    let(:ascending) { ['2026-03-01T08:00:00+09:00', '2026-02-28T23:30:00Z', '2026-03-01', '2026-03-01T00:00:00Z'] }

    ["#{CommittedDateTimesPaths::ELEMENT}/value", "#{CommittedDateTimesPaths::START}/value"].each do |path|
      it "orders #{path} ascending and descending" do
        commit_all(*values)

        expect(rows(path, order: "#{path} ASC").flatten).to eq(ascending)
        expect(rows(path, order: "#{path} DESC").flatten).to eq(ascending.reverse)
      end
    end
  end
end
