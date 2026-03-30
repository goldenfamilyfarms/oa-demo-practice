/**
 * normal.js — Steady-state load test (~50 RPS for ~10 minutes)
 *
 * Simulates typical daytime traffic against the Ensemble e-commerce frontend.
 * Exercises browse, product detail, cart, and occasional checkout flows.
 *
 * Usage:
 *   k6 run load-tests/normal.js
 *   k6 run --env BASE_URL=http://localhost:8080 load-tests/normal.js
 */

import http from 'k6/http';
import { check, group, sleep } from 'k6';
import { Rate, Trend } from 'k6/metrics';

// ---------------------------------------------------------------------------
// Configuration
// ---------------------------------------------------------------------------

const BASE_URL = __ENV.BASE_URL || 'http://frontend:8080';

// Custom metrics for dashboard visibility
const errorRate = new Rate('custom_error_rate');
const browseDuration = new Trend('browse_duration', true);
const checkoutDuration = new Trend('checkout_duration', true);

export const options = {
  // Steady-state ~50 RPS for ~10 minutes with gentle ramp-up/down
  stages: [
    { duration: '1m', target: 50 },   // ramp up to 50 VUs over 1 min
    { duration: '8m', target: 50 },   // hold steady for 8 min
    { duration: '1m', target: 0 },    // ramp down over 1 min
  ],

  thresholds: {
    http_req_duration: ['p(95)<500'],       // p95 latency under 500ms
    'custom_error_rate': ['rate<0.05'],     // error rate under 5%
    http_req_failed: ['rate<0.05'],         // built-in failure rate under 5%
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
// Default VU function — models a realistic user session
// ---------------------------------------------------------------------------

export default function () {
  // 60% browse only, 30% browse + add to cart, 10% full checkout
  const roll = Math.random();

  group('Browse Homepage', () => {
    const res = http.get(`${BASE_URL}/`);
    check(res, { 'homepage 200': (r) => r.status === 200 });
    errorRate.add(res.status >= 400);
    browseDuration.add(res.timings.duration);
  });

  sleep(0.5 + Math.random());

  group('Browse Products', () => {
    const res = http.get(`${BASE_URL}/products`);
    check(res, { 'products 200': (r) => r.status === 200 });
    errorRate.add(res.status >= 400);
    browseDuration.add(res.timings.duration);
  });

  sleep(0.3 + Math.random() * 0.7);

  if (roll > 0.6) {
    // User adds an item to cart
    group('Add to Cart', () => {
      const payload = JSON.stringify({
        product_id: randomProductId(),
        quantity: Math.ceil(Math.random() * 3),
      });
      const params = { headers: { 'Content-Type': 'application/json' } };
      const res = http.post(`${BASE_URL}/cart`, payload, params);
      check(res, { 'cart 200': (r) => r.status === 200 });
      errorRate.add(res.status >= 400);
    });

    sleep(0.5 + Math.random());
  }

  if (roll > 0.9) {
    // User proceeds to checkout
    group('Checkout', () => {
      const params = { headers: { 'Content-Type': 'application/json' } };
      const res = http.post(`${BASE_URL}/cart`, JSON.stringify({
        product_id: randomProductId(),
        quantity: 1,
      }), params);
      errorRate.add(res.status >= 400);

      // The frontend proxies /cart to the API gateway which hits cart-checkout.
      // Checkout is triggered via the API gateway /api/v1/checkout endpoint.
      // For the demo, we hit the frontend /cart endpoint to simulate the flow.
      checkoutDuration.add(res.timings.duration);
    });
  }

  // Think time between sessions
  sleep(1 + Math.random() * 2);
}
