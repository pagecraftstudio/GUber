'use client';
import { useState, useTransition } from 'react';
import type { ShuttleResult } from '../actions';
import { shuttleErrorText } from './text';

/** One pending flag and one friendly error line per control. The server answer is a small code, worded here in the customer's language. */
export function useShuttleAction(lang: 'en' | 'ar') {
  const [pending, start] = useTransition();
  const [error, setError] = useState<string | null>(null);
  const run = <T,>(work: () => Promise<ShuttleResult<T>>, onOk?: (v: T) => void, onDone?: () => void) => {
    setError(null);
    start(async () => {
      const r = await work();
      if (r.ok) onOk?.(r.value);
      else setError(shuttleErrorText(lang, r.code, r.detail));
      onDone?.();
    });
  };
  return { pending, error, run };
}

/** A key that stays the same for a retry of the SAME input (a double tap replays) and changes when the input changes. */
export const newKey = (): string => (typeof crypto !== 'undefined' && 'randomUUID' in crypto ? crypto.randomUUID() : `k-${Date.now()}-${Math.random().toString(36).slice(2)}`);
