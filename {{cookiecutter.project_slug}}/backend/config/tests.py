from django.test import TestCase
from django.urls import reverse


class HealthTests(TestCase):
    def test_database_is_reachable(self):
        with self.assertNumQueries(1):
            response = self.client.get(reverse("health"))
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), {"status": "ok"})

    def test_post_is_rejected(self):
        self.assertEqual(self.client.post(reverse("health")).status_code, 405)
