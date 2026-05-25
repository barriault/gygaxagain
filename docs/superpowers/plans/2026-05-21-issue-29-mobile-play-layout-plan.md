# Issue #29 — Mobile play layout — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make `/play/:scene_id` usable on iPhone Safari portrait. Below `md:` (768px), the two-column layout collapses to one column, the party roster becomes a slide-over drawer, scene-actions hide behind a ⋯ menu, and the app navbar links collapse behind a ☰. Plus a few iOS Safari paper cuts on the composer dock.

**Architecture:** Mobile-first reflow of `Play::Scenes::PlayComponent`. Same DOM nodes in both layouts — only CSS branches at `md:`. Three small new Stimulus controllers (`party_drawer`, `overflow_menu`, `app_nav`), each ≤30 lines. Three inline-SVG icon partials. No new gems. Desktop layout is bit-for-bit unchanged above `md:`.

**Tech Stack:** Rails 8, ViewComponent, Stimulus, Tailwind v4 (using `data-[open=true]:` arbitrary-value variants and `pb-[env(safe-area-inset-bottom)]` arbitrary CSS values), RSpec + Capybara + selenium-webdriver (chrome headless) for system specs.

**Spec reference:** `docs/superpowers/specs/2026-05-21-issue-29-mobile-play-layout-design.md`

---

## File map

| File | Action | Responsibility |
|------|--------|----------------|
| `app/views/play/icons/_users.html.erb` | Create | Inline SVG for 👥 (party drawer toggle). |
| `app/views/play/icons/_overflow.html.erb` | Create | Inline SVG for ⋯ (scene actions menu). |
| `app/views/play/icons/_menu.html.erb` | Create | Inline SVG for ☰ (app nav toggle). |
| `app/javascript/controllers/party_drawer_controller.js` | Create | open/close/toggle the roster slide-over via `data-open`; backdrop click and Escape close it. |
| `app/javascript/controllers/overflow_menu_controller.js` | Create | toggle dropdown next to scene title; outside-click and Escape close. |
| `app/javascript/controllers/app_nav_controller.js` | Create | toggle the collapsed navbar panel; Escape closes. |
| `app/javascript/application.js` | Modify | Register the three new controllers with the Stimulus application. |
| `app/components/play/scenes/play_component.html.erb` | Modify | Outer wrapper gains `data-controller="party-drawer"`. Header gains 👥 + ⋯ on mobile and demotes existing Reset to desktop-only. `play-grid` becomes `flex-col md:flex-row`. Sticky dock gains safe-area inset. Horizontal padding compresses on mobile. |
| `app/components/play/roster/sidebar_component.html.erb` | Modify | Aside gains drawer positioning below `md:` (off-screen right, slides in on `data-open="true"`). Adds `data-party-drawer-target="panel"`. New backdrop sibling. Desktop sticky-sidebar behavior preserved via `md:` overrides. |
| `app/components/play/composer_component.html.erb` | Modify | Hint paragraph becomes `hidden md:block`. Outer composer wrapper gains `px-4 md:px-6`. |
| `app/views/layouts/application.html.erb` | Modify | Signed-in nav row gains a mobile ☰ that toggles a collapsed panel with Admin + Sign out. Desktop row becomes `hidden md:flex`. |
| `spec/support/mobile_viewport.rb` | Create | `with_mobile_viewport { … }` helper for system specs. |
| `spec/components/play/scenes/play_component_spec.rb` | Modify | Assert mobile-only buttons + Reset desktop-only class + outer party-drawer scope. |
| `spec/components/play/roster/sidebar_component_spec.rb` | Modify | Assert drawer attributes and backdrop sibling. |
| `spec/components/play/composer_component_spec.rb` | Modify | Assert hint has `hidden md:block`. |
| `spec/system/mobile_play_layout_spec.rb` | Create | System specs at 375×667: drawer open/close/escape/backdrop, overflow menu, app-nav, stream width sanity. |
| `spec/system/desktop_play_layout_regression_spec.rb` | Create | System spec at 1280×800: two-column layout still renders, no mobile-only buttons visible. |

---

## Task ordering rationale

ViewComponent markup lands first (Tasks 1, 3, 4, 7). Component specs assert on HTML attributes — they don't need JS. Stimulus controllers come after, exercised by system specs that click the real buttons that landed in the markup tasks. This keeps the system specs simple (no `execute_script` hacks) and gives every commit a passing test suite.

---

## Task 1: Inline SVG icon partials

**Files:**
- Create: `app/views/play/icons/_users.html.erb`
- Create: `app/views/play/icons/_overflow.html.erb`
- Create: `app/views/play/icons/_menu.html.erb`

Static markup — no behavior to TDD. Component specs in later tasks verify they render.

- [ ] **Step 1: Create the directory and the users icon**

```bash
mkdir -p app/views/play/icons
```

Create `app/views/play/icons/_users.html.erb` with this exact content:

```erb
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="w-5 h-5" aria-hidden="true">
  <path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"></path>
  <circle cx="9" cy="7" r="4"></circle>
  <path d="M22 21v-2a4 4 0 0 0-3-3.87"></path>
  <path d="M16 3.13a4 4 0 0 1 0 7.75"></path>
</svg>
```

- [ ] **Step 2: Create the overflow icon**

Create `app/views/play/icons/_overflow.html.erb`:

```erb
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="currentColor" class="w-5 h-5" aria-hidden="true">
  <circle cx="5" cy="12" r="1.75"></circle>
  <circle cx="12" cy="12" r="1.75"></circle>
  <circle cx="19" cy="12" r="1.75"></circle>
</svg>
```

- [ ] **Step 3: Create the menu icon**

Create `app/views/play/icons/_menu.html.erb`:

```erb
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="w-5 h-5" aria-hidden="true">
  <line x1="3" y1="6" x2="21" y2="6"></line>
  <line x1="3" y1="12" x2="21" y2="12"></line>
  <line x1="3" y1="18" x2="21" y2="18"></line>
</svg>
```

- [ ] **Step 4: Sanity check — run erb_lint**

Run: `bundle exec erb_lint --lint-all app/views/play/icons/`
Expected: PASS (no errors).

- [ ] **Step 5: Commit**

```bash
git add app/views/play/icons/
git commit -m "Add inline SVG icon partials for mobile play UI (issue #29)"
```

---

## Task 2: Mobile viewport spec helper

**Files:**
- Create: `spec/support/mobile_viewport.rb`

Helper module included into system specs to make `resize_to` a one-liner with the right defaults.

- [ ] **Step 1: Create the helper**

Create `spec/support/mobile_viewport.rb`:

```ruby
module MobileViewport
  IPHONE_PORTRAIT = [ 375, 667 ].freeze
  DESKTOP         = [ 1280, 800 ].freeze

  def with_mobile_viewport(width: IPHONE_PORTRAIT[0], height: IPHONE_PORTRAIT[1])
    return yield unless page.driver.respond_to?(:browser)

    page.driver.browser.manage.window.resize_to(width, height)
    yield
  ensure
    if page.driver.respond_to?(:browser)
      page.driver.browser.manage.window.resize_to(*DESKTOP)
    end
  end
end

RSpec.configure do |config|
  config.include MobileViewport, type: :system
end
```

- [ ] **Step 2: Commit**

```bash
git add spec/support/mobile_viewport.rb
git commit -m "Add mobile_viewport system-spec helper (issue #29)"
```

---

## Task 3: Sidebar component → drawer markup

**Files:**
- Modify: `spec/components/play/roster/sidebar_component_spec.rb`
- Modify: `app/components/play/roster/sidebar_component.html.erb`

ViewComponent spec drives the markup change. No JS yet — Task 5 wires the controller and exercises behavior end-to-end.

- [ ] **Step 1: Append failing component spec assertions**

Append to `spec/components/play/roster/sidebar_component_spec.rb` inside the `RSpec.describe Play::Roster::SidebarComponent` block (do not replace existing examples — these are additive):

```ruby
  describe "drawer attributes" do
    it "renders the aside as the party-drawer panel target" do
      rendered = render_inline(described_class.new(scene: scene))
      aside = rendered.css("aside.roster").first
      expect(aside).not_to be_nil
      expect(aside["data-party-drawer-target"]).to eq("panel")
      expect(aside["data-open"]).to eq("false")
    end

    it "applies mobile drawer positioning by default and md: overrides for desktop" do
      rendered = render_inline(described_class.new(scene: scene))
      aside = rendered.css("aside.roster").first
      classes = aside["class"]
      # Mobile (base) classes:
      expect(classes).to include("fixed", "inset-y-0", "right-0", "z-30", "translate-x-full", "transition-transform")
      # data-attribute variant for the open state:
      expect(classes).to include("data-[open=true]:translate-x-0")
      # Desktop overrides:
      expect(classes).to include("md:sticky", "md:top-32", "md:inset-y-auto", "md:right-auto", "md:w-64", "md:translate-x-0", "md:transition-none")
    end

    it "renders a backdrop sibling targeted by party-drawer" do
      rendered = render_inline(described_class.new(scene: scene))
      backdrop = rendered.css("[data-party-drawer-target='backdrop']").first
      expect(backdrop).not_to be_nil
      expect(backdrop["class"]).to include("md:hidden", "fixed", "inset-0", "z-20", "data-[open=true]:block")
      expect(backdrop["data-action"]).to include("click->party-drawer#close")
    end
  end
```

- [ ] **Step 2: Run the spec and confirm it fails**

Run: `bundle exec rspec spec/components/play/roster/sidebar_component_spec.rb --format documentation`
Expected: 3 new examples fail. Existing examples still pass.

- [ ] **Step 3: Rewrite `app/components/play/roster/sidebar_component.html.erb`**

Replace the entire file with:

```erb
<div class="md:hidden fixed inset-0 bg-black/60 z-20 hidden data-[open=true]:block"
     data-party-drawer-target="backdrop"
     data-action="click->party-drawer#close"
     data-open="false"></div>

<aside class="roster
              fixed inset-y-0 right-0 w-[85%] max-w-sm z-30 bg-slate-900 border-l border-slate-800 px-4 py-4 overflow-y-auto
              transform transition-transform duration-200 translate-x-full data-[open=true]:translate-x-0
              md:sticky md:top-32 md:inset-y-auto md:right-auto md:w-64 md:max-w-none md:max-h-[calc(100vh-14rem)]
              md:bg-slate-900/40 md:flex-none md:self-start md:z-auto md:translate-x-0 md:transition-none"
       data-party-drawer-target="panel"
       data-open="false"
       tabindex="-1">
  <h2 class="text-xs uppercase tracking-widest text-slate-500 mb-3">Party</h2>

  <% if pcs.any? %>
    <section class="mb-4">
      <h3 class="text-[10px] uppercase tracking-widest text-slate-600 mb-2">PCs</h3>
      <% pcs.each do |pc| %>
        <div class="mb-2 rounded border border-slate-800 bg-slate-900/60 px-3 py-2">
          <div class="flex items-baseline justify-between gap-2">
            <div class="flex items-baseline gap-1 min-w-0">
              <strong class="text-sm text-slate-100 truncate"><%= pc.name %></strong>
              <% if pc.id == main_id %><span class="text-amber-400 text-xs">★</span><% end %>
            </div>
            <% if declared_ids.include?(pc.id) %>
              <span class="text-[10px] text-emerald-400 shrink-0">✓ declared</span>
            <% else %>
              <span class="text-[10px] text-slate-600 shrink-0">—</span>
            <% end %>
          </div>
          <div class="mt-0.5 text-xs text-slate-500"><%= pc.class_name %> <%= pc.level %></div>
        </div>
      <% end %>
    </section>
  <% end %>

  <% if companions.any? %>
    <section>
      <h3 class="text-[10px] uppercase tracking-widest text-slate-600 mb-2">Companions</h3>
      <% companions.each do |pc| %>
        <div class="mb-2 rounded border border-slate-800/60 bg-slate-900/30 px-3 py-2">
          <div class="flex items-baseline justify-between gap-2">
            <strong class="text-sm text-slate-200 truncate min-w-0"><%= pc.name %></strong>
            <% if declared_ids.include?(pc.id) %>
              <span class="text-[10px] text-emerald-400 shrink-0">✓ declared</span>
            <% else %>
              <span class="text-[10px] text-slate-500 shrink-0">DM-run</span>
            <% end %>
          </div>
          <div class="mt-0.5 text-xs text-slate-500"><%= pc.class_name %> <%= pc.level %></div>
        </div>
      <% end %>
    </section>
  <% end %>
</aside>
```

- [ ] **Step 4: Run the spec and confirm it passes**

Run: `bundle exec rspec spec/components/play/roster/sidebar_component_spec.rb --format documentation`
Expected: all examples PASS (including the original 4 and the 3 new ones).

- [ ] **Step 5: Commit**

```bash
git add spec/components/play/roster/sidebar_component_spec.rb app/components/play/roster/sidebar_component.html.erb
git commit -m "Sidebar component renders mobile drawer + backdrop (issue #29)"
```

---

## Task 4: PlayComponent — mobile header buttons, reflow, and safe-area dock

**Files:**
- Modify: `spec/components/play/scenes/play_component_spec.rb`
- Modify: `app/components/play/scenes/play_component.html.erb`

ViewComponent spec asserts the markup: mobile-only 👥 + ⋯ buttons, Reset demoted to desktop-only, `play-grid` reflow, mobile horizontal padding, safe-area inset on the sticky dock, and `data-controller="party-drawer"` on the outer wrapper. Buttons exist but no controllers are registered yet — clicks are no-ops until Task 5/6.

- [ ] **Step 1: Append failing component spec assertions**

Append to `spec/components/play/scenes/play_component_spec.rb` inside the `RSpec.describe Play::Scenes::PlayComponent` block:

```ruby
  describe "mobile header" do
    let(:scene) { create(:scene) }
    let!(:pc) { create(:player_character, campaign: scene.campaign, name: "Aragorn", role: "pc").tap { scene.campaign.update!(main_character: _1) } }

    it "scopes party-drawer on the outer wrapper" do
      rendered = render_inline(described_class.new(scene: scene))
      wrapper = rendered.css("[data-scene-id]").first
      expect(wrapper["data-controller"]).to include("party-drawer")
    end

    it "renders the party-drawer toggle as mobile-only" do
      rendered = render_inline(described_class.new(scene: scene))
      btn = rendered.css("header.play-header button[aria-label='Party roster']").first
      expect(btn).not_to be_nil
      expect(btn["class"]).to include("md:hidden")
      expect(btn["data-action"]).to include("party-drawer#toggle")
    end

    it "renders the overflow menu as mobile-only with Reset inside" do
      rendered = render_inline(described_class.new(scene: scene))
      menu = rendered.css("header.play-header [data-controller='overflow-menu']").first
      expect(menu).not_to be_nil
      expect(menu["class"]).to include("md:hidden")
      btn = menu.css("[data-overflow-menu-target='button']").first
      expect(btn).not_to be_nil
      panel = menu.css("[data-overflow-menu-target='panel']").first
      expect(panel).not_to be_nil
      expect(panel["data-open"]).to eq("false")
      expect(panel.text).to match(/Reset scene/)
    end

    it "demotes the inline Reset button to desktop-only" do
      rendered = render_inline(described_class.new(scene: scene)).to_html
      # button_to renders <form class="..."><button>label</button></form>;
      # form: { class: ... } sets the form's class.
      expect(rendered).to match(/<form[^>]*class="[^"]*hidden md:inline-flex[^"]*"[^>]*>\s*<button[^>]*>\s*Reset scene/m)
    end

    it "reflows the play-grid to mobile-first stacking" do
      rendered = render_inline(described_class.new(scene: scene))
      grid = rendered.css(".play-grid").first
      expect(grid).not_to be_nil
      expect(grid["class"]).to include("flex-col", "md:flex-row")
    end

    it "applies mobile horizontal padding to the main stream" do
      rendered = render_inline(described_class.new(scene: scene))
      main = rendered.css("main.play-stream").first
      expect(main["class"]).to include("px-4", "md:px-6")
    end

    it "applies safe-area inset padding to the sticky bottom dock" do
      rendered = render_inline(described_class.new(scene: scene))
      dock = rendered.css("div.sticky.bottom-0").first
      expect(dock).not_to be_nil
      expect(dock["class"]).to include("pb-[env(safe-area-inset-bottom)]")
    end
  end
```

- [ ] **Step 2: Run the spec and confirm it fails**

Run: `bundle exec rspec spec/components/play/scenes/play_component_spec.rb --format documentation`
Expected: 7 new examples fail.

- [ ] **Step 3: Rewrite `app/components/play/scenes/play_component.html.erb`**

Replace the entire file with:

```erb
<% content_for :head do %>
  <%# Don't let Turbo Drive restore a cached snapshot of the play page —
      after a Reset the snapshot would show stale events. %>
  <meta name="turbo-cache-control" content="no-cache">
<% end %>

<%= helpers.turbo_stream_from [scene, scene.campaign.user] %>

<div class="min-h-screen bg-slate-900 text-slate-100 flex flex-col"
     data-controller="party-drawer"
     data-scene-id="<%= scene.id %>"
     data-campaign-id="<%= scene.campaign_id %>">
  <%# Hidden sink that Play::SceneTransitionService appends an auto-navigate
      element into when the narrator emits a [[scene:<slug>]] transition.
      The appended child mounts its Stimulus controller on insertion and
      calls Turbo.visit on the target scene URL. %>
  <div id="<%= helpers.dom_id(scene, :auto_navigate_sink) %>" hidden></div>

  <header class="play-header sticky top-12 z-20 px-4 md:px-6 py-4 border-b border-slate-800 flex items-center gap-3 bg-slate-900/95 backdrop-blur">
    <div class="flex-1 min-w-0">
      <p class="text-xs uppercase tracking-widest text-slate-500 truncate"><%= campaign.name %></p>
      <h1 class="mt-1 text-2xl font-bold tracking-tight truncate"><%= scene.title %></h1>
    </div>

    <%# Desktop: inline Reset %>
    <%= button_to "Reset scene",
                  helpers.campaign_scene_reset_path(scene.campaign, scene),
                  method: :post,
                  form: { class: "hidden md:inline-flex", data: { turbo: false, turbo_confirm: "Clear events from this visit? Earlier visits to this scene are preserved." } },
                  class: "rounded border border-rose-800 px-3 py-1 text-sm text-rose-300 hover:bg-rose-900/40 hover:border-rose-600" %>

    <%# Mobile: party drawer toggle %>
    <button type="button"
            class="md:hidden inline-flex items-center justify-center w-9 h-9 rounded border border-slate-700 text-amber-400 hover:bg-slate-800"
            data-action="party-drawer#toggle"
            aria-label="Party roster">
      <%= render "play/icons/users" %>
    </button>

    <%# Mobile: scene actions overflow menu %>
    <div class="md:hidden relative" data-controller="overflow-menu">
      <button type="button"
              class="inline-flex items-center justify-center w-9 h-9 rounded border border-slate-700 text-slate-300 hover:bg-slate-800"
              data-action="overflow-menu#toggle"
              data-overflow-menu-target="button"
              aria-label="Scene actions">
        <%= render "play/icons/overflow" %>
      </button>
      <div class="absolute right-0 top-full mt-1 w-44 bg-slate-800 border border-slate-700 rounded shadow-lg hidden data-[open=true]:block"
           data-overflow-menu-target="panel"
           data-open="false">
        <%= button_to "Reset scene",
                      helpers.campaign_scene_reset_path(scene.campaign, scene),
                      method: :post,
                      form: { class: "block", data: { turbo: false, turbo_confirm: "Clear events from this visit? Earlier visits to this scene are preserved." } },
                      class: "block w-full text-left px-3 py-2 text-sm text-rose-300 hover:bg-rose-900/40" %>
      </div>
    </div>
  </header>

  <div class="play-grid flex flex-col md:flex-row flex-1 relative">
    <main class="play-stream flex-1 min-w-0 px-4 md:px-6 py-6 pb-40 space-y-4">
      <% if scene.summary.present? %>
        <p class="mb-6 text-slate-400 italic"><%= scene.summary %></p>
      <% end %>
      <%= render Play::Scenes::LogComponent.new(scene: scene) %>
    </main>

    <%= render Play::Roster::SidebarComponent.new(scene: scene) %>
  </div>

  <div class="sticky bottom-0 z-20 bg-slate-900/95 backdrop-blur pb-[env(safe-area-inset-bottom)]">
    <%= render Play::StateIndicatorComponent.new(scene: scene) %>
    <%= render Play::ComposerComponent.new(scene: scene) %>
  </div>
</div>
```

- [ ] **Step 4: Run the spec and confirm it passes**

Run: `bundle exec rspec spec/components/play/scenes/play_component_spec.rb --format documentation`
Expected: all examples PASS (the original `Phase 9.1 layout` block still passes; the 7 new ones pass).

- [ ] **Step 5: Re-run the sidebar component spec**

Run: `bundle exec rspec spec/components/play/roster/sidebar_component_spec.rb --format documentation`
Expected: all PASS (Task 3's assertions still hold).

- [ ] **Step 6: Commit**

```bash
git add spec/components/play/scenes/play_component_spec.rb app/components/play/scenes/play_component.html.erb
git commit -m "PlayComponent: mobile header buttons, reflow, safe-area dock (issue #29)"
```

---

## Task 5: party_drawer Stimulus controller + drawer system specs

**Files:**
- Create: `spec/system/mobile_play_layout_spec.rb`
- Create: `app/javascript/controllers/party_drawer_controller.js`
- Modify: `app/javascript/application.js`

System spec clicks the 👥 button (which landed in Task 4) to exercise the controller end-to-end.

- [ ] **Step 1: Write failing system spec**

Create `spec/system/mobile_play_layout_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe "Mobile play layout", type: :system, js: true do
  let(:user) { create(:user) }
  let!(:campaign) { create(:campaign, user: user, name: "Test Run") }
  let!(:scene) { create(:scene, campaign: campaign, title: "The Tavern", summary: "A noisy hall.") }
  let!(:main_pc) do
    create(:player_character, campaign: campaign, name: "Aldric", role: "pc").tap do |pc|
      campaign.update!(main_character: pc)
    end
  end
  let!(:companion) { create(:player_character, campaign: campaign, name: "Goro", role: "companion") }

  before do
    # Pre-seed a completed framing narration so ScenesController#play doesn't
    # fire NarrationJob (which would try to talk to Anthropic during the spec).
    create(:event, scene: scene, kind: "narration", turn_number: 0,
           payload: { "text" => "The bartender polishes a mug. What do you do?",
                      "status" => "complete", "trigger" => "framing" })
    Capybara.app_host = "http://lvh.me"
    sign_in user
  end

  describe "party drawer at 375x667" do
    it "is closed by default" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        expect(page).to have_selector("aside.roster[data-open='false']", visible: :all)
        expect(page).to have_selector("[data-party-drawer-target='backdrop'][data-open='false']", visible: :all)
      end
    end

    it "opens when 👥 is tapped and closes on Escape" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        find("button[aria-label='Party roster']").click
        expect(page).to have_selector("aside.roster[data-open='true']", wait: 2)
        expect(page).to have_selector("[data-party-drawer-target='backdrop'][data-open='true']")

        find("body").send_keys(:escape)
        expect(page).to have_selector("aside.roster[data-open='false']", wait: 2)
      end
    end

    it "closes when the backdrop is clicked" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        find("button[aria-label='Party roster']").click
        expect(page).to have_selector("aside.roster[data-open='true']", wait: 2)

        find("[data-party-drawer-target='backdrop']").click
        expect(page).to have_selector("aside.roster[data-open='false']", wait: 2)
      end
    end
  end
end
```

- [ ] **Step 2: Run the spec and confirm it fails**

Run: `bundle exec rspec spec/system/mobile_play_layout_spec.rb --format documentation`
Expected: 3 examples fail. The "closed by default" example may pass (markup default) but the two interaction tests will fail because no `party-drawer` controller is registered — clicking the button does nothing.

- [ ] **Step 3: Create the Stimulus controller**

Create `app/javascript/controllers/party_drawer_controller.js`:

```javascript
import { Controller } from "@hotwired/stimulus"

// Connects to data-controller="party-drawer"
//
// Targets:
//   - panel    : the <aside> that slides in
//   - backdrop : the dimmed overlay behind the panel
//
// State is carried by data-open="true|false" on both targets. CSS keys off
// data-open via Tailwind's data-[open=true]: variants — no class-list mutation.
//
// Closes on Escape, on backdrop click (wired in the markup via data-action),
// and on Turbo navigation (controller disconnect resets state on the next mount).
export default class extends Controller {
  static targets = ["panel", "backdrop"]

  connect() {
    this.setOpen(false)
    this._onKeydown = this.handleKeydown.bind(this)
    document.addEventListener("keydown", this._onKeydown)
  }

  disconnect() {
    document.removeEventListener("keydown", this._onKeydown)
  }

  toggle() {
    this.setOpen(!this.isOpen())
  }

  open() {
    this.setOpen(true)
    if (this.hasPanelTarget) this.panelTarget.focus()
  }

  close() {
    this.setOpen(false)
  }

  handleKeydown(event) {
    if (event.key === "Escape" && this.isOpen()) {
      event.preventDefault()
      this.close()
    }
  }

  isOpen() {
    return this.hasPanelTarget && this.panelTarget.dataset.open === "true"
  }

  setOpen(value) {
    const v = value ? "true" : "false"
    if (this.hasPanelTarget) this.panelTarget.dataset.open = v
    if (this.hasBackdropTarget) this.backdropTarget.dataset.open = v
  }
}
```

- [ ] **Step 4: Register the controller in `app/javascript/application.js`**

Open `app/javascript/application.js`. Add an import line with the other controller imports:

```javascript
import PartyDrawerController from "./controllers/party_drawer_controller"
```

Add a registration line with the other `application.register(...)` calls:

```javascript
application.register("party-drawer", PartyDrawerController)
```

The file (after Tasks 6+7 land theirs too) ends up with all three new imports and registrations. For now just `party-drawer`.

- [ ] **Step 5: Run the spec and confirm it passes**

Run: `bundle exec rspec spec/system/mobile_play_layout_spec.rb --format documentation`
Expected: all 3 PASS.

- [ ] **Step 6: Commit**

```bash
git add spec/system/mobile_play_layout_spec.rb app/javascript/controllers/party_drawer_controller.js app/javascript/application.js
git commit -m "Add party_drawer Stimulus controller + drawer system specs (issue #29)"
```

---

## Task 6: overflow_menu Stimulus controller + system spec

**Files:**
- Modify: `spec/system/mobile_play_layout_spec.rb`
- Create: `app/javascript/controllers/overflow_menu_controller.js`
- Modify: `app/javascript/application.js`

- [ ] **Step 1: Append failing system spec examples**

Inside `spec/system/mobile_play_layout_spec.rb`, before the closing `end` of the `describe "Mobile play layout"` block, add:

```ruby
  describe "overflow menu at 375x667" do
    it "is closed by default" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        expect(page).to have_selector("[data-overflow-menu-target='panel'][data-open='false']", visible: :all)
      end
    end

    it "opens on click and closes on Escape" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        find("button[aria-label='Scene actions']").click
        expect(page).to have_selector("[data-overflow-menu-target='panel'][data-open='true']", wait: 2)

        find("body").send_keys(:escape)
        expect(page).to have_selector("[data-overflow-menu-target='panel'][data-open='false']", wait: 2)
      end
    end

    it "closes when clicking outside the menu" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        find("button[aria-label='Scene actions']").click
        expect(page).to have_selector("[data-overflow-menu-target='panel'][data-open='true']")

        find("main.play-stream").click
        expect(page).to have_selector("[data-overflow-menu-target='panel'][data-open='false']", wait: 2)
      end
    end

    it "shows the Reset scene menu item" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        find("button[aria-label='Scene actions']").click
        within("[data-overflow-menu-target='panel']") do
          expect(page).to have_button("Reset scene")
        end
      end
    end
  end
```

- [ ] **Step 2: Run the spec and confirm the new examples fail**

Run: `bundle exec rspec spec/system/mobile_play_layout_spec.rb --format documentation`
Expected: 4 new examples fail because no `overflow-menu` controller is registered.

- [ ] **Step 3: Create the controller**

Create `app/javascript/controllers/overflow_menu_controller.js`:

```javascript
import { Controller } from "@hotwired/stimulus"

// Connects to data-controller="overflow-menu"
//
// Targets:
//   - button : the trigger (used to scope outside-click detection)
//   - panel  : the dropdown panel; carries data-open="true|false"
//
// Behaviors:
//   - toggle()  — flip open state; stopPropagation so the document-click
//                 listener doesn't immediately re-close after opening.
//   - close()   — set closed
//   - outside-click closes (anywhere outside the controller root)
//   - Escape closes
export default class extends Controller {
  static targets = ["button", "panel"]

  connect() {
    this.setOpen(false)
    this._onDocClick = this.handleDocClick.bind(this)
    this._onKeydown = this.handleKeydown.bind(this)
    document.addEventListener("click", this._onDocClick)
    document.addEventListener("keydown", this._onKeydown)
  }

  disconnect() {
    document.removeEventListener("click", this._onDocClick)
    document.removeEventListener("keydown", this._onKeydown)
  }

  toggle(event) {
    if (event) event.stopPropagation()
    this.setOpen(!this.isOpen())
  }

  close() {
    this.setOpen(false)
  }

  handleDocClick(event) {
    if (!this.isOpen()) return
    if (this.element.contains(event.target)) return
    this.close()
  }

  handleKeydown(event) {
    if (event.key === "Escape" && this.isOpen()) {
      event.preventDefault()
      this.close()
    }
  }

  isOpen() {
    return this.hasPanelTarget && this.panelTarget.dataset.open === "true"
  }

  setOpen(value) {
    if (!this.hasPanelTarget) return
    this.panelTarget.dataset.open = value ? "true" : "false"
  }
}
```

- [ ] **Step 4: Register the controller in `app/javascript/application.js`**

Add an import:

```javascript
import OverflowMenuController from "./controllers/overflow_menu_controller"
```

Add a registration:

```javascript
application.register("overflow-menu", OverflowMenuController)
```

- [ ] **Step 5: Run the spec and confirm it passes**

Run: `bundle exec rspec spec/system/mobile_play_layout_spec.rb --format documentation`
Expected: all examples PASS (including the existing 3 from Task 5).

- [ ] **Step 6: Commit**

```bash
git add spec/system/mobile_play_layout_spec.rb app/javascript/controllers/overflow_menu_controller.js app/javascript/application.js
git commit -m "Add overflow_menu Stimulus controller + system specs (issue #29)"
```

---

## Task 7: app_nav Stimulus controller + collapsed navbar layout

**Files:**
- Modify: `spec/system/mobile_play_layout_spec.rb`
- Modify: `app/views/layouts/application.html.erb`
- Create: `app/javascript/controllers/app_nav_controller.js`
- Modify: `app/javascript/application.js`

- [ ] **Step 1: Append failing system spec examples**

Inside `spec/system/mobile_play_layout_spec.rb`, before the closing `end` of the outer `describe`, add:

```ruby
  describe "app nav at 375x667" do
    it "hides Admin and Sign out links by default and shows a ☰ toggle" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        expect(page).to have_selector("nav button[aria-label='Menu']")
        expect(page).to have_selector("nav [data-app-nav-target='panel'][data-open='false']", visible: :all)
      end
    end

    it "opens and closes when the ☰ button is clicked" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        find("nav button[aria-label='Menu']").click
        expect(page).to have_selector("nav [data-app-nav-target='panel'][data-open='true']", wait: 2)

        find("nav button[aria-label='Menu']").click
        expect(page).to have_selector("nav [data-app-nav-target='panel'][data-open='false']", wait: 2)
      end
    end

    it "closes on Escape" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        find("nav button[aria-label='Menu']").click
        expect(page).to have_selector("nav [data-app-nav-target='panel'][data-open='true']")

        find("body").send_keys(:escape)
        expect(page).to have_selector("nav [data-app-nav-target='panel'][data-open='false']", wait: 2)
      end
    end
  end
```

- [ ] **Step 2: Run the spec and confirm the new examples fail**

Run: `bundle exec rspec spec/system/mobile_play_layout_spec.rb --format documentation`
Expected: 3 new examples fail (no ☰ button in the markup yet).

- [ ] **Step 3: Rewrite the nav block in `app/views/layouts/application.html.erb`**

Locate the existing `<% if user_signed_in? %> ... <nav> ... </nav> <% end %>` block (currently spans lines 27–41) and replace it with:

```erb
<% if user_signed_in? %>
  <nav class="sticky top-0 z-30 bg-slate-900/95 backdrop-blur border-b border-slate-800" data-controller="app-nav">
    <div class="max-w-5xl mx-auto px-4 py-3 flex items-center justify-between">
      <%= link_to "Gygaxagain", campaigns_path, class: "font-semibold text-slate-100 hover:text-white" %>

      <%# Desktop: inline links %>
      <div class="hidden md:flex items-center gap-6">
        <%= link_to "Admin",
                    admin_campaigns_url(subdomain: "admin"),
                    class: "text-xs uppercase tracking-widest text-slate-300 hover:text-slate-100" %>
        <%= button_to "Sign out",
                      destroy_user_session_url(subdomain: ""),
                      method: :delete,
                      class: "text-xs uppercase tracking-widest text-slate-400 hover:text-slate-200" %>
      </div>

      <%# Mobile: ☰ toggle %>
      <button type="button"
              class="md:hidden inline-flex items-center justify-center w-9 h-9 rounded border border-slate-700 text-slate-300 hover:bg-slate-800"
              data-action="app-nav#toggle"
              aria-label="Menu">
        <%= render "play/icons/menu" %>
      </button>
    </div>

    <%# Mobile: collapsed panel %>
    <div class="md:hidden border-t border-slate-800 bg-slate-900/95 hidden data-[open=true]:block"
         data-app-nav-target="panel"
         data-open="false">
      <div class="max-w-5xl mx-auto px-4 py-2 flex flex-col gap-1">
        <%= link_to "Admin",
                    admin_campaigns_url(subdomain: "admin"),
                    class: "block px-2 py-2 text-xs uppercase tracking-widest text-slate-300 hover:text-slate-100" %>
        <%= button_to "Sign out",
                      destroy_user_session_url(subdomain: ""),
                      method: :delete,
                      class: "block w-full text-left px-2 py-2 text-xs uppercase tracking-widest text-slate-400 hover:text-slate-200" %>
      </div>
    </div>
  </nav>
<% end %>
```

- [ ] **Step 4: Create the controller**

Create `app/javascript/controllers/app_nav_controller.js`:

```javascript
import { Controller } from "@hotwired/stimulus"

// Connects to data-controller="app-nav"
//
// Targets:
//   - panel : the collapsed mobile panel that holds Admin + Sign out
//
// Toggles data-open on the panel. Closes on Escape.
export default class extends Controller {
  static targets = ["panel"]

  connect() {
    this.setOpen(false)
    this._onKeydown = this.handleKeydown.bind(this)
    document.addEventListener("keydown", this._onKeydown)
  }

  disconnect() {
    document.removeEventListener("keydown", this._onKeydown)
  }

  toggle() {
    this.setOpen(!this.isOpen())
  }

  close() {
    this.setOpen(false)
  }

  handleKeydown(event) {
    if (event.key === "Escape" && this.isOpen()) {
      event.preventDefault()
      this.close()
    }
  }

  isOpen() {
    return this.hasPanelTarget && this.panelTarget.dataset.open === "true"
  }

  setOpen(value) {
    if (!this.hasPanelTarget) return
    this.panelTarget.dataset.open = value ? "true" : "false"
  }
}
```

- [ ] **Step 5: Register the controller in `app/javascript/application.js`**

Add an import:

```javascript
import AppNavController from "./controllers/app_nav_controller"
```

Add a registration:

```javascript
application.register("app-nav", AppNavController)
```

- [ ] **Step 6: Run the spec and confirm it passes**

Run: `bundle exec rspec spec/system/mobile_play_layout_spec.rb --format documentation`
Expected: all PASS.

- [ ] **Step 7: Commit**

```bash
git add spec/system/mobile_play_layout_spec.rb app/views/layouts/application.html.erb app/javascript/controllers/app_nav_controller.js app/javascript/application.js
git commit -m "Add app_nav Stimulus controller + mobile navbar collapse (issue #29)"
```

---

## Task 8: Composer hint visibility + mobile padding

**Files:**
- Modify: `spec/components/play/composer_component_spec.rb`
- Modify: `app/components/play/composer_component.html.erb`

- [ ] **Step 1: Append failing component spec**

Inside `spec/components/play/composer_component_spec.rb`'s `RSpec.describe Play::ComposerComponent` block:

```ruby
  describe "mobile polish" do
    let(:scene) { create(:scene) }
    let!(:pc)   { create(:player_character, campaign: scene.campaign, name: "Aragorn", role: "pc").tap { scene.campaign.update!(main_character: _1) } }

    it "hides the Enter-to-send hint below md:" do
      rendered = render_inline(described_class.new(scene: scene))
      hint = rendered.css("p.text-slate-600").detect { |p| p.text.match?(/Enter to send/) }
      expect(hint).not_to be_nil
      expect(hint["class"]).to include("hidden", "md:block")
    end

    it "uses mobile-first horizontal padding on the composer wrapper" do
      rendered = render_inline(described_class.new(scene: scene))
      wrapper = rendered.css("div.composer").first
      expect(wrapper["class"]).to include("px-4", "md:px-6")
    end
  end
```

- [ ] **Step 2: Run the spec and confirm it fails**

Run: `bundle exec rspec spec/components/play/composer_component_spec.rb --format documentation`
Expected: 2 new examples fail.

- [ ] **Step 3: Update `app/components/play/composer_component.html.erb`**

Replace the entire file with:

```erb
<div id="scene_<%= scene.id %>_composer"
     class="composer flex-none border-t border-slate-800 bg-slate-900 px-4 md:px-6 py-3"
     data-controller="chat-composer">
  <%= form_with url: submit_path, method: :post, local: false,
                data: { chat_composer_target: "form" },
                class: "flex gap-2 items-end" do |f| %>
    <%= f.text_area :text,
                    placeholder: placeholder,
                    disabled: disabled?,
                    rows: 2,
                    data: { chat_composer_target: "input",
                            action: "keydown->chat-composer#handleKeydown input->chat-composer#handleInput" },
                    class: "flex-1 min-w-0 resize-none rounded border border-slate-700 bg-slate-950 px-3 py-2 text-sm text-slate-100 placeholder:text-slate-500 focus:border-amber-500 focus:outline-none disabled:opacity-50 disabled:cursor-not-allowed" %>
    <%= f.submit "Send",
                 disabled: disabled?,
                 class: "rounded bg-amber-600 px-4 py-2 text-sm font-medium text-slate-50 hover:bg-amber-500 disabled:opacity-50 disabled:cursor-not-allowed disabled:bg-slate-700" %>
  <% end %>
  <p class="hidden md:block mt-1 text-xs text-slate-600">Enter to send · Shift+Enter for newline</p>
</div>
```

- [ ] **Step 4: Run the spec and confirm it passes**

Run: `bundle exec rspec spec/components/play/composer_component_spec.rb --format documentation`
Expected: all PASS.

- [ ] **Step 5: Commit**

```bash
git add spec/components/play/composer_component_spec.rb app/components/play/composer_component.html.erb
git commit -m "ComposerComponent: hide Enter-to-send hint on mobile + px-4 (issue #29)"
```

---

## Task 9: Mobile stream-width sanity + desktop regression

**Files:**
- Modify: `spec/system/mobile_play_layout_spec.rb` (add stream-width sanity)
- Create: `spec/system/desktop_play_layout_regression_spec.rb`

- [ ] **Step 1: Add the stream-width sanity check to the mobile spec**

Inside `spec/system/mobile_play_layout_spec.rb`, append before the outer `end`:

```ruby
  describe "stream width at 375x667" do
    it "leaves the narration column at least 340px wide" do
      with_mobile_viewport do
        visit play_campaign_scene_path(campaign, scene)
        width = page.evaluate_script("document.querySelector('main.play-stream').clientWidth")
        expect(width).to be >= 340
      end
    end
  end
```

- [ ] **Step 2: Run the spec and confirm it passes**

Run: `bundle exec rspec spec/system/mobile_play_layout_spec.rb --format documentation`
Expected: all PASS, including the new sanity check (no implementation needed — Tasks 3 + 4 already made this true).

- [ ] **Step 3: Create the desktop regression spec**

Create `spec/system/desktop_play_layout_regression_spec.rb`:

```ruby
require "rails_helper"

RSpec.describe "Desktop play layout regression", type: :system, js: true do
  let(:user) { create(:user) }
  let!(:campaign) { create(:campaign, user: user, name: "Test Run") }
  let!(:scene) { create(:scene, campaign: campaign, title: "The Tavern", summary: "A noisy hall.") }
  let!(:main_pc) do
    create(:player_character, campaign: campaign, name: "Aldric", role: "pc").tap do |pc|
      campaign.update!(main_character: pc)
    end
  end

  before do
    create(:event, scene: scene, kind: "narration", turn_number: 0,
           payload: { "text" => "The bartender polishes a mug. What do you do?",
                      "status" => "complete", "trigger" => "framing" })
    Capybara.app_host = "http://lvh.me"
    sign_in user
  end

  it "renders the two-column layout with inline Reset and no mobile-only buttons" do
    # Default selenium chrome window is 1400x1000 per spec/support/capybara.rb — desktop.
    visit play_campaign_scene_path(campaign, scene)

    # Roster sidebar visible inline (md:sticky overrides the mobile fixed).
    expect(page).to have_selector("aside.roster")
    aside_position = page.evaluate_script("getComputedStyle(document.querySelector('aside.roster')).position")
    expect(aside_position).to eq("sticky")

    # Inline Reset button visible.
    expect(page).to have_button("Reset scene")

    # Mobile-only affordances not visible.
    expect(page).to have_no_css("button[aria-label='Party roster']", visible: true)
    expect(page).to have_no_css("button[aria-label='Scene actions']", visible: true)
    expect(page).to have_no_css("nav button[aria-label='Menu']", visible: true)

    # Desktop nav inline links visible.
    expect(page).to have_link("Admin")
  end
end
```

- [ ] **Step 4: Run the regression spec and confirm it passes**

Run: `bundle exec rspec spec/system/desktop_play_layout_regression_spec.rb --format documentation`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add spec/system/mobile_play_layout_spec.rb spec/system/desktop_play_layout_regression_spec.rb
git commit -m "Add stream-width sanity + desktop layout regression specs (issue #29)"
```

---

## Task 10: Full suite + lint + manual checklist

- [ ] **Step 1: Run rubocop**

Run: `bin/rubocop`
Expected: no offenses.

- [ ] **Step 2: Run erb_lint**

Run: `bundle exec erb_lint --lint-all`
Expected: no offenses. If the new ERB introduces any (most likely whitespace), apply auto-fixes with `bundle exec erb_lint --lint-all -a` and re-run.

- [ ] **Step 3: Run the full RSpec suite**

Run: `bundle exec rspec`
Expected: full green, including new examples plus all previously passing specs (the Phase 9 streaming and turn-discipline specs in particular). If any pre-existing system spec breaks because the new `data-controller="party-drawer"` wrapper changes the DOM (e.g., the dice-chip controller's `closest("[data-scene-id]")` lookup), inspect the failure — `data-scene-id` is still on the same wrapper, so this should be a no-op.

- [ ] **Step 4: Boot the dev server and eyeball the desktop layout**

Run: `bin/dev` (in another terminal). Open `http://gygaxagain.com:3000/`, sign in, navigate to a scene's play URL. Verify visually that the two-column layout looks identical to `main`. Stop the server when done.

- [ ] **Step 5: Eyeball the mobile layout in DevTools**

In the same dev server, open Chrome DevTools, toggle device mode to iPhone SE (375×667). Reload the scene's play URL. Verify:
- Single-column layout (no sidebar visible).
- 👥 button opens the drawer; backdrop dims; clicking backdrop closes; Escape closes.
- ⋯ menu opens; "Reset scene" is inside; clicking outside closes.
- Navbar ☰ collapses Admin/Sign out.
- "Enter to send" hint is not visible.

Take screenshots or notes; nothing automated here.

- [ ] **Step 6: Manual verification on real iPhone Safari (deferred)**

The plan does not block on this — it's an acceptance step listed in the spec. After the PR is merged and deployed to staging or production, load `/play/:scene_id` on a real iPhone in Safari portrait and verify:

- Composer Send button is not occluded by the home indicator.
- Soft keyboard does not push the dock off-screen permanently.
- Drawer slides from the right; backdrop dims correctly.
- Nav ☰ collapses + reopens.
- ⋯ menu Reset triggers the confirm dialog and resets the scene.

If anything fails, file a follow-up sub-issue under [#11](https://github.com/barriault/gygaxagain/issues/11) referencing this PR.

- [ ] **Step 7: Commit lint auto-fixes if any**

If Step 2's auto-fix touched any file, stage + commit:

```bash
git add -p   # review
git commit -m "Apply erb_lint auto-fixes (issue #29)"
```

Otherwise nothing to commit here.

---

## Self-review notes

- **Spec coverage:** each section of the design spec maps to a task. Section 1 (reflow) → Task 4. Section 2 (drawer) → Tasks 3 + 5. Section 3 (mobile header / overflow) → Tasks 4 + 6. Section 4 (navbar) → Task 7. Section 5 (composer/safe-area) → Tasks 4 (safe-area on play_component dock + px-4 main) + 8 (composer hint/padding). Testing strategy → Tasks 3, 4, 8 (component specs) + 5, 6, 7, 9 (system specs + regression). Manual iPhone verification → Task 10 Step 6.
- **Type/name consistency:** controllers `party-drawer`, `overflow-menu`, `app-nav`; targets `panel`, `backdrop`, `button`; `data-open` attribute used consistently across all three controllers and matching `data-[open=true]:` Tailwind variants in markup; icon partial paths `play/icons/users`, `play/icons/overflow`, `play/icons/menu` consistent between the partials in Task 1 and their `render` calls in Tasks 4 + 7.
- **Registration completeness:** every new Stimulus controller (Tasks 5, 6, 7) includes a `app/javascript/application.js` import + `application.register(...)` step. Without these, controllers don't mount and system specs would silently no-op.
- **No placeholders:** every code step shows the exact code; every command is concrete; every expected result is named.
