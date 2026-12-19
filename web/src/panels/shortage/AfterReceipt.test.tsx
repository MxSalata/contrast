import { QueryClientProvider } from '@tanstack/react-query';
import { screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { getShortage } from '@/api/client';
import { daysBetween } from '@/api/format';
import { createQueryClient } from '@/api/hooks';
import type { InboundView, ShortageDetail } from '@/api/types';
import * as W from '@/api/words';
import { mockApi } from '@/devmock/testing';
import { renderUi } from '@/test/render';
import { sameShipmentDock, sameShipmentSupplier } from './afterWords';
import { DecisionArea } from './DecisionArea';

const ui = (node: React.ReactNode) => (
  <QueryClientProvider client={createQueryClient()}>{node}</QueryClientProvider>
);

/** The options of the supplied shortage, with one option moved onto another option's shipment. */
function moved(d: ShortageDetail, from: 'ask_dock' | 'chase_supplier', onto: 'ask_dock' | 'chase_supplier') {
  const issue = d.shortage.decisionIssue!;
  const target = issue.options.find((o) => o.optionId === onto)!.shipmentId;
  return {
    ...d,
    shortage: {
      ...d.shortage,
      decisionIssue: {
        ...issue,
        options: issue.options.map((o) => (o.optionId === from ? { ...o, shipmentId: target } : o)),
      },
    },
  };
}

const shipOf = (d: ShortageDetail, optionId: string): InboundView => {
  const id = d.shortage.decisionIssue!.options.find((o) => o.optionId === optionId)!.shipmentId;
  return d.evidence.inbound.find((s) => s.shipmentId === id)!;
};

const NEW_FORMS = /may already be at the dock|If not at the dock/;

describe('two options about one shipment', () => {
  it('after a receipt leaves the late shipment on both cards, the dock card says it may be in, the chase card asks for a date', async () => {
    mockApi();
    // On the supplied data the dock is asked about today's shipment and the supplier chased about the late one; after a
    // receipt of today's, both name the late one: here the dock card is moved onto it.
    const d = moved(await getShortage('se-1-PART001-1'), 'ask_dock', 'chase_supplier');
    const ship = shipOf(d, 'ask_dock');
    expect(ship.pastCommitted).toBe(true);
    expect(shipOf(d, 'chase_supplier').shipmentId).toBe(ship.shipmentId);
    renderUi(ui(<DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} />));

    // Built from the answer: how late the shipment is, and the supplier's on-time share where it is given.
    const late = daysBetween(ship.committed, d.context.planningDate);
    expect(late).toBeGreaterThan(0);
    const dock = sameShipmentDock(W.daysLate(late).replace(/^./, (c) => c.toUpperCase()));
    const tenths = ship.supplierRecord?.onTimeCommitted?.tenths ?? null;
    const chase = sameShipmentSupplier(tenths === null ? null : Math.round(tenths / 10));
    expect(screen.getByTestId('option-dates-ask_dock').textContent).toBe(dock);
    expect(screen.getByTestId('option-dates-chase_supplier').textContent).toBe(chase);
    expect(dock).toMatch(/^\d+ days? late: may already be at the dock$/);
    expect(chase).toMatch(/^If not at the dock: ask for a date( · \d+% on time)?$/);
    // Each line is in its card's description, so a screen reader hears what differs.
    expect(screen.getByRole('radio', { name: /^A / })).toHaveAccessibleDescription(
      expect.stringContaining(dock),
    );
    expect(screen.getByRole('radio', { name: /^B / })).toHaveAccessibleDescription(
      expect.stringContaining(chase),
    );
  });

  it('with two shipments, as before a receipt, both cards keep their dates', async () => {
    mockApi();
    const d = await getShortage('se-1-PART001-1');
    expect(shipOf(d, 'ask_dock').shipmentId).not.toBe(shipOf(d, 'chase_supplier').shipmentId);
    renderUi(ui(<DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} />));
    for (const id of ['ask_dock', 'chase_supplier']) {
      const line = screen.getByTestId(`option-dates-${id}`);
      expect(line).not.toHaveTextContent(NEW_FORMS);
      expect(line).toHaveTextContent(/^(Expected|Promised|\d+ days? late)/);
    }
  });

  it('keep their dates where the one shipment is expected only after the planning date, as it cannot be in yet', async () => {
    mockApi();
    const supplied = moved(await getShortage('se-1-PART001-1'), 'chase_supplier', 'ask_dock');
    const today = shipOf(supplied, 'ask_dock');
    const twoDaysOn = new Date(`${supplied.context.planningDate}T00:00:00Z`);
    twoDaysOn.setUTCDate(twoDaysOn.getUTCDate() + 2);
    const later = twoDaysOn.toISOString().slice(0, 10);
    expect(daysBetween(later, supplied.context.planningDate)).toBe(-2);
    const d = {
      ...supplied,
      evidence: {
        ...supplied.evidence,
        inbound: supplied.evidence.inbound.map((s) =>
          s.shipmentId === today.shipmentId
            ? { ...s, eta: `${later}T09:00:00Z`, committed: `${later}T09:00:00Z`, pastCommitted: false }
            : s,
        ),
      },
    };
    renderUi(ui(<DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} />));
    for (const id of ['ask_dock', 'chase_supplier'])
      expect(screen.getByTestId(`option-dates-${id}`)).not.toHaveTextContent(NEW_FORMS);
  });

  it('keep their dates where one of the two is not open, so one card never changes without the other', async () => {
    mockApi();
    const both = moved(await getShortage('se-1-PART001-1'), 'ask_dock', 'chase_supplier');
    const issue = both.shortage.decisionIssue!;
    const d = {
      ...both,
      shortage: {
        ...both.shortage,
        decisionIssue: {
          ...issue,
          options: issue.options.map((o) => (o.optionId === 'chase_supplier' ? { ...o, legal: false } : o)),
        },
      },
    };
    renderUi(ui(<DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} />));
    for (const id of ['ask_dock', 'chase_supplier'])
      expect(screen.getByTestId(`option-dates-${id}`)).not.toHaveTextContent(NEW_FORMS);
  });
});
