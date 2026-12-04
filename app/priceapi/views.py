import random

from django.conf import settings
from django.http import HttpResponse, JsonResponse
from prometheus_client import CONTENT_TYPE_LATEST, generate_latest


def healthz(request):
    return JsonResponse({"status": "ok"})


def readyz(request):
    return JsonResponse({"status": "ready"})


def price(request):
    if random.random() < settings.FAILURE_RATE:
        return JsonResponse({"error": "simulated failure"}, status=500)
    return JsonResponse({"price": round(random.uniform(10, 100), 2), "currency": "USD"})


def metrics(request):
    return HttpResponse(generate_latest(), content_type=CONTENT_TYPE_LATEST)
