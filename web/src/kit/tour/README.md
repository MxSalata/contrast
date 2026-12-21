# Guided tour (`@/kit/tour`)

A first-run tour for any screen of the app: a welcome with a choice of routes, then one step at a time in a card placed just before the section it is about (so it never covers it, and the reading and tab order are the card, then the section), then a finish card. A step that asks the reader for an act is marked "Your turn", and until the act is done its forward button says "Skip this step": nothing is locked, and nothing is passed without the button saying so. Where the page is still reading what a step is about, the card says so and its Next waits, for 15 s at most: then its forward button says "Skip this step". On a phone the card is a short bar at the foot of the screen, and the page is scrolled so the section, and the control the card asks the reader to press, show above it; in a dialog it is a bar at the dialog's top. It is keyboard and screen reader first: focus moves to each card's title, each step is announced politely, Escape exits (with the card's Tour menu open it closes the menu only; in a modal dialog's dock it is the dialog's, which closes and leaves the tour where it is), and the Tour menu resumes where the reader stopped. Nothing moves under reduced motion.

## Parts

| File | What it is for |
| --- | --- |
| `types.ts` | The tour's data types (`TourChapter`, `TourStep`, `TourRoute`, `RoleWords`), `defineTour` (checks a definition and works out each route), `stepAt`, `stepForRole`, `tourMinutes`, `WORD_BUDGET`. |
| `controller.ts` | The pure moves over `(tour, progress)`: `start`, `next`, `back`, `skipChapter`, `goToChapter`, `positionOf`, `welcomeDue`, `isProgress`. |
| `storage.ts` | `createTourStorage(key)`: progress in localStorage under `tourKey(name)` (`<APP_SLUG>:tour:<name>:v1`), falling back to memory when storage refuses; the welcome's 12 hour snooze. |
| `store.ts` | `createTourStore(tour, storage)`: one zustand store per mounted tour (phase, progress, the moves). |
| `reveal.ts` | Finding and showing a section: `waitForTarget(target, ms)`, `landOn` (scrolls just under the header and keeps aiming while the page settles, and leaves the page alone when the card and its whole section already show; with the card in a phone's bar it also keeps the asked-for control above the bar), `pinWhenAway` and `unpin` (the card pinned to a corner while its place is off the screen), `keepAboveFoot` and `showWithin` (the asked-for control kept in view), `freeTop`, `freeBottom`, `clearNotch` (the notch arrow spacing fix), `headingOf`, `focusFrom`, `useMenuHandOver`. |
| `motion.ts`, `TryItPointer.tsx` | The step's movements: ring and notch nudge, then the try-it pointer and halo; at rest at once under reduced motion. |
| `press.ts`, `PressPointer.tsx` | The press Next makes for the reader: `schedulePress` (the pointer's travel from Next to the control in 450 ms, a 150 ms ripple, then the press; under reduced motion a 300 ms caption instead), `canPress` and `pressAsTour` (never a control the tour's `writes` name, nor one that cannot be pressed), and the pointer itself. |
| `TourCard.tsx` | The generic step card: overline, "Step n of m", progress bar, title, words, chips, detail, Back, the Tour menu (start again at step 1, Explore on my own, and the chapter moves of a tour with more than one chapter), Next or Finish, and the notch. A step whose act is still to do carries "Your turn" and says "Skip this step" ("End the tour here" on the last). As a bar (`form="bar"`) the same parts are drawn small, with no notch, chips or detail. Takes its actions as props. |
| `StepHost.tsx` | Opens a step's page, waits for its target (pressing the control that opens it when the page does not show it by itself), places the card before it or before the section its words name, puts the halo on the control the words ask the reader to press, skips a step whose target never appears. Places the card again when the page draws its section anew (a list that has loaded), pins it to a corner of the screen while the page is scrolled away from its place, and brings the asked-for control clear of the phone's bar or the screen's foot once it can be pressed. |
| `TourDialogs.tsx` | The welcome, the chapter picker and the finish card. |
| `TourOverlay.tsx`, `veil.ts` | The reveal overlay: a veil over the page outside the card and its section, at a strength that keeps text at 4.5:1. |
| `dock.ts`, `TourDock.tsx` | The dock a covering panel offers; while it is mounted the card moves into it. By default the card is drawn there as a bar in the flow, where the panel renders the dock, so it lies on nothing the panel shows; `form="card"` draws the whole card fixed beside the panel. `dock.ts` imports no tour code. |
| `TourProvider.tsx` | The provider: takes the tour, the role and the storage key as props and draws everything above. Under 48em it draws the tour's own bar at the foot of the screen and tells the page its height (`--kit-tour-bar-h`, with `data-kit-tour-bar` on the root), so the page keeps that room free. |
| `TourMenu.tsx` | The header menu: Resume tour, Start or Restart, Choose a chapter. |
| `TourButton.tsx` | The tour's buttons, at least 44 px high for touch (`.kit-tour-control`). |
| `Marks.tsx`, `markSpots.ts` | The step's numbered marks: a small circle with its number beside each section the card's words number, following its section as the page scrolls, hidden from a screen reader; `markSpots.ts` works out where each stands and the press of a mark's number in the words. |
| `place.ts` | Where a step's bubble stands beside what it names: pure geometry on measured boxes, trying the sides in order and keeping clear of the marks, the same in every browser. |
| `context.ts` | What the tour's parts read from the provider (the tour, its store, the reader's role and the options), and `useTour`, `useTourContext`. |
| `index.ts` | The module's exports: import from `@/kit/tour`. |
| `tour.css` | The tour's styles on the `--kit-` tokens (accent `--kit-tour-accent`, the brand's orange), high contrast, forced colours and reduced motion. Imported by `TourProvider`. |
| `fixtures.ts` | A small neutral tour that the tests of the moves, the storage and the provider run against. |

Depends on: Mantine, Tabler icons, Floating UI, zustand, `@/kit/theme` (`usePrefersReducedMotion`), `../config` (`APP_SLUG`). No router: a tour that spans pages passes `navigate` and `location`.

## How to write a tour for your app

1. **Mark the sections.** Give each element a step shows a fixed name: `data-kit-tour="orders-list"`. Give a control a step invites a press of `data-kit-tour-action="new-order"`. A sticky bar under the header that should not hide a section gets `data-kit-sticky`. Names, never positions: the tour finds what the page carries.
2. **Write the chapters as data** in one file (say `src/app/tour.ts`) with `defineTour`:

   ```ts
   export const TOUR = defineTour({
     routes: [
       { id: 'quick', label: 'Quick tour', finish: 'You saw the list, a new order and the totals.' },
       { id: 'all', label: 'Every screen', finish: 'You saw every screen.' },
     ],
     chapters: [
       {
         id: 'orders',
         title: 'Your orders',
         group: 'Work',
         steps: [
           { id: 'list', target: 'orders-list', title: 'Every order', say: '...', routes: ['quick', 'all'] },
           {
             id: 'new',
             target: 'orders-new',
             page: '/orders',
             title: 'Start an order',
             say: '...',
             tryIt: { action: 'new-order', text: 'Show me New order' },
             routes: ['quick', 'all'],
             forRole: { viewer: { say: 'An editor starts orders here.', tryIt: null } },
           },
         ],
       },
     ],
   });
   ```

   - **Chapters** group steps; a chapter is finished when a route leaves its last step. `group` lists it under a heading in the chapter picker.
   - **Steps**: `id` (unique in the chapter), `target`, `title` (at most 9 words), `say` (at most 25), optional `detail` (at most 40), `tryIt` and `chip` (at most 8 words), `nearTry` (place the card above that control instead of the section), `page` (the page the step is on), `alsoOn` (other pages it also stands on, where the person may go to act; the app calls the store's `resume` when the element carrying the target moves, so the card follows).
   - **Routes**: each step lists the routes it belongs to; a route runs in chapter order. Picking a chapter that is not on the current route switches to the first route, in `routes` order, that has it. `enabled` leaves a step out of every route (content not ready). A route's `stepLine` ("Quick tour: step {n} of {m}") is the card's one line above its title, in place of the overline and the separate "Step n of m", and the step is announced by it; `estimate: false` leaves the reading time out of the welcome.
   - **What a card offers**: `offer` (`say`, at most 15 words, `text` and `press`, a CSS selector) draws a line under the card's words with a button that presses that control of the page, shown while the control is on the page and can be pressed, even folded away in a menu.
   - **What a step asks**: `turn: true` marks a step whose act is the reader's to do, until other words (a role's) take its place; `turn: 'press'` holds until the control named by `press` is pressed while the step is up; back on the step later, the press still counts while the panel it opened (a dialog that offers the card its dock) is open. `press` lists CSS selectors of that control, tried in order: the first on the page carries the halo. `near` names the section the card stands above while its words hold, when that is not the step's target. `open` names the control (`data-kit-tour`) that opens the step's section: the tour presses it once when the section does not show by itself, so a step reached by Back shows what it showed when reached by Next. `at[page]` gives the words and the ask for a page the step also stands on, over the step's own or its role's.
   - **What Next presses**: `nextPress` (`control`, CSS selectors; `name`, the control's own name; `of`, words read from the page at the press; `done` and `doneNext`, the section that shows the press made and the second line then) makes Next show the press, then press that control and go on once the page stands where the next step is. The reader's own press of it does the same, unless `forwardOnly` makes it the forward button's alone (unmarked, as a review's Discard that the reader may press and stay). The next card starts with "Next pressed ..." or "You pressed ...", or "Skipped: the tour pressed ..." where the forward button read "Skip this step". A definition's `writes` lists the controls the tour never presses. `wait` holds the forward button while the words say what the page is still reading or working out, for `waitAtMostMs` at most (then the button, still marked `data-waiting`, says "Skip this step"); it is never pressed for the reader. `next` is the card's second line (at most 12 words).
   - **Roles**: `forRole[role]` replaces the step's words for that role. `tryIt: null` drops the try-it, so nothing tells a reader to do what their role cannot. Routes do not change with the role. A route's `finishForRole[role]` replaces its finish sentence the same way.

3. **Mount the provider** round the screens it covers, with the reader's role and a storage key:

   ```tsx
   <TourProvider
     tour={TOUR}
     role={user.role}
     storageKey={tourKey()}
     welcomeTitle="Welcome to Contrast"
     welcomeIntro={<Text>What the app does, in a sentence.</Text>}
     navigate={navigate}
     location={pathname + search}
     dim
   >
     <App />
   </TourProvider>
   ```

   Put `<TourMenu />` in the header. Other props: `targetWaitMs` (how long a step waits for its target before it is skipped, default 10 s), `waitAtMostMs` (how long a step that waits holds Next before it offers "Skip this step", default 15 s), `autoWelcome` (default true: the welcome opens by itself on a first visit), `start` (begin a route at once, for an address such as `?tour=quick`), `finishActions` (more buttons on the finish card). Bump the name in `tourKey('main')` or the `v1` suffix when old progress should not carry over. A panel that covers the page renders `<TourDock />` just before itself. A sign-out calls `store.getState().reset()` (from `useTourContext()`).

4. **What to test** (copy from `TourProvider.test.tsx` and `types.test.ts`):
   - every step's words keep to `WORD_BUDGET`, role variants included (see `types.test.ts`, "Contrast's tour");
   - each route's order, `T.order`, is what you meant, and `defineTour` does not throw;
   - every target and action a step names exists on its page (render the page and query `[data-kit-tour=...]`);
   - the tour runs start to finish: each card stands before its section, its title takes focus, the finish card shows;
   - each role reads its own words and is offered no try-it it cannot press;
   - in the browser suite, axe over a page with a step open, in light and dark.

## Tests

- `controller.test.ts`, `storage.test.ts`, `reveal.test.ts`: the moves (on a neutral fixture), the storage key and its fallbacks, scrolling, `waitForTarget` with fake timers, `clearNotch`.
- `types.test.ts`: `defineTour` and its refusals, `stepForRole`, `tourMinutes`, and Contrast's own tour (`src/tour.ts`): its route's order and its word budgets.
- `veil.test.ts`: `tour.css` draws the veil with `veil.ts`'s figures; text and muted text stay at 4.5:1 or more under it, light and dark; no veil in high contrast or forced colours; reduced motion stops the movements.
- `TourProvider.test.tsx`: the welcome and its routes, the snooze and Don't show again, the card before its section with focus, ring and announcement, Next, Back and Finish, Escape and Resume, role words, the chapter picker, the dock in both forms, the overlay, a missing target waiting for `targetWaitMs` then skipping (fake timers), what a card asks (the opener, "Your turn" and its forward button, the halo, a page's words, the nearer section), the Tour menu (Escape closes it alone, start again, Explore on my own, no chapter move in a tour of one chapter), the bar on a phone, and Next's press (the pointer, the press made once, the reader's own press, the caption under reduced motion, Escape making none, a press already made, a control that writes, a step that waits, and its skip once it has waited its longest).
- `press.test.ts`: the press's timing with fake timers, its cancelling, and the controls the tour may press.
- `Marks.test.tsx`: one mark for each section on the page, in order, none for a missing section or where it would meet the phone's bar, a mark at the foot of its box, the box that scrolls it, and bringing a section into view.
- `place.test.ts`: `choosePlace` on the board's measured boxes: sliding past a box it keeps clear of, the next side in order, a corner when no side has room, and the bubble's width.

Run: `npx vitest run src/kit/tour`.

## Unproven

- The tour's steps in a real browser, and the dock beside a real side panel, have no layout test here (jsdom has no layout); Contrast's browser checks run them.
