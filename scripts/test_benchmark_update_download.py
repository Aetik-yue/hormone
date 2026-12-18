import io
import unittest
from unittest.mock import patch

from benchmark_update_download import measure, public_https_url


class Response(io.BytesIO):
    status = 200

    def geturl(self):
        return 'https://downloads.example/app.apk'


class DownloadBenchmarkTest(unittest.TestCase):
    def test_server_ignoring_range_does_not_download_the_entire_file(self):
        response = Response(b'x' * 10000)
        with patch('benchmark_update_download.urlopen', return_value=response) as opened:
            result = measure('https://downloads.example/app.apk', sample_bytes=100)
        self.assertEqual(result['bytes'], 100)
        self.assertEqual(result['status'], 'sample_complete')
        self.assertEqual(opened.call_args.args[0].headers['Range'], 'bytes=0-99')
        self.assertTrue(response.closed)

    def test_truncated_response_is_reported_as_partial(self):
        with patch('benchmark_update_download.urlopen', return_value=Response(b'abc')):
            result = measure('https://downloads.example/app.apk', sample_bytes=100)
        self.assertEqual(result['status'], 'partial')
        self.assertEqual(result['bytes'], 3)

    def test_connection_failure_is_not_reported_as_successful_measurement(self):
        with patch('benchmark_update_download.urlopen', side_effect=TimeoutError('secret URL')):
            result = measure('https://downloads.example/app.apk')
        self.assertEqual(result['status'], 'failed')
        self.assertEqual(result['bytes'], 0)
        self.assertEqual(result['error'], 'TimeoutError')
        self.assertNotIn('secret URL', str(result))

    def test_http_redirect_is_rejected_before_reading(self):
        response = Response(b'abc')
        response.geturl = lambda: 'http://downloads.example/app.apk'
        with patch('benchmark_update_download.urlopen', return_value=response):
            result = measure('https://downloads.example/app.apk')
        self.assertEqual(result['status'], 'failed')
        self.assertEqual(result['bytes'], 0)

    def test_private_or_non_https_inputs_are_rejected(self):
        for url in ('http://example.com/app.apk', 'https://u:p@example.com/app.apk',
                    'https://example.com/app.apk?token=secret', 'https:///app.apk'):
            with self.subTest(url=url), self.assertRaises(ValueError):
                public_https_url(url)


if __name__ == '__main__':
    unittest.main()
