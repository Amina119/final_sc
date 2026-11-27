"""Flask CLI commands: `flask --app wsgi <command>`."""
from __future__ import annotations

import click

from .extensions import db
from .models import AdminUser, ROLES
from .security import hash_password


def register_cli(app):
    @app.cli.command("create-admin")
    @click.option("--email", prompt=True)
    @click.option("--name", "full_name", prompt="Full name")
    @click.option("--role", type=click.Choice(ROLES), default="super_admin", show_default=True)
    @click.password_option()
    def create_admin(email, full_name, role, password):
        """Create (or reset the password of) an admin account."""
        email = email.strip().lower()
        user = db.session.scalar(db.select(AdminUser).where(AdminUser.email == email))
        if user is None:
            user = AdminUser(email=email)
            db.session.add(user)
        user.full_name, user.role, user.is_active = full_name, role, True
        user.password_hash = hash_password(password)
        db.session.commit()
        click.echo(f"Admin {email} ({role}) saved.")

    @app.cli.command("seed-demo")
    @click.option("--reset", is_flag=True, help="Drop and recreate every table first.")
    def seed_demo(reset):
        """Fill an empty database with demo data (same as the app's mock mode)."""
        from .seed import seed

        if reset:
            if not click.confirm("Delete ALL data in this database?"):
                return
            db.drop_all()
            db.create_all()
        if db.session.scalar(db.select(AdminUser.id)) is not None:
            raise click.ClickException("The database is not empty (use --reset).")
        keys = seed()
        click.echo("Demo data created. Admin accounts (password: password):")
        click.echo("  admin@school.cm (super admin), finance@school.cm, academic@school.cm")
        click.echo("Device API keys (shown once):")
        for code, key in keys.items():
            click.echo(f"  {code:<14} {key}")

    @app.cli.command("cleanup")
    def cleanup():
        """Delete expired import previews and revoked tokens (run daily)."""
        from datetime import datetime, timezone

        from .models import ImportPreview, RevokedToken
        from .services.device_ops import expire_registrations
        from .utils import now

        db.session.execute(db.delete(ImportPreview).where(ImportPreview.expires_at < now()))
        db.session.execute(
            db.delete(RevokedToken).where(
                RevokedToken.expires_at < datetime.now(timezone.utc).replace(tzinfo=None)
            )
        )
        expire_registrations()
        db.session.commit()
        click.echo("Done.")
