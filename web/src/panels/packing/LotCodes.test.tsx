import { MantineProvider } from '@mantine/core';
import { QueryClientProvider } from '@tanstack/react-query';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import jsQR from 'jsqr';
import { describe, expect, it } from 'vitest';
import { approveRelease, createWorkspace, newAction, previewRelease } from '@/api/client';
import { getPicks } from '@/api/picks';
import { createQueryClient } from '@/api/hooks';
import { mockApi } from '@/devmock/testing';
import { theme } from '@/kit/theme';
import { axeViolations } from '@/test/a11y';
import { PackingList } from './index';
import { lotCodes } from './LotCodes';
import * as S from './scanWords';

async function released() {
  mockApi();
  await createWorkspace();
  const preview = await previewRelease({ selection: 'due_now' });
  const { release } = await approveRelease(preview.previewToken, newAction());
  return release;
}

function show(releaseId: string, scheme: 'light' | 'dark' = 'light') {
  return render(
    <MantineProvider theme={theme} forceColorScheme={scheme}>
      <QueryClientProvider client={createQueryClient()}>
        <PackingList releaseId={releaseId} />
      </QueryClientProvider>
    </MantineProvider>,
  );
}

/**
 * What a drawn code says, read back by a decoder: the SVG's modules put on a grid of pixels, four to a module, and
 * handed to the decoder as an image.
 */
function decode(svg: Element): string | null {
  const size = Number(svg.getAttribute('viewBox')!.split(' ')[2]);
  const d = svg.querySelector('path')!.getAttribute('d')!;
  const scale = 4;
  const w = size * scale;
  const px = new Uint8ClampedArray(w * w * 4).fill(255);
  for (const m of d.matchAll(/M(\d+) (\d+)/g)) {
    const [x, y] = [Number(m[1]), Number(m[2])];
    for (let dy = 0; dy < scale; dy++)
      for (let dx = 0; dx < scale; dx++) {
        const i = ((y * scale + dy) * w + x * scale + dx) * 4;
        px[i] = px[i + 1] = px[i + 2] = 0;
      }
  }
  return jsQR(px, w, w)?.data ?? null;
}

describe('the lot codes of the packing list', () => {
  it('draws one code per lot of the release, each decoding to its payload, and the codes of two refusals', async () => {
    const release = await released();
    show(release.releaseId);
    const toggle = await screen.findByTestId('lot-codes-toggle', {}, { timeout: 20_000 });
    const lots = lotCodes(release);
    const distinct = new Set((release.orders ?? []).flatMap((o) => o.picks.map((k) => k.lotId)));
    expect(lots).toHaveLength(distinct.size);
    expect(toggle).toHaveTextContent(S.codesToggle(distinct.size));
    // Folded on screen until it is opened.
    expect(toggle).toHaveAttribute('aria-expanded', 'false');
    await userEvent.setup().click(toggle);
    expect(toggle).toHaveAttribute('aria-expanded', 'true');
    const section = screen.getByTestId('lot-codes');
    // The lead names the field by its own label, set apart in bold.
    const lead = screen.getByTestId('lot-codes-lead');
    expect(lead).toHaveTextContent(`${S.CODES_LEAD} ${S.LABEL} ${S.CODES_LEAD_END}`);
    expect(within(lead).getByText(S.LABEL).tagName).toBe('STRONG');
    await waitFor(() =>
      expect(within(section).getAllByTestId('lot-qr').length).toBeGreaterThan(distinct.size - 1),
    );
    const tiles = within(section).getAllByTestId('lot-code');
    const picks = await getPicks(release.releaseId);
    expect(tiles).toHaveLength(distinct.size + picks.tryRefused.length);
    for (const [i, l] of lots.entries()) {
      expect(tiles[i]).toHaveAttribute('data-code', `${release.releaseId} ${l.partId} ${l.lotId}`);
      expect(decode(within(tiles[i]).getByTestId('lot-qr'))).toBe(l.code);
      expect(tiles[i]).toHaveTextContent(l.lotId.slice(0, 8));
    }
    // The refusals' codes are the ones the release's picks name, never chosen by the page.
    expect(picks.tryRefused.length).toBeGreaterThan(0);
    expect(screen.getByTestId('lot-codes-try')).toHaveTextContent(S.codesTry(picks.tryRefused.length));
    for (const [j, t] of picks.tryRefused.entries()) {
      const tile = tiles[distinct.size + j];
      expect(decode(within(tile).getByTestId('lot-qr'))).toBe(t.code);
      expect(tile).toHaveTextContent(S.codeRefused(t.reason));
    }
  }, 60_000);

  it('a code read into the field picks the next line of its lot', async () => {
    const release = await released();
    show(release.releaseId);
    const toggle = await screen.findByTestId('lot-codes-toggle', {}, { timeout: 20_000 });
    const user = userEvent.setup();
    await user.click(toggle);
    const tile = (await within(screen.getByTestId('lot-codes')).findAllByTestId('lot-qr'))[0];
    const payload = decode(tile)!;
    const input = screen.getByRole('textbox', { name: S.LABEL });
    await user.type(input, `${payload}{Enter}`);
    const first = [...(release.orders ?? [])].sort((a, b) => a.position - b.position)[0];
    await waitFor(() =>
      expect(screen.getByTestId('scan-said')).toHaveTextContent(
        `from lot ${first.picks[0].lotId.slice(0, 8)}`,
      ),
    );
  }, 60_000);

  for (const scheme of ['light', 'dark'] as const)
    it(`has no axe violation, opened, in ${scheme}`, async () => {
      const release = await released();
      show(release.releaseId, scheme);
      await userEvent.setup().click(await screen.findByTestId('lot-codes-toggle', {}, { timeout: 20_000 }));
      await within(screen.getByTestId('lot-codes')).findAllByTestId('lot-qr');
      expect(await axeViolations(screen.getByTestId('lot-codes'))).toEqual([]);
    }, 60_000);
});
