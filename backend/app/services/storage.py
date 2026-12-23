import uuid
from pathlib import Path

from app.core.config import settings


class StorageService:
    def __init__(self) -> None:
        self.use_local = settings.use_local_storage
        self.client = None
        self._root = Path(settings.local_storage_path).resolve()
        if not self.use_local:
            import boto3
            from botocore.config import Config

            self.client = boto3.client(
                "s3",
                aws_access_key_id=settings.aws_access_key_id or None,
                aws_secret_access_key=settings.aws_secret_access_key or None,
                region_name=settings.aws_region,
                endpoint_url=settings.s3_endpoint_url or None,
                config=Config(signature_version="s3v4"),
            )
        else:
            self._root.mkdir(parents=True, exist_ok=True)

    @property
    def _api_base(self) -> str:
        base = (settings.api_public_url or "").rstrip("/")
        # Never hand phones a loopback/LAN-only URL for uploads/streams.
        if (
            not base
            or "127.0.0.1" in base
            or "localhost" in base
            or base.endswith(":8000")
        ):
            base = "http://149.102.159.253/sportsanalyzer/api"
        # API_PUBLIC_URL must be .../sportsanalyzer/api (no /v1). Strip if mis-set.
        if base.endswith("/v1"):
            base = base[:-3].rstrip("/")
        return base

    def sanitize_key(self, s3_key: str) -> str:
        key = (s3_key or "").replace("\\", "/").lstrip("/")
        parts = [p for p in key.split("/") if p and p != "." and p != ".."]
        if not parts:
            raise ValueError("Invalid storage key")
        return "/".join(parts)

    def generate_key(self, prefix: str, filename: str) -> str:
        ext = Path(filename).suffix or ".mp4"
        return f"{prefix}/{uuid.uuid4()}{ext}"

    def get_presigned_upload_url(self, s3_key: str, content_type: str, expires: int = 900) -> str:
        key = self.sanitize_key(s3_key)
        if self.use_local:
            from app.services.media_tokens import append_media_token

            from urllib.parse import quote

            ct = quote(content_type or "application/octet-stream", safe="")
            base = f"{self._api_base}/v1/videos/local-upload/{key}?content_type={ct}"
            return append_media_token(base, key, expires_in=expires)
        return self.client.generate_presigned_url(
            "put_object",
            Params={"Bucket": settings.s3_bucket_name, "Key": key, "ContentType": content_type},
            ExpiresIn=expires,
        )

    def get_presigned_download_url(self, s3_key: str, expires: int = 900) -> str:
        key = self.sanitize_key(s3_key)
        cdn = (settings.cdn_base_url or "").rstrip("/")
        if cdn:
            return f"{cdn}/{key}"
        if self.use_local:
            from app.services.media_tokens import append_media_token

            base = f"{self._api_base}/v1/videos/local-download/{key}"
            return append_media_token(base, key, expires_in=expires)
        return self.client.generate_presigned_url(
            "get_object",
            Params={"Bucket": settings.s3_bucket_name, "Key": key},
            ExpiresIn=expires,
        )

    def get_local_path(self, s3_key: str) -> Path:
        key = self.sanitize_key(s3_key)
        path = (self._root / key).resolve()
        try:
            path.relative_to(self._root)
        except ValueError as exc:
            raise ValueError("Path escapes storage root") from exc
        path.parent.mkdir(parents=True, exist_ok=True)
        return path

    def to_storage_key(self, path: Path) -> str:
        """Absolute disk path → storage-relative key (posix). Never use Path('./uploads').relative_to."""
        resolved = path.resolve()
        try:
            return resolved.relative_to(self._root).as_posix()
        except ValueError as exc:
            raise ValueError(f"{resolved} is not under storage root {self._root}") from exc

    def ensure_local_file(self, s3_key: str) -> Path:
        """Return a local path, downloading from S3 when not using local-only storage."""
        path = self.get_local_path(s3_key)
        if path.exists() and path.stat().st_size > 0:
            return path
        if self.use_local:
            return path
        if not self.client:
            return path
        path.parent.mkdir(parents=True, exist_ok=True)
        self.client.download_file(settings.s3_bucket_name, self.sanitize_key(s3_key), str(path))
        return path

    def file_exists(self, s3_key: str) -> bool:
        if self.use_local:
            try:
                return self.get_local_path(s3_key).exists()
            except ValueError:
                return False
        try:
            self.client.head_object(Bucket=settings.s3_bucket_name, Key=self.sanitize_key(s3_key))
            return True
        except Exception:
            return False


storage_service = StorageService()
