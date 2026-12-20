// The dashboard's cell at the end of the strip, and the picture's own view. On an installation the link opens the IRIS
// BI dashboard in a new tab. On the demo, which has no BI to open, the cell shows a picture of the dashboard and says it
// is one; a build without the picture, or a picture that fails to load, draws no cell at all, never a broken image.
import { Anchor, Group, Image, Modal, Stack, Text } from '@mantine/core';
import { IconExternalLink } from '@tabler/icons-react';
import { WindowClose } from '@/kit/components/WindowClose';
import { useId, useState } from 'react';
import { Link } from 'react-router';
import type { DashboardTarget } from './boardFigures';
import { dashboardPictureUrl } from './picture';
import { SignInLine, type ViewerSignIn } from '@/SignInLine';
import * as W from '@/api/words';
import * as S from './words';

export function DashboardCell({
  target,
  signIn,
}: {
  target: DashboardTarget | null;
  /** The dashboard's read-only sign-in, shown under the link when the workspace's answer carries it. */
  signIn?: ViewerSignIn | null;
}) {
  const [broken, setBroken] = useState(false);
  const signInId = useId();
  if (!target) return null;
  if (target.kind === 'bi')
    return (
      <div className="strip-bi">
        <Anchor
          href={target.href}
          target="_blank"
          rel="noopener"
          size="sm"
          data-testid="open-bi-dashboard"
          data-kit-tour="dashboard"
          aria-describedby={signInId}
        >
          {S.DASHBOARD}
          <IconExternalLink size={13} aria-hidden className="strip-link-icon" />
        </Anchor>
        {signIn ? (
          // The user and the password are shown once, under Contest tasks: this line says where.
          <Text
            component="span"
            size="xs"
            c="dimmed"
            display="block"
            id={signInId}
            data-testid="open-bi-dashboard-sign-in"
            className="app-sign-in"
          >
            {W.SIGN_IN_UNDER_TASKS}
          </Text>
        ) : (
          <SignInLine id={signInId} account="viewer" testId="open-bi-dashboard-sign-in" />
        )}
      </div>
    );
  if (broken) return null;
  return (
    <div className="strip-bi strip-bi-picture">
      <Anchor
        component={Link}
        to="/dashboard"
        className="strip-picture-link"
        data-testid="bi-dashboard-picture"
        data-kit-tour="dashboard"
      >
        <img src={dashboardPictureUrl()} alt={S.PICTURE_ALT} onError={() => setBroken(true)} />
        <span className="strip-picture-caption">{S.PICTURE_CAPTION}</span>
      </Anchor>
    </div>
  );
}

/** The picture whole, in a dialog of its own, said to be a picture. */
export function DashboardPicture({ opened, onClose }: { opened: boolean; onClose(): void }) {
  return (
    <Modal
      opened={opened}
      onClose={onClose}
      title={S.PICTURE_TITLE}
      withCloseButton={false}
      size="min(1180px, calc(100vw - 32px))"
      centered
      returnFocus
      // A view to read, with no form in it: a press on the dimmed page closes it by its own Close.
      closeOnClickOutside
      data-testid="dashboard-picture"
    >
      <Stack gap="sm">
        {/* The whole picture and its Close stay inside the screen, however tall the picture is. */}
        <Image
          src={dashboardPictureUrl()}
          alt={S.PICTURE_ALT}
          radius="sm"
          fit="contain"
          mah="calc(100dvh - 200px)"
        />
        <Group justify="space-between" wrap="nowrap">
          <Text size="sm" c="dimmed">
            {S.PICTURE_CAPTION}
          </Text>
          <WindowClose onClick={onClose} label={S.CLOSE} />
        </Group>
      </Stack>
    </Modal>
  );
}
