"""Editorial transactional OTP & account-security email templates for Nyaya Mitra.

Authentication emails use 6-digit single-use verification codes only and never
include clickable authentication or password-reset links.
"""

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
        This security email was sent by Nyaya Mitra. Never share verification or password-reset codes with anyone.
      </td>
    </tr>
  </table>
</body>
</html>"""


def _render_otp_email(
    *,
    subject: str,
    heading: str,
    display_name: str,
    lead_sentence: str,
    otp_code: str,
    expires_minutes: int,
    ignore_note: str,
) -> RenderedEmail:
    clean_name = (display_name or "Reader").strip() or "Reader"
    safe_name = html.escape(clean_name, quote=True)
    safe_heading = html.escape(heading, quote=True)
    safe_lead = html.escape(lead_sentence, quote=True)
    safe_otp = html.escape((otp_code or "").strip(), quote=True)
    safe_ignore = html.escape(ignore_note, quote=True)

    body_html = f"""
<h1 style="margin:0 0 12px 0;font-size:20px;color:#14243B;">{safe_heading}</h1>
<p style="margin:0 0 14px 0;font-size:15px;line-height:1.6;color:#2A3950;">
  Hello {safe_name},
</p>
<p style="margin:0 0 20px 0;font-size:15px;line-height:1.6;color:#2A3950;">
  {safe_lead} This single-use code expires in <strong>{expires_minutes} minutes</strong>.
</p>
<div style="margin:0 0 20px 0;padding:18px 20px;background-color:#FBF7EF;border:1px solid #DEC89E;border-radius:10px;text-align:center;">
  <div style="font-size:11px;font-weight:700;letter-spacing:1.6px;text-transform:uppercase;color:#916722;margin-bottom:8px;">
    One-Time Verification Code
  </div>
  <div style="font-family:'SFMono-Regular',Consolas,'Liberation Mono',Menlo,monospace;font-size:32px;font-weight:800;letter-spacing:8px;color:#14243B;line-height:1.2;">
    {safe_otp}
  </div>
</div>
<p style="margin:0 0 10px 0;font-size:13px;line-height:1.5;color:#2A3950;">
  Enter this 6-digit code directly inside the Nyaya Mitra app. For your security, never share this code with anyone, including anyone claiming to represent Nyaya Mitra.
</p>
<p style="margin:0;font-size:13px;line-height:1.5;color:#5B6779;">
  {safe_ignore}
</p>"""

    text_body = (
        f"Hello {clean_name},\n\n"
        f"{lead_sentence}\n\n"
        f"Your 6-digit Nyaya Mitra code: {otp_code.strip()}\n\n"
        f"This single-use code expires in {expires_minutes} minutes.\n"
        "Enter it directly inside the Nyaya Mitra app and never share it with anyone.\n\n"
        f"{ignore_note}\n"
    )
    return RenderedEmail(
        subject=subject,
        html_body=_wrap_editorial_email(title=subject, body_html=body_html),
        text_body=text_body,
    )


def render_verification_otp_email(
    *,
    display_name: str,
    otp_code: str,
    expires_minutes: int = 5,
) -> RenderedEmail:
    return _render_otp_email(
        subject="Your Nyaya Mitra email verification code",
        heading="Verify your email address",
        display_name=display_name,
        lead_sentence="Use the 6-digit code below to verify your email address and activate your Nyaya Mitra account.",
        otp_code=otp_code,
        expires_minutes=expires_minutes,
        ignore_note="If you did not create a Nyaya Mitra account, you can safely ignore this email.",
    )


def render_password_reset_otp_email(
    *,
    display_name: str,
    otp_code: str,
    expires_minutes: int = 5,
) -> RenderedEmail:
    return _render_otp_email(
        subject="Your Nyaya Mitra password reset code",
        heading="Password reset verification code",
        display_name=display_name,
        lead_sentence="Use the 6-digit code below inside the Nyaya Mitra app to verify your password reset request.",
        otp_code=otp_code,
        expires_minutes=expires_minutes,
        ignore_note="If you did not request a password reset, you can safely ignore this email and your existing password will remain unchanged.",
    )


def render_password_changed_email(
    *,
    display_name: str,
    changed_at_utc: datetime,
) -> RenderedEmail:
    clean_name = (display_name or "Reader").strip() or "Reader"
    safe_name = html.escape(clean_name, quote=True)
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
  If you did not authorize this change, use Forgot Password inside Nyaya Mitra immediately to reset your password and revoke all active sessions.
</p>"""

    text_body = (
        f"Hello {clean_name},\n\n"
        f"Your Nyaya Mitra account password was changed on {ts_utc}.\n"
        "Other active device sessions were signed out automatically.\n"
        "If you did not authorize this change, use Forgot Password immediately to reset your password and revoke all active sessions.\n"
    )
    return RenderedEmail(
        subject=subject,
        html_body=_wrap_editorial_email(title=subject, body_html=body_html),
        text_body=text_body,
    )
