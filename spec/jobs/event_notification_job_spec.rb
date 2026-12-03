require "rails_helper"

RSpec.describe EventNotificationJob do
  let(:user) { create(:user) }
  let(:event) { create(:event) }

  it "通知の文面を作り、本人に DM で送る" do
    allow(DiscordDmJob).to receive(:perform_now)

    described_class.perform_now("participation", user, event)

    expect(DiscordDmJob).to have_received(:perform_now).with(user, a_string_including("参加登録を受け付けました", event.name))
  end

  it "変更の前後を渡せる" do
    allow(DiscordDmJob).to receive(:perform_now)

    described_class.perform_now("schedule_change", user, event, { "location" => [ "三鷹", "吉祥寺" ] })

    expect(DiscordDmJob).to have_received(:perform_now).with(user, a_string_including("三鷹 → 吉祥寺"))
  end

  it "中止済みのイベントには日時・場所の変更を送らない" do
    allow(DiscordDmJob).to receive(:perform_now)
    event.cancel

    described_class.perform_now("schedule_change", user, event, { "location" => [ "三鷹", "吉祥寺" ] })

    expect(DiscordDmJob).not_to have_received(:perform_now)
  end

  describe "お知らせの更新" do
    before { allow(DiscordDmJob).to receive(:perform_now) }

    let(:event) { create(:event, participant_notice: "北口に集合") }

    it "参加者にお知らせを送る" do
      create(:participation, event:, user:)

      described_class.perform_now("participant_notice", user, event)

      expect(DiscordDmJob).to have_received(:perform_now).with(user, a_string_including("参加者へのお知らせが更新されました", "北口に集合"))
    end

    it "送る時点で参加者でなければ送らない" do
      described_class.perform_now("participant_notice", user, event)

      expect(DiscordDmJob).not_to have_received(:perform_now)
    end

    it "送る時点で中止されていれば送らない" do
      create(:participation, event:, user:)
      event.cancel

      described_class.perform_now("participant_notice", user, event)

      expect(DiscordDmJob).not_to have_received(:perform_now)
    end
  end
end
