from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=(".env", "../.env"),
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = "EkkoU"
    app_env: str = "development"
    debug: bool = True
    secret_key: str = "change-me"
    api_v1_prefix: str = "/v1"

    database_url: str = "postgresql+asyncpg://sportsanalyzer:sportsanalyzer@localhost:5432/sportsanalyzer"
    database_url_sync: str = "postgresql+psycopg://sportsanalyzer:sportsanalyzer@localhost:5432/sportsanalyzer"
    use_sqlite: bool = False
    sqlite_path: str = "./data/sportsanalyzer.db"

    redis_url: str = "redis://localhost:6379/0"
    celery_broker_url: str = "redis://localhost:6379/1"
    celery_result_backend: str = "redis://localhost:6379/2"
    celery_task_always_eager: bool = False

    @property
    def async_database_url(self) -> str:
        if self.use_sqlite:
            return f"sqlite+aiosqlite:///{self.sqlite_path}"
        return self.database_url

    @property
    def sync_database_url(self) -> str:
        if self.use_sqlite:
            return f"sqlite:///{self.sqlite_path}"
        return self.database_url_sync

    jwt_secret_key: str = "change-me-jwt"
    jwt_algorithm: str = "HS256"
    access_token_expire_minutes: int = 15
    refresh_token_expire_days: int = 30

    aws_access_key_id: str = ""
    aws_secret_access_key: str = ""
    aws_region: str = "us-east-1"
    s3_bucket_name: str = "sportsanalyzer-videos"
    s3_endpoint_url: str = ""
    use_local_storage: bool = True
    local_storage_path: str = "./uploads"

    stripe_secret_key: str = ""
    stripe_webhook_secret: str = ""
    stripe_publishable_key: str = ""

    google_client_id: str = ""
    apple_client_id: str = ""

    # Google Play Billing (Android one-time in-app product)
    google_play_package_name: str = "com.sportsanalyzer.sportsanalyzer"
    google_play_service_account_file: str = ""
    google_play_product_id: str = "ekkou_pro_lifetime"
    fcm_server_key: str = ""
    apns_key_id: str = ""

    openai_api_key: str = ""

    smtp_host: str = ""
    smtp_port: int = 587
    smtp_user: str = ""
    smtp_password: str = ""
    email_from: str = "noreply@ekkou.com"

    admin_url: str = "https://ekkou.tech/sportsanalyzer/admin"
    api_public_url: str = "https://ekkou.tech/sportsanalyzer/api"
    mobile_deep_link: str = "ekkou://"
    cors_origins: str = (
        "https://ekkou.tech,"
        "https://www.ekkou.tech,"
        "http://149.102.159.253,"
        "http://149.102.159.253:3000,"
        "http://149.102.159.253:8080,"
        "http://149.102.159.253:8000,"
        "http://localhost:3000,"
        "http://127.0.0.1:3000,"
        "http://localhost:8080,"
        "http://127.0.0.1:8080,"
        "http://localhost:8000,"
        "http://127.0.0.1:8000"
    )

    otp_expire_minutes: int = 10
    password_reset_expire_minutes: int = 60

    db_pool_size: int = 20
    db_max_overflow: int = 40
    max_upload_bytes: int = 150 * 1024 * 1024  # 150 MB
    max_concurrent_analyses: int = 32
    cdn_base_url: str = ""  # optional CloudFront/CDN origin for stream URLs
    catalog_cache_ttl_seconds: int = 300


settings = Settings()
