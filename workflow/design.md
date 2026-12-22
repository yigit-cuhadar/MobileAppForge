# Design

How a look is drawn, picked and built: a new app's direction right after its
scaffold, then every new screen and component before it is built, in a
finished app too. Once built, the code is the source.

## Order

The Implementer draws every canvas from the Architect's brief; the Architect
checks the drawing and asks the owner.

1. **Direction**, right after the scaffold: two or three directions (colours,
   type, mood) on one key screen, then the survivors on more screens. The
   pick becomes the app's theme.
2. **Screens and components**: each is drawn in the app's look, the owner
   picks what the drawing leaves open, then it is built as picked, in the
   feature loop (`workflow/build.md`).
3. **UX pass**, when the flows or structure of a built app need rework: the
   Tester walks every flow on the simulator and captures it; the Architect
   judges and lists findings per flow (the user's own notes first), and each
   goes through step 2. Nothing is removed without the user saying so; say
   where each moved thing lives.

## Drawing a decision, then asking

A question is drawn before it is asked when the answer is about looks: a new
screen, a layout, a colour, a component. The drawing and its question reach
the owner together. Texts, behaviour and flows are asked straight in the
question dialog, with the wording or the steps written out in the options;
nothing is drawn for them.

- One canvas per batch: a page of phone drawings, one row per decision, rows
  in one column in the order they are answered. It is a self-contained HTML
  page, `design/canvas/<topic>.html` in the repo being designed, committed
  with the batch's picks. A row is named "<code> · <short question>" with a
  one or two line intro (in the owner's language) on what differs and why it
  is a decision.
- Columns, each a 390px phone drawn as a real screen in the app's look with
  every element present: first what the code does now, then option A, B, …
  with a one-line note. Exactly one option is the recommendation, with a
  green tag and border. Only the option's difference changes between
  columns; nothing is clipped.
- Different states or aspects get separate rows, never rival bundles.
- `tools/canvas.py build <page>` puts the shared look and the picking bar
  into the page and fails on a row without a code, without two options or
  without exactly one recommendation. Its opening text shows the page's
  markup. Never write the look or the bar by hand.
- The Architect opens the page for the owner and asks for its line. The owner
  taps a drawing in each row, adds a note where wanted, and one button copies
  the answers as one line (`AB1 B · AB2 A "note"`) to paste into the chat.
  The same line typed by hand counts too. A row the line leaves out is still
  open: ask it again, never assume the recommendation.
- `tools/canvas.py pick <page> "<line>"` marks the picks on the page, so it
  shows them when opened later; put the line in single quotes when a note has
  double ones, and write an apostrophe inside them as `'\''` (`GP5'\''deki`).
  An answer that adds something new becomes a new drawn row before it is
  built.
- `apps/<name>/design/decisions.md` gets one row per batch: topic, the picks
  in a few words, the canvas file's path; a pick that a later one
  replaces leaves the row.
- Before drawing a new part, pick its component; a part with no component
  is a decision for the owner first, then a new component.
- A canvas of this repo is app-free like the packages: neutral placeholder
  content ("Item title", [VALUE]) and no app's name.
- Colours stay muted: neutral grounds, one desaturated accent, colour only
  for status. An app whose look rests on colour (a night scene, an
  illustrated mascot) may draw a richer direction beside the muted one;
  if the owner picks it, the app's `SPEC.md` › Design records the
  exception.

The studio pages, `design/studio.html` here and in the apps, are an archive
of older drawings: nobody updates them.

## Widgetbook

`widgetbook/` is the catalog of the `forge_ui` components: each has use cases
for the forms and states it has (`@UseCase` functions,
widgetbook_generator). Run it on the web (`flutter run -d chrome` in the
folder); CI generates and builds it. New apps get none; one that still has
its own keeps it green in CI until it is removed.
