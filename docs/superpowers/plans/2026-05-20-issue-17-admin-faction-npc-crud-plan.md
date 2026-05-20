# Issue #17 — Admin Faction & NPC CRUD Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship admin CRUD surfaces at `admin.gygaxagain.com` for Factions, NPCs, and their Secrets, satisfying the Phase 0 playing-MVP criterion that blocks Phase 9.

**Architecture:** Four new controllers (`Admin::FactionsController`, `Admin::NpcsController`, `Admin::FactionSecretsController`, `Admin::NpcSecretsController`) nested under campaigns, mirroring the existing `Admin::Scenes` / `Admin::SceneSecrets` patterns. Factions and NPCs each get a dedicated Show page that absorbs the secrets-index role (no separate Index for secrets). Authorization is association-scoped through `current_user.campaigns.find` — no Pundit. Each new file is paired with a request spec or component spec.

**Tech Stack:** Rails 8, PostgreSQL, ViewComponent, Devise, Tailwind, RSpec, FactoryBot, Capybara (for component specs).

**Spec:** [docs/superpowers/specs/2026-05-20-issue-17-admin-faction-npc-crud-design.md](../specs/2026-05-20-issue-17-admin-faction-npc-crud-design.md)

---

## File Structure

**New files (controllers, 4):**
- `app/controllers/admin/factions_controller.rb`
- `app/controllers/admin/npcs_controller.rb`
- `app/controllers/admin/faction_secrets_controller.rb`
- `app/controllers/admin/npc_secrets_controller.rb`

**New files (components, 14 `.rb` + 14 `.html.erb` = 28 files):**
- `app/components/admin/factions/{index,show,form,row}_component.{rb,html.erb}`
- `app/components/admin/npcs/{index,show,form,row}_component.{rb,html.erb}`
- `app/components/admin/faction_secrets/{show,form,row}_component.{rb,html.erb}` *(no Index)*
- `app/components/admin/npc_secrets/{show,form,row}_component.{rb,html.erb}` *(no Index)*

**New files (request specs, 4):**
- `spec/requests/admin/{factions,npcs,faction_secrets,npc_secrets}_spec.rb`

**New files (component specs, 14):**
- One per component `.rb` file above.

**Modified files (2):**
- `config/routes/admin.rb` — add nested resources.
- `app/components/admin/campaigns/show_component.html.erb` — embed Faction and NPC sections.

**Untouched (deliberately, despite the issue's wording):**
- `app/components/admin/nav_component.rb` — no global nav entry per spec decision.

**Factories already exist** (verified): `spec/factories/{factions,npcs,faction_secrets,npc_secrets}.rb` are all in place. No factory work required.

---

## Reference patterns

The engineer should skim these existing files once before starting — they are the canonical patterns to mirror:

- `app/controllers/admin/scenes_controller.rb` — controller shape for Faction/Npc.
- `app/controllers/admin/scene_secrets_controller.rb` — controller shape for FactionSecret/NpcSecret (note the `rescue ActiveRecord::RecordNotFound → head :not_found` in the parent-loading before_action).
- `app/components/admin/scenes/form_component.{rb,html.erb}` — Tailwind form pattern.
- `app/components/admin/scenes/row_component.{rb,html.erb}` — row pattern (note: simplified for Factions/Npcs because no position/move/audit).
- `app/components/admin/campaigns/show_component.html.erb` — where the new sections embed.
- `spec/requests/admin/scenes_spec.rb` and `scene_secrets_spec.rb` — request spec style.
- `spec/components/admin/scenes/form_component_spec.rb` and `row_component_spec.rb` — component spec style.

**HTTP status convention:** Use `:unprocessable_entity` (matches Scenes/Campaigns). `:unprocessable_content` is also valid in Rails 8 but Scenes uses the older name.

**Route helpers produced by the new routes** (memorize these — they appear in many tasks):

| Path | Helper |
|---|---|
| `/campaigns/:cid/factions` (collection) | `admin_campaign_factions_path(c)` |
| `/campaigns/:cid/factions/new` | `new_admin_campaign_faction_path(c)` |
| `/campaigns/:cid/factions/:id` | `admin_campaign_faction_path(c, f)` |
| `/campaigns/:cid/factions/:id/edit` | `edit_admin_campaign_faction_path(c, f)` |
| `/campaigns/:cid/factions/:fid/faction_secrets` | `admin_campaign_faction_faction_secrets_path(c, f)` |
| `/campaigns/:cid/factions/:fid/faction_secrets/new` | `new_admin_campaign_faction_faction_secret_path(c, f)` |
| `/campaigns/:cid/factions/:fid/faction_secrets/:id` | `admin_campaign_faction_faction_secret_path(c, f, s)` |
| `/campaigns/:cid/factions/:fid/faction_secrets/:id/edit` | `edit_admin_campaign_faction_faction_secret_path(c, f, s)` |

Same shape for NPCs (replace `faction` → `npc` and `faction_secret` → `npc_secret`).

---

## Plan ordering

The plan builds Factions first (Tasks 1–11), then NPCs (Tasks 12–22), then a final integration check (Task 23). Within each half, child Row components are built before parent Show components because Show renders Row. Controllers come after components because they render components.

---

### Task 1: Add routes for Factions, NPCs, and their Secrets

**Files:**
- Modify: `config/routes/admin.rb`

- [ ] **Step 1: Add the routes**

Open `config/routes/admin.rb` and modify the `resources :campaigns` block to add `factions` and `npcs` (each with nested secrets). The full file after modification:

```ruby
constraints subdomain: "admin" do
  scope module: "admin", as: :admin do
    root to: redirect("/campaigns")

    resources :campaigns do
      resource :chaos_factor, only: [ :update ], controller: "chaos_factors"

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

    namespace :diagnostics do
      resource :llm, only: [ :show, :create ], controller: "llm"
    end
  end
end
```

- [ ] **Step 2: Verify routes load**

Run: `bin/rails routes -g faction`
Expected: 7 faction routes listed (factions index/create/new/show/edit/update/destroy via 5 path patterns) and 6 faction_secret routes (no index).

Run: `bin/rails routes -g npc`
Expected: same shape for NPCs.

- [ ] **Step 3: Commit**

```bash
git add config/routes/admin.rb
git commit -m "Add admin routes for factions, npcs, and their secrets (#17)"
```

---

### Task 2: Faction RowComponent + spec

**Files:**
- Create: `app/components/admin/factions/row_component.rb`
- Create: `app/components/admin/factions/row_component.html.erb`
- Create: `spec/components/admin/factions/row_component_spec.rb`

- [ ] **Step 1: Write the failing component spec**

Create `spec/components/admin/factions/row_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::Factions::RowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:faction)  { create(:faction, campaign: campaign, name: "Crimson Hand", public_description: "A secretive cabal in the dockyards.") }

  it "renders the faction name as a link to the show page" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_link("Crimson Hand", href: admin_campaign_faction_path(campaign, faction))
  end

  it "renders the public_description preview" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_text("A secretive cabal in the dockyards.")
  end

  it "renders Edit and Delete affordances" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_link("Edit", href: edit_admin_campaign_faction_path(campaign, faction))
    expect(page).to have_button("Delete")
  end
end
```

- [ ] **Step 2: Run the spec, verify it fails**

Run: `bundle exec rspec spec/components/admin/factions/row_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::Factions::RowComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/factions/row_component.rb`:

```ruby
module Admin
  module Factions
    class RowComponent < ViewComponent::Base
      def initialize(campaign:, faction:)
        @campaign = campaign
        @faction = faction
      end

      attr_reader :campaign, :faction
    end
  end
end
```

- [ ] **Step 4: Create the component template**

Create `app/components/admin/factions/row_component.html.erb`:

```erb
<li class="py-4 flex items-start justify-between gap-4">
  <div class="flex-1 min-w-0">
    <p class="text-lg font-semibold">
      <%= link_to faction.name, helpers.admin_campaign_faction_path(campaign, faction), class: "hover:text-white" %>
    </p>
    <% if faction.public_description.present? %>
      <p class="mt-1 text-sm text-slate-400 line-clamp-2"><%= faction.public_description %></p>
    <% end %>
  </div>
  <div class="flex items-center gap-2 shrink-0">
    <%= link_to "Secrets (#{faction.secrets.count})",
                helpers.admin_campaign_faction_path(campaign, faction),
                class: "text-sm text-slate-300 hover:text-slate-100" %>
    <%= link_to "Edit",
                helpers.edit_admin_campaign_faction_path(campaign, faction),
                class: "text-sm text-slate-300 hover:text-slate-100" %>
    <%= button_to "Delete",
                  helpers.admin_campaign_faction_path(campaign, faction),
                  method: :delete,
                  data: { turbo_confirm: "Delete '#{faction.name}'? This cannot be undone." },
                  class: "text-sm text-rose-400 hover:text-rose-200" %>
  </div>
</li>
```

- [ ] **Step 5: Run the spec, verify it passes**

Run: `bundle exec rspec spec/components/admin/factions/row_component_spec.rb`
Expected: 3 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/factions/row_component.rb app/components/admin/factions/row_component.html.erb spec/components/admin/factions/row_component_spec.rb
git commit -m "Add Admin::Factions::RowComponent (#17)"
```

---

### Task 3: Faction FormComponent + spec

**Files:**
- Create: `app/components/admin/factions/form_component.rb`
- Create: `app/components/admin/factions/form_component.html.erb`
- Create: `spec/components/admin/factions/form_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/factions/form_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::Factions::FormComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }

  describe "for a new faction" do
    let(:faction) { campaign.factions.build }

    it "renders the new-faction heading and Create button" do
      render_inline(described_class.new(campaign: campaign, faction: faction))

      expect(page).to have_text(/new faction/i)
      expect(page).to have_button("Create faction")
    end

    it "posts to admin_campaign_factions_path" do
      render_inline(described_class.new(campaign: campaign, faction: faction))

      expect(page).to have_css(
        "form[action='#{admin_campaign_factions_path(campaign)}'][method='post']"
      )
    end
  end

  describe "for an existing faction" do
    let(:faction) { create(:faction, campaign: campaign, name: "Existing", public_description: "Existing description") }

    it "renders the edit-faction heading and Update button" do
      render_inline(described_class.new(campaign: campaign, faction: faction))

      expect(page).to have_text(/edit faction/i)
      expect(page).to have_button("Update faction")
      expect(page).to have_field("Name", with: "Existing")
      expect(page).to have_field("Public description", with: "Existing description")
    end
  end

  describe "with validation errors" do
    let(:faction) do
      f = campaign.factions.build(name: "")
      f.valid?
      f
    end

    it "renders inline error messages" do
      render_inline(described_class.new(campaign: campaign, faction: faction))

      expect(page).to have_text(/can't be blank/i)
    end
  end
end
```

- [ ] **Step 2: Run the spec, verify it fails**

Run: `bundle exec rspec spec/components/admin/factions/form_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::Factions::FormComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/factions/form_component.rb`:

```ruby
module Admin
  module Factions
    class FormComponent < ViewComponent::Base
      def initialize(campaign:, faction:)
        @campaign = campaign
        @faction = faction
      end

      attr_reader :campaign, :faction

      def form_url
        if faction.persisted?
          helpers.admin_campaign_faction_path(campaign, faction)
        else
          helpers.admin_campaign_factions_path(campaign)
        end
      end

      def form_method
        faction.persisted? ? :patch : :post
      end

      def submit_label
        faction.persisted? ? "Update faction" : "Create faction"
      end

      def header
        faction.persisted? ? "Edit faction" : "New faction"
      end
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/factions/form_component.html.erb`:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-xl">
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
                    helpers.admin_campaign_path(campaign),
                    class: "text-sm text-slate-400 hover:text-slate-200" %>
      </div>
    <% end %>
  </div>
</div>
```

- [ ] **Step 5: Run the spec, verify it passes**

Run: `bundle exec rspec spec/components/admin/factions/form_component_spec.rb`
Expected: 4 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/factions/form_component.rb app/components/admin/factions/form_component.html.erb spec/components/admin/factions/form_component_spec.rb
git commit -m "Add Admin::Factions::FormComponent (#17)"
```

---

### Task 4: FactionSecret RowComponent + spec

Built before Faction Show so Show can render these rows.

**Files:**
- Create: `app/components/admin/faction_secrets/row_component.rb`
- Create: `app/components/admin/faction_secrets/row_component.html.erb`
- Create: `spec/components/admin/faction_secrets/row_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/faction_secrets/row_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::FactionSecrets::RowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:faction)  { create(:faction, campaign: campaign) }
  let(:secret)   { create(:faction_secret, faction: faction, label: "True allegiance", content: "Secretly funded by the Iron Crown.") }

  it "renders the label as a link to the secret's show page" do
    render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

    expect(page).to have_link("True allegiance", href: admin_campaign_faction_faction_secret_path(campaign, faction, secret))
  end

  it "renders a truncated content preview" do
    render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

    expect(page).to have_text("Secretly funded by the Iron Crown.")
  end

  it "renders Edit and Delete affordances" do
    render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

    expect(page).to have_link("Edit", href: edit_admin_campaign_faction_faction_secret_path(campaign, faction, secret))
    expect(page).to have_button("Delete")
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/faction_secrets/row_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::FactionSecrets::RowComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/faction_secrets/row_component.rb`:

```ruby
module Admin
  module FactionSecrets
    class RowComponent < ViewComponent::Base
      def initialize(campaign:, faction:, secret:)
        @campaign = campaign
        @faction = faction
        @secret = secret
      end

      attr_reader :campaign, :faction, :secret
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/faction_secrets/row_component.html.erb`:

```erb
<li class="py-3 flex items-start justify-between gap-4">
  <div class="flex-1 min-w-0">
    <p class="font-semibold">
      <%= link_to secret.label,
                  helpers.admin_campaign_faction_faction_secret_path(campaign, faction, secret),
                  class: "hover:text-white" %>
    </p>
    <p class="mt-1 text-sm text-slate-400 line-clamp-2"><%= truncate(secret.content, length: 120) %></p>
  </div>
  <div class="flex items-center gap-2 shrink-0">
    <%= link_to "Edit",
                helpers.edit_admin_campaign_faction_faction_secret_path(campaign, faction, secret),
                class: "text-sm text-slate-300 hover:text-slate-100" %>
    <%= button_to "Delete",
                  helpers.admin_campaign_faction_faction_secret_path(campaign, faction, secret),
                  method: :delete,
                  data: { turbo_confirm: "Remove '#{secret.label}'?" },
                  class: "text-sm text-rose-400 hover:text-rose-200" %>
  </div>
</li>
```

- [ ] **Step 5: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/faction_secrets/row_component_spec.rb`
Expected: 3 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/faction_secrets/row_component.rb app/components/admin/faction_secrets/row_component.html.erb spec/components/admin/faction_secrets/row_component_spec.rb
git commit -m "Add Admin::FactionSecrets::RowComponent (#17)"
```

---

### Task 5: FactionSecret FormComponent + spec

**Files:**
- Create: `app/components/admin/faction_secrets/form_component.rb`
- Create: `app/components/admin/faction_secrets/form_component.html.erb`
- Create: `spec/components/admin/faction_secrets/form_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/faction_secrets/form_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::FactionSecrets::FormComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:faction)  { create(:faction, campaign: campaign) }

  describe "for a new secret" do
    let(:secret) { faction.secrets.build }

    it "renders the new heading and Create button" do
      render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

      expect(page).to have_text(/new faction secret/i)
      expect(page).to have_button("Create")
    end

    it "posts to admin_campaign_faction_faction_secrets_path" do
      render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

      expect(page).to have_css(
        "form[action='#{admin_campaign_faction_faction_secrets_path(campaign, faction)}'][method='post']"
      )
    end
  end

  describe "for an existing secret" do
    let(:secret) { create(:faction_secret, faction: faction, label: "Old label", content: "Old content") }

    it "renders the edit heading and Save button with prefilled fields" do
      render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

      expect(page).to have_text(/edit faction secret/i)
      expect(page).to have_button("Save")
      expect(page).to have_field("Label", with: "Old label")
      expect(page).to have_field("Content", with: "Old content")
    end
  end

  describe "with validation errors" do
    let(:secret) do
      s = faction.secrets.build(label: "", content: "")
      s.valid?
      s
    end

    it "renders inline error messages" do
      render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

      expect(page).to have_text(/can't be blank/i)
    end
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/faction_secrets/form_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::FactionSecrets::FormComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/faction_secrets/form_component.rb`:

```ruby
module Admin
  module FactionSecrets
    class FormComponent < ViewComponent::Base
      def initialize(campaign:, faction:, secret:)
        @campaign = campaign
        @faction = faction
        @secret = secret
      end

      attr_reader :campaign, :faction, :secret

      def form_url
        if secret.persisted?
          helpers.admin_campaign_faction_faction_secret_path(campaign, faction, secret)
        else
          helpers.admin_campaign_faction_faction_secrets_path(campaign, faction)
        end
      end

      def form_method
        secret.persisted? ? :patch : :post
      end

      def heading
        secret.persisted? ? "Edit faction secret" : "New faction secret"
      end

      def submit_label
        secret.persisted? ? "Save" : "Create"
      end
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/faction_secrets/form_component.html.erb`:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-xl">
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
```

- [ ] **Step 5: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/faction_secrets/form_component_spec.rb`
Expected: 4 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/faction_secrets/form_component.rb app/components/admin/faction_secrets/form_component.html.erb spec/components/admin/faction_secrets/form_component_spec.rb
git commit -m "Add Admin::FactionSecrets::FormComponent (#17)"
```

---

### Task 6: FactionSecret ShowComponent + spec

**Files:**
- Create: `app/components/admin/faction_secrets/show_component.rb`
- Create: `app/components/admin/faction_secrets/show_component.html.erb`
- Create: `spec/components/admin/faction_secrets/show_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/faction_secrets/show_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::FactionSecrets::ShowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:faction)  { create(:faction, campaign: campaign, name: "Crimson Hand") }
  let(:secret)   { create(:faction_secret, faction: faction, label: "True allegiance", content: "Secretly funded by the Iron Crown.") }

  it "renders the secret's label, content, and parent faction" do
    render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

    expect(page).to have_text("True allegiance")
    expect(page).to have_text("Secretly funded by the Iron Crown.")
    expect(page).to have_text("Crimson Hand")
  end

  it "renders an Edit link and a Back link" do
    render_inline(described_class.new(campaign: campaign, faction: faction, secret: secret))

    expect(page).to have_link("Edit", href: edit_admin_campaign_faction_faction_secret_path(campaign, faction, secret))
    expect(page).to have_link(/back/i, href: admin_campaign_faction_path(campaign, faction))
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/faction_secrets/show_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::FactionSecrets::ShowComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/faction_secrets/show_component.rb`:

```ruby
module Admin
  module FactionSecrets
    class ShowComponent < ViewComponent::Base
      def initialize(campaign:, faction:, secret:)
        @campaign = campaign
        @faction = faction
        @secret = secret
      end

      attr_reader :campaign, :faction, :secret
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/faction_secrets/show_component.html.erb`:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <div class="mb-2">
      <%= link_to "← Back to #{faction.name}",
                  helpers.admin_campaign_faction_path(campaign, faction),
                  class: "text-xs uppercase tracking-widest text-slate-400 hover:text-slate-200" %>
    </div>

    <h1 class="text-3xl font-bold tracking-tight"><%= secret.label %></h1>
    <p class="mt-1 text-sm text-slate-400">Secret of faction <%= faction.name %></p>

    <pre class="mt-6 whitespace-pre-wrap rounded bg-slate-800 p-4 text-sm text-slate-100"><%= secret.content %></pre>

    <div class="mt-6 flex items-center gap-3">
      <%= link_to "Edit",
                  helpers.edit_admin_campaign_faction_faction_secret_path(campaign, faction, secret),
                  class: "rounded bg-slate-100 px-3 py-1 text-sm font-semibold text-slate-900 hover:bg-white" %>
    </div>
  </div>
</div>
```

- [ ] **Step 5: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/faction_secrets/show_component_spec.rb`
Expected: 2 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/faction_secrets/show_component.rb app/components/admin/faction_secrets/show_component.html.erb spec/components/admin/faction_secrets/show_component_spec.rb
git commit -m "Add Admin::FactionSecrets::ShowComponent (#17)"
```

---

### Task 7: Faction ShowComponent + spec

**Files:**
- Create: `app/components/admin/factions/show_component.rb`
- Create: `app/components/admin/factions/show_component.html.erb`
- Create: `spec/components/admin/factions/show_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/factions/show_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::Factions::ShowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:faction)  { create(:faction, campaign: campaign, name: "Crimson Hand", public_description: "A secretive cabal.") }

  it "renders the faction name and public description" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_text("Crimson Hand")
    expect(page).to have_text("A secretive cabal.")
  end

  it "renders Edit and Delete affordances on the faction" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_link("Edit faction", href: edit_admin_campaign_faction_path(campaign, faction))
    expect(page).to have_button(/delete faction/i)
  end

  it "renders the empty-state when the faction has no secrets" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_text(/no secrets yet/i)
    expect(page).to have_link("New secret", href: new_admin_campaign_faction_faction_secret_path(campaign, faction))
  end

  it "renders one row per secret when secrets exist" do
    secret_a = create(:faction_secret, faction: faction, label: "Funding")
    secret_b = create(:faction_secret, faction: faction, label: "True identity")

    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_link("Funding", href: admin_campaign_faction_faction_secret_path(campaign, faction, secret_a))
    expect(page).to have_link("True identity", href: admin_campaign_faction_faction_secret_path(campaign, faction, secret_b))
  end

  it "renders a back link to the campaign" do
    render_inline(described_class.new(campaign: campaign, faction: faction))

    expect(page).to have_link(/back to campaign/i, href: admin_campaign_path(campaign))
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/factions/show_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::Factions::ShowComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/factions/show_component.rb`:

```ruby
module Admin
  module Factions
    class ShowComponent < ViewComponent::Base
      def initialize(campaign:, faction:)
        @campaign = campaign
        @faction = faction
      end

      attr_reader :campaign, :faction

      def secrets
        @secrets ||= faction.secrets.order(:label)
      end
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/factions/show_component.html.erb`:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <div class="mb-2">
      <%= link_to "← Back to campaign",
                  helpers.admin_campaign_path(campaign),
                  class: "text-xs uppercase tracking-widest text-slate-400 hover:text-slate-200" %>
    </div>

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
```

- [ ] **Step 5: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/factions/show_component_spec.rb`
Expected: 5 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/factions/show_component.rb app/components/admin/factions/show_component.html.erb spec/components/admin/factions/show_component_spec.rb
git commit -m "Add Admin::Factions::ShowComponent (#17)"
```

---

### Task 8: Faction IndexComponent + spec

This component is the embedded section on the campaign show page, not a top-level index page. It takes a `campaign:` and `factions:` collection and renders a section heading, list of rows, and "New Faction" link.

**Files:**
- Create: `app/components/admin/factions/index_component.rb`
- Create: `app/components/admin/factions/index_component.html.erb`
- Create: `spec/components/admin/factions/index_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/factions/index_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::Factions::IndexComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }

  it "renders the Factions heading and a New Faction link" do
    render_inline(described_class.new(campaign: campaign, factions: campaign.factions))

    expect(page).to have_text("Factions")
    expect(page).to have_link("New faction", href: new_admin_campaign_faction_path(campaign))
  end

  it "renders the empty-state when no factions exist" do
    render_inline(described_class.new(campaign: campaign, factions: campaign.factions))

    expect(page).to have_text(/no factions yet/i)
  end

  it "renders one row per faction when factions exist" do
    create(:faction, campaign: campaign, name: "Crimson Hand")
    create(:faction, campaign: campaign, name: "Iron Crown")

    render_inline(described_class.new(campaign: campaign, factions: campaign.factions.order(:name)))

    expect(page).to have_link("Crimson Hand")
    expect(page).to have_link("Iron Crown")
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/factions/index_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::Factions::IndexComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/factions/index_component.rb`:

```ruby
module Admin
  module Factions
    class IndexComponent < ViewComponent::Base
      def initialize(campaign:, factions:)
        @campaign = campaign
        @factions = factions
      end

      attr_reader :campaign, :factions
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/factions/index_component.html.erb`:

```erb
<div class="mt-10">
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
```

- [ ] **Step 5: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/factions/index_component_spec.rb`
Expected: 3 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/factions/index_component.rb app/components/admin/factions/index_component.html.erb spec/components/admin/factions/index_component_spec.rb
git commit -m "Add Admin::Factions::IndexComponent (#17)"
```

---

### Task 9: FactionsController + request spec

**Files:**
- Create: `app/controllers/admin/factions_controller.rb`
- Create: `spec/requests/admin/factions_spec.rb`

- [ ] **Step 1: Write the failing request spec**

Create `spec/requests/admin/factions_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe "Admin::Factions", type: :request do
  before { host! "admin.gygaxagain.com" }

  let(:user) { create(:user) }
  let(:other_user) { create(:user) }
  let(:campaign) { create(:campaign, user: user) }

  describe "GET /campaigns/:campaign_id/factions/new" do
    context "authenticated" do
      before { sign_in user }

      it "renders the new-faction form" do
        get "/campaigns/#{campaign.id}/factions/new"

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("New faction")
      end
    end

    context "unauthenticated" do
      it "redirects to apex sign-in" do
        get "/campaigns/#{campaign.id}/factions/new"
        expect(response).to have_http_status(:found)
        expect(response.location).to include("gygaxagain.com/users/sign_in")
      end
    end
  end

  describe "POST /campaigns/:campaign_id/factions" do
    before { sign_in user }

    it "creates the faction and redirects to its show page" do
      expect {
        post "/campaigns/#{campaign.id}/factions",
             params: { faction: { name: "Crimson Hand", public_description: "Dockyard cabal." } }
      }.to change { campaign.factions.count }.by(1)

      faction = campaign.factions.last
      expect(response).to redirect_to("/campaigns/#{campaign.id}/factions/#{faction.id}")
    end

    it "re-renders the form on validation failure" do
      post "/campaigns/#{campaign.id}/factions",
           params: { faction: { name: "", public_description: "" } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("can&#39;t be blank").or include("can't be blank")
    end
  end

  describe "GET /campaigns/:campaign_id/factions/:id" do
    let!(:faction) { create(:faction, campaign: campaign, name: "Crimson Hand") }

    before { sign_in user }

    it "renders the faction show page with secrets section" do
      get "/campaigns/#{campaign.id}/factions/#{faction.id}"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Crimson Hand")
      expect(response.body).to include("No secrets yet")
    end
  end

  describe "GET /campaigns/:campaign_id/factions/:id/edit" do
    let!(:faction) { create(:faction, campaign: campaign, name: "Existing") }

    before { sign_in user }

    it "renders the edit form prefilled" do
      get "/campaigns/#{campaign.id}/factions/#{faction.id}/edit"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Edit faction")
      expect(response.body).to include("Existing")
    end
  end

  describe "PATCH /campaigns/:campaign_id/factions/:id" do
    let!(:faction) { create(:faction, campaign: campaign, name: "Old") }

    before { sign_in user }

    it "updates the faction and redirects to its show page" do
      patch "/campaigns/#{campaign.id}/factions/#{faction.id}",
            params: { faction: { name: "New", public_description: "Updated" } }

      expect(response).to redirect_to("/campaigns/#{campaign.id}/factions/#{faction.id}")
      expect(faction.reload.name).to eq("New")
      expect(faction.reload.public_description).to eq("Updated")
    end

    it "re-renders the form on validation failure" do
      patch "/campaigns/#{campaign.id}/factions/#{faction.id}",
            params: { faction: { name: "" } }

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  describe "DELETE /campaigns/:campaign_id/factions/:id" do
    let!(:faction) { create(:faction, campaign: campaign) }

    before { sign_in user }

    it "deletes the faction and redirects to the campaign show page" do
      expect {
        delete "/campaigns/#{campaign.id}/factions/#{faction.id}"
      }.to change { campaign.factions.count }.by(-1)

      expect(response).to redirect_to("/campaigns/#{campaign.id}")
    end
  end

  describe "tenant scoping" do
    let(:other_campaign) { create(:campaign, user: other_user) }
    let!(:faction) { create(:faction, campaign: other_campaign) }

    before { sign_in user }

    it "404s when accessing another user's faction" do
      get "/campaigns/#{other_campaign.id}/factions/#{faction.id}"
      expect(response).to have_http_status(:not_found)
    end
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/requests/admin/factions_spec.rb`
Expected: FAIL — all examples error with `ActionController::RoutingError` or `uninitialized constant Admin::FactionsController`.

- [ ] **Step 3: Create the controller**

Create `app/controllers/admin/factions_controller.rb`:

```ruby
module Admin
  class FactionsController < Admin::ApplicationController
    before_action :load_campaign
    before_action :load_faction, only: [ :show, :edit, :update, :destroy ]

    def show
      render Admin::Factions::ShowComponent.new(campaign: @campaign, faction: @faction)
    end

    def new
      @faction = @campaign.factions.build
      render Admin::Factions::FormComponent.new(campaign: @campaign, faction: @faction)
    end

    def create
      @faction = @campaign.factions.build(faction_params)
      if @faction.save
        redirect_to admin_campaign_faction_path(@campaign, @faction), notice: "Faction created."
      else
        render Admin::Factions::FormComponent.new(campaign: @campaign, faction: @faction),
               status: :unprocessable_entity
      end
    end

    def edit
      render Admin::Factions::FormComponent.new(campaign: @campaign, faction: @faction)
    end

    def update
      if @faction.update(faction_params)
        redirect_to admin_campaign_faction_path(@campaign, @faction), notice: "Faction updated."
      else
        render Admin::Factions::FormComponent.new(campaign: @campaign, faction: @faction),
               status: :unprocessable_entity
      end
    end

    def destroy
      @faction.destroy
      redirect_to admin_campaign_path(@campaign), notice: "Faction deleted."
    end

    private

    def load_campaign
      @campaign = current_user.campaigns.find(params[:campaign_id])
    end

    def load_faction
      @faction = @campaign.factions.find(params[:id])
    end

    def faction_params
      params.require(:faction).permit(:name, :public_description)
    end
  end
end
```

- [ ] **Step 4: Run, verify it passes**

Run: `bundle exec rspec spec/requests/admin/factions_spec.rb`
Expected: 11 examples, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add app/controllers/admin/factions_controller.rb spec/requests/admin/factions_spec.rb
git commit -m "Add Admin::FactionsController (#17)"
```

---

### Task 10: FactionSecretsController + request spec

**Files:**
- Create: `app/controllers/admin/faction_secrets_controller.rb`
- Create: `spec/requests/admin/faction_secrets_spec.rb`

- [ ] **Step 1: Write the failing request spec**

Create `spec/requests/admin/faction_secrets_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe "Admin::FactionSecrets", type: :request do
  before { host! "admin.gygaxagain.com" }

  let(:user)     { create(:user) }
  let(:campaign) { create(:campaign, user: user) }
  let(:faction)  { create(:faction, campaign: campaign) }

  describe "authenticated" do
    before { sign_in user }

    it "GET new renders the form" do
      get "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets/new"
      expect(response).to be_ok
      expect(response.body).to include("New faction secret")
    end

    it "POST creates and redirects to the faction show" do
      expect {
        post "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets",
             params: { faction_secret: { label: "Funding", content: "Backed by the Iron Crown." } }
      }.to change { faction.secrets.count }.by(1)

      expect(response).to redirect_to("/campaigns/#{campaign.id}/factions/#{faction.id}")
    end

    it "POST re-renders on validation failure" do
      post "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets",
           params: { faction_secret: { label: "", content: "" } }

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "GET show renders the secret detail" do
      secret = create(:faction_secret, faction: faction, label: "Funding", content: "Hidden truth.")

      get "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets/#{secret.id}"

      expect(response).to be_ok
      expect(response.body).to include("Funding")
      expect(response.body).to include("Hidden truth.")
    end

    it "GET edit renders the form prefilled" do
      secret = create(:faction_secret, faction: faction, label: "Funding")

      get "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets/#{secret.id}/edit"

      expect(response).to be_ok
      expect(response.body).to include("Edit faction secret")
      expect(response.body).to include("Funding")
    end

    it "PATCH updates and redirects to the faction show" do
      secret = create(:faction_secret, faction: faction)

      patch "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets/#{secret.id}",
            params: { faction_secret: { content: "updated content" } }

      expect(response).to redirect_to("/campaigns/#{campaign.id}/factions/#{faction.id}")
      expect(secret.reload.content).to eq("updated content")
    end

    it "DELETE destroys and redirects to the faction show" do
      secret = create(:faction_secret, faction: faction)

      expect {
        delete "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets/#{secret.id}"
      }.to change { faction.secrets.count }.by(-1)

      expect(response).to redirect_to("/campaigns/#{campaign.id}/factions/#{faction.id}")
    end

    it "404s when accessing another user's faction" do
      other_user = create(:user)
      other_campaign = create(:campaign, user: other_user)
      other_faction = create(:faction, campaign: other_campaign)

      get "/campaigns/#{other_campaign.id}/factions/#{other_faction.id}/faction_secrets/new"
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "unauthenticated" do
    it "redirects to apex sign-in" do
      get "/campaigns/#{campaign.id}/factions/#{faction.id}/faction_secrets/new"
      expect(response).to have_http_status(:found)
      expect(response.location).to include("gygaxagain.com/users/sign_in")
    end
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/requests/admin/faction_secrets_spec.rb`
Expected: FAIL — `uninitialized constant Admin::FactionSecretsController` or routing errors.

- [ ] **Step 3: Create the controller**

Create `app/controllers/admin/faction_secrets_controller.rb`:

```ruby
module Admin
  class FactionSecretsController < Admin::ApplicationController
    before_action :load_campaign_and_faction
    before_action :load_secret, only: %i[show edit update destroy]

    def show
      render Admin::FactionSecrets::ShowComponent.new(campaign: @campaign, faction: @faction, secret: @secret)
    end

    def new
      @secret = @faction.secrets.new
      render Admin::FactionSecrets::FormComponent.new(campaign: @campaign, faction: @faction, secret: @secret)
    end

    def create
      @secret = @faction.secrets.new(faction_secret_params)
      if @secret.save
        redirect_to admin_campaign_faction_path(@campaign, @faction), notice: "Faction secret created."
      else
        render Admin::FactionSecrets::FormComponent.new(campaign: @campaign, faction: @faction, secret: @secret),
               status: :unprocessable_entity
      end
    end

    def edit
      render Admin::FactionSecrets::FormComponent.new(campaign: @campaign, faction: @faction, secret: @secret)
    end

    def update
      if @secret.update(faction_secret_params)
        redirect_to admin_campaign_faction_path(@campaign, @faction), notice: "Faction secret updated."
      else
        render Admin::FactionSecrets::FormComponent.new(campaign: @campaign, faction: @faction, secret: @secret),
               status: :unprocessable_entity
      end
    end

    def destroy
      @secret.destroy!
      redirect_to admin_campaign_faction_path(@campaign, @faction), notice: "Faction secret removed."
    end

    private

    def load_campaign_and_faction
      @campaign = current_user.campaigns.find(params[:campaign_id])
      @faction = @campaign.factions.find(params[:faction_id])
    rescue ActiveRecord::RecordNotFound
      head :not_found
    end

    def load_secret
      @secret = @faction.secrets.find(params[:id])
    end

    def faction_secret_params
      params.require(:faction_secret).permit(:label, :content)
    end
  end
end
```

- [ ] **Step 4: Run, verify it passes**

Run: `bundle exec rspec spec/requests/admin/faction_secrets_spec.rb`
Expected: 9 examples, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add app/controllers/admin/faction_secrets_controller.rb spec/requests/admin/faction_secrets_spec.rb
git commit -m "Add Admin::FactionSecretsController (#17)"
```

---

### Task 11: Embed Factions section in Campaign Show

**Files:**
- Modify: `app/components/admin/campaigns/show_component.html.erb`

- [ ] **Step 1: Add a failing assertion (if a campaign show spec exists)**

Check first: `ls spec/components/admin/campaigns/show_component_spec.rb`

If the file exists, open it and add this `it` block at the end of the outer `describe` (before its closing `end`):

```ruby
  it "renders the embedded Factions section" do
    campaign = create(:campaign)
    create(:faction, campaign: campaign, name: "Crimson Hand")
    render_inline(described_class.new(campaign: campaign))

    expect(page).to have_text("Factions")
    expect(page).to have_link("Crimson Hand")
  end
```

If the file does not exist, skip this step and rely on the existing `factions_spec.rb` request spec for coverage.

- [ ] **Step 2: Run the spec (if it exists), verify it fails**

Run: `bundle exec rspec spec/components/admin/campaigns/show_component_spec.rb`
Expected: the new example fails (Factions section is not rendered yet).

- [ ] **Step 3: Modify the template**

Open `app/components/admin/campaigns/show_component.html.erb`. Find the existing Scenes section (the `<div class="mt-10">` that contains `<h2 class="text-xl font-semibold">Scenes</h2>`). Add a new `render` call immediately before the closing `</div>` of the outer wrapper (`<div class="mx-auto max-w-3xl">`) — i.e., as a new sibling section after Scenes:

```erb
    <%= render Admin::Factions::IndexComponent.new(campaign: campaign, factions: campaign.factions.order(:name)) %>
```

After editing, the relevant tail of the file should look like:

```erb
      <% else %>
        <p class="mt-8 text-slate-400">No scenes yet. Create one to start playing.</p>
      <% end %>
    </div>

    <%= render Admin::Factions::IndexComponent.new(campaign: campaign, factions: campaign.factions.order(:name)) %>
  </div>
</div>
```

- [ ] **Step 4: Run specs, verify they pass**

Run: `bundle exec rspec spec/components/admin/campaigns/ spec/requests/admin/factions_spec.rb spec/requests/admin/campaigns_spec.rb 2>/dev/null || bundle exec rspec spec/components/admin/campaigns/ spec/requests/admin/factions_spec.rb`
Expected: all examples pass. Existing campaign request specs should also pass (no regression).

- [ ] **Step 5: Commit**

```bash
git add app/components/admin/campaigns/show_component.html.erb spec/components/admin/campaigns/show_component_spec.rb 2>/dev/null || git add app/components/admin/campaigns/show_component.html.erb
git commit -m "Embed Factions section in campaign show (#17)"
```

---

### Task 12: NPC RowComponent + spec

NPCs mirror Factions exactly with two differences: extra `location` field, and references to "npc" rather than "faction" in route helpers and copy. All Task 2 patterns apply.

**Files:**
- Create: `app/components/admin/npcs/row_component.rb`
- Create: `app/components/admin/npcs/row_component.html.erb`
- Create: `spec/components/admin/npcs/row_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/npcs/row_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::Npcs::RowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:npc)      { create(:npc, campaign: campaign, name: "Old Mara", public_description: "Innkeeper at the Drowned Goose.", location: "The docks") }

  it "renders the NPC name as a link to the show page" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_link("Old Mara", href: admin_campaign_npc_path(campaign, npc))
  end

  it "renders the public_description preview and location" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_text("Innkeeper at the Drowned Goose.")
    expect(page).to have_text("The docks")
  end

  it "renders Edit and Delete affordances" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_link("Edit", href: edit_admin_campaign_npc_path(campaign, npc))
    expect(page).to have_button("Delete")
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/npcs/row_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::Npcs::RowComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/npcs/row_component.rb`:

```ruby
module Admin
  module Npcs
    class RowComponent < ViewComponent::Base
      def initialize(campaign:, npc:)
        @campaign = campaign
        @npc = npc
      end

      attr_reader :campaign, :npc
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/npcs/row_component.html.erb`:

```erb
<li class="py-4 flex items-start justify-between gap-4">
  <div class="flex-1 min-w-0">
    <p class="text-lg font-semibold">
      <%= link_to npc.name, helpers.admin_campaign_npc_path(campaign, npc), class: "hover:text-white" %>
    </p>
    <% if npc.location.present? %>
      <p class="mt-1 text-xs uppercase tracking-widest text-slate-500"><%= npc.location %></p>
    <% end %>
    <% if npc.public_description.present? %>
      <p class="mt-1 text-sm text-slate-400 line-clamp-2"><%= npc.public_description %></p>
    <% end %>
  </div>
  <div class="flex items-center gap-2 shrink-0">
    <%= link_to "Secrets (#{npc.secrets.count})",
                helpers.admin_campaign_npc_path(campaign, npc),
                class: "text-sm text-slate-300 hover:text-slate-100" %>
    <%= link_to "Edit",
                helpers.edit_admin_campaign_npc_path(campaign, npc),
                class: "text-sm text-slate-300 hover:text-slate-100" %>
    <%= button_to "Delete",
                  helpers.admin_campaign_npc_path(campaign, npc),
                  method: :delete,
                  data: { turbo_confirm: "Delete '#{npc.name}'? This cannot be undone." },
                  class: "text-sm text-rose-400 hover:text-rose-200" %>
  </div>
</li>
```

- [ ] **Step 5: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/npcs/row_component_spec.rb`
Expected: 3 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/npcs/row_component.rb app/components/admin/npcs/row_component.html.erb spec/components/admin/npcs/row_component_spec.rb
git commit -m "Add Admin::Npcs::RowComponent (#17)"
```

---

### Task 13: NPC FormComponent + spec

**Files:**
- Create: `app/components/admin/npcs/form_component.rb`
- Create: `app/components/admin/npcs/form_component.html.erb`
- Create: `spec/components/admin/npcs/form_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/npcs/form_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::Npcs::FormComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }

  describe "for a new NPC" do
    let(:npc) { campaign.npcs.build }

    it "renders the new-NPC heading and Create button" do
      render_inline(described_class.new(campaign: campaign, npc: npc))

      expect(page).to have_text(/new npc/i)
      expect(page).to have_button("Create NPC")
    end

    it "posts to admin_campaign_npcs_path" do
      render_inline(described_class.new(campaign: campaign, npc: npc))

      expect(page).to have_css(
        "form[action='#{admin_campaign_npcs_path(campaign)}'][method='post']"
      )
    end
  end

  describe "for an existing NPC" do
    let(:npc) { create(:npc, campaign: campaign, name: "Old Mara", public_description: "Innkeeper.", location: "The docks") }

    it "renders the edit-NPC heading, Update button, and prefilled fields" do
      render_inline(described_class.new(campaign: campaign, npc: npc))

      expect(page).to have_text(/edit npc/i)
      expect(page).to have_button("Update NPC")
      expect(page).to have_field("Name", with: "Old Mara")
      expect(page).to have_field("Public description", with: "Innkeeper.")
      expect(page).to have_field("Location", with: "The docks")
    end
  end

  describe "with validation errors" do
    let(:npc) do
      n = campaign.npcs.build(name: "")
      n.valid?
      n
    end

    it "renders inline error messages" do
      render_inline(described_class.new(campaign: campaign, npc: npc))

      expect(page).to have_text(/can't be blank/i)
    end
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/npcs/form_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::Npcs::FormComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/npcs/form_component.rb`:

```ruby
module Admin
  module Npcs
    class FormComponent < ViewComponent::Base
      def initialize(campaign:, npc:)
        @campaign = campaign
        @npc = npc
      end

      attr_reader :campaign, :npc

      def form_url
        if npc.persisted?
          helpers.admin_campaign_npc_path(campaign, npc)
        else
          helpers.admin_campaign_npcs_path(campaign)
        end
      end

      def form_method
        npc.persisted? ? :patch : :post
      end

      def submit_label
        npc.persisted? ? "Update NPC" : "Create NPC"
      end

      def header
        npc.persisted? ? "Edit NPC" : "New NPC"
      end
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/npcs/form_component.html.erb`:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-xl">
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
                    helpers.admin_campaign_path(campaign),
                    class: "text-sm text-slate-400 hover:text-slate-200" %>
      </div>
    <% end %>
  </div>
</div>
```

- [ ] **Step 5: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/npcs/form_component_spec.rb`
Expected: 4 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/npcs/form_component.rb app/components/admin/npcs/form_component.html.erb spec/components/admin/npcs/form_component_spec.rb
git commit -m "Add Admin::Npcs::FormComponent (#17)"
```

---

### Task 14: NpcSecret RowComponent + spec

**Files:**
- Create: `app/components/admin/npc_secrets/row_component.rb`
- Create: `app/components/admin/npc_secrets/row_component.html.erb`
- Create: `spec/components/admin/npc_secrets/row_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/npc_secrets/row_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::NpcSecrets::RowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:npc)      { create(:npc, campaign: campaign) }
  let(:secret)   { create(:npc_secret, npc: npc, label: "True name", content: "Born Marabelle of the Greyfens.") }

  it "renders the label as a link to the secret's show page" do
    render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

    expect(page).to have_link("True name", href: admin_campaign_npc_npc_secret_path(campaign, npc, secret))
  end

  it "renders a truncated content preview" do
    render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

    expect(page).to have_text("Born Marabelle of the Greyfens.")
  end

  it "renders Edit and Delete affordances" do
    render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

    expect(page).to have_link("Edit", href: edit_admin_campaign_npc_npc_secret_path(campaign, npc, secret))
    expect(page).to have_button("Delete")
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/npc_secrets/row_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::NpcSecrets::RowComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/npc_secrets/row_component.rb`:

```ruby
module Admin
  module NpcSecrets
    class RowComponent < ViewComponent::Base
      def initialize(campaign:, npc:, secret:)
        @campaign = campaign
        @npc = npc
        @secret = secret
      end

      attr_reader :campaign, :npc, :secret
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/npc_secrets/row_component.html.erb`:

```erb
<li class="py-3 flex items-start justify-between gap-4">
  <div class="flex-1 min-w-0">
    <p class="font-semibold">
      <%= link_to secret.label,
                  helpers.admin_campaign_npc_npc_secret_path(campaign, npc, secret),
                  class: "hover:text-white" %>
    </p>
    <p class="mt-1 text-sm text-slate-400 line-clamp-2"><%= truncate(secret.content, length: 120) %></p>
  </div>
  <div class="flex items-center gap-2 shrink-0">
    <%= link_to "Edit",
                helpers.edit_admin_campaign_npc_npc_secret_path(campaign, npc, secret),
                class: "text-sm text-slate-300 hover:text-slate-100" %>
    <%= button_to "Delete",
                  helpers.admin_campaign_npc_npc_secret_path(campaign, npc, secret),
                  method: :delete,
                  data: { turbo_confirm: "Remove '#{secret.label}'?" },
                  class: "text-sm text-rose-400 hover:text-rose-200" %>
  </div>
</li>
```

- [ ] **Step 5: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/npc_secrets/row_component_spec.rb`
Expected: 3 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/npc_secrets/row_component.rb app/components/admin/npc_secrets/row_component.html.erb spec/components/admin/npc_secrets/row_component_spec.rb
git commit -m "Add Admin::NpcSecrets::RowComponent (#17)"
```

---

### Task 15: NpcSecret FormComponent + spec

**Files:**
- Create: `app/components/admin/npc_secrets/form_component.rb`
- Create: `app/components/admin/npc_secrets/form_component.html.erb`
- Create: `spec/components/admin/npc_secrets/form_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/npc_secrets/form_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::NpcSecrets::FormComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:npc)      { create(:npc, campaign: campaign) }

  describe "for a new secret" do
    let(:secret) { npc.secrets.build }

    it "renders the new heading and Create button" do
      render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

      expect(page).to have_text(/new npc secret/i)
      expect(page).to have_button("Create")
    end

    it "posts to admin_campaign_npc_npc_secrets_path" do
      render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

      expect(page).to have_css(
        "form[action='#{admin_campaign_npc_npc_secrets_path(campaign, npc)}'][method='post']"
      )
    end
  end

  describe "for an existing secret" do
    let(:secret) { create(:npc_secret, npc: npc, label: "Old label", content: "Old content") }

    it "renders the edit heading and Save button with prefilled fields" do
      render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

      expect(page).to have_text(/edit npc secret/i)
      expect(page).to have_button("Save")
      expect(page).to have_field("Label", with: "Old label")
      expect(page).to have_field("Content", with: "Old content")
    end
  end

  describe "with validation errors" do
    let(:secret) do
      s = npc.secrets.build(label: "", content: "")
      s.valid?
      s
    end

    it "renders inline error messages" do
      render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

      expect(page).to have_text(/can't be blank/i)
    end
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/npc_secrets/form_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::NpcSecrets::FormComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/npc_secrets/form_component.rb`:

```ruby
module Admin
  module NpcSecrets
    class FormComponent < ViewComponent::Base
      def initialize(campaign:, npc:, secret:)
        @campaign = campaign
        @npc = npc
        @secret = secret
      end

      attr_reader :campaign, :npc, :secret

      def form_url
        if secret.persisted?
          helpers.admin_campaign_npc_npc_secret_path(campaign, npc, secret)
        else
          helpers.admin_campaign_npc_npc_secrets_path(campaign, npc)
        end
      end

      def form_method
        secret.persisted? ? :patch : :post
      end

      def heading
        secret.persisted? ? "Edit NPC secret" : "New NPC secret"
      end

      def submit_label
        secret.persisted? ? "Save" : "Create"
      end
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/npc_secrets/form_component.html.erb`:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-xl">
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
```

- [ ] **Step 5: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/npc_secrets/form_component_spec.rb`
Expected: 4 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/npc_secrets/form_component.rb app/components/admin/npc_secrets/form_component.html.erb spec/components/admin/npc_secrets/form_component_spec.rb
git commit -m "Add Admin::NpcSecrets::FormComponent (#17)"
```

---

### Task 16: NpcSecret ShowComponent + spec

**Files:**
- Create: `app/components/admin/npc_secrets/show_component.rb`
- Create: `app/components/admin/npc_secrets/show_component.html.erb`
- Create: `spec/components/admin/npc_secrets/show_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/npc_secrets/show_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::NpcSecrets::ShowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:npc)      { create(:npc, campaign: campaign, name: "Old Mara") }
  let(:secret)   { create(:npc_secret, npc: npc, label: "True name", content: "Born Marabelle of the Greyfens.") }

  it "renders the secret's label, content, and parent NPC" do
    render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

    expect(page).to have_text("True name")
    expect(page).to have_text("Born Marabelle of the Greyfens.")
    expect(page).to have_text("Old Mara")
  end

  it "renders an Edit link and a Back link" do
    render_inline(described_class.new(campaign: campaign, npc: npc, secret: secret))

    expect(page).to have_link("Edit", href: edit_admin_campaign_npc_npc_secret_path(campaign, npc, secret))
    expect(page).to have_link(/back/i, href: admin_campaign_npc_path(campaign, npc))
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/npc_secrets/show_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::NpcSecrets::ShowComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/npc_secrets/show_component.rb`:

```ruby
module Admin
  module NpcSecrets
    class ShowComponent < ViewComponent::Base
      def initialize(campaign:, npc:, secret:)
        @campaign = campaign
        @npc = npc
        @secret = secret
      end

      attr_reader :campaign, :npc, :secret
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/npc_secrets/show_component.html.erb`:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <div class="mb-2">
      <%= link_to "← Back to #{npc.name}",
                  helpers.admin_campaign_npc_path(campaign, npc),
                  class: "text-xs uppercase tracking-widest text-slate-400 hover:text-slate-200" %>
    </div>

    <h1 class="text-3xl font-bold tracking-tight"><%= secret.label %></h1>
    <p class="mt-1 text-sm text-slate-400">Secret of NPC <%= npc.name %></p>

    <pre class="mt-6 whitespace-pre-wrap rounded bg-slate-800 p-4 text-sm text-slate-100"><%= secret.content %></pre>

    <div class="mt-6 flex items-center gap-3">
      <%= link_to "Edit",
                  helpers.edit_admin_campaign_npc_npc_secret_path(campaign, npc, secret),
                  class: "rounded bg-slate-100 px-3 py-1 text-sm font-semibold text-slate-900 hover:bg-white" %>
    </div>
  </div>
</div>
```

- [ ] **Step 5: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/npc_secrets/show_component_spec.rb`
Expected: 2 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/npc_secrets/show_component.rb app/components/admin/npc_secrets/show_component.html.erb spec/components/admin/npc_secrets/show_component_spec.rb
git commit -m "Add Admin::NpcSecrets::ShowComponent (#17)"
```

---

### Task 17: NPC ShowComponent + spec

**Files:**
- Create: `app/components/admin/npcs/show_component.rb`
- Create: `app/components/admin/npcs/show_component.html.erb`
- Create: `spec/components/admin/npcs/show_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/npcs/show_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::Npcs::ShowComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }
  let(:npc)      { create(:npc, campaign: campaign, name: "Old Mara", public_description: "Innkeeper at the Drowned Goose.", location: "The docks") }

  it "renders the NPC name, location, and public description" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_text("Old Mara")
    expect(page).to have_text("The docks")
    expect(page).to have_text("Innkeeper at the Drowned Goose.")
  end

  it "renders Edit and Delete affordances on the NPC" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_link("Edit NPC", href: edit_admin_campaign_npc_path(campaign, npc))
    expect(page).to have_button(/delete npc/i)
  end

  it "renders the empty-state when the NPC has no secrets" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_text(/no secrets yet/i)
    expect(page).to have_link("New secret", href: new_admin_campaign_npc_npc_secret_path(campaign, npc))
  end

  it "renders one row per secret when secrets exist" do
    secret_a = create(:npc_secret, npc: npc, label: "True name")
    secret_b = create(:npc_secret, npc: npc, label: "Allegiance")

    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_link("True name", href: admin_campaign_npc_npc_secret_path(campaign, npc, secret_a))
    expect(page).to have_link("Allegiance", href: admin_campaign_npc_npc_secret_path(campaign, npc, secret_b))
  end

  it "renders a back link to the campaign" do
    render_inline(described_class.new(campaign: campaign, npc: npc))

    expect(page).to have_link(/back to campaign/i, href: admin_campaign_path(campaign))
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/npcs/show_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::Npcs::ShowComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/npcs/show_component.rb`:

```ruby
module Admin
  module Npcs
    class ShowComponent < ViewComponent::Base
      def initialize(campaign:, npc:)
        @campaign = campaign
        @npc = npc
      end

      attr_reader :campaign, :npc

      def secrets
        @secrets ||= npc.secrets.order(:label)
      end
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/npcs/show_component.html.erb`:

```erb
<div class="min-h-screen bg-slate-900 text-slate-100 px-4 py-12">
  <div class="mx-auto max-w-3xl">
    <div class="mb-2">
      <%= link_to "← Back to campaign",
                  helpers.admin_campaign_path(campaign),
                  class: "text-xs uppercase tracking-widest text-slate-400 hover:text-slate-200" %>
    </div>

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
```

- [ ] **Step 5: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/npcs/show_component_spec.rb`
Expected: 5 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/npcs/show_component.rb app/components/admin/npcs/show_component.html.erb spec/components/admin/npcs/show_component_spec.rb
git commit -m "Add Admin::Npcs::ShowComponent (#17)"
```

---

### Task 18: NPC IndexComponent + spec

**Files:**
- Create: `app/components/admin/npcs/index_component.rb`
- Create: `app/components/admin/npcs/index_component.html.erb`
- Create: `spec/components/admin/npcs/index_component_spec.rb`

- [ ] **Step 1: Write the failing spec**

Create `spec/components/admin/npcs/index_component_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe Admin::Npcs::IndexComponent, type: :component do
  include Rails.application.routes.url_helpers

  let(:campaign) { create(:campaign) }

  it "renders the NPCs heading and a New NPC link" do
    render_inline(described_class.new(campaign: campaign, npcs: campaign.npcs))

    expect(page).to have_text(/npcs/i)
    expect(page).to have_link("New NPC", href: new_admin_campaign_npc_path(campaign))
  end

  it "renders the empty-state when no NPCs exist" do
    render_inline(described_class.new(campaign: campaign, npcs: campaign.npcs))

    expect(page).to have_text(/no npcs yet/i)
  end

  it "renders one row per NPC when NPCs exist" do
    create(:npc, campaign: campaign, name: "Old Mara")
    create(:npc, campaign: campaign, name: "Jorath")

    render_inline(described_class.new(campaign: campaign, npcs: campaign.npcs.order(:name)))

    expect(page).to have_link("Old Mara")
    expect(page).to have_link("Jorath")
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/components/admin/npcs/index_component_spec.rb`
Expected: FAIL with `uninitialized constant Admin::Npcs::IndexComponent`.

- [ ] **Step 3: Create the component class**

Create `app/components/admin/npcs/index_component.rb`:

```ruby
module Admin
  module Npcs
    class IndexComponent < ViewComponent::Base
      def initialize(campaign:, npcs:)
        @campaign = campaign
        @npcs = npcs
      end

      attr_reader :campaign, :npcs
    end
  end
end
```

- [ ] **Step 4: Create the template**

Create `app/components/admin/npcs/index_component.html.erb`:

```erb
<div class="mt-10">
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
```

- [ ] **Step 5: Run, verify it passes**

Run: `bundle exec rspec spec/components/admin/npcs/index_component_spec.rb`
Expected: 3 examples, 0 failures.

- [ ] **Step 6: Commit**

```bash
git add app/components/admin/npcs/index_component.rb app/components/admin/npcs/index_component.html.erb spec/components/admin/npcs/index_component_spec.rb
git commit -m "Add Admin::Npcs::IndexComponent (#17)"
```

---

### Task 19: NpcsController + request spec

**Files:**
- Create: `app/controllers/admin/npcs_controller.rb`
- Create: `spec/requests/admin/npcs_spec.rb`

- [ ] **Step 1: Write the failing request spec**

Create `spec/requests/admin/npcs_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe "Admin::Npcs", type: :request do
  before { host! "admin.gygaxagain.com" }

  let(:user) { create(:user) }
  let(:other_user) { create(:user) }
  let(:campaign) { create(:campaign, user: user) }

  describe "GET /campaigns/:campaign_id/npcs/new" do
    context "authenticated" do
      before { sign_in user }

      it "renders the new-NPC form" do
        get "/campaigns/#{campaign.id}/npcs/new"

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("New NPC")
      end
    end

    context "unauthenticated" do
      it "redirects to apex sign-in" do
        get "/campaigns/#{campaign.id}/npcs/new"
        expect(response).to have_http_status(:found)
        expect(response.location).to include("gygaxagain.com/users/sign_in")
      end
    end
  end

  describe "POST /campaigns/:campaign_id/npcs" do
    before { sign_in user }

    it "creates the NPC and redirects to its show page" do
      expect {
        post "/campaigns/#{campaign.id}/npcs",
             params: { npc: { name: "Old Mara", location: "The docks", public_description: "Innkeeper." } }
      }.to change { campaign.npcs.count }.by(1)

      npc = campaign.npcs.last
      expect(response).to redirect_to("/campaigns/#{campaign.id}/npcs/#{npc.id}")
    end

    it "re-renders the form on validation failure" do
      post "/campaigns/#{campaign.id}/npcs",
           params: { npc: { name: "" } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("can&#39;t be blank").or include("can't be blank")
    end
  end

  describe "GET /campaigns/:campaign_id/npcs/:id" do
    let!(:npc) { create(:npc, campaign: campaign, name: "Old Mara") }

    before { sign_in user }

    it "renders the NPC show page with secrets section" do
      get "/campaigns/#{campaign.id}/npcs/#{npc.id}"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Old Mara")
      expect(response.body).to include("No secrets yet")
    end
  end

  describe "GET /campaigns/:campaign_id/npcs/:id/edit" do
    let!(:npc) { create(:npc, campaign: campaign, name: "Existing") }

    before { sign_in user }

    it "renders the edit form prefilled" do
      get "/campaigns/#{campaign.id}/npcs/#{npc.id}/edit"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Edit NPC")
      expect(response.body).to include("Existing")
    end
  end

  describe "PATCH /campaigns/:campaign_id/npcs/:id" do
    let!(:npc) { create(:npc, campaign: campaign, name: "Old") }

    before { sign_in user }

    it "updates the NPC and redirects to its show page" do
      patch "/campaigns/#{campaign.id}/npcs/#{npc.id}",
            params: { npc: { name: "New", location: "Updated", public_description: "Updated" } }

      expect(response).to redirect_to("/campaigns/#{campaign.id}/npcs/#{npc.id}")
      expect(npc.reload.name).to eq("New")
      expect(npc.reload.location).to eq("Updated")
    end

    it "re-renders the form on validation failure" do
      patch "/campaigns/#{campaign.id}/npcs/#{npc.id}",
            params: { npc: { name: "" } }

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  describe "DELETE /campaigns/:campaign_id/npcs/:id" do
    let!(:npc) { create(:npc, campaign: campaign) }

    before { sign_in user }

    it "deletes the NPC and redirects to the campaign show page" do
      expect {
        delete "/campaigns/#{campaign.id}/npcs/#{npc.id}"
      }.to change { campaign.npcs.count }.by(-1)

      expect(response).to redirect_to("/campaigns/#{campaign.id}")
    end
  end

  describe "tenant scoping" do
    let(:other_campaign) { create(:campaign, user: other_user) }
    let!(:npc) { create(:npc, campaign: other_campaign) }

    before { sign_in user }

    it "404s when accessing another user's NPC" do
      get "/campaigns/#{other_campaign.id}/npcs/#{npc.id}"
      expect(response).to have_http_status(:not_found)
    end
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/requests/admin/npcs_spec.rb`
Expected: FAIL with `uninitialized constant Admin::NpcsController` or routing errors.

- [ ] **Step 3: Create the controller**

Create `app/controllers/admin/npcs_controller.rb`:

```ruby
module Admin
  class NpcsController < Admin::ApplicationController
    before_action :load_campaign
    before_action :load_npc, only: [ :show, :edit, :update, :destroy ]

    def show
      render Admin::Npcs::ShowComponent.new(campaign: @campaign, npc: @npc)
    end

    def new
      @npc = @campaign.npcs.build
      render Admin::Npcs::FormComponent.new(campaign: @campaign, npc: @npc)
    end

    def create
      @npc = @campaign.npcs.build(npc_params)
      if @npc.save
        redirect_to admin_campaign_npc_path(@campaign, @npc), notice: "NPC created."
      else
        render Admin::Npcs::FormComponent.new(campaign: @campaign, npc: @npc),
               status: :unprocessable_entity
      end
    end

    def edit
      render Admin::Npcs::FormComponent.new(campaign: @campaign, npc: @npc)
    end

    def update
      if @npc.update(npc_params)
        redirect_to admin_campaign_npc_path(@campaign, @npc), notice: "NPC updated."
      else
        render Admin::Npcs::FormComponent.new(campaign: @campaign, npc: @npc),
               status: :unprocessable_entity
      end
    end

    def destroy
      @npc.destroy
      redirect_to admin_campaign_path(@campaign), notice: "NPC deleted."
    end

    private

    def load_campaign
      @campaign = current_user.campaigns.find(params[:campaign_id])
    end

    def load_npc
      @npc = @campaign.npcs.find(params[:id])
    end

    def npc_params
      params.require(:npc).permit(:name, :public_description, :location)
    end
  end
end
```

- [ ] **Step 4: Run, verify it passes**

Run: `bundle exec rspec spec/requests/admin/npcs_spec.rb`
Expected: 11 examples, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add app/controllers/admin/npcs_controller.rb spec/requests/admin/npcs_spec.rb
git commit -m "Add Admin::NpcsController (#17)"
```

---

### Task 20: NpcSecretsController + request spec

**Files:**
- Create: `app/controllers/admin/npc_secrets_controller.rb`
- Create: `spec/requests/admin/npc_secrets_spec.rb`

- [ ] **Step 1: Write the failing request spec**

Create `spec/requests/admin/npc_secrets_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe "Admin::NpcSecrets", type: :request do
  before { host! "admin.gygaxagain.com" }

  let(:user)     { create(:user) }
  let(:campaign) { create(:campaign, user: user) }
  let(:npc)      { create(:npc, campaign: campaign) }

  describe "authenticated" do
    before { sign_in user }

    it "GET new renders the form" do
      get "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets/new"
      expect(response).to be_ok
      expect(response.body).to include("New NPC secret")
    end

    it "POST creates and redirects to the NPC show" do
      expect {
        post "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets",
             params: { npc_secret: { label: "True name", content: "Born Marabelle." } }
      }.to change { npc.secrets.count }.by(1)

      expect(response).to redirect_to("/campaigns/#{campaign.id}/npcs/#{npc.id}")
    end

    it "POST re-renders on validation failure" do
      post "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets",
           params: { npc_secret: { label: "", content: "" } }

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "GET show renders the secret detail" do
      secret = create(:npc_secret, npc: npc, label: "True name", content: "Hidden truth.")

      get "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets/#{secret.id}"

      expect(response).to be_ok
      expect(response.body).to include("True name")
      expect(response.body).to include("Hidden truth.")
    end

    it "GET edit renders the form prefilled" do
      secret = create(:npc_secret, npc: npc, label: "True name")

      get "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets/#{secret.id}/edit"

      expect(response).to be_ok
      expect(response.body).to include("Edit NPC secret")
      expect(response.body).to include("True name")
    end

    it "PATCH updates and redirects to the NPC show" do
      secret = create(:npc_secret, npc: npc)

      patch "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets/#{secret.id}",
            params: { npc_secret: { content: "updated content" } }

      expect(response).to redirect_to("/campaigns/#{campaign.id}/npcs/#{npc.id}")
      expect(secret.reload.content).to eq("updated content")
    end

    it "DELETE destroys and redirects to the NPC show" do
      secret = create(:npc_secret, npc: npc)

      expect {
        delete "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets/#{secret.id}"
      }.to change { npc.secrets.count }.by(-1)

      expect(response).to redirect_to("/campaigns/#{campaign.id}/npcs/#{npc.id}")
    end

    it "404s when accessing another user's NPC" do
      other_user = create(:user)
      other_campaign = create(:campaign, user: other_user)
      other_npc = create(:npc, campaign: other_campaign)

      get "/campaigns/#{other_campaign.id}/npcs/#{other_npc.id}/npc_secrets/new"
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "unauthenticated" do
    it "redirects to apex sign-in" do
      get "/campaigns/#{campaign.id}/npcs/#{npc.id}/npc_secrets/new"
      expect(response).to have_http_status(:found)
      expect(response.location).to include("gygaxagain.com/users/sign_in")
    end
  end
end
```

- [ ] **Step 2: Run, verify it fails**

Run: `bundle exec rspec spec/requests/admin/npc_secrets_spec.rb`
Expected: FAIL with `uninitialized constant Admin::NpcSecretsController` or routing errors.

- [ ] **Step 3: Create the controller**

Create `app/controllers/admin/npc_secrets_controller.rb`:

```ruby
module Admin
  class NpcSecretsController < Admin::ApplicationController
    before_action :load_campaign_and_npc
    before_action :load_secret, only: %i[show edit update destroy]

    def show
      render Admin::NpcSecrets::ShowComponent.new(campaign: @campaign, npc: @npc, secret: @secret)
    end

    def new
      @secret = @npc.secrets.new
      render Admin::NpcSecrets::FormComponent.new(campaign: @campaign, npc: @npc, secret: @secret)
    end

    def create
      @secret = @npc.secrets.new(npc_secret_params)
      if @secret.save
        redirect_to admin_campaign_npc_path(@campaign, @npc), notice: "NPC secret created."
      else
        render Admin::NpcSecrets::FormComponent.new(campaign: @campaign, npc: @npc, secret: @secret),
               status: :unprocessable_entity
      end
    end

    def edit
      render Admin::NpcSecrets::FormComponent.new(campaign: @campaign, npc: @npc, secret: @secret)
    end

    def update
      if @secret.update(npc_secret_params)
        redirect_to admin_campaign_npc_path(@campaign, @npc), notice: "NPC secret updated."
      else
        render Admin::NpcSecrets::FormComponent.new(campaign: @campaign, npc: @npc, secret: @secret),
               status: :unprocessable_entity
      end
    end

    def destroy
      @secret.destroy!
      redirect_to admin_campaign_npc_path(@campaign, @npc), notice: "NPC secret removed."
    end

    private

    def load_campaign_and_npc
      @campaign = current_user.campaigns.find(params[:campaign_id])
      @npc = @campaign.npcs.find(params[:npc_id])
    rescue ActiveRecord::RecordNotFound
      head :not_found
    end

    def load_secret
      @secret = @npc.secrets.find(params[:id])
    end

    def npc_secret_params
      params.require(:npc_secret).permit(:label, :content)
    end
  end
end
```

- [ ] **Step 4: Run, verify it passes**

Run: `bundle exec rspec spec/requests/admin/npc_secrets_spec.rb`
Expected: 9 examples, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add app/controllers/admin/npc_secrets_controller.rb spec/requests/admin/npc_secrets_spec.rb
git commit -m "Add Admin::NpcSecretsController (#17)"
```

---

### Task 21: Embed NPCs section in Campaign Show

**Files:**
- Modify: `app/components/admin/campaigns/show_component.html.erb`

- [ ] **Step 1: Add a failing assertion (if a campaign show spec exists)**

Check first: `ls spec/components/admin/campaigns/show_component_spec.rb`

If it exists, append an `it` block at the end of the outer `describe`:

```ruby
  it "renders the embedded NPCs section" do
    campaign = create(:campaign)
    create(:npc, campaign: campaign, name: "Old Mara")
    render_inline(described_class.new(campaign: campaign))

    expect(page).to have_text(/npcs/i)
    expect(page).to have_link("Old Mara")
  end
```

Otherwise rely on `npcs_spec.rb` request spec for coverage.

- [ ] **Step 2: Run the spec (if it exists), verify it fails**

Run: `bundle exec rspec spec/components/admin/campaigns/show_component_spec.rb`
Expected: the new example fails.

- [ ] **Step 3: Modify the template**

Open `app/components/admin/campaigns/show_component.html.erb`. After the line added in Task 11 (the Factions render), add a sibling render call for NPCs:

```erb
    <%= render Admin::Npcs::IndexComponent.new(campaign: campaign, npcs: campaign.npcs.order(:name)) %>
```

After editing, the tail of the file should look like:

```erb
      <% else %>
        <p class="mt-8 text-slate-400">No scenes yet. Create one to start playing.</p>
      <% end %>
    </div>

    <%= render Admin::Factions::IndexComponent.new(campaign: campaign, factions: campaign.factions.order(:name)) %>
    <%= render Admin::Npcs::IndexComponent.new(campaign: campaign, npcs: campaign.npcs.order(:name)) %>
  </div>
</div>
```

- [ ] **Step 4: Run specs, verify they pass**

Run: `bundle exec rspec spec/components/admin/campaigns/ spec/requests/admin/npcs_spec.rb`
Expected: all examples pass.

- [ ] **Step 5: Commit**

```bash
git add app/components/admin/campaigns/show_component.html.erb spec/components/admin/campaigns/show_component_spec.rb 2>/dev/null || git add app/components/admin/campaigns/show_component.html.erb
git commit -m "Embed NPCs section in campaign show (#17)"
```

---

### Task 22: Smoke — full test suite + manual verification

**Files:** none.

- [ ] **Step 1: Run the full RSpec suite**

Run: `bundle exec rspec`
Expected: all examples pass. If anything other than the new tests fails, investigate — the new code must not regress existing behavior.

- [ ] **Step 2: Run the linters**

Run: `bundle exec rubocop && bundle exec erb_lint --lint-all`
Expected: no offenses. Fix any style issues inline, then re-run.

- [ ] **Step 3: Run Brakeman**

Run: `bin/brakeman --no-pager`
Expected: no new warnings introduced by this change.

- [ ] **Step 4: Manual smoke (optional but recommended)**

Boot the dev server: `bin/dev`

In a browser, sign in at `gygaxagain.com/users/sign_in`, navigate to `admin.gygaxagain.com/campaigns/<seeded-campaign-id>`, then:
1. Verify the Factions and NPCs sections appear (empty states OK).
2. Click "New faction", create one with a name + description; confirm redirect to the faction show page.
3. From the faction show, click "New secret", create one; confirm redirect back to faction show with the secret listed.
4. Edit and delete the secret; edit and delete the faction. Verify redirects and flash messages.
5. Repeat for an NPC + NPC secret (form has the extra `Location` field).
6. Try to access another user's faction/NPC by URL — verify 404 (requires a second seeded user, or skip this step).

- [ ] **Step 5: Final commit (if any cleanup occurred)**

If lint/Brakeman fixes were needed, commit them:

```bash
git add -A
git commit -m "Lint and Brakeman cleanup for admin faction/npc CRUD (#17)"
```

If nothing needed cleanup, skip this step.

---

## Verification against the spec

All six acceptance criteria from the design spec are covered:

1. *Factions/NPCs sections on campaign show* — Tasks 11, 21.
2. *Secrets management from faction/NPC show* — Tasks 7 (Faction Show + FactionSecret rows), 17 (NPC Show + NpcSecret rows), 10, 20.
3. *Tenant isolation (404 on other-user resources)* — `tenant scoping` blocks in Tasks 9, 10, 19, 20.
4. *Validation errors re-render with `:unprocessable_entity`* — covered in every controller spec (Tasks 9, 10, 19, 20).
5. *Full test suite + CI green* — Task 22.
6. *Phase 0 playing-MVP criterion satisfied* — implicit once Tasks 1–22 land; verified via manual smoke in Task 22.
