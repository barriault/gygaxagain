module MobileViewport
  IPHONE_PORTRAIT = [ 375, 667 ].freeze
  DESKTOP         = [ 1280, 800 ].freeze

  def with_mobile_viewport(width: IPHONE_PORTRAIT[0], height: IPHONE_PORTRAIT[1])
    return yield unless page.driver.respond_to?(:browser)

    page.driver.browser.manage.window.resize_to(width, height)
    yield
  ensure
    if page.driver.respond_to?(:browser)
      page.driver.browser.manage.window.resize_to(*DESKTOP)
    end
  end
end

RSpec.configure do |config|
  config.include MobileViewport, type: :system
end
