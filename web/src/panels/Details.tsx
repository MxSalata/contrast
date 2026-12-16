// The identifiers behind a sentence a person reads after an act: an issue's uid, a receipt's or a plan's id, a
// release's id. The sentence says what happened in words; whoever checks it against the product or the API opens
// "Details" under it and finds each identifier there, unchanged.
import './details.css';

/** The disclosure's own word. */
export const DETAILS = 'Details';

export function Details({ lines, testId }: { lines: string[]; testId?: string }) {
  if (lines.length === 0) return null;
  return (
    <details className="id-details" data-testid={testId}>
      <summary>{DETAILS}</summary>
      <ul className="id-details-list">
        {lines.map((line) => (
          <li key={line}>{line}</li>
        ))}
      </ul>
    </details>
  );
}
