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
