# Issue #37 — Remove orphaned dice form Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Delete the unreachable form-based dice builder (9 files) and trim the two dead `turbo_stream.replace(:dice_form, …)` operations from `Play::DiceRollsController`, leaving narration-chip rolls (via `dice_chip_controller.js`) as the sole dice-input path on the play surface.

**Architecture:** Pure cleanup — no new abstractions. Two surgical edits to live code (`dice_rolls_controller.rb`, `application.js`), the matching request-spec update, and nine outright deletions. The controller's `respond_with_error` keeps its turbo_stream/html bifurcation because `dice_chip_controller.js` is a live turbo_stream caller of the endpoint; only the turbo_stream body changes (from a `replace` against a missing DOM target to a bare 422).

**Tech Stack:** Rails 8, ViewComponent, Hotwire (Turbo + Stimulus), RSpec, LookBook.

**Spec reference:** [docs/superpowers/specs/2026-05-21-issue-37-remove-orphaned-dice-form-design.md](../specs/2026-05-21-issue-37-remove-orphaned-dice-form-design.md)

---

## Task 1: Trim `Play::DiceRollsController` and update its request spec

**Files:**
- Modify: `app/controllers/play/dice_rolls_controller.rb`
- Modify: `spec/requests/play/dice_rolls_spec.rb`

Goal: drop the two dead `turbo_stream.replace(:dice_form, …)` operations and simplify the parse-error response to a bare 422, with the request spec asserting the new contract.

- [ ] **Step 1: Update the request-spec assertions to describe the new contract**

In `spec/requests/play/dice_rolls_spec.rb`:

- In the `"responds with Turbo Stream on turbo_stream format"` example (around line 54–66), change the third assertion from a positive `include` to a negative one — the response should still contain `append` and `remove`, but no longer contain `replace`:

  ```ruby
  it "responds with Turbo Stream on turbo_stream format" do
    Dice::Random.with_fixed([ 4, 5 ]) do
      post "/campaigns/#{campaign.id}/scenes/#{scene.id}/dice_rolls",
           params: { dice_roll: { expression: "2d6" } },
           as: :turbo_stream
    end

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("text/vnd.turbo-stream.html")
    expect(response.body).to include('turbo-stream action="append"')
    expect(response.body).to include('turbo-stream action="remove"')
    expect(response.body).not_to include('turbo-stream action="replace"')
  end
  ```

- In the `"returns 422 and does not create on unparseable expression"` example (around line 68–77), drop the body assertion — the new turbo_stream branch returns `head :unprocessable_content` with no body — and add an assertion that the body is empty so we have a positive check:

  ```ruby
  it "returns 422 and does not create on unparseable expression" do
    expect {
      post "/campaigns/#{campaign.id}/scenes/#{scene.id}/dice_rolls",
           params: { dice_roll: { expression: "1d6+wat" } },
           as: :turbo_stream
    }.not_to change { scene.events.count }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to be_blank
  end
  ```

The empty-expression example just below (around line 79–85) only checks status, so it needs no changes.

- [ ] **Step 2: Run the request spec and confirm the two updated examples fail**

```bash
bin/rspec spec/requests/play/dice_rolls_spec.rb
```

Expected: two failures.

1. `"responds with Turbo Stream on turbo_stream format"` — fails because the response body still contains `turbo-stream action="replace"` (the current `stream_success` still adds it).
2. `"returns 422 and does not create on unparseable expression"` — fails because the response body still contains the rendered form (not blank).

All other examples in the file should still pass.

- [ ] **Step 3: Trim `stream_success` and simplify `respond_with_error`**

In `app/controllers/play/dice_rolls_controller.rb`:

Replace `stream_success` (currently lines 58–70) so it returns only the `append` and `remove` operations:

```ruby
def stream_success(event)
  [
    turbo_stream.append(
      helpers.dom_id(@scene, :log),
      Play::Events::Component.for(event).new(event: event)
    ),
    turbo_stream.remove(helpers.dom_id(@scene, :log_empty))
  ]
end
```

Replace `respond_with_error` (currently lines 72–86) so the turbo_stream branch returns a bare 422 and the HTML branch still flash-redirects. Drop the `expression:` keyword argument since it is no longer used in the body:

```ruby
def respond_with_error(message:)
  respond_to do |f|
    f.turbo_stream { head :unprocessable_content }
    f.html do
      redirect_to play_campaign_scene_path(@scene.campaign, @scene),
                  alert: message
    end
  end
end
```

Update the single call site in `create` (currently line 11) to drop the `expression:` kwarg:

```ruby
return respond_with_error(message: e.message)
```

- [ ] **Step 4: Run the request spec and confirm everything is green**

```bash
bin/rspec spec/requests/play/dice_rolls_spec.rb
```

Expected: all examples pass (including the two we just updated).

- [ ] **Step 5: Commit**

```bash
git add app/controllers/play/dice_rolls_controller.rb spec/requests/play/dice_rolls_spec.rb
git commit -m "$(cat <<'EOF'
Trim dead dice_form turbo_stream replaces from Play::DiceRollsController

Drop the two turbo_stream.replace(:dice_form, ...) operations from
stream_success and respond_with_error — the target DOM element was removed
when Play::Scenes::PlayComponent was rebuilt as a chat layout. The
turbo_stream/html bifurcation in respond_with_error stays because
dice_chip_controller.js still POSTs here with Accept: text/vnd.turbo-stream.html;
the turbo_stream branch now returns a bare 422. Updates the request spec to
assert the new contract.

Part of #37.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 2: Delete the orphaned form/input-dock files and unregister the Stimulus controller

**Files:**
- Delete: `app/components/play/dice/form_component.rb`
- Delete: `app/components/play/dice/form_component.html.erb`
- Delete: `app/components/play/scenes/input_dock_component.rb`
- Delete: `app/components/play/scenes/input_dock_component.html.erb`
- Delete: `app/javascript/controllers/dice_form_controller.js`
- Delete: `spec/components/play/dice/form_component_spec.rb`
- Delete: `spec/components/play/scenes/input_dock_component_spec.rb`
- Delete: `spec/components/previews/play/dice/form_component_preview.rb`
- Delete: `spec/components/previews/play/scenes/input_dock_component_preview.rb`
- Modify: `app/javascript/application.js`

Goal: remove all references to the orphaned form-based dice builder from the source tree. After Task 1 nothing in live code references these files, so deletion is a no-op for runtime behavior.

- [ ] **Step 1: Delete the 9 orphaned files**

```bash
git rm \
  app/components/play/dice/form_component.rb \
  app/components/play/dice/form_component.html.erb \
  app/components/play/scenes/input_dock_component.rb \
  app/components/play/scenes/input_dock_component.html.erb \
  app/javascript/controllers/dice_form_controller.js \
  spec/components/play/dice/form_component_spec.rb \
  spec/components/play/scenes/input_dock_component_spec.rb \
  spec/components/previews/play/dice/form_component_preview.rb \
  spec/components/previews/play/scenes/input_dock_component_preview.rb
```

Expected: nine `rm` lines, no errors.

- [ ] **Step 2: Unregister the Stimulus controller in `app/javascript/application.js`**

Remove two lines from `app/javascript/application.js`:

- The `import DiceFormController from "./controllers/dice_form_controller"` line (currently line 6).
- The `application.register("dice-form", DiceFormController)` line (currently line 15).

After the edit the file should read:

```javascript
import "@hotwired/turbo-rails"
import { Application } from "@hotwired/stimulus"
import AutoNavigateController from "./controllers/auto_navigate_controller"
import ChatComposerController from "./controllers/chat_composer_controller"
import DiceChipController from "./controllers/dice_chip_controller"
import FlashController from "./controllers/flash_controller"
import NarrationFormController from "./controllers/narration_form_controller"
import SceneLogScrollController from "./controllers/scene_log_scroll_controller"

const application = Application.start()
application.register("auto-navigate", AutoNavigateController)
application.register("chat-composer", ChatComposerController)
application.register("dice-chip", DiceChipController)
application.register("flash", FlashController)
application.register("narration-form", NarrationFormController)
application.register("scene-log-scroll", SceneLogScrollController)
```

- [ ] **Step 3: Re-run the issue's reproduction grep and confirm zero matches**

```bash
grep -rn "InputDockComponent\|Play::Dice::FormComponent\|DiceFormController\|dice-form\|dice_form_controller" app/ spec/
```

Expected: empty output (no matches). The `dice_form` DOM-id token is still acceptable elsewhere if it appears in unrelated context, but with this grep the expectation is zero lines.

Note: `app/assets/builds/application.js` is a build artifact and is intentionally excluded from the grep — see "Out of scope" in the spec. The next `bin/dev` / asset precompile regenerates it.

- [ ] **Step 4: Run the full CI suite**

```bash
bin/ci
```

Expected: green — RSpec, erb_lint, and bundler-audit all pass. Particular signals to look for:

- No new RSpec failures (the deleted specs simply stop running; no spec elsewhere should reference the deleted components).
- erb_lint does not complain about the remaining ERB templates.
- LookBook preview discovery does not error on the now-missing preview classes (LookBook only walks files that exist, so this should be a non-event).

- [ ] **Step 5: Manual smoke test on a play scene**

Start the dev server and exercise the surviving dice-input path:

```bash
bin/dev
```

Then in a browser, with a campaign + scene set up:

1. Open a play scene that has a narration with a `[[…]]` dice chip.
2. Click the chip — the roll should POST to the dice_rolls endpoint, the log should append the roll event, and the empty-state element (if any) should disappear.
3. (Optional) Submit a deliberately invalid expression via `curl -X POST … -H 'Accept: text/vnd.turbo-stream.html'` and confirm the response is `422` with an empty body; submit the same as HTML (no Accept header) and confirm the alert flash renders on redirect.

If the dice chip flow works and produces no console errors beyond the existing `console.error` on non-OK responses, the smoke test passes.

- [ ] **Step 6: Commit**

```bash
git add app/javascript/application.js
git commit -m "$(cat <<'EOF'
Remove orphaned Play::Dice::FormComponent and supporting files

Deletes the form-based dice builder (component + template), its surrounding
Play::Scenes::InputDockComponent shell, the dice_form Stimulus controller,
and the two matching specs and LookBook previews — all unreachable since
Play::Scenes::PlayComponent was rebuilt as a chat layout in 9352d79. Also
unregisters the dice-form controller in application.js. Narration chips
(via dice_chip_controller.js) remain the sole dice-input path on the play
surface.

Build artifact app/assets/builds/application.js will be regenerated by the
next bin/dev / asset precompile and is intentionally out of scope.

Closes #37.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Self-review checklist (run before handoff)

- [ ] Spec coverage:
  - 9 deletions — Task 2 step 1.
  - `stream_success` edit — Task 1 step 3.
  - `respond_with_error` edit (incl. dropping `expression:` kwarg and call site) — Task 1 step 3.
  - `application.js` two-line removal — Task 2 step 2.
  - Grep sweep verification — Task 2 step 3.
  - `bin/ci` verification — Task 2 step 4.
  - Manual smoke — Task 2 step 5.
  - Out-of-scope build artifact noted — Task 2 step 3 (inline note).

- [ ] Placeholder scan: no TBD / TODO / "appropriate error handling" / "similar to Task N" — every step has actual code or an exact command.

- [ ] Type consistency: `respond_with_error(message:)` signature matches the single call site `respond_with_error(message: e.message)`; controller still references `Play::Events::Component.for(event).new(event: event)` (unchanged) in `stream_success`.
