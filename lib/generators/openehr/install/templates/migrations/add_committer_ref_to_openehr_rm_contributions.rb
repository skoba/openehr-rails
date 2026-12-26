# Who committed a version, by id (#151): the committer's id as the host knows
# it, and the namespace that id belongs to. The name stays in committer_name.
class AddCommitterRefToOpenehrRmContributions < ActiveRecord::Migration[<%= ActiveRecord::VERSION::STRING.split('.')[0..1].join('.') %>]
  def change
    add_column :openehr_rm_contributions, :committer_id, :string
    add_column :openehr_rm_contributions, :committer_namespace, :string
    add_index :openehr_rm_contributions, [:committer_namespace, :committer_id],
              name: 'index_openehr_rm_contributions_on_committer'
  end
end
