import http from 'k6/http';
import { check } from 'k6';

export const BASE_URL = __ENV.BASE_URL || 'https://example.com/';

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
