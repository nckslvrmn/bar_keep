module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
    helper_method :current_user, :logged_in?, :admin?
  end

  private

  def current_user
    @current_user ||= current_session&.user
  end

  def current_session
    return @current_session if defined?(@current_session)

    if session[:session_token].present?
      @current_session = Session.active.find_by(session_token: session[:session_token])

      if @current_session
        @current_session.extend_expiration!
      else
        session.delete(:session_token)
      end
    end

    @current_session
  end

  def logged_in?
    current_user.present?
  end

  def admin?
    current_user&.admin? || false
  end

  def require_admin
    unless current_user&.admin?
      flash[:alert] = "You must be an admin to access this page."
      redirect_to root_path
    end
  end

  def require_authentication
    unless logged_in?
      # Landing on the root path unauthenticated is the normal entry flow,
      # not an error worth alerting about.
      flash[:alert] = "You must be logged in to access this page." unless request.path == root_path
      redirect_to login_path
    end
  end

  def login_user(user)
    user_session = user.sessions.create!
    session[:session_token] = user_session.session_token
    @current_user = user
    @current_session = user_session
  end

  def logout_user
    current_session&.destroy
    session.delete(:session_token)
    @current_user = nil
    @current_session = nil
  end
end
