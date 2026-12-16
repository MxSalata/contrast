import { Button, type ButtonProps } from '@mantine/core';
import type { ComponentPropsWithoutRef } from 'react';

/** The tour's buttons: at least 44 px high, for touch (`.kit-tour-control`). */
export function TourButton({
  className,
  ...props
}: ButtonProps & Omit<ComponentPropsWithoutRef<'button'>, keyof ButtonProps>) {
  // A menu's target passes its own class: keep the 44 px rule's beside it
  return <Button className={className ? `kit-tour-control ${className}` : 'kit-tour-control'} {...props} />;
}
