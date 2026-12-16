// Copies a text for the reader: through the browser's clipboard where the page may use it (a secure address), else
// through a selection in a field made for the moment, which works on a plain http address too.

/** Copies `text`; true when the browser took it. */
export async function copyText(text: string): Promise<boolean> {
  try {
    if (navigator.clipboard?.writeText) {
      await navigator.clipboard.writeText(text);
      return true;
    }
  } catch {
    /* the selection below is tried next */
  }
  try {
    const area = document.createElement('textarea');
    area.value = text;
    area.readOnly = true;
    area.className = 'sr-only';
    document.body.appendChild(area);
    area.select();
    const taken = document.execCommand('copy');
    area.remove();
    return taken;
  } catch {
    return false;
  }
}
