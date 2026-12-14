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
  it('the URL language wins over a saved choice on /en and starts in the right language with no flash', () => {
    localStorage.setItem('malaky_locale', 'ar');
    const { container } = render(<LocaleProvider routeLocale="en"><Probe /></LocaleProvider>);
    expect(container.textContent).toBe('en');
    expect(loc.replace).not.toHaveBeenCalled();
  });
  it('"/" is Arabic for a new visitor and a returning English visitor is sent to /en/book', () => {
    const a = render(<LocaleProvider routeLocale="ar"><Probe /></LocaleProvider>);
    expect(a.container.textContent).toBe('ar');
    expect(loc.replace).not.toHaveBeenCalled();
    a.unmount();
    localStorage.setItem('malaky_locale', 'en');
    render(<LocaleProvider routeLocale="ar"><Probe /></LocaleProvider>);
    expect(loc.replace).toHaveBeenCalledWith('/en/book');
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
