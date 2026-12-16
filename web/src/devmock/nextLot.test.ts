import { describe, expect, it } from 'vitest';
import extrasText from '../../../tests/reference/extras.json?raw';
import { createMockApi } from './api';
import { workNextLot } from './nextLot';
import { reference } from './reference';

type Api = ReturnType<typeof createMockApi>;

let keys = 0;
const nextKey = () => `00000000-0000-4000-8000-${String(++keys).padStart(12, '0')}`;

async function send(api: Api, method: string, path: string, body?: unknown, key?: string) {
  const headers: Record<string, string> = {};
  if (method === 'POST') {
    headers['X-Contrast-Request'] = '1';
    headers['Content-Type'] = 'application/json';
    if (key) headers['Idempotency-Key'] = key;
  }
  const r = await api.handle(
    new Request(`http://localhost/contrast/api/v1${path}`, {
      method,
      headers,
      body: body === undefined ? undefined : JSON.stringify(body),
    }),
  );
  return { status: r.status, body: await r.json() };
}

const at = (t: string | null) => (t === null ? null : t.replace(' ', 'T'));
const extras = JSON.parse(extrasText);

describe("the mock's next lot", () => {
  it("answers the judges' guide's case: gingerbread cookies, one unit, shipping on 11 December", async () => {
    const api = createMockApi();
    const r = await send(api, 'GET', '/lots/next?part=PART004&quantity=1&shipDate=2026-12-11');
    expect(r.status).toBe(200);
    expect(r.body.result).toBe('covered');
    expect(r.body.partName).toBe('Gingerbread Cookies (10 ct)');
    // The lot, its expiry, the free units and the lots passed over are the reference's for the same call (the lot that
    // expires on the boundary day is passed over when the last day is too soon, as a start reads it by default).
    const e = extras.lotExamples.find(
      (x: {
        label: string;
        example: { partId: string; quantity: number; requestedShipDate: string | null };
      }) =>
        x.label === 'friday' &&
        x.example.partId === 'PART004' &&
        x.example.quantity === 1 &&
        x.example.requestedShipDate === null,
    ).example;
    expect(r.body.lot.lotId).toBe(e.lot.lotId);
    expect(r.body.lot.expiry).toBe(at(e.lot.expiry));
    expect(r.body.freeEligibleUnits).toBe(e.freeEligibleUnits);
    expect(r.body.boundary).toBe('2027-01-01');
    expect(r.body.skipped.map((l: { status: string }) => l.status)).toEqual(
      e.skipped.map((l: { status: string }) => l.status),
    );
    expect(r.body.context.planId).toBeTruthy();
  });

  it("answers each of the reference's Friday requests with the reference's own answer, by key", async () => {
    const api = createMockApi();
    const worked = extras.lotExamples.filter((x: { label: string }) => x.label === 'friday');
    expect(worked.length).toBeGreaterThan(10);
    for (const { example: e } of worked) {
      const ship = e.requestedShipDate ? `&shipDate=${e.requestedShipDate}` : '';
      const r = await send(api, 'GET', `/lots/next?part=${e.partId}&quantity=${e.quantity}${ship}`);
      expect(r.status).toBe(200);
      expect(r.body.result).toBe(e.result);
      expect(r.body.lot?.lotId ?? null).toBe(e.lot?.lotId ?? null);
      expect(r.body.freeEligibleUnits).toBe(e.freeEligibleUnits);
      expect(r.body.shortfall).toBe(e.shortfall);
      expect(r.body.picks.map((k: { lotId: string; quantity: number }) => [k.lotId, k.quantity])).toEqual(
        e.picks.map((k: { lotId: string; quantity: number }) => [k.lotId, k.quantity]),
      );
      expect(r.body.skipped.map((l: { lotId: string }) => l.lotId)).toEqual(
        e.skipped.map((l: { lotId: string }) => l.lotId),
      );
      expect(r.body.shipDateRaised).toBe(e.requestedShipDate !== null && e.requestedShipDate < '2026-12-11');
    }
  });

  it("works out a request as the reference does: every Friday example again from the ingredient's lots", () => {
    const ref = reference();
    for (const e of ref.lotExamples) {
      const lots = ref.partLots.get(e.partId);
      expect(lots).toBeDefined();
      const w = workNextLot(
        lots!,
        ref.planningDate,
        ref.shelfLifeDays,
        new Map(),
        e.partId,
        e.quantity,
        e.shipDateForPlanning,
        // The reference reads the last day as a start does by default: too soon.
        true,
      );
      expect(w.boundary).toBe(e.boundary);
      expect(w.result).toBe(e.result);
      expect(w.freeEligibleUnits).toBe(e.freeEligibleUnits);
      expect(w.picks).toEqual(e.picks);
      expect(w.candidates.map((l) => [l.lotId, l.status, l.freeQuantity, l.pickedQuantity])).toEqual(
        e.candidates.map((l) => [l.lotId, l.status, l.freeQuantity, l.pickedQuantity]),
      );
      expect(w.skipped.map((l) => [l.lotId, l.status])).toEqual(e.skipped.map((l) => [l.lotId, l.status]));
    }
  });

  it('answers what is left after the release of the orders due now, as the reference does', async () => {
    const api = createMockApi();
    const p = await send(api, 'POST', '/releases/preview', { selection: 'due_now' });
    const a = await send(api, 'POST', '/releases', { previewToken: p.body.previewToken }, nextKey());
    expect(a.status).toBe(201);
    const after = extras.lotExamples.filter((x: { label: string }) => x.label === 'afterReleaseOfDueNow');
    expect(after).toHaveLength(2);
    for (const { example: e } of after) {
      const r = await send(api, 'GET', `/lots/next?part=${e.partId}&quantity=${e.quantity}`);
      expect(r.body.result).toBe(e.result);
      expect(r.body.freeEligibleUnits).toBe(e.freeEligibleUnits);
      expect(r.body.picks.map((k: { lotId: string; quantity: number }) => [k.lotId, k.quantity])).toEqual(
        e.picks.map((k: { lotId: string; quantity: number }) => [k.lotId, k.quantity]),
      );
      expect(
        r.body.skipped.map((l: { lotId: string; status: string; expiry: string }) => [
          l.lotId,
          l.status,
          l.expiry,
        ]),
      ).toEqual(
        e.skipped.map((l: { lotId: string; status: string; expiry: string }) => [
          l.lotId,
          l.status,
          at(l.expiry),
        ]),
      );
    }
  });

  it('refuses an ingredient it does not know, and says so for one whose lots it does not list', async () => {
    const api = createMockApi();
    expect((await send(api, 'GET', '/lots/next?part=PART999&quantity=1')).status).toBe(404);
    const unlisted = reference().parts.find((p) => !reference().partLots.has(p.part))!;
    const r = await send(api, 'GET', `/lots/next?part=${unlisted.part}&quantity=1`);
    expect(r.status).toBe(404);
    expect(r.body.message).toBe('The development data lists no lots for this part.');
    expect((await send(api, 'GET', '/lots/next?part=PART004&quantity=0')).status).toBe(400);
  });

  it('gives the sixteen ingredients with the workspace', async () => {
    const r = await send(createMockApi(), 'GET', '/workspace');
    expect(r.body.parts).toHaveLength(16);
    expect(r.body.parts[0]).toEqual({ partId: 'PART001', partName: 'Candy Canes (12 ct)' });
  });
});
