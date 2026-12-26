# frozen_string_literal: true

require 'spec_helper'
require 'openehr'
require 'openehr_rails'
require_relative '../storable_spec_model'

# #151 (plan docs/design/151-committer-composer-plan.md 3.3): a committed
# COMPOSITION.composer is stored (name in composer_name, the party as
# committed in the row's `extra`; no migration) and returned by REST and
# to_rm. A composition committed without one is neither refused nor filled in
# (that question is #128).
describe OpenehrRails::Rm::CompositionCommitter do
  let(:ehr) { OpenehrRails::Rm::Ehr.find_or_create_by!(ehr_id: 'ehr-151-composer') }
  let(:composer) do
    { '_type' => 'PARTY_IDENTIFIED', 'name' => 'Dr. Composer',
      'external_ref' => { '_type' => 'PARTY_REF', 'namespace' => 'staff', 'type' => 'PERSON',
                          'id' => { '_type' => 'GENERIC_ID', 'value' => 'staff-0001', 'scheme' => 'staff' } } }
  end

  def canonical(composer: nil)
    hash = BmiCalculation.new(height: 170.0, composed_at: Time.utc(2026, 3, 1)).to_rm_composition.deep_stringify_keys
    hash['composer'] = composer if composer
    hash
  end

  def commit(hash)
    described_class.commit(hash, uid: SecureRandom.uuid, ehr: ehr)
  end

  describe 'a committed composer' do
    # enhancement: red before #151 (composer_name stayed nil).
    it 'stores the name in composer_name' do
      expect(commit(canonical(composer: composer)).reload.composer_name).to eq('Dr. Composer')
    end

    # enhancement: red before #151 (REST returned no composer).
    it 'is returned by REST as committed' do
      expect(commit(canonical(composer: composer)).reload.to_canonical_hash['composer']).to eq(composer)
    end

    # enhancement: red before #151 (to_rm gave the configured default name).
    it 'is rebuilt by to_rm with its name and external reference' do
      party = commit(canonical(composer: composer)).reload.to_rm.composer

      expect([party.name, party.external_ref.namespace, party.external_ref.type, party.external_ref.id.value])
        .to eq(['Dr. Composer', 'staff', 'PERSON', 'staff-0001'])
    end

    # enhancement: red before #151.
    it 'is returned when it carries a name only' do
      name_only = { '_type' => 'PARTY_IDENTIFIED', 'name' => 'Dr. Name Only' }
      composition = commit(canonical(composer: name_only)).reload

      expect([composition.to_canonical_hash['composer'], composition.to_rm.composer.name])
        .to eq([name_only, 'Dr. Name Only'])
    end
  end

  describe 'a composition committed without a composer' do
    # regression pin: REST writes no composer it was not given.
    it 'returns no composer through REST, and keeps the column nil' do
      composition = commit(canonical).reload

      expect([composition.to_canonical_hash.key?('composer'), composition.composer_name]).to eq([false, nil])
    end

    # regression pin: to_rm falls back to the configured default.
    it 'rebuilds the configured default through to_rm' do
      expect(commit(canonical).reload.to_rm.composer.name).to eq(OpenehrRails.default_composer_name)
    end
  end
end
