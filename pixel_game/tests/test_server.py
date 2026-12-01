"""Run with python -m unittest discover -s pixel_game/tests -p test_server.py."""
import http.client
import importlib.util
from pathlib import Path
import threading
import unittest
from http.server import ThreadingHTTPServer

spec = importlib.util.spec_from_file_location('pixel_server', Path(__file__).resolve().parents[1] / 'run.py')
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class LocalServerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.server = ThreadingHTTPServer(('127.0.0.1', 0), module.GameHandler)
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()
        cls.server.server_close()
        cls.thread.join()

    def request(self, path, method='GET', host=None):
        conn = http.client.HTTPConnection('127.0.0.1', self.server.server_port, timeout=5)
        conn.request(method, path, headers={'Host': host or f'127.0.0.1:{self.server.server_port}'})
        response = conn.getresponse()
        result = (response.status, dict(response.getheaders()), response.read())
        conn.close()
        return result

    def test_all_assets_and_correct_module_mime(self):
        for path, (_, mime) in module.ASSETS.items():
            status, headers, data = self.request(path)
            self.assertEqual(status, 200)
            self.assertEqual(headers['Content-Type'], mime)
            self.assertTrue(data)
            self.assertEqual(headers['X-Content-Type-Options'], 'nosniff')
        self.assertIn('lang="ar" dir="rtl"', self.request('/')[2].decode())

    def test_no_repository_or_runtime_files(self):
        for path in ['/../AGENTS.md', '/%2e%2e/AGENTS.md', '/.git/config', '/run.py', '/tests/', '/save.sqlite', '/unknown']:
            self.assertEqual(self.request(path)[0], 404)

    def test_no_remote_host_or_mutations(self):
        self.assertEqual(self.request('/', host='attacker.example')[0], 403)
        self.assertEqual(self.request('/', method='POST')[0], 404)

    def test_head_query_and_no_network_policy(self):
        status, headers, body = self.request('/game.mjs?v=1', method='HEAD')
        self.assertEqual(status, 200)
        self.assertEqual(body, b'')
        self.assertIn("connect-src 'self'", headers['Content-Security-Policy'])


if __name__ == '__main__':
    unittest.main()
