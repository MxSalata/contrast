import { Text } from '@mantine/core';
import { useRef } from 'react';
import { useShortageInBackground } from '@/api/hooks';
import {
  type LinePiece,
  leadAlone,
  lineText,
  oneDelivery,
  plainForms,
  twoDeliveries,
} from '@/panels/board/firstLine';
import { useOneLineOf } from '@/panels/board/oneLine';

/**
 * The second line under a shortage on the board (the page's body size on a laptop-wide window, smaller below). Its
 * room is kept from the first paint, so nothing under it moves when the shortage's answer arrives; the board never
 * waits for that answer, which is read in the background.
 * The line stays empty until both the shortage's answer and the board's count of open orders are in. It says in words
 * what each delivery frees and the ready orders it loses, the one the board leads with first and then the late
 * shipment ("Today's 117 packs free 56 orders, none lost. The late 440 free 104, but lose 9 ready orders."), in a
 * secondary grey darker than the page's dimmed text, with its cost ("lose 9 ready orders") in weight 700 in the short
 * state's colour; the nets stay on the shortage view's tiles. Of its forms it
 * shows the first that keeps to one line: those words, the same in fewer words, then the figures alone (both
 * deliveries, then the one the board leads with). `actionNamed`: whether the board's line above names the action, so
 * the figures alone may call the first delivery the recommendation. `waitForAct`: while the advice is still being
 * worked out, the line stays empty in its kept room, so what a delivery costs never shows before the act it weighs.
 */
export function ShortageTrade({
  episodeId,
  openOrders,
  actionNamed = false,
  waitForAct = false,
}: {
  episodeId: string;
  openOrders: number | null;
  actionNamed?: boolean;
  waitForAct?: boolean;
}) {
  const q = useShortageInBackground(episodeId);
  const read = q.data && openOrders !== null && !waitForAct ? q.data : null;
  const two = read ? twoDeliveries(read, actionNamed) : null;
  const one = read ? oneDelivery(read, actionNamed) : null;
  const plain = read ? plainForms(read) : { both: false, forms: [] };
  const figures = (two ? [two, read ? leadAlone(read, actionNamed) : null] : [one]).filter(
    (f): f is string => !!f,
  );
  const forms: LinePiece[][] = [...plain.forms, ...figures.map((text) => [{ text }])];
  const box = useRef<HTMLParagraphElement>(null);
  // Each form measured as it is drawn: its cost in weight 700.
  const index = useOneLineOf(
    box,
    forms.map((f) =>
      f.map((p) => (p.lost ? { text: p.text, weight: 700, className: 'app-act' } : { text: p.text })),
    ),
  );
  const shown = forms[index] ?? null;
  const inWords = index < plain.forms.length;
  // Which deliveries the shown form gives: both, or the one the board leads with alone (the figures' shortest form).
  const lines = !shown
    ? undefined
    : inWords
      ? plain.both
        ? 'both'
        : undefined
      : two
        ? lineText(shown) === two
          ? 'both'
          : 'recommended'
        : undefined;
  return (
    <Text
      ref={box}
      className="app-shortage-trade"
      data-testid={`shortage-trade-${episodeId}`}
      data-lines={lines}
      data-form={shown ? (inWords ? 'words' : 'figures') : undefined}
      data-state={shown ? 'shown' : read ? 'none' : 'waiting'}
    >
      {shown
        ? shown.map((p, i) =>
            p.lost ? (
              // The cost, "lose 9 ready orders", in the short state's colour and weight 700, with no icon.
              <span
                key={i}
                className="app-shortage-lost app-act"
                data-state="short"
                data-testid="shortage-trade-lost"
                style={{ color: 'var(--kit-state-short-text)', fontWeight: 700 }}
              >
                {p.text}
              </span>
            ) : (
              p.text
            ),
          )
        : ''}
    </Text>
  );
}
