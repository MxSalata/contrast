import { Button, type ButtonProps } from '@mantine/core';
import { IconX } from '@tabler/icons-react';
import type { ComponentPropsWithRef } from 'react';
import './components.css';

/** The word every window's and drawer's close control shows. */
const CLOSE = 'Close';

type WindowCloseProps = Omit<ButtonProps, 'children' | 'leftSection' | 'variant'> &
  Omit<ComponentPropsWithRef<'button'>, 'children' | 'onClick' | keyof ButtonProps> & {
    onClick(): void;
    /** The control's words, "Close" unless a view names it otherwise. */
    label?: string;
    testId?: string;
  };

/**
 * The page's one close control for its windows and drawers: an outlined button with a cross and the word "Close", a
 * target of at least 44 px, at the right end of the window's title bar. Every window and drawer of the page closes by
 * this control, so a reader learns one look. The other properties (a tooltip's reference and its pointer and focus
 * handlers among them) reach the button itself.
 */
export function WindowClose({ onClick, label = CLOSE, className, testId, ...rest }: WindowCloseProps) {
  return (
    <Button
      {...rest}
      variant="default"
      onClick={onClick}
      leftSection={<IconX size={18} aria-hidden />}
      className={className ? `kit-close ${className}` : 'kit-close'}
      data-testid={testId}
    >
      {label}
    </Button>
  );
}
