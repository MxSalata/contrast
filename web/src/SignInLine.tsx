// The one short line under a link that opens one of Supply Chain Orchestrator's own pages. Those pages ask for the
// product's own sign-in, which the board never needs, so the line says so before the press and names the account and
// where its password is found. The link names the line as its description, so a screen reader hears it with the link.
// On a local install the workspace's answer carries the dashboard's read-only sign-in: the line then names the user
// and gives the password beside it, hidden until Show, with Copy, so the dashboard is one press away. It carries the
// worklist's own sign-in too, a user limited to the worklist: under a link that opens the worklist the line names that
// user, and "Show the sign-in" beside it unfolds the password the same way. The product keeps that sign-in in the
// browser until Logout and its other pages refuse that user, so the unfolded line says how to reach them. Links of the
// product's pages are offered on an installation only; the hosted demo offers none, so it shows no line.
import { Button, Code, Group, Text } from '@mantine/core';
import { IconChevronDown } from '@tabler/icons-react';
import { useId, useState } from 'react';
import { useWorkspaceInfo } from '@/api/hooks';
import * as W from '@/api/words';
import { HIDE_SIGN_IN, SHOW_SIGN_IN } from '@/contestTasksWords';
import { WORKLIST_OTHER_PAGES, worklistSignInAs, worklistSignInWith } from '@/signInWords';

export type ProductAccount = 'administrator' | 'viewer' | 'worklist';

/** The dashboard's read-only sign-in, as GET /workspace gives it on a local install. */
export interface ViewerSignIn {
  userName: string;
  password: string;
}

export function SignInLine({
  id,
  account,
  testId,
  signIn,
}: {
  id: string;
  account: ProductAccount;
  testId: string;
  /**
   * The viewer's sign-in, when the workspace's answer carries it. For the worklist it is read from the workspace's
   * answer when it is not given.
   */
  signIn?: ViewerSignIn | null;
}) {
  if (account === 'viewer' && signIn)
    return (
      <ViewerLine id={id} testId={testId} signIn={signIn} words={W.signInAsViewerWith(signIn.userName)} />
    );
  if (account === 'worklist')
    return signIn === undefined ? (
      <WorklistFromAnswer id={id} testId={testId} />
    ) : (
      <WorklistLine id={id} testId={testId} signIn={signIn} />
    );
  return <AdministratorLine id={id} testId={testId} account={account} />;
}

/** The line that names the account and where its password is found, with no password beside it. */
function AdministratorLine({ id, testId, account }: { id: string; testId: string; account: ProductAccount }) {
  return (
    <Text
      component="span"
      size="xs"
      c="dimmed"
      display="block"
      id={id}
      data-testid={testId}
      className="app-sign-in"
    >
      {account === 'viewer' ? W.SIGN_IN_AS_VIEWER : W.SIGN_IN_AS_ADMINISTRATOR}
    </Text>
  );
}

/** The worklist's line with the sign-in the workspace's answer gives, if it gives one. */
function WorklistFromAnswer({ id, testId }: { id: string; testId: string }) {
  const info = useWorkspaceInfo();
  const signIn = info.data?.worklistSignIn ?? null;
  return <WorklistLine id={id} testId={testId} signIn={signIn} />;
}

/**
 * Under a link that opens the worklist: the user limited to the worklist, named in the link's description, and "Show
 * the sign-in", which unfolds its password with Show and Copy. Where the answer gives no such sign-in, the
 * administrator's line, as for the product's other pages.
 */
function WorklistLine({ id, testId, signIn }: { id: string; testId: string; signIn: ViewerSignIn | null }) {
  const box = useId();
  const [open, setOpen] = useState(false);
  if (!signIn) return <AdministratorLine id={id} testId={testId} account="administrator" />;
  return (
    <span className="app-sign-in app-sign-in-worklist" data-testid={testId}>
      <Text component="span" size="xs" c="dimmed" display="block" id={id}>
        {worklistSignInAs(signIn.userName)}
      </Text>
      <Button
        size="compact-xs"
        variant="subtle"
        color="gray"
        className="app-sign-in-toggle"
        aria-expanded={open}
        aria-controls={box}
        rightSection={<IconChevronDown size={12} aria-hidden className="app-sign-in-chevron" />}
        onClick={() => setOpen((o) => !o)}
        data-testid={`${testId}-toggle`}
      >
        {open ? HIDE_SIGN_IN : SHOW_SIGN_IN}
      </Button>
      <span id={box} className="app-sign-in-box">
        {open ? (
          <>
            <ViewerLine
              testId={`${testId}-open`}
              signIn={signIn}
              words={worklistSignInWith(signIn.userName)}
              inline
            />
            <Text component="span" size="xs" c="dimmed" display="block" data-testid={`${testId}-other-pages`}>
              {WORKLIST_OTHER_PAGES}
            </Text>
          </>
        ) : null}
      </span>
    </span>
  );
}

/**
 * The user name and the password, hidden until Show; Copy puts the password on the clipboard. `inline` draws it in
 * spans only, for a line that stands inside a sentence's paragraph.
 */
function ViewerLine({
  id,
  testId,
  signIn,
  words,
  inline = false,
}: {
  id?: string;
  testId: string;
  signIn: ViewerSignIn;
  words: string;
  inline?: boolean;
}) {
  const [shown, setShown] = useState(false);
  const [copied, setCopied] = useState<'no' | 'yes' | 'failed'>('no');
  const copy = async () => {
    try {
      await navigator.clipboard.writeText(signIn.password);
      setCopied('yes');
    } catch {
      // A browser that refuses the clipboard: the password is shown, to be selected and copied by hand.
      setShown(true);
      setCopied('failed');
    }
  };
  return (
    <span className="app-sign-in app-sign-in-viewer" data-testid={testId}>
      <Text component="span" size="xs" c="dimmed" display="block" id={id}>
        {words}
      </Text>
      <Group
        gap={6}
        wrap="wrap"
        className="app-sign-in-password"
        {...(inline ? { component: 'span' as const } : {})}
      >
        <Code data-testid={`${testId}-password`} aria-label={shown ? undefined : W.PASSWORD_HIDDEN}>
          {shown ? signIn.password : W.PASSWORD_DOTS}
        </Code>
        <Button
          size="compact-xs"
          variant="default"
          aria-pressed={shown}
          aria-label={shown ? W.HIDE_PASSWORD : W.SHOW_PASSWORD}
          onClick={() => setShown((s) => !s)}
        >
          {shown ? W.HIDE : W.SHOW}
        </Button>
        <Button size="compact-xs" variant="default" aria-label={W.COPY_PASSWORD} onClick={() => void copy()}>
          {W.COPY}
        </Button>
        <Text component="span" size="xs" c="dimmed" role="status" data-testid={`${testId}-copied`}>
          {copied === 'yes' ? W.COPIED : copied === 'failed' ? W.COPY_BY_HAND : ''}
        </Text>
      </Group>
    </span>
  );
}
