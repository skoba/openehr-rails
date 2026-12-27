# ATTESTATIONs of a version (#155): who attests (a party: name, id, namespace),
# when, why, and whether the attestation is still asked for (is_pending) or
# given. proof and items are reserved: the gem does not write them yet.
class AddOpenehrRmAttestations < ActiveRecord::Migration[<%= ActiveRecord::VERSION::STRING.split('.')[0..1].join('.') %>]
  def change
    create_table :openehr_rm_attestations do |t|
      t.references :version, null: false
      t.string :attester_name
      t.string :attester_id
      t.string :attester_namespace
      t.datetime :time_committed, null: false
      t.string :reason
      t.boolean :is_pending, null: false, default: false
      t.text :proof
      t.json :items
      t.timestamps
    end
    add_index :openehr_rm_attestations, [:attester_namespace, :attester_id, :is_pending],
              name: 'index_openehr_rm_attestations_on_attester'
  end
end
