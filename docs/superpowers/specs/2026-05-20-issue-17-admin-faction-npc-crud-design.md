# Issue #17 — Admin CRUD for Factions, NPCs, and their Secrets

Date: 2026-05-20
Status: Design approved; ready for implementation planning.
Resolves: [#17](https://github.com/barriault/gygaxagain/issues/17) (sub-issue of #10).

## Purpose

The Phase 0 playing-MVP definition of done in [`2026-05-13-v2-phase-0-roadmap-design.md`](2026-05-13-v2-phase-0-roadmap-design.md) requires that "a logged-in user can author a campaign (with at least Factions and NPCs) via the admin surface at `admin.gygaxagain.com`." Phase 5 created the `Faction`, `Npc`, `FactionSecret`, and `NpcSecret` models and their asymmetry-respecting ViewModels, but never built the admin surfaces to manage them. The seeded campaign exists only because `db/seeds.rb` writes the rows directly. Without this work, Phase 9 cannot close.

This spec scopes the admin CRUD surfaces needed to satisfy that criterion, mirroring the existing `Admin::Scenes` / `Admin::SceneSecrets` patterns with one deliberate departure: Factions and NPCs each get a dedicated Show page (because they own a child collection — their Secrets — which the parent Show absorbs the index responsibility for).

## Scope

In:

- `Admin::FactionsController` and `Admin::NpcsController` (campaign-nested), each with `new`, `create`, `show`, `edit`, `update`, `destroy`.
- `Admin::FactionSecretsController` and `Admin::NpcSecretsController` (parent-nested), each with `new`, `create`, `show`, `edit`, `update`, `destroy` (no `index`).
- ViewComponents for each: Index, Show, Form, Row for Factions/NPCs; Show, Form, Row for their Secrets.
- Request specs and component specs.
- Routes additions in `config/routes/admin.rb`.
- One modification to `Admin::Campaigns::ShowComponent` to embed the new sections.

Out (deferred or permanently out of scope):

- Faction/NPC ordering, drag-and-drop, manual sorting.
- Search/filter UI.
- Bulk operations.
- Turbo-frame inline editing — full page navigations only (matches existing Scenes pattern).
- `Revelation` / `RevelationSecret` / `Module` admin CRUD (later phases).
- Changes to `Admin::NavComponent`. Factions and NPCs are campaign-scoped, accessed only via the campaign show page — there is no global nav entry, matching how Scenes work today.
- Player-facing surfaces. These are admin-side controllers; ViewModel asymmetry constraints do not apply here. The Player namespace is untouched.

## Architecture

### Routes

Added to `config/routes/admin.rb`, nested under the existing `resources :campaigns`:

```ruby
resources :factions do
  resources :faction_secrets, except: [:index]
end
resources :npcs do
  resources :npc_secrets, except: [:index]
end
```

Secrets skip `:index` because the parent Show page is the secrets index — it lists the parent's secrets inline with a "New Secret" CTA. This is a deliberate departure from the `Admin::SceneSecrets` pattern (where Scene has no Show, so SceneSecrets needs its own Index page). Factions and NPCs do have a Show, so the redundant secrets-index page is omitted.

### Controllers

All four new controllers descend from `Admin::ApplicationController` (which provides `before_action :authenticate_user!`). Authorization is by association scoping through `current_user.campaigns.find(params[:campaign_id])` — the same default-deny pattern used by `Admin::ScenesController` and `Admin::SceneSecretsController`. No Pundit, no policies. A failed `find` raises `ActiveRecord::RecordNotFound`, which Rails renders as a 404.

`Admin::FactionsController`:

- `before_action :load_campaign` on all actions.
- `before_action :load_faction` on `show`, `edit`, `update`, `destroy`.
- `load_campaign`: `@campaign = current_user.campaigns.find(params[:campaign_id])`.
- `load_faction`: `@faction = @campaign.factions.find(params[:id])`.
- Strong params: `params.require(:faction).permit(:name, :public_description)`.
- `new`/`create` render `Admin::Factions::FormComponent`; on validation failure, re-render with `status: :unprocessable_entity`.
- `create` and `update` on success redirect to `admin_campaign_faction_path(@campaign, @faction)` (the show page — the natural next step is adding secrets).
- `destroy` redirects to `admin_campaign_path(@campaign)`.
- `show` renders `Admin::Factions::ShowComponent`.
- `edit` renders `Admin::Factions::FormComponent`.

`Admin::NpcsController`: identical shape. Strong params: `params.require(:npc).permit(:name, :public_description, :location)`.

`Admin::FactionSecretsController`:

- `before_action :load_campaign`, `:load_faction`, `:load_secret` (where applicable).
- `load_secret`: `@faction_secret = @faction.secrets.find(params[:id])` (the existing `has_many :secrets, class_name: "FactionSecret"` association on `Faction`).
- Strong params: `params.require(:faction_secret).permit(:label, :content)`.
- All post-action redirects target `admin_campaign_faction_path(@campaign, @faction)` (the parent's show, which lists the secrets).

`Admin::NpcSecretsController`: identical shape, scoped through `@npc.secrets`.

None of these controllers have `move_up`/`move_down`. Factions, NPCs, and their secrets are unordered — only Scenes have a `position` column, because the play surface walks scenes sequentially.

### Components

ViewComponent files under `app/components/admin/`, matching existing naming.

`app/components/admin/factions/` — four components (each `.rb` + `.html.erb`):

- `IndexComponent(campaign:, factions:)` — renders the Factions section embedded in the Campaign Show page. Section heading, list of `RowComponent`s, empty-state ("No factions yet"), and a "New Faction" link to `new_admin_campaign_faction_path(campaign)`. Same visual rhythm as the existing Scenes section.
- `ShowComponent(campaign:, faction:)` — dedicated Faction Show page. Renders `faction.name`, `faction.public_description`, Edit/Delete affordances on the faction, then below: the Secrets section — heading, list of `Admin::FactionSecrets::RowComponent`s, empty-state, "New Secret" link. This component absorbs the role that a separate secrets-index would otherwise play.
- `FormComponent(campaign:, faction:)` — new/edit form. Infers `form_url` and `form_method` from `faction.persisted?` (existing pattern from `Admin::Scenes::FormComponent`). Fields: `name` (text), `public_description` (textarea).
- `RowComponent(campaign:, faction:)` — single faction row used inside `IndexComponent`. Name links to Show; truncated public_description; Edit/Delete actions.

`app/components/admin/npcs/` — same four-component shape. `FormComponent` has an additional `location` field (text input).

`app/components/admin/faction_secrets/` — three components (no Index, since `Admin::Factions::ShowComponent` is the index):

- `ShowComponent(campaign:, faction:, secret:)` — displays `label`, `content`, Edit/Delete affordances. Linked from each secret row on the Faction Show page.
- `FormComponent(campaign:, faction:, secret:)` — new/edit form. Infers form_url/method from `secret.persisted?`. Fields: `label` (text), `content` (textarea).
- `RowComponent(campaign:, faction:, secret:)` — single secret row used inside `Admin::Factions::ShowComponent`. Label links to the secret's Show; content preview; Edit/Delete actions.

`app/components/admin/npc_secrets/` — same three-component shape, scoped through Npc.

### Integration with existing Campaign Show

`app/components/admin/campaigns/show_component.html.erb` is modified to render the two new section components after its existing Scenes section:

```erb
<%= render Admin::Factions::IndexComponent.new(campaign: @campaign, factions: @campaign.factions) %>
<%= render Admin::Npcs::IndexComponent.new(campaign: @campaign, npcs: @campaign.npcs) %>
```

This is the only modification to an existing view. Everything else is purely additive.

### Authentication and authorization

Inherited entirely from `Admin::ApplicationController`'s `before_action :authenticate_user!` (Devise) plus the `current_user.campaigns.find` scoping chain. A user attempting to view, edit, or delete another user's faction (or any descendant secret) receives a 404 from `ActiveRecord::RecordNotFound`. This is the same model used by every other admin controller; no new pattern is introduced.

## Tests

### Request specs

One per controller, under `spec/requests/admin/`:

- `factions_spec.rb`
- `npcs_spec.rb`
- `faction_secrets_spec.rb`
- `npc_secrets_spec.rb`

Each follows the existing convention: `host! "admin.gygaxagain.com"`, Devise `sign_in user`. Coverage per controller:

- Auth boundary: unauthenticated request redirects to sign-in; another user's resource returns 404.
- CRUD happy path: `GET new`, `POST create` (valid), `GET show` (Factions/Npcs only), `GET edit`, `PATCH update` (valid), `DELETE destroy`.
- Validation failures: `POST create` and `PATCH update` with invalid params return `:unprocessable_entity` and re-render the form with errors.
- Scoping: accessing a faction via a campaign you don't own returns 404; accessing a secret via the wrong faction returns 404.

### Component specs

One per `.rb` component (14 specs), under `spec/components/admin/`:

- `factions/{index,show,form,row}_component_spec.rb`
- `npcs/{index,show,form,row}_component_spec.rb`
- `faction_secrets/{show,form,row}_component_spec.rb`
- `npc_secrets/{show,form,row}_component_spec.rb`

Each uses `render_inline(described_class.new(...))` and asserts rendered text, form action and method, presence of edit/delete affordances, and empty-state rendering for Index components.

### Factories

Add factories under `spec/factories/` only for any of `factions`, `npcs`, `faction_secrets`, `npc_secrets` that do not already exist (Phase 5 may have created some). Existing factories are not modified.

### Asymmetry

These are admin-side surfaces and are allowed to display hidden state. The `not_to_leak` matcher is not applied here. The asymmetry boundary remains the `Player::*` namespace, which this work does not touch.

### Modified spec

`spec/components/admin/campaigns/show_component_spec.rb`, if it exists, gains one assertion per new section: that `Admin::Factions::IndexComponent` and `Admin::Npcs::IndexComponent` are rendered. If the spec file does not exist, no new spec is required at the campaign-show level — the new request specs cover the integration.

## File inventory

New files (50):

- 4 controllers under `app/controllers/admin/`.
- 28 component files (14 `.rb` + 14 `.html.erb`) under `app/components/admin/{factions,npcs,faction_secrets,npc_secrets}/`.
- 4 request specs under `spec/requests/admin/`.
- 14 component specs under `spec/components/admin/`.
- 0–4 factory files under `spec/factories/`, only if missing.

Modified files (1, or 2 if the campaign show spec exists):

- `config/routes/admin.rb`.
- `app/components/admin/campaigns/show_component.html.erb` and (if present) its spec.

`Admin::NavComponent` is not modified.

## Acceptance criteria

1. From `admin.gygaxagain.com/campaigns/:id`, the signed-in owner can see embedded Factions and NPCs sections, create new entries, edit existing ones, and delete them.
2. From a faction's show page, the signed-in owner can see all its secrets, create new secrets, edit existing ones, and delete them. Same for NPCs.
3. Any attempt by user A to access user B's faction, NPC, or any descendant secret returns 404.
4. Form validation errors re-render with `:unprocessable_entity` status and visible error messages; valid submissions redirect with a flash notice.
5. All new request specs and component specs pass. The existing test suite remains green. CI is green.
6. The Phase 0 playing-MVP criterion "A logged-in user can author a campaign (with at least Factions and NPCs) via the admin surface" is satisfied. Issue #17 closes.

## Self-review notes

The design mirrors existing `Admin::Scenes` / `Admin::SceneSecrets` patterns with one intentional structural difference: Factions and NPCs receive a dedicated Show page that absorbs the secrets-index role. This is justified by the symmetry — Factions and NPCs each own a meaningful child collection (Secrets), where Scenes own only one orderable child (SceneSecrets) and benefit more from a separate index. The trade-off is one extra component type per parent (`ShowComponent`) in exchange for one fewer route and one fewer index page per child resource.

The issue body's mention of an `Admin::NavComponent` update was over-specified. With no global Factions/NPCs nav entry (consistent with how Scenes are not in the global nav today), the nav-component change is dropped from scope. This is recorded here so the implementation plan does not reintroduce it.

Phase 9 closure depends on this work plus end-to-end playtesting. This spec covers only the CRUD surfaces; any UX polish discovered during Phase 9 playtest goes into follow-up issues, not this one.
