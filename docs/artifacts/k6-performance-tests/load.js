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
