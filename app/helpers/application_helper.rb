module ApplicationHelper
  SITE_NAME = "Beerkeeper".freeze

  def page_title(title)
    content_for(:title, title)
  end

  def document_title
    safe_join([ content_for(:title).presence, SITE_NAME ].compact, "｜")
  end

  def avatar_tag(user)
    image_tag(user.avatar_url, alt: "", width: 24, height: 24, class: "avatar") if user.avatar_url
  end
end
