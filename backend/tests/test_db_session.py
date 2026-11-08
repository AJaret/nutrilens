from app.db.session import engine


def test_engine_pings_connections_and_hides_parameters():
    assert engine.pool._pre_ping is True
    assert engine.sync_engine.hide_parameters is True
