# k6 Performance Testing Guide

## Test strategy

| Test | Objective | Profile |
|---|---|---|
| Smoke | Verify basic functionality | 1 RPS, 30s |
| Average Load | Validate expected traffic | 10 RPS, 5m |
| Stress | Evaluate elevated traffic | 10–50 RPS |
| Spike | Evaluate sudden traffic surges | 10–50–10 RPS |
| Soak | Detect long-term degradation | 10 RPS, 2h |
| Breakpoint | Estimate sustainable capacity | 10–60 RPS |
| Recovery | Verify performance after elevated traffic | 10–50–10 RPS |

## Common configuration

Save each JavaScript block in its indicated file in the same directory. Use only an authorized test environment. The default baseline is 10 RPS; thresholds and traffic levels are illustrative, not verified production requirements.

### `common.js`

```javascript
import http from 'k6/http';
import { check } from 'k6';

export const BASE_URL = __ENV.BASE_URL || 'http://stage.subfan.org/';

export const thresholds = {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<500', 'p(99)<1000'],
    checks: ['rate>0.99'],
    dropped_iterations: ['count==0'],
};

export function request() {
    const res = http.get(BASE_URL, {
        redirects: 0,
        timeout: '10s',
    });
    check(res, {
        'Status is 200': (r) => r.status === 200,
        'Response is not empty': (r) => !!r.body && r.body.length > 0,
    });
}
```

Acceptance criteria: error rate below 1%, p95 below 500 ms, p99 below 1 second, check success above 99%, and no dropped iterations.

## 1. Smoke Test

**Objective:** Verify basic functionality before larger tests.

**When to use:** After every deployment.

### `smoke.js`

```javascript
import { request, thresholds } from './common.js';

export const options = {
    thresholds,
    scenarios: {
        smoke: {
            executor: 'constant-arrival-rate',
            rate: 1,
            timeUnit: '1s',
            preAllocatedVUs: 2,
            maxVUs: 5,
            duration: '30s',
        },
    },
};

export default function () {
    request();
}
```

```bash
k6 run smoke.js
```

## 2. Average Load Test

**Objective:** Verify performance under expected normal traffic.

**When to use:** Before releases.

### `load.js`

```javascript
import { request, thresholds } from './common.js';

export const options = {
    thresholds,
    scenarios: {
        load: {
            executor: 'constant-arrival-rate',
            rate: 10,
            timeUnit: '1s',
            preAllocatedVUs: 20,
            maxVUs: 50,
            duration: '5m',
        },
    },
};

export default function () {
    request();
}
```

```bash
k6 run load.js
```

## 3. Stress Test

**Objective:** Evaluate stability and latency above normal traffic.

**When to use:** Before high-traffic events.

### `stress.js`

```javascript
import { request, thresholds } from './common.js';

export const options = {
    thresholds,
    scenarios: {
        stress: {
            executor: 'ramping-arrival-rate',
            startRate: 10,
            timeUnit: '1s',
            preAllocatedVUs: 50,
            maxVUs: 100,
            stages: [
                { duration: '1m', target: 20 },
                { duration: '2m', target: 20 },
                { duration: '1m', target: 30 },
                { duration: '2m', target: 30 },
                { duration: '1m', target: 50 },
                { duration: '2m', target: 50 },
                { duration: '1m', target: 0 },
            ],
        },
    },
};

export default function () {
    request();
}
```

```bash
k6 run stress.js
```

## 4. Spike Test

**Objective:** Evaluate sudden traffic surges and subsequent stabilization.

**When to use:** When validating autoscaling and caching.

### `spike.js`

```javascript
import { request, thresholds } from './common.js';

export const options = {
    thresholds,
    scenarios: {
        spike: {
            executor: 'ramping-arrival-rate',
            startRate: 10,
            timeUnit: '1s',
            preAllocatedVUs: 50,
            maxVUs: 100,
            stages: [
                { duration: '1m', target: 10 },
                { duration: '5s', target: 50 },
                { duration: '1m', target: 50 },
                { duration: '5s', target: 10 },
                { duration: '2m', target: 10 },
                { duration: '30s', target: 0 },
            ],
        },
    },
};

export default function () {
    request();
}
```

```bash
k6 run spike.js
```

## 5. Soak Test

**Objective:** Detect memory leaks, connection leaks and sustained performance degradation.

**When to use:** Before major releases or overnight.

### `soak.js`

```javascript
import { request, thresholds } from './common.js';

export const options = {
    thresholds,
    scenarios: {
        soak: {
            executor: 'constant-arrival-rate',
            rate: 10,
            timeUnit: '1s',
            preAllocatedVUs: 20,
            maxVUs: 50,
            duration: '2h',
        },
    },
};

export default function () {
    request();
}
```

```bash
k6 run soak.js
```

## 6. Breakpoint Test

**Objective:** Estimate maximum sustainable throughput within the configured range.

**When to use:** During controlled capacity planning.

### `breakpoint.js`

```javascript
import { request } from './common.js';

export const options = {
    thresholds: {
        http_req_failed: [{ threshold: 'rate<0.05', abortOnFail: true, delayAbortEval: '30s' }],
        http_req_duration: [{ threshold: 'p(95)<2000', abortOnFail: true, delayAbortEval: '30s' }],
        dropped_iterations: [{ threshold: 'count==0', abortOnFail: true, delayAbortEval: '30s' }],
    },
    scenarios: {
        breakpoint: {
            executor: 'ramping-arrival-rate',
            startRate: 10,
            timeUnit: '1s',
            preAllocatedVUs: 50,
            maxVUs: 150,
            stages: [
                { duration: '2m', target: 20 },
                { duration: '2m', target: 30 },
                { duration: '2m', target: 40 },
                { duration: '2m', target: 50 },
                { duration: '2m', target: 60 },
            ],
        },
    },
};

export default function () {
    request();
}
```

```bash
k6 run breakpoint.js
```

Abort thresholds are cumulative, not instantaneous. If no threshold fails at 60 RPS, the actual breakpoint remains unknown. Dropped iterations can indicate insufficient load-generator capacity.

## 7. Recovery Test

**Objective:** Verify that acceptable performance returns after elevated traffic.

**When to use:** After infrastructure changes or when validating resilience.

### `recovery.js`

```javascript
import { request } from './common.js';

export const options = {
    thresholds: {
        'http_req_duration{scenario:baseline}': ['p(95)<500'],
        'http_req_duration{scenario:recovery}': ['p(95)<500'],
        'http_req_failed{scenario:recovery}': ['rate<0.01'],
        dropped_iterations: ['count==0'],
    },
    scenarios: {
        baseline: {
            executor: 'constant-arrival-rate',
            rate: 10,
            timeUnit: '1s',
            duration: '2m',
            preAllocatedVUs: 20,
            maxVUs: 50,
            gracefulStop: '0s',
        },
        high_load: {
            executor: 'ramping-arrival-rate',
            startTime: '2m',
            startRate: 10,
            timeUnit: '1s',
            preAllocatedVUs: 50,
            maxVUs: 100,
            gracefulStop: '0s',
            stages: [
                { duration: '1m', target: 50 },
                { duration: '3m', target: 50 },
                { duration: '1m', target: 10 },
            ],
        },
        recovery: {
            executor: 'constant-arrival-rate',
            startTime: '7m',
            rate: 10,
            timeUnit: '1s',
            duration: '5m',
            preAllocatedVUs: 20,
            maxVUs: 50,
        },
    },
};

export default function () {
    request();
}
```

```bash
k6 run recovery.js
```

Recovery thresholds are evaluated separately from high-load thresholds. Zero graceful stop may interrupt in-flight requests at phase boundaries.

## Project structure

```text
k6-performance-tests/
├── common.js
├── smoke.js
├── load.js
├── stress.js
├── spike.js
├── soak.js
├── breakpoint.js
└── recovery.js
```

## Execution and reporting

```bash
k6 run -e BASE_URL=http://stage.subfan.org/ load.js
```

Export an HTML report using a compatible k6 version:

```bash
K6_WEB_DASHBOARD=true K6_WEB_DASHBOARD_EXPORT=report.html k6 run load.js
```

## Important metrics

| Metric | Description |
|---|---|
| `http_reqs` | Total HTTP requests |
| `http_req_duration` | HTTP request duration |
| `http_req_failed` | Failed request rate |
| `http_req_waiting` | Time to first byte |
| `http_req_connecting` | TCP connection establishment time |
| `http_req_tls_handshaking` | TLS handshake duration |
| `dropped_iterations` | Scheduled iterations that could not start |
| `vus` | Active virtual users |
| `vus_max` | Maximum available virtual users |
| `checks` | Functional validation success rate |
| `data_received` | Received data |
| `data_sent` | Transmitted data |

Monitor server CPU, memory, database connections, disk usage and latency trends alongside k6 metrics.

## Recommended schedule

| Test | Frequency |
|---|---|
| Smoke | Every deployment |
| Average Load | Every release |
| Stress | Before major releases |
| Spike | Before expected traffic surges |
| Soak | Weekly or overnight |
| Breakpoint | Controlled capacity planning |
| Recovery | After infrastructure changes |

## Limitations

These scripts have not been executed against the target. They test only the root endpoint, not complete user journeys. Adjust thresholds to actual SLOs and verify that HTTP 200 is the expected response. Run elevated-load tests only with authorization and resource monitoring.

[Official k6 documentation](https://grafana.com/docs/k6/latest/)
