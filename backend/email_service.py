"""Provider-abstracted transactional email delivery (Resend initial provider)."""

from __future__ import annotations

import logging
from dataclasses import dataclass
from typing import Protocol

import httpx

from auth_config import AuthSettings

logger = logging.getLogger("nyaya_mitra.email")


class EmailDeliveryError(RuntimeError):
    """Raised cleanly when email delivery configuration or transport fails."""


@dataclass(frozen=True)
class EmailMessage:
    to_email: str
    subject: str
    html_body: str
    text_body: str


class EmailProvider(Protocol):
    """Abstract email transport so providers can be swapped without changing auth logic."""

    def send_email(self, message: EmailMessage) -> None: ...


class ResendEmailProvider:
    """Resend HTTPS REST API email provider (`https://api.resend.com/emails`)."""

    def __init__(
        self,
        *,
        api_key: str,
        from_address: str,
        from_name: str = "Nyaya Mitra",
        endpoint: str = "https://api.resend.com/emails",
        timeout_seconds: float = 10.0,
    ) -> None:
        self.api_key = (api_key or "").strip()
        self.from_address = (from_address or "").strip()
        self.from_name = (from_name or "Nyaya Mitra").strip() or "Nyaya Mitra"
        self.endpoint = endpoint
        self.timeout_seconds = timeout_seconds

        if not self.api_key:
            raise EmailDeliveryError("Email provider API key is not configured.")
        if not self.from_address or "@" not in self.from_address:
            raise EmailDeliveryError("EMAIL_FROM_ADDRESS is not configured properly.")

    def send_email(self, message: EmailMessage) -> None:
        sender = f"{self.from_name} <{self.from_address}>"
        payload = {
            "from": sender,
            "to": [message.to_email],
            "subject": message.subject,
            "html": message.html_body,
            "text": message.text_body,
        }
        headers = {
            "Authorization": f"Bearer {self.api_key}",
            "Content-Type": "application/json",
        }

        try:
            response = httpx.post(
                self.endpoint,
                json=payload,
                headers=headers,
                timeout=self.timeout_seconds,
            )
        except httpx.HTTPError as exc:
            logger.warning("Resend delivery transport failure: %s", type(exc).__name__)
            raise EmailDeliveryError(
                "Unable to deliver email through provider right now."
            ) from exc

        if response.status_code < 200 or response.status_code >= 300:
            # Never log provider secrets or response bodies containing tokens/PII.
            logger.warning(
                "Resend rejected email delivery with status=%s", response.status_code
            )
            raise EmailDeliveryError(
                "Email provider rejected the delivery request."
            )


def create_email_provider(settings: AuthSettings) -> EmailProvider:
    """Construct the configured transactional email provider, failing closed if missing."""
    provider_name = (settings.email_provider or "").strip().lower()
    if provider_name == "resend":
        return ResendEmailProvider(
            api_key=settings.email_api_key,
            from_address=settings.email_from_address,
            from_name=settings.email_from_name,
        )
    if not provider_name:
        raise EmailDeliveryError(
            "EMAIL_PROVIDER is not configured on the backend."
        )
    raise EmailDeliveryError(
        f"Unsupported EMAIL_PROVIDER configuration: {provider_name}."
    )
