# frozen_string_literal: true

require 'spec_helper'
require 'openehr'
require 'openehr_rails'
require_relative '../storable_spec_model'
require_relative '../../../app/controllers/openehr_rails/application_controller'
require_relative '../../../app/controllers/openehr_rails/openehr_api/compositions_controller'

# #151 (plan docs/design/151-committer-composer-plan.md 3.1, 3.2, 3.4): who
# commits a version is given per commit -- by keyword, or through
# OpenehrRails::Current for a save that has no argument to carry it -- and
# recorded on the version's Contribution: the name in committer_name, the id
# and its namespace in committer_id / committer_namespace.
describe OpenehrRails::Rm::Contribution do
  let(:ehr) { OpenehrRails::Rm::Ehr.find_or_create_by!(ehr_id: 'ehr-151-committer') }
  let(:alice) { OpenehrRails::Rm::Party.new(name: 'Alice', id: 'staff-0001', namespace: 'staff') }
  let(:bob) { OpenehrRails::Rm::Party.new(name: 'Bob', id: 'staff-0002', namespace: 'staff') }

  def canonical
    BmiCalculation.new(height: 170.0, composed_at: Time.utc(2026, 3, 1)).to_rm_composition.deep_stringify_keys
  end

  def commit(uid: SecureRandom.uuid, **options)
    OpenehrRails::Rm::CompositionCommitter.commit(canonical, uid: uid, ehr: ehr, **options)
  end

  def audit(composition)
    contribution = composition.version.contribution
    [contribution.committer_name, contribution.committer_id, contribution.committer_namespace]
  end

  after { OpenehrRails::Current.reset }

  describe 'given by keyword' do
    # enhancement: red before #151 (no such keyword).
    it 'is recorded on a creation, with its id and namespace' do
      expect(audit(commit(committer: alice))).to eq(%w[Alice staff-0001 staff])
    end

    # enhancement: red before #151.
    it 'keeps two committers apart on two versions of one composition' do
      uid = SecureRandom.uuid
      first = commit(uid: uid, committer: alice)
      second = commit(uid: uid, committer: bob)

      expect([audit(first), audit(second)]).to eq([%w[Alice staff-0001 staff], %w[Bob staff-0002 staff]])
    end

    # enhancement: red before #151.
    it 'is recorded on a logical delete' do
      uid = SecureRandom.uuid
      commit(uid: uid, committer: alice)
      deleted = OpenehrRails::Rm::CompositionCommitter.delete(uid: uid, committer: bob)

      expect([deleted.version.contribution.change_type_value, audit(deleted)])
        .to eq(['deleted', %w[Bob staff-0002 staff]])
    end

    # enhancement: red before #151.
    it 'accepts a plain String as a name only' do
      expect(audit(commit(committer: 'Carol'))).to eq(['Carol', nil, nil])
    end

    # enhancement: red before #151.
    it 'records the description of the commit' do
      composition = commit(committer: alice, description: 'corrected the height')

      expect(composition.version.contribution.description).to eq('corrected the height')
    end
  end

  describe 'given through OpenehrRails::Current' do
    # enhancement: red before #151 (no OpenehrRails::Current).
    it 'is used by a commit that names no committer' do
      OpenehrRails::Current.committer = alice

      expect(audit(commit)).to eq(%w[Alice staff-0001 staff])
    end

    # enhancement: red before #151: a scaffold record's save has no argument.
    it "is used by a scaffold record's save" do
      OpenehrRails::Current.committer = bob
      record = BmiCalculation.create!(height: 170.0, composed_at: Time.utc(2026, 3, 1))

      expect(audit(record.rm_graph)).to eq(%w[Bob staff-0002 staff])
    end

    # enhancement: red before #151.
    it 'gives way to the keyword' do
      OpenehrRails::Current.committer = alice

      expect(audit(commit(committer: bob))).to eq(%w[Bob staff-0002 staff])
    end
  end

  describe 'not given' do
    # regression pin: as before #151.
    it 'records the configured default name and no id' do
      expect(audit(commit)).to eq([OpenehrRails.default_composer_name, nil, nil])
    end
  end

  describe 'a database without the committer_id columns (a host that has not migrated)' do
    before { allow(OpenehrRails::Rm::Contribution).to receive(:column_names).and_return(%w[committer_name]) }

    # enhancement: red before #151.
    it 'still commits, with the name only' do
      contribution = OpenehrRails::Rm::Contribution.committer_attributes(alice)

      expect(contribution).to eq(committer_name: 'Alice')
    end
  end

  describe 'OpenehrRails.resolve_committer on /v1' do
    let(:controller) { OpenehrRails::OpenehrApi::CompositionsController.new }

    after { OpenehrRails.resolve_committer = nil }

    # enhancement: red before #151 (no such setting).
    it 'runs in the controller and gives the committer of the request' do
      OpenehrRails.resolve_committer = -> { OpenehrRails::Rm::Party.new(name: self.class.name.demodulize, id: 'c-1') }

      expect(controller.send(:committer)).to have_attributes(name: 'CompositionsController', id: 'c-1')
    end

    # regression pin: unset, the endpoint names no committer.
    it 'gives nil when unset' do
      expect(controller.send(:committer)).to be_nil
    end
  end

  describe 'OpenehrRails::Rm::Party' do
    it 'refuses a party with neither a name nor an id' do
      expect { OpenehrRails::Rm::Party.new(name: ' ') }.to raise_error(ArgumentError)
    end

    it 'defaults the namespace of an id to local' do
      expect(OpenehrRails::Rm::Party.new(name: 'A', id: '1').namespace).to eq('local')
    end
  end
end
