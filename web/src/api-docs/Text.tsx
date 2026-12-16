// A description's words on the page: plain text in its paragraphs, never Markdown.
import { paragraphsOf } from './present';

/** One paragraph as plain text; a first word that ends in a colon ("Changes:", "Undo:") is shown as its label. */
export function Paragraph({ text, className = 'text' }: { text: string; className?: string }) {
  const label = /^([A-Z][A-Za-z]*):\s/.exec(text);
  return (
    <p className={className}>
      {label ? (
        <>
          <strong className="label">{label[1]}:</strong> {text.slice(label[0].length)}
        </>
      ) : (
        text
      )}
    </p>
  );
}

/** A description as its paragraphs. */
export function Paragraphs({ text }: { text: string | undefined }) {
  return (
    <>
      {paragraphsOf(text).map((p, i) => (
        <Paragraph key={i} text={p} />
      ))}
    </>
  );
}
