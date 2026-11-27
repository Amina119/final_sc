"""CampusPass backend: Flask REST API for the admin app and the ESP32 devices."""
from dotenv import load_dotenv
from flask import Flask, jsonify, request
from flask_cors import CORS
from sqlalchemy.exc import IntegrityError
from werkzeug.middleware.proxy_fix import ProxyFix

from .config import BASE_DIR, Config
from .errors import error_body, register_error_handlers
from .extensions import db, migrate


def create_app(config_class=Config) -> Flask:
    load_dotenv(BASE_DIR / ".env")
    app = Flask(__name__, instance_path=str(BASE_DIR / "instance"))
    app.config.from_object(config_class)
    (BASE_DIR / "instance").mkdir(exist_ok=True)

    if not app.testing and app.config["SECRET_KEY"] == "dev-only-change-me" and not app.debug:
        app.logger.warning("SECRET_KEY is not set: never run like this in production")

    # Behind a reverse proxy (Nginx / Caddy / Railway) for HTTPS.
    app.wsgi_app = ProxyFix(app.wsgi_app, x_for=1, x_proto=1, x_host=1)

    db.init_app(app)
    migrate.init_app(app, db, render_as_batch=True)
    origins = app.config["CORS_ORIGINS"]
    CORS(app, resources={r"/api/*": {"origins": "*" if origins == "*" else origins.split(",")}},
         expose_headers=["Content-Disposition"])

    register_error_handlers(app)

    @app.errorhandler(IntegrityError)
    def _integrity(e):
        db.session.rollback()
        return jsonify(error_body("CONFLICT", "This record conflicts with existing data")), 409

    @app.before_request
    def _https_only():
        if app.config["REQUIRE_HTTPS"] and not request.is_secure and request.path != "/health":
            return jsonify(error_body("HTTPS_REQUIRED", "Use HTTPS")), 403

    from . import models  # noqa: F401  (tables for migrations)
    from .api import bp as api_bp
    from .device_api import bp as device_bp

    app.register_blueprint(api_bp)
    app.register_blueprint(device_bp)

    @app.get("/health")
    def health():
        db.session.execute(db.text("SELECT 1"))
        return jsonify(status="ok")

    from .cli import register_cli

    register_cli(app)
    return app
