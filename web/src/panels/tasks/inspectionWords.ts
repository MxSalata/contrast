// The words of an inspection task's form: its one button, Mark inspected, what a press records, and what the form says
// while the product records it, once it is answered, and where it cannot be answered from here.

/** The heading over the button, naming the task the press answers. */
export const answerHeading = (taskId: string) => `Answer task ${taskId} once the stock is inspected`;
/** The one button: it answers the task Done in the product. */
export const MARK_INSPECTED = 'Mark inspected';
/** Beside the button: what a press records, and as whom. */
export const marksDone = (taskId: string) =>
  `Records Done on task ${taskId} in Supply Chain Orchestrator, as the workflow user contrast_sam. It cannot be taken back.`;
/** Under the button: the product's own way to answer the same task. */
export const INBOX_TOO = "It can also be answered in Supply Chain Orchestrator's own Workflow inbox.";
/** From the press until the product holds the answer. */
export const recordingDone = (taskId: string) =>
  `Supply Chain Orchestrator is recording Done on task ${taskId}.`;
/** Once answered Done: when, before the task's answer as the product holds it. */
export const markedAt = (time: string) => `Marked inspected ${time}.`;
/** Where the task cannot be answered from this page, in place of the button. */
export const READ_ONLY_DEMO =
  'Read only on the demo: this task belongs to the installation, not to your demo session.';
export const READ_ONLY_WORKSPACE =
  'Read only in this workspace: this task is answered in the base workspace.';
export const NOBODY_WAITS =
  'Nothing waits for the answer to this task, so it is not answered from here: it stays open in Supply Chain Orchestrator.';
