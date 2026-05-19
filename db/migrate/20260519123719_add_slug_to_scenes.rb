class AddSlugToScenes < ActiveRecord::Migration[8.1]
  def change
    add_column :scenes, :slug, :string
    add_index  :scenes, [ :campaign_id, :slug ], unique: true,
               name: "index_scenes_on_campaign_id_and_slug"

    reversible do |dir|
      dir.up do
        execute <<~SQL.squish
          UPDATE scenes
          SET    slug = regexp_replace(lower(title), '[^a-z0-9]+', '-', 'g')
          WHERE  slug IS NULL
        SQL
        # Ensure uniqueness within campaign by appending -2, -3 if needed.
        # No collisions are expected in the Phandalin seed, so this is a safety net.
        execute <<~SQL.squish
          WITH ranked AS (
            SELECT id, slug,
                   row_number() OVER (PARTITION BY campaign_id, slug ORDER BY id) AS rn
            FROM scenes
          )
          UPDATE scenes
          SET    slug = scenes.slug || '-' || ranked.rn
          FROM   ranked
          WHERE  scenes.id = ranked.id AND ranked.rn > 1
        SQL
        change_column_null :scenes, :slug, false
      end
    end
  end
end
