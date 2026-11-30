require 'rails_helper'

RSpec.describe Event::Cancellable, type: :model do
  let(:event) { FactoryBot.create(:event) }

  context 'when the event is not cancelled' do
    it { expect(event).not_to be_cancelled }
    it { expect(event.cancelled_at).to be_nil }
  end

  context 'when the event is cancelled' do
    before { event.cancel }

    it { expect(event).to be_cancelled }
    it { expect(event.cancelled_at).to eq Event::Cancellation.last.created_at }
  end

  describe '#cancel' do
    it 'cancels the event' do
      expect { event.cancel }.to change(event, :cancelled?).to(true)
    end

    it 'does not cancel with a reason longer than 200 characters' do
      expect { event.cancel('a' * 201) }.not_to change(Event::Cancellation, :count)
    end

    it 'can receive a reason' do
      reason = 'Weather is bad'
      cancellation = event.cancel(reason)
      expect(cancellation.reason).to eq reason
    end

    context 'when the event is already cancelled' do
      before { event.cancel }
      it { expect(event.cancel).to be_nil }
    end

    context '終了したイベント' do
      let(:event) { FactoryBot.create(:event, start_at: 2.hours.ago, end_at: 1.hour.ago) }

      before { FactoryBot.create(:participation, event:, user: FactoryBot.create(:user)) }

      it '中止せず知らせない' do
        aggregate_failures do
          expect { expect(event.cancel).to be_nil }.not_to have_enqueued_notification(:cancellation)
          expect(event.reload).not_to be_cancelled
        end
      end
    end

    context '開催中のイベント' do
      let(:event) { FactoryBot.create(:event, start_at: 1.hour.ago, end_at: 1.hour.from_now) }

      it { expect { event.cancel }.to change(event, :cancelled?).to(true) }
    end

    context 'when the event has participants' do
      let(:participants) { FactoryBot.create_list(:user, 2) }

      before do
        participants.each { |user| FactoryBot.create(:participation, event:, user:) }
      end

      it '参加者それぞれに中止を知らせる' do
        expect { event.cancel('台風') }
          .to have_enqueued_notification(:cancellation).exactly(2).times
      end

      it '補欠にも中止を知らせる' do
        FactoryBot.create(:participation, event:, user: FactoryBot.create(:user), waitlisted: true)

        expect { event.cancel('台風') }
          .to have_enqueued_notification(:cancellation).exactly(3).times
      end

      it '2回中止しても再び知らせない' do
        event.cancel
        expect { event.cancel }.not_to have_enqueued_notification(:cancellation)
      end
    end
  end
end
