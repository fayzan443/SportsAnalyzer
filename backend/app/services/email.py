import asyncio
import logging
from email.mime.multipart import MIMEMultipart
from email.mime.text import MIMEText

from app.core.config import settings

logger = logging.getLogger(__name__)

SMTP_TIMEOUT_SECONDS = 15


def _html_wrapper(title: str, body_text: str) -> str:
    paragraphs = "".join(f"<p style='margin:0 0 12px;line-height:1.5'>{line}</p>" for line in body_text.split("\n") if line.strip())
    return f"""<!DOCTYPE html>
<html><body style="font-family:Arial,sans-serif;background:#0b0f14;color:#e8eef5;padding:24px">
  <div style="max-width:520px;margin:0 auto;background:#151b24;border-radius:12px;padding:24px">
    <h2 style="margin:0 0 16px;color:#ccff00">{title}</h2>
    {paragraphs}
    <p style="margin:24px 0 0;font-size:12px;color:#8b98a8">EkkoU · AI sports coaching</p>
  </div>
</body></html>"""


def _send_smtp(to: str, subject: str, body: str) -> None:
    import smtplib

    msg = MIMEMultipart("alternative")
    msg["Subject"] = subject
    msg["From"] = settings.email_from
    msg["To"] = to
    msg.attach(MIMEText(body, "plain"))
    msg.attach(MIMEText(_html_wrapper(subject, body), "html"))

    if settings.smtp_port == 465:
        with smtplib.SMTP_SSL(settings.smtp_host, settings.smtp_port, timeout=SMTP_TIMEOUT_SECONDS) as server:
            if settings.smtp_user:
                server.login(settings.smtp_user, settings.smtp_password)
            server.send_message(msg)
    else:
        with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=SMTP_TIMEOUT_SECONDS) as server:
            server.ehlo()
            server.starttls()
            server.ehlo()
            if settings.smtp_user:
                server.login(settings.smtp_user, settings.smtp_password)
            server.send_message(msg)


def _otp_preview(body: str) -> str:
    """Avoid logging full email bodies that contain OTP codes in production."""
    if settings.app_env in ("production", "prod", "staging"):
        return "[redacted]"
    return body


async def send_email(to: str, subject: str, body: str) -> bool:
    """Send email via SMTP. Returns True if sent, False if dev log-only."""
    if not settings.smtp_host:
        logger.warning(
            "SMTP_HOST is not set — email not sent to=%s subject=%s body=%s",
            to,
            subject,
            _otp_preview(body),
        )
        return False

    if not settings.smtp_password and settings.smtp_user:
        logger.warning(
            "SMTP_PASSWORD is empty — email not sent to=%s subject=%s body=%s",
            to,
            subject,
            _otp_preview(body),
        )
        return False

    try:
        await asyncio.to_thread(_send_smtp, to, subject, body)
        logger.info("Email sent to=%s subject=%s", to, subject)
        return True
    except Exception:
        logger.exception(
            "Failed to send email to=%s subject=%s body=%s",
            to,
            subject,
            _otp_preview(body),
        )
        raise
