require 'rails_helper'

RSpec.describe "過去のイベント", type: :request do
  before do
    Participation.delete_all
    Event::Cancellation.delete_all
    Event.delete_all
  end

  def create_past_events(count)
    Array.new(count) do |i|
      day = Time.zone.local(2020, 1, 1) + i.days
      create(:event, name: "過去の会#{i + 1}", start_at: day + 19.hours, end_at: day + 21.hours)
    end
  end

  def past_section
    Nokogiri::HTML(response.body).at('section[aria-labelledby="past-heading"]')
  end

  def event_names(node)
    node.css('.event-item__name').map { |h| h.text.strip }
  end

  describe 'GET /events' do
    it '過去のイベントは新しい 5 件だけを出し、すべて見るリンクを出す' do
      create_past_events(6)

      get events_path

      expect(event_names(past_section)).to eq %w[過去の会6 過去の会5 過去の会4 過去の会3 過去の会2]
      expect(past_section.at(%(a[href="#{past_events_path}"])).text.strip).to eq '過去のイベントをすべて見る'
    end

    it '過去のイベントが 5 件以下ならすべて見るリンクを出さない' do
      create_past_events(5)

      get events_path

      expect(event_names(past_section).size).to eq 5
      expect(past_section.at(%(a[href="#{past_events_path}"]))).to be_nil
    end
  end

  describe 'GET /events/past' do
    it 'ログインしていなくても、新しい順に 20 件ずつ出し、古いイベントへのリンクを出す' do
      create_past_events(21)

      get past_events_path

      expect(response).to have_http_status(:ok)
      html = Nokogiri::HTML(response.body)
      expect(html.at('h1').text.strip).to eq '過去のイベント'
      names = event_names(html)
      expect(names.size).to eq 20
      expect(names.first).to eq '過去の会21'
      expect(names.last).to eq '過去の会2'
      expect(html.at(%(a[href="#{past_events_path(page: 2)}"])).text.strip).to eq '古いイベント'
      expect(html.css('a').map { |a| a.text.strip }).not_to include('新しいイベント')
    end

    it '2 ページ目は残りを出し、新しいイベントへのリンクを出す' do
      create_past_events(21)

      get past_events_path(page: 2)

      html = Nokogiri::HTML(response.body)
      expect(event_names(html)).to eq %w[過去の会1]
      expect(html.at(%(a[href="#{past_events_path}"])).text.strip).to eq '新しいイベント'
      expect(html.css('a').map { |a| a.text.strip }).not_to include('古いイベント')
    end

    it '開催予定と中止したイベントは出さない' do
      create_past_events(1)
      create(:event, name: '次の会')
      cancelled = create_past_events(1).first.tap { |e| e.update!(name: '中止した会') }
      travel_to(cancelled.start_at - 1.day) { cancelled.cancel('雨') }

      get past_events_path

      expect(event_names(Nokogiri::HTML(response.body))).to eq %w[過去の会1]
    end

    describe '自分が参加したかの印' do
      let(:user) { create(:user) }

      def card_marks(event)
        Nokogiri::HTML(response.body).css(%(a.event-item[href="#{event_path(event)}"] .event-item__mine)).map { _1.text.strip }
      end

      it '参加者だったイベントにだけ参加したと出し、補欠と申し込んでいないイベントには出さない' do
        attended, waitlisted, other = create_past_events(3)
        create(:participation, event: attended, user:)
        create(:participation, event: waitlisted, user:, waitlisted: true)
        create(:participation, event: other, user: create(:user))
        log_in(user)

        get past_events_path

        expect(card_marks(attended)).to eq [ '参加した' ]
        expect(card_marks(waitlisted)).to eq []
        expect(card_marks(other)).to eq []
      end

      it '未ログインでは出さない' do
        attended = create_past_events(1).first
        create(:participation, event: attended, user:)

        get past_events_path

        expect(card_marks(attended)).to eq []
      end

      it 'イベントごとに参加を問い合わせない' do
        create_past_events(3).each { create(:participation, event: _1, user:) }
        log_in(user)
        get past_events_path

        queries = []
        callback = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?('participations') }
        ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { get past_events_path }

        expect(queries.size).to be <= 2
      end
    end

    it '範囲外や数字でないページでもエラーにしない' do
      create_past_events(1)

      [ '0', '-1', 'x' ].each do |page|
        get past_events_path(page:)

        expect(event_names(Nokogiri::HTML(response.body))).to eq %w[過去の会1]
      end

      get past_events_path(page: '100000000000000000000')

      expect(response).to have_http_status(:ok)
    end
  end
  describe '見出しの階層' do
    def heading_levels
      Nokogiri::HTML(response.body).css('main h1, main h2, main h3, main h4').map { |h| h.name[1].to_i }
    end

    it '過去のイベントの画面ではイベント名を h1 の直下の h2 にする' do
      create_past_events(2)

      get past_events_path

      expect(heading_levels).to eq [ 1, 2, 2 ]
    end

    it '一覧ではイベント名を区切りの h2 の下の h3 のままにする' do
      create_past_events(2)

      get events_path

      expect(heading_levels.each_cons(2).all? { |a, b| b <= a + 1 }).to be true
      expect(past_section.css('.event-item__name').map(&:name)).to eq %w[h3 h3]
    end
  end
end
