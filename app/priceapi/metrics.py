import time

from prometheus_client import Counter, Histogram

REQUESTS = Counter("http_requests_total", "HTTP requests", ["method", "path", "status"])
DURATION = Histogram("http_request_duration_seconds", "Request duration in seconds", ["path"])


class MetricsMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        start = time.perf_counter()
        response = self.get_response(request)
        # Unknown URLs share one label, so scanners cannot create endless series.
        path = request.path if request.resolver_match else "unmatched"
        REQUESTS.labels(request.method, path, str(response.status_code)).inc()
        DURATION.labels(path).observe(time.perf_counter() - start)
        return response
