// k6-load-test.js
// Load Test Script für Kubernetes HPA Demo
// 
// Installation: https://k6.io/docs/get-started/installation/
// Run: k6 run --env BASE_URL=$URL k6_load_test.js

import http from 'k6/http';
import { sleep, check } from 'k6';
import { Rate } from 'k6/metrics';

// Custom Metrics
const errorRate = new Rate('errors');

// Test Configuration
export const options = {
  // Scenario 1: Ramping VUs (empfohlen für HPA Testing)
  scenarios: {
    ramping_load: {
      executor: 'ramping-vus',
      startVUs: 0,
      stages: [
        { duration: '2m', target: 100 },   // Warm-up: 0 -> 100 VUs in 2 min
        { duration: '2m', target: 200 },  // Ramp-up: 100 -> 200 VUs in 2 min
        { duration: '1m', target: 250 },  // Spike: 200 -> 250 VUs in 1 min
        { duration: '2m', target: 250 },  // Sustained load: 250 VUs für 2 min
        { duration: '2m', target: 50 },   // Ramp-down: 250 -> 50 VUs in 2 min
        { duration: '1m', target: 0 },    // Cool-down: 50 -> 0 VUs in 1 min
      ],
      gracefulRampDown: '30s',
    },
  },
  
  // Thresholds (SLOs)
  thresholds: {
    'http_req_duration': ['p(95)<500', 'p(99)<1000'], // 95% < 500ms, 99% < 1s
    'http_req_failed': ['rate<0.05'],                  // Error rate < 5%
    'errors': ['rate<0.1'],                            // Custom error rate < 10%
  },
};

// Konfiguration 
 const BASE_URL = __ENV.BASE_URL;
export default function () {
  // Simulation verschiedener Endpunkte
  const responses = http.batch([
    ['GET', `${BASE_URL}/`],
    ['GET', `${BASE_URL}/config`],
    ['GET', `${BASE_URL}/`],
    ['GET', `${BASE_URL}/config`],
  ]);

  // Check responses
  responses.forEach((res) => {
    const checkResult = check(res, {
      'status is 200': (r) => r.status === 200,
      'response time < 500ms': (r) => r.timings.duration < 500,
    });
    
    errorRate.add(!checkResult);
  });

  // Think time (Pause zwischen Requests)
  sleep(0.2);
}

// Setup function (läuft einmal am Anfang)
export function setup() {
  console.log('Starting load test...');
  console.log(`Target: ${BASE_URL}`);
  return { startTime: new Date().toISOString() };
}

// Teardown function (läuft einmal am Ende)
export function teardown(data) {
  console.log('Load test completed');
  console.log(`Started at: ${data.startTime}`);
  console.log(`Ended at: ${new Date().toISOString()}`);
}