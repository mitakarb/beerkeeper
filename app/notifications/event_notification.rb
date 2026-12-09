class EventNotification
  SCHEDULE_LABELS = { "start_at" => "開始日時", "end_at" => "終了日時", "location" => "開催場所" }.freeze
  LEADS = {
    "participation" => "参加登録を受け付けました。当日お会いできるのを楽しみにしています。",
    "waitlist" => "定員に達しているため、補欠として受け付けました。参加者にキャンセルが出ると申し込み順に繰り上がり、この DM でお知らせします。",
    "promotion" => "キャンセルが出たため、繰り上げで参加が確定しました。",
    "cancellation" => "ご参加登録いただいていたイベントは中止になりました。",
    "schedule_change" => "開催日時・場所が変更されました。",
    "participant_notice" => "参加者へのお知らせが更新されました。"
  }.freeze
  NOTICE_KINDS = %w[participation promotion participant_notice].freeze
  CANCEL_REQUESTS = {
    "participation" => "行けなくなったら、下のページから参加をキャンセルしてください。",
    "promotion" => "行けなくなったら、下のページから参加をキャンセルしてください。",
    "waitlist" => "参加しなくてよくなったら、下のページから補欠をキャンセルしてください。"
  }.freeze
  NOTICE_LIMIT = 1000

  def initialize(kind, user:, event:, changes: {})
    @kind = kind.to_s
    @user = user
    @event = event
    @changes = changes
  end

  def content
    [
      "#{@user.name} さん",
      "【#{@event.name}】#{LEADS.fetch(@kind)}#{waitlist_position_text}",
      "",
      *change_lines,
      "日時：#{schedule_label}",
      "場所：#{format_value(@event.location)}",
      *reason_lines,
      *notice_lines,
      "",
      *CANCEL_REQUESTS.values_at(@kind).compact,
      Rails.application.routes.url_helpers.event_url(@event, **Rails.application.config.action_mailer.default_url_options)
    ].join("\n")
  end

  private

  def change_lines
    return [] unless @kind == "schedule_change"

    lines = @changes.map { |attribute, (before, after)| "#{SCHEDULE_LABELS.fetch(attribute)}：#{format_value(before)} → #{format_value(after)}" }
    [ *lines, "" ]
  end

  def schedule_label
    helpers = ApplicationController.helpers
    "#{helpers.event_date_label(@event)} #{helpers.event_time_range(@event)}"
  end

  def waitlist_position_text
    position = @event.waitlist_position(@user) if @kind == "waitlist"
    position ? "補欠の#{position}番目です。" : ""
  end

  def reason_lines
    reason = @event.cancellation&.reason if @kind == "cancellation"
    reason.present? ? [ "中止理由：#{reason}" ] : []
  end

  def notice_lines
    return [] unless NOTICE_KINDS.include?(@kind) && @event.participant_notice_visible_to?(@user)

    notice = @event.participant_notice

    notice = "#{notice[0, NOTICE_LIMIT]}…\n（続きはイベントの詳細画面でご覧ください）" if notice.length > NOTICE_LIMIT
    [ "", "参加者へのお知らせ：", notice ]
  end

  def format_value(value)
    value.respond_to?(:strftime) ? I18n.l(value, format: "%Y年%-m月%-d日(%a) %H:%M") : value.presence || "未定"
  end
end
