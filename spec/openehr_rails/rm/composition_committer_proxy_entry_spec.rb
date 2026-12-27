# frozen_string_literal: true

require 'spec_helper'
require 'openehr'
require 'openehr_rails'
require_relative '../storable_spec_model'

# #155 (plan docs/design/155-proxy-entry-attestation-plan.md): entry by proxy.
# A proxy commits an incomplete version whose composer is the responsible
# party, with a pending attestation; the responsible party confirms, which
# appends a complete version carrying a completed attestation.
describe OpenehrRails::Rm::CompositionCommitter do
  let(:ehr) { OpenehrRails::Rm::Ehr.find_or_create_by!(ehr_id: 'ehr-155-proxy') }
  let(:clerk) { OpenehrRails::Rm::Party.new(name: 'Clerk', id: 'staff-0001', namespace: 'staff') }
  let(:doctor) { OpenehrRails::Rm::Party.new(name: 'Doctor', id: 'staff-0002', namespace: 'staff') }
  let(:committer) { described_class }
  let(:version_class) { OpenehrRails::Rm::Version }

  def canonical(height: 170.0)
    BmiCalculation.new(height: height, composed_at: Time.utc(2026, 3, 1)).to_rm_composition.deep_stringify_keys
  end

  def commit(uid: SecureRandom.uuid, **options)
    committer.commit(canonical, uid: uid, ehr: ehr, **options)
  end

  def versions(uid)
    version_class.of_object(uid).to_a
  end

  describe 'lifecycle state on a commit' do
    # enhancement: red before #155 (no such keyword).
    it 'stores an incomplete version when asked to' do
      version = commit(lifecycle_state: :incomplete).version

      expect(version.lifecycle_state_code).to eq('553')
      expect(version).to be_incomplete
      expect(version).not_to be_complete
    end

    # regression pin: a commit without the keyword is complete, as before #155.
    it 'stores a complete version by default' do
      version = commit.version

      expect(version.lifecycle_state_code).to eq('532')
      expect(version).to be_complete
    end

    # enhancement: red before #155.
    it 'refuses a state it does not know, and deleted' do
      expect { commit(lifecycle_state: :draft) }.to raise_error(ArgumentError, /lifecycle_state/)
      expect { commit(lifecycle_state: :deleted) }.to raise_error(ArgumentError, /lifecycle_state/)
    end
  end

  describe 'Composition.complete' do
    # enhancement: red before #155 (no such scope).
    it 'leaves out a composition whose version is incomplete' do
      draft = commit(lifecycle_state: :incomplete)
      done = commit

      scope = OpenehrRails::Rm::Composition.where(id: [draft.id, done.id])
      expect(scope.complete).to contain_exactly(done)
    end
  end

  describe 'an attestation given on a commit' do
    # enhancement: red before #155 (no such keyword, no such table).
    it 'is stored on the version, pending, with the attester as a party' do
      composition = commit(committer: clerk, lifecycle_state: :incomplete,
                           attestation: { attester: doctor, reason: 'confirmation requested', pending: true })

      attestation = composition.version.attestations.sole
      expect(attestation).to have_attributes(attester_name: 'Doctor', attester_id: 'staff-0002',
                                             attester_namespace: 'staff', reason: 'confirmation requested',
                                             is_pending: true, proof: nil, items: nil)
      expect(attestation.time_committed).to be_within(5).of(Time.current)
      expect(attestation.attester).to have_attributes(name: 'Doctor', id: 'staff-0002', namespace: 'staff')
    end

    # enhancement: red before #155.
    it 'needs an attester, and takes no key it does not know' do
      expect { commit(attestation: { reason: 'x' }) }.to raise_error(ArgumentError, /attester/)
      expect { commit(attestation: { attester: doctor, signed: true }) }.to raise_error(ArgumentError)
    end

    # regression pin: no attestation given, none stored.
    it 'stores none when none is given' do
      expect(commit.version.attestations).to be_empty
    end

    context 'when the host has not added the attestation table' do
      before { allow(OpenehrRails::Rm::Attestation).to receive(:table_exists?).and_return(false) }

      # enhancement: red before #155. An attestation is not dropped silently.
      it 'raises, naming the migration, and stores no version' do
        uid = SecureRandom.uuid

        expect { commit(uid: uid, attestation: { attester: doctor }) }
          .to raise_error(OpenehrRails::Rm::Attestation::TableMissing, /add_openehr_rm_attestations/)
        expect(versions(uid)).to be_empty
      end

      # regression pin: a commit without an attestation does not need the table.
      it 'commits as before when no attestation is given' do
        expect(commit.version).to be_complete
      end
    end
  end

  describe 'CompositionCommitter.confirm' do
    let(:uid) { SecureRandom.uuid }

    before do
      commit(uid: uid, committer: clerk, lifecycle_state: :incomplete,
             attestation: { attester: doctor, reason: 'confirmation requested', pending: true })
    end

    # enhancement: red before #155 (no such method).
    it 'appends a complete version committed and attested by the confirming party' do
      confirmed = committer.confirm(uid: uid, attester: doctor, reason: 'confirmed')

      first, second = versions(uid)
      expect(versions(uid).size).to eq(2)
      expect(second.composition).to eq(confirmed)
      expect(second).to be_complete
      expect(second.contribution).to have_attributes(committer_name: 'Doctor', committer_id: 'staff-0002',
                                                     change_type_value: 'amendment')
      expect(second.attestations.sole).to have_attributes(attester_name: 'Doctor', reason: 'confirmed',
                                                          is_pending: false)
      expect(first.contribution.committer_name).to eq('Clerk')
      expect(OpenehrRails::Rm::Composition.latest.find_by!(uid: uid)).to eq(confirmed)
    end

    # enhancement: red before #155. The earlier version is not rewritten.
    it 'leaves the incomplete version and its pending attestation as they were' do
      committer.confirm(uid: uid, attester: doctor)

      first = versions(uid).first
      expect(first).to be_incomplete
      expect(first.attestations.sole.is_pending).to be(true)
    end

    # enhancement: red before #155.
    it 'keeps the content of the head when no composition is given' do
      before_confirm = OpenehrRails::Rm::Composition.latest.find_by!(uid: uid).to_canonical_hash

      expect(committer.confirm(uid: uid, attester: doctor).to_canonical_hash).to eq(before_confirm)
    end

    # enhancement: red before #155.
    it 'stores a corrected composition when one is given' do
      confirmed = committer.confirm(uid: uid, attester: doctor, composition: canonical(height: 171.5))

      expect(confirmed.data_values.pluck(:magnitude)).to include(171.5)
    end

    # enhancement: red before #155.
    it 'raises when the head is complete, or deleted' do
      committer.confirm(uid: uid, attester: doctor)
      expect { committer.confirm(uid: uid, attester: doctor) }
        .to raise_error(OpenehrRails::Rm::CompositionCommitter::NotIncomplete)

      committer.delete(uid: uid)
      expect { committer.confirm(uid: uid, attester: doctor) }
        .to raise_error(OpenehrRails::Rm::CompositionCommitter::NotIncomplete)
    end

    # enhancement: red before #155.
    it 'needs an attester' do
      expect { committer.confirm(uid: uid, attester: nil) }.to raise_error(ArgumentError, /attester/)
    end
  end

  describe 'the /v1 read by uid' do
    # regression pin: the head is returned as stored, whatever its state
    # (the controller reads Composition.latest, as before #155).
    it 'still finds an incomplete head through Composition.latest' do
      draft = commit(lifecycle_state: :incomplete)

      expect(OpenehrRails::Rm::Composition.latest.find_by(uid: draft.uid)).to eq(draft)
    end
  end

  describe 'the default read paths' do
    let(:uid) { SecureRandom.uuid }

    before { commit(uid: uid, committer: clerk, lifecycle_state: :incomplete) }

    def aql_uids
      rows = OpenehrRails::Aql::Executor.execute(
        "SELECT c/uid/value FROM EHR e[ehr_id/value='ehr-155-proxy'] CONTAINS COMPOSITION c"
      ).rows
      rows.flatten.map { |value| value.to_s.split('::').first }
    end

    # enhancement: red before #155 (an incomplete head was returned like any other).
    it 'leave an incomplete head out of AQL results until it is confirmed' do
      expect(aql_uids).not_to include(uid)

      committer.confirm(uid: uid, attester: doctor)

      expect(aql_uids).to include(uid)
    end
  end
end
