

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