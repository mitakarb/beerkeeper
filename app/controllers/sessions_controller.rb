class SessionsController < ApplicationController
  skip_before_action :authenticate

  def new
    if authenticate
      return_to = params[:return_to]
      return redirect_to(local_path?(return_to) ? return_to : events_path)
    end

    remember_return_to(params[:return_to]) if params[:return_to].present?
    @return_to = session[:return_to]
  end

  def destroy
    reset_session
    redirect_to login_path
  end
end
