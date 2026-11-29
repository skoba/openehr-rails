# frozen_string_literal: true

require 'spec_helper'
require 'openehr'
require 'openehr/aql'
require 'openehr_rails'

# #137 (R-20261129-2 item 2): a DV_TIME keeps the string it was committed
# with -- offset, precision and fraction included -- through REST, to_rm and
# AQL, as DV_DATE (#109) and DV_DATE_TIME (#63) already do. The string lives
# in the row's text_value (no new column, no migration); time_value stays.
# rubocop:disable-next RSpec/DescribeClass -- the behavior spans GraphBuilder, DvTime, RmObjectBuilder and the AQL adapter
describe 'DV_TIME original value (#137)' do
  let(:evaluation_id) { 'openEHR-EHR-EVALUATION.invented_dt.v1' }

  def canonical_with(value)
    {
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
                'value' => { '_type' => 'DV_TIME', 'value' => value } }
            ]
          }
        }
      ]
    }
  end

  def committed(value)
    OpenehrRails::Rm::CompositionCommitter.commit(canonical_with(value), uid: "u-137-#{value}")
  end

  def canonical_value(composition)
    composition.to_canonical_hash.dig('content', 0, 'data', 'items', 0, 'value', 'value')
  end

  def aql_values
    OpenehrRails::Aql::Executor.execute(
      'SELECT ev/data[at0001]/items[at0002]/value/value ' \
      "FROM EHR e CONTAINS COMPOSITION c CONTAINS EVALUATION ev[#{evaluation_id}]"
    ).rows.flatten
  end

  # bug: red before #137 (01:30:00, 10:30:00, 10:30:00, 10:00:00, 10:30:15).
  %w[10:30:00+09:00 10:30:00Z 10:30 10 10:30:15.5].each do |original|
    context "with #{original}" do
      it 'serializes it back to canonical JSON unchanged' do
        expect(canonical_value(committed(original))).to eq(original)
      end

      it 'rebuilds it unchanged in to_rm' do
        expect(committed(original).to_rm.content.first.data.items.first.value.value).to eq(original)
      end

      it 'answers AQL SELECT with it unchanged' do
        committed(original)

        expect(aql_values).to eq([original])
      end
    end
  end

  # regression pin: a full time without an offset was already kept.
  it 'keeps 10:30:00 as it was' do
    expect(canonical_value(committed('10:30:00'))).to eq('10:30:00')
  end

  # regression pin: a row written before #137 has no text_value and reads back
  # from time_value as hh:mm:ss.
  it 'serializes a row written before #137 (no text_value) from time_value' do
    composition = committed('10:30:00')
    composition.data_values.where(rm_type: 'DV_TIME').update_all(text_value: nil) # rubocop:disable Rails/SkipsModelValidations -- recreates a pre-#137 row

    expect(canonical_value(composition.reload)).to eq('10:30:00')
    expect(composition.to_rm.content.first.data.items.first.value.value).to eq('10:30:00')
  end
end
