# Design

Starts when every feature in `SPEC.md` is ticked and the user has used the
whole app with the default theme. A feature that waits on something outside
the code (store accounts) may stay open; record that in `SPEC.md`. A design
decision on a later feature follows the same rules whenever it comes up.

## Order

The Implementer draws every canvas and studio page from the Architect's
brief; the Architect checks the drawing and asks the owner.

1. **UX pass**, when flows or structure need rework: the Tester walks every
   flow on the simulator and captures it; the Architect judges and
   lists findings per flow (the user's own notes first). The Implementer
   draws the variants, the Architect asks, and the picks are built with the
   default theme as in `workflow/build.md`. Nothing is removed without the
   user saying so; say where each moved thing lives.
2. **Direction**: the Implementer draws two or three directions on one key
   screen, then the survivors on more screens; the pick becomes the
   app's studio and its theme.
3. **Screens and components**: the Implementer draws each screen and
   component in the studio, the Architect asks what the drawing leaves open,
   then the Implementer builds it in code, with its Widgetbook use cases.
   Presentation layer only.
4. Add widget tests for the critical flows once the UI is stable.

## Drawing a decision, then asking

A question is drawn before it is asked when the answer is about looks: a new
screen, a layout, a colour, a component. Texts, behaviour and flows are asked
straight in the question dialog, with the wording or the steps written out in
the options; nothing is drawn for them.

- One canvas per batch: a page of phone drawings, one row per decision, rows
  in one column in the order they will be asked. It is a self-contained
  HTML page, `design/canvas/<topic>.html` in the repo being designed,
  committed with the batch's picks and opened in the browser (a Claude
  session may also publish it as an artifact for the owner; the file stays
  the source, and the decisions row names the file, not the link). A row is named
  "<code> · <short question>" with a one or two line intro (in the owner's
  language) on what differs and why it is a decision.
- Columns, each a 390px phone drawn as a real screen in the studio's look
  with every element present: first what the code does now (or the board,
  when only the board has it), then option A, B, … with a one-line note.
  Exactly one option is the recommendation, with a green tag and border. Only
  the option's difference changes between columns; nothing is clipped.
- Different states or aspects get separate rows, never rival bundles.
- Then the Architect asks in canvas order, one decision per question (up to
  four per dialog), recommendation first and labelled as recommended, naming
  the row, and records each answer at once; an answer that adds
  something new becomes a new drawn row before it is built.
- `apps/<name>/design/decisions.md` gets one row per batch: topic, the picks
  in a few words, the canvas file's path; a pick that a later one
  replaces leaves the row.
- Colours stay muted: neutral grounds, one desaturated accent, colour only
  for status. An app whose look rests on colour (a night scene, an
  illustrated mascot) may draw a richer direction beside the muted one;
  if the owner picks it, the app's `SPEC.md` › Design records the
  exception.

## Studios

A studio is where a new look is drawn and picked. Once built, the code is
the source and Widgetbook its catalog; the studio is not redrawn to follow
it. Redraw a card only when it is the starting point of a new decision. The
pages are `design/studio.html` here for the shared components and
`design/studio.html` in the app's repo, each one self-contained file that
opens in any browser.

- Change a studio by editing the page's data (`<script id="data">`, one
  long line of JSON: edit it by script, never by hand).
  `tools/studio_check.py <page> --list` names the components and screens,
  `--get <name>` prints one item's `html` and `--set <name> <file>` replaces
  it; then run the check (`--fix` rebuilds the lists below) and commit. A
  claude.ai link to a studio is only a published copy (`AGENTS.md` › Where
  things are written).
- Each thing is drawn once. A Forge component is drawn only in MobileAppForge
  Studio; an app's studio lists the Forge components it uses with their
  screens and links each to its card. A screen is a screen board, not also a
  component card; a component's forms and states share one card; a rule
  lives in one guide, and component looks live in their cards.
- MobileAppForge Studio is app-free like the packages: neutral placeholder
  content ("Item title", [VALUE]), sample pages with [APP NAME], neutral
  state names (done, light, planned, missed, today) that apps map, and no
  app's name or origin story. Its cards list usage inside Forge only.
- Every drawn part names its components in the markup (`data-c="Name"`,
  several names separated by spaces; `Text` and `Layout` for plain text and
  wrappers). "uses" and "used in" are built from these tags by the check,
  never kept by hand. The check stops on an untagged part or a tag naming a
  missing component. A component used nowhere is allowed; it sits last in
  its group.
- Before drawing a new part, pick its component; a part with no component
  is a decision for the owner first, then a new component.

## Widgetbook

Every component built in code has Widgetbook use cases for the forms and
states it has: a Forge component in `widgetbook/`, an app
component in `apps/<name>/widgetbook`. Use cases are `@UseCase` functions
(widgetbook_generator); the catalog has the preset and brightness, device
frame, text scale and 8px grid addons. Run it locally on the web
(`flutter run -d chrome` in the catalog's folder); CI generates and builds
both catalogs on every PR.
