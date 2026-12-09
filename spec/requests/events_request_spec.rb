require 'rails_helper'

RSpec.describe "Events", type: :request do
  let!(:user) { create(:user) }

  before do
    log_in(user)
  end

  describe 'GET /events' do
    let!(:upcoming_event) { create(:event, name: '次の定例会', start_at: Time.zone.local(2099, 1, 15, 19, 30), end_at: Time.zone.local(2099, 1, 15, 21, 0)) }
    let!(:past_event) { create(:event, name: '前の定例会', start_at: Time.zone.local(2020, 1, 15, 19, 30), end_at: Time.zone.local(2020, 1, 15, 21, 0)) }

    it '開催日時を表示し、開催予定と過去のイベントを分けて表示する' do
      get events_path

      expect(response).to have_http_status(:ok)
      body = response.body
      expect(body).to include('2099年1月15日(木)', '19:30〜21:00')
      expect(body).to include('2020年1月15日(水)')
      expect(body).to include('開催予定')
      expect(body).to include('過去のイベント')
      expect(body.index('次の定例会')).to be < body.index('過去のイベント')
      expect(body.index('過去のイベント')).to be < body.index('前の定例会')
    end

    it '開催場所と参加人数を表示し、補欠は数えない' do
      upcoming_event.update!(location: '三鷹ネットワーク大学', max_size: 10)
      past_event.update!(max_size: nil)
      3.times { create(:participation, event: upcoming_event, user: create(:user)) }
      create(:participation, event: upcoming_event, user: create(:user), waitlisted: true)
      create(:participation, event: past_event, user: create(:user))

      get events_path

      body = response.body
      expect(body).to include('三鷹ネットワーク大学')
      expect(body).to include('3人 / 10人')
      expect(body).to include('1人（定員なし）')
      expect(body).to include('あと7人')
      expect(body).not_to include('満席')
    end

    it '定員に達した開催予定のイベントには満席と表示する' do
      upcoming_event.update!(max_size: 1)
      create(:participation, event: upcoming_event, user: create(:user))

      get events_path

      expect(response.body).to include('1人 / 1人')
      expect(response.body).to include('満席・補欠受付中')
    end

    it '各イベントを詳細へのリンクのまとまりにし、説明は出さない' do
      upcoming_event.update!(description: '一覧には出さない説明', location: '三鷹')

      get events_path

      html = Nokogiri::HTML(response.body)
      item = html.at(%(a.event-item[href="#{event_path(upcoming_event)}"]))
      expect(item.at('h3').text.strip).to eq '次の定例会'
      expect(item.text).to include('三鷹', '19:30〜21:00')
      expect(response.body).not_to include('一覧には出さない説明')
      expect(html.at('table')).to be_nil
    end

    it '過去のイベントは終了と文字で示す' do
      get events_path

      html = Nokogiri::HTML(response.body)
      item = html.at(%(a.event-item[href="#{event_path(past_event)}"]))
      expect(item['class']).to include('event-item--past')
      expect(item.text).to include('終了')
    end

    it '参加人数を出すためにイベントごとに問い合わせない' do
      3.times do |i|
        event = create(:event, start_at: Time.zone.local(2099, 2, i + 1, 19), end_at: Time.zone.local(2099, 2, i + 1, 21), max_size: 5)
        create(:participation, event:, user: create(:user))
      end
      get events_path

      queries = []
      callback = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?('participations') }
      ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { get events_path }

      expect(queries.size).to be <= 3
    end

    describe '自分の参加状態' do
      let!(:waitlisted_event) { create(:event, start_at: Time.zone.local(2099, 3, 1, 19), end_at: Time.zone.local(2099, 3, 1, 21)) }
      let!(:other_event) { create(:event, start_at: Time.zone.local(2099, 4, 1, 19), end_at: Time.zone.local(2099, 4, 1, 21)) }

      before do
        create(:participation, event: upcoming_event, user:)
        create(:participation, event: waitlisted_event, user:, waitlisted: true)
        create(:participation, event: other_event, user: create(:user))
      end

      def card_status(event)
        Nokogiri::HTML(response.body).at(%(a.event-item[href="#{event_path(event)}"] .event-item__mine))&.text&.strip
      end

      it '参加予定と補欠を文字で出し、申し込んでいないイベントには出さない' do
        get events_path

        expect(card_status(upcoming_event)).to eq '参加予定'
        expect(card_status(waitlisted_event)).to eq '補欠'
        expect(card_status(other_event)).to be_nil
      end

      it '終了したイベントには参加者だったときだけ参加したと出す' do
        attended_past = create(:event, start_at: 3.hours.ago, end_at: 2.hours.ago)
        create(:participation, event: attended_past, user:)
        waitlisted_past = create(:event, start_at: 5.hours.ago, end_at: 4.hours.ago)
        create(:participation, event: waitlisted_past, user:, waitlisted: true)
        other_past = create(:event, start_at: 7.hours.ago, end_at: 6.hours.ago)
        create(:participation, event: other_past, user: create(:user))

        get events_path

        expect(card_status(attended_past)).to eq '参加した'
        expect(card_status(waitlisted_past)).to be_nil
        expect(card_status(other_past)).to be_nil
      end

      describe '主催の印' do
        def card_marks(event)
          Nokogiri::HTML(response.body).css(%(a.event-item[href="#{event_path(event)}"] .event-item__mine)).map { _1.text.strip }
        end

        it '自分が主催する開催予定のイベントに出し、他人のイベントには出さない' do
          mine = create(:event, organizer: user, start_at: Time.zone.local(2099, 5, 1, 19), end_at: Time.zone.local(2099, 5, 1, 21))

          get events_path

          expect(card_marks(mine)).to eq [ '主催' ]
          expect(card_marks(other_event)).to eq []
        end

        it '主催して参加もしていれば両方出す' do
          mine = create(:event, organizer: user, start_at: Time.zone.local(2099, 5, 1, 19), end_at: Time.zone.local(2099, 5, 1, 21))
          create(:participation, event: mine, user:)

          get events_path

          expect(card_marks(mine)).to eq %w[主催 参加予定]
        end

        it '終了したイベントと未ログインでは出さない' do
          ended = create(:event, organizer: user, start_at: Time.zone.local(2020, 5, 1, 19), end_at: Time.zone.local(2020, 5, 1, 21))
          create(:event, organizer: user, start_at: Time.zone.local(2099, 5, 1, 19), end_at: Time.zone.local(2099, 5, 1, 21))

          get events_path
          expect(card_marks(ended)).to eq []

          delete session_path(user)
          get events_path
          expect(response.body).not_to include('>主催<')
        end
      end

      it '未ログインのときは出さない' do
        delete session_path(user)

        get events_path

        expect(Nokogiri::HTML(response.body).css('.event-item__mine')).to be_empty
      end
    end

    describe 'イベントを作成への入口' do
      def create_link
        Nokogiri::HTML(response.body).at_css(%(main a[href="#{new_event_path}"]))
      end

      it '未ログインでも副ボタンで出し、主ボタンは置かない' do
        delete session_path(user)

        get events_path

        expect(create_link.text).to eq 'イベントを作成'
        expect(create_link['class'].split).to include('btn', 'btn-outline-secondary')
        expect(Nokogiri::HTML(response.body).css('main .btn-primary')).to be_empty
      end

      it 'ログイン済みなら主ボタンで出す' do
        get events_path

        expect(create_link.text).to eq 'イベントを作成'
        expect(create_link['class'].split).to include('btn-primary')
      end
    end
  end

  describe 'GET /events/:id' do
    let!(:event) { create(:event, organizer: user) }
    let!(:other_user) { create(:user) }

    it '主催者にはイベント中止リンクを表示する' do
      get event_path(event)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('このイベントを中止する')
      expect(response.body).to include(event_cancellations_path(event))
    end

    it '主催者以外にはイベント中止リンクを表示しない' do
      log_in(other_user)

      get event_path(event)

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include('このイベントを中止する')
      expect(response.body).not_to include(event_cancellations_path(event))
    end

    it '定員が空なら定員なしと表示する' do
      event.update!(max_size: nil)

      get event_path(event)

      expect(event_fact('参加人数')).to start_with('0人（定員なし）')
      expect(response.body).not_to include('/ 人')
    end

    it '定員があれば参加人数と定員を表示する' do
      event.update!(max_size: 10)

      get event_path(event)

      expect(event_fact('参加人数')).to start_with('0人 / 10人')
    end

    it '参加費が空なら未定と表示する' do
      event.update!(budget: '')

      get event_path(event)

      expect(event_fact('参加費')).to eq '未定'
    end

    it '参加費が数字だけなら円を付けて表示する' do
      event.update!(budget: '1000')

      get event_path(event)

      expect(event_fact('参加費')).to eq '1000円'
    end

    it '参加費が数字以外を含めば入力のまま表示する' do
      event.update!(budget: '無料')

      get event_path(event)

      expect(event_fact('参加費')).to eq '無料'
      expect(response.body).not_to include('無料円')
    end

    it '場所・詳細・お知らせの URL をリンクにする' do
      event.update!(location: 'https://example.com/place', description: "詳細は\nhttps://example.com/detail",
                    participant_notice: 'https://example.com/notice')

      get event_path(event)

      hrefs = Nokogiri::HTML(response.body).css('main a[target=_blank]').map { |a| a['href'] }
      expect(hrefs).to include('https://example.com/place', 'https://example.com/detail', 'https://example.com/notice')
    end

    it '詳細を Markdown として表示する' do
      event.update!(description: "## 持ち物\n\n- 電源")

      get event_path(event)

      expect(Nokogiri::HTML(response.body).css('main .markdown li').map(&:text)).to eq [ '電源' ]
    end

    it '中止理由の URL をリンクにする' do
      event.cancel('振替は https://example.com/next')

      get event_path(event)

      expect(Nokogiri::HTML(response.body).css('main .alert a').map { |a| a['href'] }).to eq [ 'https://example.com/next' ]
    end

    it '主催者の名前の横にアイコンを表示する' do
      user.update!(discord_avatar: 'organizer_hash')

      get event_path(event)

      expect(Nokogiri::HTML(response.body).css('dl.event-facts img.avatar').map { |img| img['src'] }).to eq [ user.avatar_url ]
    end

    it '参加者リストの名前の横にアイコンを表示する' do
      other_user.update!(discord_avatar: 'participant_hash')
      create(:participation, event:, user: other_user)

      get event_path(event)

      expect(Nokogiri::HTML(response.body).css('ul.name-list img.avatar').map { |img| img['src'] }).to eq [ other_user.avatar_url ]
    end

    it '補欠リストの名前の横にアイコンを表示する' do
      other_user.update!(discord_avatar: 'waitlister_hash')
      create(:participation, event:, user: other_user, waitlisted: true)

      get event_path(event)

      expect(Nokogiri::HTML(response.body).css('ol.name-list img.avatar').map { |img| img['src'] }).to eq [ other_user.avatar_url ]
    end

    it 'アイコン未設定の参加者は名前だけを表示する' do
      create(:participation, event:, user: other_user)

      get event_path(event)

      expect(Nokogiri::HTML(response.body).css('ul.name-list li img')).to be_empty
    end
  end

  describe 'POST /events' do
    it '日付と時刻の入力を開始日時と終了日時として保存する' do
      expect do
        post events_path, params: {
          event: {
            start_at_date: '2026-03-14',
            start_at_time: '18:30',
            end_at_date: '2026-03-14',
            end_at_time: '21:00',
            name: 'ホワイトデー会'
          }
        }
      end.to change(Event, :count).by(1)

      event = Event.order(:id).last
      expect(event.start_at).to eq(Time.zone.local(2026, 3, 14, 18, 30))
      expect(event.end_at).to eq(Time.zone.local(2026, 3, 14, 21, 0))
      expect(response).to redirect_to(event_path(event))
    end

    it 'イベント名が未入力のときはエラー内容を表示する' do
      post events_path, params: {
        event: {
          start_at_date: '2026-03-14',
          start_at_time: '18:30',
          end_at_date: '2026-03-14',
          end_at_time: '21:00',
          name: ''
        }
      }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('イベント名')
      expect(response.body).to include('value="2026-03-14"')
      expect(response.body).to include('value="18:30"')
      expect(response.body).to include('value="21:00"')
    end
  end

  describe 'PATCH /events/:id' do
    let!(:event) { create(:event, organizer: user, start_at: Time.zone.local(2026, 3, 14, 18, 30), end_at: Time.zone.local(2026, 3, 14, 21, 0)) }

    it '日付と時刻の入力で開始日時と終了日時を更新する' do
      patch event_path(event), params: {
        event: {
          start_at_date: '2026-04-01',
          start_at_time: '19:00',
          end_at_date: '2026-04-01',
          end_at_time: '22:00'
        }
      }

      expect(response).to redirect_to(event_path(event))

      event.reload
      expect(event.start_at).to eq(Time.zone.local(2026, 4, 1, 19, 0))
      expect(event.end_at).to eq(Time.zone.local(2026, 4, 1, 22, 0))
    end
  end

  describe 'フラッシュメッセージ' do
    let!(:event) { create(:event, organizer: user) }

    it 'イベントを作成すると日本語で知らせる' do
      post events_path, params: {
        event: { start_at_date: '2099-03-14', start_at_time: '18:30', end_at_date: '2099-03-14', end_at_time: '21:00', name: '新しい会' }
      }

      expect(flash[:notice]).to eq 'イベントを作成しました'
    end

    it 'イベントを更新すると日本語で知らせる' do
      patch event_path(event), params: { event: { name: '名前を変えた会' } }

      expect(flash[:notice]).to eq 'イベントを更新しました'
    end

    it 'イベントを削除すると日本語で知らせる' do
      delete event_path(event)

      expect(flash[:notice]).to eq 'イベントを削除しました'
    end

    it '参加者がいて削除できなければ日本語で知らせる' do
      create(:participation, event:, user: create(:user))

      delete event_path(event)

      expect(flash[:alert]).to eq 'イベントを削除できませんでした'
      expect(Event.exists?(event.id)).to be true
    end
  end
end
