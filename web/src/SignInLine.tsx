// The one short line under a link that opens one of Supply Chain Orchestrator's own pages. Those pages ask for the
// product's own sign-in, which the board never needs, so the line says so before the press and names the account and
// where its password is found. The link names the line as its description, so a screen reader hears it with the link.
// On a local install the workspace's answer carries the dashboard's read-only sign-in: the line then names the user
// and gives the password beside it, hidden until Show, with Copy, so the dashboard is one press away. Links of the
// product's pages are offered on an installation only; the hosted demo offers none, so it shows no line.
import { Button, Code, Group, Text } from '@mantine/core';
import { useState } from 'react';
import * as W from '@/api/words';

export type ProductAccount = 'administrator' | 'viewer';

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
  /** The viewer's sign-in, when the workspace's answer carries it. */
  signIn?: ViewerSignIn | null;
}) {
  if (account === 'viewer' && signIn) return <ViewerLine id={id} testId={testId} signIn={signIn} />;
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

/** The user name and the password, hidden until Show; Copy puts the password on the clipboard. */
function ViewerLine({ id, testId, signIn }: { id: string; testId: string; signIn: ViewerSignIn }) {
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
        {W.signInAsViewerWith(signIn.userName)}
      </Text>
      <Group gap={6} wrap="wrap" className="app-sign-in-password">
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
