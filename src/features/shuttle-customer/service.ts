import { parseInput } from '@/lib/errors';
import { customerShuttleRepository, type CustomerDb, type CustomerShuttleRepository } from './repository';
import { bookingIdSchema, cancelMineSchema, requestSchema, serviceIdSchema } from './schema';

/** Input is validated first; nothing here takes a company or customer id. The database decides who the customer is and what they may see. */
export function makeCustomerShuttleService(repo: CustomerShuttleRepository) {
  return {
    async availability(c: CustomerDb, serviceId: unknown) { return repo.availability(c, parseInput(serviceIdSchema, serviceId)); },
    async request(c: CustomerDb, input: unknown) { return repo.request(c, parseInput(requestSchema, input)); },
    mine: (c: CustomerDb) => repo.mine(c, 20),
    async cancel(c: CustomerDb, input: unknown) { return repo.cancel(c, parseInput(cancelMineSchema, input)); },
    async tickets(c: CustomerDb, bookingId: unknown) { return repo.tickets(c, parseInput(bookingIdSchema, bookingId)); },
    profile: (c: CustomerDb) => repo.profile(c),
  };
}
export const customerShuttleService = makeCustomerShuttleService(customerShuttleRepository);
