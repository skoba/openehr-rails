# frozen_string_literal: true

require 'spec_helper'
require 'openehr'
require 'openehr_rails'
require_relative '../storable_spec_model'
require_relative '../../../app/controllers/openehr_rails/application_controller'
require_relative '../../../app/controllers/openehr_rails/openehr_api/compositions_controller'

# #46, the rest of proposal 3 (plan docs/design/46-other-context-plan.md
# section 2, option A; R-20261129-3 item 1): the context's other_context is
# not stored yet, so a commit carrying it is refused, naming the path,
# instead of being answered 201 and silently dropped. Storing it is a later,
# separate Issue (#141).
describe OpenehrRails::Rm::CompositionCommitter do
  let(:ehr) { OpenehrRails::Rm::Ehr.find_or_create_by!(ehr_id: 'ehr-46') }
  let(:setting) do
    { '_type' => 'DV_CODED_TEXT', 'value' => 'other care',
      'defining_code' => { '_type' => 'CODE_PHRASE', 'terminology_id' => { 'value' => 'openehr' },
                           'code_string' => '238' } }
  end
  let(:other_context) do
    { '_type' => 'ITEM_TREE', 'archetype_node_id' => 'at0001', 'name' => { 'value' => 'Tree' },
      'items' => [{ '_type' => 'ELEMENT', 'archetype_node_id' => 'at0002', 'name' => { 'value' => 'Note' },
                    'value' => { '_type' => 'DV_TEXT', 'value' => 'invented note' } }] }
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

  # enhancement: red before (201 path: committed, other_context dropped).
  it 'refuses a commit whose context has other_context, naming the path' do
    expect { commit(canonical(other: other_context)) }
      .to raise_error(OpenehrRails::Rm::UnsupportedAttributes, %r{/context/other_context})
    expect(OpenehrRails::Rm::Composition.count).to eq(0)
  end

  # enhancement: the refusal says the value is not stored, so the sender knows what to drop.
  it 'says the path is not stored yet, in the message and in paths' do
    expect { commit(canonical(other: other_context)) }.to raise_error(OpenehrRails::Rm::UnsupportedAttributes) { |e|
      expect(e.paths).to eq(['/context/other_context'])
      expect(e.message).to eq('not stored yet: /context/other_context; commit without it')
    }
  end

  # enhancement: an update (a new version of a stored composition) is refused the same way.
  it 'refuses a new version carrying other_context, and keeps the head' do
    uid = SecureRandom.uuid
    commit(canonical, uid: uid)

    expect { commit(canonical(other: other_context), uid: uid) }.to raise_error(OpenehrRails::Rm::UnsupportedAttributes)
    expect(OpenehrRails::Rm::Composition.where(uid: uid).count).to eq(1)
  end

  # regression pin: a context without other_context commits as before.
  it 'accepts a context without other_context' do
    expect { commit(canonical) }.not_to raise_error
  end

  # regression pin: a logical delete re-commits the stored head and is not checked (#121's rule).
  it 'does not check a deleting commit' do
    expect do
      described_class.new(canonical(other: other_context), uid: SecureRandom.uuid, ehr: ehr).commit(deleting: true)
    end.not_to raise_error
  end

  # regression pin: a scaffold record (Storable) writes no other_context and saves as before.
  it 'leaves a scaffold record alone' do
    record = BmiCalculation.create!(height: 170.0, composed_at: Time.utc(2026, 3, 1))

    expect(record.rm_graph).to be_present
    expect(record.rm_graph.to_canonical_hash['context']).not_to have_key('other_context')
  end

  # enhancement: /v1 answers it with 422, as it does MissingRequiredAttributes.
  it 'is answered with 422 by the /v1 COMPOSITION endpoint' do
    handlers = OpenehrRails::OpenehrApi::CompositionsController.rescue_handlers.to_h

    expect(handlers['OpenehrRails::Rm::UnsupportedAttributes']).to eq(:render_invalid)
  end
end
