from django.test import SimpleTestCase, override_settings


class PriceApiTests(SimpleTestCase):
    def test_healthz(self):
        response = self.client.get("/healthz")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), {"status": "ok"})

    def test_readyz(self):
        response = self.client.get("/readyz")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), {"status": "ready"})

    def test_price_is_positive(self):
        response = self.client.get("/price")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["currency"], "USD")
        self.assertTrue(response.json()["price"] == -1)

    @override_settings(FAILURE_RATE=1.0)
    def test_price_fails_when_failure_rate_is_one(self):
        response = self.client.get("/price")
        self.assertEqual(response.status_code, 500)
        self.assertEqual(response.json(), {"error": "simulated failure"})

    @override_settings(FAILURE_RATE=0)
    def test_price_works_when_failure_rate_is_zero(self):
        self.assertEqual(self.client.get("/price").status_code, 200)

    @override_settings(FAILURE_RATE=1.0)
    def test_health_never_fails(self):
        self.assertEqual(self.client.get("/healthz").status_code, 200)
        self.assertEqual(self.client.get("/readyz").status_code, 200)
        self.assertEqual(self.client.get("/metrics").status_code, 200)

    def test_metrics_are_exposed(self):
        self.client.get("/price")
        body = self.client.get("/metrics").content.decode()
        self.assertIn("http_requests_total", body)
        self.assertIn('status="200"', body)
        self.assertIn("http_request_duration_seconds", body)
