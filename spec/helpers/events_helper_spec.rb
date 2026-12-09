require 'rails_helper'

RSpec.describe EventsHelper, type: :helper do
  describe '#text_with_links' do
    it 'http と https の URL を新しいタブで開くリンクにする' do
      html = Nokogiri::HTML.fragment(helper.text_with_links('地図 https://example.com/map?a=1&b=2 と http://example.org'))
      links = html.css('a')

      expect(links.map { |a| a['href'] }).to eq [ 'https://example.com/map?a=1&b=2', 'http://example.org' ]
      expect(links.map(&:text)).to eq [ 'https://example.com/map?a=1&b=2', 'http://example.org' ]
      expect(links.map { |a| a['target'] }).to all(eq '_blank')
      expect(links.map { |a| a['rel'] }).to all(eq 'noopener noreferrer nofollow ugc')
      expect(html.text).to eq '地図 https://example.com/map?a=1&b=2 と http://example.org'
    end

    it 'URL の後ろの句読点と閉じ括弧はリンクに含めない' do
      html = Nokogiri::HTML.fragment(helper.text_with_links('会場（https://example.com/a）。https://example.com/b.'))

      expect(html.css('a').map { |a| a['href'] }).to eq [ 'https://example.com/a', 'https://example.com/b' ]
    end

    it 'ほかのスキームとタグは文字のまま出す' do
      html = Nokogiri::HTML.fragment(helper.text_with_links('javascript:alert(1) <b>太字</b> ftp://example.com'))

      expect(html.css('a, b')).to be_empty
      expect(html.text).to eq 'javascript:alert(1) <b>太字</b> ftp://example.com'
    end

    it 'URL の中の引用符でリンクの属性を抜け出さない' do
      html = Nokogiri::HTML.fragment(helper.text_with_links('https://example.com/"onclick="x'))

      expect(html.css('a').map { |a| a.attributes.keys.sort }).to eq [ %w[class href rel target] ]
    end
  end

  describe '#event_map_url' do
    it '場所の文字で Google マップを検索する URL を返す' do
      event = build(:event, location: '三鷹駅前 コミュニティセンター&2F')

      expect(helper.event_map_url(event)).to eq 'https://www.google.com/maps/search/?api=1&query=%E4%B8%89%E9%B7%B9%E9%A7%85%E5%89%8D+%E3%82%B3%E3%83%9F%E3%83%A5%E3%83%8B%E3%83%86%E3%82%A3%E3%82%BB%E3%83%B3%E3%82%BF%E3%83%BC%262F'
    end

    it '場所が空か URL を含むときは nil を返す' do
      expect(helper.event_map_url(build(:event, location: ''))).to be_nil
      expect(helper.event_map_url(build(:event, location: '  '))).to be_nil
      expect(helper.event_map_url(build(:event, location: 'オンライン https://example.com/meet'))).to be_nil
      expect(helper.event_map_url(build(:event, location: 'http://example.com'))).to be_nil
    end
  end

  describe '#format_with_links' do
    it '改行を段落と改行にし、URL をリンクにする' do
      html = Nokogiri::HTML.fragment(helper.format_with_links("1行目\nhttps://example.com\n\n<p>次</p>"))

      expect(html.css('p').size).to eq 2
      expect(html.css('br').size).to eq 1
      expect(html.css('a').map { |a| a['href'] }).to eq [ 'https://example.com' ]
      expect(html.css('p').last.text).to eq '<p>次</p>'
    end
  end

  describe '#markdown' do
    def render(text)
      Nokogiri::HTML.fragment(helper.markdown(text))
    end

    it '見出し・強調・リストを HTML にする' do
      html = render("## 持ち物\n\n**ノートPC**\n\n- 電源\n- 名札")

      expect(html.at_css('h2').text).to eq '持ち物'
      expect(html.at_css('strong').text).to eq 'ノートPC'
      expect(html.css('li').map(&:text)).to eq %w[電源 名札]
    end

    it '全角の約物に隣接した強調も効く' do
      expect(render('**「重要」**です').at_css('strong').text).to eq '「重要」'
    end

    it '改行はそのまま改行にする' do
      expect(render("1行目\n2行目").css('br').size).to eq 1
    end

    it 'URL とリンク記法を別タブで開くリンクにする' do
      links = render("https://example.com/a と [会場](https://example.com/b)").css('a')

      expect(links.map { |a| a['href'] }).to eq %w[https://example.com/a https://example.com/b]
      expect(links.map { |a| a['target'] }).to all eq '_blank'
      expect(links.map { |a| a['rel'].split }).to all include('noopener', 'nofollow')
    end

    it '生の HTML と javascript: のリンクは効かせない' do
      html = render(%(<script>alert(1)</script>\n\n本文 <b onclick="x">太字</b> [x](javascript:alert(1))))

      expect(html.text).to include('本文')
      expect(html.css('script, b, [onclick]')).to be_empty
      expect(html.to_s).not_to include('javascript:')
    end

    it '入れ子が深すぎて変換できないときは、プレーンテキストとして出す' do
      [ 500, 1000 ].each do |depth|
        expect(render("#{'>' * depth}本文").text).to include('本文')
      end
    end

    it '画像は埋め込まない' do
      expect(render('![地図](https://example.com/map.png)').css('img')).to be_empty
    end
  end
end
