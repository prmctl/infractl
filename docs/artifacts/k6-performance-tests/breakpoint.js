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
