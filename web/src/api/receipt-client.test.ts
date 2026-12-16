import { afterEach, describe, expect, it, vi } from 'vitest';
import { getShipment, newAction, previewReceipt, recordReceipt } from './client';

afterEach(() => vi.unstubAllGlobals());

const SHIPMENT = 'a91f55ee-528e-43a5-9dfc-97b445ea05e6';
const BODY = {
  shipmentId: SHIPMENT,
  basedOnPlanId: 'pl-1-2',
  lines: [{ partId: 'PART001', quantity: 117, expiryDate: '2028-12-31' }],
};

function capture(status = 200, body: unknown = {}) {
  const seen: Request[] = [];
  const bodies: string[] = [];
  vi.stubGlobal('fetch', async (input: string, init: RequestInit) => {
    seen.push(new Request(new URL(input, 'http://localhost'), init));
    bodies.push(typeof init.body === 'string' ? init.body : '');
    return new Response(JSON.stringify(body), {
      status,
      headers: { 'Content-Type': 'application/json', 'Idempotency-Replayed': 'true' },
    });
  });
  return { seen, bodies };
}

describe('the receipt calls', () => {
  it('reads one shipment by its id, with no change headers', async () => {
    const { seen } = capture(200, { shipment: { shipmentId: SHIPMENT } });
    await getShipment(SHIPMENT);
    expect(new URL(seen[0].url).pathname).toBe(`/contrast/api/v1/shipments/${SHIPMENT}`);
    expect(seen[0].method).toBe('GET');
    expect(seen[0].headers.get('X-Contrast-Request')).toBeNull();
    expect(seen[0].headers.get('Idempotency-Key')).toBeNull();
  });

  it('previews with no key, as a change of the page, and sends the lines as entered', async () => {
    const { seen, bodies } = capture(200, { basis: { planId: 'pl-1-2' } });
    await previewReceipt(BODY);
    expect(new URL(seen[0].url).pathname).toBe('/contrast/api/v1/receipts/preview');
    expect(seen[0].method).toBe('POST');
    expect(seen[0].headers.get('X-Contrast-Request')).toBe('1');
    expect(seen[0].headers.get('Idempotency-Key')).toBeNull();
    expect(JSON.parse(bodies[0])).toEqual(BODY);
  });

  it('records with the action key and the plan the preview ran on, and sends the same key and body again', async () => {
    const { seen, bodies } = capture(201, { planId: 'pl-1-3' });
    const action = newAction();
    const first = await recordReceipt(BODY, action);
    const again = await recordReceipt(BODY, action);
    expect(first.status).toBe(201);
    expect(again.data).toEqual({ planId: 'pl-1-3' });
    expect(new URL(seen[0].url).pathname).toBe('/contrast/api/v1/receipts');
    expect(seen.map((r) => r.headers.get('Idempotency-Key'))).toEqual([
      action.idempotencyKey,
      action.idempotencyKey,
    ]);
    expect(seen[1].headers.get('X-Correlation-Id')).toBe(action.correlationId);
    expect(bodies[0]).toBe(bodies[1]);
    expect(JSON.parse(bodies[0]).basedOnPlanId).toBe('pl-1-2');
  });
});
