# v2 Phase 9.3 — Scene transitions implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement narrator-driven automatic scene transitions for the gygaxagain v2 Rails play surface, closing Phase 9 blocker [#16](https://github.com/barriault/2dnd/gygaxagain/issues/16) and the related 2026-05-16 scene-boundary hallucination finding.

**Spec:** [`docs/superpowers/specs/2026-05-19-v2-phase-9-3-scene-transitions-design.md`](../specs/2026-05-19-v2-phase-9-3-scene-transitions-design.md).

**Architecture:** Narrator emits a `[[scene:<slug>]]` marker on player-declared movement. A post-processor in `NarrationJob` resolves the marker, creates a `scene_transition` event on the outgoing scene, enqueues a per-visit `SceneAuditJob`, and broadcasts a Turbo redirect to the incoming scene's URL. The play surface auto-resumes campaigns to the last-played or start scene; the scene picker and "Move to next scene" buttons go away.

**Tech stack:** Rails 8.1, ViewComponent, Hotwire/Turbo Streams, ActiveJob (Async in dev/test), Devise auth, RSpec + FactoryBot, Postgres + jsonb. Tailwind for any UI changes. Phase 5 ViewModel + `not_to_leak` asymmetry matcher infrastructure.

---

## Task ordering and dependencies

```
Task 1 (Scene#slug) ──┬─→ Task 5 (ManifestSceneViewModel) ──→ Task 6 (SceneManifest)
                      │                                              │
                      └────────────────────────────────────────────→ Task 8 (PromptBuilder manifest)
Task 2 (start_scene_id)──→ Task 15 (CampaignsController auto-resume)
                       └─→ Task 16 (admin campaign form)
Task 3 (SceneAudit per-visit) ──→ Task 12 (SceneAuditJob rewrite) ──→ Task 13 (NarrationJob hook)
Task 4 (seed update) — independent, runs after 1+2
Task 7 (SystemPrompt discipline) — independent
Task 9 (revisit_framing) ──→ Task 14 (ScenesController revisit)
Task 10 (TransitionMarkerParser) ──→ Task 11 (SceneTransitionService) ──→ Task 13 (NarrationJob hook)
Task 17 (admin scene slug form) — independent after Task 1
Task 18, 19 (UI removal) — independent
Task 20 (integration spec) — last, integrates everything
Task 21 (Reset scoped to current visit) — depends on the visit helpers from Task 12; can run anytime after Task 12
```

Each task is self-contained and ends with a commit.

---

## Task 1: Add `Scene#slug` (campaign-scoped, derived from title)

**Files:**
- Create: `db/migrate/<ts>_add_slug_to_scenes.rb`
- Modify: `app/models/scene.rb`
- Modify: `spec/factories/scenes.rb`
- Test: `spec/models/scene_spec.rb`

- [ ] **Step 1: Generate the migration**

```bash
bin/rails g migration AddSlugToScenes
```

Replace the generated migration body with:

```ruby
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
```

- [ ] **Step 2: Run the migration**

```bash
bin/rails db:migrate
```

Expected: migration runs cleanly. The Phandalin seed scenes get slugs like `cemetery-tomb-approach`, `entrance-hall`, etc.

- [ ] **Step 3: Write the failing scene-model spec**

Append to `spec/models/scene_spec.rb` (create file if missing):

```ruby
require "rails_helper"

RSpec.describe Scene, type: :model do
  describe "slug" do
    let(:campaign) { create(:campaign) }

    it "auto-derives slug from title on create" do
      scene = campaign.scenes.create!(title: "Cemetery & Tomb Approach")
      expect(scene.slug).to eq("cemetery-tomb-approach")
    end

    it "leaves a manually set slug alone" do
      scene = campaign.scenes.create!(title: "Cemetery", slug: "graveyard")
      expect(scene.slug).to eq("graveyard")
    end

    it "suffixes a numeric counter on collision within a campaign" do
      campaign.scenes.create!(title: "Hidden Passage")
      second = campaign.scenes.create!(title: "Hidden Passage")
      expect(second.slug).to eq("hidden-passage-2")
    end

    it "allows the same slug across different campaigns" do
      other = create(:campaign)
      a = campaign.scenes.create!(title: "Cemetery")
      b = other.scenes.create!(title: "Cemetery")
      expect(a.slug).to eq("cemetery")
      expect(b.slug).to eq("cemetery")
    end
  end
end
```

- [ ] **Step 4: Run the spec; verify it fails**

```bash
bundle exec rspec spec/models/scene_spec.rb -fd
```

Expected: all four examples FAIL — slug is `nil`, no autoderivation logic in place.

- [ ] **Step 5: Implement slug autoderivation in `Scene`**

Edit `app/models/scene.rb` — add `before_validation` and `derive_slug` private method:

```ruby
class Scene < ApplicationRecord
  belongs_to :campaign
  has_many :events, dependent: :destroy
  has_many :llm_calls, dependent: :nullify
  has_many :scene_secrets, dependent: :destroy
  has_one :audit, class_name: "SceneAudit", dependent: :destroy

  acts_as_list scope: :campaign

  before_validation :derive_slug, on: :create

  validates :title, presence: true, length: { maximum: 100 }
  validates :slug,  presence: true,
                    uniqueness: { scope: :campaign_id },
                    format: { with: /\A[a-z0-9-]+\z/, message: "must be lowercase letters, digits, and dashes" }

  def closed?
    closed_at.present?
  end

  private

  def derive_slug
    return if slug.present?
    base = title.to_s.parameterize
    candidate = base
    n = 1
    while campaign.scenes.where.not(id: id).exists?(slug: candidate)
      n += 1
      candidate = "#{base}-#{n}"
    end
    self.slug = candidate
  end
end
```

- [ ] **Step 6: Run the spec; verify it passes**

```bash
bundle exec rspec spec/models/scene_spec.rb -fd
```

Expected: all four examples PASS.

- [ ] **Step 7: Update the scene factory so other specs continue to produce valid scenes**

Edit `spec/factories/scenes.rb` — add a `slug` to the factory (auto-derived, but explicit avoids ordering issues in specs that build scenes without saving):

```ruby
FactoryBot.define do
  factory :scene do
    campaign
    sequence(:title) { |n| "Scene #{n}" }
    summary { "A short scene summary." }
    # slug auto-derives from title via before_validation
  end
end
```

(No change needed — the existing factory triggers `before_validation` on save. This step is a no-op confirmation. If a spec exists that builds without saving, that spec will need to manually set `slug`.)

- [ ] **Step 8: Run the full model spec suite**

```bash
bundle exec rspec spec/models/ -fd
```

Expected: PASS. Any spec that previously called `Scene.create!` without slug succeeds via autoderivation.

- [ ] **Step 9: Commit**

```bash
git add db/migrate db/schema.rb app/models/scene.rb spec/models/scene_spec.rb
git commit -m "$(cat <<'EOF'
Add Scene#slug for transition marker resolution

Campaign-scoped unique slug auto-derived from title on create. Marker
lookups in NarrationJob's post-processor will resolve [[scene:<slug>]]
against this column. Existing rows backfilled from title.parameterize
with -2 suffix on collision.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 2: Add `Campaign#start_scene_id`

**Files:**
- Create: `db/migrate/<ts>_add_start_scene_id_to_campaigns.rb`
- Modify: `app/models/campaign.rb`
- Test: `spec/models/campaign_spec.rb`

- [ ] **Step 1: Generate the migration**

```bash
bin/rails g migration AddStartSceneIdToCampaigns
```

Replace body:

```ruby
class AddStartSceneIdToCampaigns < ActiveRecord::Migration[8.1]
  def change
    add_reference :campaigns, :start_scene,
                  null: true,
                  foreign_key: { to_table: :scenes, on_delete: :nullify }
  end
end
```

- [ ] **Step 2: Run the migration**

```bash
bin/rails db:migrate
```

- [ ] **Step 3: Write the failing campaign-model spec**

Append to `spec/models/campaign_spec.rb` (create if missing):

```ruby
require "rails_helper"

RSpec.describe Campaign, type: :model do
  describe "start_scene association" do
    let(:campaign) { create(:campaign) }
    let(:scene)    { create(:scene, campaign:) }

    it "is optional" do
      expect(campaign).to be_valid
      expect(campaign.start_scene).to be_nil
    end

    it "accepts a scene belonging to this campaign" do
      campaign.update!(start_scene: scene)
      expect(campaign.reload.start_scene).to eq(scene)
    end

    it "rejects a scene from a different campaign" do
      other_scene = create(:scene, campaign: create(:campaign))
      campaign.start_scene = other_scene
      expect(campaign).not_to be_valid
      expect(campaign.errors[:start_scene]).to include("must belong to this campaign")
    end

    it "nullifies on scene destroy" do
      campaign.update!(start_scene: scene)
      scene.destroy
      expect(campaign.reload.start_scene_id).to be_nil
    end
  end
end
```

- [ ] **Step 4: Run the spec; verify it fails**

```bash
bundle exec rspec spec/models/campaign_spec.rb -fd
```

Expected: the cross-campaign rejection example FAILS (no validation in place yet); others may pass on the association alone.

- [ ] **Step 5: Implement the association and validation in `Campaign`**

Edit `app/models/campaign.rb` — add `belongs_to :start_scene` (optional) and a custom validation:

```ruby
class Campaign < ApplicationRecord
  belongs_to :user
  belongs_to :main_character, class_name: "PlayerCharacter", optional: true
  belongs_to :start_scene,    class_name: "Scene",           optional: true
  has_many :llm_calls, dependent: :destroy
  has_many :factions,  dependent: :destroy
  has_many :npcs,      dependent: :destroy
  has_many :player_characters, dependent: :destroy
  has_many :scenes, dependent: :destroy
  has_many :scene_audits, through: :scenes, source: :audit

  validates :name, presence: true,
                   length: { maximum: 100 },
                   uniqueness: { scope: :user_id, case_sensitive: false }

  validates :chaos_factor, presence: true,
                           numericality: { only_integer: true,
                                           greater_than_or_equal_to: 1,
                                           less_than_or_equal_to: 9 }

  validate :start_scene_belongs_to_self

  private

  def start_scene_belongs_to_self
    return if start_scene.nil?
    return if start_scene.campaign_id == id
    errors.add(:start_scene, "must belong to this campaign")
  end
end
```

- [ ] **Step 6: Run the spec; verify it passes**

```bash
bundle exec rspec spec/models/campaign_spec.rb -fd
```

Expected: all four examples PASS.

- [ ] **Step 7: Commit**

```bash
git add db/migrate db/schema.rb app/models/campaign.rb spec/models/campaign_spec.rb
git commit -m "$(cat <<'EOF'
Add Campaign#start_scene_id for play-surface auto-resume

Nullable FK to scenes; nullify on scene destroy. Custom validation
ensures the referenced scene belongs to this campaign. CampaignsController
will read this to redirect into the start scene when no transitions
have happened yet.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 3: Per-visit `SceneAudit` schema

**Files:**
- Create: `db/migrate/<ts>_make_scene_audits_per_visit.rb`
- Modify: `app/models/scene_audit.rb`
- Test: `spec/models/scene_audit_spec.rb`

- [ ] **Step 1: Generate the migration**

```bash
bin/rails g migration MakeSceneAuditsPerVisit
```

Replace body:

```ruby
class MakeSceneAuditsPerVisit < ActiveRecord::Migration[8.1]
  def change
    add_reference :scene_audits, :scene_transition_event,
                  null: true,
                  foreign_key: { to_table: :events, on_delete: :nullify }

    remove_index :scene_audits, :scene_id
    add_index :scene_audits, [ :scene_id, :created_at ]
    add_index :scene_audits, :scene_transition_event_id,
              unique: true, where: "scene_transition_event_id IS NOT NULL",
              name: "index_scene_audits_on_transition_event_id_unique"
  end
end
```

- [ ] **Step 2: Run the migration**

```bash
bin/rails db:migrate
```

- [ ] **Step 3: Write the failing audit-model spec**

Append to `spec/models/scene_audit_spec.rb` (create if missing):

```ruby
require "rails_helper"

RSpec.describe SceneAudit, type: :model do
  describe "per-visit scoping" do
    let(:scene) { create(:scene) }

    it "allows multiple audits per scene when each references a different transition event" do
      t1 = create(:event, :scene_transition, scene:,
                  payload: { "from_scene_id" => scene.id, "to_scene_id" => 999 })
      t2 = create(:event, :scene_transition, scene:,
                  payload: { "from_scene_id" => scene.id, "to_scene_id" => 999 })

      create(:scene_audit, scene:, scene_transition_event: t1)
      expect {
        create(:scene_audit, scene:, scene_transition_event: t2)
      }.not_to raise_error
    end

    it "rejects two audits sharing the same scene_transition_event" do
      t1 = create(:event, :scene_transition, scene:,
                  payload: { "from_scene_id" => scene.id, "to_scene_id" => 999 })

      create(:scene_audit, scene:, scene_transition_event: t1)
      expect {
        create(:scene_audit, scene:, scene_transition_event: t1)
      }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end
end
```

- [ ] **Step 4: Run the spec; verify it fails**

```bash
bundle exec rspec spec/models/scene_audit_spec.rb -fd
```

Expected: the "allows multiple audits per scene" example may FAIL because the model still has `validates :scene_id, uniqueness: true`.

- [ ] **Step 5: Remove the model-level uniqueness constraint**

Edit `app/models/scene_audit.rb`:

```ruby
class SceneAudit < ApplicationRecord
  belongs_to :scene
  belongs_to :llm_call
  belongs_to :scene_transition_event, class_name: "Event", optional: true

  VERDICTS = %w[pass concerns fail].freeze

  validates :verdict, presence: true, inclusion: { in: VERDICTS }
end
```

(Removes `validates :scene_id, uniqueness: true`. The new unique index on `scene_transition_event_id` is the per-visit guarantee.)

- [ ] **Step 6: Run the spec; verify it passes**

```bash
bundle exec rspec spec/models/scene_audit_spec.rb -fd
```

Expected: both examples PASS.

- [ ] **Step 7: Update the scene_audit factory to support the new FK in transition specs**

Edit `spec/factories/scene_audits.rb` — add an optional association (the factory already builds without it; this just makes the association explicit when needed). Add this line right after `association :llm_call, factory: :llm_call`:

```ruby
    scene_transition_event { nil }
```

- [ ] **Step 8: Commit**

```bash
git add db/migrate db/schema.rb app/models/scene_audit.rb spec/models/scene_audit_spec.rb spec/factories/scene_audits.rb
git commit -m "$(cat <<'EOF'
Make scene_audits per-visit (link via scene_transition event FK)

Drops the unique constraint on scene_id, adds nullable FK to events,
and a partial unique index on scene_transition_event_id. A scene can
now have multiple audits — one per visit. Legacy admin-triggered
audits (none in production yet) sit with NULL transition_event_id.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 4: Update the Phandalin seed for slugs and `start_scene_id`

**Files:**
- Modify: `db/seeds.rb`

- [ ] **Step 1: Read the seed file and locate scene-creation calls**

```bash
grep -n "scene\|Scene" db/seeds.rb | head -40
```

The seed creates scenes via `campaign.scenes.find_or_create_by!(...)`. After Task 1 the `before_validation` hook auto-derives slugs, so existing seed code already produces valid slugs.

- [ ] **Step 2: Edit the seed to set `start_scene_id` on the campaign**

Find the line at the end of the seed where the campaign is saved, and add a line **after** all scenes have been created. The exact location depends on the seed's structure — look for where the campaign and all its scenes are finished being set up. Insert:

```ruby
# Phase 9.3: set the start scene for auto-resume on the play surface.
first_scene = campaign.scenes.order(:position).first
campaign.update!(start_scene: first_scene) if first_scene && campaign.start_scene_id.nil?
```

- [ ] **Step 3: Re-run the seed and verify slugs and start_scene_id are populated**

```bash
bin/rails db:seed
bin/rails runner 'c = Campaign.first; puts "start_scene: #{c.start_scene&.title} / #{c.start_scene&.slug}"; c.scenes.order(:position).each { |s| puts "#{s.position}: #{s.title} → #{s.slug}" }'
```

Expected output: every scene has a slug; campaign.start_scene matches scene at position 1.

- [ ] **Step 4: Commit**

```bash
git add db/seeds.rb
git commit -m "$(cat <<'EOF'
Phandalin seed: set campaign start_scene to position 1 scene

Phase 9.3 introduces Campaign#start_scene_id for auto-resume on the
play surface. The seed sets it to the lowest-position scene so playing
the seeded Phandalin campaign Just Works.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 5: `Narrator::ManifestSceneViewModel` (player-facing only)

**Files:**
- Create: `app/view_models/narrator/manifest_scene_view_model.rb`
- Test: `spec/view_models/narrator/manifest_scene_view_model_spec.rb`

- [ ] **Step 1: Write the failing spec with asymmetry assertions**

Create `spec/view_models/narrator/manifest_scene_view_model_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Narrator::ManifestSceneViewModel, type: :view_model do
  let(:scene) { create(:scene, title: "Entrance Hall", summary: "The antechamber inside the tomb.") }

  before { create(:scene_secret, scene:, label: "Encounter", content: "2 skeletons rush") }

  it "exposes slug, title, summary, and position" do
    vm = described_class.new(scene)
    expect(vm.slug).to eq(scene.slug)
    expect(vm.title).to eq("Entrance Hall")
    expect(vm.summary).to eq("The antechamber inside the tomb.")
    expect(vm.position).to eq(scene.position)
  end

  it "does not expose scene_secrets (structural)" do
    expect(described_class).not_to expose_attrs_via(:scene_secrets)
  end

  it "does not leak scene secrets (dynamic)" do
    vm = described_class.new(scene)
    expect(vm).not_to leak_secrets_of(scene)
  end
end
```

- [ ] **Step 2: Run the spec; verify it fails**

```bash
bundle exec rspec spec/view_models/narrator/manifest_scene_view_model_spec.rb -fd
```

Expected: NameError or NoMethodError — class doesn't exist yet.

- [ ] **Step 3: Implement `Narrator::ManifestSceneViewModel`**

Create `app/view_models/narrator/manifest_scene_view_model.rb`:

```ruby
module Narrator
  # Player-facing snapshot of a scene used in the campaign-wide manifest
  # the narrator sees alongside the current scene's full briefing. This
  # view model intentionally exposes NO scene_secrets — non-current scenes'
  # hidden state is never in the narrator's prompt.
  class ManifestSceneViewModel < ApplicationViewModel
    expose :slug
    expose :title
    expose :summary
    expose :position
  end
end
```

- [ ] **Step 4: Run the spec; verify it passes**

```bash
bundle exec rspec spec/view_models/narrator/manifest_scene_view_model_spec.rb -fd
```

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add app/view_models/narrator/manifest_scene_view_model.rb spec/view_models/narrator/manifest_scene_view_model_spec.rb
git commit -m "$(cat <<'EOF'
Add Narrator::ManifestSceneViewModel (player-facing scene snapshot)

Used by Narrator::SceneManifest to give the narrator a campaign-wide
geography list without exposing other scenes' secrets. Asymmetry
guarded by not_to_leak and expose_attrs_via matchers.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 6: `Narrator::SceneManifest` builder

**Files:**
- Create: `app/lib/narrator/scene_manifest.rb`
- Test: `spec/lib/narrator/scene_manifest_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/lib/narrator/scene_manifest_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Narrator::SceneManifest do
  let(:campaign) { create(:campaign) }
  let!(:cemetery)     { create(:scene, campaign:, title: "Cemetery & Tomb Approach", summary: "A weathered path.", position: 1) }
  let!(:entrance)     { create(:scene, campaign:, title: "Entrance Hall", summary: "Sarcophagi line three walls.", position: 2) }
  let!(:office)       { create(:scene, campaign:, title: "Office of Records", summary: "Shelves of ledgers.", position: 3) }
  let!(:cemetery_secret) { create(:scene_secret, scene: cemetery, label: "Hidden", content: "ghost weeps at midnight") }

  describe ".text_for" do
    subject(:text) { described_class.text_for(campaign) }

    it "lists every scene in position order" do
      expect(text).to match(/Cemetery & Tomb Approach.*Entrance Hall.*Office of Records/m)
    end

    it "includes each scene's slug as a [[scene:<slug>]] marker example" do
      expect(text).to include("[[scene:cemetery-tomb-approach]]")
      expect(text).to include("[[scene:entrance-hall]]")
      expect(text).to include("[[scene:office-of-records]]")
    end

    it "includes each scene's summary" do
      expect(text).to include("A weathered path.")
      expect(text).to include("Sarcophagi line three walls.")
    end

    it "does not leak any scene's secrets" do
      expect(text).not_to leak_secrets_of(cemetery)
    end

    it "renders an empty manifest gracefully when the campaign has no scenes" do
      empty_campaign = create(:campaign)
      expect(described_class.text_for(empty_campaign)).to include("(no scenes defined yet)")
    end
  end
end
```

- [ ] **Step 2: Run the spec; verify it fails**

```bash
bundle exec rspec spec/lib/narrator/scene_manifest_spec.rb -fd
```

Expected: NameError — class doesn't exist.

- [ ] **Step 3: Implement `Narrator::SceneManifest`**

Create `app/lib/narrator/scene_manifest.rb`:

```ruby
module Narrator
  # Builds the campaign-wide "geography" block injected into the narrator's
  # system prompt. Each entry is one scene's player-facing slug + title +
  # one-line spatial blurb. Secrets are NEVER included — non-current scenes
  # contribute only player-visible data to the prompt.
  class SceneManifest
    HEADER = <<~TXT.freeze
      # Campaign scenes (geography)

      Each entry is a known location in this campaign. You may transition the party
      to one of these by emitting `[[scene:<slug>]]` at the END of your response and
      stopping. Only emit a marker when the player has just declared movement to a
      matching location. See "Scene boundaries" in the system prompt for full rules.

    TXT

    def self.text_for(campaign)
      new(campaign).text
    end

    def initialize(campaign)
      @campaign = campaign
    end

    def text
      return HEADER + "(no scenes defined yet)" if scenes.empty?
      HEADER + scenes.map { |vm| line(vm) }.join("\n")
    end

    private

    attr_reader :campaign

    def scenes
      @scenes ||= campaign.scenes.order(:position).map { Narrator::ManifestSceneViewModel.new(_1) }
    end

    def line(vm)
      blurb = vm.summary.to_s.strip.presence || "(no summary)"
      "- `[[scene:#{vm.slug}]]` #{vm.title} — #{blurb}"
    end
  end
end
```

- [ ] **Step 4: Run the spec; verify it passes**

```bash
bundle exec rspec spec/lib/narrator/scene_manifest_spec.rb -fd
```

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add app/lib/narrator/scene_manifest.rb spec/lib/narrator/scene_manifest_spec.rb
git commit -m "$(cat <<'EOF'
Add Narrator::SceneManifest — campaign-wide geography block

Renders one line per scene with slug, title, and player-facing summary.
Secrets are never included; asymmetry asserted via not_to_leak. This
text gets injected into the narrator's system prompt by PromptBuilder.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 7: System-prompt scene-boundary discipline

**Files:**
- Modify: `app/lib/narrator/system_prompt.rb`
- Test: `spec/lib/narrator/system_prompt_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/lib/narrator/system_prompt_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Narrator::SystemPrompt do
  subject(:text) { described_class.text }

  it "includes the scene-boundary section" do
    expect(text).to include("# Scene boundaries")
  end

  it "instructs the narrator to emit a [[scene:<slug>]] marker on declared movement" do
    expect(text).to include("[[scene:<slug>]]")
  end

  it "instructs the narrator to stop after the marker without describing the new location" do
    expect(text).to match(/Do not describe the new location/i)
  end

  it "instructs the narrator to refuse out-of-manifest movement" do
    expect(text).to match(/set up the scene in admin/i)
  end

  it "forbids narrator-initiated transitions" do
    expect(text).to match(/only emit a marker when the player has just declared movement/i)
  end
end
```

- [ ] **Step 2: Run the spec; verify it fails**

```bash
bundle exec rspec spec/lib/narrator/system_prompt_spec.rb -fd
```

Expected: all FAIL — discipline section doesn't exist yet.

- [ ] **Step 3: Append the scene-boundary section to `Narrator::SystemPrompt::TEXT`**

Edit `app/lib/narrator/system_prompt.rb`. Insert this section between the existing `# The asymmetry contract` section and `# Resolution discipline`:

```
      # Scene boundaries

      Each turn you are briefed on one current scene only. Other scenes in the
      campaign are listed in the "Campaign scenes (geography)" section with their
      player-facing blurbs only; you do not have those scenes' secrets.

      When the player declares movement to a location matching a manifest entry,
      narrate the moment of departure briefly (one or two sentences at most —
      "you turn and head down the corridor toward the entrance hall"), then emit
      `[[scene:<slug>]]` on its own line at the end of your response and stop.
      Do not describe the new location. The next turn will brief you on the new
      scene's source material.

      When the player declares movement to a location not in the manifest, stop
      and write a single line: "(I don't have source material for that location
      yet — set up the scene in admin and we'll continue.)" Do not emit a marker.
      Do not invent the location's contents.

      Only emit a marker when the player has just declared movement. Do not push
      pace, do not railroad. Otherwise narrate normally without emitting a marker.

```

(Indent matches the existing TEXT heredoc style — leading spaces are stripped by `<<~`.)

- [ ] **Step 4: Run the spec; verify it passes**

```bash
bundle exec rspec spec/lib/narrator/system_prompt_spec.rb -fd
```

Expected: all five examples PASS.

- [ ] **Step 5: Commit**

```bash
git add app/lib/narrator/system_prompt.rb spec/lib/narrator/system_prompt_spec.rb
git commit -m "$(cat <<'EOF'
Add scene-boundary discipline to narrator system prompt

Narrator emits [[scene:<slug>]] on player-declared movement to known
scenes, stops before describing the new location, refuses out-of-
manifest movement. Pairs with PromptBuilder's manifest injection
(next task) to fix both the no-transition gap (#16) and the
2026-05-16 scene-boundary hallucination finding.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 8: Inject scene manifest into `Narrator::PromptBuilder`

**Files:**
- Modify: `app/lib/narrator/prompt_builder.rb`
- Test: `spec/lib/narrator/prompt_builder_spec.rb`

- [ ] **Step 1: Write the failing spec (extend existing prompt_builder_spec)**

Add to `spec/lib/narrator/prompt_builder_spec.rb` — pick an appropriate describe block ("framing" or similar). Add:

```ruby
  describe "scene manifest in framing prompts" do
    let(:campaign) { create(:campaign) }
    let!(:current_scene) { create(:scene, campaign:, title: "Cemetery", summary: "A weathered path.", position: 1) }
    let!(:other_scene)   { create(:scene, campaign:, title: "Entrance Hall", summary: "Sarcophagi.",      position: 2) }

    it "includes the other scene's slug as a transition marker example" do
      prompt = described_class.framing(scene: current_scene)
      system_text = prompt.to_call_kwargs[:system].map { _1[:text] }.join("\n\n")
      expect(system_text).to include("[[scene:entrance-hall]]")
      expect(system_text).to include("Entrance Hall")
    end

    it "includes the current scene in the manifest as well (for self-target detection)" do
      prompt = described_class.framing(scene: current_scene)
      system_text = prompt.to_call_kwargs[:system].map { _1[:text] }.join("\n\n")
      expect(system_text).to include("[[scene:cemetery]]")
    end
  end
```

- [ ] **Step 2: Run the spec; verify it fails**

```bash
bundle exec rspec spec/lib/narrator/prompt_builder_spec.rb -e "scene manifest" -fd
```

Expected: FAIL — manifest not injected.

- [ ] **Step 3: Inject the manifest into `build_system_blocks`**

Edit `app/lib/narrator/prompt_builder.rb` — modify `build_system_blocks` to add a fourth block:

```ruby
    def build_system_blocks
      [
        { type: "text", text: discipline_text },
        { type: "text", text: campaign_text },
        { type: "text", text: scene_text },
        { type: "text", text: manifest_text }
      ]
    end

    # ... existing methods ...

    def manifest_text
      Narrator::SceneManifest.text_for(campaign)
    end
```

(Add `manifest_text` as a private method below `scene_text`.)

- [ ] **Step 4: Update cache breakpoints to account for the new system block**

Still in `prompt_builder.rb` — modify `build_cache_breakpoints`:

```ruby
    def build_cache_breakpoints(msgs)
      bps = [ 0, 1, 2, 3 ]
      assistant_count = msgs.count { _1[:role] == "assistant" }
      bps << -2 if assistant_count >= 1
      bps
    end
```

(Was `[ 0, 1, 2 ]` for the three existing system blocks; now `[ 0, 1, 2, 3 ]` covers the four.)

- [ ] **Step 5: Run the spec; verify it passes**

```bash
bundle exec rspec spec/lib/narrator/prompt_builder_spec.rb -fd
```

Expected: new examples PASS; existing examples remain green.

- [ ] **Step 6: Commit**

```bash
git add app/lib/narrator/prompt_builder.rb spec/lib/narrator/prompt_builder_spec.rb
git commit -m "$(cat <<'EOF'
Inject Narrator::SceneManifest into PromptBuilder system blocks

Adds a fourth system block carrying the campaign's scene geography
(titles + slugs + player-facing summaries). Cache breakpoint indices
adjusted from [0,1,2] to [0,1,2,3] to cover the new block.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 9: Add `Narrator::PromptBuilder.revisit_framing`

**Files:**
- Modify: `app/lib/narrator/prompt_builder.rb`
- Test: `spec/lib/narrator/prompt_builder_spec.rb`

- [ ] **Step 1: Write the failing spec**

Add to `spec/lib/narrator/prompt_builder_spec.rb`:

```ruby
  describe ".revisit_framing" do
    let(:campaign) { create(:campaign) }
    let!(:pc) { create(:player_character, campaign:, name: "Aragorn", role: "pc").tap { campaign.update!(main_character: _1) } }
    let(:scene) { create(:scene, campaign:, title: "Entrance Hall") }

    it "returns a prompt whose current-user message acknowledges return" do
      prompt = described_class.revisit_framing(scene: scene)
      msgs = prompt.to_call_kwargs[:messages]
      user_msg = msgs.last
      expect(user_msg[:role]).to eq("user")
      expect(user_msg[:content]).to match(/return.*Entrance Hall/i)
    end

    it "includes the scene's full briefing (secrets) in the system blocks" do
      create(:scene_secret, scene:, label: "Hidden", content: "trapped chest")
      prompt = described_class.revisit_framing(scene: scene)
      system_text = prompt.to_call_kwargs[:system].map { _1[:text] }.join("\n\n")
      expect(system_text).to include("trapped chest")
    end
  end
```

- [ ] **Step 2: Run the spec; verify it fails**

```bash
bundle exec rspec spec/lib/narrator/prompt_builder_spec.rb -e "revisit_framing" -fd
```

Expected: NoMethodError — `revisit_framing` not defined.

- [ ] **Step 3: Implement `.revisit_framing`**

Edit `app/lib/narrator/prompt_builder.rb` — add the class method below `.framing`:

```ruby
    def self.revisit_framing(scene:)
      new(scene:, kind: :revisit_framing).build
    end
```

Then update `current_user_message` to handle the new kind:

```ruby
    def current_user_message
      case kind
      when :framing
        { role: "user", content: "[Scene start] What does #{main_character_name} do?" }
      when :revisit_framing
        { role: "user", content: "[Scene re-entry] The party returns to #{scene.title}. Briefly re-establish the location given the prior events on this scene, then ask what #{main_character_name} does." }
      when :resolution
        { role: "user", content: "[Turn #{turn_number}]\n" + format_declarations(current_turn_declarations) }
      when :continuation
        roll = latest_roll
        pc_name = roll.pc&.name || "Unknown PC"
        line = "#{pc_name} rolled #{roll.payload['expression']} = #{roll.payload['result']}"
        line += " (#{roll.payload['reason']})" if roll.payload["reason"].present?
        { role: "user", content: line + "." }
      end
    end
```

- [ ] **Step 4: Run the spec; verify it passes**

```bash
bundle exec rspec spec/lib/narrator/prompt_builder_spec.rb -fd
```

Expected: all examples PASS.

- [ ] **Step 5: Wire `NarrationJob` to dispatch the new trigger**

Edit `app/jobs/narration_job.rb` — extend the `case trigger.to_s` in `build_prompt`:

```ruby
  def build_prompt(scene:, trigger:)
    case trigger.to_s
    when "framing"
      Narrator::PromptBuilder.framing(scene: scene)
    when "revisit_framing"
      Narrator::PromptBuilder.revisit_framing(scene: scene)
    when "resolution"
      decls = scene.events
                   .where(kind: "pc_declaration",
                          turn_number: Player::SceneStateViewModel.new(scene).current_turn_number)
                   .order(:occurred_at, :id)
                   .map { |e| { pc: e.pc, text: e.payload["text"] } }
      Narrator::PromptBuilder.resolution(scene: scene, current_turn_declarations: decls)
    when "continuation"
      latest_roll = scene.events.where(kind: "dice_roll").order(:occurred_at, :id).last
      Narrator::PromptBuilder.continuation(scene: scene, latest_roll: latest_roll)
    else
      raise KeyError, "Unknown trigger: #{trigger}"
    end
  end
```

- [ ] **Step 6: Run all narrator specs**

```bash
bundle exec rspec spec/lib/narrator/ spec/jobs/narration_job_spec.rb -fd
```

Expected: PASS.

- [ ] **Step 7: Commit**

```bash
git add app/lib/narrator/prompt_builder.rb app/jobs/narration_job.rb spec/lib/narrator/prompt_builder_spec.rb
git commit -m "$(cat <<'EOF'
Add PromptBuilder.revisit_framing and NarrationJob revisit trigger

Used when the play surface arrives at a scene that already has prior
events (a re-entry, not a fresh visit). Prompt acknowledges the
return and asks the narrator to re-establish the location given
the events already on that scene.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 10: `Narrator::TransitionMarkerParser`

**Files:**
- Create: `app/lib/narrator/transition_marker_parser.rb`
- Test: `spec/lib/narrator/transition_marker_parser_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/lib/narrator/transition_marker_parser_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Narrator::TransitionMarkerParser do
  let(:campaign)    { create(:campaign) }
  let!(:current)    { create(:scene, campaign:, title: "Cemetery") }
  let!(:entrance)   { create(:scene, campaign:, title: "Entrance Hall") }

  describe ".parse" do
    it "returns the target scene when a valid marker is at end-of-text" do
      text = "You turn and head down the corridor toward the entrance hall.\n\n[[scene:entrance-hall]]"
      result = described_class.parse(text, current_scene: current, campaign: campaign)
      expect(result).to eq(entrance)
    end

    it "returns nil when there is no marker" do
      result = described_class.parse("Just some narration.", current_scene: current, campaign: campaign)
      expect(result).to be_nil
    end

    it "returns nil when the slug doesn't match any scene in this campaign" do
      result = described_class.parse("Step out [[scene:nowhere]]", current_scene: current, campaign: campaign)
      expect(result).to be_nil
    end

    it "is scoped to campaign — a slug match in another campaign does not resolve" do
      other = create(:scene, campaign: create(:campaign), title: "Entrance Hall")
      result = described_class.parse("Step out [[scene:entrance-hall]]", current_scene: current, campaign: campaign)
      expect(result).to eq(entrance)
      expect(result).not_to eq(other)
    end

    it "returns nil when the marker points at the current scene (self-target)" do
      result = described_class.parse("Stay put [[scene:cemetery]]", current_scene: current, campaign: campaign)
      expect(result).to be_nil
    end

    it "matches when the marker is on its own line after a paragraph break" do
      text = "First paragraph.\n\nThe party departs.\n\n[[scene:entrance-hall]]"
      result = described_class.parse(text, current_scene: current, campaign: campaign)
      expect(result).to eq(entrance)
    end

    it "ignores a marker that appears mid-text (before the final paragraph break)" do
      # The discipline prompt says marker goes at end-of-response. We don't honor
      # mid-text markers — they're more likely to be the narrator quoting an example.
      text = "An aside [[scene:entrance-hall]] mentioned earlier.\n\nNow narrate normally."
      result = described_class.parse(text, current_scene: current, campaign: campaign)
      expect(result).to be_nil
    end
  end
end
```

- [ ] **Step 2: Run the spec; verify it fails**

```bash
bundle exec rspec spec/lib/narrator/transition_marker_parser_spec.rb -fd
```

Expected: NameError — class doesn't exist.

- [ ] **Step 3: Implement `Narrator::TransitionMarkerParser`**

Create `app/lib/narrator/transition_marker_parser.rb`:

```ruby
module Narrator
  # Parses narrator output for [[scene:<slug>]] markers and resolves them
  # against the campaign's scenes. Returns the target Scene or nil.
  #
  # Rules:
  #   - Marker must appear in the final paragraph of the text (after the last
  #     "\n\n" break, or in a text with no breaks).
  #   - Slug must match Scene#slug scoped to the given campaign.
  #   - A marker pointing at the current scene (self-target) returns nil.
  class TransitionMarkerParser
    MARKER_RE = /\[\[scene:([a-z0-9-]+)\]\]/

    def self.parse(text, current_scene:, campaign:)
      new(text, current_scene: current_scene, campaign: campaign).parse
    end

    def initialize(text, current_scene:, campaign:)
      @text = text.to_s
      @current_scene = current_scene
      @campaign = campaign
    end

    def parse
      slug = extract_slug_from_final_paragraph
      return nil if slug.nil?
      target = campaign.scenes.find_by(slug: slug)
      return nil if target.nil?
      return nil if target.id == current_scene.id
      target
    end

    private

    attr_reader :text, :current_scene, :campaign

    def extract_slug_from_final_paragraph
      final = text.split(/\n\n+/).last.to_s
      m = final.match(MARKER_RE)
      m && m[1]
    end
  end
end
```

- [ ] **Step 4: Run the spec; verify it passes**

```bash
bundle exec rspec spec/lib/narrator/transition_marker_parser_spec.rb -fd
```

Expected: all seven examples PASS.

- [ ] **Step 5: Commit**

```bash
git add app/lib/narrator/transition_marker_parser.rb spec/lib/narrator/transition_marker_parser_spec.rb
git commit -m "$(cat <<'EOF'
Add Narrator::TransitionMarkerParser

Resolves [[scene:<slug>]] markers in narrator output against the
campaign's scenes. Scoped to campaign, end-of-text only, self-target
returns nil. Called from NarrationJob's finalize_success hook.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 11: `Play::SceneTransitionService` (PORO)

**Files:**
- Create: `app/services/play/scene_transition_service.rb`
- Test: `spec/services/play/scene_transition_service_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/services/play/scene_transition_service_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Play::SceneTransitionService do
  include ActiveJob::TestHelper

  let(:campaign)        { create(:campaign) }
  let(:outgoing)        { create(:scene, campaign:, title: "Cemetery") }
  let(:incoming)        { create(:scene, campaign:, title: "Entrance Hall") }
  let(:narration_event) { create(:event, scene: outgoing, kind: "narration", payload: { "text" => "[[scene:entrance-hall]]" }) }

  describe ".perform" do
    it "creates a scene_transition event on the outgoing scene" do
      expect {
        described_class.perform(narration_event:, target_scene: incoming)
      }.to change { Event.where(kind: "scene_transition").count }.by(1)

      transition = Event.where(kind: "scene_transition").last
      expect(transition.scene).to eq(outgoing)
      expect(transition.payload["from_scene_id"]).to eq(outgoing.id)
      expect(transition.payload["to_scene_id"]).to eq(incoming.id)
      expect(transition.payload["reason"]).to eq("narrator_marker")
      expect(transition.payload["narration_event_id"]).to eq(narration_event.id)
    end

    it "enqueues a SceneAuditJob for the new transition event" do
      described_class.perform(narration_event:, target_scene: incoming)
      transition = Event.where(kind: "scene_transition").last
      expect(SceneAuditJob).to have_been_enqueued.with(scene_transition_event_id: transition.id)
    end

    it "broadcasts a turbo-stream redirect to the incoming scene URL" do
      install_turbo_capture!
      described_class.perform(narration_event:, target_scene: incoming)

      visits = captured_turbo_broadcasts
        .select { |b| b[:method] == :broadcast_action_to }
        .select { |b| b[:kwargs][:action] == :visit }
      expect(visits.size).to eq(1)
      expect(visits.first[:kwargs][:target] || visits.first[:kwargs][:url]).to include("/campaigns/#{campaign.id}/scenes/#{incoming.id}/play")
    end
  end
end
```

(Note: `install_turbo_capture!` is a test helper used in `spec/jobs/narration_job_spec.rb` — verify it exists in `spec/support/` before relying on it. If it doesn't, stub `Turbo::StreamsChannel.broadcast_action_to` directly with `allow(Turbo::StreamsChannel).to receive(:broadcast_action_to)` and assert receipt.)

- [ ] **Step 2: Run the spec; verify it fails**

```bash
bundle exec rspec spec/services/play/scene_transition_service_spec.rb -fd
```

Expected: NameError — class doesn't exist.

- [ ] **Step 3: Implement `Play::SceneTransitionService`**

Create `app/services/play/scene_transition_service.rb`:

```ruby
module Play
  # Orchestrates a narrator-emitted scene transition. Called from
  # NarrationJob after the LLM finishes streaming, when the post-
  # processor finds a valid [[scene:<slug>]] marker in the output.
  class SceneTransitionService
    def self.perform(narration_event:, target_scene:)
      new(narration_event:, target_scene:).perform
    end

    def initialize(narration_event:, target_scene:)
      @narration_event = narration_event
      @target_scene = target_scene
    end

    def perform
      transition = create_transition_event
      enqueue_audit(transition)
      broadcast_redirect
      transition
    end

    private

    attr_reader :narration_event, :target_scene

    def outgoing_scene = narration_event.scene
    def campaign       = outgoing_scene.campaign

    def create_transition_event
      Event.create!(
        scene: outgoing_scene,
        kind: "scene_transition",
        turn_number: narration_event.turn_number,
        payload: {
          "from_scene_id"      => outgoing_scene.id,
          "to_scene_id"        => target_scene.id,
          "reason"             => "narrator_marker",
          "narration_event_id" => narration_event.id
        }
      )
    end

    def enqueue_audit(transition)
      SceneAuditJob.perform_later(scene_transition_event_id: transition.id)
    end

    def broadcast_redirect
      url = Rails.application.routes.url_helpers
                 .play_campaign_scene_path(campaign, target_scene)
      Turbo::StreamsChannel.broadcast_action_to(
        [ outgoing_scene, campaign.user ],
        action: :visit,
        target: url
      )
    end
  end
end
```

- [ ] **Step 4: Run the spec; verify it passes**

```bash
bundle exec rspec spec/services/play/scene_transition_service_spec.rb -fd
```

Expected: all three examples PASS.

- [ ] **Step 5: Commit**

```bash
git add app/services/play/scene_transition_service.rb spec/services/play/scene_transition_service_spec.rb
git commit -m "$(cat <<'EOF'
Add Play::SceneTransitionService PORO

Creates the scene_transition event on the outgoing scene, enqueues
the per-visit SceneAuditJob, and broadcasts a turbo-stream visit
action that drives the play surface to the incoming scene's URL.
Called from NarrationJob's finalize hook.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 12: Rewrite `SceneAuditJob` to accept transition event id

**Files:**
- Modify: `app/jobs/scene_audit_job.rb`
- Modify: `app/lib/narrator/audit_prompt_builder.rb`
- Test: `spec/jobs/scene_audit_job_spec.rb`

The audit job's contract changes: it now takes `scene_transition_event_id:` and audits the **visit** (range of events on the outgoing scene from the previous transition-into-this-scene up to this transition-out). The prompt builder pulls events in that range, not the whole scene's lifetime.

- [ ] **Step 1: Add a visit-range helper to `Scene`**

Edit `app/models/scene.rb`. Add:

```ruby
  # Returns the events that belong to the visit ending at the given
  # outbound scene_transition event. A "visit" is the contiguous run of
  # events on this scene starting at either (a) scene creation, or (b)
  # the previous scene_transition event with payload.to_scene_id == self.id,
  # and ending at the given outbound transition event (inclusive of the
  # narration that produced the marker, exclusive of the transition event
  # itself).
  def events_in_visit_ending_at(transition_event)
    raise ArgumentError, "not an outbound transition for this scene" unless
      transition_event.kind == "scene_transition" &&
      transition_event.payload["from_scene_id"] == id

    prior_entry = events
                    .where(kind: "scene_transition")
                    .where("payload ->> 'to_scene_id' = ?", id.to_s)
                    .where("occurred_at < ?", transition_event.occurred_at)
                    .order(occurred_at: :desc).first

    scope = events.where("occurred_at <= ?", transition_event.occurred_at)
                  .where.not(id: transition_event.id)
    scope = scope.where("occurred_at > ?", prior_entry.occurred_at) if prior_entry
    scope.order(:occurred_at, :id)
  end
```

(Note: scene_transition events live on the OUTGOING scene, so a "to_scene_id == this scene" transition lives on a DIFFERENT scene's events list. So in fact `events.where("payload->>'to_scene_id' = ?", id.to_s)` may return zero rows even on revisit because the transition was on the previous scene. Fix below.)

Re-implement to look across the campaign:

```ruby
  def events_in_visit_ending_at(transition_event)
    raise ArgumentError, "not an outbound transition for this scene" unless
      transition_event.kind == "scene_transition" &&
      transition_event.payload["from_scene_id"] == id

    prior_entry = Event.joins(:scene)
                       .where(scenes: { campaign_id: campaign_id })
                       .where(kind: "scene_transition")
                       .where("payload ->> 'to_scene_id' = ?", id.to_s)
                       .where("occurred_at < ?", transition_event.occurred_at)
                       .order(occurred_at: :desc).first

    scope = events.where("occurred_at <= ?", transition_event.occurred_at)
                  .where.not(id: transition_event.id)
    scope = scope.where("occurred_at > ?", prior_entry.occurred_at) if prior_entry
    scope.order(:occurred_at, :id)
  end
```

- [ ] **Step 2: Write the failing audit-job spec**

Replace contents of `spec/jobs/scene_audit_job_spec.rb` (or create if missing):

```ruby
require "rails_helper"

RSpec.describe SceneAuditJob, type: :job do
  let(:campaign)  { create(:campaign) }
  let(:scene)     { create(:scene, campaign:, title: "Cemetery") }
  let(:next_scene){ create(:scene, campaign:, title: "Entrance Hall") }
  let(:narration) { create(:event, scene:, kind: "narration", payload: { "text" => "depart" }) }
  let(:transition){
    create(:event, scene:, kind: "scene_transition",
           payload: { "from_scene_id" => scene.id, "to_scene_id" => next_scene.id })
  }

  before do
    Llm::Providers::Anthropic.reset_client!
    stub_anthropic_response(text: '{"verdict":"pass","summary":"All good"}')
    narration; transition
  end

  it "creates one SceneAudit per visit (linked to the transition event)" do
    expect {
      described_class.perform_now(scene_transition_event_id: transition.id)
    }.to change(SceneAudit, :count).by(1)

    audit = SceneAudit.last
    expect(audit.scene).to eq(scene)
    expect(audit.scene_transition_event).to eq(transition)
    expect(audit.verdict).to eq("pass")
  end

  it "is idempotent — a second call with the same transition is a no-op" do
    described_class.perform_now(scene_transition_event_id: transition.id)
    expect {
      described_class.perform_now(scene_transition_event_id: transition.id)
    }.not_to change(SceneAudit, :count)
  end
end
```

(`stub_anthropic_response` is the non-streaming stub from existing spec support; verify it exists in `spec/support/`. If not, stub `Llm::Call.execute` directly.)

- [ ] **Step 3: Run the spec; verify it fails**

```bash
bundle exec rspec spec/jobs/scene_audit_job_spec.rb -fd
```

Expected: ArgumentError on `perform` (old signature takes `scene_id`).

- [ ] **Step 4: Rewrite `SceneAuditJob#perform`**

Replace `app/jobs/scene_audit_job.rb`:

```ruby
class SceneAuditJob < ApplicationJob
  queue_as :default

  def perform(scene_transition_event_id:)
    transition = Event.find(scene_transition_event_id)
    return unless transition.kind == "scene_transition"
    return if SceneAudit.exists?(scene_transition_event_id: transition.id)

    scene = transition.scene
    prompt = Narrator::AuditPromptBuilder.call(scene: scene, transition_event: transition)

    llm_call = Llm::Call.execute(
      purpose: :bookkeeper_audit,
      user: scene.campaign.user, campaign: scene.campaign, scene: scene,
      max_tokens: 2048,
      **prompt.to_call_kwargs
    )

    parsed = parse_audit_result(llm_call)

    SceneAudit.create!(
      scene: scene,
      scene_transition_event: transition,
      llm_call: llm_call,
      verdict: parsed.fetch(:verdict),
      result: parsed.fetch(:result)
    )
  end

  private

  def parse_audit_result(llm_call)
    return failed(llm_call, "call_failed") unless llm_call.successful?
    raw = llm_call.text.to_s
    json = extract_json(raw)
    parsed = JSON.parse(json)
    verdict = parsed.fetch("verdict")
    raise KeyError unless %w[pass concerns fail].include?(verdict)
    { verdict: verdict, result: parsed }
  rescue JSON::ParserError, KeyError
    failed(llm_call, "audit_parse_failed", raw: llm_call.text)
  end

  def failed(llm_call, error_kind, raw: nil)
    {
      verdict: "fail",
      result: {
        "error" => error_kind,
        "raw"   => raw,
        "llm_call_error" => llm_call.error_message
      }.compact
    }
  end

  def extract_json(text)
    body = text.to_s.strip
    body = body.sub(/\A.*?(\{)/m, '\1')
    body = body.sub(/\A(.*\}).*?\z/m, '\1')
    body
  end
end
```

- [ ] **Step 5: Update `Narrator::AuditPromptBuilder` to accept and respect `transition_event:`**

Edit `app/lib/narrator/audit_prompt_builder.rb`:

```ruby
module Narrator
  class AuditPromptBuilder
    def self.call(scene:, transition_event: nil)
      new(scene: scene, transition_event: transition_event).call
    end

    def initialize(scene:, transition_event: nil)
      @scene = scene
      @transition_event = transition_event
    end

    def call
      Narrator::Prompt.new(
        system: [ { type: "text", text: Narrator::AuditSystemPrompt.text } ],
        messages: [ { role: "user", content: scene_transcript } ],
        cache_breakpoints: [ 0 ],
        stop_sequences: nil
      )
    end

    private

    def scene_transcript
      events = scoped_events
      vm_events = events.map { Narrator::EventViewModel.new(_1) }
      header = "# Scene: #{@scene.title}\n\n#{@scene.summary}\n\n# Events (this visit)\n\n"
      header + vm_events.map { event_line(_1) }.join("\n\n")
    end

    def scoped_events
      return @scene.events.order(:occurred_at, :id) if @transition_event.nil?
      @scene.events_in_visit_ending_at(@transition_event)
    end

    def event_line(event_vm)
      "[#{event_vm.kind} @ #{event_vm.occurred_at_label}]\n#{event_vm.text}"
    end
  end
end
```

(Switches from the all-scene `SceneAuditViewModel` flow to a transition-bounded event list. Keep the previous flow as fallback when `transition_event` is nil so any unconverted callers don't break.)

- [ ] **Step 6: Run the spec; verify it passes**

```bash
bundle exec rspec spec/jobs/scene_audit_job_spec.rb -fd
```

Expected: both examples PASS.

- [ ] **Step 7: Update audit-builder spec for the new signature**

Check `spec/lib/narrator/audit_prompt_builder_spec.rb` — if it exists, update calls to match the new signature (`transition_event: nil` is the default, so existing calls still work).

- [ ] **Step 8: Commit**

```bash
git add app/jobs/scene_audit_job.rb app/lib/narrator/audit_prompt_builder.rb app/models/scene.rb spec/jobs/scene_audit_job_spec.rb
git commit -m "$(cat <<'EOF'
Rewrite SceneAuditJob to audit per visit, keyed by transition event

Job now takes scene_transition_event_id: instead of scene_id. Visit-
range computed via Scene#events_in_visit_ending_at. Idempotency keyed
by the transition event. AuditPromptBuilder accepts an optional
transition_event and scopes events to the visit when provided.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 13: Wire `NarrationJob` to invoke parser + service on finalize

**Files:**
- Modify: `app/jobs/narration_job.rb`
- Modify: `spec/jobs/narration_job_spec.rb`

- [ ] **Step 1: Write the failing spec**

Add to `spec/jobs/narration_job_spec.rb`:

```ruby
  describe "scene-transition marker post-processing" do
    let!(:next_scene) { create(:scene, campaign:, title: "Entrance Hall") }

    it "creates a scene_transition event when the narrator emits a valid marker" do
      stub_anthropic_streaming(
        text_chunks: [ "You head toward the next room.\n\n", "[[scene:entrance-hall" ],
        stop_reason: "stop_sequence",
        stop_sequence: "]]"
      )
      narration = scene.events.create!(kind: "narration", turn_number: 1,
                                       payload: { "text" => "", "status" => "streaming", "trigger" => "resolution" })

      expect {
        described_class.perform_now(scene_id: scene.id, narration_event_id: narration.id, trigger: "resolution")
      }.to change { Event.where(kind: "scene_transition").count }.by(1)

      transition = Event.where(kind: "scene_transition").last
      expect(transition.scene).to eq(scene)
      expect(transition.payload["to_scene_id"]).to eq(next_scene.id)
    end

    it "does not create a transition event when no marker is present" do
      stub_anthropic_streaming(text_chunks: [ "Just narration. " ])
      narration = scene.events.create!(kind: "narration", turn_number: 1,
                                       payload: { "text" => "", "status" => "streaming", "trigger" => "resolution" })

      expect {
        described_class.perform_now(scene_id: scene.id, narration_event_id: narration.id, trigger: "resolution")
      }.not_to change { Event.where(kind: "scene_transition").count }
    end

    it "does not create a transition event when the marker slug is unknown" do
      stub_anthropic_streaming(
        text_chunks: [ "Off into the woods.\n\n", "[[scene:nowhere" ],
        stop_reason: "stop_sequence",
        stop_sequence: "]]"
      )
      narration = scene.events.create!(kind: "narration", turn_number: 1,
                                       payload: { "text" => "", "status" => "streaming", "trigger" => "resolution" })

      expect {
        described_class.perform_now(scene_id: scene.id, narration_event_id: narration.id, trigger: "resolution")
      }.not_to change { Event.where(kind: "scene_transition").count }
    end
  end
```

- [ ] **Step 2: Run the spec; verify it fails**

```bash
bundle exec rspec spec/jobs/narration_job_spec.rb -e "scene-transition" -fd
```

Expected: FAIL — no transition logic.

- [ ] **Step 3: Hook the parser + service into `finalize_success`**

Edit `app/jobs/narration_job.rb` — modify `finalize_success`:

```ruby
  def finalize_success(event, text, llm_call)
    final_text = text + matched_stop_sequence(llm_call).to_s
    event.with_lock do
      event.update!(payload: event.payload.merge(
        "text" => final_text, "status" => "complete", "llm_call_id" => llm_call.id
      ))
    end
    broadcast_replace(event)
    Player::ChromeBroadcaster.refresh(event.scene)
    process_transition_marker(event, final_text)
  end

  def process_transition_marker(event, final_text)
    target = Narrator::TransitionMarkerParser.parse(
      final_text,
      current_scene: event.scene,
      campaign: event.scene.campaign
    )
    return if target.nil?
    Play::SceneTransitionService.perform(narration_event: event, target_scene: target)
  rescue StandardError => e
    # A failure in transition handling must not retry the narration. Log and
    # leave the player on the current scene; admin can intervene if needed.
    Rails.logger.error("[NarrationJob] transition post-process failed: #{e.class}: #{e.message}")
  end
```

- [ ] **Step 4: Run the spec; verify it passes**

```bash
bundle exec rspec spec/jobs/narration_job_spec.rb -fd
```

Expected: all examples PASS, including the three new ones.

- [ ] **Step 5: Commit**

```bash
git add app/jobs/narration_job.rb spec/jobs/narration_job_spec.rb
git commit -m "$(cat <<'EOF'
Hook narrator marker post-processing into NarrationJob

After finalize_success, run TransitionMarkerParser on the full text;
on a valid match, call Play::SceneTransitionService. Failures in the
post-process are logged and swallowed — they must not retry the
narration or leave the event in a bad state.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 14: `Play::ScenesController#play` — revisit framing

**Files:**
- Modify: `app/controllers/play/scenes_controller.rb`
- Test: `spec/requests/play/scenes_spec.rb`

- [ ] **Step 1: Write the failing request spec**

Open or create `spec/requests/play/scenes_spec.rb` and add (or extend an existing describe):

```ruby
  describe "GET /campaigns/:campaign_id/scenes/:id/play (revisit framing)" do
    let(:campaign)   { create(:campaign, user:) }
    let(:scene_a)    { create(:scene, campaign:, title: "Cemetery") }
    let(:scene_b)    { create(:scene, campaign:, title: "Entrance Hall") }

    before { sign_in user }

    it "fires revisit framing when the party just arrived back via a transition" do
      create(:event, scene: scene_a, kind: "narration", payload: { "text" => "you arrive" }, occurred_at: 1.minute.ago)
      create(:event, scene: scene_b, kind: "scene_transition",
             payload: { "from_scene_id" => scene_b.id, "to_scene_id" => scene_a.id },
             occurred_at: 30.seconds.ago)

      expect {
        get play_campaign_scene_path(campaign, scene_a)
      }.to have_enqueued_job(NarrationJob).with(hash_including(trigger: "revisit_framing"))
    end

    it "fires first-visit framing when scene has no events" do
      empty_scene = create(:scene, campaign:)
      expect {
        get play_campaign_scene_path(campaign, empty_scene)
      }.to have_enqueued_job(NarrationJob).with(hash_including(trigger: "framing"))
    end

    it "fires nothing on within-visit reload" do
      create(:event, scene: scene_a, kind: "narration",
             payload: { "text" => "you arrive" }, occurred_at: 1.minute.ago)
      # No transition event present anywhere — pure reload during visit.
      expect {
        get play_campaign_scene_path(campaign, scene_a)
      }.not_to have_enqueued_job(NarrationJob)
    end
  end
```

(`sign_in user`: ensure the spec sets up a Devise-authenticated user. If a `let(:user)` doesn't exist in this file, add `let(:user) { create(:user) }` near the top.)

- [ ] **Step 2: Run the spec; verify it fails**

```bash
bundle exec rspec spec/requests/play/scenes_spec.rb -fd
```

Expected: revisit-framing example FAILS — controller doesn't detect arrivals yet.

- [ ] **Step 3: Update `Play::ScenesController#play`**

Replace `app/controllers/play/scenes_controller.rb`:

```ruby
module Play
  class ScenesController < ::ApplicationController
    def play
      @scene = current_user.campaigns.find(params[:campaign_id]).scenes.find(params[:id])
      fire_framing_if_needed unless prefetch_request?
      render Play::Scenes::PlayComponent.new(scene: @scene)
    end

    private

    def fire_framing_if_needed
      trigger = framing_trigger
      return if trigger.nil?

      narration = @scene.events.create!(
        kind: "narration",
        turn_number: next_turn_number,
        payload: { "text" => "", "status" => "streaming", "trigger" => trigger }
      )
      NarrationJob.perform_later(scene_id: @scene.id, narration_event_id: narration.id, trigger: trigger)
    end

    def framing_trigger
      return "framing"          if @scene.events.empty?
      return "revisit_framing"  if arriving_via_transition?
      nil
    end

    def arriving_via_transition?
      last = Event.joins(:scene)
                  .where(scenes: { campaign_id: @scene.campaign_id })
                  .order(occurred_at: :desc, id: :desc).first
      last&.kind == "scene_transition" &&
        last.payload["to_scene_id"] == @scene.id
    end

    def next_turn_number
      return 0 if @scene.events.empty?
      @scene.events.maximum(:turn_number).to_i + 1
    end

    def prefetch_request?
      request.headers["Sec-Purpose"]&.include?("prefetch") ||
        request.headers["Purpose"] == "prefetch" ||
        request.headers["X-Sec-Purpose"] == "prefetch"
    end
  end
end
```

- [ ] **Step 4: Run the spec; verify it passes**

```bash
bundle exec rspec spec/requests/play/scenes_spec.rb -fd
```

Expected: all three examples PASS.

- [ ] **Step 5: Commit**

```bash
git add app/controllers/play/scenes_controller.rb spec/requests/play/scenes_spec.rb
git commit -m "$(cat <<'EOF'
ScenesController#play: detect revisit and fire revisit_framing

When the most recent campaign-wide event is a scene_transition with
to_scene_id == this scene, we just arrived — fire revisit framing.
First-visit framing (empty scene) and within-visit reload (no recent
transition) keep their previous behavior.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 15: `Play::CampaignsController#play` — auto-resume

**Files:**
- Modify: `app/controllers/play/campaigns_controller.rb`
- Modify or create: `spec/requests/play/campaigns_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/requests/play/campaigns_spec.rb` (or extend if it exists):

```ruby
require "rails_helper"

RSpec.describe "Play::Campaigns", type: :request do
  let(:user) { create(:user) }

  before { sign_in user }

  describe "GET /campaigns/:id/play" do
    context "with a most-recent scene_transition" do
      let(:campaign)   { create(:campaign, user:) }
      let!(:scene_a)   { create(:scene, campaign:, title: "Cemetery") }
      let!(:scene_b)   { create(:scene, campaign:, title: "Entrance Hall") }
      let!(:transition) {
        create(:event, scene: scene_a, kind: "scene_transition",
               payload: { "from_scene_id" => scene_a.id, "to_scene_id" => scene_b.id })
      }

      it "redirects to the transition's to_scene" do
        get play_campaign_path(campaign)
        expect(response).to redirect_to(play_campaign_scene_path(campaign, scene_b))
      end
    end

    context "with no transitions but a start_scene set" do
      let(:campaign) { create(:campaign, user:) }
      let!(:start)   { create(:scene, campaign:, title: "Cemetery") }
      before { campaign.update!(start_scene: start) }

      it "redirects to the start scene" do
        get play_campaign_path(campaign)
        expect(response).to redirect_to(play_campaign_scene_path(campaign, start))
      end
    end

    context "with no transitions and no start_scene" do
      let(:campaign) { create(:campaign, user:) }

      it "renders an empty-state placeholder, not a picker" do
        get play_campaign_path(campaign)
        expect(response).to have_http_status(:ok)
        expect(response.body).not_to include("Choose a scene")
      end
    end
  end
end
```

- [ ] **Step 2: Run the spec; verify it fails**

```bash
bundle exec rspec spec/requests/play/campaigns_spec.rb -fd
```

Expected: redirect examples FAIL — controller still renders picker.

- [ ] **Step 3: Update `Play::CampaignsController#play`**

Replace `app/controllers/play/campaigns_controller.rb`:

```ruby
module Play
  class CampaignsController < ::ApplicationController
    def index
      @campaigns = current_user.campaigns.order(:name)
      render Play::Campaigns::PickerComponent.new(campaigns: @campaigns)
    end

    def play
      @campaign = current_user.campaigns.find(params[:id])
      current_user.update_column(:last_played_campaign_id, @campaign.id)

      target = resume_scene
      if target
        redirect_to play_campaign_scene_path(@campaign, target)
      else
        render Play::Campaigns::PlaceholderComponent.new(campaign: @campaign)
      end
    end

    private

    def resume_scene
      last_transition = Event.joins(:scene)
                             .where(scenes: { campaign_id: @campaign.id })
                             .where(kind: "scene_transition")
                             .order(occurred_at: :desc, id: :desc).first
      if last_transition
        target_id = last_transition.payload["to_scene_id"]
        scene = @campaign.scenes.find_by(id: target_id)
        return scene if scene
      end
      @campaign.start_scene
    end
  end
end
```

- [ ] **Step 4: Run the spec; verify it passes**

```bash
bundle exec rspec spec/requests/play/campaigns_spec.rb -fd
```

Expected: all three examples PASS.

- [ ] **Step 5: Commit**

```bash
git add app/controllers/play/campaigns_controller.rb spec/requests/play/campaigns_spec.rb
git commit -m "$(cat <<'EOF'
CampaignsController#play: auto-resume to last-played or start scene

Replaces the scene picker. Looks up the most recent scene_transition
event scoped to this campaign and redirects to its to_scene_id; falls
back to campaign.start_scene; renders the placeholder when neither
is available. The player never picks a scene to start play.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 16: Admin campaign form — `start_scene_id` select

**Files:**
- Modify: `app/controllers/admin/campaigns_controller.rb`
- Modify: `app/components/admin/campaigns/form_component.html.erb`
- Test: `spec/requests/admin/campaigns_spec.rb`

- [ ] **Step 1: Write the failing spec**

Add to `spec/requests/admin/campaigns_spec.rb` (create if missing):

```ruby
require "rails_helper"

RSpec.describe "Admin::Campaigns", type: :request do
  let(:user) { create(:user) }
  before { sign_in user; host! "admin.example.com" }

  describe "PATCH /campaigns/:id with start_scene_id" do
    let(:campaign) { create(:campaign, user:) }
    let!(:scene)   { create(:scene, campaign:) }

    it "persists start_scene_id" do
      patch admin_campaign_path(campaign), params: { campaign: { start_scene_id: scene.id } }
      expect(campaign.reload.start_scene).to eq(scene)
    end
  end
end
```

- [ ] **Step 2: Run the spec; verify it fails**

```bash
bundle exec rspec spec/requests/admin/campaigns_spec.rb -fd
```

Expected: FAIL — `start_scene_id` not in permitted params.

- [ ] **Step 3: Permit `start_scene_id` in `Admin::CampaignsController`**

Edit `app/controllers/admin/campaigns_controller.rb` — change `campaign_params`:

```ruby
    def campaign_params
      params.require(:campaign).permit(:name, :description, :main_character_id, :start_scene_id)
    end
```

- [ ] **Step 4: Run the spec; verify it passes**

```bash
bundle exec rspec spec/requests/admin/campaigns_spec.rb -fd
```

Expected: PASS.

- [ ] **Step 5: Add the start_scene select to the campaign form**

Edit `app/components/admin/campaigns/form_component.html.erb` — insert this block after the existing main_character block (around line 42, after the `<% end %>` closing the PC conditional):

```erb
      <% if campaign.scenes.any? %>
        <div>
          <%= f.label :start_scene_id, "Start scene", class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.select :start_scene_id,
                       campaign.scenes.order(:position).pluck(:title, :id),
                       { include_blank: "(none — set after creating a scene)" },
                       class: "mt-2 rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
          <p class="mt-1 text-xs text-slate-500">The scene the play surface opens to when no transitions have happened yet.</p>
        </div>
      <% end %>
```

- [ ] **Step 6: Smoke-test in the browser**

```bash
bin/rails server
```

Visit `admin.lvh.me:3000/campaigns/<id>/edit`. Confirm the Start scene dropdown appears and saves.

- [ ] **Step 7: Commit**

```bash
git add app/controllers/admin/campaigns_controller.rb app/components/admin/campaigns/form_component.html.erb spec/requests/admin/campaigns_spec.rb
git commit -m "$(cat <<'EOF'
Admin campaign form: start_scene dropdown

Admin sets the scene the play surface auto-resumes to when no
transitions have happened yet. Optional — campaigns without scenes
yet just won't show the field.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 17: Admin scene form — slug field (read-only with regenerate)

**Files:**
- Modify: `app/controllers/admin/scenes_controller.rb`
- Modify: `app/components/admin/scenes/form_component.html.erb`
- Test: `spec/requests/admin/scenes_spec.rb`

- [ ] **Step 1: Write the failing spec**

Add to `spec/requests/admin/scenes_spec.rb` (create if missing):

```ruby
require "rails_helper"

RSpec.describe "Admin::Scenes", type: :request do
  let(:user)     { create(:user) }
  let(:campaign) { create(:campaign, user:) }

  before { sign_in user; host! "admin.example.com" }

  describe "PATCH /campaigns/:campaign_id/scenes/:id with slug" do
    let!(:scene) { create(:scene, campaign:) }

    it "allows admin to update the slug" do
      patch admin_campaign_scene_path(campaign, scene), params: { scene: { slug: "renamed-slug" } }
      expect(scene.reload.slug).to eq("renamed-slug")
    end

    it "rejects an invalid slug (spaces / capitals)" do
      patch admin_campaign_scene_path(campaign, scene), params: { scene: { slug: "Bad Slug" } }
      expect(scene.reload.slug).not_to eq("Bad Slug")
    end
  end
end
```

- [ ] **Step 2: Run the spec; verify it fails**

```bash
bundle exec rspec spec/requests/admin/scenes_spec.rb -fd
```

Expected: FAIL — `slug` not permitted.

- [ ] **Step 3: Permit `slug` in `Admin::ScenesController`**

Edit `app/controllers/admin/scenes_controller.rb` — change `scene_params`:

```ruby
    def scene_params
      params.require(:scene).permit(:title, :summary, :slug)
    end
```

- [ ] **Step 4: Run the spec; verify it passes**

```bash
bundle exec rspec spec/requests/admin/scenes_spec.rb -fd
```

Expected: PASS.

- [ ] **Step 5: Add the slug field to the scene form**

Edit `app/components/admin/scenes/form_component.html.erb` — insert this block between the title and summary fields:

```erb
      <div>
        <%= f.label :slug, class: "block text-sm uppercase tracking-widest text-slate-400" %>
        <%= f.text_field :slug,
                         readonly: scene.persisted?,
                         class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500 read-only:opacity-60" %>
        <p class="mt-1 text-xs text-slate-500">
          Auto-derived from title. Used by the narrator's <code>[[scene:&lt;slug&gt;]]</code> transition markers.
          Edit only if you need to break a marker for an existing scene.
        </p>
      </div>
```

(Read-only after persistence to discourage breaking existing markers in narration history. Admin can still edit by saving with the field manually unlocked if needed — alternative paths like a /resluggify action are deferred.)

- [ ] **Step 6: Smoke-test**

Visit `admin.lvh.me:3000/campaigns/<id>/scenes/<scene_id>/edit`. Confirm the slug appears, is read-only, and form submission still works.

- [ ] **Step 7: Commit**

```bash
git add app/controllers/admin/scenes_controller.rb app/components/admin/scenes/form_component.html.erb spec/requests/admin/scenes_spec.rb
git commit -m "$(cat <<'EOF'
Admin scene form: surface slug field (read-only after create)

Slugs auto-derive from titles on create. The form shows the value
read-only so admins can see what the narrator marker would be. The
param is permitted so it can still be edited via the API if a slug
collision needs manual resolution.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 18: Remove "Scenes ▾" button from play surface header

**Files:**
- Modify: `app/components/play/scenes/play_component.html.erb`
- Test: `spec/components/play/scenes/play_component_spec.rb` (regression guard)

- [ ] **Step 1: Write the regression spec**

Add to (or create) `spec/components/play/scenes/play_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Play::Scenes::PlayComponent, type: :component do
  let(:campaign) { create(:campaign) }
  let(:scene)    { create(:scene, campaign:) }

  it "does not render the legacy 'Scenes ▾' button" do
    rendered = render_inline(described_class.new(scene: scene)).to_html
    expect(rendered).not_to include("Scenes ▾")
  end
end
```

- [ ] **Step 2: Run the spec; verify it fails**

```bash
bundle exec rspec spec/components/play/scenes/play_component_spec.rb -fd
```

Expected: FAIL — button is still in the template.

- [ ] **Step 3: Remove the button**

Edit `app/components/play/scenes/play_component.html.erb` — delete lines 19-22 (the `<button disabled ...>Scenes ▾</button>` block):

```erb
    <button disabled title="Scene transitions arrive in Phase 9.3"
            class="rounded border border-slate-700 px-3 py-1 text-sm text-slate-500 cursor-not-allowed opacity-50">
      Scenes ▾
    </button>
```

Delete those four lines.

- [ ] **Step 4: Run the spec; verify it passes**

```bash
bundle exec rspec spec/components/play/scenes/play_component_spec.rb -fd
```

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add app/components/play/scenes/play_component.html.erb spec/components/play/scenes/play_component_spec.rb
git commit -m "$(cat <<'EOF'
Remove placeholder 'Scenes ▾' button from play surface header

The Phase 9.3 design forbids a manual scene picker on the play
surface — transitions happen automatically when the narrator emits
a marker. Remove the disabled placeholder and add a regression spec
so it doesn't sneak back in.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 19: Remove dead code (`ScenePickerComponent`, scene closures)

**Files:**
- Delete: `app/components/play/campaigns/scene_picker_component.rb`
- Delete: `app/components/play/campaigns/scene_picker_component.html.erb`
- Delete: `app/components/admin/scenes/close_button_component.rb`
- Delete (if exists): `app/components/admin/scenes/close_button_component.html.erb`
- Delete: `app/controllers/admin/scene_closures_controller.rb`
- Modify: `config/routes/admin.rb` (remove `resource :closure`)
- Modify: `app/components/admin/scenes/row_component.html.erb` (remove close-button render)
- Delete (if exists): `spec/components/play/campaigns/scene_picker_component_spec.rb`
- Delete (if exists): `spec/components/admin/scenes/close_button_component_spec.rb`
- Delete (if exists): `spec/controllers/admin/scene_closures_controller_spec.rb`

- [ ] **Step 1: Verify nothing else references these classes**

```bash
grep -rn "ScenePickerComponent\|CloseButtonComponent\|SceneClosuresController\|scene_closure\|admin_campaign_scene_closure" app/ spec/ config/ 2>&1
```

Expected: only the files listed above. If any other code references them, fix that reference (typically: remove the link/button render or replace with a no-op).

- [ ] **Step 2: Remove the close-button render in row_component**

Open `app/components/admin/scenes/row_component.html.erb`. Find the line that renders `Admin::Scenes::CloseButtonComponent` and delete it (or the surrounding `<%= render ... %>`).

- [ ] **Step 3: Remove the route**

Edit `config/routes/admin.rb` — delete the line `resource :closure, only: [ :create ], controller: "scene_closures"` inside the `resources :scenes` block.

- [ ] **Step 4: Delete files**

```bash
git rm app/components/play/campaigns/scene_picker_component.rb \
       app/components/play/campaigns/scene_picker_component.html.erb \
       app/components/admin/scenes/close_button_component.rb \
       app/controllers/admin/scene_closures_controller.rb
git rm --ignore-unmatch app/components/admin/scenes/close_button_component.html.erb \
                        spec/components/play/campaigns/scene_picker_component_spec.rb \
                        spec/components/admin/scenes/close_button_component_spec.rb \
                        spec/controllers/admin/scene_closures_controller_spec.rb
```

- [ ] **Step 5: Run the full test suite**

```bash
bundle exec rspec -fd
```

Expected: PASS. Any failure points at a lingering reference; fix and re-run.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "$(cat <<'EOF'
Remove dead code: scene picker, close button, scene closures route

Phase 9.3 replaces these affordances:
- Play::Campaigns::ScenePickerComponent → Play::CampaignsController auto-resume
- Admin::Scenes::CloseButtonComponent + SceneClosuresController → audit auto-fires on narrator-driven transitions

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 20: End-to-end integration spec

**Files:**
- Create: `spec/integration/scene_transitions_spec.rb`

- [ ] **Step 1: Write the integration spec**

Create `spec/integration/scene_transitions_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe "Scene transition flow", type: :request do
  include ActiveJob::TestHelper

  let(:user)     { create(:user) }
  let(:campaign) { create(:campaign, user:) }
  let!(:cemetery)  { create(:scene, campaign:, title: "Cemetery & Tomb Approach", position: 1) }
  let!(:entrance)  { create(:scene, campaign:, title: "Entrance Hall",            position: 2) }
  let!(:office)    { create(:scene, campaign:, title: "Office of Records",        position: 3) }
  let!(:main_pc)   { create(:player_character, campaign:, name: "Aragorn", role: "pc").tap { campaign.update!(main_character: _1, start_scene: cemetery) } }

  before do
    sign_in user
    Llm::Providers::Anthropic.reset_client!
  end

  it "transitions cemetery → entrance → office → back to cemetery" do
    # 1) Campaign auto-resumes to start scene.
    get play_campaign_path(campaign)
    expect(response).to redirect_to(play_campaign_scene_path(campaign, cemetery))

    # 2) Visit cemetery; first-visit framing fires.
    stub_anthropic_streaming(text_chunks: [ "You arrive at the cemetery. What does Aragorn do?" ])
    perform_enqueued_jobs do
      get play_campaign_scene_path(campaign, cemetery)
    end
    expect(cemetery.events.where(kind: "narration").count).to eq(1)

    # 3) Player declares movement; narrator emits a marker. We simulate the
    #    full path via a pc_declaration POST + a resolution narration.
    post play_campaign_scene_pc_declarations_path(campaign, cemetery),
         params: { declaration: { text: "I head into the tomb's entrance hall." } }
    stub_anthropic_streaming(
      text_chunks: [ "You turn and step toward the entrance hall.\n\n", "[[scene:entrance-hall" ],
      stop_reason: "stop_sequence",
      stop_sequence: "]]"
    )
    perform_enqueued_jobs

    expect(Event.where(kind: "scene_transition").count).to eq(1)
    transition_1 = Event.where(kind: "scene_transition").last
    expect(transition_1.scene).to eq(cemetery)
    expect(transition_1.payload["to_scene_id"]).to eq(entrance.id)

    # 4) Verify the audit was enqueued for that transition.
    expect(SceneAuditJob).to have_been_enqueued.with(scene_transition_event_id: transition_1.id)

    # 5) Player visits entrance; first-visit framing fires there.
    stub_anthropic_streaming(text_chunks: [ "The hall is lined with sarcophagi. What does Aragorn do?" ])
    perform_enqueued_jobs do
      get play_campaign_scene_path(campaign, entrance)
    end
    expect(entrance.events.where(kind: "narration").count).to eq(1)

    # 6) Move to office.
    post play_campaign_scene_pc_declarations_path(campaign, entrance),
         params: { declaration: { text: "I peek into the office of records." } }
    stub_anthropic_streaming(
      text_chunks: [ "You slip through the side door.\n\n", "[[scene:office-of-records" ],
      stop_reason: "stop_sequence",
      stop_sequence: "]]"
    )
    perform_enqueued_jobs
    expect(Event.where(kind: "scene_transition").count).to eq(2)

    # 7) Back to cemetery — REVISIT.
    stub_anthropic_streaming(text_chunks: [ "Nothing of interest in the office. What does Aragorn do?" ])
    perform_enqueued_jobs do
      get play_campaign_scene_path(campaign, office)
    end
    post play_campaign_scene_pc_declarations_path(campaign, office),
         params: { declaration: { text: "I head back to the cemetery." } }
    stub_anthropic_streaming(
      text_chunks: [ "You retrace your steps.\n\n", "[[scene:cemetery-tomb-approach" ],
      stop_reason: "stop_sequence",
      stop_sequence: "]]"
    )
    perform_enqueued_jobs

    expect(Event.where(kind: "scene_transition").count).to eq(3)

    # 8) Visiting cemetery again fires REVISIT framing, not first-visit.
    stub_anthropic_streaming(text_chunks: [ "Back at the cemetery — the wind has picked up. What does Aragorn do?" ])
    expect {
      get play_campaign_scene_path(campaign, cemetery)
    }.to have_enqueued_job(NarrationJob).with(hash_including(trigger: "revisit_framing"))
  end
end
```

- [ ] **Step 2: Run the integration spec**

```bash
bundle exec rspec spec/integration/scene_transitions_spec.rb -fd
```

Expected: PASS. If it fails, the failure points at the actual bug; fix in the relevant earlier task's code and re-run.

- [ ] **Step 3: Run the FULL test suite**

```bash
bundle exec rspec -fd
```

Expected: PASS across the board. Anything red is collateral damage from removed pieces (Task 19) — track down and fix.

- [ ] **Step 4: Commit**

```bash
git add spec/integration/scene_transitions_spec.rb
git commit -m "$(cat <<'EOF'
Add end-to-end scene-transition integration spec

Walks the cemetery → entrance → office → back-to-cemetery path,
asserting that (a) campaign auto-resumes, (b) each transition
creates a scene_transition event on the outgoing scene, (c) per-
visit audits enqueue, (d) revisit framing fires on the second
arrival at cemetery.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 21: Scope `Play::SceneResetsController` to current visit only

**Background:** Today's Reset wipes every event and LLM call on a scene. With revisitable scenes, that would destroy prior-visit history when the player just wanted to retry the current entry. Limit the destruction to events with `occurred_at > current_visit_started_at`.

**Files:**
- Modify: `app/models/scene.rb` (add `current_visit_started_at`, `current_visit_events`)
- Modify: `app/controllers/play/scene_resets_controller.rb`
- Modify: `app/components/play/scenes/play_component.html.erb` (confirm-dialog text)
- Test: `spec/requests/play/scene_resets_spec.rb`

- [ ] **Step 1: Write the failing request spec**

Create `spec/requests/play/scene_resets_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe "Play::SceneResets", type: :request do
  let(:user)     { create(:user) }
  let(:campaign) { create(:campaign, user:) }
  let(:scene)    { create(:scene, campaign:) }
  let(:other)    { create(:scene, campaign:) }

  before { sign_in user }

  context "on a revisit (prior arrival exists)" do
    let!(:visit1_narration) {
      create(:event, scene:, kind: "narration",
             payload: { "text" => "visit 1 narration", "status" => "complete" },
             occurred_at: 5.minutes.ago)
    }
    let!(:outbound) {
      create(:event, scene:, kind: "scene_transition",
             payload: { "from_scene_id" => scene.id, "to_scene_id" => other.id },
             occurred_at: 4.minutes.ago)
    }
    let!(:return_transition) {
      create(:event, scene: other, kind: "scene_transition",
             payload: { "from_scene_id" => other.id, "to_scene_id" => scene.id },
             occurred_at: 2.minutes.ago)
    }
    let!(:visit2_narration) {
      create(:event, scene:, kind: "narration",
             payload: { "text" => "visit 2 narration", "status" => "complete" },
             occurred_at: 1.minute.ago)
    }

    it "clears only current-visit events; prior-visit events stay" do
      post play_campaign_scene_reset_path(campaign, scene)

      expect { visit1_narration.reload }.not_to raise_error
      expect { outbound.reload         }.not_to raise_error
      expect { return_transition.reload }.not_to raise_error
      expect { visit2_narration.reload }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it "clears only LLM calls created after the visit started" do
      old_call = create(:llm_call, scene:, created_at: 10.minutes.ago)
      new_call = create(:llm_call, scene:, created_at: 30.seconds.ago)
      post play_campaign_scene_reset_path(campaign, scene)
      expect { old_call.reload }.not_to raise_error
      expect { new_call.reload }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  context "on a first visit (no prior arrivals)" do
    let!(:event) {
      create(:event, scene:, kind: "narration",
             payload: { "text" => "first visit", "status" => "complete" })
    }

    it "clears everything (current visit IS the whole scene)" do
      post play_campaign_scene_reset_path(campaign, scene)
      expect { event.reload }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end
end
```

- [ ] **Step 2: Run the spec; verify it fails**

```bash
bundle exec rspec spec/requests/play/scene_resets_spec.rb -fd
```

Expected: the "clears only current-visit events" example FAILS — current controller wipes everything.

- [ ] **Step 3: Add visit helpers to `Scene`**

Edit `app/models/scene.rb` — add below `events_in_visit_ending_at` (introduced in Task 12):

```ruby
  def current_visit_started_at
    prior_entry = Event.joins(:scene)
                       .where(scenes: { campaign_id: campaign_id })
                       .where(kind: "scene_transition")
                       .where("payload ->> 'to_scene_id' = ?", id.to_s)
                       .order(occurred_at: :desc).first
    prior_entry&.occurred_at
  end

  def current_visit_events
    started = current_visit_started_at
    scope = events
    scope = scope.where("occurred_at > ?", started) if started
    scope.order(:occurred_at, :id)
  end
```

- [ ] **Step 4: Rewrite `Play::SceneResetsController#create` to scope deletion**

Replace `app/controllers/play/scene_resets_controller.rb`:

```ruby
module Play
  # Alpha-only: clear the CURRENT VISIT's play history (events + LLM calls)
  # so the player can retry from a clean re-entry. Prior visits to this
  # scene are preserved.
  class SceneResetsController < ::ApplicationController
    def create
      Rails.logger.info("[SceneReset] ENTER scene_id=#{params[:scene_id]} user=#{current_user&.id}")
      scene = Scene.find(params[:scene_id])
      raise ActiveRecord::RecordNotFound unless current_user.campaigns.exists?(id: scene.campaign_id)

      started = scene.current_visit_started_at
      event_ids = scene.current_visit_events.pluck(:id)

      Event.transaction do
        Event.where(id: event_ids).destroy_all
        llm_scope = LlmCall.where(scene_id: scene.id)
        llm_scope = llm_scope.where("created_at > ?", started) if started
        llm_scope.delete_all
      end
      Rails.logger.info("[SceneReset] DELETED scene=#{scene.id} events=#{event_ids.size} (visit_started_at=#{started})")

      notice = started ? "This visit cleared. The scene will reframe on load." :
                         "Scene history cleared. The scene will reframe on load."
      redirect_to play_campaign_scene_url(scene.campaign, scene),
                  notice: notice, status: :see_other
    end
  end
end
```

- [ ] **Step 5: Update the confirm-dialog text**

Edit `app/components/play/scenes/play_component.html.erb` — change the Reset button's `turbo_confirm` text:

```erb
    <%= button_to "Reset scene",
                  helpers.campaign_scene_reset_path(scene.campaign, scene),
                  method: :post,
                  form: { data: { turbo: false, turbo_confirm: "Clear events from this visit? Earlier visits to this scene are preserved." } },
                  class: "rounded border border-rose-800 px-3 py-1 text-sm text-rose-300 hover:bg-rose-900/40 hover:border-rose-600" %>
```

- [ ] **Step 6: Run the spec; verify it passes**

```bash
bundle exec rspec spec/requests/play/scene_resets_spec.rb -fd
```

Expected: all three examples PASS.

- [ ] **Step 7: Commit**

```bash
git add app/models/scene.rb app/controllers/play/scene_resets_controller.rb app/components/play/scenes/play_component.html.erb spec/requests/play/scene_resets_spec.rb
git commit -m "$(cat <<'EOF'
Scope Scene Reset to the current visit only

Revisitable scenes mean a full-history wipe destroys prior-visit
data the player wanted to keep. Reset now clears only events with
occurred_at > current_visit_started_at (the most recent transition
INTO this scene). First-visit behavior is unchanged.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Final verification

- [ ] **Run the full suite once more from main-merge perspective**

```bash
bundle exec rspec -fd
bundle exec rubocop
```

Both should be green.

- [ ] **Manual playtest** (per the spec's acceptance criterion)

Walk the Phandalin path on a local server with the seed loaded:

```bash
bin/rails db:reset && bin/rails db:seed
bin/rails server
```

Visit `lvh.me:3000/campaigns/<id>/play` and confirm:
- Auto-redirects to the cemetery scene.
- Declaring movement to the entrance hall produces a transition.
- The new scene loads with framing narration.
- Returning to cemetery fires a revisit framing.
- One `SceneAudit` row exists per transition (check via `Rails console`).

- [ ] **Open the polish follow-up sub-issue**

```bash
gh issue create --title "Phase 9 polish — better UX when player declares movement to a not-yet-defined scene" \
  --label "v2,phase-9-followup" \
  --body "$(cat <<'EOF'
Currently the narrator stops and asks the player to set up the new scene in admin, which forces a context switch.

Possible improvements:
- Narrator proposes a stub scene spec (title + one-line spatial blurb) that the player can accept inline to create the scene.
- A "quick scene" admin shortcut reachable from a banner on the play surface that returns the player to where they left off.
- Auto-create a placeholder scene from the player's declaration text and let admin enrich it later.

Defer until first playtest with #16's mechanism in hand reveals which option matches actual play patterns.

Tracks the deferred concern flagged in the Phase 9.3 spec:
docs/superpowers/specs/2026-05-19-v2-phase-9-3-scene-transitions-design.md

Part of #11.
EOF
)"
```

- [ ] **Close issue #16** when the manual playtest passes and the merge to main is complete.

---

## Self-review notes

**Spec coverage check:**
- Campaign auto-resume → Task 15 ✓
- Scene#slug + manifest → Tasks 1, 5, 6 ✓
- Narrator system prompt discipline → Task 7 ✓
- PromptBuilder manifest injection → Task 8 ✓
- TransitionMarkerParser → Task 10 ✓
- SceneTransitionService → Task 11 ✓
- SceneAudit per-visit + new SceneAuditJob signature → Tasks 3, 12 ✓
- NarrationJob post-process hook → Task 13 ✓
- Revisit framing on arrival → Tasks 9, 14 ✓
- Remove "Scenes ▾" → Task 18 ✓
- Remove ScenePickerComponent + close scene → Task 19 ✓
- Polish follow-up sub-issue → Final verification ✓
- Admin form updates → Tasks 16, 17 ✓
- Phandalin seed → Task 4 ✓
- Integration spec → Task 20 ✓

**Open implementation choices flagged in spec (resolved here):**
- Service vs controller: PORO service (Task 11) ✓
- Auto-fire revisit framing vs wait: auto-fire (Tasks 9, 14) ✓
- Slug field UX: read-only after create, param still permitted (Task 17) ✓
