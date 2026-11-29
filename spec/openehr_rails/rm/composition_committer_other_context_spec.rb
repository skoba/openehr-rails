# frozen_string_literal: true

require 'spec_helper'
require 'openehr'
require 'openehr/aql'
require 'openehr_rails'
require_relative '../storable_spec_model'
require_relative '../../../app/controllers/openehr_rails/application_controller'
require_relative '../../../app/controllers/openehr_rails/openehr_api/compositions_controller'

# #141 stage 1 (plan docs/design/141-other-context-storage-plan.md sections
# 2-5; R-20261129-6): the context's other_context is stored as a node subtree
# (no migration) and read back through REST, to_rm and the data values'
# paths. #46's refusal (PR #142) is lifted. Stage 2 (R-20261129-13): AQL
# reaches paths into it, on openehr 2.12.0 and later.
describe OpenehrRails::Rm::CompositionCommitter do
  let(:ehr) { OpenehrRails::Rm::Ehr.find_or_create_by!(ehr_id: 'ehr-141') }
  let(:setting) do
    { '_type' => 'DV_CODED_TEXT', 'value' => 'other care',
      'defining_code' => { '_type' => 'CODE_PHRASE', 'terminology_id' => { 'value' => 'openehr' },
                           'code_string' => '238' } }
  end
  let(:other_context) do
    { '_type' => 'ITEM_TREE', 'archetype_node_id' => 'at0001',
      'name' => { '_type' => 'DV_TEXT', 'value' => 'Tree' },
      'items' => [
        { '_type' => 'ELEMENT', 'archetype_node_id' => 'at0002',
          'name' => { '_type' => 'DV_TEXT', 'value' => 'Note' },
          'value' => { '_type' => 'DV_TEXT', 'value' => 'invented note' } },
        { '_type' => 'CLUSTER', 'archetype_node_id' => 'at0003',
          'name' => { '_type' => 'DV_TEXT', 'value' => 'Group' },
          'items' => [
            { '_type' => 'ELEMENT', 'archetype_node_id' => 'at0004',
              'name' => { '_type' => 'DV_TEXT', 'value' => 'Inner' },
              'value' => { '_type' => 'DV_TEXT', 'value' => 'invented inner' } }
          ] }
      ] }
  end

  def canonical(other: nil)
    hash = BmiCalculation.new(height: 170.0, composed_at: Time.utc(2026, 3, 1)).to_rm_composition.deep_stringify_keys
    hash['context'] = { '_type' => 'EVENT_CONTEXT', 'setting' => setting,
                        'start_time' => { '_type' => 'DV_DATE_TIME', 'value' => '2026-03-01T09:30:00+09:00' } }
    hash['context']['other_context'] = other if other
    hash
  end

  def commit(hash, uid: SecureRandom.uuid)
    described_class.commit(hash, uid: uid, ehr: ehr)
  end

  # enhancement: red before #141 (UnsupportedAttributes; 422 on /v1).
  it 'accepts a commit whose context has other_context' do
    expect { commit(canonical(other: other_context)) }.not_to raise_error
  end

  # enhancement: red before #141 (refused; before #46, dropped).
  it 'returns other_context in the canonical JSON as committed' do
    returned = commit(canonical(other: other_context)).to_canonical_hash

    expect(returned.dig('context', 'other_context')).to eq(other_context)
  end

  # enhancement: red before #141.
  it 'rebuilds other_context through to_rm' do
    tree = commit(canonical(other: other_context)).to_rm.context.other_context

    expect(tree).to be_a(OpenEHR::RM::DataStructures::ItemStructure::ItemTree)
    expect(tree.archetype_node_id).to eq('at0001')
    expect(tree.items.map { |item| item.name.value }).to eq(%w[Note Group])
    expect(tree.items.first.value.value).to eq('invented note')
    expect(tree.items.last.items.first.value.value).to eq('invented inner')
  end

  # enhancement: red before #141. The data values carry their RM paths.
  it 'stores the data values under /context/other_context paths' do
    commit(canonical(other: other_context))

    expect(OpenehrRails::Rm::DataValue.at_path('/context/other_context[at0001]/items[at0002]/value').count).to eq(1)
    expect(OpenehrRails::Rm::DataValue
      .at_path('/context/other_context[at0001]/items[at0003]/items[at0004]/value').count).to eq(1)
  end

  # enhancement: red before #141. A new version carries its own other_context.
  it 'returns the new other_context after an update' do
    uid = SecureRandom.uuid
    commit(canonical(other: other_context), uid: uid)
    changed = other_context.deep_dup
    changed['items'][0]['value']['value'] = 'changed note'
    head = commit(canonical(other: changed), uid: uid)

    expect(head.to_canonical_hash.dig('context', 'other_context', 'items', 0, 'value', 'value')).to eq('changed note')
  end

  # regression pin: other_context's nodes stay out of content.
  it 'keeps other_context out of the content nodes' do
    composition = commit(canonical(other: other_context))

    expect(composition.content_nodes.map(&:rm_attribute_name).uniq).to eq(['content'])
    expect(composition.to_canonical_hash['content']).to eq(canonical['content'])
  end

  # regression pin: a context without other_context reads back without the key.
  it 'returns no other_context key when none was committed' do
    expect(commit(canonical).to_canonical_hash['context']).not_to have_key('other_context')
  end

  # regression pin: a logical delete re-commits the stored head, other_context included.
  it 'keeps other_context through a logical delete' do
    uid = SecureRandom.uuid
    commit(canonical(other: other_context), uid: uid)
    deleted = described_class.delete(uid: uid, ehr: ehr)

    expect(deleted.to_canonical_hash.dig('context', 'other_context')).to eq(other_context)
  end

  # regression pin: a scaffold record (Storable) writes no other_context and saves as before.
  it 'leaves a scaffold record alone' do
    record = BmiCalculation.create!(height: 170.0, composed_at: Time.utc(2026, 3, 1))

    expect(record.rm_graph.to_canonical_hash['context']).not_to have_key('other_context')
  end

  # #141 stage 2 (R-20261129-13): AQL navigates other_context once openehr
  # does (2.12.0). Replaces stage 1's UnsupportedFeature pin.
  describe 'AQL into other_context' do
    let(:from) { 'FROM EHR e CONTAINS COMPOSITION c' }

    def rows(aql)
      OpenehrRails::Aql::Executor.execute(aql).rows
    end

    before do
      commit(canonical(other: other_context))
      commit(canonical)
    end

    # enhancement: red before #141 stage 2 (UnsupportedFeature).
    it 'SELECTs an ELEMENT value in other_context' do
      result = rows("SELECT c/context/other_context[at0001]/items[at0002]/value/value #{from}")

      expect(result).to contain_exactly(['invented note'], [nil])
    end

    # enhancement: red before #141 stage 2 (UnsupportedFeature).
    it 'SELECTs an ELEMENT value under a CLUSTER in other_context' do
      path = 'c/context/other_context[at0001]/items[at0003]/items[at0004]/value/value'

      expect(rows("SELECT #{path} #{from}")).to contain_exactly(['invented inner'], [nil])
    end

    # enhancement: red before #141 stage 2 (UnsupportedFeature).
    it 'matches an other_context value in WHERE' do
      path = 'c/context/other_context[at0001]/items[at0002]/value/value'
      result = rows("SELECT #{path} #{from} WHERE #{path} = 'invented note'")

      expect(result).to eq([['invented note']])
    end
  end

  # R-20261129-6 answer 3: the class and its 422 handler stay; nothing is refused now.
  describe OpenehrRails::Rm::UnsupportedAttributes do
    # enhancement: red before #141 (raised for other_context).
    it 'refuses nothing' do
      expect { described_class.check!(canonical(other: other_context)) }.not_to raise_error
    end

    # regression pin: the exception keeps its shape for hosts that rescue it.
    it 'keeps paths and its message' do
      error = described_class.new(['/context/x'])

      expect([error.paths, error.message]).to eq([['/context/x'], 'not stored yet: /context/x; commit without it'])
    end

    # regression pin: /v1 still answers it with 422.
    it 'is still answered with 422 by the /v1 COMPOSITION endpoint' do
      handlers = OpenehrRails::OpenehrApi::CompositionsController.rescue_handlers.to_h

      expect(handlers['OpenehrRails::Rm::UnsupportedAttributes']).to eq(:render_invalid)
    end
  end
end
