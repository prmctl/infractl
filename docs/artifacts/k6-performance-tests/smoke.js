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
