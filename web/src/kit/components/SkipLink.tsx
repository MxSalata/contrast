import './components.css';

/** The id of the main content, which the skip link moves the focus to. The shell puts it on its main element. */
export const MAIN_ID = 'main-content';

/**
 * "Skip to content", the first stop of the keyboard on every page, so a keyboard user does not tab through the header
 * and the whole navigation first. Off screen until it has the focus. The router may use the URL's hash, so the link
 * moves the focus itself rather than following its href; the target needs `tabIndex={-1}`.
 */
export function SkipLink({ target = MAIN_ID }: { target?: string }) {
  return (
    <a
      href={`#${target}`}
      className="kit-skip-link"
      onClick={(e) => {
        e.preventDefault();
        document.getElementById(target)?.focus();
      }}
    >
      Skip to content
    </a>
  );
}
