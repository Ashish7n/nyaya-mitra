"""Editorial transactional email templates for Nyaya Mitra account security."""

from __future__ import annotations

import html
from dataclasses import dataclass
from datetime import datetime, timezone


@dataclass(frozen=True)
class RenderedEmail:
    subject: str
    html_body: str
    text_body: str


def _wrap_editorial_email(*, title: str, body_html: str) -> str:
    safe_title = html.escape(title, quote=True)
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>{safe_title}</title>
</head>
<body style="margin:0;padding:24px;background-color:#FBF7EF;color:#14243B;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;">
  <table role="presentation" cellpadding="0" cellspacing="0" width="100%" style="max-width:560px;margin:0 auto;background-color:#FFFFFF;border:1px solid #E5D9C3;border-radius:12px;overflow:hidden;">
    <tr>
      <td style="padding:20px 28px;background-color:#14243B;color:#FBF7EF;">
        <div style="font-size:18px;font-weight:700;letter-spacing:0.3px;">Nyaya Mitra</div>
        <div style="font-size:12px;color:#E7C78C;margin-top:2px;">Indian Legal Reference &bull; Account Security</div>
      </td>
    </tr>
    <tr>
      <td style="padding:28px;">
        {body_html}
      </td>
    </tr>
    <tr>
      <td style="padding:16px 28px;background-color:#F6EFE0;border-top:1px solid #E5D9C3;font-size:12px;line-height:1.5;color:#5B6779;">
        This security email was sent by Nyaya Mitra. Never forward verification or password-reset links to anyone.
      </td>
    </tr>
  </table>
</body>
</html>"""


def render_verification_email(
    *,
    display_name: str,
    verification_url: str,
    expires_hours: int = 24,
) -> RenderedEmail:
    safe_name = html.escape((display_name or "Reader").strip() or "Reader", quote=True)
    safe_url = html.escape(verification_url, quote=True)
    subject = "Verify your Nyaya Mitra email address"

    body_html = f"""
<h1 style="margin:0 0 12px 0;font-size:20px;color:#14243B;">Verify your email address</h1>
<p style="margin:0 0 14px 0;font-size:15px;line-height:1.6;color:#2A3950;">
  Hello {safe_name},
</p>
<p style="margin:0 0 20px 0;font-size:15px;line-height:1.6;color:#2A3950;">
  Confirm your email address to activate your Nyaya Mitra account. This single-use verification link remains valid for <strong>{expires_hours} hours</strong>.
</p>
<p style="margin:0 0 22px 0;">
  <a href="{safe_url}" style="display:inline-block;padding:12px 22px;background-color:#14243B;color:#FFFFFF;text-decoration:none;font-weight:600;font-size:14px;border-radius:8px;">
    Verify Email Address
  </a>
</p>
<p style="margin:0 0 10px 0;font-size:13px;line-height:1.5;color:#5B6779;">
  If the button does not open, copy and paste this link into your browser:
</p>
<p style="margin:0 0 16px 0;font-size:12px;line-height:1.5;word-break:break-all;color:#14243B;background-color:#FBF7EF;padding:10px 12px;border-radius:6px;border:1px solid #E5D9C3;">
  {safe_url}
</p>
<p style="margin:0;font-size:13px;line-height:1.5;color:#5B6779;">
  If you did not create a Nyaya Mitra account, you can safely ignore this email.
</p>"""

    text_body = (
        f"Hello {(display_name or 'Reader').strip()},\n\n"
        f"Verify your email address to activate your Nyaya Mitra account.\n"
        f"This single-use link expires in {expires_hours} hours:\n\n"
        f"{verification_url}\n\n"
        "If you did not create a Nyaya Mitra account, you can ignore this email.\n"
    )
    return RenderedEmail(
        subject=subject,
        html_body=_wrap_editorial_email(title=subject, body_html=body_html),
        text_body=text_body,
    )


def render_password_reset_email(
    *,
    display_name: str,
    reset_url: str,
    expires_minutes: int = 60,
) -> RenderedEmail:
    safe_name = html.escape((display_name or "Reader").strip() or "Reader", quote=True)
    safe_url = html.escape(reset_url, quote=True)
    subject = "Reset your Nyaya Mitra password"

    body_html = f"""
<h1 style="margin:0 0 12px 0;font-size:20px;color:#14243B;">Password reset request</h1>
<p style="margin:0 0 14px 0;font-size:15px;line-height:1.6;color:#2A3950;">
  Hello {safe_name},
</p>
<p style="margin:0 0 20px 0;font-size:15px;line-height:1.6;color:#2A3950;">
  We received a request to reset the password for your Nyaya Mitra account. This single-use reset link expires in <strong>{expires_minutes} minutes</strong>.
</p>
<p style="margin:0 0 22px 0;">
  <a href="{safe_url}" style="display:inline-block;padding:12px 22px;background-color:#C5964C;color:#14243B;text-decoration:none;font-weight:700;font-size:14px;border-radius:8px;">
    Reset Password
  </a>
</p>
<p style="margin:0 0 10px 0;font-size:13px;line-height:1.5;color:#5B6779;">
  If the button does not open, copy and paste this link into your browser:
</p>
<p style="margin:0 0 16px 0;font-size:12px;line-height:1.5;word-break:break-all;color:#14243B;background-color:#FBF7EF;padding:10px 12px;border-radius:6px;border:1px solid #E5D9C3;">
  {safe_url}
</p>
<p style="margin:0;font-size:13px;line-height:1.5;color:#5B6779;">
  If you did not request a password reset, you can ignore this email and your existing password will remain unchanged.
</p>"""

    text_body = (
        f"Hello {(display_name or 'Reader').strip()},\n\n"
        f"We received a request to reset your Nyaya Mitra password.\n"
        f"This single-use link expires in {expires_minutes} minutes:\n\n"
        f"{reset_url}\n\n"
        "If you did not request a reset, you can ignore this message.\n"
    )
    return RenderedEmail(
        subject=subject,
        html_body=_wrap_editorial_email(title=subject, body_html=body_html),
        text_body=text_body,
    )


def render_password_changed_email(
    *,
    display_name: str,
    changed_at_utc: datetime,
) -> RenderedEmail:
    safe_name = html.escape((display_name or "Reader").strip() or "Reader", quote=True)
    ts_utc = changed_at_utc.astimezone(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    safe_ts = html.escape(ts_utc, quote=True)
    subject = "Your Nyaya Mitra password was changed"

    body_html = f"""
<h1 style="margin:0 0 12px 0;font-size:20px;color:#14243B;">Password changed</h1>
<p style="margin:0 0 14px 0;font-size:15px;line-height:1.6;color:#2A3950;">
  Hello {safe_name},
</p>
<p style="margin:0 0 14px 0;font-size:15px;line-height:1.6;color:#2A3950;">
  This is a confirmation that the password on your Nyaya Mitra account was changed on <strong>{safe_ts}</strong>.
</p>
<p style="margin:0 0 14px 0;font-size:15px;line-height:1.6;color:#2A3950;">
  Other active device sessions were signed out automatically.
</p>
<p style="margin:0;font-size:13px;line-height:1.5;color:#9F2D2D;">
  If you did not authorize this change, use Forgot Password immediately to reset your password and revoke all active sessions.
</p>"""

    text_body = (
        f"Hello {(display_name or 'Reader').strip()},\n\n"
        f"Your Nyaya Mitra account password was changed on {ts_utc}.\n"
        "Other active device sessions were signed out automatically.\n"
        "If you did not authorize this change, reset your password immediately.\n"
    )
    return RenderedEmail(
        subject=subject,
        html_body=_wrap_editorial_email(title=subject, body_html=body_html),
        text_body=text_body,
    )
