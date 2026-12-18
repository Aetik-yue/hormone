"""Compare a public APK URL with a mirror using bounded, in-memory downloads.

This measures this computer's current network path, not every user's network.
It never installs an APK or treats a sample as a full-file integrity check.
"""

import argparse
import json
import time
from urllib.parse import urlsplit
from urllib.request import Request, urlopen


def public_https_url(value):
    url = urlsplit(value)
    if (url.scheme != 'https' or not url.hostname or url.username or
            url.password or url.query or url.fragment):
        raise ValueError('Use a public HTTPS URL without credentials, query, or fragment.')
    return value


def measure(url, *, sample_bytes=4 * 1024 * 1024, seconds=15):
    public_https_url(url)
    if sample_bytes <= 0 or seconds <= 0:
        raise ValueError('Sample size and time limit must be positive.')
    request = Request(url, headers={
        'User-Agent': 'Hormone-Update-Benchmark',
        'Range': f'bytes=0-{sample_bytes - 1}',
        'Accept-Encoding': 'identity',
    })
    started = time.monotonic()
    received = 0
    first_byte = None
    result = {'url': url, 'bytes': 0, 'status': 'failed'}
    try:
        # Socket timeout also bounds a read that stalls after the deadline check.
        with urlopen(request, timeout=seconds) as response:
            if urlsplit(response.geturl()).scheme != 'https':
                raise ValueError('Refusing a download redirected to HTTP.')
            if response.status not in (200, 206):
                raise ValueError(f'Unexpected HTTP status: {response.status}')
            result['http_status'] = response.status
            while received < sample_bytes:
                if time.monotonic() - started >= seconds:
                    break
                chunk = response.read(min(64 * 1024, sample_bytes - received))
                if not chunk:
                    break
                if first_byte is None:
                    first_byte = time.monotonic() - started
                received += len(chunk)
        result['status'] = 'sample_complete' if received == sample_bytes else 'partial'
    except Exception as error:
        # Do not expose a redirect's potentially signed URL in error messages.
        result['error'] = type(error).__name__
    elapsed = max(time.monotonic() - started, 0.000001)
    result.update({
        'bytes': received,
        'elapsed_seconds': round(elapsed, 3),
        'first_chunk_seconds': None if first_byte is None else round(first_byte, 3),
        'mib_per_second_including_connect': round(received / 1024**2 / elapsed, 3),
    })
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--github-url', required=True, type=public_https_url)
    parser.add_argument('--mirror-url', type=public_https_url)
    parser.add_argument('--sample-mib', type=int, default=4, choices=range(1, 17))
    parser.add_argument('--seconds', type=int, default=15, choices=range(1, 61))
    parser.add_argument('--rounds', type=int, default=3, choices=range(1, 6))
    args = parser.parse_args()
    urls = [('github', args.github_url)]
    if args.mirror_url:
        urls.append(('mirror', args.mirror_url))
    for round_number in range(1, args.rounds + 1):
        # Alternate order to reduce a consistent first-request bias.
        for name, url in urls if round_number % 2 else reversed(urls):
            result = measure(url, sample_bytes=args.sample_mib * 1024**2,
                             seconds=args.seconds)
            print(json.dumps({'source': name, 'round': round_number, **result}), flush=True)


if __name__ == '__main__':
    main()
