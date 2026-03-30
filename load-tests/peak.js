/**
 * peak.js — Black Friday surge load test (ramp to ~500 RPS)
 *
 * Simulates a Black Friday traffic surge against the Ensemble e-commerce
 * frontend. Ramps from baseline through multiple stages to peak load,
 * holds, then ramps down — mirroring a real flash-sale traffic pattern.
 *
 * Usage:
 *   k6 run load-tests/peak.js
 *   k6 run --env BASE_URL=http://localhost:8080 load-tests/peak.js
 */

import http from 'k6/http';
import { check, group, sleep } from 'k6';
import { Rate, Trend, Counter } from 'k6/metrics';

// ---------------------------------------------------------------------------
// Configuration
// ---------------------------------------------------------------------------

const BASE_URL = __ENV.BASE_URL || 'http://frontend:8080';

// Custom metrics
const errorRate = new Rate('custom_error_rate');
const browseDuration = new Trend('browse_duration', true);
const checkoutDuration = new Trend('checkout_duration', true);
const checkoutAttempts = new Counter('checkout_attempts');

export const options = {
  // Black Friday surge: baseline → ramp → peak → sustained → ramp down
  stages: [
    { duration: '1m', target: 50 },    // warm-up to baseline
    { duration: '2m', target: 150 },   // early morning surge
    { duration: '2m', target: 300 },   // sale goes live — rapid ramp
    { duration: '3m', target: 500 },   // peak Black Friday traffic
    { duration: '3m', target: 500 },   // sustained peak
    { duration: '2m', target: 300 },   // gradual decline
    { duration: '1m', target: 50 },    // return to baseline
    { duration: '1m', target: 0 },     // cool down
  ],

  thresholds: {
    http_req_duration: ['p(95)<2000'],      // p95 under 2s (relaxed for peak)
    'custom_error_rate': ['rate<0.10'],     // error rate under 10% at peak
    http_req_failed: ['rate<0.10'],         // built-in failure rate under 10%
  },
};

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

const PRODUCT_IDS = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '10'];

function randomProductId() {
  return PRODUCT_IDS[Math.floor(Math.random() * PRODUCT_IDS.length)];
}

// ---------------------------------------------------------------------------
// Default VU function — aggressive shopping pattern for Black Friday
// ---------------------------------------------------------------------------

export default function () {
  // During peak, more users convert: 40% browse, 35% add-to-cart, 25% checkout
  const roll = Math.random();

  group('Browse Homepage', () => {
    const res = http.get(`${BASE_URL}/`);
    check(res, { 'homepage 200': (r) => r.status === 200 });
    errorRate.add(res.status >= 400);
    browseDuration.add(res.timings.duration);
  });

  sleep(0.2 + Math.random() * 0.5); // faster browsing during sales

  group('Browse Products', () => {
    const res = http.get(`${BASE_URL}/products`);
    check(res, { 'products 200': (r) => r.status === 200 });
    errorRate.add(res.status >= 400);
    browseDuration.add(res.timings.duration);
  });

  sleep(0.2 + Math.random() * 0.3);

  if (roll > 0.4) {
    // More users add to cart during a sale
    group('Add to Cart', () => {
      const payload = JSON.stringify({
        product_id: randomProductId(),
        quantity: Math.ceil(Math.random() * 5), // larger quantities during sales
      });
      const params = { headers: { 'Content-Type': 'application/json' } };
      const res = http.post(`${BASE_URL}/cart`, payload, params);
      check(res, { 'cart 200': (r) => r.status === 200 });
      errorRate.add(res.status >= 400);
    });

    sleep(0.2 + Math.random() * 0.3);
  }

  if (roll > 0.75) {
    // Higher checkout rate during Black Friday
    group('Checkout', () => {
      checkoutAttempts.add(1);

      // Add item then immediately attempt checkout via cart endpoint
      const params = { headers: { 'Content-Type': 'application/json' } };
      const cartRes = http.post(`${BASE_URL}/cart`, JSON.stringify({
        product_id: randomProductId(),
        quantity: 1,
      }), params);
      check(cartRes, { 'pre-checkout cart ok': (r) => r.status === 200 });
      errorRate.add(cartRes.status >= 400);
      checkoutDuration.add(cartRes.timings.duration);
    });
  }

  // Shorter think time — users are in a hurry during sales
  sleep(0.3 + Math.random() * 0.7);
}
