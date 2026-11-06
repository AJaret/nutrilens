from alembic import command


def test_upgrade_downgrade_upgrade_roundtrip(alembic_config, sync_engine):
    # Ends at head so later tests keep a migrated database.
    command.downgrade(alembic_config, "base")
    command.upgrade(alembic_config, "head")
    command.downgrade(alembic_config, "base")
    command.upgrade(alembic_config, "head")
