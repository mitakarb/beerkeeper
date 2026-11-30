class Event::Cancellation < ApplicationRecord
  REASON_LIMIT = 200

  belongs_to :event

  validates :reason, length: { maximum: REASON_LIMIT }

  after_create_commit :notify_participants

  private

  def notify_participants
    event.participations.includes(:user).map(&:user).each do |user|
      EventNotificationJob.perform_later("cancellation", user, event)
    end
  end
end
