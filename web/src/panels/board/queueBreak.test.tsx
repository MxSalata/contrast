import { Table } from '@mantine/core';
import { screen, within } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import * as W from '@/api/words';
import { renderUi } from '@/test/render';
import { breakpointParts, namedBreakpoint } from './QueueBreakMark';
import { RunOutLine } from './rows';

const CANES = 'Candy Canes (12 ct)';

function drawLine(usableUnits: number | null) {
  renderUi(
    <Table>
      <Table.Tbody>
        <RunOutLine
          line={{ kind: 'runOut', runOut: { partId: 'P-CANE', partName: CANES, position: 89, usableUnits } }}
        />
      </Table.Tbody>
    </Table>,
  );
  return screen.getByTestId('run-out-P-CANE');
}

describe("the queue's breakpoint on the board", () => {
  it('names the place in a pill, with the mark in the queue column, and reads as the same sentence whole', () => {
    const line = drawLine(70);
    expect(line).toHaveTextContent(W.runOutLine(CANES, 89, 70));
    expect(line).toHaveTextContent(
      'Candy canes run out at position 89: the 70 usable packs are taken. Later orders that need them are short.',
    );
    const pill = line.querySelector('.board-break-pill');
    expect(pill).toHaveTextContent(/^Candy canes run out at position 89$/);
    const mark = within(line).getByTestId('queue-break-mark');
    expect(mark).toHaveAttribute('aria-hidden', 'true');
    expect(mark).toBeEmptyDOMElement();
    expect(mark.closest('.board-break-gutter')).not.toBeNull();
  });

  it('keeps the pill and the whole sentence when the usable units are not given', () => {
    const line = drawLine(null);
    expect(line).toHaveTextContent(
      'Candy canes run out at position 89. Later orders that need them are short.',
    );
    expect(line.querySelector('.board-break-pill')).toHaveTextContent(/^Candy canes run out at position 89$/);
  });

  it('splits the line where its first sentence ends, and leaves other words whole', () => {
    expect(breakpointParts(W.runOutLine(CANES, 1234, 2000))).toEqual({
      head: 'Candy canes run out at position 1234',
      mark: ': ',
      rest: 'the 2,000 usable packs are taken. Later orders that need them are short.',
    });
    expect(breakpointParts('Something else entirely.')).toBeNull();
  });
});

describe("the queue's breakpoint named in a sentence", () => {
  const sentence =
    'Needs 4 packs of candy canes, and none are left at position 93: earlier orders took all 70 usable packs by position 89.';

  it('finds the place at the end of the sentence when it is the run-out position', () => {
    expect(namedBreakpoint(sentence, 89)).toEqual({
      before:
        'Needs 4 packs of candy canes, and none are left at position 93: earlier orders took all 70 usable packs by ',
      place: 'position 89.',
    });
    expect(namedBreakpoint(sentence.replace('89', '1,089'), 1089)?.place).toBe('position 1,089.');
  });

  it('marks nothing when the plan stores no run-out, or the sentence names another place', () => {
    expect(namedBreakpoint(sentence, null)).toBeNull();
    expect(namedBreakpoint(sentence, 90)).toBeNull();
    expect(namedBreakpoint('It needs 4 packs of candy canes; 0 available at its turn.', 89)).toBeNull();
  });
});
