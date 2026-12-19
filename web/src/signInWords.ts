// The words of the worklist's own sign-in: under a link that opens the product's worklist on a local install, whose
// answer gives the worklist's user and its password. The user is limited to the worklist, which lists the open tasks.

/** Under the worklist's link, before the sign-in is shown: the link's description. */
export const worklistSignInAs = (userName: string) =>
  `Opens the product's sign-in page: sign in as ${userName}, a user limited to the worklist, which lists the open tasks.`;
/** With the sign-in shown, beside the password. */
export const worklistSignInWith = (userName: string) =>
  `The worklist asks you to sign in: user ${userName}, with this password.`;
/** With the sign-in shown, under the password: the product's other pages refuse that user or ask again, and the way to them. */
export const WORKLIST_OTHER_PAGES =
  "The product's other pages refuse this user or ask for another sign-in: press Logout at the top of the worklist, then sign in as SuperUser.";
