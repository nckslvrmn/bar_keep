require "test_helper"

class SessionTest < ActiveSupport::TestCase
  test "generates session token on create" do
    session = users(:regular).sessions.create!
    assert_not_nil session.session_token
    assert_equal 44, session.session_token.length
  end

  test "sets expiration on create" do
    session = users(:regular).sessions.create!
    assert_not_nil session.expires_at
    assert session.expires_at > 29.days.from_now
  end

  test "expired? returns true for expired sessions" do
    assert sessions(:expired_session).expired?
    assert_not sessions(:active_session).expired?
  end

  test "extend_expiration! pushes expiration forward" do
    session = sessions(:active_session)
    session.update!(expires_at: 10.days.from_now)
    session.extend_expiration!
    assert session.expires_at > 29.days.from_now
  end

  test "extend_expiration! skips the write when extended within the last day" do
    session = sessions(:active_session)
    session.update!(expires_at: 30.days.from_now - 1.hour)

    assert_no_changes -> { session.reload.updated_at } do
      session.extend_expiration!
    end
  end

  test "scope active returns only non-expired sessions" do
    active = Session.active
    assert active.all? { |s| s.expires_at > Time.current }
  end

  test "scope expired returns only expired sessions" do
    expired = Session.expired
    assert expired.all? { |s| s.expires_at <= Time.current }
  end

  test "cleanup_expired_sessions runs after create" do
    assert Session.expired.exists?, "precondition: expired session exists"

    assert_difference -> { Session.expired.count }, -1 do
      users(:admin).sessions.create!
    end
  end
end
