# Campaign Show Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the inline-sections campaign show with a URL-routed tabbed layout (Scenes / Factions / NPCs / PCs), sharing a campaign-header card across every campaign-scoped admin page. Drop chaos factor entirely.

**Architecture:** Each tab is its own controller `#index` action rendering an IndexComponent that includes a shared `Admin::Campaigns::HeaderComponent` + `Admin::Campaigns::TabsComponent` above the per-resource list. The campaign show route becomes a redirect to the scenes tab. Header + tabs render on every detail page (show/new/edit) under `/campaigns/:id/*`. Server-rendered, no JavaScript.

**Tech Stack:** Rails 8, ViewComponent, Tailwind, RSpec.

**Spec:** [docs/superpowers/specs/2026-05-20-campaign-show-tabs-redesign-design.md](../specs/2026-05-20-campaign-show-tabs-redesign-design.md)

---

## File Structure

**New components (3 components, 6 files):**
- `app/components/admin/campaigns/header_component.{rb,html.erb}`
- `app/components/admin/campaigns/tabs_component.{rb,html.erb}`
- `app/components/admin/scenes/index_component.{rb,html.erb}`

**New specs (3):**
- `spec/components/admin/campaigns/header_component_spec.rb`
- `spec/components/admin/campaigns/tabs_component_spec.rb`
- `spec/components/admin/scenes/index_component_spec.rb`

**Modified controllers (4):**
- `app/controllers/admin/campaigns_controller.rb` — `#show` becomes redirect.
- `app/controllers/admin/scenes_controller.rb` — `#index` renders (was redirect).
- `app/controllers/admin/factions_controller.rb` — `#index` renders.
- `app/controllers/admin/npcs_controller.rb` — `#index` renders.

**Modified component templates (~15) and classes (1):**
- `app/components/admin/factions/{index,show,form}_component.html.erb` — chrome added; back link removed from show.
- `app/components/admin/npcs/{index,show,form}_component.html.erb` — chrome added; back link removed from show.
- `app/components/admin/faction_secrets/{show,form}_component.html.erb` — chrome added; back link removed from show. Form classes need `campaign:` already (verified).
- `app/components/admin/npc_secrets/{show,form}_component.html.erb` — chrome added; back link removed from show.
- `app/components/admin/scenes/form_component.html.erb` — chrome added.
- `app/components/admin/scene_audits/show_component.html.erb` — chrome added.
- `app/components/admin/player_characters/{index,show,form}_component.html.erb` — restyled (table → ul/li layout) with chrome.
- `app/components/admin/player_characters/row_component.html.erb` — `<tr>` → `<li>` flex layout.
- `app/components/admin/player_characters/row_component.rb` — minor: needs `campaign:` access for path helpers (already passes campaign via initializer).

**Modified specs (~10):**
- `spec/requests/admin/campaigns_spec.rb` — show now redirects to scenes.
- `spec/requests/admin/scenes_spec.rb` — `#index` test flipped from redirect to render.
- `spec/requests/admin/factions_spec.rb` — `#index` test flipped.
- `spec/requests/admin/npcs_spec.rb` — `#index` test flipped.
- `spec/requests/admin/player_characters_spec.rb` — assertions updated for new chrome.
- `spec/components/admin/factions/{index,show}_component_spec.rb` — chrome assertions added, back-link removed.
- `spec/components/admin/npcs/{index,show}_component_spec.rb` — chrome assertions added, back-link removed.
- `spec/components/admin/faction_secrets/show_component_spec.rb` — chrome assertion added, back-link removed.
- `spec/components/admin/npc_secrets/show_component_spec.rb` — chrome assertion added, back-link removed.

**Deleted files:**
- `app/components/admin/campaigns/show_component.{rb,html.erb}`
- `app/components/admin/campaigns/chaos_factor_component.{rb,html.erb}`
- `app/controllers/admin/chaos_factors_controller.rb`
- `spec/components/admin/campaigns/show_component_spec.rb`
- `spec/components/admin/campaigns/chaos_factor_component_spec.rb`
- `spec/requests/admin/chaos_factors_spec.rb`
- `spec/components/previews/admin/campaigns/chaos_factor_component_preview.rb`

**Database migration (1):**
- `db/migrate/*_remove_chaos_factor_from_campaigns.rb`

---

## Reference patterns

Before starting, an engineer unfamiliar with the codebase should know:

- Admin pages use Tailwind dark-slate styling (`bg-slate-900 text-slate-100`).
- ViewComponents use `helpers.` proxy for route helpers in templates.
- Form components infer `form_url`/`form_method` from `model.persisted?`.
- Authentication is via `Admin::ApplicationController` (Devise's `authenticate_user!`). Authorization is scoped via `current_user.campaigns.find(...)` — no Pundit.
- Capybara in this codebase does NOT accept regex matchers in `have_link`/`have_button`. Use exact strings; `have_text("substring")` is fine for partial text.
- Specs run on Ruby 4.0.2 via RVM. Bundle commands work normally inside the worktree.

**`helpers.admin_campaign_*_path` route helpers** (full list relevant to this plan):

| Path | Helper |
|---|---|
| `/campaigns/:id` | `admin_campaign_path(c)` |
| `/campaigns/:id/edit` | `edit_admin_campaign_path(c)` |
| `/campaigns/:id/scenes` | `admin_campaign_scenes_path(c)` |
| `/campaigns/:id/factions` | `admin_campaign_factions_path(c)` |
| `/campaigns/:id/npcs` | `admin_campaign_npcs_path(c)` |
| `/campaigns/:id/player_characters` | `admin_campaign_player_characters_path(c)` |

---

## Plan ordering

Tasks 1–3 remove chaos factor cleanly (deletions first, then migration). Tasks 4–5 build the shared chrome components. Task 6 builds the new Scenes::IndexComponent. Tasks 7–9 flip each of the four controllers from redirect to render. Tasks 10–16 add chrome to detail templates and restyle PCs. Task 17 removes the old campaign show. Task 18 is final smoke.

---

### Task 1: Remove chaos factor controller, route, component, and specs

**Files:**
- Delete: `app/controllers/admin/chaos_factors_controller.rb`
- Delete: `app/components/admin/campaigns/chaos_factor_component.rb`
- Delete: `app/components/admin/campaigns/chaos_factor_component.html.erb`
- Delete: `spec/components/admin/campaigns/chaos_factor_component_spec.rb`
- Delete: `spec/requests/admin/chaos_factors_spec.rb`
- Delete: `spec/components/previews/admin/campaigns/chaos_factor_component_preview.rb`
- Modify: `config/routes/admin.rb`
- Modify: `app/components/admin/campaigns/show_component.html.erb` (remove the ChaosFactorComponent render line)

- [ ] **Step 1: Delete the chaos-factor files**

```bash
rm app/controllers/admin/chaos_factors_controller.rb
rm app/components/admin/campaigns/chaos_factor_component.rb
rm app/components/admin/campaigns/chaos_factor_component.html.erb
rm spec/components/admin/campaigns/chaos_factor_component_spec.rb
rm spec/requests/admin/chaos_factors_spec.rb
rm spec/components/previews/admin/campaigns/chaos_factor_component_preview.rb
```

- [ ] **Step 2: Remove the route declaration**

Open `config/routes/admin.rb` and delete the chaos_factor resource line. After the change, the campaigns block should look like:

```ruby
resources :campaigns do
  resources :player_characters

  resources :factions do
    resources :faction_secrets, except: [ :index ]
  end

  resources :npcs do
    resources :npc_secrets, except: [ :index ]
  end

  resources :scenes do
    resource :audit, only: [ :show ], controller: "scene_audits"
    resources :scene_secrets

    member do
      post :move_up
      post :move_down
    end
  end
end
```

(The `resource :chaos_factor, only: [ :update ], controller: "chaos_factors"` line is removed.)

- [ ] **Step 3: Remove the ChaosFactorComponent render line from the campaign show template**

Edit `app/components/admin/campaigns/show_component.html.erb`. Delete this line:

```erb
    <%= render Admin::Campaigns::ChaosFactorComponent.new(campaign: campaign) %>
```

(The campaign show template will be fully deleted in a later task. This intermediate edit prevents the file from referencing a now-missing constant.)

- [ ] **Step 4: Run RSpec to verify nothing else broke**

Run: `bundle exec rspec spec/requests/admin/ spec/components/admin/`
Expected: still passes (we haven't yet removed the column or model validation, so factory defaults still work).

If anything in the admin suite fails referencing chaos_factor, surface it — there should be no in-admin-suite references after these deletions.

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "Remove chaos factor admin surface (#17 followup)"
```

---

### Task 2: Strip chaos factor from model, factories, and unrelated specs

**Files:**
- Modify: `app/models/campaign.rb`
- Modify: `spec/models/campaign_spec.rb`
- Modify: `spec/factories/campaigns.rb`
- Modify: `spec/components/play/scenes/input_dock_component_spec.rb`
- Modify: `spec/components/previews/play/dice/form_component_preview.rb`
- Modify: `spec/components/previews/play/scenes/input_dock_component_preview.rb`
- Modify: `spec/system/phase_7_play_mechanics_spec.rb` (if it references chaos_factor)

- [ ] **Step 1: Remove the validation from `Campaign` model**

Open `app/models/campaign.rb`. Find any `validates :chaos_factor, ...` line and delete it. Update the schema comment block at the top of the file to remove the `chaos_factor` row.

For example, if the file contains:

```ruby
# == Schema Information
# ...
#  chaos_factor      :integer          default(5), not null
# ...
class Campaign < ApplicationRecord
  ...
  validates :chaos_factor, numericality: { only_integer: true, in: 1..9 }
  ...
end
```

Remove both the schema comment line and the `validates :chaos_factor` line.

- [ ] **Step 2: Remove chaos_factor tests from the model spec**

Open `spec/models/campaign_spec.rb`. Delete every `it` block or `describe` block that tests `:chaos_factor` validation (numericality, range, presence, default). Keep all other tests untouched.

- [ ] **Step 3: Remove chaos_factor from factory and preview files**

Open `spec/factories/campaigns.rb`. Remove the `chaos_factor` line from the schema comment (top of file).

Open `spec/components/previews/play/dice/form_component_preview.rb`. Search for `chaos_factor` (line 21 per the survey) and remove the attribute from any campaign creation. The default in the column will still be 5 until the migration runs, so the preview should still work.

Open `spec/components/previews/play/scenes/input_dock_component_preview.rb` (line 5) and do the same.

Open `spec/components/play/scenes/input_dock_component_spec.rb` (line 5) and do the same.

- [ ] **Step 4: Update phase_7 system spec if it references chaos_factor**

Open `spec/system/phase_7_play_mechanics_spec.rb` and check lines 6 and 58. If those lines `create(:campaign, chaos_factor: N)`, remove the `chaos_factor:` argument. The system test is in the pre-existing-failure set, so we're not trying to fix it here — just preventing a syntax-level break.

- [ ] **Step 5: Run RSpec**

Run: `bundle exec rspec spec/models/campaign_spec.rb spec/components/admin/ spec/requests/admin/`
Expected: passes. The play-side previews and system spec are not in the routine admin sweep.

Also run: `grep -rn "chaos_factor" --include="*.rb" --include="*.erb" .`
Expected output: only `db/schema.rb` (table definition), `app/models/campaign.rb` annotation block comment (if you didn't catch it in step 1 — go back and remove), and `db/migrate/20260514203131_add_chaos_factor_to_campaigns.rb` (the original migration, untouched).

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "Strip chaos_factor from model, factories, and previews (#17 followup)"
```

---

### Task 3: Drop the chaos_factor column

**Files:**
- Create: `db/migrate/*_remove_chaos_factor_from_campaigns.rb`
- Modify: `db/schema.rb` (auto-updated by `db:migrate`)

- [ ] **Step 1: Generate the migration**

Run: `cd /Users/barriault/dnd/gygaxagain/.claude/worktrees/compassionate-poincare-40135b && bin/rails generate migration RemoveChaosFactorFromCampaigns chaos_factor:integer`
Expected: a new file is created at `db/migrate/<timestamp>_remove_chaos_factor_from_campaigns.rb`.

- [ ] **Step 2: Edit the migration body**

Open the generated migration. Replace the body so it reads:

```ruby
class RemoveChaosFactorFromCampaigns < ActiveRecord::Migration[8.0]
  def change
    remove_column :campaigns, :chaos_factor, :integer, default: 5, null: false
  end
end
```

The `default:` and `null:` arguments are required for the migration to be reversible.

- [ ] **Step 3: Run the migration**

Run: `bin/rails db:migrate`
Expected: `== <timestamp> RemoveChaosFactorFromCampaigns: migrating ====...== <timestamp> RemoveChaosFactorFromCampaigns: migrated`. `db/schema.rb` gets regenerated and no longer contains the `chaos_factor` column.

- [ ] **Step 4: Verify schema and tests**

Run: `grep -n "chaos_factor" db/schema.rb`
Expected: no output (column gone).

Run: `bundle exec rspec spec/models/campaign_spec.rb spec/components/admin/ spec/requests/admin/`
Expected: passes.

- [ ] **Step 5: Commit**

```bash
git add db/migrate/ db/schema.rb
git commit -m "Drop chaos_factor column from campaigns (#17 followup)"
```

---

### Task 4: HeaderComponent + spec

**Files:**
- Create: `app/components/admin/campaigns/header_component.rb`
- Create: `app/components/admin/campaigns/header_component.html.erb`
- Create: `spec/components/admin/campaigns/header_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/campaigns/header_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::Campaigns::HeaderComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign, name: "The Drowned Goose", description: "Solo D&D in the dockyards.") }

  it "renders the campaign name" do
    render_inline(described_class.new(campaign: campaign))

    expect(page).to have_text("The Drowned Goose")
  end

  it "renders the description when present" do
    render_inline(described_class.new(campaign: campaign))

    expect(page).to have_text("Solo D&D in the dockyards.")
  end

  it "omits the description block when the campaign has no description" do
    campaign.update!(description: nil)

    render_inline(described_class.new(campaign: campaign))

    expect(page).not_to have_text("Solo D&D")
  end

  it "renders an Edit link to the campaign edit page" do
    render_inline(described_class.new(campaign: campaign))

    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
  end

  it "renders a Delete button targeting the campaign with turbo_confirm" do
    render_inline(described_class.new(campaign: campaign))

    expect(page).to have_css(
      "form[action='#{admin_campaign_path(campaign)}'][method='post']"
    )
    expect(page).to have_button("Delete")
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/campaigns/header_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::Campaigns::HeaderComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/campaigns/header_component.rb`:

```ruby
module Admin
  module Campaigns
    class HeaderComponent < ViewComponent::Base
      def initialize(campaign:)
        @campaign = campaign
      end

      attr_reader :campaign
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/campaigns/header_component.html.erb`:

```erb
<div class="border border-slate-700 rounded-lg bg-slate-800 overflow-hidden">
  <div class="bg-slate-900 px-4 py-2 text-xs uppercase tracking-widest text-slate-400 border-b border-slate-700">
    Campaign
  </div>
  <div class="px-6 py-5">
    <div class="flex items-start justify-between gap-4">
      <div class="flex-1 min-w-0">
        <h1 class="text-3xl font-bold tracking-tight text-slate-100"><%= campaign.name %></h1>
        <% if campaign.description.present? %>
          <p class="mt-2 text-slate-300"><%= campaign.description %></p>
        <% end %>
      </div>
      <div class="flex items-center gap-2 shrink-0">
        <%= link_to "Edit",
                    helpers.edit_admin_campaign_path(campaign),
                    class: "rounded bg-slate-100 px-3 py-1 text-sm font-semibold text-slate-900 hover:bg-white" %>
        <%= button_to "Delete",
                      helpers.admin_campaign_path(campaign),
                      method: :delete,
                      data: { turbo_confirm: "Delete '#{campaign.name}'? This cannot be undone." },
                      class: "rounded bg-rose-700 px-3 py-1 text-sm font-semibold text-white hover:bg-rose-600" %>
      </div>
    </div>
  </div>
</div>
```

- [ ] **Step 5: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/campaigns/header_component_spec.rb`
Expected: 5 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/campaigns/header_component.rb app/components/admin/campaigns/header_component.html.erb spec/components/admin/campaigns/header_component_spec.rb
git commit -m "Add Admin::Campaigns::HeaderComponent (#17 followup)"
```

---

### Task 5: TabsComponent + spec

**Files:**
- Create: `app/components/admin/campaigns/tabs_component.rb`
- Create: `app/components/admin/campaigns/tabs_component.html.erb`
- Create: `spec/components/admin/campaigns/tabs_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/campaigns/tabs_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::Campaigns::TabsComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }

  it "renders all four tab links" do
    render_inline(described_class.new(campaign: campaign, active: :scenes))

    expect(page).to have_link("Scenes", href: admin_campaign_scenes_path(campaign))
    expect(page).to have_link("Factions", href: admin_campaign_factions_path(campaign))
    expect(page).to have_link("NPCs", href: admin_campaign_npcs_path(campaign))
    expect(page).to have_link("PCs", href: admin_campaign_player_characters_path(campaign))
  end

  it "marks the active tab with active styling" do
    render_inline(described_class.new(campaign: campaign, active: :factions))

    expect(page).to have_css("a.border-slate-100", text: "Factions")
  end

  it "marks non-active tabs with muted styling" do
    render_inline(described_class.new(campaign: campaign, active: :factions))

    expect(page).to have_css("a.text-slate-400", text: "Scenes")
    expect(page).to have_css("a.text-slate-400", text: "NPCs")
    expect(page).to have_css("a.text-slate-400", text: "PCs")
  end

  it "renders zero counts for an empty campaign" do
    render_inline(described_class.new(campaign: campaign, active: :scenes))

    # Each tab label includes a 0 count when the collection is empty.
    expect(page).to have_text("Scenes 0")
    expect(page).to have_text("Factions 0")
    expect(page).to have_text("NPCs 0")
    expect(page).to have_text("PCs 0")
  end

  it "renders accurate counts when collections exist" do
    create_list(:scene, 2, campaign: campaign)
    create_list(:faction, 3, campaign: campaign)
    create(:npc, campaign: campaign)
    create_list(:player_character, 4, campaign: campaign)

    render_inline(described_class.new(campaign: campaign, active: :scenes))

    expect(page).to have_text("Scenes 2")
    expect(page).to have_text("Factions 3")
    expect(page).to have_text("NPCs 1")
    expect(page).to have_text("PCs 4")
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/campaigns/tabs_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::Campaigns::TabsComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/campaigns/tabs_component.rb`:

```ruby
module Admin
  module Campaigns
    class TabsComponent < ViewComponent::Base
      TABS = [
        { key: :scenes,             label: "Scenes",   path_helper: :admin_campaign_scenes_path,             count_method: :scenes },
        { key: :factions,           label: "Factions", path_helper: :admin_campaign_factions_path,           count_method: :factions },
        { key: :npcs,               label: "NPCs",     path_helper: :admin_campaign_npcs_path,               count_method: :npcs },
        { key: :player_characters,  label: "PCs",      path_helper: :admin_campaign_player_characters_path,  count_method: :player_characters }
      ].freeze

      def initialize(campaign:, active:)
        @campaign = campaign
        @active = active
      end

      attr_reader :campaign, :active

      def tabs
        TABS.map do |t|
          {
            key: t[:key],
            label: t[:label],
            href: helpers.send(t[:path_helper], campaign),
            count: campaign.public_send(t[:count_method]).count,
            active?: t[:key] == active
          }
        end
      end
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/campaigns/tabs_component.html.erb`:

```erb
<div class="mt-6 flex gap-6 border-b border-slate-700 px-1">
  <% tabs.each do |tab| %>
    <% if tab[:active?] %>
      <a href="<%= tab[:href] %>"
         class="py-3 text-sm font-semibold text-slate-100 border-b-2 border-slate-100 -mb-px"
         aria-current="page"
      ><%= tab[:label] %> <span class="text-slate-500 font-normal"><%= tab[:count] %></span></a>
    <% else %>
      <a href="<%= tab[:href] %>"
         class="py-3 text-sm font-medium text-slate-400 hover:text-slate-200"
      ><%= tab[:label] %> <span class="text-slate-600 font-normal"><%= tab[:count] %></span></a>
    <% end %>
  <% end %>
</div>
```

- [ ] **Step 5: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/campaigns/tabs_component_spec.rb`
Expected: 5 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/campaigns/tabs_component.rb app/components/admin/campaigns/tabs_component.html.erb spec/components/admin/campaigns/tabs_component_spec.rb
git commit -m "Add Admin::Campaigns::TabsComponent (#17 followup)"
```

---

### Task 6: Scenes::IndexComponent + spec

**Files:**
- Create: `app/components/admin/scenes/index_component.rb`
- Create: `app/components/admin/scenes/index_component.html.erb`
- Create: `spec/components/admin/scenes/index_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/scenes/index_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::Scenes::IndexComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign, name: "The Drowned Goose") }

  it "renders the campaign header" do
    render_inline(described_class.new(campaign: campaign, scenes: campaign.scenes.order(:position)))

    expect(page).to have_text("The Drowned Goose")
    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
  end

  it "renders the tabs with Scenes active" do
    render_inline(described_class.new(campaign: campaign, scenes: campaign.scenes.order(:position)))

    expect(page).to have_css("a.border-slate-100", text: "Scenes")
    expect(page).to have_css("a.text-slate-400", text: "Factions")
  end

  it "renders the Scenes heading and a New scene link" do
    render_inline(described_class.new(campaign: campaign, scenes: campaign.scenes.order(:position)))

    expect(page).to have_text("Scenes")
    expect(page).to have_link("New scene", href: new_admin_campaign_scene_path(campaign))
  end

  it "renders the empty state when there are no scenes" do
    render_inline(described_class.new(campaign: campaign, scenes: campaign.scenes.order(:position)))

    expect(page).to have_text("No scenes yet")
  end

  it "renders one row per scene when scenes exist" do
    create(:scene, campaign: campaign, title: "Tavern at Dusk")
    create(:scene, campaign: campaign, title: "Dockside Pursuit")

    render_inline(described_class.new(campaign: campaign, scenes: campaign.scenes.order(:position)))

    expect(page).to have_text("Tavern at Dusk")
    expect(page).to have_text("Dockside Pursuit")
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/scenes/index_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::Scenes::IndexComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/scenes/index_component.rb`:

```ruby
module Admin
  module Scenes
    class IndexComponent < ViewComponent::Base
      def initialize(campaign:, scenes:)
        @campaign = campaign
        @scenes = scenes
      end

      attr_reader :campaign, :scenes
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/scenes/index_component.html.erb`:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: campaign, active: :scenes) %>

    <div class="mt-8">
      <div class="flex items-center justify-between">
        <h2 class="text-xl font-semibold">Scenes</h2>
        <%= link_to "New scene",
                    helpers.new_admin_campaign_scene_path(campaign),
                    class: "text-sm uppercase tracking-widest text-slate-300 hover:text-slate-100" %>
      </div>

      <% if scenes.any? %>
        <ul class="mt-6 divide-y divide-slate-800">
          <% scenes.each do |scene| %>
            <%= render Admin::Scenes::RowComponent.new(scene: scene) %>
          <% end %>
        </ul>
      <% else %>
        <p class="mt-8 text-slate-400">No scenes yet. Create one to start playing.</p>
      <% end %>
    </div>
  </div>
</div>
```

- [ ] **Step 5: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/scenes/index_component_spec.rb`
Expected: 5 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/scenes/index_component.rb app/components/admin/scenes/index_component.html.erb spec/components/admin/scenes/index_component_spec.rb
git commit -m "Add Admin::Scenes::IndexComponent (#17 followup)"
```

---

### Task 7: Flip ScenesController#index from redirect to render

**Files:**
- Modify: `app/controllers/admin/scenes_controller.rb`
- Modify: `spec/requests/admin/scenes_spec.rb`

- [ ] **Step 1: Update the request spec**

Open `spec/requests/admin/scenes_spec.rb`. Find the existing `describe "GET /campaigns/:campaign_id/scenes (index)"` block. Replace its body so it asserts a render rather than a redirect:

```ruby
  describe "GET /campaigns/:campaign_id/scenes (index)" do
    before { sign_in user }

    it "renders the scenes index page" do
      get "/campaigns/#{campaign.id}/scenes"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Scenes")
      expect(response.body).to include(campaign.name)
    end
  end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/requests/admin/scenes_spec.rb -e "renders the scenes index page"`
Expected: FAIL — the test now expects a `:ok` render but the controller still redirects.

- [ ] **Step 3: Update the controller**

Open `app/controllers/admin/scenes_controller.rb`. Replace the `index` action so it renders the new IndexComponent:

```ruby
    def index
      scenes = @campaign.scenes.order(:position)
      render Admin::Scenes::IndexComponent.new(campaign: @campaign, scenes: scenes)
    end
```

- [ ] **Step 4: Run, verify it passes**

Run: `bundle exec rspec spec/requests/admin/scenes_spec.rb`
Expected: all scenes specs pass.

- [ ] **Step 5: Commit**

```bash
git add app/controllers/admin/scenes_controller.rb spec/requests/admin/scenes_spec.rb
git commit -m "ScenesController#index renders the scenes tab (#17 followup)"
```

---

### Task 8: Flip FactionsController#index from redirect to render

**Files:**
- Modify: `app/controllers/admin/factions_controller.rb`
- Modify: `spec/requests/admin/factions_spec.rb`
- Modify: `app/components/admin/factions/index_component.html.erb`
- Modify: `spec/components/admin/factions/index_component_spec.rb`

- [ ] **Step 1: Update the IndexComponent template**

Open `app/components/admin/factions/index_component.html.erb`. Wrap the existing body with the full-page chrome + render the shared header and tabs. Replace the entire file contents with:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: campaign, active: :factions) %>

    <div class="mt-8">
      <div class="flex items-center justify-between">
        <h2 class="text-xl font-semibold">Factions</h2>
        <%= link_to "New faction",
                    helpers.new_admin_campaign_faction_path(campaign),
                    class: "text-sm uppercase tracking-widest text-slate-300 hover:text-slate-100" %>
      </div>

      <% if factions.any? %>
        <ul class="mt-6 divide-y divide-slate-800">
          <% factions.each do |faction| %>
            <%= render Admin::Factions::RowComponent.new(campaign: campaign, faction: faction) %>
          <% end %>
        </ul>
      <% else %>
        <p class="mt-8 text-slate-400">No factions yet. Create one to start populating the campaign.</p>
      <% end %>
    </div>
  </div>
</div>
```

- [ ] **Step 2: Update the IndexComponent spec to assert chrome**

Open `spec/components/admin/factions/index_component_spec.rb`. After the existing `it` blocks, add two more:

```ruby
  it "renders the campaign header" do
    render_inline(described_class.new(campaign: campaign, factions: campaign.factions))

    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
  end

  it "renders the tabs with Factions active" do
    render_inline(described_class.new(campaign: campaign, factions: campaign.factions))

    expect(page).to have_css("a.border-slate-100", text: "Factions")
  end
```

- [ ] **Step 3: Update the request spec**

Open `spec/requests/admin/factions_spec.rb`. Find `describe "GET /campaigns/:campaign_id/factions (index)"`. Replace its body:

```ruby
  describe "GET /campaigns/:campaign_id/factions (index)" do
    before { sign_in user }

    it "renders the factions index page" do
      get "/campaigns/#{campaign.id}/factions"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Factions")
      expect(response.body).to include(campaign.name)
    end
  end
```

- [ ] **Step 4: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/factions/index_component_spec.rb spec/requests/admin/factions_spec.rb`
Expected: FAILs — controller still redirects; new component-spec examples may also fail if `HeaderComponent`/`TabsComponent` integration is broken.

- [ ] **Step 5: Update the controller**

Open `app/controllers/admin/factions_controller.rb`. Replace the `index` action:

```ruby
    def index
      factions = @campaign.factions.order(:name)
      render Admin::Factions::IndexComponent.new(campaign: @campaign, factions: factions)
    end
```

- [ ] **Step 6: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/factions/index_component_spec.rb spec/requests/admin/factions_spec.rb`
Expected: all examples pass.

- [ ] **Step 7: Commit**

```bash
git add app/controllers/admin/factions_controller.rb spec/requests/admin/factions_spec.rb app/components/admin/factions/index_component.html.erb spec/components/admin/factions/index_component_spec.rb
git commit -m "FactionsController#index renders the factions tab (#17 followup)"
```

---

### Task 9: Flip NpcsController#index from redirect to render

**Files:**
- Modify: `app/controllers/admin/npcs_controller.rb`
- Modify: `spec/requests/admin/npcs_spec.rb`
- Modify: `app/components/admin/npcs/index_component.html.erb`
- Modify: `spec/components/admin/npcs/index_component_spec.rb`

- [ ] **Step 1: Update the IndexComponent template**

Open `app/components/admin/npcs/index_component.html.erb`. Replace the entire file contents with:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: campaign, active: :npcs) %>

    <div class="mt-8">
      <div class="flex items-center justify-between">
        <h2 class="text-xl font-semibold">NPCs</h2>
        <%= link_to "New NPC",
                    helpers.new_admin_campaign_npc_path(campaign),
                    class: "text-sm uppercase tracking-widest text-slate-300 hover:text-slate-100" %>
      </div>

      <% if npcs.any? %>
        <ul class="mt-6 divide-y divide-slate-800">
          <% npcs.each do |npc| %>
            <%= render Admin::Npcs::RowComponent.new(campaign: campaign, npc: npc) %>
          <% end %>
        </ul>
      <% else %>
        <p class="mt-8 text-slate-400">No NPCs yet. Create one to start populating the campaign.</p>
      <% end %>
    </div>
  </div>
</div>
```

- [ ] **Step 2: Update the IndexComponent spec to assert chrome**

Open `spec/components/admin/npcs/index_component_spec.rb`. Add two more `it` blocks (after the existing ones):

```ruby
  it "renders the campaign header" do
    render_inline(described_class.new(campaign: campaign, npcs: campaign.npcs))

    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
  end

  it "renders the tabs with NPCs active" do
    render_inline(described_class.new(campaign: campaign, npcs: campaign.npcs))

    expect(page).to have_css("a.border-slate-100", text: "NPCs")
  end
```

- [ ] **Step 3: Update the request spec**

Open `spec/requests/admin/npcs_spec.rb`. Find `describe "GET /campaigns/:campaign_id/npcs (index)"`. Replace its body:

```ruby
  describe "GET /campaigns/:campaign_id/npcs (index)" do
    before { sign_in user }

    it "renders the NPCs index page" do
      get "/campaigns/#{campaign.id}/npcs"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("NPCs")
      expect(response.body).to include(campaign.name)
    end
  end
```

- [ ] **Step 4: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/npcs/index_component_spec.rb spec/requests/admin/npcs_spec.rb`
Expected: FAILs.

- [ ] **Step 5: Update the controller**

Open `app/controllers/admin/npcs_controller.rb`. Replace the `index` action:

```ruby
    def index
      npcs = @campaign.npcs.order(:name)
      render Admin::Npcs::IndexComponent.new(campaign: @campaign, npcs: npcs)
    end
```

- [ ] **Step 6: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/npcs/index_component_spec.rb spec/requests/admin/npcs_spec.rb`
Expected: all examples pass.

- [ ] **Step 7: Commit**

```bash
git add app/controllers/admin/npcs_controller.rb spec/requests/admin/npcs_spec.rb app/components/admin/npcs/index_component.html.erb spec/components/admin/npcs/index_component_spec.rb
git commit -m "NpcsController#index renders the NPCs tab (#17 followup)"
```

---

### Task 10: Add chrome to Faction show and form templates; remove back link from show

**Files:**
- Modify: `app/components/admin/factions/show_component.html.erb`
- Modify: `app/components/admin/factions/form_component.html.erb`
- Modify: `spec/components/admin/factions/show_component_spec.rb`

- [ ] **Step 1: Update the show template**

Open `app/components/admin/factions/show_component.html.erb`. Replace the entire file contents with (changes: the `← Back to campaign` link is removed; the HeaderComponent + TabsComponent are added):

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: campaign, active: :factions) %>

    <div class="mt-8">
      <h1 class="text-3xl font-bold tracking-tight"><%= faction.name %></h1>
      <% if faction.public_description.present? %>
        <p class="mt-3 text-slate-300"><%= faction.public_description %></p>
      <% end %>

      <div class="mt-6 flex items-center gap-3">
        <%= link_to "Edit faction",
                    helpers.edit_admin_campaign_faction_path(campaign, faction),
                    class: "rounded bg-slate-100 px-3 py-1 text-sm font-semibold text-slate-900 hover:bg-white" %>
        <%= button_to "Delete faction",
                      helpers.admin_campaign_faction_path(campaign, faction),
                      method: :delete,
                      data: { turbo_confirm: "Delete '#{faction.name}'? This cannot be undone." },
                      class: "rounded bg-rose-700 px-3 py-1 text-sm font-semibold text-white hover:bg-rose-600" %>
      </div>

      <div class="mt-10">
        <div class="flex items-center justify-between">
          <h2 class="text-xl font-semibold">Secrets</h2>
          <%= link_to "New secret",
                      helpers.new_admin_campaign_faction_faction_secret_path(campaign, faction),
                      class: "text-sm uppercase tracking-widest text-slate-300 hover:text-slate-100" %>
        </div>

        <% if secrets.any? %>
          <ul class="mt-6 divide-y divide-slate-800">
            <% secrets.each do |secret| %>
              <%= render Admin::FactionSecrets::RowComponent.new(campaign: campaign, faction: faction, secret: secret) %>
            <% end %>
          </ul>
        <% else %>
          <p class="mt-8 text-slate-400">No secrets yet. Create one to record hidden state about this faction.</p>
        <% end %>
      </div>
    </div>
  </div>
</div>
```

- [ ] **Step 2: Update the show spec — drop the back-link assertion, add chrome assertions**

Open `spec/components/admin/factions/show_component_spec.rb`. Find the `it "renders a back link to the campaign"` block and DELETE it entirely. Then add two new `it` blocks just before the closing `end` of the outer describe:

```ruby
  it "renders the campaign header" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
  end

  it "renders the tabs with Factions active" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_css("a.border-slate-100", text: "Factions")
  end
```

- [ ] **Step 3: Update the form template**

Open `app/components/admin/factions/form_component.html.erb`. Wrap the existing form with the chrome by inserting the two render calls at the top of `<div class="mx-auto max-w-xl">`. Replace the file contents with:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: campaign, active: :factions) %>

    <div class="mt-8 mx-auto max-w-xl">
      <h1 class="text-3xl font-bold tracking-tight"><%= header %></h1>

      <% if faction.errors.any? %>
        <div class="mt-6 rounded border border-rose-700 bg-rose-950/40 px-4 py-3 text-sm text-rose-200">
          <p class="font-semibold">
            <%= pluralize(faction.errors.count, "error") %> prohibited this faction from being saved:
          </p>
          <ul class="mt-2 list-disc pl-5">
            <% faction.errors.full_messages.each do |msg| %>
              <li><%= msg %></li>
            <% end %>
          </ul>
        </div>
      <% end %>

      <%= form_with model: faction, url: form_url, method: form_method, local: true, class: "mt-8 space-y-6" do |f| %>
        <div>
          <%= f.label :name, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.text_field :name,
                           class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
        </div>

        <div>
          <%= f.label :public_description, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.text_area :public_description,
                          rows: 5,
                          class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
          <p class="mt-1 text-xs text-slate-500">Player-facing description. Hidden details go in the faction's secrets.</p>
        </div>

        <div class="flex items-center gap-4">
          <%= f.submit submit_label,
                       class: "rounded bg-slate-100 px-4 py-2 text-sm font-semibold text-slate-900 hover:bg-white" %>
          <%= link_to "Cancel",
                      helpers.admin_campaign_factions_path(campaign),
                      class: "text-sm text-slate-400 hover:text-slate-200" %>
        </div>
      <% end %>
    </div>
  </div>
</div>
```

(Note: the Cancel link is updated to target the factions index instead of the campaign show, since the campaign show now redirects there anyway and the form lives inside the factions tab.)

- [ ] **Step 4: Run, verify the spec changes pass**

Run: `bundle exec rspec spec/components/admin/factions/`
Expected: all faction component specs pass.

- [ ] **Step 5: Commit**

```bash
git add app/components/admin/factions/show_component.html.erb app/components/admin/factions/form_component.html.erb spec/components/admin/factions/show_component_spec.rb
git commit -m "Add chrome to Faction show/form, drop back link (#17 followup)"
```

---

### Task 11: Add chrome to FactionSecret show and form templates; remove back link from show

**Files:**
- Modify: `app/components/admin/faction_secrets/show_component.html.erb`
- Modify: `app/components/admin/faction_secrets/form_component.html.erb`
- Modify: `spec/components/admin/faction_secrets/show_component_spec.rb`

- [ ] **Step 1: Update the show template**

Open `app/components/admin/faction_secrets/show_component.html.erb`. Replace the file contents with (the `← Back to {faction.name}` link is removed):

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: campaign, active: :factions) %>

    <div class="mt-8">
      <h1 class="text-3xl font-bold tracking-tight"><%= secret.label %></h1>
      <p class="mt-1 text-sm text-slate-400">Secret of faction <%= faction.name %></p>

      <pre class="mt-6 whitespace-pre-wrap rounded bg-slate-800 p-4 text-sm text-slate-100"><%= secret.content %></pre>

      <div class="mt-6 flex items-center gap-3">
        <%= link_to "Edit",
                    helpers.edit_admin_campaign_faction_faction_secret_path(campaign, faction, secret),
                    class: "rounded bg-slate-100 px-3 py-1 text-sm font-semibold text-slate-900 hover:bg-white" %>
        <%= button_to "Delete",
                      helpers.admin_campaign_faction_faction_secret_path(campaign, faction, secret),
                      method: :delete,
                      data: { turbo_confirm: "Remove '#{secret.label}'?" },
                      class: "rounded bg-rose-700 px-3 py-1 text-sm font-semibold text-white hover:bg-rose-600" %>
      </div>
    </div>
  </div>
</div>
```

- [ ] **Step 2: Update the show spec**

Open `spec/components/admin/faction_secrets/show_component_spec.rb`. Find the existing `it` block that asserts `← Back to #{faction.name}` and update it to remove that assertion while keeping the Edit + Delete assertions. Add a new `it` block for chrome. The relevant section should become:

```ruby
  it "renders Edit and Delete affordances" do
    render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

    expect(page).to have_link("Edit", href: edit_admin_campaign_faction_faction_secret_path(campaign, faction, secret))
    expect(page).to have_button("Delete")
  end

  it "renders the campaign header and tabs with Factions active" do
    render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
    expect(page).to have_css("a.border-slate-100", text: "Factions")
  end
```

(The original "renders Edit, Delete, and Back affordances" test gets renamed and the Back-link assertion deleted.)

- [ ] **Step 3: Update the form template**

Open `app/components/admin/faction_secrets/form_component.html.erb`. Replace the file contents with:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: campaign, active: :factions) %>

    <div class="mt-8 mx-auto max-w-xl">
      <h1 class="text-3xl font-bold tracking-tight"><%= heading %></h1>
      <p class="mt-1 text-sm text-slate-400">For faction: <%= faction.name %></p>

      <% if secret.errors.any? %>
        <div class="mt-6 rounded border border-rose-700 bg-rose-950/40 px-4 py-3 text-sm text-rose-200">
          <p class="font-semibold">
            <%= pluralize(secret.errors.count, "error") %> prohibited this secret from being saved:
          </p>
          <ul class="mt-2 list-disc pl-5">
            <% secret.errors.full_messages.each do |msg| %>
              <li><%= msg %></li>
            <% end %>
          </ul>
        </div>
      <% end %>

      <%= form_with model: secret, url: form_url, method: form_method, local: true, class: "mt-8 space-y-6" do |f| %>
        <div>
          <%= f.label :label, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.text_field :label,
                           class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
        </div>

        <div>
          <%= f.label :content, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.text_area :content,
                          rows: 10,
                          class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
        </div>

        <div class="flex items-center gap-4">
          <%= f.submit submit_label,
                       class: "rounded bg-slate-100 px-4 py-2 text-sm font-semibold text-slate-900 hover:bg-white" %>
          <%= link_to "Cancel",
                      helpers.admin_campaign_faction_path(campaign, faction),
                      class: "text-sm text-slate-400 hover:text-slate-200" %>
        </div>
      <% end %>
    </div>
  </div>
</div>
```

- [ ] **Step 4: Run, verify**

Run: `bundle exec rspec spec/components/admin/faction_secrets/ spec/requests/admin/faction_secrets_spec.rb`
Expected: all examples pass.

- [ ] **Step 5: Commit**

```bash
git add app/components/admin/faction_secrets/show_component.html.erb app/components/admin/faction_secrets/form_component.html.erb spec/components/admin/faction_secrets/show_component_spec.rb
git commit -m "Add chrome to FactionSecret show/form, drop back link (#17 followup)"
```

---

### Task 12: Add chrome to NPC show and form templates; remove back link from show

**Files:**
- Modify: `app/components/admin/npcs/show_component.html.erb`
- Modify: `app/components/admin/npcs/form_component.html.erb`
- Modify: `spec/components/admin/npcs/show_component_spec.rb`

- [ ] **Step 1: Update the show template**

Open `app/components/admin/npcs/show_component.html.erb`. Replace the file contents with:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: campaign, active: :npcs) %>

    <div class="mt-8">
      <h1 class="text-3xl font-bold tracking-tight"><%= npc.name %></h1>
      <% if npc.location.present? %>
        <p class="mt-1 text-xs uppercase tracking-widest text-slate-500"><%= npc.location %></p>
      <% end %>
      <% if npc.public_description.present? %>
        <p class="mt-3 text-slate-300"><%= npc.public_description %></p>
      <% end %>

      <div class="mt-6 flex items-center gap-3">
        <%= link_to "Edit NPC",
                    helpers.edit_admin_campaign_npc_path(campaign, npc),
                    class: "rounded bg-slate-100 px-3 py-1 text-sm font-semibold text-slate-900 hover:bg-white" %>
        <%= button_to "Delete NPC",
                      helpers.admin_campaign_npc_path(campaign, npc),
                      method: :delete,
                      data: { turbo_confirm: "Delete '#{npc.name}'? This cannot be undone." },
                      class: "rounded bg-rose-700 px-3 py-1 text-sm font-semibold text-white hover:bg-rose-600" %>
      </div>

      <div class="mt-10">
        <div class="flex items-center justify-between">
          <h2 class="text-xl font-semibold">Secrets</h2>
          <%= link_to "New secret",
                      helpers.new_admin_campaign_npc_npc_secret_path(campaign, npc),
                      class: "text-sm uppercase tracking-widest text-slate-300 hover:text-slate-100" %>
        </div>

        <% if secrets.any? %>
          <ul class="mt-6 divide-y divide-slate-800">
            <% secrets.each do |secret| %>
              <%= render Admin::NpcSecrets::RowComponent.new(campaign: campaign, npc: npc, secret: secret) %>
            <% end %>
          </ul>
        <% else %>
          <p class="mt-8 text-slate-400">No secrets yet. Create one to record hidden state about this NPC.</p>
        <% end %>
      </div>
    </div>
  </div>
</div>
```

- [ ] **Step 2: Update the show spec**

Open `spec/components/admin/npcs/show_component_spec.rb`. Delete the existing `it "renders a back link to the campaign"` block. Add two new blocks just before the outer closing `end`:

```ruby
  it "renders the campaign header" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
  end

  it "renders the tabs with NPCs active" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_css("a.border-slate-100", text: "NPCs")
  end
```

- [ ] **Step 3: Update the form template**

Open `app/components/admin/npcs/form_component.html.erb`. Replace the file contents with:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: campaign, active: :npcs) %>

    <div class="mt-8 mx-auto max-w-xl">
      <h1 class="text-3xl font-bold tracking-tight"><%= header %></h1>

      <% if npc.errors.any? %>
        <div class="mt-6 rounded border border-rose-700 bg-rose-950/40 px-4 py-3 text-sm text-rose-200">
          <p class="font-semibold">
            <%= pluralize(npc.errors.count, "error") %> prohibited this NPC from being saved:
          </p>
          <ul class="mt-2 list-disc pl-5">
            <% npc.errors.full_messages.each do |msg| %>
              <li><%= msg %></li>
            <% end %>
          </ul>
        </div>
      <% end %>

      <%= form_with model: npc, url: form_url, method: form_method, local: true, class: "mt-8 space-y-6" do |f| %>
        <div>
          <%= f.label :name, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.text_field :name,
                           class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
        </div>

        <div>
          <%= f.label :location, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.text_field :location,
                           class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
        </div>

        <div>
          <%= f.label :public_description, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.text_area :public_description,
                          rows: 5,
                          class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
          <p class="mt-1 text-xs text-slate-500">Player-facing description. Hidden details go in the NPC's secrets.</p>
        </div>

        <div class="flex items-center gap-4">
          <%= f.submit submit_label,
                       class: "rounded bg-slate-100 px-4 py-2 text-sm font-semibold text-slate-900 hover:bg-white" %>
          <%= link_to "Cancel",
                      helpers.admin_campaign_npcs_path(campaign),
                      class: "text-sm text-slate-400 hover:text-slate-200" %>
        </div>
      <% end %>
    </div>
  </div>
</div>
```

- [ ] **Step 4: Run, verify**

Run: `bundle exec rspec spec/components/admin/npcs/ spec/requests/admin/npcs_spec.rb`
Expected: all examples pass.

- [ ] **Step 5: Commit**

```bash
git add app/components/admin/npcs/show_component.html.erb app/components/admin/npcs/form_component.html.erb spec/components/admin/npcs/show_component_spec.rb
git commit -m "Add chrome to NPC show/form, drop back link (#17 followup)"
```

---

### Task 13: Add chrome to NpcSecret show and form templates; remove back link from show

**Files:**
- Modify: `app/components/admin/npc_secrets/show_component.html.erb`
- Modify: `app/components/admin/npc_secrets/form_component.html.erb`
- Modify: `spec/components/admin/npc_secrets/show_component_spec.rb`

- [ ] **Step 1: Update the show template**

Open `app/components/admin/npc_secrets/show_component.html.erb`. Replace the contents with:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: campaign, active: :npcs) %>

    <div class="mt-8">
      <h1 class="text-3xl font-bold tracking-tight"><%= secret.label %></h1>
      <p class="mt-1 text-sm text-slate-400">Secret of NPC <%= npc.name %></p>

      <pre class="mt-6 whitespace-pre-wrap rounded bg-slate-800 p-4 text-sm text-slate-100"><%= secret.content %></pre>

      <div class="mt-6 flex items-center gap-3">
        <%= link_to "Edit",
                    helpers.edit_admin_campaign_npc_npc_secret_path(campaign, npc, secret),
                    class: "rounded bg-slate-100 px-3 py-1 text-sm font-semibold text-slate-900 hover:bg-white" %>
        <%= button_to "Delete",
                      helpers.admin_campaign_npc_npc_secret_path(campaign, npc, secret),
                      method: :delete,
                      data: { turbo_confirm: "Remove '#{secret.label}'?" },
                      class: "rounded bg-rose-700 px-3 py-1 text-sm font-semibold text-white hover:bg-rose-600" %>
      </div>
    </div>
  </div>
</div>
```

- [ ] **Step 2: Update the show spec**

Open `spec/components/admin/npc_secrets/show_component_spec.rb`. Find the `it` block that asserts the `← Back to #{npc.name}` link. Remove the back-link assertion (keep Edit + Delete). Add a new `it` block:

```ruby
  it "renders Edit and Delete affordances" do
    render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

    expect(page).to have_link("Edit", href: edit_admin_campaign_npc_npc_secret_path(campaign, npc, secret))
    expect(page).to have_button("Delete")
  end

  it "renders the campaign header and tabs with NPCs active" do
    render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

    expect(page).to have_link("Edit", href: edit_admin_campaign_path(campaign))
    expect(page).to have_css("a.border-slate-100", text: "NPCs")
  end
```

- [ ] **Step 3: Update the form template**

Open `app/components/admin/npc_secrets/form_component.html.erb`. Replace contents with:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: campaign, active: :npcs) %>

    <div class="mt-8 mx-auto max-w-xl">
      <h1 class="text-3xl font-bold tracking-tight"><%= heading %></h1>
      <p class="mt-1 text-sm text-slate-400">For NPC: <%= npc.name %></p>

      <% if secret.errors.any? %>
        <div class="mt-6 rounded border border-rose-700 bg-rose-950/40 px-4 py-3 text-sm text-rose-200">
          <p class="font-semibold">
            <%= pluralize(secret.errors.count, "error") %> prohibited this secret from being saved:
          </p>
          <ul class="mt-2 list-disc pl-5">
            <% secret.errors.full_messages.each do |msg| %>
              <li><%= msg %></li>
            <% end %>
          </ul>
        </div>
      <% end %>

      <%= form_with model: secret, url: form_url, method: form_method, local: true, class: "mt-8 space-y-6" do |f| %>
        <div>
          <%= f.label :label, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.text_field :label,
                           class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
        </div>

        <div>
          <%= f.label :content, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.text_area :content,
                          rows: 10,
                          class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
        </div>

        <div class="flex items-center gap-4">
          <%= f.submit submit_label,
                       class: "rounded bg-slate-100 px-4 py-2 text-sm font-semibold text-slate-900 hover:bg-white" %>
          <%= link_to "Cancel",
                      helpers.admin_campaign_npc_path(campaign, npc),
                      class: "text-sm text-slate-400 hover:text-slate-200" %>
        </div>
      <% end %>
    </div>
  </div>
</div>
```

- [ ] **Step 4: Run, verify**

Run: `bundle exec rspec spec/components/admin/npc_secrets/ spec/requests/admin/npc_secrets_spec.rb`
Expected: all examples pass.

- [ ] **Step 5: Commit**

```bash
git add app/components/admin/npc_secrets/show_component.html.erb app/components/admin/npc_secrets/form_component.html.erb spec/components/admin/npc_secrets/show_component_spec.rb
git commit -m "Add chrome to NpcSecret show/form, drop back link (#17 followup)"
```

---

### Task 14: Add chrome to Scene form and audit templates

**Files:**
- Modify: `app/components/admin/scenes/form_component.html.erb`
- Modify: `app/components/admin/scene_audits/show_component.html.erb`

- [ ] **Step 1: Update the scene form template**

Open `app/components/admin/scenes/form_component.html.erb`. Replace the contents with:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: campaign, active: :scenes) %>

    <div class="mt-8 mx-auto max-w-xl">
      <h1 class="text-3xl font-bold tracking-tight"><%= header %></h1>

      <% if scene.errors.any? %>
        <div class="mt-6 rounded border border-rose-700 bg-rose-950/40 px-4 py-3 text-sm text-rose-200">
          <p class="font-semibold">
            <%= pluralize(scene.errors.count, "error") %> prohibited this scene from being saved:
          </p>
          <ul class="mt-2 list-disc pl-5">
            <% scene.errors.full_messages.each do |msg| %>
              <li><%= msg %></li>
            <% end %>
          </ul>
        </div>
      <% end %>

      <%= form_with model: scene, url: form_url, method: form_method, local: true, class: "mt-8 space-y-6" do |f| %>
        <div>
          <%= f.label :title, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.text_field :title,
                           class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
        </div>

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

        <div>
          <%= f.label :summary, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.text_area :summary,
                          rows: 4,
                          class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
        </div>

        <div class="flex items-center gap-4">
          <%= f.submit submit_label,
                       class: "rounded bg-slate-100 px-4 py-2 text-sm font-semibold text-slate-900 hover:bg-white" %>
          <%= link_to "Cancel",
                      helpers.admin_campaign_scenes_path(campaign),
                      class: "text-sm text-slate-400 hover:text-slate-200" %>
        </div>
      <% end %>
    </div>
  </div>
</div>
```

- [ ] **Step 2: Update the scene audit template**

Open `app/components/admin/scene_audits/show_component.html.erb`. Read its current contents:

```
cat app/components/admin/scene_audits/show_component.html.erb
```

The file currently begins with a back-link wrapper like:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <div class="mb-2">
      <%= link_to "← Back to campaign",
                  helpers.admin_campaign_path(campaign),
                  class: "text-xs uppercase tracking-widest text-slate-400 hover:text-slate-200" %>
    </div>
    <%# ...audit body content... %>
```

Make a targeted two-part edit:

1. **Delete** the `<div class="mb-2">...</div>` block containing the `← Back to campaign` link (3-7 lines depending on exact formatting).
2. **Insert** these two render lines in the exact position the deleted div occupied:

```erb
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: scene.campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: scene.campaign, active: :scenes) %>
```

Do not touch any audit-body content below that point. The component's existing exposed local `campaign` or `scene.campaign` is whatever the existing template already references — if the template currently uses a bare `campaign` local, change the new render calls to use `campaign` instead of `scene.campaign` to stay consistent with whatever local is exposed by `Admin::SceneAudits::ShowComponent`. (Inspect the `.rb` file to confirm which is exposed.)

After the edit, the top of the file should be:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: scene.campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: scene.campaign, active: :scenes) %>
    <%# ...audit body content unchanged... %>
```

- [ ] **Step 3: Run, verify**

Run: `bundle exec rspec spec/components/admin/scenes/ spec/requests/admin/scenes_spec.rb`
Expected: all examples pass.

If there are existing scene_audits specs, also run those:
Run: `bundle exec rspec spec/components/admin/scene_audits/ 2>/dev/null` (silently skip if directory doesn't exist).

- [ ] **Step 4: Commit**

```bash
git add app/components/admin/scenes/form_component.html.erb app/components/admin/scene_audits/show_component.html.erb
git commit -m "Add chrome to Scene form and scene audit (#17 followup)"
```

---

### Task 15: Restyle PC index from `<table>` to `<ul>` with chrome

**Files:**
- Modify: `app/components/admin/player_characters/index_component.html.erb`
- Modify: `app/components/admin/player_characters/row_component.html.erb`
- Modify: `app/components/admin/player_characters/row_component.rb` (no signature change; verify)
- Modify: `spec/requests/admin/player_characters_spec.rb`

- [ ] **Step 1: Update the request spec**

Open `spec/requests/admin/player_characters_spec.rb`. The existing `GET index` test likely asserts the PC name appears on the page. Confirm or add the chrome assertions. The relevant test should become:

```ruby
  describe "GET /campaigns/:campaign_id/player_characters" do
    before { sign_in user }

    it "renders the PCs index page with the campaign header and tabs" do
      pc = create(:player_character, campaign: campaign, name: "Tav")

      get "/campaigns/#{campaign.id}/player_characters"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Tav")
      expect(response.body).to include(campaign.name)
      expect(response.body).to include("PCs")  # tab label
    end
  end
```

Keep all other existing examples in this file untouched.

- [ ] **Step 2: Run, verify the chrome assertion fails**

Run: `bundle exec rspec spec/requests/admin/player_characters_spec.rb`
Expected: FAIL — the campaign name isn't yet rendered on the PC index page.

- [ ] **Step 3: Replace the PC IndexComponent template**

Open `app/components/admin/player_characters/index_component.html.erb`. Replace the entire contents with:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: campaign, active: :player_characters) %>

    <div class="mt-8">
      <div class="flex items-center justify-between">
        <h2 class="text-xl font-semibold">Player Characters</h2>
        <%= link_to "New PC",
                    helpers.new_admin_campaign_player_character_path(campaign),
                    class: "text-sm uppercase tracking-widest text-slate-300 hover:text-slate-100" %>
      </div>

      <% if player_characters.any? %>
        <ul class="mt-6 divide-y divide-slate-800">
          <% player_characters.each do |pc| %>
            <%= render Admin::PlayerCharacters::RowComponent.new(campaign: campaign, player_character: pc) %>
          <% end %>
        </ul>
      <% else %>
        <p class="mt-8 text-slate-400">No player characters yet. Create one to populate the party.</p>
      <% end %>
    </div>
  </div>
</div>
```

- [ ] **Step 4: Replace the PC RowComponent template**

Open `app/components/admin/player_characters/row_component.html.erb`. Replace the entire `<tr>...</tr>` contents with the `<li>` flex layout matching the other resources:

```erb
<li class="py-4 flex items-start justify-between gap-4">
  <div class="flex-1 min-w-0">
    <p class="text-lg font-semibold">
      <%= link_to pc.name,
                  helpers.admin_campaign_player_character_path(campaign, pc),
                  class: "hover:text-white" %>
    </p>
    <p class="mt-1 text-xs uppercase tracking-widest text-slate-500">
      <%= [ pc.role, pc.class_name, "Level #{pc.level}" ].compact.reject(&:blank?).join(" · ") %>
    </p>
    <% if pc.pronouns.present? %>
      <p class="mt-1 text-sm text-slate-400"><%= pc.pronouns %></p>
    <% end %>
  </div>
  <div class="flex items-center gap-2 shrink-0">
    <%= link_to "Edit",
                helpers.edit_admin_campaign_player_character_path(campaign, pc),
                class: "text-sm text-slate-300 hover:text-slate-100" %>
    <%= button_to "Delete",
                  helpers.admin_campaign_player_character_path(campaign, pc),
                  method: :delete,
                  data: { turbo_confirm: "Remove #{pc.name}?" },
                  class: "text-sm text-rose-400 hover:text-rose-200" %>
  </div>
</li>
```

(The RowComponent class signature `initialize(campaign:, player_character:)` is unchanged.)

- [ ] **Step 5: Run, verify**

Run: `bundle exec rspec spec/requests/admin/player_characters_spec.rb`
Expected: all examples pass.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/player_characters/index_component.html.erb app/components/admin/player_characters/row_component.html.erb spec/requests/admin/player_characters_spec.rb
git commit -m "Restyle PC index and row to dark-slate list with chrome (#17 followup)"
```

---

### Task 16: Restyle PC show and form templates with chrome and dark theme

**Files:**
- Modify: `app/components/admin/player_characters/show_component.html.erb`
- Modify: `app/components/admin/player_characters/form_component.html.erb`

- [ ] **Step 1: Replace the PC show template**

Open `app/components/admin/player_characters/show_component.html.erb`. Replace the entire contents with:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: campaign, active: :player_characters) %>

    <div class="mt-8">
      <h1 class="text-3xl font-bold tracking-tight"><%= pc.name %></h1>
      <p class="mt-1 text-xs uppercase tracking-widest text-slate-500">
        <%= [ pc.role, pc.class_name, "Level #{pc.level}" ].compact.reject(&:blank?).join(" · ") %>
      </p>
      <% if pc.pronouns.present? %>
        <p class="mt-1 text-sm text-slate-400"><%= pc.pronouns %></p>
      <% end %>

      <% if pc.notes.present? %>
        <div class="mt-6">
          <h2 class="text-sm uppercase tracking-widest text-slate-400">Notes (DM-only)</h2>
          <pre class="mt-2 whitespace-pre-wrap rounded bg-slate-800 p-4 text-sm text-slate-100"><%= pc.notes %></pre>
        </div>
      <% end %>

      <div class="mt-6 flex items-center gap-3">
        <%= link_to "Edit",
                    helpers.edit_admin_campaign_player_character_path(campaign, pc),
                    class: "rounded bg-slate-100 px-3 py-1 text-sm font-semibold text-slate-900 hover:bg-white" %>
        <%= button_to "Delete",
                      helpers.admin_campaign_player_character_path(campaign, pc),
                      method: :delete,
                      data: { turbo_confirm: "Remove #{pc.name}?" },
                      class: "rounded bg-rose-700 px-3 py-1 text-sm font-semibold text-white hover:bg-rose-600" %>
      </div>
    </div>
  </div>
</div>
```

- [ ] **Step 2: Replace the PC form template**

Open `app/components/admin/player_characters/form_component.html.erb`. Replace the entire contents with:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <%= render Admin::Campaigns::HeaderComponent.new(campaign: campaign) %>
    <%= render Admin::Campaigns::TabsComponent.new(campaign: campaign, active: :player_characters) %>

    <div class="mt-8 mx-auto max-w-xl">
      <h1 class="text-3xl font-bold tracking-tight"><%= heading %></h1>

      <% if pc.errors.any? %>
        <div class="mt-6 rounded border border-rose-700 bg-rose-950/40 px-4 py-3 text-sm text-rose-200">
          <p class="font-semibold">
            <%= pluralize(pc.errors.count, "error") %> prohibited this PC from being saved:
          </p>
          <ul class="mt-2 list-disc pl-5">
            <% pc.errors.full_messages.each do |msg| %>
              <li><%= msg %></li>
            <% end %>
          </ul>
        </div>
      <% end %>

      <%= form_with model: pc, url: form_url, method: form_method, local: true, class: "mt-8 space-y-6" do |f| %>
        <div>
          <%= f.label :name, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.text_field :name,
                           class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
        </div>

        <div>
          <%= f.label :role, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.select :role, PlayerCharacter::ROLES.map { [ _1, _1 ] },
                       {},
                       class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
        </div>

        <div>
          <%= f.label :pronouns, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.text_field :pronouns,
                           class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
        </div>

        <div>
          <%= f.label :class_name, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.text_field :class_name,
                           class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
        </div>

        <div>
          <%= f.label :level, class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.number_field :level,
                             class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
        </div>

        <div>
          <%= f.label :notes, "Notes (DM-only)", class: "block text-sm uppercase tracking-widest text-slate-400" %>
          <%= f.text_area :notes,
                          rows: 6,
                          class: "mt-2 w-full rounded bg-slate-800 px-3 py-2 text-slate-100 focus:outline-none focus:ring-2 focus:ring-slate-500" %>
        </div>

        <div class="flex items-center gap-4">
          <%= f.submit submit,
                       class: "rounded bg-slate-100 px-4 py-2 text-sm font-semibold text-slate-900 hover:bg-white" %>
          <%= link_to "Cancel",
                      helpers.admin_campaign_player_characters_path(campaign),
                      class: "text-sm text-slate-400 hover:text-slate-200" %>
        </div>
      <% end %>
    </div>
  </div>
</div>
```

- [ ] **Step 3: Run, verify**

Run: `bundle exec rspec spec/requests/admin/player_characters_spec.rb`
Expected: all examples pass.

- [ ] **Step 4: Commit**

```bash
git add app/components/admin/player_characters/show_component.html.erb app/components/admin/player_characters/form_component.html.erb
git commit -m "Restyle PC show/form with chrome and dark theme (#17 followup)"
```

---

### Task 17: CampaignsController#show → redirect; delete the old show component

**Files:**
- Modify: `app/controllers/admin/campaigns_controller.rb`
- Modify: `spec/requests/admin/campaigns_spec.rb`
- Delete: `app/components/admin/campaigns/show_component.rb`
- Delete: `app/components/admin/campaigns/show_component.html.erb`
- Delete: `spec/components/admin/campaigns/show_component_spec.rb`

- [ ] **Step 1: Update the request spec**

Open `spec/requests/admin/campaigns_spec.rb`. Find the existing `describe "GET /campaigns/:id"` block (the show action). Replace the show-action examples so they assert a redirect to the scenes tab:

```ruby
  describe "GET /campaigns/:id" do
    before { sign_in user }

    it "redirects to the scenes tab" do
      get "/campaigns/#{campaign.id}"

      expect(response).to redirect_to("/campaigns/#{campaign.id}/scenes")
    end

    it "404s when the campaign belongs to another user" do
      other_user = create(:user)
      other_campaign = create(:campaign, user: other_user)

      get "/campaigns/#{other_campaign.id}"
      expect(response).to have_http_status(:not_found)
    end
  end
```

(Keep all other examples in the file — index, new, create, edit, update, destroy, auth boundary — untouched.)

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/requests/admin/campaigns_spec.rb -e "redirects to the scenes tab"`
Expected: FAIL — show still renders the (now broken) ShowComponent.

- [ ] **Step 3: Update the controller**

Open `app/controllers/admin/campaigns_controller.rb`. Replace the `show` action:

```ruby
    def show
      redirect_to admin_campaign_scenes_path(@campaign)
    end
```

- [ ] **Step 4: Delete the obsolete files**

```bash
rm app/components/admin/campaigns/show_component.rb
rm app/components/admin/campaigns/show_component.html.erb
rm spec/components/admin/campaigns/show_component_spec.rb
```

- [ ] **Step 5: Run, verify**

Run: `bundle exec rspec spec/requests/admin/campaigns_spec.rb spec/requests/admin/ spec/components/admin/`
Expected: all examples pass.

- [ ] **Step 6: Commit**

```bash
git add -A
git commit -m "CampaignsController#show redirects to scenes tab; remove old show component (#17 followup)"
```

---

### Task 18: Final smoke — full admin suite + lint + Brakeman

**Files:** none (verification only).

- [ ] **Step 1: Run the full admin suite**

Run: `bundle exec rspec spec/requests/admin/ spec/components/admin/`
Expected: all examples pass. If anything fails, surface the failures — they are likely fixable by the prior tasks' assertions.

- [ ] **Step 2: Run the full model + system + non-admin specs to confirm no regression**

Run: `bundle exec rspec spec/models/campaign_spec.rb`
Expected: passes.

Run: `bundle exec rspec spec/components/play/`
Expected: passes (chaos_factor previews already cleaned up in Task 2).

- [ ] **Step 3: Run RuboCop**

Run: `bundle exec rubocop`
Expected: no offenses introduced. If new offenses appear in files this branch touched, fix with `bundle exec rubocop -a` or manual edits. Don't fix unrelated pre-existing offenses.

- [ ] **Step 4: Run erb_lint**

Run: `bundle exec erb_lint --lint-all`
Expected: no offenses in the new or modified templates.

- [ ] **Step 5: Run Brakeman**

Run: `bin/brakeman --no-pager`
Expected: no new warnings introduced by this branch.

- [ ] **Step 6: Verify the chaos_factor grep is clean**

Run: `grep -rn "chaos_factor" --include="*.rb" --include="*.erb" .`
Expected: only the original `db/migrate/20260514203131_add_chaos_factor_to_campaigns.rb` migration file (and the schema.rb annotation block in `db/schema.rb` is gone). No production code, no specs, no factories, no previews mention chaos_factor.

- [ ] **Step 7: Manual smoke (optional but recommended)**

Boot the dev server: `bin/dev`

In a browser, sign in at `gygaxagain.com/users/sign_in` and navigate to `admin.gygaxagain.com/campaigns/<seeded-campaign-id>`. Verify:
1. The URL redirects to `/scenes`.
2. The header card renders at top with the campaign name, description, Edit, Delete.
3. Clicking each tab navigates to its own URL and shows the active-tab styling.
4. The Edit Campaign link works; Delete Campaign shows the turbo_confirm.
5. Each tab has a New CTA that opens a form page (also with chrome).
6. Creating a new faction/npc/scene/PC redirects back to the appropriate tab.
7. The PC list looks visually consistent with Scenes/Factions/NPCs.

- [ ] **Step 8: Final cleanup commit (if any)**

If steps 3–5 required lint or Brakeman fixes:

```bash
git add -A
git commit -m "Lint cleanup for campaign show redesign (#17 followup)"
```

Otherwise skip.

---

## Verification against the spec

All nine acceptance criteria from the design spec are covered:

1. *`GET /campaigns/:id` redirects to `/campaigns/:id/scenes`* — Task 17.
2. *Each of the four index pages renders with header + tab strip + per-resource list* — Tasks 6–9 + 15.
3. *Active tab is visually distinct; clicking another tab navigates* — Task 5 (TabsComponent) verified across all integrations.
4. *Every campaign-scoped detail page renders the header + tab strip* — Tasks 10–14 + 16.
5. *Header includes Edit and Delete affordances that work on every page* — Task 4 (HeaderComponent).
6. *Chaos factor is fully removed* — Tasks 1–3; final grep in Task 18.
7. *PC index page is visually consistent with the others* — Tasks 15–16.
8. *Full RSpec admin suite passes* — Task 18.
9. *RuboCop, erb_lint, Brakeman remain clean* — Task 18.
