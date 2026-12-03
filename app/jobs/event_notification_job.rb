class EventNotificationJob < ApplicationJob
  discard_on ActiveJob::DeserializationError

  def perform(kind, user, event, changes = {})
    return if kind == "schedule_change" && event.cancelled?
    return if kind == "participant_notice" && !event.participant_notice_visible_to?(user)

    DiscordDmJob.perform_now(user, EventNotification.new(kind, user:, event:, changes:).content)
  end
end
