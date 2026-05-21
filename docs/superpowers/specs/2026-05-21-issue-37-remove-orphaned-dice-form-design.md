# Issue #37 — Remove orphaned `Play::Dice::FormComponent` and supporting files

## Context

The play surface no longer renders the form-based dice builder. Commit `9352d79` (2026-05-16) rebuilt `Play::Scenes::PlayComponent` as a chat layout: it renders `Play::ComposerComponent` for input and uses `dice_chip_controller.js` for inline rolls from narration chips. `Play::Scenes::InputDockComponent` — the only caller of `Play::Dice::FormComponent` — was removed from the play template in that same commit.

The form-based dice builder, its template, its Stimulus controller, its spec, and its LookBook preview are still present in the tree but unreachable from any rendered page. Two `turbo_stream.replace(..., :dice_form, ...)` calls in `Play::DiceRollsController` target a DOM element that no longer exists; Turbo silently no-ops.

This work is the sub-issue surfaced while reviewing PR #36 against parent issue #11. The user has confirmed the orphaned code is leftover from the chat-layout refactor, not reserved for a future dice sandbox.

## Goal

Remove the orphaned form-based dice builder so the dice-input story on the play surface is unambiguous: narration chips via `dice_chip_controller.js`. No user-visible behavior changes.

## Scope: deletions

The following 9 files are unreachable after the chat-layout refactor and should be deleted in full:

**Components and templates**
- `app/components/play/dice/form_component.rb`
- `app/components/play/dice/form_component.html.erb`
- `app/components/play/scenes/input_dock_component.rb`
- `app/components/play/scenes/input_dock_component.html.erb`

**Stimulus controller**
- `app/javascript/controllers/dice_form_controller.js`

**Specs**
- `spec/components/play/dice/form_component_spec.rb`
- `spec/components/play/scenes/input_dock_component_spec.rb`

**LookBook previews**
- `spec/components/previews/play/dice/form_component_preview.rb`
- `spec/components/previews/play/scenes/input_dock_component_preview.rb`

The issue body enumerated 5 files; the two `input_dock_component` siblings (spec + preview) belong to the same orphaned bundle and are included here for completeness.

## Scope: edits

### `app/controllers/play/dice_rolls_controller.rb`

**`stream_success` (lines 58–70).** Drop the third array element — the `turbo_stream.replace(:dice_form, ...)` call. The method continues to return the `append` (log entry) and `remove` (empty-state) operations:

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

**`respond_with_error` (lines 72–86).** The endpoint still has a live turbo_stream caller — `dice_chip_controller.js` POSTs here with `Accept: text/vnd.turbo-stream.html` for inline rolls from narration chips. So the `respond_to` block stays; only the `:dice_form` replace target goes away.

For the turbo_stream branch, parse errors from dice_chip are effectively unrecoverable from the UI (the expressions are server-generated from narration chips, so a parse error is a programmer/data error, not a user fix). The honest response is a bare 422 with no body:

```ruby
def respond_with_error(expression:, message:)
  respond_to do |f|
    f.turbo_stream { head :unprocessable_content }
    f.html do
      redirect_to play_campaign_scene_path(@scene.campaign, @scene),
                  alert: message
    end
  end
end
```

`dice_chip_controller.js` already logs `console.error` on non-OK responses (line 48), so a 422 surfaces in the dev console. The HTML branch is preserved for direct browser POSTs (curl, future non-JS flows) and continues to flash-redirect.

The `expression:` parameter is no longer used in the body. Remove it from the method signature and from the single call site in `create` (line 11): `respond_with_error(message: e.message)`.

### `app/javascript/application.js`

Remove two lines:

- Line 6: `import DiceFormController from "./controllers/dice_form_controller"`
- Line 15: `application.register("dice-form", DiceFormController)`

## Verification

1. **Grep sweep.** Re-run the issue's reproduction grep across `app/` and `spec/` (excluding the build artifact) and confirm zero matches:

   ```bash
   grep -rn "InputDockComponent\|Play::Dice::FormComponent\|DiceFormController\|dice-form\|dice_form_controller" app/ spec/
   ```

   Expected: empty output.

2. **CI suite.** `bin/ci` — RSpec, erb_lint, bundler-audit. The deleted specs must not be replaced by failures elsewhere (e.g., a referenced LookBook preview that no longer exists).

3. **Manual smoke.** Load a play scene; roll dice from a narration chip and confirm the log appends and the empty-state is removed; submit an invalid expression (via direct POST or controller spec) and confirm the alert flash renders on redirect.

## Out of scope

- Rebuilding `app/assets/builds/application.js`. It's a build artifact; the next `bin/dev` or asset precompile regenerates it. The orphaned controller class will linger in the bundle until then; this is expected and not a regression.
- Any other cleanup tracked under parent issue #11.

## Risk

Effectively none. The deleted code is unreachable from any rendered template, and the two turbo_stream operations being removed already no-op against missing DOM targets. The `respond_with_error` rewrite preserves the turbo_stream / html bifurcation (since `dice_chip_controller.js` is a live turbo_stream caller of this endpoint) and only changes the error response from "silent 422 with a no-op turbo_stream body" to "silent 422 with no body" — same observable behavior for dice_chip, no change for HTML callers.
