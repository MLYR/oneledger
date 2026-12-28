"""应用运行配置：通过环境变量与 .env 加载数据库、鉴权密钥、行情预算及备份参数。"""

from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = "OneLedger API"
    app_version: str = "0.1.0"
    app_env: str = "development"

    database_url: str = (
        "postgresql+asyncpg://oneledger:oneledger_dev@127.0.0.1:5432/oneledger"
    )

    # 鉴权与敏感字段加密密钥（生产环境必须通过环境变量覆盖默认值）。
    jwt_secret_key: str = "dev-only-change-in-production-min-32-bytes"
    app_encryption_key: str = "dev-only-change-in-production-32-bytes"
    jwt_access_token_expire_minutes: int = 15
    jwt_refresh_token_expire_days: int = 30

    cors_origins: str = "http://127.0.0.1:3000,http://localhost:3000"

    # 行情请求超时：单源 2.5s，手动强刷总预算 5.0s；支持美股盘前盘后扩展时段。
    market_proxy_url: str | None = None
    market_request_timeout_sec: float = 2.5
    market_force_refresh_budget_sec: float = 5.0
    us_extended_hours_enabled: bool = True

    # 备份存储、加密口令及远端同步（s3 | webdav）。
    backup_dir: str = "/backups"
    mobile_releases_dir: str = "/releases"
    backup_retention_days: int = 30

    # 系统日志与诊断配置（JSONL 轮转文件 + PostgreSQL 关键日志表）。
    log_dir: str = "/logs"
    log_level: str = "INFO"
    log_file_max_bytes: int = 10 * 1024 * 1024
    log_file_retention_days: int = 14
    log_db_retention_days: int = 30
    log_slow_request_ms: int = 1500
    backup_encryption_passphrase: str | None = None
    backup_remote_enabled: bool = False
    backup_remote_provider: str = "s3"  # 可选值：s3 | webdav
    backup_s3_bucket: str | None = None
    backup_s3_region: str = "auto"
    backup_s3_endpoint_url: str | None = None
    backup_s3_access_key_id: str | None = None
    backup_s3_secret_access_key: str | None = None
    backup_s3_prefix: str = "oneledger/"
    backup_webdav_url: str | None = None
    backup_webdav_username: str | None = None
    backup_webdav_password: str | None = None

    # 将逗号分隔的允许源字符串解析为去空列表，供 CORS 中间件使用。
    @property
    def cors_origin_list(self) -> list[str]:
        return [origin.strip() for origin in self.cors_origins.split(",") if origin.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
