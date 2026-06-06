"""Pytest compatibility helpers for the local dependency set.

Starlette 0.36.x still passes the deprecated ``app=`` shortcut to
``httpx.Client``. httpx 0.28 removed that keyword, so patch it during test
collection when the runtime no longer accepts it.
"""

from __future__ import annotations

import inspect

import httpx


if "app" not in inspect.signature(httpx.Client.__init__).parameters:
    _httpx_client_init = httpx.Client.__init__

    def _client_init_without_app(self, *args, **kwargs):
        kwargs.pop("app", None)
        return _httpx_client_init(self, *args, **kwargs)

    httpx.Client.__init__ = _client_init_without_app
