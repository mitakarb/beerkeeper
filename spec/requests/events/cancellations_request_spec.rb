require 'rails_helper'

RSpec.describe "Event::Cancellation", type: :request do
  let!(:user) { create(:user) }
  let!(:event) { create(:event, organizer: user) }

  before do
    log_in(user)
  end

  describe 'POST /events/:id/cancellations' do
    it 'Cancellationが作られる' do
      expect do
        post event_cancellations_path(event.id)
      end.to change(Event::Cancellation, :count).by(1)
    end

    it '入力した中止理由が保存される' do
      post event_cancellations_path(event.id), params: { cancellation: { reason: '台風のため' } }

      expect(event.reload.cancellation.reason).to eq '台風のため'
    end

    it '中止するとイベントの詳細に戻る' do
      post event_cancellations_path(event.id), params: { cancellation: { reason: '台風のため' } }

      aggregate_failures do
        expect(response).to redirect_to(event_path(event))
        expect(flash[:notice]).to eq 'イベントを中止しました'
      end
    end

    it '200文字までの中止理由で中止できる' do
      post event_cancellations_path(event.id), params: { cancellation: { reason: 'あ' * 200 } }

      expect(event.reload).to be_cancelled
    end

    it '201文字の中止理由では中止せず、詳細画面に理由を出す' do
      expect do
        post event_cancellations_path(event.id), params: { cancellation: { reason: 'あ' * 201 } }
      end.not_to change(Event::Cancellation, :count)

      aggregate_failures do
        expect(response).to redirect_to(event_path(event))
        expect(flash[:alert]).to eq '中止理由は200文字までにしてください'
      end
    end

    it '主催者以外のログインユーザーは中止できない' do
      other = create(:user)
      log_in(other)

      expect do
        post event_cancellations_path(event.id)
      end.not_to change(Event::Cancellation, :count)
    end

    it '未ログインでは中止できない' do
      delete session_path(user)

      expect do
        post event_cancellations_path(event.id)
      end.not_to change(Event::Cancellation, :count)
    end
  end

  describe '終了したイベント' do
    let!(:event) { create(:event, organizer: user, start_at: 2.hours.ago, end_at: 1.hour.ago) }

    it '中止できず、詳細画面に理由を出す' do
      expect do
        post event_cancellations_path(event.id)
      end.not_to change(Event::Cancellation, :count)

      aggregate_failures do
        expect(response).to redirect_to(event_path(event))
        expect(flash[:alert]).to eq '終了したイベントは中止できません'
      end
    end

    it '詳細画面に中止の欄を出さない' do
      get event_path(event)

      aggregate_failures do
        expect(response.body).not_to include('name="cancellation[reason]"')
        expect(response.body).not_to include('イベントを中止する')
        expect(response.body).to include(edit_event_path(event))
      end
    end
  end

  describe '中止後の表示' do
    let!(:participant) { create(:user) }

    before do
      create(:participation, event:, user: participant)
      event.cancel('台風のため')
      log_in(participant)
    end

    it '詳細ページで中止と理由が表示される' do
      get event_path(event)

      aggregate_failures do
        expect(response).to have_http_status(:ok)
        expect(response.body).to include('このイベントは中止されました')
        expect(response.body).to include('台風のため')
        expect(response.body).not_to include('参加をキャンセルする')
      end
    end

    it '一覧には表示されない' do
      get events_path

      expect(response.body).not_to include(event_path(event))
    end

    it '中止イベントには参加できない' do
      other = create(:user)
      log_in(other)

      post event_participations_path(event)

      expect(event.participations.where(user: other)).not_to exist
    end

    it '中止イベントの参加はキャンセルできない' do
      participation = event.participations.find_by(user: participant)

      delete event_participation_path(event, participation)

      expect(Participation.exists?(participation.id)).to be true
    end
  end

  describe 'GET /events/:id（主催者）' do
    it '中止理由の入力欄を表示する' do
      get event_path(event)

      expect(response.body).to include('name="cancellation[reason]"')
    end

    it '中止理由の欄に上限と載る先の補足を付ける' do
      get event_path(event)

      field = Nokogiri::HTML(response.body).at_css('input[name="cancellation[reason]"]')
      hint = Nokogiri::HTML(response.body).at_css("##{field['aria-describedby']}")
      aggregate_failures do
        expect(field['maxlength']).to eq '200'
        expect(hint&.text).to eq '参加者への DM と、この画面に載ります'
      end
    end
  end
end
