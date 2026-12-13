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
