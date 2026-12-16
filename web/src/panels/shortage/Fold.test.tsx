import { screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import { renderUi } from '@/test/render';
import { Fold, openFoldsOf } from './Fold';
import { showFact } from './proposal';

describe("the shortage view's closed headings", () => {
  it('stands closed with its summary as the heading, and opens on a press', async () => {
    const heard = vi.fn();
    renderUi(
      <Fold title="The shortage in figures" testId="fold-figures" onOpenChange={heard}>
        <p>Inside</p>
      </Fold>,
    );
    const fold = screen.getByTestId('fold-figures') as HTMLDetailsElement;
    expect(fold.open).toBe(false);
    expect(screen.getByTestId('fold-figures-summary')).toHaveTextContent('The shortage in figures');
    await userEvent.setup().click(screen.getByTestId('fold-figures-summary'));
    expect(fold.open).toBe(true);
  });

  it('opens every closed heading around an element the page brings into view', () => {
    renderUi(
      <Fold title="Outer" testId="outer">
        <Fold title="Inner" testId="inner">
          <span data-testid="target">Row</span>
        </Fold>
      </Fold>,
    );
    openFoldsOf(screen.getByTestId('target'));
    expect((screen.getByTestId('outer') as HTMLDetailsElement).open).toBe(true);
    expect((screen.getByTestId('inner') as HTMLDetailsElement).open).toBe(true);
  });

  it("opens the heading a reason's tag points into before it scrolls there", () => {
    Element.prototype.scrollIntoView = vi.fn();
    renderUi(
      <Fold title="Every undelivered shipment of candy canes (11)" testId="fold-shipments">
        <table>
          <tbody>
            <tr data-testid="inbound-abc">
              <td>abc</td>
            </tr>
          </tbody>
        </table>
      </Fold>,
    );
    showFact('inbound-abc');
    expect((screen.getByTestId('fold-shipments') as HTMLDetailsElement).open).toBe(true);
    expect(Element.prototype.scrollIntoView).toHaveBeenCalled();
  });
});
