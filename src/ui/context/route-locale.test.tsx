// @vitest-environment jsdom
import { act, cleanup, render } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { LocaleProvider, useLocale } from './LocaleContext';

let api: ReturnType<typeof useLocale>;
const Probe = () => { api = useLocale(); return <span>{api.locale}</span>; };
const replaceState = vi.spyOn(window.history, 'replaceState');
const loc = { replace: vi.fn() };

beforeEach(() => {
  localStorage.clear(); replaceState.mockClear(); loc.replace.mockClear();
  Object.defineProperty(window, 'location', { value: { ...window.location, replace: loc.replace }, writable: true });
});
afterEach(cleanup);

describe('LocaleProvider routeLocale', () => {
  it('a saved choice that differs from the URL sends the visitor to the matching page (first paint still matches the URL)', () => {
    localStorage.setItem('malaky_locale', 'ar');
    const { container } = render(<LocaleProvider routeLocale="en"><Probe /></LocaleProvider>);
    expect(container.textContent).toBe('en');
    expect(loc.replace).toHaveBeenCalledWith('/book');
  });
  it('with no saved choice the browser language decides, and a matching URL stays put', () => {
    render(<LocaleProvider routeLocale="ar"><Probe /></LocaleProvider>);
    expect(loc.replace).toHaveBeenCalledWith('/en/book'); // jsdom browser language is en-US
    loc.replace.mockClear();
    localStorage.setItem('malaky_locale', 'ar');
    render(<LocaleProvider routeLocale="ar"><Probe /></LocaleProvider>);
    expect(loc.replace).not.toHaveBeenCalled();
  });
  it('switching language moves the URL between "/book" and "/en/book"', () => {
    render(<LocaleProvider routeLocale="ar"><Probe /></LocaleProvider>);
    act(() => api.toggleLocale());
    expect(replaceState).toHaveBeenLastCalledWith(null, '', '/en/book');
    expect(api.locale).toBe('en');
  });
  it('without routeLocale (other pages) nothing about the URL changes and the saved choice applies', () => {
    localStorage.setItem('malaky_locale', 'ar');
    render(<LocaleProvider><Probe /></LocaleProvider>);
    expect(api.locale).toBe('ar');
    act(() => api.toggleLocale());
    expect(replaceState).not.toHaveBeenCalled();
  });
});
