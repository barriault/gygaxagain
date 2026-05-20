# Campaign Show Redesign — Header Card + Tabbed Resource Indexes

Date: 2026-05-20
Status: Design approved; ready for implementation planning.
Builds on: [`2026-05-20-issue-17-admin-faction-npc-crud-design.md`](2026-05-20-issue-17-admin-faction-npc-crud-design.md) (which introduced the embedded Factions + NPCs sections this design replaces).

## Purpose

The admin campaign show page currently renders Scenes, Factions, and NPCs as three stacked sections on a single long page, with PCs accessible only via a "Manage PCs" link to a separate page styled differently from its siblings. The result is visually inconsistent and scrolls heavily on a campaign with non-trivial content. This redesign reorganizes the campaign-scoped admin surface around a tabbed pattern: each of the four resource types — Scenes, Factions, NPCs, PCs — gets its own URL and its own controller `#index` action, sharing a campaign-header card and tab strip rendered above the per-tab content.

The redesign also drops the chaos factor surface entirely from the admin side. Chaos factor was a placeholder for the Mythic oracle workflow that will land in a later phase; until then, the column, controller, component, and route are dead weight.

## Scope

In:

- Two new shared components: `Admin::Campaigns::HeaderComponent` (dark-slate card with campaign name, description, Edit, Delete) and `Admin::Campaigns::TabsComponent` (underline tab strip with active-state highlighting and per-resource counts).
- A new `Admin::Scenes::IndexComponent` (Scenes previously had no Index component because the controller's `#index` only redirected).
- Restructured `Admin::ScenesController#index`, `Admin::FactionsController#index`, `Admin::NpcsController#index`, `Admin::PlayerCharactersController#index` — each now renders a real index page with the shared chrome.
- `Admin::CampaignsController#show` becomes a redirect to `admin_campaign_scenes_path`.
- Shared header + tab strip rendered on every campaign-scoped page (the four index pages, plus every nested resource's show/new/edit, plus scene audits).
- Removal of back-link affordances from existing Faction / NPC / FactionSecret / NpcSecret / scene-audit show components (the header is now the navigation anchor on every page).
- Removal of the campaign-show monolith: `Admin::Campaigns::ShowComponent` and its template + spec are deleted.
- Removal of the chaos factor: column, route, controller, component, factory references, seeds references.
- PC index page restyled to match the other three tabs (row layout, "New PC" CTA in the same position, same empty state shape).

Out (deferred or permanently out of scope):

- Stimulus controller for tabs. The redesign is server-rendered; tab switches are full Turbo Drive navigations, fast enough on this stack.
- Lazy-loading tab content via Turbo Frames. Each tab is its own route; if a tab grows expensive in the future it can lazy-load independently without retrofitting the rest.
- Mobile-specific layout tweaks beyond Tailwind defaults. The dark-slate styling already wraps reasonably; explicit mobile responsiveness can be a follow-up.
- Reordering of tabs. The order Scenes → Factions → NPCs → PCs is locked.
- Migrating chaos factor to a different surface or preserving the data. The column is dropped without backup; existing campaigns lose the value.
- Adding a campaign settings tab. The header card carries Edit/Delete; if a richer settings surface is needed later, it becomes a fifth tab.
- Persisting "last visited tab" per user. Every visit to `/campaigns/:id` lands on Scenes.

## Architecture

### Routing

`config/routes/admin.rb` modifications:

- The campaigns block keeps its `resources :campaigns do … end` shape.
- The nested `resource :chaos_factor, only: [:update], controller: "chaos_factors"` line is removed.
- All other nested resources (`scenes`, `factions`, `npcs`, `player_characters`) remain as-is. The four `#index` routes are already defined by their respective `resources` declarations.

After the change:

| Path | Action |
|---|---|
| `GET /campaigns/:id` | redirects to `/campaigns/:id/scenes` |
| `GET /campaigns/:id/scenes` | `Admin::ScenesController#index` |
| `GET /campaigns/:id/factions` | `Admin::FactionsController#index` |
| `GET /campaigns/:id/npcs` | `Admin::NpcsController#index` |
| `GET /campaigns/:id/player_characters` | `Admin::PlayerCharactersController#index` |

### Controllers

`Admin::CampaignsController#show`:

```ruby
def show
  @campaign = current_user.campaigns.find(params[:id])
  redirect_to admin_campaign_scenes_path(@campaign)
end
```

The `Admin::Campaigns::ShowComponent.new(campaign: @campaign)` render is removed.

`Admin::ScenesController#index`:

```ruby
def index
  scenes = @campaign.scenes.order(:position)
  render Admin::Scenes::IndexComponent.new(campaign: @campaign, scenes: scenes)
end
```

(Previously a redirect to campaign show.)

`Admin::FactionsController#index`:

```ruby
def index
  factions = @campaign.factions.order(:name)
  render Admin::Factions::IndexComponent.new(campaign: @campaign, factions: factions)
end
```

(Previously a redirect.)

`Admin::NpcsController#index`: same shape, `@campaign.npcs.order(:name)`.

`Admin::PlayerCharactersController#index`: keeps existing collection-loading logic, switches its render call to use the same shared-chrome pattern. The collection ordering matches whatever the existing controller uses.

Existing post-create / post-destroy redirects continue to target `admin_campaign_path(@campaign)`. Because the show now redirects to the scenes tab, those redirects land naturally at the scenes index; no per-controller redirect changes are needed.

### Shared components

`Admin::Campaigns::HeaderComponent`:

- Constructor: `def initialize(campaign:)`.
- Renders a dark-slate card: small "CAMPAIGN" eyebrow band, `campaign.name` as h1, `campaign.public_description` (if present) as a paragraph below the name, an action row at the right with Edit (subdued, light fill) and Delete (rose, button_to with turbo_confirm).
- Edit link targets `edit_admin_campaign_path(campaign)`.
- Delete button targets `admin_campaign_path(campaign)` with `method: :delete`, `data: { turbo_confirm: "Delete '#{campaign.name}'? This cannot be undone." }`.

`Admin::Campaigns::TabsComponent`:

- Constructor: `def initialize(campaign:, active:)`. `active:` is a symbol — one of `:scenes`, `:factions`, `:npcs`, `:player_characters`.
- Internally defines four tab descriptors (label, path helper, count expression, key). Iterates and renders each as a link with active-styling when its key matches `active:`.
- Active tab styling: `text-slate-100 font-semibold border-b-2 border-slate-100 -mb-px`.
- Inactive tab styling: `text-slate-400 hover:text-slate-200`.
- Each tab includes a faint count next to its label (e.g., "Factions 3"). Counts come from `campaign.scenes.count`, `campaign.factions.count`, `campaign.npcs.count`, `campaign.player_characters.count`.
- The strip wraps in a `<div>` with `border-b border-slate-700` and horizontal flex with `gap-6`.

### Per-tab IndexComponents

`Admin::Scenes::IndexComponent` (new):

- Constructor: `def initialize(campaign:, scenes:)`.
- Renders, in order:
  1. `Admin::Campaigns::HeaderComponent.new(campaign:)`
  2. `Admin::Campaigns::TabsComponent.new(campaign:, active: :scenes)`
  3. Section heading "Scenes" + "New scene" link (top-right) — matches the existing Faction/Npc heading style.
  4. List of `Admin::Scenes::RowComponent`s if scenes exist, else the empty-state paragraph.

`Admin::Factions::IndexComponent` (existing, refactored):

- Same constructor (`campaign:, factions:`), same row component, same empty state.
- Template now renders `HeaderComponent` and `TabsComponent` at the top before the existing Factions section heading + list.
- Used by `FactionsController#index` directly (no longer embedded in campaign show).

`Admin::Npcs::IndexComponent` (existing, refactored): mirrors Factions with `:npcs` active.

`Admin::PlayerCharacters::IndexComponent` (existing, refactored): same chrome at the top; the PC list body is restructured from `<table>` rows to the same `<ul>` + `RowComponent` shape used by Scenes/Factions/NPCs. The PC `RowComponent` template is updated to render as an `<li>` flex row instead of `<tr>`, matching the dark-slate row layout.

### Header on detail pages

`HeaderComponent` and `TabsComponent` render on every page under `/campaigns/:id/*`, with `active:` set to whichever tab the current page belongs to. Detail pages affected:

- `Admin::Scenes::FormComponent` (new / edit) — active `:scenes`.
- `Admin::Scenes::AuditComponent` (scene audit) — active `:scenes`.
- `Admin::Factions::ShowComponent`, `FormComponent` — active `:factions`.
- `Admin::FactionSecrets::ShowComponent`, `FormComponent` — active `:factions`.
- `Admin::Npcs::ShowComponent`, `FormComponent` — active `:npcs`.
- `Admin::NpcSecrets::ShowComponent`, `FormComponent` — active `:npcs`.
- `Admin::PlayerCharacters::ShowComponent`, `FormComponent` — active `:player_characters`.

Existing back-link affordances (`← Back to campaign`, `← Back to {faction_name}`, etc.) are removed from each of these templates. The header card (whose name links to `admin_campaign_path(campaign)`, which redirects to scenes) and the tab strip together cover navigation back up and across.

### Chaos factor removal

- Database migration: `remove_column :campaigns, :chaos_factor, :integer, default: 5, null: false`.
- Files deleted: `app/controllers/admin/chaos_factors_controller.rb`, `app/components/admin/campaigns/chaos_factor_component.rb`, `app/components/admin/campaigns/chaos_factor_component.html.erb`, and any corresponding specs.
- Routes: remove the `resource :chaos_factor` declaration.
- Factory: `spec/factories/campaigns.rb` — remove any `chaos_factor` attribute.
- Seeds: `db/seeds.rb` — remove any chaos_factor assignment.
- A grep for `chaos_factor` across the codebase must return zero hits after this change. Any references found in passes outside the above list are cleaned up too.

### Campaign show monolith removal

- `app/components/admin/campaigns/show_component.rb` — deleted.
- `app/components/admin/campaigns/show_component.html.erb` — deleted.
- `spec/components/admin/campaigns/show_component_spec.rb` — deleted (existing assertions about embedded Factions / NPCs sections are no longer meaningful; equivalent assertions live on the new index page specs).

## Tests

### New request specs

- `spec/requests/admin/campaigns_spec.rb` (existing) gains a test asserting `GET /campaigns/:id` redirects to `/campaigns/:id/scenes`.

### Modified request specs

- `spec/requests/admin/scenes_spec.rb` — the existing `GET /campaigns/:campaign_id/scenes (index)` test currently asserts a redirect to campaign show. Flip it to assert it renders the scenes index page with `:ok` status and includes the campaign name + tab labels.
- `spec/requests/admin/factions_spec.rb` — similarly flip the index test.
- `spec/requests/admin/npcs_spec.rb` — similarly flip.
- `spec/requests/admin/player_characters_spec.rb` (existing) — assert the new chrome appears on the index page.

### New component specs

- `spec/components/admin/campaigns/header_component_spec.rb`:
  - Renders campaign name.
  - Renders public_description if present; omits the description paragraph if blank.
  - Edit link present with correct href.
  - Delete button present with correct href and turbo_confirm.

- `spec/components/admin/campaigns/tabs_component_spec.rb`:
  - All four tabs render with the right labels and hrefs.
  - The `active:` tab gets active styling; the others don't.
  - Counts render next to each label.
  - Counts reflect actual collection sizes (test with N scenes, M factions, etc.).

- `spec/components/admin/scenes/index_component_spec.rb` (new):
  - Renders HeaderComponent.
  - Renders TabsComponent with `active: :scenes`.
  - Renders "New scene" link.
  - Renders one row per scene when scenes exist.
  - Renders empty state when no scenes.

### Modified component specs

- `spec/components/admin/factions/index_component_spec.rb` — gains assertions that HeaderComponent and TabsComponent render; previous assertions about heading + new link + rows remain.
- `spec/components/admin/npcs/index_component_spec.rb` — same shape.
- `spec/components/admin/player_characters/index_component_spec.rb` (if exists) — gains chrome assertions; updated to match restructured PC list layout.
- `spec/components/admin/factions/show_component_spec.rb`, `npcs/show_component_spec.rb`, `faction_secrets/show_component_spec.rb`, `npc_secrets/show_component_spec.rb` — back-link assertions removed; replaced with assertions that HeaderComponent and TabsComponent are present.
- `spec/components/admin/factions/form_component_spec.rb`, `npcs/form_component_spec.rb`, `faction_secrets/form_component_spec.rb`, `npc_secrets/form_component_spec.rb`, `scenes/form_component_spec.rb` — gain chrome assertions.
- Existing PC component specs — updated to match restructured row layout.

### Deleted specs

- `spec/components/admin/campaigns/show_component_spec.rb`.
- `spec/components/admin/campaigns/chaos_factor_component_spec.rb` (if it exists).
- Any chaos_factors controller request spec.

## File inventory

New files:

- `app/components/admin/campaigns/header_component.rb`
- `app/components/admin/campaigns/header_component.html.erb`
- `app/components/admin/campaigns/tabs_component.rb`
- `app/components/admin/campaigns/tabs_component.html.erb`
- `app/components/admin/scenes/index_component.rb`
- `app/components/admin/scenes/index_component.html.erb`
- `spec/components/admin/campaigns/header_component_spec.rb`
- `spec/components/admin/campaigns/tabs_component_spec.rb`
- `spec/components/admin/scenes/index_component_spec.rb`
- One database migration file (`db/migrate/*_remove_chaos_factor_from_campaigns.rb`).

Modified files (controllers):

- `app/controllers/admin/campaigns_controller.rb` — `#show` becomes redirect.
- `app/controllers/admin/scenes_controller.rb` — `#index` renders.
- `app/controllers/admin/factions_controller.rb` — `#index` renders.
- `app/controllers/admin/npcs_controller.rb` — `#index` renders.
- `app/controllers/admin/player_characters_controller.rb` — `#index` renders via shared chrome.

Modified files (components):

- `app/components/admin/factions/index_component.html.erb` — adds chrome at top.
- `app/components/admin/factions/show_component.html.erb` — adds chrome, removes back link.
- `app/components/admin/factions/form_component.html.erb` — adds chrome.
- `app/components/admin/npcs/index_component.html.erb` — adds chrome.
- `app/components/admin/npcs/show_component.html.erb` — adds chrome, removes back link.
- `app/components/admin/npcs/form_component.html.erb` — adds chrome.
- `app/components/admin/faction_secrets/show_component.html.erb` — adds chrome, removes back link.
- `app/components/admin/faction_secrets/form_component.html.erb` — adds chrome.
- `app/components/admin/npc_secrets/show_component.html.erb` — adds chrome, removes back link.
- `app/components/admin/npc_secrets/form_component.html.erb` — adds chrome.
- `app/components/admin/scenes/form_component.html.erb` — adds chrome.
- `app/components/admin/scenes/row_component.html.erb` — unchanged. The inline "View audit" link on closed scenes stays. It points to a scene-specific subview, not duplicated by the campaign-level chrome.
- `app/components/admin/scene_audits/show_component.html.erb` (if exists) — adds chrome.
- `app/components/admin/player_characters/index_component.html.erb` — adds chrome, restructures from `<table>` to `<ul>`/`<li>`.
- `app/components/admin/player_characters/row_component.html.erb` — restructures to `<li>` flex layout matching other resources.
- `app/components/admin/player_characters/show_component.html.erb` — adds chrome (if applicable).
- `app/components/admin/player_characters/form_component.html.erb` — adds chrome.

Modified files (routes / config):

- `config/routes/admin.rb` — drop the chaos_factor resource line.

Modified files (specs): ~12 component specs, ~5 request specs, as described above.

Deleted files:

- `app/components/admin/campaigns/show_component.rb` + `.html.erb` + spec.
- `app/components/admin/campaigns/chaos_factor_component.rb` + `.html.erb` + spec (if present).
- `app/controllers/admin/chaos_factors_controller.rb` + spec (if present).

## Acceptance criteria

1. `GET /campaigns/:id` redirects to `/campaigns/:id/scenes`.
2. Each of the four index pages — `/scenes`, `/factions`, `/npcs`, `/player_characters` — renders with the campaign header card at the top, the tab strip below it, and the per-resource list (or empty state) below that.
3. The active tab is visually distinct on each page; clicking another tab navigates to its index URL.
4. Every campaign-scoped detail page (show, new, edit) under `/campaigns/:id/*` also renders the header card and tab strip.
5. The campaign header includes Edit and Delete affordances that work on every page they appear.
6. Chaos factor is fully removed: no `chaos_factor` column, no controller, no route, no component, no factory/seeds reference. `grep -r chaos_factor .` returns no hits.
7. The PC index page is visually consistent with Scenes / Factions / NPCs (row-based list, same heading style, same New CTA placement).
8. The full RSpec admin suite (`spec/requests/admin/`, `spec/components/admin/`) passes with the modified and new specs.
9. RuboCop, erb_lint, and Brakeman remain clean (no new offenses introduced).

## Self-review notes

This redesign undoes a meaningful chunk of the work that just landed in issue #17 — specifically the embedded Factions / NPCs sections on the campaign show. That's intentional: the embedding was the smallest acceptable solution to the Phase 0 playing-MVP criterion, and the user already knew at that point that the resulting UX would need a second pass. The cost of the rework is mostly mechanical (move three render calls, add chrome to a dozen templates, restyle the PC list). The new structure is the one the codebase will live with long-term.

Chaos factor removal is the riskiest piece because we don't know yet whether anything else references the column. A whole-codebase grep before the migration runs is the safety check. If a service object or ViewModel turns out to reference it, the plan adds a cleanup task for that file.

PCs require the most adjustment because they currently use a `<table>` layout that the other three resources don't. The plan should treat the PC restyle as its own task block so it can be reviewed independently from the chrome-extraction work.

Header-on-every-page is a deliberate choice for navigational consistency. It does add visual weight to detail pages. If the form pages feel cramped during implementation, that's a real signal worth investigating — but the spec commits to this direction and the plan should not pre-emptively reconsider it.
