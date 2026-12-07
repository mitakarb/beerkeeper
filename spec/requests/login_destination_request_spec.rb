require "rails_helper"

RSpec.describe "ログイン画面のログイン後の行き先", :discord, type: :request do
  def hint
    Nokogiri::HTML(response.body).at("main .login__destination").text.squish
  end

  it "「この画面に戻ってきます」とは書かない" do
    get login_path

    expect(response.body).not_to include("この画面に戻ってきます")
  end

  it "戻り先が無ければイベント一覧に進むと書く" do
    get login_path

    expect(hint).to eq "ログインするとイベント一覧に進みます。"
  end

  it "受付中のイベント詳細へ戻るなら、イベント名と戻った画面で申し込むことを書く" do
    event = create(:event, name: "ビアバッシュ")

    get login_path(return_to: event_path(event))

    expect(hint).to eq "ログインすると『ビアバッシュ』の画面に戻ります。参加するには、戻った画面のボタンから申し込んでください。"
  end

  it "終了したイベントへ戻るなら、申し込みのことは書かない" do
    event = create(:event, name: "去年の会", start_at: 2.days.ago, end_at: 2.days.ago + 2.hours)

    get login_path(return_to: event_path(event))

    expect(hint).to eq "ログインすると『去年の会』の画面に戻ります。"
  end

  it "中止されたイベントへ戻るなら、申し込みのことは書かない" do
    event = create(:event, name: "中止の会")
    event.cancel

    get login_path(return_to: event_path(event))

    expect(hint).to eq "ログインすると『中止の会』の画面に戻ります。"
  end

  it "作成画面へ戻るなら作成画面に進むと書く" do
    get login_path(return_to: new_event_path)

    expect(hint).to eq "ログインするとイベントの作成画面に進みます。"
  end

  it "ログインが要る画面から来たら、覚えた戻り先で書く" do
    get new_event_path
    follow_redirect!

    expect(hint).to eq "ログインするとイベントの作成画面に進みます。"
  end

  it "一覧へ戻るならイベント一覧に進むと書く" do
    get login_path(return_to: events_path)

    expect(hint).to eq "ログインするとイベント一覧に進みます。"
  end

  it "ログイン画面へ戻るならイベント一覧に進むと書く" do
    get login_path(return_to: login_path)

    expect(hint).to eq "ログインするとイベント一覧に進みます。"
  end

  it "ほかの画面へ戻るなら元の画面に戻ると書く" do
    get login_path(return_to: past_events_path)

    expect(hint).to eq "ログインすると元の画面に戻ります。"
  end

  [ "https://evil.example.com/", "/events/999999", "/no-such-page", "/events/abc", "/events/1;x", "/events/1.json" ].each do |target|
    it "使えない戻り先（#{target}）でも 500 にならない" do
      get login_path(return_to: target)

      expect(response).to have_http_status(:ok)
      expect(hint).to eq(target.start_with?("/") ? "ログインすると元の画面に戻ります。" : "ログインするとイベント一覧に進みます。")
    end
  end

  it "数字の後ろに余計な文字がある ID ではイベント名を出さない" do
    event = create(:event, name: "ビアバッシュ")

    get login_path(return_to: "/events/#{event.id}%00")

    expect(hint).to eq "ログインすると元の画面に戻ります。"
  end

  it "行き先の補足はボタンの直後にある" do
    get login_path

    form = Nokogiri::HTML(response.body).at("main form.login__form")
    expect(form.next_element["class"]).to include("login__destination")
  end
end
