import logging
import time

import jsonlog

logger = logging.getLogger("api.access")


class AccessLogMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        start = time.perf_counter()
        response = self.get_response(request)
        if request.path != "/healthz":
            jsonlog.log(logger, "request", method=request.method, path=request.path, status=response.status_code,
                        ms=round((time.perf_counter() - start) * 1000, 1))
        return response
