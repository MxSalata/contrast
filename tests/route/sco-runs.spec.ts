import { randomUUID } from 'node:crypto';
import { expect, test, type APIRequestContext } from '@playwright/test';
import { candyCanesEpisode } from './shortages';

// The candy canes' two deliveries tried in Supply Chain Orchestrator's Scenario Analysis, through the two routes on a
// real start: the start answers 202 with the run requested, the read follows it to complete, and the 440's row holds
// 104 made ready and 9 short on both sides, the same orders; a second start while the run is going answers 409
// run_active. The deliveries are read from the shortage route, by their packs of candy canes, so nothing is written in
// but the two quantities the shortage view shows. One run of the base workspace at a time: the spec runs in one project.

type Figures = {
  ordersMadeReady: number | null;
  readyOrdersMadeShort: number | null;
  madeReadyOrderIds: string[] | null;
  madeShortOrderIds: string[] | null;
};
type Row = {
  role: 'receive' | 'neither';
  shipmentId: string | null;
  run: Figures | null;
  contrast: Figures | null;
  agreement: string | null;
};
type Answer = {
  state: string;
  run: { runId: string; state: string; productStatus: string | null; rows: Row[]; agreement: string | null } | null;
};
type Inbound = { shipmentId: string; lines: { partId: string; quantity: number }[] };

const CANDY_CANES = 'PART001';

/** The shipment of the shortage's inbound deliveries that brings <quantity> packs of candy canes. */
function delivery(inbound: Inbound[], quantity: number): string {
  const found = inbound.find((s) => s.lines.some((l) => l.partId === CANDY_CANES && l.quantity === quantity));
  expect(found, `the delivery of ${quantity} packs of candy canes`).toBeTruthy();
  return found!.shipmentId;
}

async function latest(request: APIRequestContext, episodeId: string): Promise<Answer> {
  const answer = await request.get(`api/v1/shortages/${episodeId}/sco-runs/latest`);
  expect(answer.status(), 'the read answers 200').toBe(200);
  expect(answer.headers()['cache-control'], 'kept by no cache').toBe('private, no-store');
  return (await answer.json()) as Answer;
}

test('tries both deliveries in the product and reads the same orders back', async ({ request }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'One run of the base workspace at a time: the desktop project runs it.');
  // The start, the product's queue and run (about 5 to 35 seconds) and the reads.
  test.setTimeout(180_000);
  const episodeId = await candyCanesEpisode(request);
  const shortage = await request.get(`api/v1/shortages/${episodeId}`);
  expect(shortage.status(), 'the shortage route answers').toBe(200);
  const inbound = ((await shortage.json()).evidence.inbound ?? []) as Inbound[];
  const today = delivery(inbound, 117);
  const late = delivery(inbound, 440);

  const headers = (key: string) => ({ 'X-Contrast-Request': '1', 'Idempotency-Key': key, 'Content-Type': 'application/json' });
  const started = await request.post(`api/v1/shortages/${episodeId}/sco-runs`, {
    headers: headers(randomUUID()),
    data: { shipmentIds: [today, late] },
  });
  expect(started.status(), 'the start answers 202').toBe(202);
  const first = (await started.json()) as Answer;
  expect(first.state, 'the run is requested').toBe('requested');
  expect(first.run?.rows.map((r) => r.shipmentId), 'a row per delivery as sent, then neither').toEqual([today, late, null]);

  const again = await request.post(`api/v1/shortages/${episodeId}/sco-runs`, {
    headers: headers(randomUUID()),
    data: { shipmentIds: [late] },
  });
  expect(again.status(), 'a second start while the run is going answers 409').toBe(409);
  const refused = await again.json();
  expect(refused.code, 'run_active').toBe('run_active');
  expect(refused.details.runId, 'naming the run still going').toBe(first.run?.runId);

  let done: Answer = first;
  await expect
    .poll(
      async () => {
        done = await latest(request, episodeId);
        // A run that failed says why, so the message names the cause.
        const failure = (done.run as { failure?: { code: string; text: string } | null } | null)?.failure;
        return failure ? `${done.state}: ${failure.code}, ${failure.text}` : done.state;
      },
      { message: 'the run completes in the product', timeout: 45_000, intervals: [2_000] },
    )
    .toBe('complete');
  const run = done.run!;
  expect(run.runId, 'the run started').toBe(first.run?.runId);
  expect(run.productStatus, "the product's own status").toBe('Complete');
  const row440 = run.rows.find((r) => r.shipmentId === late)!;
  expect([row440.run?.ordersMadeReady, row440.run?.readyOrdersMadeShort], 'the 440 in the run: 104 ready, 9 short').toEqual([
    104, 9,
  ]);
  expect(
    [row440.contrast?.ordersMadeReady, row440.contrast?.readyOrdersMadeShort],
    "the 440 in Contrast's plan: 104 ready, 9 short",
  ).toEqual([104, 9]);
  expect(row440.run?.madeShortOrderIds, 'the same 9 orders made short').toEqual(row440.contrast?.madeShortOrderIds);
  expect(row440.agreement, 'the 440 has the same orders').toBe('same_orders');
  const row117 = run.rows.find((r) => r.shipmentId === today)!;
  expect([row117.run?.ordersMadeReady, row117.run?.readyOrdersMadeShort], 'the 117 in the run: 56 ready, none short').toEqual([
    56, 0,
  ]);
  expect(run.agreement, 'every row has the same orders').toBe('same_orders');
});
