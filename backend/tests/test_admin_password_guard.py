"""Password confirmation guard tests; runnable without a database."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import unittest
from types import SimpleNamespace
from unittest.mock import Mock, patch
from uuid import uuid4
from fastapi import HTTPException
from pydantic import ValidationError
from app.routes.content_admin import AccountAction, manage_account, main_admin
from app.core.password_hashing import hash_password

class AdminPasswordGuardTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.password = ' confirmation password '
        cls.hashed = hash_password(cls.password)

    def setUp(self):
        self.user = SimpleNamespace(id=uuid4(), role='admin', account_status='active')
        self.target = SimpleNamespace(id=uuid4(), role='user', account_status='active')
        self.db = Mock()
        self.db.scalar.side_effect = [SimpleNamespace(password_hash=self.hashed), self.target]
        self.limiter = Mock()
        self.payload = dict(action='tester', confirmation='NM000301', account_key=str(self.target.id), reason='Test', admin_password=self.password)

    def run_action(self):
        return manage_account('NM000301', AccountAction(**self.payload), self.user, self.limiter, self.db)

    def test_correct_password_without_recent_login(self):
        with patch('app.routes.content_admin.change_access', return_value='NM000151') as grant:
            self.assertEqual(self.run_action()['id'], 'NM000151')
            grant.assert_called_once()
            self.limiter.check.assert_called_once_with(str(self.user.id), scope='admin_password_confirmation', max_requests=10, window_seconds=300)

    def test_wrong_password_cannot_change_access(self):
        self.payload['admin_password'] = 'incorrect password'
        with patch('app.routes.content_admin.change_access') as grant:
            with self.assertRaises(HTTPException) as error: self.run_action()
            self.assertEqual(error.exception.status_code, 403)
            grant.assert_not_called()
            self.db.refresh.assert_not_called()

    def test_missing_password_rejected(self):
        del self.payload['admin_password']
        with self.assertRaises(ValidationError): AccountAction(**self.payload)

    def test_password_not_trimmed_or_exposed_in_repr(self):
        change = AccountAction(**self.payload)
        self.assertEqual(change.admin_password.get_secret_value(), self.password)
        self.assertNotIn(self.password, repr(change))

    def test_google_only_account_blocked(self):
        self.db.scalar.side_effect = [None]
        with self.assertRaises(HTTPException): self.run_action()
        self.db.execute.assert_not_called()

    def test_rate_limit_blocks_password_check(self):
        self.limiter.check.side_effect = HTTPException(429, 'Wait')
        with self.assertRaises(HTTPException): self.run_action()
        self.db.scalar.assert_not_called()

    def test_non_admin_still_blocked(self):
        self.user.role = 'content_admin'
        with self.assertRaises(HTTPException): main_admin(self.user)

if __name__ == '__main__': unittest.main()
