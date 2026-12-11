"""
Project PARAKH — MinIO / Open-Standard S3 Object Storage Provider

High-performance, Kubernetes-ready, self-hosted/cloud S3-compatible object storage (§14).
Never silently falls back to ephemeral container disk in production.
"""

from __future__ import annotations

import io
import logging
from typing import Optional

from app.config import get_settings
from app.core.exceptions import ServiceUnavailableError
from app.storage.base import BaseStorage
from app.storage.local_storage import LocalStorage

logger = logging.getLogger("parakh.storage.minio")


class MinIOStorage(BaseStorage):
    """MinIO / S3-compatible Object Storage provider."""

    def __init__(self):
        self.settings = get_settings()
        self.bucket_name = self.settings.minio_bucket
        self._client = None
        self._local = (
            LocalStorage()
            if (not self.settings.is_production and self.settings.storage_allow_local_fallback)
            else None
        )

    def _get_client(self):
        if self._client is None:
            try:
                import boto3
                from botocore.config import Config
            except (ImportError, ModuleNotFoundError) as exc:
                raise ServiceUnavailableError(
                    "Object storage (boto3)",
                    f"boto3/botocore is required for S3/MinIO storage: {exc}",
                ) from exc

            if self.settings.is_production and (
                not self.settings.minio_access_key or not self.settings.minio_secret_key
            ):
                if self.settings.storage_provider == "minio":
                    raise ServiceUnavailableError(
                        "Object storage",
                        "MINIO_ACCESS_KEY and MINIO_SECRET_KEY must be configured in production",
                    )

            session = boto3.session.Session()
            client_kwargs = {
                "service_name": "s3",
                "region_name": self.settings.minio_region,
                "config": Config(s3={"addressing_style": "path"}, signature_version="s3v4"),
            }
            if self.settings.minio_endpoint_url:
                client_kwargs["endpoint_url"] = self.settings.minio_endpoint_url
            if self.settings.minio_access_key and self.settings.minio_secret_key:
                client_kwargs["aws_access_key_id"] = self.settings.minio_access_key
                client_kwargs["aws_secret_access_key"] = self.settings.minio_secret_key

            self._client = session.client(**client_kwargs)

            try:
                self._client.head_bucket(Bucket=self.bucket_name)
            except Exception:
                try:
                    self._client.create_bucket(Bucket=self.bucket_name)
                    logger.info("Created object storage bucket: %s", self.bucket_name)
                except Exception as b_exc:
                    logger.warning("Could not verify/create bucket %s: %s", self.bucket_name, b_exc)

        return self._client

    async def upload_file(
        self,
        file_bytes: bytes,
        destination_path: str,
        content_type: str = "application/octet-stream",
    ) -> str:
        try:
            client = self._get_client()
            client.upload_fileobj(
                io.BytesIO(file_bytes),
                self.bucket_name,
                destination_path,
                ExtraArgs={"ContentType": content_type},
            )
            return destination_path
        except Exception as exc:
            if self._local is not None:
                logger.warning("MinIO unavailable in non-production (%s); using configured local fallback.", exc)
                return await self._local.upload_file(file_bytes, destination_path, content_type)
            logger.error("Object storage upload failed (%s): %s", destination_path, exc)
            raise ServiceUnavailableError("Object storage", str(exc)) from exc

    async def get_presigned_url(
        self,
        storage_path: str,
        expiry_seconds: Optional[int] = None,
    ) -> str:
        expiry = expiry_seconds or self.settings.minio_presigned_url_expiry_seconds
        try:
            client = self._get_client()
            return client.generate_presigned_url(
                ClientMethod="get_object",
                Params={"Bucket": self.bucket_name, "Key": storage_path},
                ExpiresIn=expiry,
            )
        except Exception as exc:
            if self._local is not None:
                return await self._local.get_presigned_url(storage_path, expiry_seconds)
            raise ServiceUnavailableError("Object storage", str(exc)) from exc

    async def download_file(self, storage_path: str) -> bytes:
        try:
            client = self._get_client()
            fileobj = io.BytesIO()
            client.download_fileobj(self.bucket_name, storage_path, fileobj)
            return fileobj.getvalue()
        except Exception as exc:
            if self._local is not None:
                logger.warning("MinIO download unavailable in non-production (%s); reading local fallback.", exc)
                return await self._local.download_file(storage_path)
            logger.error("Object storage download failed (%s): %s", storage_path, exc)
            raise ServiceUnavailableError("Object storage", str(exc)) from exc

    async def delete_file(self, storage_path: str) -> bool:
        try:
            client = self._get_client()
            client.delete_object(Bucket=self.bucket_name, Key=storage_path)
            return True
        except Exception as exc:
            if self._local is not None:
                return await self._local.delete_file(storage_path)
            logger.error("Object storage delete failed (%s): %s", storage_path, exc)
            return False
