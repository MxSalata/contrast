import { describe, expect, it } from 'vitest';
import { NONE_ANSWERED, namedShipment, noneAnswered, shipmentFrom, shipmentOfPart } from './words';

describe('the answered fold when it is empty', () => {
  it('says no task was answered with no filter, and names the role under a filter', () => {
    expect(noneAnswered('all')).toBe(NONE_ANSWERED);
    expect(noneAnswered('Packer')).toBe('No task routed to the packer was answered in the last 24 hours.');
    expect(noneAnswered('Warehouse manager')).toBe(
      'No task routed to the warehouse manager was answered in the last 24 hours.',
    );
  });
});

describe("a choice's sentence", () => {
  it('names the shipment and its ingredient in place of the part', () => {
    expect(
      namedShipment(
        'Ask the dock whether a shipment of the part has arrived. Asking commits to nothing; receiving it is a separate step.',
        shipmentFrom('117 packs of candy canes', 'Prairie Crunch Snacks'),
      ),
    ).toBe(
      'Ask the dock whether the shipment of 117 packs of candy canes from Prairie Crunch Snacks has arrived. Asking commits to nothing; receiving it is a separate step.',
    );
    expect(
      namedShipment(
        'Ask the supplier for a firm date for a shipment of the part.',
        shipmentOfPart('candy canes'),
      ),
    ).toBe('Ask the supplier for a firm date for a shipment of candy canes.');
    expect(
      namedShipment("Hold the blocked orders until the next day's review.", shipmentOfPart('candy canes')),
    ).toBe("Hold the blocked orders until the next day's review.");
  });
});
