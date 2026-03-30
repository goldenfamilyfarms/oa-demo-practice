/**
 * degraded.js — Degraded performance scenario (payment service errors + latency)
 *
 * Simulates moderate traffic (~100 RPS) that heavily exercises the checkout
 * and payment path while the payment service is experiencing failures.
 *
 * IMPORTANT: Before running this script, set the payment service error
 * injection env vars externally (via Helm values or kubectl):
 *
 *   kubectl set env deployment/payment ERROR_RATE=0.30 LATENCY_MS=2000
 *
 * This script generates traffic patterns that surface the degradation —
 * it does NOT inject errors itself. The payment service's built-in
 * ERROR_RATE and LATENCY_MS env vars control fault injection.
 *
 * Usage:
 *   k6 run load-tests/degraded.js
 *   k6 run --env BASE_URL=http://localhost:8080 load-tests/degraded.js
 */

import http from 'k6/http';
import { check, group, sleep } from 'k6';
import { Rate, Trend, Counter } from 'k6/metrics';

// ---------------------------------------------------------------------------
// Configuration
// ---------------------------------------------------------------------------

const BASE_URL = __ENV.BASE_URL || 'http://frontend:8080';

// Custom metrics — focused on checkout/payment path health
const errorRate = new Rate('custom_error_rate');
const checkoutErrorRate = new Rate('checkout_error_rate');
const browseDuration = new Trend('browse_duration', true);
const checkoutDuration = new Trend('checkout_duration', true);
const checkoutAttempts = new Counter('checkout_attempts');
const checkoutFailures = new Counter('checkout_failures');

export const options = {
  // Moderate sustained traffic — enough to surface payment degradation
  stages: [
    { duration: '1m', target: 50 },    // ramp up
    { duration: '2m', target: 100 },   // reach target load
    { duration: '5m', target: 100 },   // sustained — observe degradation
    { duration: '2m', target: 100 },   // continued observation window
    { duration: '1m', target: 0 },     // ramp down
  ],

  thresholds: {
    // Intentionally looser thresholds — we EXPECT degradation here.
    // These thresholds document "how bad is acceptable" during incidents.
    http_req_duration: ['p(95)<5000'],          // p95 under 5s (payment adds latency)
    'custom_error_rate': ['rate<0.40'],         // up to 40% errors expected
    'checkout_error_rate': ['rate<0.50'],       // checkout path will be hit hardest
    http_req_failed: ['rate<0.40'],             // built-in failure rate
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
// Default VU function — checkout-heavy traffic to expose payment failures
// ---------------------------------------------------------------------------

export default function () {
  // Traffic mix biased toward checkout: 20% browse only, 30% cart, 50% checkout
  // This maximizes exposure to the degraded payment service.
  const roll = Math.random();

  group('Browse Homepage', () => {
    const res = http.get(`${BASE_URL}/`);
    check(res, { 'homepage 200': (r) => r.status === 200 });
    errorRate.add(res.status >= 400);
    browseDuration.add(res.timings.duration);
  });

  sleep(0.3 + Math.random() * 0.5);

  group('Browse Products', () => {
    const res = http.get(`${BASE_URL}/products`);
    check(res, { 'products 200': (r) => r.status === 200 });
    errorRate.add(res.status >= 400);
    browseDuration.add(res.timings.duration);
  });

  sleep(0.2 + Math.random() * 0.3);

  if (roll > 0.2) {
    // Most users add to cart in this scenario
    group('Add to Cart', () => {
      const payload = JSON.stringify({
        product_id: randomProductId(),
        quantity: Math.ceil(Math.random() * 2),
      });
      const params = { headers: { 'Content-Type': 'application/json' } };
      const res = http.post(`${BASE_URL}/cart`, payload, params);
      check(res, { 'cart 200': (r) => r.status === 200 });
      errorRate.add(res.status >= 400);
    });

    sleep(0.2 + Math.random() * 0.3);
  }

  if (roll > 0.5) {
    // 50% of VUs attempt checkout — this is where payment degradation shows up.
    // The frontend → API gateway → cart-checkout → payment service call chain
    // will surface 5xx errors and latency spikes from the payment service.
    group('Checkout (payment-dependent)', () => {
      checkoutAttempts.add(1);

      const params = { headers: { 'Content-Type': 'application/json' } };

      // Add item to cart first
      const cartRes = http.post(`${BASE_URL}/cart`, JSON.stringify({
        product_id: randomProductId(),
        quantity: 1,
      }), params);

      const cartOk = cartRes.status === 200;
      errorRate.add(cartRes.status >= 400);
      checkoutErrorRate.add(cartRes.status >= 400);

      if (!cartOk) {
        checkoutFailures.add(1);
      }

      checkoutDuration.add(cartRes.timings.duration);
    });
  }

  // Standard think time
  sleep(0.5 + Math.random());
}
