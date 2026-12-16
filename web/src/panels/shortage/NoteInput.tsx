import { Button, Group, Stack, Text } from '@mantine/core';
import { useRef, useState } from 'react';
import { quantityWithUnit } from '@/api/format';
import type { ShipmentDetail } from '@/api/types';
import {
  PHOTO_MESSAGE,
  PHOTO_REFUSAL,
  PHOTO_SHIPMENT,
  preparedPhoto,
  readNote,
  sampleNote,
  type NoteLine,
} from './deliveryNote';

export function NoteInput({
  shipment,
  onRead,
  onType,
}: {
  shipment: ShipmentDetail;
  onRead(lines: NoteLine[], photo: boolean): void;
  onType(): void;
}) {
  const [error, setError] = useState('');
  const input = useRef<HTMLInputElement>(null);
  const id = shipment.shipment.shipmentId;
  const sample = sampleNote(id);
  const read = (text: string) => {
    try {
      const lines = readNote(text, id, shipment.lines);
      setError('');
      onRead(lines, false);
    } catch (e) {
      setError(e instanceof Error ? e.message : 'The note could not be read.');
    }
  };
  return (
    <Stack gap="xs">
      <Text>Choose how to fill the receipt. Reading fills the form and records nothing.</Text>
      <Group>
        <Button variant="default" onClick={onType}>
          Type it in
        </Button>
        <Button variant="default" onClick={() => input.current?.click()}>
          Read a delivery note (CSV)
        </Button>
        {sample ? (
          <Button variant="default" onClick={() => read(sample)} data-testid="receipt-sample-note">
            Try the sample note
          </Button>
        ) : null}
        {id === PHOTO_SHIPMENT ? (
          <Button
            variant="default"
            onClick={() => {
              setError('');
              onRead(
                preparedPhoto.map((line) => ({ ...line })),
                true,
              );
            }}
          >
            Try the sample photo
          </Button>
        ) : null}
      </Group>
      <input
        ref={input}
        type="file"
        hidden
        aria-label="Delivery note file"
        accept=".csv,text/csv,image/*"
        onChange={async (event) => {
          const file = event.currentTarget.files?.[0];
          event.currentTarget.value = '';
          if (!file) return;
          if (
            file.type.startsWith('image/') ||
            /\.(jpg|jpeg|png|gif|webp|heic|bmp|tiff?)$/i.test(file.name)
          ) {
            setError(PHOTO_REFUSAL);
            return;
          }
          if (!/\.csv$/i.test(file.name)) {
            setError('Choose a CSV delivery note.');
            return;
          }
          if (file.size > 1024 * 1024) {
            setError('Choose a delivery note smaller than one megabyte.');
            return;
          }
          try {
            read(await file.text());
          } catch {
            setError('The note could not be read.');
          }
        }}
      />
      {error ? <Text role="alert">{error}</Text> : null}
    </Stack>
  );
}

/** The sample photo, served with the page; the picture opens whole from its link. */
const PHOTO_URL = `${import.meta.env.BASE_URL}samples/delivery-note-photo.jpg`;

export function NoteReadout({
  lines,
  photo,
  shipment,
}: {
  lines: NoteLine[];
  photo: boolean;
  shipment: ShipmentDetail;
}) {
  return (
    <aside aria-label="Read from the note" className="rc-readout">
      <Text fw={600}>Read from the note</Text>
      {photo ? (
        <>
          <Text size="sm" data-testid="receipt-photo-message">
            {PHOTO_MESSAGE}
          </Text>
          <a href={PHOTO_URL} target="_blank" rel="noopener" className="rc-photo">
            <img src={PHOTO_URL} alt="Sample delivery note for 117 packs of Candy Canes" />
          </a>
        </>
      ) : null}
      {lines.map((line) => (
        <Text key={line.partId} size="sm">
          {line.partId}:{' '}
          {quantityWithUnit(
            line.quantity,
            shipment.lines.find((item) => item.partId === line.partId)!.partName,
          )}
          ; expiry date {line.expiryDate}
        </Text>
      ))}
      <Text size="sm" c="dimmed">
        Review the quantities and expiry dates before seeing what this changes. Nothing has been recorded by
        reading the note.
      </Text>
    </aside>
  );
}
