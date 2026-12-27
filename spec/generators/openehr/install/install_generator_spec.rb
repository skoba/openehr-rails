# frozen_string_literal: true

require 'spec_helper'
require 'generators/openehr/install/install_generator'

describe Openehr::Generators::InstallGenerator do
  destination File.expand_path('../../../../../tmp', __FILE__)

  before(:each) do
    prepare_destination
    FileUtils.mkdir_p(File.join(destination_root, 'config'))
    File.write(File.join(destination_root, 'config/routes.rb'),
               "Rails.application.routes.draw do\nend\n")
    run_generator
  end

  it 'creates the OpenehrTemplate registry model' do
    expect(file('app/models/openehr_template.rb'))
      .to contain('include OpenehrRails::TemplateRegistry')
  end

  it 'creates the openehr_templates migration' do
    expect(migration_file('db/migrate/create_openehr_templates.rb'))
      .to contain('create_table :openehr_templates')
    expect(migration_file('db/migrate/create_openehr_templates.rb'))
      .to contain(/ActiveRecord::Migration\[\d+\.\d+\]/)
  end

  it 'creates RM persistence migrations' do
    expect(migration_file('db/migrate/create_openehr_ehrs.rb'))
      .to contain('create_table :openehr_ehrs')
    expect(migration_file('db/migrate/create_openehr_rm_storage.rb'))
      .to contain('create_table :openehr_rm_compositions')
    expect(migration_file('db/migrate/create_openehr_rm_versioning.rb'))
      .to contain('create_table :openehr_rm_versions')
  end

  # enhancement (#151): the committer's id and namespace columns.
  it 'creates the migration that adds the committer id columns' do
    expect(migration_file('db/migrate/add_committer_ref_to_openehr_rm_contributions.rb'))
      .to contain('add_column :openehr_rm_contributions, :committer_id, :string')
  end

  # enhancement (#155): the attestation table.
  it 'creates the migration that adds the attestation table' do
    expect(migration_file('db/migrate/add_openehr_rm_attestations.rb'))
      .to contain('create_table :openehr_rm_attestations')
  end

  it 'creates the initializer' do
    expect(file('config/initializers/openehr.rb'))
      .to contain("require 'openehr_rails'")
    expect(file('config/initializers/openehr.rb'))
      .to contain('rm_persistence_enabled')
    expect(file('config/initializers/openehr.rb'))
      .to contain('OpenehrRails.authenticate_with')
  end

  it 'creates the operational template directory' do
    expect(file('app/templates/operational')).to exist
  end

  it 'mounts the admin engine' do
    expect(file('config/routes.rb'))
      .to contain("mount OpenehrRails::Engine => '/openehr'")
  end
end
