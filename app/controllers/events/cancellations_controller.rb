class Events::CancellationsController < ApplicationController
  before_action :require_login

  def create
    @event = Event.not_cancelled.find(params[:event_id])
    return redirect_to(root_path, alert: "主催者ではないため中止できません") unless @event.organized_by?(current_user)
    return redirect_to(event_path(@event), alert: "終了したイベントは中止できません") if @event.ended?

    if @event.cancel(params.dig(:cancellation, :reason))&.persisted?
      redirect_to event_path(@event), notice: "イベントを中止しました"
    else
      redirect_to event_path(@event), alert: "中止理由は#{Event::Cancellation::REASON_LIMIT}文字までにしてください"
    end
  end
end
