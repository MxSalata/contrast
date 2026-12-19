// The views that are only read close on a press on the dimmed page around them, by their own Close; a dialog that
// holds a decision or a form keeps its explicit Cancel.
import { fireEvent, screen, waitFor } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { renderPage } from '@/test/app';
import { renderUi } from '@/test/render';
import { DashboardPicture } from './DashboardCell';
import * as F from './fixture';
import { SupplierList } from './SupplierList';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

/** The dimmed page around the open view. */
const backdrop = async () => {
  await waitFor(() => expect(document.querySelector('.mantine-Modal-overlay')).not.toBeNull());
  return document.querySelector<HTMLElement>('.mantine-Modal-overlay')!;
};

describe('a press outside a view that is only read', () => {
  it('closes the supplier list and the dashboard picture by their own Close', async () => {
    const onClose = vi.fn();
    const view = renderUi(
      <SupplierList opened onClose={onClose} board={F.ready()} timeZone={F.TIME_ZONE} onRetry={() => {}} />,
    );
    fireEvent.click(await backdrop());
    expect(onClose).toHaveBeenCalledTimes(1);
    view.unmount();

    const closePicture = vi.fn();
    renderUi(<DashboardPicture opened onClose={closePicture} />);
    fireEvent.click(await backdrop());
    expect(closePicture).toHaveBeenCalledTimes(1);
  });

  it('closes Next lot to use and leaves its address', async () => {
    renderPage('#/next-lot');
    await screen.findByRole('dialog', { name: 'Next lot to use' }, { timeout: 20_000 });
    fireEvent.click(await backdrop());
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Next lot to use' })).toBeNull());
    expect(window.location.hash).not.toContain('next-lot');
  }, 40_000);
});
