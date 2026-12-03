require "rails_helper"

RSpec.describe "お知らせの変更を知らせる案内", type: :request do
  let(:organizer) { create(:user) }
  let(:event) { create(:event, organizer:, max_size: 2, location: "三鷹", participant_notice: "北口に集合") }

  before { log_in(organizer) }

  def notice_hint
    Nokogiri::HTML(response.body).at("##{Nokogiri::HTML(response.body).at('#event_participant_notice')['aria-describedby']}")&.text&.squish
  end

  context "参加者と補欠がいるとき" do
    before do
      create(:participation, event:, user: create(:user))
      create(:participation, event:, user: create(:user))
      create(:participation, event:, user: create(:user), waitlisted: true)
    end

    it "編集画面のお知らせの欄の補足で、変えると参加者に DM で知らせると伝える" do
      get edit_event_path(event)

      expect(notice_hint).to eq "集合場所や持ち物など。主催者と参加者にだけ見せ、変えると参加者に DM で知らせます"
    end

    it "お知らせを変えて保存するとフラッシュで参加者の人数を伝える" do
      patch event_path(event), params: { event: { participant_notice: "南口に集合" } }

      expect(flash[:notice]).to eq "イベントを更新しました。お知らせを参加者の2人に DM で知らせます"
    end

    it "場所と同時に変えると両方の人数を伝える" do
      patch event_path(event), params: { event: { location: "吉祥寺", participant_notice: "南口に集合" } }

      expect(flash[:notice]).to eq "イベントを更新しました。変更を参加者と補欠の3人に、お知らせを参加者の2人に DM で知らせます"
    end

    it "お知らせを空にしたときは知らせると言わない" do
      patch event_path(event), params: { event: { participant_notice: "" } }

      expect(flash[:notice]).to eq "イベントを更新しました"
    end
  end

  it "補欠だけのときはお知らせを知らせると言わない" do
    create(:participation, event:, user: create(:user), waitlisted: true)

    patch event_path(event), params: { event: { participant_notice: "南口に集合" } }

    expect(flash[:notice]).to eq "イベントを更新しました"
  end

  it "作成画面の補足では DM に触れない" do
    get new_event_path

    expect(notice_hint).to eq "集合場所や持ち物など。主催者と参加者にだけ見せます"
  end
end
