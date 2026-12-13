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
