import os

from django.core.management.utils import get_random_secret_key

DEBUG = False

# The app keeps no state, so a fresh random key at every start is safe.
SECRET_KEY = os.environ.get("DJANGO_SECRET_KEY") or get_random_secret_key()

# Kubernetes probes call the pod IP, so we cannot list host names here.
ALLOWED_HOSTS = os.environ.get("ALLOWED_HOSTS", "*").split(",")

# No database, admin, auth, sessions or templates: just the API.
DATABASES = {}
INSTALLED_APPS = []
MIDDLEWARE = ["priceapi.metrics.MetricsMiddleware"]
ROOT_URLCONF = "priceapi.urls"
WSGI_APPLICATION = "priceapi.wsgi.application"
DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"

# Share of /price requests that fail on purpose (0.0 to 1.0). Used by demo 2.
FAILURE_RATE = float(os.environ.get("FAILURE_RATE", "0"))
