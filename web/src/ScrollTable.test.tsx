import { Table } from '@mantine/core';
import { screen } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { ScrollTable } from '@/ScrollTable';
import * as W from '@/api/words';
import { hidesSideways, SIDEWAYS_SLACK } from '@/sideways';
import { renderUi } from '@/test/render';

/**
 * The line "Scroll sideways for every column." above a table, and the box's sideways scroll: shown where the table hides
 * something to the side of its box, and not where an engine lays the table out a few pixels wider than the box.
 */

afterEach(() => {
  vi.restoreAllMocks();
});

/** The box measures as an engine would: the table's width, and the box's inner width less the edge it draws. */
function measure(table: number, box: number, edge = 3) {
  vi.spyOn(HTMLElement.prototype, 'scrollWidth', 'get').mockImplementation(function (this: HTMLElement) {
    return this.classList.contains('app-scroll') ? table : 0;
  });
  vi.spyOn(HTMLElement.prototype, 'clientWidth', 'get').mockImplementation(function (this: HTMLElement) {
    if (!this.classList.contains('app-scroll')) return 0;
    return this.hasAttribute('data-wider') ? box - edge : box;
  });
}

function renderTable() {
  renderUi(
    <ScrollTable minWidth={940}>
      <Table>
        <Table.Tbody>
          <Table.Tr>
            <Table.Td>Lakeview Supermarket</Table.Td>
          </Table.Tr>
        </Table.Tbody>
      </Table>
    </ScrollTable>,
  );
  return document.querySelector<HTMLElement>('.app-scroll')!;
}

describe('the check of a table wider than its box', () => {
  it("allows the engine's own few pixels", () => {
    // Firefox's board at 1280 by 800: 844 px of table in a box of 842 (Chromium: 842 in 842).
    expect(hidesSideways(844, 842)).toBe(false);
    expect(hidesSideways(842, 842)).toBe(false);
    expect(hidesSideways(842 + SIDEWAYS_SLACK, 842)).toBe(false);
    expect(hidesSideways(842 + SIDEWAYS_SLACK + 1, 842)).toBe(true);
    // A phone: the board's 940 px in a box of 358.
    expect(hidesSideways(940, 358)).toBe(true);
  });

  it('gives back the edge the box draws while it says the table is wider', () => {
    // The box's 3 px edge narrows it to 839: the 844 px table still fits the box as it is without the edge.
    expect(hidesSideways(844, 839, 3)).toBe(false);
    expect(hidesSideways(940, 355, 3)).toBe(true);
  });
});

describe('a table in its box', () => {
  it('says nothing, and does not scroll sideways, where the table runs past the box by the pixels an engine adds', () => {
    measure(844, 842);
    const box = renderTable();
    expect(screen.queryByTestId('scroll-cue')).toBeNull();
    expect(screen.queryByText(W.SCROLL_SIDEWAYS)).toBeNull();
    expect(box).not.toHaveAttribute('data-wider');
    expect(box.style.overflowX).toBe('clip');
  });

  it('says so, and scrolls sideways, where the table is wider than its box', () => {
    measure(940, 358);
    const box = renderTable();
    expect(screen.getByTestId('scroll-cue')).toHaveTextContent(W.SCROLL_SIDEWAYS);
    expect(box).toHaveAttribute('data-wider');
    expect(box.style.overflowX).toBe('');
  });

  it('says nothing, and leaves the box as it is, where the table fits', () => {
    measure(842, 842);
    const box = renderTable();
    expect(screen.queryByTestId('scroll-cue')).toBeNull();
    expect(box).not.toHaveAttribute('data-wider');
    expect(box.style.overflowX).toBe('');
  });
});
