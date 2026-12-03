require 'rails_helper'

RSpec.describe Event, type: :model do
  let(:organizer) { create(:user) }
  let(:event) { create(:event, organizer:, max_size: 1, location: '三鷹', participant_notice: '北口に集合') }
  let(:participant) { create(:user) }
  let(:waitlister) { create(:user) }

  before do
    event.receive(participant)
    event.receive(waitlister)
  end

  describe 'お知らせの変更' do
    it 'お知らせを変えると参加者にだけ1通送る' do
      expect { event.update!(participant_notice: '南口に集合') }
        .to have_enqueued_notification(:participant_notice).exactly(:once)
        .and have_enqueued_notification(:participant_notice, participant, event)
    end

    it '補欠には送らない' do
      expect { event.update!(participant_notice: '南口に集合') }
        .not_to have_enqueued_notification(:participant_notice, waitlister, any_args)
    end

    it '参加していない主催者には送らない' do
      expect { event.update!(participant_notice: '南口に集合') }
        .not_to have_enqueued_notification(:participant_notice, organizer, any_args)
    end

    it '空にしたら送らない' do
      expect { event.update!(participant_notice: '') }
        .not_to have_enqueued_notification(:participant_notice)
    end

    it 'お知らせ以外の欄だけ変えても送らない' do
      expect { event.update!(name: '別の名前', description: '詳細') }
        .not_to have_enqueued_notification(:participant_notice)
    end

    it '保存に失敗したら送らない' do
      expect { event.update(participant_notice: '南口に集合', name: '') }
        .not_to have_enqueued_notification(:participant_notice)
    end

    it '中止済みのイベントには送らない' do
      event.cancel
      cancelled = Event.find(event.id)

      expect { cancelled.update!(participant_notice: '南口に集合') }
        .not_to have_enqueued_notification(:participant_notice)
    end

    it '場所と同時に変えると、変更とお知らせを1通ずつ送る' do
      expect { event.update!(location: '吉祥寺', participant_notice: '南口に集合') }
        .to have_enqueued_notification(:participant_notice, participant, event).exactly(:once)
        .and have_enqueued_notification(:schedule_change, participant, event, { 'location' => [ '三鷹', '吉祥寺' ] }).exactly(:once)
    end
  end
end
