import { defineTour } from './types';

/**
 * A small tour for the tests: two routes over three chapters. The quick route is a/one, b/one, b/two; every screen's
 * adds a/two and c/one.
 */
export const TEST_TOUR = defineTour({
  routes: [
    { id: 'quick', label: 'Quick tour', finish: 'You saw the quick route.' },
    { id: 'all', label: 'Every screen', overline: 'Full tour', finish: 'You saw every screen.' },
  ],
  chapters: [
    {
      id: 'a',
      title: 'First chapter',
      steps: [
        { id: 'one', target: 'a-one', title: 'A one', say: 'The first section.', routes: ['quick', 'all'] },
        { id: 'two', target: 'a-two', title: 'A two', say: 'Only on every screen.', routes: ['all'] },
      ],
    },
    {
      id: 'b',
      title: 'Second chapter',
      group: 'More',
      steps: [
        {
          id: 'one',
          target: 'b-one',
          title: 'B one',
          say: 'Press the button.',
          tryIt: { action: 'b-press', text: 'Show me' },
          routes: ['quick', 'all'],
          forRole: { viewer: { say: 'You may look, not press.', tryIt: null } },
        },
        {
          id: 'two',
          target: 'b-two',
          title: 'B two',
          say: 'The quick route ends here.',
          routes: ['quick', 'all'],
        },
      ],
    },
    {
      id: 'c',
      title: 'Third chapter',
      group: 'More',
      steps: [
        { id: 'one', target: 'c-one', title: 'C one', say: 'Every screen ends here.', routes: ['all'] },
      ],
    },
  ],
});

/**
 * A tour of one chapter for the tests of what a card asks: a step that only shows, a step whose section the tour opens
 * and whose act is one press, with other words on another page, and a last step whose act a role's words say is done.
 */
export const ASK_TOUR = defineTour({
  routes: [{ id: 'only', label: 'The asking tour', stepLine: 'Asking: step {n} of {m}', finish: 'Asked.' }],
  chapters: [
    {
      id: 'ask',
      title: 'What a card asks',
      steps: [
        { id: 'look', target: 'look', title: 'Look', say: 'Only look here.', routes: ['only'] },
        {
          id: 'act',
          target: 'act',
          open: 'act-open',
          title: 'Act',
          say: 'Press the act button.',
          turn: 'press',
          press: ['[data-testid="act-missing"]', '[data-testid="act-press"]'],
          at: { '/other': { say: 'On the other page, by the other section.', near: 'other', turn: true } },
          routes: ['only'],
        },
        {
          id: 'last',
          target: 'last',
          title: 'Last',
          say: 'Do the last thing.',
          turn: true,
          routes: ['only'],
          forRole: { done: { say: 'The last thing is done.', turn: false } },
        },
      ],
    },
  ],
});
