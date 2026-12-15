import { cx, FOCUS } from './cx';

/**
 * Class names of the design-system button: a pill, 40 or 48 tall (touch-sized), semibold, one press step. Lives in a plain module (not 'use client') so SERVER components can style a link as a button.
 * A function exported from a client file cannot be called on the server (found by opening the admin pages in a browser).
 */
export type ButtonVariant = 'primary' | 'secondary' | 'ghost' | 'destructive';
export type ButtonSize = 'md' | 'lg';

const VARIANT: Record<ButtonVariant, string> = {
  primary: 'bg-action text-on-action hover:bg-action-hover',
  secondary: 'border border-line-strong bg-surface-card text-ink-primary hover:bg-surface-sunken active:bg-line-default',
  ghost: 'text-ink-primary hover:bg-surface-sunken active:bg-line-default',
  destructive: 'bg-destructive text-on-destructive hover:bg-destructive-hover',
};
const SIZE: Record<ButtonSize, string> = { md: 'h-10 px-5 text-sm', lg: 'h-12 px-6 text-base' };

export function buttonClass(variant: ButtonVariant, size: ButtonSize, fullWidth?: boolean, extra?: string): string {
  return cx(
    'inline-flex items-center justify-center gap-2 rounded-full font-semibold whitespace-nowrap transition-[color,background-color,border-color,transform] duration-(--duration-ds-feedback) ease-ds active:translate-y-px',
    'aria-disabled:cursor-not-allowed aria-disabled:opacity-60 disabled:cursor-not-allowed disabled:opacity-60',
    FOCUS, VARIANT[variant], SIZE[size], fullWidth && 'w-full', extra,
  );
}

/** Rounded pill for the small standalone actions that used to be bare underlined text (back, view all, download, refresh, switch). */
export function pillClass(extra?: string): string {
  return cx(
    'inline-flex min-h-10 items-center justify-center gap-1.5 rounded-full border border-line-default bg-surface-card px-3.5 text-sm font-medium whitespace-nowrap text-ink-primary no-underline',
    'transition-colors duration-(--duration-ds-feedback) ease-ds hover:bg-surface-sunken', FOCUS, extra,
  );
}
