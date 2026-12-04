from django.urls import path

from . import views

urlpatterns = [
    path("healthz", views.healthz),
    path("readyz", views.readyz),
    path("price", views.price),
    path("metrics", views.metrics),
]
