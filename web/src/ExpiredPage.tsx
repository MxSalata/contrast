// The whole page once the demo workspace it showed is gone: the page's own fresh start, and only when that is refused,
// one notice and "Start again". Nothing else is on the page, so no region reads and no poll runs until a new workspace
// exists.
import { Group, Stack, Title } from '@mantine/core';
import * as W from '@/api/words';
import { BrandMark } from '@/brand';
import { MAIN_ID } from '@/kit/components/SkipLink';
import { ExpiredNotice } from '@/panels/header';

export function ExpiredPage() {
  return (
    <main id={MAIN_ID} tabIndex={-1} className="app-main app-expired">
      <Stack gap="md" maw={640}>
        <Group gap="sm" wrap="nowrap">
          <BrandMark size={36} title={W.APP_NAME} />
          <Title order={1} className="app-h1">
            {W.APP_NAME}
          </Title>
        </Group>
        <ExpiredNotice />
      </Stack>
    </main>
  );
}
