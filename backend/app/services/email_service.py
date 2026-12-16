"""Provider-abstracted transactional email delivery (Brevo and Resend providers)."""

from __future__ import annotations

import logging
from dataclasses import dataclass
from typing import Protocol

import httpx

from app.core.auth_config import AuthSettings

logger = logging.getLogger("nyaya_mitra.email")

BREVO_SMTP_EMAIL_ENDPOINT = "https://api.brevo.com/v3/smtp/email"
RESEND_EMAIL_ENDPOINT = "https://api.resend.com/emails"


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


def _has_control_chars(value: str) -> bool:
    return any(ord(ch) < 32 or ord(ch) == 127 for ch in value)


def _normalize_sender_config(
    *,
    api_key: str,
    from_address: str,
    from_name: str,
    missing_key_message: str = "Email provider API key is not configured.",
) -> tuple[str, str, str]:
    clean_key = (api_key or "").strip()
    clean_from = (from_address or "").strip()
    clean_name = (from_name or "Nyaya Mitra").replace("\r", " ").replace("\n", " ").strip()
    if not clean_name:
        clean_name = "Nyaya Mitra"

    if not clean_key or _has_control_chars(clean_key):
        raise EmailDeliveryError(missing_key_message)
    if (
        not clean_from
        or "@" not in clean_from
        or _has_control_chars(clean_from)
        or any(ch.isspace() for ch in clean_from)
    ):
        raise EmailDeliveryError("EMAIL_FROM_ADDRESS is not configured properly.")
    return clean_key, clean_from, clean_name


def _validate_message(message: EmailMessage) -> tuple[str, str, str, str]:
    to_email = (message.to_email or "").strip()
    if (
        not to_email
        or "@" not in to_email
        or _has_control_chars(to_email)
        or any(ch.isspace() for ch in to_email)
    ):
        raise EmailDeliveryError("Recipient email address is invalid.")

    subject = (message.subject or "").replace("\r", " ").replace("\n", " ").strip()
    if not subject:
        raise EmailDeliveryError("Email subject cannot be empty.")

    html_body = message.html_body or ""
    text_body = message.text_body or ""
    if not html_body.strip() and not text_body.strip():
        raise EmailDeliveryError("Email message body cannot be empty.")

    return to_email, subject, html_body, text_body


def _post_provider_json(
    *,
    provider_label: str,
    endpoint: str,
    headers: dict[str, str],
    payload: dict[str, object],
    timeout_seconds: float,
) -> httpx.Response:
    try:
        response = httpx.post(
            endpoint,
            json=payload,
            headers=headers,
            timeout=timeout_seconds,
        )
    except httpx.HTTPError as exc:
        # Never log headers, API keys, recipients, tokens, or payloads.
        logger.warning(
            "%s delivery transport failure: %s",
            provider_label,
            type(exc).__name__,
        )
        raise EmailDeliveryError(
            "Unable to deliver email through provider right now."
        ) from exc

    if response.status_code < 200 or response.status_code >= 300:
        # Never log provider secrets or response bodies containing tokens/PII.
        logger.warning(
            "%s rejected email delivery with status=%s",
            provider_label,
            response.status_code,
        )
        raise EmailDeliveryError("Email provider rejected the delivery request.")

    return response


class BrevoEmailProvider:
    """Brevo Transactional Email v3 HTTPS provider (`https://api.brevo.com/v3/smtp/email`)."""

    def __init__(
        self,
        *,
        api_key: str,
        from_address: str,
        from_name: str = "Nyaya Mitra",
        endpoint: str = BREVO_SMTP_EMAIL_ENDPOINT,
        timeout_seconds: float = 10.0,
    ) -> None:
        self.api_key, self.from_address, self.from_name = _normalize_sender_config(
            api_key=api_key,
            from_address=from_address,
            from_name=from_name,
            missing_key_message="BREVO_API_KEY is not configured.",
        )
        self.endpoint = endpoint
        self.timeout_seconds = timeout_seconds

    def send_email(self, message: EmailMessage) -> None:
        to_email, subject, html_body, text_body = _validate_message(message)
        payload: dict[str, object] = {
            "sender": {
                "name": self.from_name,
                "email": self.from_address,
            },
            "to": [{"email": to_email}],
            "subject": subject,
        }
        if html_body.strip():
            payload["htmlContent"] = html_body
        if text_body.strip():
            payload["textContent"] = text_body

        headers = {
            "api-key": self.api_key,
            "accept": "application/json",
            "content-type": "application/json",
        }
        _post_provider_json(
            provider_label="Brevo",
            endpoint=self.endpoint,
            headers=headers,
            payload=payload,
            timeout_seconds=self.timeout_seconds,
        )


class ResendEmailProvider:
    """Resend HTTPS REST API email provider (`https://api.resend.com/emails`)."""

    def __init__(
        self,
        *,
        api_key: str,
        from_address: str,
        from_name: str = "Nyaya Mitra",
        endpoint: str = RESEND_EMAIL_ENDPOINT,
        timeout_seconds: float = 10.0,
    ) -> None:
        self.api_key, self.from_address, self.from_name = _normalize_sender_config(
            api_key=api_key,
            from_address=from_address,
            from_name=from_name,
        )
        self.endpoint = endpoint
        self.timeout_seconds = timeout_seconds

    def send_email(self, message: EmailMessage) -> None:
        to_email, subject, html_body, text_body = _validate_message(message)
        sender = f"{self.from_name} <{self.from_address}>"
        payload = {
            "from": sender,
            "to": [to_email],
            "subject": subject,
            "html": html_body,
            "text": text_body,
        }
        headers = {
            "Authorization": f"Bearer {self.api_key}",
            "Content-Type": "application/json",
        }
        _post_provider_json(
            provider_label="Resend",
            endpoint=self.endpoint,
            headers=headers,
            payload=payload,
            timeout_seconds=self.timeout_seconds,
        )


def create_email_provider(settings: AuthSettings) -> EmailProvider:
    """Construct the configured transactional email provider, failing closed if missing."""
    provider_name = (settings.email_provider or "").strip().lower()
    if provider_name == "brevo":
        return BrevoEmailProvider(
            api_key=(settings.brevo_api_key or settings.email_api_key),
            from_address=settings.email_from_address,
            from_name=settings.email_from_name,
        )
    if provider_name == "resend":
        return ResendEmailProvider(
            api_key=settings.email_api_key,
            from_address=settings.email_from_address,
            from_name=settings.email_from_name,
        )
    if not provider_name:
        raise EmailDeliveryError("EMAIL_PROVIDER is not configured on the backend.")
    raise EmailDeliveryError(
        f"Unsupported EMAIL_PROVIDER configuration: {provider_name}."
    )
