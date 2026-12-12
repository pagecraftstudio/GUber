// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, fireEvent, render, screen } from '@testing-library/react';
import { useState } from 'react';
import { Field } from '@/ds/primitives/Field';
import { PlaceCombobox } from './PlaceCombobox';

afterEach(() => { cleanup(); vi.useRealTimers(); vi.unstubAllGlobals(); });
function Host() {
  const [v, setV] = useState('');
  return <Field label="To"><PlaceCombobox value={v} onChange={setV} ar={false} placeholder="city" nearLabel="Nearby" defaults={[{ key: 'd', label: 'Cairo' }]} /></Field>;
}

describe('PlaceCombobox', () => {
  it('offers the defaults when empty and fills the box when one is picked', () => {
    render(<Host />);
    const box = screen.getByRole('combobox') as HTMLInputElement;
    fireEvent.focus(box);
    fireEvent.mouseDown(screen.getByRole('option', { name: /Cairo/ }));
    expect(box.value).toBe('Cairo');
  });
  it('fetches suggestions while typing, with near places marked, and picks with the keyboard', async () => {
    vi.useFakeTimers();
    const fetchMock = vi.fn().mockResolvedValue({ ok: true, json: async () => ({ data: [
      { slug: 'fayoum', name_ar: 'الفيوم', name_en: 'Fayoum', governorate_ar: 'الفيوم', governorate_en: 'Fayoum', match: 'text', distance_km: null },
      { slug: 'giza', name_ar: 'الجيزة', name_en: 'Giza', governorate_ar: 'الجيزة', governorate_en: 'Giza', match: 'near', distance_km: 90 }] }) });
    vi.stubGlobal('fetch', fetchMock);
    render(<Host />);
    const box = screen.getByRole('combobox') as HTMLInputElement;
    fireEvent.focus(box);
    fireEvent.change(box, { target: { value: 'fay' } });
    await act(async () => { await vi.advanceTimersByTimeAsync(250); });
    expect(fetchMock).toHaveBeenCalledWith('/api/public/places?q=fay');
    expect(screen.getByText(/Nearby · 90 km/)).toBeTruthy();
    fireEvent.keyDown(box, { key: 'ArrowDown' });
    fireEvent.keyDown(box, { key: 'Enter' });
    expect(box.value).toBe('Fayoum');
  });
});
