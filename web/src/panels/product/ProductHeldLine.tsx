// The quiet line under the contest's tasks that opens "In Supply Chain Orchestrator now". Nothing is read until it is
// pressed; the window reads the product only while it is open, and focus returns to the line when it closes.
import { UnstyledButton } from '@mantine/core';
import { IconChevronRight } from '@tabler/icons-react';
import { useState } from 'react';
import { ProductHeldWindow } from './ProductHeldWindow';
import * as P from './words';
import './product.css';

export function ProductHeldLine() {
  const [opened, setOpened] = useState(false);
  return (
    <>
      <UnstyledButton
        className="ph-line"
        onClick={() => setOpened(true)}
        aria-haspopup="dialog"
        data-testid="product-held-open"
      >
        <span className="ph-line-text">
          <span className="ph-line-name">{P.LINE}</span>
          <span className="ph-line-sub">{P.LINE_SUB}</span>
        </span>
        <IconChevronRight size={14} aria-hidden className="ph-line-icon" />
      </UnstyledButton>
      <ProductHeldWindow opened={opened} onClose={() => setOpened(false)} />
    </>
  );
}
