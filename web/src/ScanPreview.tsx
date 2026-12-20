// The preview of the packing list's scan, opened from the link under "Next lot to use" while nothing is released: the
// lot GET /lots/next names first for one unit of the board's example ingredient and the next lot of it that may ship,
// has free units and expires later, each with its code; and two buttons that show what the scan bar answers for each.
// The refusal is the scan bar's own sentence (its answerWords, fed the two lots as a refusal of the server's
// earlier_lot_first would name them), and the later lot is chosen as the server's list of lots to try picks one. The
// preview reads the releases and the next-lot answer the page already asks for, and nothing else: it sends no scan,
// records nothing and changes nothing in the workspace.
import { Alert, Anchor, Button, Group, Modal, Stack, Text } from '@mantine/core';
import { IconAlertTriangle, IconCheck } from '@tabler/icons-react';
import { useState } from 'react';
import { useReleases } from '@/api/hooks';
import type { LotView } from '@/api/types';
import * as W from '@/api/words';
import { useNextLot } from '@/panels/nextlot';
import { expiryDate, shortLot } from '@/panels/nextlot/words';
import { packingListHref } from '@/routes';
import { laterRefused, previewLots, standingRelease } from '@/scanPreviewLots';
import * as P from '@/scanPreviewWords';
import './scanPreview.css';

type Said = { kind: 'taken' | 'refused'; text: string } | null;

function Body({ partId, partName }: { partId: string; partName: string }) {
  const releases = useReleases();
  const next = useNextLot({ part: partId, quantity: 1 });
  const [said, setSaid] = useState<Said>(null);
  const release = standingRelease(releases.data?.items);
  if (release)
    return (
      <Stack gap="sm" align="flex-start">
        <Text size="sm">{P.RELEASED_NOW}</Text>
        <Anchor href={packingListHref(release.releaseId)} data-testid="scan-preview-packing-list">
          {P.OPEN_PACKING_LIST}
        </Anchor>
      </Stack>
    );
  if (next.isError)
    return (
      <Text size="sm" data-testid="scan-preview-error">
        {W.NO_ANSWER}
      </Text>
    );
  if (!next.data)
    return (
      <Text size="sm" c="dimmed" data-testid="scan-preview-loading">
        {P.LOADING}
      </Text>
    );
  const answer = next.data;
  const { use, later } = previewLots(answer);
  const name = answer.partName || partName;
  const refusal = use && later ? laterRefused(use, later, name, answer.context.planningDate) : null;
  return (
    <Stack gap="sm" data-testid="scan-preview-body">
      <Text size="sm">{P.previewLead(name)}</Text>
      {use ? (
        <dl className="scan-preview-lots" aria-label={P.LOTS_LABEL}>
          <LotLine testId="scan-preview-use" term={P.USE_FIRST} lot={use} />
          {later ? <LotLine testId="scan-preview-later" term={P.LATER} lot={later} /> : null}
        </dl>
      ) : null}
      {!use ? <Text size="sm">{P.noLotMayShip(name)}</Text> : null}
      {use && !later ? <Text size="sm">{P.noLaterLot(name)}</Text> : null}
      {use ? (
        <Group gap="xs" role="group" aria-label={P.TRY_GROUP}>
          <Button
            size="xs"
            variant="default"
            onClick={() => setSaid({ kind: 'taken', text: P.rightLotTaken(shortLot(use.lotId)) })}
            data-testid="scan-preview-right"
          >
            {P.SCAN_RIGHT}
          </Button>
          {refusal ? (
            <Button
              size="xs"
              variant="default"
              onClick={() => setSaid({ kind: 'refused', text: refusal })}
              data-testid="scan-preview-later-button"
            >
              {P.SCAN_LATER}
            </Button>
          ) : null}
        </Group>
      ) : null}
      <div role="status" aria-live="polite" aria-atomic="true" data-testid="scan-preview-said">
        {said?.kind === 'taken' ? (
          <Group gap={6} wrap="nowrap" align="flex-start" className="scan-preview-taken">
            <IconCheck size={16} aria-hidden className="scan-preview-mark" />
            <Text size="sm">{said.text}</Text>
          </Group>
        ) : said?.kind === 'refused' ? (
          <Alert
            role="none"
            color="yellow"
            py={1}
            px={8}
            icon={<IconAlertTriangle size={16} aria-hidden />}
            data-testid="scan-preview-refusal"
          >
            <Text size="sm">{said.text}</Text>
          </Alert>
        ) : null}
      </div>
      <Text size="xs" c="dimmed" data-testid="scan-preview-records-nothing">
        {P.RECORDS_NOTHING}
      </Text>
    </Stack>
  );
}

/** One lot of the two: its role, its code as the sheet prints it, and its expiry. */
function LotLine({ testId, term, lot }: { testId: string; term: string; lot: LotView }) {
  return (
    <div className="scan-preview-lot" data-testid={testId}>
      <dt>{term}</dt>
      <dd>
        <span className="scan-preview-code">{P.lotCode(shortLot(lot.lotId))}</span>
        {lot.expiry ? <span className="scan-preview-expiry">{P.expires(expiryDate(lot.expiry))}</span> : null}
      </dd>
    </div>
  );
}

/** The preview in a dialog; its body is drawn, and its answer read, while it is open and never before. */
export function ScanPreview({
  opened,
  onClose,
  partId,
  partName,
}: {
  opened: boolean;
  onClose: () => void;
  partId: string;
  partName: string;
}) {
  // A release that turns up while the preview is open makes the preview's own heading untrue: the dialog says so.
  const released = !!standingRelease(useReleases().data?.items);
  return (
    // The dialog's own title row, not a header element: the page has its own banner, and a second one would be a
    // landmark of the same name.
    <Modal.Root opened={opened} onClose={onClose} size="md" centered returnFocus data-testid="scan-preview">
      <Modal.Overlay />
      <Modal.Content>
        <Modal.Header component="div">
          <Modal.Title className="scan-preview-title" tabIndex={-1} data-autofocus>
            {released ? P.RELEASED_HEADING : P.PREVIEW_HEADING}
          </Modal.Title>
          <Modal.CloseButton aria-label={P.CLOSE} />
        </Modal.Header>
        <Modal.Body>
          <Body partId={partId} partName={partName} />
        </Modal.Body>
      </Modal.Content>
    </Modal.Root>
  );
}
