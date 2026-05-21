# Issue #29 — Mobile play layout

Spec for resolving [#29](https://github.com/barriault/gygaxagain/issues/29).

## Problem

The `/play/:scene_id` view uses a desktop-only two-column layout — flex row with a 256px fixed-width party roster aside next to the narration stream. On a ~375px iPhone Safari portrait viewport ([play_component.html.erb:29](app/components/play/scenes/play_component.html.erb:29), [sidebar_component.html.erb:1](app/components/play/roster/sidebar_component.html.erb:1)) the roster plus `px-6` padding leaves roughly 80–100px for the narration column, making chat unreadable and the composer cramped. The bottom-sticky composer also has no `env(safe-area-inset-bottom)` handling, so the Send button overlaps the iOS home indicator.

Zero responsive utilities (`sm:`, `md:`, `lg:`) exist anywhere in `app/` — the app was built desktop-only. No correctness issue; UX polish. Sub-issue of [#11](https://github.com/barriault/gygaxagain/issues/11).

## Goal

Make the play surface usable on iPhone Safari portrait by reflowing to a single-column layout below `md:` (768px), surfacing the party roster as a slide-over drawer, collapsing scene actions behind an overflow menu, collapsing the app navbar links, and fixing iOS Safari paper cuts on the composer dock.

Desktop layout (≥ md:) is unchanged.

## Non-goals

- Touch-gesture swipe-to-dismiss on the drawer (backdrop tap and Escape suffice).
- Visual-regression infrastructure.
- Adding a PWA install flow or improving the existing `apple-mobile-web-app-capable` setup.
- Adding `PlayerCharacter`/character-sheet content to the drawer — only the existing roster summary moves in. Character sheets land with [#24](https://github.com/barriault/gygaxagain/issues/24) using the same drawer surface.
- An icon library dependency. The two new icons (party, overflow) are inline SVG.
- A reusable "menu" abstraction. Each of the three new Stimulus controllers stays small and single-purpose.

## Design

Mobile-first reflow with `md:` (≥768px) as the desktop breakpoint. Five additive changes; no behavior changes on desktop.

### 1. Single-column reflow below md:

`app/components/play/scenes/play_component.html.erb` — the `play-grid` becomes `flex-col md:flex-row`. The main stream takes full width on mobile; the roster aside changes positioning rather than being conditionally rendered.

```erb
<div class="play-grid flex flex-col md:flex-row flex-1 relative">
  <main class="play-stream flex-1 min-w-0 px-4 md:px-6 py-6 pb-40 space-y-4">…</main>
  <%= render Play::Roster::SidebarComponent.new(scene: scene) %>
</div>
```

### 2. Party drawer

`app/components/play/roster/sidebar_component.html.erb` keeps its current content but gains positioning that branches on `md:`. The same DOM node is the desktop sidebar above `md:` and the mobile slide-over below it.

```erb
<aside class="roster
              fixed inset-y-0 right-0 w-[85%] max-w-sm z-30 bg-slate-900 border-l border-slate-800 px-4 py-4 overflow-y-auto
              transform transition-transform duration-200 translate-x-full data-[open=true]:translate-x-0
              md:sticky md:top-32 md:inset-y-auto md:right-auto md:w-64 md:max-w-none md:max-h-[calc(100vh-14rem)]
              md:bg-slate-900/40 md:flex-none md:self-start md:z-auto md:translate-x-0 md:transition-none"
       data-party-drawer-target="panel"
       data-open="false">
  …
</aside>
```

Cascade: mobile classes apply unconditionally (`fixed inset-y-0 right-0 …`). The drawer sits off-screen to the right via `translate-x-full`. When `data-open="true"` the variant `data-[open=true]:translate-x-0` slides it in. Above `md:`, the `md:` overrides flip it back to the desktop sticky sidebar — `md:sticky` overrides `fixed`, `md:inset-y-auto md:right-auto` reset the absolute positioning, `md:translate-x-0 md:transition-none` neutralize the slide. The drawer becomes a normal flex child again.

A sibling backdrop:

```erb
<div class="md:hidden fixed inset-0 bg-black/60 z-20 hidden data-[open=true]:block"
     data-party-drawer-target="backdrop"
     data-action="click->party-drawer#close"></div>
```

The `data-controller="party-drawer"` scope lifts to the outer page wrapper `<div class="min-h-screen bg-slate-900 …">` so the header-mounted 👥 toggle button and the aside panel/backdrop targets share one controller root.

**New Stimulus controller `app/javascript/controllers/party_drawer_controller.js`** (~25 lines):

- `targets = ["panel", "backdrop"]`
- `open()`, `close()`, `toggle()` — set `data-open` to `"true"`/`"false"` on both targets
- `connect()` initializes `data-open="false"` (resets across Turbo navigations)
- `escapeListener` bound on document while open; removed on close
- `open()` calls `panel.focus()` for keyboard reachability; no focus-trap library

CSS keys off `data-open="true"` via Tailwind's `data-[open=true]:` arbitrary-value modifier — no class-list juggling.

### 3. Mobile header + overflow menu

`play_component.html.erb` header gains two mobile-only buttons next to the title and demotes the existing Reset button to desktop-only.

```erb
<header class="play-header sticky top-12 z-20 px-4 md:px-6 py-4 border-b border-slate-800 flex items-center gap-3 bg-slate-900/95 backdrop-blur">
  <div class="flex-1 min-w-0">
    <p class="text-xs uppercase tracking-widest text-slate-500 truncate"><%= campaign.name %></p>
    <h1 class="mt-1 text-2xl font-bold tracking-tight truncate"><%= scene.title %></h1>
  </div>

  <%# Desktop: inline Reset %>
  <%= button_to "Reset scene", helpers.campaign_scene_reset_path(scene.campaign, scene),
                method: :post,
                form: { data: { turbo: false, turbo_confirm: "Clear events from this visit? …" } },
                class: "hidden md:inline-flex rounded border border-rose-800 px-3 py-1 text-sm text-rose-300 hover:bg-rose-900/40 hover:border-rose-600" %>

  <%# Mobile: party drawer toggle %>
  <button type="button"
          class="md:hidden inline-flex items-center justify-center w-9 h-9 rounded border border-slate-700 text-amber-400 hover:bg-slate-800"
          data-action="party-drawer#toggle"
          aria-label="Party roster">
    <%= render "play/icons/users" %>
  </button>

  <%# Mobile: overflow menu %>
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
      <%= button_to "Reset scene", helpers.campaign_scene_reset_path(scene.campaign, scene),
                    method: :post,
                    form: { data: { turbo: false, turbo_confirm: "Clear events from this visit? …" }, class: "block" },
                    class: "block w-full text-left px-3 py-2 text-sm text-rose-300 hover:bg-rose-900/40" %>
    </div>
  </div>
</header>
```

**New Stimulus controller `app/javascript/controllers/overflow_menu_controller.js`** (~25 lines):

- `targets = ["button", "panel"]`
- `toggle()`, `close()` — set `data-open`
- `connect()` registers document-level click listener (close on outside-click) and Escape listener
- `disconnect()` removes both

**Icons** — two inline-SVG partials at `app/views/play/icons/_users.html.erb` and `_overflow.html.erb`. Hand-rolled 5-element SVGs (~10 lines each). No emoji or Unicode glyphs (U+22EF ellipsis and 👥 render inconsistently across iOS/Android).

### 4. Navbar collapse

`app/views/layouts/application.html.erb` — the signed-in nav row of `Admin` + `Sign out` becomes a mobile-collapsible disclosure. The brand link stays visible.

```erb
<nav class="sticky top-0 z-30 bg-slate-900/95 backdrop-blur border-b border-slate-800" data-controller="app-nav">
  <div class="max-w-5xl mx-auto px-4 py-3 flex items-center justify-between">
    <%= link_to "Gygaxagain", campaigns_path, class: "font-semibold text-slate-100 hover:text-white" %>

    <%# Desktop: inline links %>
    <div class="hidden md:flex items-center gap-6">
      <%= link_to "Admin", admin_campaigns_url(subdomain: "admin"), class: "…" %>
      <%= button_to "Sign out", destroy_user_session_url(subdomain: ""), method: :delete, class: "…" %>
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
    <div class="max-w-5xl mx-auto px-4 py-2 flex flex-col gap-2">
      <%= link_to "Admin", admin_campaigns_url(subdomain: "admin"), class: "…" %>
      <%= button_to "Sign out", destroy_user_session_url(subdomain: ""), method: :delete, class: "…" %>
    </div>
  </div>
</nav>
```

**New Stimulus controller `app/javascript/controllers/app_nav_controller.js`** (~15 lines):

- `targets = ["panel"]`
- `toggle()`, `close()` — set `data-open`
- `connect()` registers Escape listener
- Closes on Turbo `:click` to a link inside the panel (no manual wiring needed — link navigation tears down the controller)

A third icon partial `app/views/play/icons/_menu.html.erb` for ☰. Three icons total: users, overflow, menu.

### 5. iOS Safari paper cuts

**Safe-area inset on the dock.** `play_component.html.erb:40` — `<div class="sticky bottom-0 z-20 bg-slate-900/95 backdrop-blur pb-[env(safe-area-inset-bottom)]">`. Adds 0px on Android/older iPhones; ~34px on notched iPhones.

**Hint hidden on mobile.** `composer_component.html.erb:18` — `<p class="hidden md:block mt-1 text-xs text-slate-600">Enter to send · Shift+Enter for newline</p>`. Soft keyboards have no Shift; the chat-composer Stimulus controller's Enter-to-send still works because the soft Return key dispatches `keydown Enter`. Shift+Enter newline is unreachable on touch — accepted compromise matching standard mobile chat behavior.

**Horizontal padding compression.** `px-6` → `px-4 md:px-6` on `play-header`, `play-stream` main, `composer`, and the roster aside.

**No change to `pb-40`** on `main`. With the hint gone the dock is ~20px shorter, and the state indicator only appears during active turns. 160px clears the dock + home-indicator inset comfortably.

**No change to** `chat_composer_controller.js`, the textarea `rows=2` default, the autosize behavior, or the Send button label.

## Testing

### Component specs

- `Play::Scenes::PlayComponent` — verify mobile-only 👥 and ⋯ buttons render with `md:hidden`, desktop `button_to "Reset scene"` carries `hidden md:inline-flex`, and the page wrapper has `data-controller="party-drawer"`.
- `Play::Roster::SidebarComponent` — verify drawer attributes (`data-party-drawer-target="panel"`, `data-open="false"`), the conditional class set, and the backdrop sibling.
- `ComposerComponent` — verify the hint is `hidden md:block`.

### System specs at mobile viewport

Add a small helper in `spec/support/mobile_viewport.rb`:

```ruby
def with_mobile_viewport(width: 375, height: 667)
  page.driver.resize_window_to(page.driver.window_handles.first, width, height)
  yield
ensure
  page.driver.resize_window_to(page.driver.window_handles.first, 1280, 800)
end
```

Specs to add (under `spec/system/play/`):

- **Drawer** — hidden by default → 👥 opens it (panel has `data-open="true"`, backdrop visible) → backdrop click closes → Escape closes.
- **Overflow menu** — hidden by default → ⋯ opens it → outside-click closes → Escape closes → Reset menu item triggers `turbo_confirm`.
- **App-nav** — Admin/Sign out hidden by default → ☰ opens panel → second tap closes.
- **Stream width sanity** — at 375×667, `main.play-stream` `clientWidth` ≥ 340 (no roster crowding).

### Desktop regression check

One system spec at 1280×800 — two-column layout still renders (aside visible inline, no 👥/⋯/☰ buttons visible, Reset inline).

### Manual verification on real iPhone Safari

Listed as a non-automated acceptance step in the plan, per the issue's explicit call-out:

- Load `/play/:scene_id` on production from an iPhone.
- Open + close drawer; verify backdrop dim, panel slides from right.
- Verify composer Send button sits above the home indicator.
- Verify on-screen keyboard doesn't push the dock off-screen.
- Verify nav ☰ collapse and reopens.
- Verify ⋯ menu Reset flow completes the confirm dialog and resets the scene.

## Acceptance criteria

- At a 375×667 viewport, the narration stream has full viewport width minus `px-4` padding (≈343px usable).
- Below `md:`, the roster aside is offscreen until the 👥 button opens it.
- Below `md:`, "Reset scene" is reachable via the ⋯ menu, with the same `turbo_confirm` dialog.
- Below `md:`, the app nav `Admin` + `Sign out` links are reachable via the ☰ panel.
- At and above `md:` (768px+), the play surface renders identically to before (two-column, inline Reset, inline nav links).
- iOS Safari (any iPhone with home indicator): the composer Send button is not occluded by the home indicator.
- All existing system specs still pass.
- New mobile-viewport system specs pass.

## Files changed

**Modified:**
- `app/components/play/scenes/play_component.html.erb`
- `app/components/play/roster/sidebar_component.html.erb`
- `app/components/play/composer_component.html.erb`
- `app/views/layouts/application.html.erb`

**Added:**
- `app/javascript/controllers/party_drawer_controller.js`
- `app/javascript/controllers/overflow_menu_controller.js`
- `app/javascript/controllers/app_nav_controller.js`
- `app/views/play/icons/_users.html.erb`
- `app/views/play/icons/_overflow.html.erb`
- `app/views/play/icons/_menu.html.erb`
- `spec/support/mobile_viewport.rb`
- `spec/system/play/mobile_layout_spec.rb`
- (Updates to existing component specs as listed above.)
