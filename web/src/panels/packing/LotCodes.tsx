// The lot codes of a release, at the end of its packing list: one QR code for each lot the release takes, holding the
// code a scanner sends (the release, the ingredient and the lot, separated by spaces), and the codes of lots a scan of
// this list refuses, from the release's picks. Folded on screen; on paper, a page of its own after the sheet.
import { Button, Text } from '@mantine/core';
import { IconChevronDown, IconChevronRight } from '@tabler/icons-react';
import { useEffect, useId, useState } from 'react';
import { usePicks, type PickTry } from '@/api/picks';
import type { Release } from '@/api/types';
import { shortId } from './manifest';
import type { QrDrawing } from './qr';
import * as S from './scanWords';

/** One lot to draw: its code, the lot as the sheet prints it, the ingredient, and why its scan is refused, if it is. */
export type LotCode = {
  code: string;
  lotId: string;
  partId: string;
  partName: string;
  refused: PickTry['reason'] | null;
};

/** Each lot the release takes, once, in the order its first line comes in the queue. */
export function lotCodes(release: Release): LotCode[] {
  const names = new Map(release.perPart.map((p) => [p.partId, p.partName]));
  const seen = new Map<string, LotCode>();
  for (const o of [...(release.orders ?? [])].sort((a, b) => a.position - b.position))
    for (const k of o.picks)
      if (!seen.has(k.lotId))
        seen.set(k.lotId, {
          code: `${release.releaseId} ${k.partId} ${k.lotId}`,
          lotId: k.lotId,
          partId: k.partId,
          partName: names.get(k.partId) ?? k.partId,
          refused: null,
        });
  return [...seen.values()];
}

type Draw = (text: string) => QrDrawing;

export function LotCodes({ release }: { release: Release }) {
  const [open, setOpen] = useState(false);
  const [draw, setDraw] = useState<Draw | null>(null);
  const picks = usePicks(release.releaseId);
  const body = useId();
  // The library comes with the packing page, never with the first screen; the codes are drawn for paper even while
  // the section is folded on screen.
  useEffect(() => {
    let live = true;
    void import('./qr').then((m) => {
      if (live) setDraw(() => m.drawQr);
    });
    return () => {
      live = false;
    };
  }, []);
  const lots = lotCodes(release);
  const tries: LotCode[] = (picks.data?.tryRefused ?? []).map((t) => ({
    code: t.code,
    lotId: t.lotId,
    partId: t.partId,
    partName: t.partName,
    refused: t.reason,
  }));
  return (
    <section className="packing-codes" data-open={open} aria-label={S.CODES_TITLE} data-testid="lot-codes">
      <Button
        variant="subtle"
        size="compact-sm"
        className="packing-noprint packing-codes-toggle"
        leftSection={
          open ? <IconChevronDown size={16} aria-hidden /> : <IconChevronRight size={16} aria-hidden />
        }
        aria-expanded={open}
        aria-controls={body}
        onClick={() => setOpen((o) => !o)}
        data-testid="lot-codes-toggle"
      >
        {S.codesToggle(lots.length)}
      </Button>
      <div id={body} className="packing-codes-body">
        <h3 className="packing-codes-title packing-print-only">{S.CODES_TITLE}</h3>
        <Text size="sm" className="packing-codes-lead" data-testid="lot-codes-lead">
          {S.CODES_LEAD} <strong>{S.LABEL}</strong> {S.CODES_LEAD_END}
        </Text>
        <Tiles lots={lots} draw={draw} releaseId={release.releaseId} />
        {tries.length > 0 ? (
          <>
            <Text size="sm" className="packing-codes-lead" data-testid="lot-codes-try">
              {S.codesTry(tries.length)}
            </Text>
            <Tiles lots={tries} draw={draw} releaseId={release.releaseId} />
          </>
        ) : null}
      </div>
    </section>
  );
}

function Tiles({ lots, draw, releaseId }: { lots: LotCode[]; draw: Draw | null; releaseId: string }) {
  return (
    <ul className="packing-codes-grid">
      {lots.map((l) => (
        <li key={l.code} className="packing-code" data-testid="lot-code" data-code={l.code}>
          {draw ? <Qr drawing={draw(l.code)} lot={shortId(l.lotId)} /> : <span className="packing-qr" />}
          <span className="packing-lot packing-code-lot">{shortId(l.lotId)}</span>
          <span className="packing-code-ingredient">{l.partName}</span>
          <span className="packing-code-note">
            {l.refused ? S.codeRefused(l.refused) : S.codeRelease(releaseId)}
          </span>
        </li>
      ))}
    </ul>
  );
}

/** One code: dark modules on a light ground in both schemes and on paper, as a scanner reads it. */
function Qr({ drawing, lot }: { drawing: QrDrawing; lot: string }) {
  return (
    <svg
      className="packing-qr"
      viewBox={`0 0 ${drawing.size} ${drawing.size}`}
      role="img"
      aria-label={S.qrLabel(lot)}
      shapeRendering="crispEdges"
      data-testid="lot-qr"
    >
      <rect width={drawing.size} height={drawing.size} fill="#fff" />
      <path d={drawing.path} fill="#000" />
    </svg>
  );
}
