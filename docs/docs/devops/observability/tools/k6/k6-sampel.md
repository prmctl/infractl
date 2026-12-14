

# K6 Tests


run test
```sh
k6 run test.js
```


```js
import http from 'k6/http';
import { check } from 'k6';

export const options = {
    scenarios: {
        load_test: {
            executor: 'constant-arrival-rate',
            rate: 10,
            timeUnit: '1s',
            duration: '1m',
            preAllocatedVUs: 20,
            maxVUs: 50,
        },
    },
};

export default function () {
    const res = http.get('https://example.com', {
        redirects: 0,
    });

    check(res, {
        'status is 200': (r) => r.status === 200,
    });
}

```




## Advance Test

```js

import http from 'k6/http';
import { check } from 'k6';
import { Rate, Trend } from 'k6/metrics';

const BASE_URL = __ENV.BASE_URL;

if (!BASE_URL) {
    throw new Error('BASE_URL is required');
}

const errorRate = new Rate('application_errors');
const ttfb = new Trend('ttfb', true);

http.setResponseCallback(
    http.expectedStatuses(200)
);

export const options = {
    discardResponseBodies: true,

    scenarios: {
        progressive_load: {
            executor: 'ramping-arrival-rate',

            startRate: 5,
            timeUnit: '1s',

            preAllocatedVUs: 150,
            maxVUs: 300,

            stages: [
                { duration: '30s', target: 25 },
                { duration: '30s', target: 50 },
                { duration: '1m', target: 100 },
                { duration: '1m', target: 150 },
                { duration: '3m', target: 150 },
                { duration: '30s', target: 0 },
            ],

            gracefulStop: '15s',
        },
    },

    thresholds: {
        http_req_duration: [
            'p(90)<500',
            'p(95)<800',
            'p(99)<1500',
        ],

        http_req_failed: [
            'rate<0.01',
            {
                threshold: 'rate<0.05',
                abortOnFail: true,
                delayAbortEval: '30s',
            },
        ],

        application_errors: [
            'rate<0.01',
        ],

        ttfb: [
            'p(95)<600',
        ],

        checks: [
            'rate>0.99',
        ],

        dropped_iterations: [
            'count==0',
            {
                threshold: 'count<50',
                abortOnFail: true,
                delayAbortEval: '30s',
            },
        ],
    },

    summaryTrendStats: [
        'avg',
        'min',
        'med',
        'max',
        'p(90)',
        'p(95)',
        'p(99)',
        'count',
    ],
};

export default function () {
    const res = http.get(BASE_URL, {
        redirects: 0,
        timeout: '5s',

        headers: {
            'Accept': 'text/html',
            'User-Agent': 'k6-load-test/1.0',
        },

        tags: {
            endpoint: 'homepage',
        },
    });

    const success = check(res, {
        'HTTP status is 200': (r) =>
            r.status === 200,
    });

    errorRate.add(!success);
    ttfb.add(res.timings.waiting);
}
```

```sh
K6_WEB_DASHBOARD=true K6_WEB_DASHBOARD_EXPORT=report.html k6 run -e BASE_URL=https://example.com --out json=metrics.json --summary-export=summary.json ./load-test.js
```

Html Result Dashboard
```sh
K6_WEB_DASHBOARD=true K6_WEB_DASHBOARD_EXPORT=report.html k6 run   -e BASE_URL=https://example.com   --summary-export=summary.json   ./load-test.js
```



```sh
http://localhost:5665
```

```sh
xdg-open report.html
```
Json Response
```sh
k6 run -e BASE_URL=https://example.com --summary-export=summary.json ./load-test.js
```

Json All Metric Response
```sh
k6 run -e BASE_URL=https://example.com --out json=metrics.json --summary-export=summary.json ./load-test.js
```


