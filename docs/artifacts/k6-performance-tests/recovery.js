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
