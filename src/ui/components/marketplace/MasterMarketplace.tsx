import React, { useState, useEffect, useRef } from 'react';
import { CanonicalLocation, MarketplaceTripItem, MarketplaceSearchParams, Trip, Booking, Route, Bus, Stop } from '../../types';
import { useLocale } from '../../context/LocaleContext';
import { useTenant } from '../../context/TenantContext';
import { useAuth } from '../../context/AuthContext';
import { loadTripCoverageAction } from '@/features/trip-booking/actions';
import { loadCompanyRatingsAction } from '@/features/ratings/actions';
import { transportService } from '../../lib/transportService';
import { MarketplaceHeader } from './MarketplaceHeader';

import { CompanyProfileModal } from './CompanyProfileModal';
import { BookingFlowModal } from '../public/BookingFlowModal';
import { BagRequestModal } from '../public/BagRequestModal';
import { openBookingWizard } from '../../lib/book-redirect';
import { isMockMode } from '../../lib/runtime';
import { locationNameFromId, marketplaceItemFromRow } from '../../lib/real/adapters';
import { trackSearch } from '@/lib/analytics/client';
import { buildSearchEvent } from '@/lib/analytics/search';
import { QuietFooter } from '@/ds/shell/MarketplaceHeaderMasar';
import { SHELL_TEXT } from '@/ds/shell/text';
import { formatYear } from '@/ds/format';
import { DigitalTicketView } from '../public/DigitalTicketView';
import { MarketplaceMasarView } from '../masar/MarketplaceMasarView';
import { loadTripSuggestionsAction, loadRenewalNudgesAction, type RenewalNudge } from '@/features/trip-suggestions/actions';
import { loadTripCardInfoAction, loadTripStopsAction, type TripCardInfo } from '@/features/trip-card/actions';
import { MarketplaceFastTrips } from '@/features/fast-trips/MarketplaceFastTrips';

import { ToastContainer, ToastMessage } from '../common/Toast';
import { demoDate, demoDestLocationId } from '../../lib/demoDefaults';

/** Real mode starts unfiltered; demo values come from lib/demoDefaults and exist only in the development mock. */
const initialSearchParams = (): MarketplaceSearchParams => ({
  originLocationId: '', destLocationId: demoDestLocationId(), date: demoDate(), sortBy: 'time_asc', timeOfDay: 'all',
});

export const MasterMarketplace: React.FC = () => {
  const { locale, t } = useLocale();
  const { companies, selectCompany, setActiveView } = useTenant();

  const [locations, setLocations] = useState<CanonicalLocation[]>([]);
  const [trips, setTrips] = useState<MarketplaceTripItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [currentPage, setCurrentPage] = useState(1);
  const pageSize = 6;

  // Search & Filter State
  const [searchParams, setSearchParams] = useState<MarketplaceSearchParams>(initialSearchParams);

  // Set only by an explicit Search press (or quick date); consumed once when that search's results arrive. The first automatic load and filter tweaks are not searches.
  const pendingSearch = useRef<{ originId?: string; destId?: string; date?: string } | null>(null);

  // Mobile Filter Drawer
  const [mobileFiltersOpen, setMobileFiltersOpen] = useState(false);

  // Modal States
  const [selectedCompanyId, setSelectedCompanyId] = useState<string | null>(null);
  const { isAuthenticated } = useAuth();
  const [freeFor, setFreeFor] = useState<Record<string, { planName: string; available: boolean }>>({});
  const [bookingTrip, setBookingTrip] = useState<Trip | null>(null);
  const [bagTrip, setBagTrip] = useState<{ id: string; title: string; price: number; bagsLeft: number } | null>(null);
  const [activeTicket, setActiveTicket] = useState<{ booking: Booking; trip: Trip } | null>(null);
  const [toasts, setToasts] = useState<ToastMessage[]>([]);

  const addToast = (type: 'success' | 'error' | 'info', title: string, message?: string) => {
    const id = `toast_${Date.now()}`;
    setToasts((prev) => [...prev, { id, type, title, message }]);
    setTimeout(() => {
      setToasts((prev) => prev.filter((t) => t.id !== id));
    }, 4000);
  };

  const removeToast = (id: string) => {
    setToasts((prev) => prev.filter((t) => t.id !== id));
  };

  // Contextual data for booking flow
  const [routes, setRoutes] = useState<Route[]>([]);
  const [buses, setBuses] = useState<Bus[]>([]);
  const [stops, setStops] = useState<Stop[]>([]);

  // Load initial static datasets
  useEffect(() => {
    const init = async () => {
      const [locs, r, b, s] = await Promise.all([
        transportService.getCanonicalLocations(),
        transportService.getRoutes(),
        transportService.getBuses(),
        transportService.getStops(),
      ]);
      setLocations(locs);
      setRoutes(r);
      setBuses(b);
      setStops(s);
    };
    init();
  }, []);

  // Fetch search results whenever searchParams change
  const fetchMarketplaceTrips = async () => {
    setLoading(true);
    const results = await transportService.searchMarketplaceTrips(searchParams);
    setTrips(results);
    const sent = pendingSearch.current;
    pendingSearch.current = null;
    // analytics (P10): one event per explicit search, only in real mode; the server drops it unless the visitor agreed to be recorded
    if (sent && !isMockMode()) void trackSearch(locale === 'ar' ? 'ar' : 'en', buildSearchEvent(sent, searchParams, results.length, locationNameFromId));
    // real mode derives routes/stops from rows the database returned: refresh them after every search
    const [r, s] = await Promise.all([transportService.getRoutes(), transportService.getStops()]);
    setRoutes(r);
    setStops(s);
    setLoading(false);
  };

  // Company ratings (public): only the database decides when a company has enough ratings to show an average; failure just means no badge.
  const [companyRatings, setCompanyRatings] = useState<Record<string, { ratings: number; average: number | null }>>({});
  useEffect(() => {
    if (isMockMode() || trips.length === 0) { setCompanyRatings({}); return; }
    let live = true;
    loadCompanyRatingsAction([...new Set(trips.map((x) => x.companyId))]).then((r) => { if (live) setCompanyRatings(r.ok ? r.ratings : {}); }, () => { if (live) setCompanyRatings({}); });
    return () => { live = false; };
  }, [trips]);

  // Public card details (bus, driver first name, stop count). The database decides what is visible; a failure means cards without those lines.
  const [cardInfo, setCardInfo] = useState<Record<string, TripCardInfo>>({});
  useEffect(() => {
    if (isMockMode() || trips.length === 0) { setCardInfo({}); return; }
    let live = true;
    loadTripCardInfoAction(trips.slice(0, 100).map((x) => x.id)).then((r) => { if (live) setCardInfo(r.ok ? r.info : {}); }, () => { if (live) setCardInfo({}); });
    return () => { live = false; };
  }, [trips]);

  // Signed-in students get a strip picked from their own bookings and subscriptions (the database derives it from the session).
  const [suggested, setSuggested] = useState<{ trip: MarketplaceTripItem; reason: 'subscription' | 'route' | 'return' }[]>([]);
  useEffect(() => {
    if (isMockMode() || !isAuthenticated) { setSuggested([]); return; }
    let live = true;
    loadTripSuggestionsAction().then((r) => { if (live) setSuggested(r.ok ? r.rows.map((x) => ({ trip: marketplaceItemFromRow(x), reason: x.reason })) : []); }, () => { if (live) setSuggested([]); });
    return () => { live = false; };
  }, [isAuthenticated]);

  const [renewals, setRenewals] = useState<RenewalNudge[]>([]);
  useEffect(() => {
    if (isMockMode() || !isAuthenticated) { setRenewals([]); return; }
    let live = true;
    loadRenewalNudgesAction().then((r) => { if (live) setRenewals(r.ok ? r.nudges : []); }, () => { if (live) setRenewals([]); });
    return () => { live = false; };
  }, [isAuthenticated]);

  // Subscribers see their own free trips labelled. The database decides (company, route, dates, daily limit); no labels for signed-out visitors or demo data.
  useEffect(() => {
    if (isMockMode() || !isAuthenticated || trips.length === 0) { setFreeFor({}); return; }
    let live = true;
    loadTripCoverageAction(trips.slice(0, 200).map((x) => x.id)).then((r) => { if (live) setFreeFor(r.ok ? r.coverage : {}); }, () => { if (live) setFreeFor({}); });
    return () => { live = false; };
  }, [trips, isAuthenticated]);

  useEffect(() => {
    setCurrentPage(1);
    fetchMarketplaceTrips();
  }, [searchParams]);

  const handleSearch = (originId: string, destId: string, date: string) => {
    pendingSearch.current = { originId: originId || undefined, destId: destId || undefined, date: date || undefined };
    setSearchParams((prev) => ({
      ...prev,
      originLocationId: originId || undefined,
      destLocationId: destId || undefined,
      date,
    }));
  };

  const handleFilterChange = (updated: Partial<MarketplaceSearchParams>) => {
    setSearchParams((prev) => ({ ...prev, ...updated }));
  };

  const handleResetFilters = () => {
    setSearchParams(initialSearchParams());
  };

  const handleStartBooking = async (marketTrip: MarketplaceTripItem) => {
    if (openBookingWizard(marketTrip.id)) return;
    const fullTrip = await transportService.getTripById(marketTrip.id);
    if (fullTrip) {
      // getTripById also loads this trip's pickup/drop-off stops (real mode): refresh the lists the modal reads
      const [r, s] = await Promise.all([transportService.getRoutes(), transportService.getStops()]);
      setRoutes(r);
      setStops(s);
      setBookingTrip(fullTrip);
    }
  };

  if (activeTicket) {
    return (
      <div className="min-h-screen bg-surface-page">
        <MarketplaceHeader onBrowseOperators={() => setSelectedCompanyId(companies[0]?.id || null)} />
        <main className="py-8">
          <DigitalTicketView
            booking={activeTicket.booking}
            trip={activeTicket.trip}
            routes={routes}
            buses={buses}
            onDone={() => setActiveTicket(null)}
          />
        </main>
      </div>
    );
  }

  const selectedCompanyObj = companies.find((c) => c.id === selectedCompanyId) || null;
  const companyTrips = selectedCompanyId
    ? trips.filter((t) => t.companyId === selectedCompanyId)
    : [];

  const totalResults = trips.length;

  // Active filter count
  let activeFilterCount = 0;
  if (searchParams.companyId) activeFilterCount++;
  if (searchParams.timeOfDay && searchParams.timeOfDay !== 'all') activeFilterCount++;
  if (searchParams.maxPrice && searchParams.maxPrice < 300) activeFilterCount++;
  if (searchParams.minAvailableSeats && searchParams.minAvailableSeats > 1) activeFilterCount++;

  return (
    <div className="flex min-h-screen flex-col justify-between bg-surface-page">
      <div>
        <MarketplaceHeader onBrowseOperators={() => setSelectedCompanyId(companies[0]?.id || null)} />
        <MarketplaceMasarView
          belowSearch={<MarketplaceFastTrips />}
          locations={locations} companies={companies} params={searchParams} trips={trips} total={totalResults} loading={loading}
          page={currentPage} pageSize={pageSize} onPage={setCurrentPage}
          onSearch={handleSearch} onFilter={handleFilterChange} onReset={handleResetFilters}
          freeFor={freeFor} companyRatings={companyRatings} cardInfo={cardInfo} suggested={suggested} renewals={renewals}
          loadStops={async (id) => { const r = await loadTripStopsAction(id); return r.ok ? r.stops : null; }} onBook={handleStartBooking} onSendBags={(t, b) => setBagTrip({ id: t.id, title: `${locale === 'ar' ? t.originLocationNameAr : t.originLocationNameEn} → ${locale === 'ar' ? t.destLocationNameAr : t.destLocationNameEn}`, price: b.price, bagsLeft: b.bagsLeft })} onOperator={(cid) => setSelectedCompanyId(cid)}
        />
      </div>
      <QuietFooter credit={SHELL_TEXT[locale].poweredBy}>© {formatYear(new Date(), locale)} {SHELL_TEXT[locale].productName}{isMockMode() ? ' · ' : ''}{isMockMode() ? t('demoDataNotice') : ''}</QuietFooter>
      {bagTrip ? <BagRequestModal open onClose={() => setBagTrip(null)} tripId={bagTrip.id} routeTitle={bagTrip.title} pricePerBag={bagTrip.price} bagsLeft={bagTrip.bagsLeft} /> : null}
      <CompanyProfileModal isOpen={!!selectedCompanyId} onClose={() => setSelectedCompanyId(null)} company={selectedCompanyObj} companyTrips={companyTrips} onBookTrip={handleStartBooking} />
      <BookingFlowModal
        isOpen={!!bookingTrip} onClose={() => setBookingTrip(null)} trip={bookingTrip} routes={routes} buses={buses} stops={stops}
        onBookingSuccess={(booking, trip) => {
          setBookingTrip(null); setActiveTicket({ booking, trip });
          addToast('success', isMockMode() ? t('ticketIssuedSuccess') : (locale === 'ar' ? 'تم تأكيد الحجز' : 'Booking confirmed'), `${booking.passengerName} (Ref: ${booking.bookingReference})`);
          fetchMarketplaceTrips();
        }}
      />
      <ToastContainer toasts={toasts} onDismiss={removeToast} />
    </div>
  );
};
