"""API error envelope: {"error": {"code", "message", "fields"}}."""
from flask import jsonify
from werkzeug.exceptions import HTTPException


class ApiError(Exception):
    status = 400
    code = "VALIDATION_ERROR"

    def __init__(self, message: str = "", fields: dict | None = None):
        super().__init__(message)
        self.message = message
        self.fields = fields or {}


class ValidationError(ApiError):
    status, code = 400, "VALIDATION_ERROR"


class Unauthorized(ApiError):
    status, code = 401, "UNAUTHORIZED"


class Forbidden(ApiError):
    status, code = 403, "FORBIDDEN"


class NotFound(ApiError):
    status, code = 404, "NOT_FOUND"


class Conflict(ApiError):
    status, code = 409, "CONFLICT"


class BusinessRule(ApiError):
    status, code = 422, "BUSINESS_RULE"


def error_body(code: str, message: str, fields: dict | None = None):
    return {"error": {"code": code, "message": message, "fields": fields or {}}}


_HTTP_CODES = {
    400: "VALIDATION_ERROR",
    401: "UNAUTHORIZED",
    403: "FORBIDDEN",
    404: "NOT_FOUND",
    405: "METHOD_NOT_ALLOWED",
    409: "CONFLICT",
    413: "FILE_TOO_LARGE",
    422: "BUSINESS_RULE",
}


def register_error_handlers(app):
    @app.errorhandler(ApiError)
    def _api_error(e: ApiError):
        return jsonify(error_body(e.code, e.message, e.fields)), e.status

    @app.errorhandler(HTTPException)
    def _http_error(e: HTTPException):
        code = _HTTP_CODES.get(e.code or 500, "SERVER_ERROR")
        return jsonify(error_body(code, e.description or e.name)), e.code

    @app.errorhandler(Exception)
    def _unexpected(e: Exception):
        app.logger.exception("Unhandled error")
        return jsonify(error_body("SERVER_ERROR", "Internal server error")), 500
