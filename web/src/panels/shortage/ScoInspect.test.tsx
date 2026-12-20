import { QueryClientProvider } from '@tanstack/react-query';
import { screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { createWorkspace, getShortage } from '@/api/client';
import { createQueryClient, keys } from '@/api/hooks';
import type { ScoRunAnswer } from '@/api/types';
import { mockApi } from '@/devmock/testing';
import { renderUi } from '@/test/render';
import { tableNames, tableShips } from './Compare';
import { firstLateShipment } from './FixBlock';
import { ScoRunPanel } from './ScoRun';
import * as W from './scoWords';

const EPISODE = 'se-1-PART001-1';
const TODAYS_117 = 'a91f55ee-528e-43a5-9dfc-97b445ea05e6';
const LATE_440 = 'd9882c88-e199-4d8b-a7c6-42243814230c';

async function inspected() {
  mockApi({ scoRuns: { stepMs: 10 } });
  const client = createQueryClient();
  client.setQueryData(keys.start, await createWorkspace());
  const detail = await getShortage(EPISODE);
  const shown = firstLateShipment(detail)!;
  const user = userEvent.setup();
  renderUi(
    <QueryClientProvider client={client}>
      <ScoRunPanel
        detail={detail}
        ships={tableShips(detail, shown)}
        names={tableNames(detail, shown)}
        partName={detail.shortage.partName}
        timeZone="America/New_York"
      />
    </QueryClientProvider>,
  );
  await user.click(await screen.findByTestId('sco-start'));
  const open = await screen.findByTestId('sco-inspect-open', {}, { timeout: 4000 });
  expect(screen.queryByTestId('sco-inspect')).toBeNull();
  expect(open).toHaveAttribute('aria-expanded', 'false');
  expect(open, 'it names no panel while there is none').not.toHaveAttribute('aria-controls');
  await user.click(open);
  expect(open).toHaveAttribute('aria-expanded', 'true');
  expect(open).toHaveAttribute('aria-controls', screen.getByTestId('sco-inspect').id);
  const answer = client.getQueryData<ScoRunAnswer>(keys.scoRun(EPISODE))!;
  return { user, inspect: screen.getByTestId('sco-inspect'), answer };
}

describe('the run as Supply Chain Orchestrator holds it', () => {
  it("shows the lots each snapshot received, as the answer's notes give them", async () => {
    const { inspect, answer } = await inspected();
    const row440 = answer.run!.rows.find((r) => r.shipmentId === LATE_440)!;
    const lots440 = within(within(inspect).getByTestId(`sco-inspect-${LATE_440}`)).getAllByRole('listitem');
    expect(lots440.map((li) => li.textContent)).toEqual(
      row440.received.map((lot) =>
        W.receivedLot(
          lot.partId === 'PART001' ? `${lot.quantity} packs of candy canes` : `${lot.quantity} ${lot.partId}`,
          lot.expiry,
        ),
      ),
    );
    expect(lots440).toHaveLength(3);
    expect(lots440.map((li) => li.textContent)).toContain(
      '440 packs of candy canes, expiry 2027-01-28 09:56:00 (one day after the latest lot of it held)',
    );
    const lots117 = within(within(inspect).getByTestId(`sco-inspect-${TODAYS_117}`)).getAllByRole('listitem');
    expect(lots117.map((li) => li.textContent)).toEqual([
      '117 packs of candy canes, expiry 2027-01-28 09:56:00 (one day after the latest lot of it held)',
    ]);
    expect(within(inspect).getByTestId('sco-inspect-neither')).toHaveTextContent(W.NOTHING_RECEIVED);
    expect(within(inspect).getByTestId(`sco-inspect-${TODAYS_117}`)).toHaveTextContent(W.F_RECOMMENDED);
  });

  it('lists the order ids made ready and made short apart, each named and reachable by the keyboard', async () => {
    const { inspect, answer } = await inspected();
    const row440 = answer.run!.rows.find((r) => r.shipmentId === LATE_440)!;
    const snap = within(within(inspect).getByTestId(`sco-inspect-${LATE_440}`));
    const short = snap.getByRole('region', { name: `The late 440 packs: ${W.F_SHORT_IDS}` });
    expect(short.textContent!.split(' ')).toEqual(row440.run!.madeShortOrderIds);
    expect(short).toHaveAttribute('tabindex', '0');
    // A list the run noted no id for is left out, never shown empty.
    const readyIds = row440.run!.madeReadyOrderIds ?? [];
    const ready = snap.queryByRole('region', { name: `The late 440 packs: ${W.F_READY_IDS}` });
    if (readyIds.length) {
      expect(ready!.textContent!.split(' ')).toEqual(readyIds);
      expect(ready).toHaveAttribute('tabindex', '0');
    } else {
      expect(ready).toBeNull();
    }
  });

  it('names the run, its template and status, and the call that reads it on a local start', async () => {
    const { inspect, answer, user } = await inspected();
    const uid = answer.run!.productRunUid;
    expect(within(inspect).getByTestId('sco-run-id')).toHaveTextContent(uid);
    expect(uid).toMatch(/^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$/);
    expect(within(inspect).getByTestId('sco-call')).toHaveTextContent(W.callLine(uid));
    expect(within(inspect).getByTestId('sco-call')).toHaveTextContent(
      `GET /api/SC/scsam/v1/scenarioanalysis/${uid}`,
    );
    expect(inspect).toHaveTextContent('ContrastDeliveries');
    expect(inspect).toHaveTextContent(`${W.F_STATUS}Complete`);
    expect(inspect).toHaveTextContent(W.WORKSPACE_ROWS);
    expect(inspect.textContent).toMatch(
      /^The run as Supply Chain Orchestrator holds it, read through Contrast at \d\d:\d\d:\d\d [A-Z]+/,
    );
    await user.click(within(inspect).getByRole('button', { name: W.INSPECT_CLOSE }));
    expect(screen.queryByTestId('sco-inspect')).toBeNull();
    expect(document.activeElement).toBe(screen.getByTestId('sco-inspect-open'));
  });
});
