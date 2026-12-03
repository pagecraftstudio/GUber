import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it } from 'vitest';
import { FastTripsSection } from './FastTripsSection';
import { fastTripPath, parseFastTrips } from './schema';
import { busWhere, FAST_TRIPS_TEXT } from './text';

const ID = '00000000-0000-4000-8000-000000009001';
const CO = '00000000-0000-4000-8000-000000000101';
const row = (over: Record<string, unknown> = {}) => ({
  service_id: ID, company_id: CO, company_name: 'Blue Line', company_slug: 'blue', service_name: 'Campus Shuttle', origin_name: 'Campus', destination_name: 'Port',
  lowest_fare: '8.00', currency: 'EGP', running: true,
  buses: [{ state: 'in_transit', station: 'Campus gate', next_station: 'Suez square' }, { state: 'loading', station: 'Porto', next_station: null }], ...over,
});

describe('parseFastTrips', () => {
  it('keeps the allowed fields and strips anything else (plate, driver) even if the database ever sent it', () => {
    const raw = row({ plate_number: 'ABC-123', driver_name: 'Secret Driver', buses: [{ state: 'ready', station: 'A', next_station: null, plate_number: 'ABC-123', driver_id: ID }] });
    const [r] = parseFastTrips([raw]);
    expect(JSON.stringify(r)).not.toMatch(/ABC-123|Secret|driver/);
    expect(Object.keys(r!.buses[0]!).sort()).toEqual(['next_station', 'state', 'station']);
  });
  it('drops a malformed row but keeps the good ones; non-arrays give nothing', () => {
    expect(parseFastTrips([row(), { nope: 1 }, row({ service_id: 'x' }), row({ buses: [{ state: 'out_of_service', station: 'A', next_station: null }] })])).toHaveLength(1);
    expect(parseFastTrips(null)).toEqual([]);
    expect(parseFastTrips({})).toEqual([]);
  });
  it('accepts a null fare and a numeric fare, rejects a negative or text fare', () => {
    expect(parseFastTrips([row({ lowest_fare: null }), row({ lowest_fare: 12 })])).toHaveLength(2);
    expect(parseFastTrips([row({ lowest_fare: '-1' }), row({ lowest_fare: 'free' })])).toHaveLength(0);
  });
  it('the request link is the platform shuttle page for that service', () => { expect(fastTripPath(ID)).toBe(`/my-bookings/shuttle/${ID}`); });
});

describe('texts', () => {
  it('has the exact title and subtitle in both languages', () => {
    expect(FAST_TRIPS_TEXT.en.title).toBe('Fast trips');
    expect(FAST_TRIPS_TEXT.en.subtitle).toBe('Pack & go, no fixed time');
    expect(FAST_TRIPS_TEXT.ar.title).toBe('رحلات سريعة');
    expect(FAST_TRIPS_TEXT.ar.subtitle).toBe('احزم وانطلق بدون موعد ثابت');
  });
  it('says where a bus is by station only, in both languages, never "null"', () => {
    for (const locale of ['en', 'ar'] as const) {
      for (const state of ['ready', 'loading', 'arrived', 'in_transit'] as const) {
        const s = busWhere({ state, station: 'Campus gate', next_station: state === 'in_transit' ? 'Suez square' : null }, locale);
        expect(s).toContain('Campus gate');
        expect(s).not.toMatch(/null|undefined/);
      }
    }
    expect(busWhere({ state: 'in_transit', station: 'A', next_station: 'B' }, 'en')).toBe('Between A and B');
    expect(busWhere({ state: 'in_transit', station: 'A', next_station: null }, 'en')).toBe('On the way from A');
  });
});

describe('FastTripsSection', () => {
  const [r] = parseFastTrips([row()]);
  it('renders nothing when there are no services (no empty heading)', () => { expect(renderToStaticMarkup(<FastTripsSection rows={[]} locale="en" />)).toBe(''); });
  it('renders the section title, subtitle, service, route, lowest fare, running badge and bus positions', () => {
    const html = renderToStaticMarkup(<FastTripsSection rows={[r!]} locale="en" />);
    expect(html).toContain('Fast trips');
    expect(html).toContain('Pack &amp; go, no fixed time');
    expect(html).toContain('Campus Shuttle');
    expect(html).toContain('Campus');
    expect(html).toContain('Port');
    expect(html).toMatch(/From\s*<\/span>.*8/);
    expect(html).toContain('Running');
    expect(html).toContain('Between Campus gate and Suez square');
    expect(html).toContain('Loading at Porto');
    expect(html).toContain(`href="/my-bookings/shuttle/${ID}"`);
  });
  it('Arabic uses the Arabic title, subtitle and badge', () => {
    const html = renderToStaticMarkup(<FastTripsSection rows={[r!]} locale="ar" />);
    expect(html).toContain('رحلات سريعة');
    expect(html).toContain('احزم وانطلق بدون موعد ثابت');
    expect(html).toContain('يعمل الآن');
  });
  it('a service that is not running has no badge; no buses says so; no fare says so', () => {
    const [q] = parseFastTrips([row({ running: false, buses: [], lowest_fare: null })]);
    const html = renderToStaticMarkup(<FastTripsSection rows={[q!]} locale="en" />);
    expect(html).not.toContain('Running');
    expect(html).toContain('No bus is running right now');
    expect(html).toContain('Fare on request');
  });
  it('the company name shows only on the marketplace (showCompany)', () => {
    expect(renderToStaticMarkup(<FastTripsSection rows={[r!]} locale="en" showCompany />)).toContain('Blue Line');
    expect(renderToStaticMarkup(<FastTripsSection rows={[r!]} locale="en" />)).not.toContain('Blue Line');
  });
});
