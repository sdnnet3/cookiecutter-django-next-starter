from django.contrib.auth.models import Group, User
from django.test import TestCase
from django.urls import reverse


class AdminTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        cls.admin = User.objects.create_superuser(username="test-admin", password=None)
        cls.group = Group.objects.create(name="Test group")

    def test_login_branding(self):
        page = self.client.get(reverse("admin:login"))
        self.assertContains(page, "{{ cookiecutter.project_name }}")
        self.assertContains(page, "unfold/")

    def test_nonstaff_cannot_access_user_list(self):
        self.client.force_login(User.objects.create_user(username="reader"))
        self.assertEqual(self.client.get(reverse("admin:auth_user_changelist")).status_code, 302)

    def test_staff_forms_render(self):
        self.client.force_login(self.admin)
        for name, args in [
            ("index", []),
            ("auth_user_add", []),
            ("auth_user_change", [self.admin.pk]),
            ("auth_user_password_change", [self.admin.pk]),
            ("auth_group_add", []),
            ("auth_group_change", [self.group.pk]),
        ]:
            with self.subTest(name=name):
                page = self.client.get(reverse("admin:" + name, args=args))
                self.assertContains(page, "unfold/")
                self.assertContains(page, "{{ cookiecutter.project_name }}")
