// The task the reader last opened from the list. Back on the list, the focus returns to that task's row rather than to
// the top, so a keyboard user carries on where they were; leaving for the board forgets it.
let lastOpened: string | null = null;

export const rememberOpened = (taskId: string) => {
  lastOpened = taskId;
};
export const forgetOpened = () => {
  lastOpened = null;
};
export const openedTask = () => lastOpened;
