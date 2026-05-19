# v2 Phase 9.3 — Scene transitions (narrator-driven, automatic)

## Context

Phase 9 blocker [#16](https://github.com/barriault/gygaxagain/issues/16). The play surface currently has no mechanism to advance from one scene to another. Every event in the 2026-05-15 playtest accreted on scene 1 even though the party narratively moved through four locations. The 2026-05-16 playtest surfaced a related failure mode: with proper per-scene secrets in place, when the party declares movement past the current scene's spatial scope the narrator has no source material for the next location and ad-libs from training-data inference, producing composite half-imagined rooms.

The Phase 0 acceptance criterion ("start → multiple scenes → multiple events → session-end audit") is structurally impossible without scene transitions. Phase 9.1 explicitly gated the playtest to scene 1 pending this work.

The originally-considered model — a "Move to next scene" button on the play surface — was rejected. Scenes are spatial locations, not linear chapters: the party walks into the tomb and out again, so transitions must be bidirectional and revisitable. Picking a scene to start play is also rejected; campaigns auto-resume.

## Goals

- Scene transitions happen **automatically** when the player declares movement, driven by the narrator's interpretation of player input. No player-facing button or picker.
- Scenes are **revisitable**. A scene may have multiple visits with separate event ranges and separate audits.
- Selecting a campaign on the play surface **auto-resumes** to the last-played scene (or the campaign's start scene if no transitions exist).
- The narrator's prompt knows the campaign's **scene manifest** (player-facing geography) so it can decide which scene a declared movement maps to.
- The narrator **stops at the scene boundary** when the player declares movement, rather than ad-libbing the new location. The transition fires; the new scene's framing narration provides the description from the new scene's source material.
- Movement to a scene **not in the manifest** stops the narrator and asks the player to set up the new scene in admin first. (See follow-up sub-issue noted below.)
- Audit runs **per visit, on transition out**. Faction-tick and secret-proposal extensions plug into this hook in later post-MVP phases.

## Non-goals

- Faction offscreen clock advancement on transition. Per Phase 0 roadmap, post-MVP.
- Auto-proposal of new scene secrets on transition (v1's bookkeeper-audit / revelation auto-proposal pattern). Post-MVP.
- Narrator-initiated scene transitions ("railroading"). Narrator only transitions in response to player-declared movement.
- Inline scaffolding of scenes that don't yet exist. For this phase, narrator asks the player to create the scene in admin. A follow-up sub-issue tracks a better UX.
- End-of-session auditing distinct from per-visit auditing. Out of scope.
- Removing or repurposing the existing admin "close scene" button — but it becomes redundant with auto-on-transition and will be removed (see below).

## Architecture overview

### Mental model

Scenes are spatial locations belonging to a campaign. A *visit* is a contiguous run of events on a scene bracketed by (a) the start of play or an incoming transition, and (b) an outgoing transition or end of campaign. A scene may have many visits over a campaign's life. The narrator's per-turn context is the *current* scene's full briefing (source + secrets) plus a manifest of the campaign's other scenes (titles + player-facing spatial blurbs only).

When a player declares movement to a location matching a manifest entry, the narrator emits `[[scene:<slug>]]` at the end of its response and stops in that turn. A post-processor on `NarrationJob` resolves the marker, creates a `scene_transition` event on the outgoing scene, enqueues a per-visit audit job for the outgoing visit, turbo-redirects the play surface to the new scene's URL, and fires the new scene's framing narration (first-visit or revisit variant).

When the declared movement is to a location *not* in the manifest, the narrator emits a designated out-of-manifest signal (see prompt rules) and stops without a marker. The play surface renders the narrator's "please set this scene up in admin first" message; no transition fires.

### What stays the same

- The play surface URL is scene-scoped: `/campaigns/:campaign_id/scenes/:scene_id/play`. Transitions are a redirect from one URL to another.
- `Event::KINDS` already includes `scene_transition`. `Play::Events::SceneTransitionComponent` already renders a transition event in the event log.
- `SceneAuditJob` and the `SceneAudit` model continue to do retrospective LLM-driven audit. Their *trigger* changes (from admin button to auto-on-transition) and their *scope* narrows (per visit, not per scene lifetime).
- `Narrator::PromptBuilder.framing(scene:)` continues to build the per-scene briefing. The manifest is added to its output.

### What changes

- New: `Campaign#start_scene_id` (FK), `Scene#slug` (campaign-scoped unique, derived from title).
- New: `SceneAudit#scene_transition_event_id` (FK, nullable for backfill), and the `scene_id` uniqueness constraint relaxes to allow per-visit rows.
- New: `Play::SceneTransitionsController#create` — internal route hit by the `NarrationJob` post-processor, not user-facing. Creates the transition event and broadcasts the redirect. (Could equivalently be a service object called from the job; see "Open implementation choices" below.)
- New: `Narrator::SceneManifest` — builds the player-facing manifest for a campaign's scenes.
- New: `Narrator::TransitionMarkerParser` — parses streamed narrator output for `[[scene:<slug>]]`.
- Changed: `Play::CampaignsController#play` — always redirects (last-played `to_scene_id`, else `start_scene_id`); never renders the scene picker.
- Changed: `Narrator::PromptBuilder` — adds the manifest block and the scene-boundary discipline rules to the system prompt.
- Changed: `NarrationJob` — after the LLM call resolves, runs the transition-marker parser on the full output; if a valid marker is present, hands off to the transition service.
- Changed: `Play::Scenes::PlayComponent` template — the disabled "Scenes ▾" button at [app/components/play/scenes/play_component.html.erb:19](app/components/play/scenes/play_component.html.erb#L19) is removed.
- Removed: `Play::Campaigns::ScenePickerComponent` and its template (no longer reachable).
- Removed: admin "Close scene" affordance and the `Admin::SceneClosuresController#create` route. `Scene#closed_at` and the `acts_as_list` close semantics are deprecated for v2 play (kept on the model for migration safety; see "Schema cleanup").

## Data model

### Schema changes

**`campaigns`**
- Add `start_scene_id :bigint` (nullable; FK to `scenes` with `ON DELETE => nullify`). Admin sets this when at least one scene exists.
- Add `belongs_to :start_scene, class_name: "Scene", optional: true` on `Campaign`.

**`scenes`**
- Add `slug :string, null: false`.
- Add unique index `(campaign_id, slug)`.
- Backfill from `title.parameterize` in the migration; collision → suffix `-2`, `-3`, etc. The Phandalin seed migrations already produce stable titles, so no manual adjustments expected.
- Slug is editable in admin (slug field on the scene form) but auto-derives on create.

**`scene_audits`**
- Add `scene_transition_event_id :bigint` (nullable; FK to `events` with `ON DELETE => nullify`). Nullable because legacy admin-triggered audits (pre-this-change) have no associated transition.
- Drop the `UNIQUE` index on `scene_id`; add a non-unique index on `(scene_id, created_at)` and a unique index on `scene_transition_event_id` (where present).
- `SceneAudit#scene_id` remains as a denormalized convenience (matches `scene_transition_event.from_scene_id`).

**`events`**
- No schema changes. `scene_transition` events use existing `payload :jsonb` to store `{ "from_scene_id" => ..., "to_scene_id" => ..., "reason" => "narrator_marker" }`. The event's `scene_id` is the **outgoing** scene (so the log on scene N shows the "you depart for scene M" marker as the last event of that visit).

### Asymmetry implications

The scene manifest given to the narrator must contain **only player-facing** data: title and a short spatial blurb. Per-scene `summary` (which is the player-facing description) is acceptable; `SceneSecret` rows for non-current scenes are **never** included. This is enforced by routing all manifest data through a new `Narrator::ManifestSceneViewModel` that exposes `id, slug, title, summary` only — no `scene_secrets` association on it. The spec for `Narrator::SceneManifest` asserts `not_to_leak` against every `*Secret` table in the project, matching the Phase 5 ViewModel test pattern.

A separate concern: the *current* scene's narrator briefing already includes secrets (correct — that's the asymmetric model). Nothing changes there.

## Behavior

### Auto-resume on campaign select

`Play::CampaignsController#play` (existing route `/campaigns/:id/play`) replaces its current "render picker" branch:

1. Find the most recent `scene_transition` event for any scene in this campaign (joined through `scenes.campaign_id`). If found, redirect to `play_campaign_scene_path(campaign, event.payload["to_scene_id"])`.
2. Else, if `campaign.start_scene_id` is present, redirect there.
3. Else, render an empty state: "This campaign has no scenes yet. Create one in admin to start playing." (No picker, no scene list.)

If a campaign exists with no `start_scene_id` and no transitions but the user has scenes defined, admin missed setting the start scene; the empty state explains how to fix it.

### Scene manifest in narrator prompt

`Narrator::PromptBuilder.framing(scene:)` (and `Narrator::PromptBuilder.continuation(...)` if it exists for player-turn prompts) gains a manifest block, rendered after the current scene's briefing:

```
# Campaign scenes (geography)

Each entry is a known location in this campaign. You may transition the party to one of these
by emitting [[scene:<slug>]] at the END of your response. Only emit a marker when the player
has just declared movement to a matching location.

- [[scene:cemetery-tomb-approach]] Cemetery & Tomb Approach — the path up to the Tresendar
  family tomb, ringed by gravestones.
- [[scene:entrance-hall]] Entrance Hall — the antechamber inside the tomb, with sarcophagi
  along three walls.
- [[scene:office-of-records]] Office of Records — a side chamber off the entrance hall,
  shelves of ledgers and a clerk's desk.
...
```

`Narrator::SceneManifest.for(campaign)` returns the ordered list. Manifest text is built deterministically — no LLM call — and is cacheable per campaign+scene-set version.

The current scene is intentionally **included** in the manifest (with its own slug). This lets the player declare "we backtrack to the entrance hall" from the entrance hall (a no-op transition that the narrator should recognize and respond to without emitting a marker — it's already there). The discipline prompt covers this.

### Discipline prompt addition

Appended to the system prompt:

> ## Scene boundaries
>
> Each turn you are briefed on one current scene only. Other scenes in the campaign are listed in the "Campaign scenes (geography)" section with their player-facing blurbs only; you do not have those scenes' secrets.
>
> When the player declares movement to a location matching a manifest entry, narrate the moment of departure briefly (one or two sentences at most — "you turn and head down the corridor toward the entrance hall"), then emit `[[scene:<slug>]]` on its own line at the end of your response and stop. Do not describe the new location. The next turn will brief you on the new scene's source material.
>
> When the player declares movement to a location not in the manifest, stop and write a single line: "(I don't have source material for that location yet — set up the scene in admin and we'll continue.)" Do not emit a marker. Do not invent the location's contents.
>
> Otherwise, narrate normally without emitting a marker.

### Marker parsing and transition

`Narrator::TransitionMarkerParser.parse(text, campaign:)` scans for `[[scene:<slug>]]`, returns the first valid match's target `Scene` (scoped to campaign), or `nil`. Validation rules:

- Slug must match `Scene#slug` for a scene belonging to `campaign`.
- Match must appear after the last `\n\n` paragraph break in the text (i.e., at the end). Mid-text matches are ignored — the narrator's discipline prompt says marker goes at end-of-response.
- Marker pointing at the current scene is treated as `nil` (no transition; covers the "we go back to where we already are" edge case).

After `NarrationJob` finishes streaming and persists the `narration` event, it calls `Play::SceneTransitionService.perform(narration_event:, marker_match:)` (a PORO). If `marker_match` is non-nil:

1. Create a `scene_transition` event on the outgoing scene with:
   - `payload`: `{ "from_scene_id" => outgoing.id, "to_scene_id" => incoming.id, "reason" => "narrator_marker", "narration_event_id" => narration_event.id }`
   - `turn`: matches the narration event's turn (event grouping continuity).
2. Enqueue `SceneAuditJob.perform_later(scene_transition_event_id: transition.id)`. The job is rewritten to take a transition event (not a scene id) and audit the *visit* — the range of events on `from_scene_id` from the previous `scene_transition` (or scene creation) to this one.
3. Broadcast a turbo stream to the campaign user's channel that the play surface should navigate to `play_campaign_scene_path(campaign, incoming)`. The play surface listens (via `turbo_stream_from [scene, scene.campaign.user]` already in place at [app/components/play/scenes/play_component.html.erb:7](app/components/play/scenes/play_component.html.erb#L7)) and performs a Turbo Drive visit.

If `marker_match` is nil: do nothing extra; the player remains on the current scene.

### Framing on arrival

The new scene's URL loads via `Play::ScenesController#play`. Its existing "if scene is empty, fire framing narration" logic at [app/controllers/play/scenes_controller.rb](app/controllers/play/scenes_controller.rb) extends to:

- If scene has **no events** → fire first-visit framing (existing behavior).
- If scene has **prior events but the most recent event on this scene is from a prior visit** (i.e., events ago in time, separated from now by a transition out and back) → fire **revisit framing**. Narrator prompt for revisit framing includes the new scene's full briefing plus a one-line "the party is returning to this scene" hint. No reference to events from any other scene (asymmetry holds).
- If scene's most recent event is *this same visit* (e.g., a turbo refresh) → do nothing; user is just reloading.

Visit boundary detection: a "prior visit" exists if there is at least one `scene_transition` event with `payload.to_scene_id == this_scene.id` that occurred before the most recent `scene_transition` event with `payload.from_scene_id == this_scene.id`. Implemented in a `Scene#visits` helper returning an ordered list of `[entered_at, exited_at_or_nil, events_in_visit]` tuples.

### Out-of-manifest movement

When the narrator emits no marker but the parser detects the "set up the scene in admin" sentinel line (matched against the exact discipline-prompt phrase), the narration event renders normally. No transition fires. The player goes to admin, creates the scene, returns to play, and resubmits the movement declaration. (This is the cumbersome UX the follow-up sub-issue addresses.)

The sentinel match is best-effort — the spec acknowledges the narrator might phrase it slightly differently. Detection is used only for instrumentation/logging, not for control flow. The control-flow rule is: no marker means no transition, full stop.

### Schema and code cleanup

- Remove `Admin::SceneClosuresController` and its routes. Remove the "Close scene" button from the admin scene edit view.
- Remove `Play::Campaigns::ScenePickerComponent` and its template.
- Remove the disabled "Scenes ▾" button from [app/components/play/scenes/play_component.html.erb:19](app/components/play/scenes/play_component.html.erb#L19).
- `Scene#closed_at` remains on the model (don't drop the column in this phase to avoid coupling a destructive migration to a behavior change); `Scene#closed?` becomes unused. Mark the column for removal in a follow-up cleanup.
- `Scene#acts_as_list` is unchanged — position is still used by admin scene ordering UI and by the manifest's display order.

### Scene Reset semantics

The "Reset scene" button in the play surface header at [app/components/play/scenes/play_component.html.erb:23](app/components/play/scenes/play_component.html.erb#L23) **stays**, but its scope narrows. Today it deletes every event and every LLM call on the scene. After Phase 9.3, scenes are revisitable — wiping the whole scene's history would destroy prior visits that the player wanted to keep.

The new semantics: Reset clears only the **current visit**.

- Events deleted: events on this scene with `occurred_at > current_visit_started_at`, where `current_visit_started_at` is the `occurred_at` of the most recent campaign-wide `scene_transition` event whose `payload.to_scene_id == this_scene.id`. If no such transition exists (first visit), the whole scene's events are deleted (same as today's behavior).
- LLM calls deleted: `LlmCall.where(scene_id: scene.id).where("created_at > ?", current_visit_started_at)`. If first visit, all LLM calls for the scene.
- Scene's prior outbound `scene_transition` events (from earlier visits) are **preserved**, since they belong to earlier visits' history.
- Confirm dialog text updates from "Clear all events and LLM history for this scene? This cannot be undone." to "Clear events from this visit? Earlier visits to this scene are preserved."

A `Scene#current_visit_events` helper and `Scene#current_visit_started_at` encapsulate the visit-boundary detection. The underlying logic mirrors `Scene#events_in_visit_ending_at` (used by the audit path) — both rely on "scene_transition events campaign-wide with to_scene_id == self.id."

## Testing

### Model and service specs

- `Scene` slug uniqueness scoped to campaign; auto-derivation on create; collision suffixing.
- `Campaign#start_scene` association; validation that `start_scene_id`, if present, references a scene in the same campaign.
- `Narrator::SceneManifest.for(campaign)` returns scenes in `position` order; the spec uses the Phase 5 `not_to_leak` matcher against every `*Secret` table (FactionSecret, NpcSecret, SceneSecret).
- `Narrator::TransitionMarkerParser` — end-of-text match, mid-text rejection, unknown-slug rejection, current-scene self-target → nil.
- `Play::SceneTransitionService` — creates transition event on outgoing scene, enqueues `SceneAuditJob` with the transition event id, broadcasts redirect.
- `SceneAuditJob` rewritten signature — auditing a visit by transition event id. Existing audit-prompt-builder behavior preserved; only the event range it pulls changes.

### Controller specs

- `Play::CampaignsController#play` — redirects to last-played `to_scene_id` when transitions exist; redirects to `start_scene_id` when no transitions; renders empty state when neither.
- `Play::ScenesController#play` — fires revisit framing when scene has prior visits; fires first-visit framing when scene has no events; does nothing on within-visit reload.

### Component specs

- `Play::Scenes::PlayComponent` no longer contains the "Scenes ▾" button (regression guard).
- `Play::Events::SceneTransitionComponent` rendering already specced — no change.

### Integration spec

A request spec walks the multi-scene flow: campaign with three scenes (cemetery, entrance hall, office of records), start scene = cemetery. Stubs the narrator to emit `[[scene:entrance-hall]]` then `[[scene:office-of-records]]` then `[[scene:cemetery]]`. Asserts:
- Three `scene_transition` events created on the correct outgoing scenes.
- Three `SceneAuditJob` enqueues with correct transition event ids.
- Play surface URL transitions match.
- Visit 1 of cemetery has events 1–N; visit 2 of cemetery has events N+M+1 onward; visits are distinct.
- Revisit framing fires on cemetery's second arrival; first-visit framing fires on entrance hall and office of records.

### Manual playtest acceptance

Repeat the 2026-05-15 playtest path (cemetery → entrance hall → office of records → crematorium, then back out). Confirm every event lands on the correct scene; one audit fires per outgoing transition; narrator never describes a not-yet-current scene's contents.

## Open implementation choices

These don't block design approval; flagging for the planning phase:

- **Service vs controller for the transition.** I described `Play::SceneTransitionService` as a PORO called from the job. An alternative is `Play::SceneTransitionsController#create` invoked via internal POST. The PORO is cleaner — no internal HTTP, no auth indirection — and is the recommended path.
- **Revisit framing — fire automatically or wait for player input?** Spec says auto-fire on arrival. The alternative is to wait until the player takes their next action, at which point narrator has full scene context anyway. Auto-firing makes the boundary feel less abrupt; deferring saves an LLM call. Lean toward auto-fire for the MVP; revisit if it feels noisy.
- **Slug field UX.** Auto-derive on create, surface as a read-only field on the admin scene edit form (with a "regenerate" affordance) vs make it editable. Lean read-only with regenerate, since stable slugs avoid breaking narrator markers across sessions.

## Follow-up sub-issue to open

> **Phase 9 polish — better UX when player declares movement to a not-yet-defined scene.**
> Currently the narrator stops and asks the player to set up the new scene in admin, which forces a context switch. Possible improvements: (a) narrator proposes a stub scene spec (title + one-line spatial blurb) that the player can accept inline to create the scene; (b) a "quick scene" admin shortcut reachable from a banner on the play surface that returns the player to where they left off; (c) auto-create a placeholder scene from the player's declaration text and let admin enrich it later.
> Defer until first playtest with #16's mechanism in hand reveals which option matches actual play patterns.

(Sub-issue to be opened against [#11](https://github.com/barriault/gygaxagain/issues/11) — the Phase 9 polish parent.)

## Out-of-scope concerns acknowledged

- **Faction offscreen tick on transition.** Conceptually this belongs at the transition hook, but the Phase 0 roadmap defers the tick mechanism to post-MVP. The hook (audit-on-transition) is in the right place; faction-tick code plugs in there later under its own issue.
- **Secret auto-proposal on re-entry** (the "troll returns" pattern). Same situation — v1's bookkeeper-audit and revelation-auto-proposal logic plugs in at this hook later. For the MVP playtest, admin manually adds new `SceneSecret` rows between visits if the scene's state has changed.
- **End-of-session auditing** distinct from per-visit. Not addressed here.
