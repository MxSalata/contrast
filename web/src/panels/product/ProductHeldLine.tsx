// The quiet line under the contest's tasks that opens "In Supply Chain Orchestrator now", and the quiet link that opens
// it at one group from beside a decision or a release. Nothing is read until one is pressed; the window reads the
// product only while it is open, and focus returns to the control that opened it when it closes.
import { Anchor, UnstyledButton } from '@mantine/core';
import { IconChevronRight } from '@tabler/icons-react';
import { useId, type ReactNode } from 'react';
import type { ProductHeldGroup } from '@/api/types';
import { closeProductHeld, openProductHeld, useProductHeldOpen } from './opener';
import { ProductHeldWindow } from './ProductHeldWindow';
import * as P from './words';
import './product.css';

export function ProductHeldLine() {
  const by = useId();
  const { opened, group } = useProductHeldOpen(by);
  return (
    <>
      <UnstyledButton
        className="ph-line"
        onClick={() => openProductHeld(null, by)}
        aria-haspopup="dialog"
        data-testid="product-held-open"
      >
        <span className="ph-line-text">
          <span className="ph-line-name">{P.LINE}</span>
          <span className="ph-line-sub">{P.LINE_SUB}</span>
        </span>
        <IconChevronRight size={14} aria-hidden className="ph-line-icon" />
      </UnstyledButton>
      <ProductHeldWindow opened={opened} at={group} onClose={closeProductHeld} />
    </>
  );
}

/** A quiet link that opens the window at `group`, with the focus on that group's heading. */
export function ProductHeldLink({
  group,
  testId,
  children,
}: {
  group: ProductHeldGroup;
  testId: string;
  children: ReactNode;
}) {
  const by = useId();
  const { opened, group: at } = useProductHeldOpen(by);
  return (
    <>
      {/* Drawn as a button, the link would centre its second line where it wraps: it keeps the text's left edge. */}
      <Anchor
        component="button"
        type="button"
        size="sm"
        ta="left"
        onClick={() => openProductHeld(group, by)}
        aria-haspopup="dialog"
        data-testid={testId}
      >
        {children}
      </Anchor>
      <ProductHeldWindow opened={opened} at={at} onClose={closeProductHeld} />
    </>
  );
}
